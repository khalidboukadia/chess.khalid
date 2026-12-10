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
/// The standard set has no promotion sound (it plays as a move, as
/// on Lichess) and its own Check.mp3 is an alias to
/// ../Silence.mp3 — a check is silent in that set. The owner rejected
/// the other Lichess sets' check sounds and supplied the chess.com
/// check sound himself (2026-12-10); it is bundled as check.mp3 with
/// its leading silence trimmed and its level raised to sit with the
/// move/capture clicks. The same evening he supplied chess.com's
/// puzzle-correct, puzzle-wrong, illegal-move and castling sounds
/// himself; they are bundled under those names (castle.mp3 for
/// castling) with only their ~30ms of leading silence trimmed,
/// levels untouched. Later that evening he also supplied the
/// chess.com premove sound and a pieces-scatter sound for the
/// random piece entry animation; bundled as premove.mp3 and
/// scatter.mp3, same treatment.
class BoardSound {
  static const MethodChannel _channel = MethodChannel('matewave/sound');

  /// Plays a bundled sound by name ('move', 'capture', 'check', 'win',
  /// 'lose', 'draw', 'puzzle-correct', 'puzzle-wrong', 'illegal',
  /// 'castle', 'premove', 'scatter'). Silently does nothing where no
  /// native side exists
  /// (tests, desktop).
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
  /// Castling has its own sound (the owner's chess.com file), as on
  /// chess.com; otherwise a check outranks a capture, as in every
  /// Lichess set that has a check sound.
  static String forSan(String san) {
    if (san.startsWith('O-O')) {
      return 'castle';
    }
    if (san.contains('+') || san.contains('#')) {
      return 'check';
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
