import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';

/// Board sounds, played through a small native SoundPool bridge.
///
/// Move and capture use Lichess' own standard set (github.com/lichess-org/
/// lila, public/sound/standard), as before. The game-end sounds are the
/// owner's pick from the lichess-chesscom-sounds collection
/// (github.com/odielarson/lichess-chesscom-sounds): its game-win-long,
/// game-lose-long and game-draw files, bundled here as win/lose/draw.
///
/// The standard set has no castling or promotion sound (those play as
/// moves, as on Lichess), and — by Lichess' own alias, Check.mp3 ->
/// ../Silence.mp3 — a check that does not end the game is silent.
class BoardSound {
  static const MethodChannel _channel = MethodChannel('matewave/sound');

  /// Plays a bundled sound by name ('move', 'capture', 'win', 'lose',
  /// 'draw'). Silently does nothing where no native side exists (tests,
  /// desktop).
  static Future<void> play(String name) async {
    try {
      await _channel.invokeMethod<void>('play', name);
    } on MissingPluginException {
      // No native bridge on this platform: stay silent.
    } on PlatformException {
      // Audio unavailable: stay silent.
    }
  }

  /// The sound for a move that did NOT end the game, given its SAN.
  /// Returns null when the set plays nothing (a non-final check).
  static String? forSan(String san) {
    if (san.contains('+') || san.contains('#')) {
      return null; // check: silent in the standard set
    }
    if (san.contains('x')) {
      return 'capture';
    }
    return 'move';
  }

  /// The game-end sound for [winner] seen from [perspective]'s side:
  /// 'win', 'lose' or 'draw'. With no perspective (local two-player on
  /// one phone) a decisive result plays 'win'.
  static String endSound({required Side? winner, required Side? perspective}) {
    if (winner == null) {
      return 'draw';
    }
    if (perspective == null) {
      return 'win';
    }
    return winner == perspective ? 'win' : 'lose';
  }
}
