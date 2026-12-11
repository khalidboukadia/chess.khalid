import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/analysis.dart';
import 'package:matewave/stockfish.dart';

void main() {
  test('stockfish plays and brilliant stays rare in a real game', () async {
    final binary = io.File(
      '${io.Platform.environment['HOME']}/workspace/stockfish/Stockfish-sf_13/src/stockfish',
    );
    if (!binary.existsSync()) {
      markTestSkipped('no desktop stockfish');
      return;
    }
    StockfishEngine.debugPathOverride = binary.path;
    // Engine plays a legal move at capped skill.
    final played = await StockfishEngine.playMove(
      Chess.initial.fen,
      skill: 2,
      moveTimeMs: 200,
    );
    expect(played, isNotNull);
    expect(
      () => Chess.initial.play(NormalMove.fromUci(played!)),
      returnsNormally,
    );
    // Variety: the same position must not always get the same
    // reply (the owner's predictability complaint).
    final replies = <String>{};
    for (var i = 0; i < 12; i++) {
      final reply = await StockfishEngine.playMove(
        Chess.initial.fen,
        skill: 8,
        moveTimeMs: 200,
        varietyCp: 70,
      );
      if (reply != null) {
        replies.add(reply);
      }
    }
    // ignore: avoid_print
    print('opening replies: $replies');
    expect(replies.length, greaterThan(1));
    // Morphy's Opera game: one famous sacrifice (Qb8+), the rest
    // should mostly be best/excellent/good/book, not brilliant.
    const ucis = [
      'e2e4',
      'e7e5',
      'g1f3',
      'd7d6',
      'd2d4',
      'c8g4',
      'd4e5',
      'g4f3',
      'd1f3',
      'd6e5',
      'f1c4',
      'g8f6',
      'f3b3',
      'd8e7',
      'b1c3',
      'c7c6',
      'c1g5',
      'b7b5',
      'c3b5',
      'c6b5',
      'c4b5',
      'b8d7',
      'e1c1',
      'a8d8',
      'd1d7',
      'd8d7',
      'h1d1',
      'e7e6',
      'b5d7',
      'f6d7',
      'b3b8',
      'd7b8',
      'd1d8',
    ];
    final positions = <Position>[Chess.initial];
    for (final uci in ucis) {
      positions.add(positions.last.play(NormalMove.fromUci(uci)));
    }
    final sans = <String>[];
    for (var i = 0; i < ucis.length; i++) {
      sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
    }
    final evals = <PositionEval>[];
    for (final position in positions) {
      if (position.isGameOver) {
        evals.add(const PositionEval('', -100000));
      } else {
        final result = await StockfishEngine.evaluate(
          position.fen,
          moveTimeMs: 1000,
        );
        evals.add(PositionEval(result!.$1, result.$2));
      }
    }
    final analyses = buildAnalyses(
      positions: positions,
      sans: sans,
      ucis: ucis,
      evals: evals,
      isBook: (a, b) => false,
    );
    final counts = <MoveClass, int>{};
    for (final a in analyses) {
      counts[a.cls] = (counts[a.cls] ?? 0) + 1;
      // ignore: avoid_print
      print('${a.san} ${a.cls.name}');
    }
    // ignore: avoid_print
    print('counts: $counts');
    expect(counts[MoveClass.brilliant] ?? 0, lessThanOrEqualTo(2));
  }, timeout: const Timeout(Duration(minutes: 3)));
}
