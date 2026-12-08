import 'package:flutter/services.dart';

/// Lichess' own board sounds, from the lila project's standard sound set
/// (github.com/lichess-org/lila, public/sound/standard), played through a
/// small native SoundPool bridge. No sound comes from anywhere else.
///
/// The standard set defines real audio for the move and capture events and
/// points the victory/defeat/draw events at its generic notification sound.
/// It has no castling or promotion sound (those play as moves, as on
/// Lichess), and — by Lichess' own alias, Check.mp3 -> ../Silence.mp3 — a
/// check that does not end the game is silent in this set.
class BoardSound {
  static const MethodChannel _channel = MethodChannel('matewave/sound');

  /// Plays a bundled sound by name ('move', 'capture', 'end').
  /// Silently does nothing where no native side exists (tests, desktop).
  static Future<void> play(String name) async {
    try {
      await _channel.invokeMethod<void>('play', name);
    } on MissingPluginException {
      // No native bridge on this platform: stay silent.
    } on PlatformException {
      // Audio unavailable: stay silent.
    }
  }

  /// The sound for a move, given its SAN and whether it ended the game.
  /// Returns null when Lichess' standard set plays nothing.
  static String? forSan(String san, {required bool gameOver}) {
    if (gameOver) {
      return 'end';
    }
    if (san.contains('+') || san.contains('#')) {
      return null; // check: silent in the standard set
    }
    if (san.contains('x')) {
      return 'capture';
    }
    return 'move';
  }
}
