import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// Two-phone play over the local Wi-Fi network: both phones on the
/// same router, or one phone's hotspot with the other joined to it.
/// No internet, no Bluetooth, no location permission — the host
/// opens a TCP server socket, the guest finds it through Android
/// NSD (mDNS) discovery via the "matewave/nsd" native bridge, or by
/// typing the host's address by hand.
///
/// This replaced Google Nearby Connections on 2026-12-10 at the
/// owner's verdict: Nearby needed Bluetooth + Location + Wi-Fi all
/// on, took 10–30s to find the other phone, and silently found
/// nothing when Location was off. LAN discovery answers in a second
/// or two and moves arrive instantly.
///
/// The wire protocol is plain newline-delimited strings. Game state
/// is always sent as the FULL move list (`moves:e2e4,e7e5,...`), so
/// the two boards can never drift apart: the receiver simply
/// replays the list.
sealed class LanMessage {
  const LanMessage();
}

/// The complete move list of the game so far, in UCI.
class MovesMessage extends LanMessage {
  const MovesMessage(this.movesUci);
  final List<String> movesUci;
}

/// The sender resigned; the other side wins.
class ResignMessage extends LanMessage {
  const ResignMessage();
}

/// Both sides restart from the initial position (rematch).
class RestartMessage extends LanMessage {
  const RestartMessage();
}

/// The sender is leaving the game.
class ByeMessage extends LanMessage {
  const ByeMessage();
}

String encodeMoves(List<String> movesUci) => 'moves:${movesUci.join(',')}';

LanMessage? parseLanMessage(String raw) {
  if (raw.startsWith('moves:')) {
    final body = raw.substring('moves:'.length);
    return MovesMessage(body.isEmpty ? const [] : body.split(','));
  }
  return switch (raw) {
    'resign' => const ResignMessage(),
    'restart' => const RestartMessage(),
    'bye' => const ByeMessage(),
    _ => null,
  };
}

/// A connection event: found | lost | connected | disconnected |
/// payload. For found/lost, [id] is the host's advertised name.
class LanEvent {
  const LanEvent(this.type, {this.id, this.name, this.text});

  final String type;
  final String? id;
  final String? name;
  final String? text;
}

/// The fixed port the host listens on, so the guest can also connect
/// by typing the host's address when discovery is blocked.
const int lanPort = 47474;
const int lanBeaconPort = 47475;

/// Dart face of two-phone LAN play: sockets live here, only NSD
/// discovery/advertising crosses to native code.
/// Parses a host beacon payload `chesskhalid|name|port`.
(String, int)? parseBeacon(String text) {
  final parts = text.split('|');
  if (parts.length != 3 || parts[0] != 'chesskhalid') {
    return null;
  }
  final port = int.tryParse(parts[2]);
  return port == null ? null : (parts[1], port);
}

class LanBridge {
  LanBridge();

  static final LanBridge instance = LanBridge();

  static const MethodChannel _nsd = MethodChannel('matewave/nsd');

  final StreamController<LanEvent> _events =
      StreamController<LanEvent>.broadcast();
  bool _listening = false;

  ServerSocket? _server;
  final List<Socket> _spectators = [];
  String? _lastMovesText;
  RawDatagramSocket? _beacon;
  Timer? _beaconTimer;
  Socket? _socket;
  StreamSubscription<String>? _socketSub;

  /// Discovered hosts by advertised name.
  final Map<String, ({String host, int port})> _hosts = {};

  Stream<LanEvent> get events => _events.stream;

  void _ensureListening() {
    if (_listening) {
      return;
    }
    _listening = true;
    _nsd.setMethodCallHandler((call) async {
      if (call.method != 'event') {
        return;
      }
      final args = (call.arguments as Map<dynamic, dynamic>?) ?? const {};
      final type = args['type'] as String? ?? '';
      final name = args['name'] as String?;
      if (type == 'found' && name != null) {
        final host = args['host'] as String?;
        final port = args['port'] as int?;
        if (host != null && port != null) {
          _hosts[name] = (host: host, port: port);
          _events.add(LanEvent('found', id: name, name: name));
        }
      } else if (type == 'lost' && name != null) {
        _hosts.remove(name);
        _events.add(LanEvent('lost', id: name, name: name));
      }
    });
  }

