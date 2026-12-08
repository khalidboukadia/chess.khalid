import 'dart:async';

import 'package:flutter/services.dart';

/// Two-phone play over Google's Nearby Connections (Bluetooth + Wi-Fi
/// Direct under the hood): fully offline, no server, no internet. The
/// native side lives in MainActivity and talks over "matewave/nearby".
///
/// The wire protocol is plain strings. Game state is always sent as the
/// FULL move list (`moves:e2e4,e7e5,...`), so the two boards can never
/// drift apart: the receiver simply replays the list.
sealed class NearbyMessage {
  const NearbyMessage();
}

/// The complete move list of the game so far, in UCI.
class MovesMessage extends NearbyMessage {
  const MovesMessage(this.movesUci);
  final List<String> movesUci;
}

/// The sender resigned; the other side wins.
class ResignMessage extends NearbyMessage {
  const ResignMessage();
}

/// Both sides restart from the initial position (rematch).
class RestartMessage extends NearbyMessage {
  const RestartMessage();
}

/// The sender is leaving the game.
class ByeMessage extends NearbyMessage {
  const ByeMessage();
}

String encodeMoves(List<String> movesUci) => 'moves:${movesUci.join(',')}';

NearbyMessage? parseNearbyMessage(String raw) {
  if (raw.startsWith('moves:')) {
    final body = raw.substring('moves:'.length);
    return MovesMessage(
      body.isEmpty ? const [] : body.split(','),
    );
  }
  return switch (raw) {
    'resign' => const ResignMessage(),
    'restart' => const RestartMessage(),
    'bye' => const ByeMessage(),
    _ => null,
  };
}

/// A connection event reported by the native side.
class NearbyEvent {
  const NearbyEvent(this.type, {this.id, this.name, this.text});

  /// found | lost | connected | disconnected | payload
  final String type;
  final String? id;
  final String? name;
  final String? text;
}

/// Dart face of the native Nearby Connections bridge. Every failure
/// (no Play services, permission denied, radio off) degrades quietly;
/// the lobby surfaces what it can.
class NearbyBridge {
  NearbyBridge._();

  static final NearbyBridge instance = NearbyBridge._();

  static const MethodChannel _channel = MethodChannel('matewave/nearby');

  final StreamController<NearbyEvent> _events =
      StreamController<NearbyEvent>.broadcast();
  bool _listening = false;

  Stream<NearbyEvent> get events => _events.stream;

  void _ensureListening() {
    if (_listening) {
      return;
    }
    _listening = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'event') {
        final args = (call.arguments as Map<dynamic, dynamic>?) ?? const {};
        _events.add(NearbyEvent(
          args['type'] as String? ?? '',
          id: args['id'] as String?,
          name: args['name'] as String?,
          text: args['text'] as String?,
        ));
      }
    });
  }

  /// Asks for the runtime permissions Nearby needs (Bluetooth / Wi-Fi /
  /// Location, depending on the Android version). True when all granted.
  Future<bool> ensurePermissions() async {
    _ensureListening();
    try {
      return await _channel.invokeMethod<bool>('ensurePermissions') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<void> startHost(String name) async {
    _ensureListening();
    try {
      await _channel.invokeMethod<void>('startHost', name);
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Radio off or Play services unavailable.
    }
  }

  Future<void> startJoin(String name) async {
    _ensureListening();
    try {
      await _channel.invokeMethod<void>('startJoin', name);
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Radio off or Play services unavailable.
    }
  }

  Future<void> connect(String endpointId) async {
    try {
      await _channel.invokeMethod<void>('connect', endpointId);
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Endpoint already gone.
    }
  }

  Future<void> send(NearbyMessage message) async {
    final text = switch (message) {
      MovesMessage(:final movesUci) => encodeMoves(movesUci),
      ResignMessage() => 'resign',
      RestartMessage() => 'restart',
      ByeMessage() => 'bye',
    };
    try {
      await _channel.invokeMethod<void>('send', text);
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Not connected.
    }
  }

  /// Stops advertising/discovery but keeps an established connection.
  Future<void> stopSearch() async {
    try {
      await _channel.invokeMethod<void>('stopSearch');
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Nothing to stop.
    }
  }

  /// Stops everything and drops the connection.
  Future<void> stopAll() async {
    try {
      await _channel.invokeMethod<void>('stopAll');
    } on MissingPluginException {
      // No native bridge on this platform.
    } on PlatformException {
      // Nothing to stop.
    }
  }
}
