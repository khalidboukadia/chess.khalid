import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

/// Online multiplayer over Firebase Realtime Database REST + SSE.
/// No SDK, no accounts: a private room code is the only key.
/// The database URL is filled in once the owner creates the
/// Firebase project (see the setup steps given to him).
const String firebaseDbUrl =
    'https://chess-khalid-default-rtdb.europe-west1.firebasedatabase.app';

bool get onlineConfigured => firebaseDbUrl.isNotEmpty;

String newRoomCode() {
  const chars = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = Random.secure();
  return List.generate(6, (_) => chars[r.nextInt(chars.length)]).join();
}

class OnlineRoom {
  OnlineRoom(this.code, {required this.isHost});

  final String code;
  final bool isHost;
  final HttpClient _http = HttpClient();
  final StreamController<String> _messages =
      StreamController<String>.broadcast();
  StreamSubscription<String>? _sse;
  final Set<String> _seen = {};

  Stream<String> get messages => _messages.stream;
  String get _me => isHost ? 'host' : 'guest';
  String get _base => '$firebaseDbUrl/rooms/$code';

  Future<void> _put(String path, Object value) async {
    final req = await _http.putUrl(Uri.parse('$_base$path.json'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode(value));
    final res = await req.close();
    await res.drain<void>();
  }

  Future<Object?> _get(String path) async {
    final req = await _http.getUrl(Uri.parse('$_base$path.json'));
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    return body.isEmpty ? null : jsonDecode(body);
  }

  /// Host creates the room with his theme + clock choice.
  Future<void> create({required String theme, required int clock}) async {
    await _put('', {
      'hostTheme': theme,
      'clock': clock,
      'created': DateTime.now().millisecondsSinceEpoch,
    });
    _listen();
  }

  /// Guest joins; returns host theme + clock, or null if no room.
  Future<({String theme, int clock})?> join({required String theme}) async {
    final room = await _get('');
    if (room is! Map || room['hostTheme'] == null) return null;
    await _put('/guestTheme', theme);
    _listen();
    return (
      theme: room['hostTheme'] as String,
      clock: (room['clock'] as num?)?.toInt() ?? 0,
    );
  }

  /// Host waits for the guest theme to appear.
  Future<String?> waitGuestTheme() async {
    for (var i = 0; i < 600; i++) {
      final v = await _get('/guestTheme');
      if (v is String) return v;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return null;
  }

  Future<void> send(String text) async {
    final req = await _http.postUrl(Uri.parse('$_base/msgs.json'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'from': _me, 'text': text}));
    final res = await req.close();
    await res.drain<void>();
  }

  void _listen() {
    () async {
      try {
        final req = await _http.getUrl(Uri.parse('$_base/msgs.json'));
        req.headers.set('Accept', 'text/event-stream');
        final res = await req.close();
        _sse = res
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .listen(_onLine, onError: (_) => _reconnect());
      } catch (_) {
        _reconnect();
      }
    }();
  }

  void _reconnect() {
    Future<void>.delayed(const Duration(seconds: 2), () {
      if (!_messages.isClosed) _listen();
    });
  }

  void _onLine(String line) {
    if (!line.startsWith('data:')) return;
    final raw = line.substring(5).trim();
    if (raw.isEmpty || raw == 'null') return;
    try {
      final event = jsonDecode(raw) as Map;
      final data = event['data'];
      void emit(String key, Object? value) {
        if (value is Map &&
            value['from'] != _me &&
            value['text'] is String &&
            _seen.add(key)) {
          _messages.add(value['text'] as String);
        }
      }

      if (data is Map) {
        if (data.containsKey('from')) {
          emit(event['path'] as String? ?? raw, data);
        } else {
          data.forEach((k, v) => emit('$k', v));
        }
      }
    } catch (_) {}
  }

  Future<void> close() async {
    await _sse?.cancel();
    await _messages.close();
    _http.close(force: true);
  }
}
