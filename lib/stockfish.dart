import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';

/// Parses the score out of a Stockfish `info ... score ...` line into
/// centipawns from the side-to-move's point of view. Mate scores map
/// onto the app's convention (mate in 1 = 99999, being mated =
/// -100000). Returns null when the line carries no score.
int? parseInfoScore(String line) {
  final parts = line.split(' ');
  final at = parts.indexOf('score');
  if (at < 0 || at + 2 >= parts.length) {
    return null;
  }
  final value = int.tryParse(parts[at + 2]);
  if (value == null) {
    return null;
  }
  if (parts[at + 1] == 'cp') {
    return value;
  }
  if (parts[at + 1] == 'mate') {
    if (value > 0) {
      return 100000 - value;
    }
    if (value < 0) {
      return -100000 - value;
    }
    return -100000; // the side to move is checkmated
  }
  return null;
}

/// Stockfish 13 running as a native process bundled with the app
/// (jniLibs, both ARM ABIs, NNUE embedded). All communication is UCI
/// over stdin/stdout; the search runs in the engine's own process, so
/// the UI never waits for it. When the engine cannot start (tests,
/// unsupported device), [evaluate] returns null and callers fall back
/// to the built-in Dart engine.
class StockfishEngine {
  static const MethodChannel _channel = MethodChannel('matewave/engine');

  /// Test hook: a path to a desktop Stockfish binary for the UCI
  /// client tests. Never set in the app.
  static String? debugPathOverride;

  static Process? _process;
  static Future<bool>? _starting;
  static bool _started = false;
  static final StreamController<String> _lines =
      StreamController<String>.broadcast();
  static Future<void> _tail = Future<void>.value();
  static final Map<String, ((String, int), int)> _cache = {};

  static Future<bool> ensureStarted() {
    if (_started) {
      return Future<bool>.value(true);
    }
    return _starting ??= _start();
  }

  static Future<bool> _start() async {
    try {
      String? path = debugPathOverride;
      path ??= await _channel.invokeMethod<String>('enginePath');
      if (path == null || path.isEmpty) {
        return false;
      }
      final dir = path.substring(0, path.lastIndexOf('/'));
      final process = await Process.start(
        path,
        const <String>[],
        environment: {'LD_LIBRARY_PATH': dir},
      );
      _process = process;
      process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(_lines.add);
      process.stderr.drain<void>();
      process.stdin.writeln('uci');
      await process.stdin.flush();
      await _lines.stream
          .firstWhere((line) => line.contains('uciok'))
          .timeout(const Duration(seconds: 6));
      process.stdin.writeln('setoption name Threads value 2');
      process.stdin.writeln('setoption name Hash value 64');
      process.stdin.writeln('isready');
      await process.stdin.flush();
      await _lines.stream
          .firstWhere((line) => line.contains('readyok'))
          .timeout(const Duration(seconds: 6));
      _started = true;
      return true;
    } catch (_) {
      _process = null;
      _starting = null;
      return false;
    }
  }

  /// Evaluates [fen] for [moveTimeMs] milliseconds and returns
  /// (bestMoveUci, scoreCp for the side to move), or null when the
  /// engine is unavailable or the position is terminal. Searches are
  /// serialized: the game never blocks, verdicts simply arrive.
  static Future<(String, int)?> evaluate(
    String fen, {
    required int moveTimeMs,
  }) async {
    final hit = _cache[fen];
    // Reuse a cached search when it ran at least as long as asked,
    // or at live-grading strength (150ms): reviewing a game that was
    // just graded move by move then needs almost no new searches.
    if (hit != null && (hit.$2 >= moveTimeMs || hit.$2 >= 150)) {
      return hit.$1;
    }
    if (!await ensureStarted()) {
      return null;
    }
    final completer = Completer<(String, int)?>();
    _tail = _tail.then((_) async {
      try {
        completer.complete(await _runSearch(fen, moveTimeMs));
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }
    });
    final result = await completer.future;
    if (result != null) {
      _cache[fen] = (result, moveTimeMs);
      if (_cache.length > 256) {
        _cache.remove(_cache.keys.first);
      }
    }
    return result;
  }