  Future<void> _nsdCall(String method, [Object? args]) async {
    _ensureListening();
    try {
      await _nsd.invokeMethod<void>(method, args);
    } on MissingPluginException {
      // No native bridge on this platform (tests, desktop).
    } on PlatformException {
      // NSD unavailable; manual address entry still works.
    }
  }

  /// Hosts a game: listens for one guest and advertises on the LAN.
  Future<void> startHost(String name) async {
    await stopAll();
    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, lanPort);
    } on SocketException {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, 0);
    }
    _server!.listen(_acceptClient);
    await _nsdCall('register', {'name': name, 'port': _server!.port});
    runZonedGuarded(() => _startBeacon(name, _server!.port), (_, _) {});
  }

  /// A connecting phone first says who it is: the Black player,
  /// or a spectator who only watches. Spectators keep arriving
  /// during the game, so the host keeps advertising.
  void _acceptClient(Socket client) {
    client.setOption(SocketOption.tcpNoDelay, true);
    var greeted = false;
    client
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (!greeted) {
              greeted = true;
              if (line == 'hello:spectator') {
                _spectators.add(client);
                final moves = _lastMovesText;
                if (moves != null) {
                  client.writeln(moves);
                }
                return;
              }
              if (_socket != null) {
                client.destroy();
                return;
              }
              _socket = client;
              _events.add(const LanEvent('connected'));
              return;
            }
            if (identical(client, _socket) && line.isNotEmpty) {
              if (line.startsWith('moves:')) {
                _lastMovesText = line;
              }
              _relayToSpectators(line);
              _events.add(LanEvent('payload', text: line));
            }
          },
          onDone: () {
            _spectators.remove(client);
            if (identical(client, _socket)) {
              _socketGone();
            }
          },
          onError: (_) {
            _spectators.remove(client);
            if (identical(client, _socket)) {
              _socketGone();
            }
          },
        );
  }

  void _relayToSpectators(String line) {
    for (final spectator in List<Socket>.of(_spectators)) {
      try {
        spectator.writeln(line);
      } catch (_) {
        _spectators.remove(spectator);
      }
    }
  }

  /// Looks for hosted games on the LAN.
  Future<void> startJoin() async {
    await stopAll();
    _hosts.clear();
    await _nsdCall('discover');
    runZonedGuarded(_startBeaconListener, (_, _) {});
  }

  /// Connects to a discovered host by its advertised name.
  Future<void> connect(String id, {bool spectator = false}) async {
    final target = _hosts[id];
    if (target == null) {
      _events.add(const LanEvent('disconnected'));
      return;
    }
    await _connectTo(target.host, target.port, spectator: spectator);
  }

  /// Connects to a host address typed by hand.
  Future<void> connectToAddress(
    String address, {
    bool spectator = false,
  }) async {
    await _connectTo(address.trim(), lanPort, spectator: spectator);
  }

  Future<void> _connectTo(
    String host,
    int port, {
    bool spectator = false,
  }) async {
    try {
      final socket = await Socket.connect(
        host,
        port,
        timeout: const Duration(seconds: 5),
      );
      _wireSocket(socket);
      socket.writeln(spectator ? 'hello:spectator' : 'hello:player');
      await socket.flush();
      _events.add(const LanEvent('connected'));
      await stopSearch();
    } on SocketException {
      _events.add(const LanEvent('disconnected'));
    }
  }

  void _wireSocket(Socket socket) {
    _socket = socket;
    socket.setOption(SocketOption.tcpNoDelay, true);
    _socketSub = socket
        .cast<List<int>>()
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen(
          (line) {
            if (line.isNotEmpty) {
              _events.add(LanEvent('payload', text: line));
            }
          },
          onDone: _socketGone,
          onError: (_) => _socketGone(),
        );
  }

  void _socketGone() {
    if (_socket == null) {
      return;
    }
    _socket = null;
    _events.add(const LanEvent('disconnected'));
  }

  Future<void> sendRaw(String text) async {
    _relayToSpectators(text);
    try {
      _socket?.writeln(text);
      await _socket?.flush();
    } catch (_) {
      _socketGone();
    }
  }

  Future<void> send(LanMessage message) async {
    final text = switch (message) {
      MovesMessage(:final movesUci) => encodeMoves(movesUci),
      ResignMessage() => 'resign',
      RestartMessage() => 'restart',
      ByeMessage() => 'bye',
    };
    if (text.startsWith('moves:')) {
      _lastMovesText = text;
    }
    _relayToSpectators(text);
    try {
      _socket?.writeln(text);
      await _socket?.flush();
    } on SocketException {
      _socketGone();
    }
  }

  /// This phone's LAN address, for the host to read out when the
  /// guest connects by hand. Null when no network is up.
  Future<String?> localAddress() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses) {
          if (!address.isLoopback && !address.isLinkLocal) {
            return address.address;
          }
        }
      }
    } on SocketException {
      // No network interfaces.
    }
    return null;
  }

  /// Stops advertising/discovery and the listening socket, keeping
  /// an established game connection.
  /// UDP broadcast beacon: the host shouts its name and port once
  /// a second, the guest listens. mDNS/NSD alone never showed up
  /// on the owner's phones; broadcast works on plain Wi-Fi and
  /// hotspots alike.
  Future<void> _startBeacon(String name, int port) async {
    try {
      _beacon = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        lanBeaconPort,
        reuseAddress: true,
      ).timeout(const Duration(seconds: 2));
      _beacon!.broadcastEnabled = true;
      final payload = utf8.encode('chesskhalid|$name|$port');
      void shout() {
        runZonedGuarded(() {
          _beacon?.send(
            payload,
            InternetAddress('255.255.255.255'),
            lanBeaconPort,
          );
          _beacon?.send(payload, InternetAddress.loopbackIPv4, lanBeaconPort);
        }, (_, _) {});
      }

      _beacon!.listen((event) {
        if (event != RawSocketEvent.read) {
          return;
        }
        final datagram = _beacon?.receive();
        if (datagram != null &&
            utf8.decode(datagram.data, allowMalformed: true) ==
                'chesskhalid?') {
          _beacon?.send(payload, datagram.address, datagram.port);
        }
      });
      shout();
      _beaconTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        shout();
      });
    } catch (_) {
      // Beacon unavailable; NSD/manual still apply.
    }
  }

  Future<void> _startBeaconListener() async {
    try {
      _beacon = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        lanBeaconPort,
        reuseAddress: true,
      ).timeout(const Duration(seconds: 2));
      _beacon!.broadcastEnabled = true;
      void ask() {
        runZonedGuarded(() {
          _beacon?.send(
            utf8.encode('chesskhalid?'),
            InternetAddress('255.255.255.255'),
            lanBeaconPort,
          );
          // Loopback too, for same-device testing.
          _beacon?.send(
            utf8.encode('chesskhalid?'),
            InternetAddress.loopbackIPv4,
            lanBeaconPort,
          );
        }, (_, _) {});
      }

      ask();
      _beaconTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        ask();
      });
      _beacon!.listen((event) {
        if (event != RawSocketEvent.read) {
          return;
        }
        final datagram = _beacon?.receive();
        if (datagram == null) {
          return;
        }
        final text = utf8.decode(datagram.data, allowMalformed: true);
        final beacon = parseBeacon(text);
        if (beacon != null) {
          final name = beacon.$1;
          final port = beacon.$2;
          if (!_hosts.containsKey(name)) {
            _hosts[name] = (host: datagram.address.address, port: port);
            _events.add(LanEvent('found', id: name, name: name));
          }
        }
      });
    } catch (_) {
      // Beacon unavailable; NSD/manual still apply.
    }
  }

  Future<void> stopSearch() async {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _beacon?.close();
    _beacon = null;
    await _nsdCall('stop');
    await _server?.close();
    _server = null;
  }

  /// Stops everything and drops the connection.
  Future<void> stopAll() async {
    for (final spectator in List<Socket>.of(_spectators)) {
      spectator.destroy();
    }
    _spectators.clear();
    _lastMovesText = null;
    await stopSearch();
    await _socketSub?.cancel();
    _socketSub = null;
    _socket?.destroy();
    _socket = null;
  }
}