  /// The engine itself plays: Stockfish at a capped skill level
  /// (0-20) searches [fen] and returns its move. Used by Play vs
  /// AI, so the opponent is real Stockfish, not the Dart code.
  /// Bypasses the eval cache and restores full skill afterwards.
  static Future<String?> playMove(
    String fen, {
    required int skill,
    required int moveTimeMs,
    int varietyCp = 60,
  }) async {
    if (!await ensureStarted()) {
      return null;
    }
    final completer = Completer<String?>();
    _tail = _tail.then((_) async {
      try {
        final process = _process!;
        process.stdin.writeln('setoption name Skill Level value $skill');
        process.stdin.writeln('setoption name MultiPV value 5');
        await process.stdin.flush();
        final candidates = await _runMultiSearch(fen, moveTimeMs);
        process.stdin.writeln('setoption name MultiPV value 1');
        process.stdin.writeln('setoption name Skill Level value 20');
        await process.stdin.flush();
        completer.complete(_pickVaried(candidates, varietyCp));
      } catch (_) {
        if (!completer.isCompleted) {
          completer.complete(null);
        }
      }
    });
    return completer.future;
  }

  /// Picks among the engine's candidate moves with a weighted
  /// random choice, so the same opening does not always get the
  /// same reply. Moves within [varietyCp] of the best can be
  /// picked, better moves much more often.
  static String? _pickVaried(List<(String, int)> candidates, int varietyCp) {
    if (candidates.isEmpty) {
      return null;
    }
    final best = candidates.first.$2;
    final pool = candidates.where((c) => best - c.$2 <= varietyCp).toList();
    if (pool.length == 1) {
      return pool.first.$1;
    }
    final weights = pool.map((c) => math.exp(-(best - c.$2) / 40)).toList();
    var roll =
        math.Random().nextDouble() * weights.fold<double>(0, (a, b) => a + b);
    for (var i = 0; i < pool.length; i++) {
      roll -= weights[i];
      if (roll <= 0) {
        return pool[i].$1;
      }
    }
    return pool.last.$1;
  }

  static Future<List<(String, int)>> _runMultiSearch(
    String fen,
    int moveTimeMs,
  ) async {
    final process = _process;
    if (process == null) {
      return const [];
    }
    final byPv = <int, (String, int)>{};
    final done = Completer<void>();
    final sub = _lines.stream.listen((line) {
      if (line.startsWith('info') && line.contains(' multipv ')) {
        final parts = line.split(' ');
        final pvAt = parts.indexOf('multipv');
        final score = parseInfoScore(line);
        final pvMoveAt = parts.indexOf('pv');
        if (pvAt >= 0 &&
            score != null &&
            pvMoveAt >= 0 &&
            pvMoveAt + 1 < parts.length) {
          final index = int.tryParse(parts[pvAt + 1]) ?? 1;
          byPv[index] = (parts[pvMoveAt + 1], score);
        }
      } else if (line.startsWith('bestmove') && !done.isCompleted) {
        done.complete();
      }
    });
    process.stdin.writeln('position fen $fen');
    process.stdin.writeln('go movetime $moveTimeMs');
    await process.stdin.flush();
    try {
      await done.future.timeout(
        Duration(milliseconds: moveTimeMs + 5000),
        onTimeout: () {
          process.stdin.writeln('stop');
        },
      );
    } finally {
      await sub.cancel();
    }
    final keys = byPv.keys.toList()..sort();
    return [for (final k in keys) byPv[k]!];
  }

  static Future<(String, int)?> _runSearch(String fen, int moveTimeMs) async {
    final process = _process;
    if (process == null) {
      return null;
    }
    var lastScore = 0;
    var sawScore = false;
    var best = '';
    final done = Completer<void>();
    final sub = _lines.stream.listen((line) {
      if (line.startsWith('info') && line.contains(' score ')) {
        final score = parseInfoScore(line);
        if (score != null) {
          lastScore = score;
          sawScore = true;
        }
      } else if (line.startsWith('bestmove')) {
        final parts = line.split(' ');
        if (parts.length >= 2) {
          best = parts[1];
        }
        if (!done.isCompleted) {
          done.complete();
        }
      }
    });
    process.stdin.writeln('position fen $fen');
    process.stdin.writeln('go movetime $moveTimeMs');
    await process.stdin.flush();
    try {
      await done.future.timeout(
        Duration(milliseconds: moveTimeMs + 5000),
        onTimeout: () {
          process.stdin.writeln('stop');
        },
      );
    } finally {
      await sub.cancel();
    }
    if (best.isEmpty || best == '(none)' || !sawScore) {
      return null;
    }
    return (best, lastScore);
  }
}
