import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/analysis.dart';
import 'package:matewave/engine.dart';

void main() {
  liveTests();
  group('winPercent (Lichess conversion)', () {
    test('an equal score is 50%', () {
      expect(winPercent(0), closeTo(50, 0.01));
    });

    test('big scores approach 100 and mate scores clamp there', () {
      expect(winPercent(1500), greaterThan(99));
      expect(winPercent(100000), greaterThan(99));
      expect(winPercent(-100000), lessThan(1));
    });
  });

  group('classifyMove', () {
    MoveClass classify(
      double before,
      double after, {
      bool best = false,
      bool sacrifice = false,
    }) => classifyMove(
      winBefore: before,
      winAfter: after,
      isBest: best,
      isSacrifice: sacrifice,
    );

    test('the engine move is Best, and Brilliant when it sacrifices', () {
      expect(classify(50, 50, best: true), MoveClass.best);
      expect(
        classify(50, 50, best: true, sacrifice: true),
        MoveClass.brilliant,
      );
    });

    test('small drops grade down through Great/Excellent/Good', () {
      expect(classify(50, 49), MoveClass.great);
      expect(classify(50, 47.5), MoveClass.excellent);
      expect(classify(50, 45), MoveClass.good);
    });

    test('bigger drops: Inaccuracy, Mistake, Blunder', () {
      expect(classify(50, 40), MoveClass.inaccuracy);
      expect(classify(50, 35), MoveClass.mistake);
      expect(classify(60, 25), MoveClass.blunder);
    });

    test('throwing away a winning game is a Miss, not a Blunder', () {
      expect(classify(85, 45), MoveClass.miss);
    });
  });

  group('moveAccuracy', () {
    test('no drop is 100, a huge drop is 0', () {
      expect(moveAccuracy(0), closeTo(100, 0.5));
      expect(moveAccuracy(100), 0);
    });

    test('a 20-point drop lands near 40', () {
      expect(moveAccuracy(20), closeTo(40, 3));
    });
  });

  group('isSacrifice', () {
    test('Bxf7+ gives the bishop to the king: a sacrifice shape', () {
      final position = Chess.fromSetup(
        Setup.parseFen(
          'r1bqk1nr/pppp1ppp/2n5/2b1p3/2B1P3/5N2/PPPP1PPP/RNBQK2R w KQkq - 4 4',
        ),
      );
      expect(isSacrifice(position, NormalMove.fromUci('c4f7')), isTrue);
    });

    test('a quiet developing move is not a sacrifice', () {
      expect(isSacrifice(Chess.initial, NormalMove.fromUci('g1f3')), isFalse);
    });
  });

  group('analyzeFen (expert engine)', () {
    test('finds the mate in one and scores it as mate', () {
      final (bestUci, score) = analyzeFen(
        'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 0 1',
      );
      expect(bestUci, 'h5f7');
      expect(score, greaterThan(99000));
    });

    test('a checkmated side to move scores as mated with no move', () {
      final (bestUci, score) = analyzeFen(
        'r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 0 4',
      );
      expect(bestUci, '');
      expect(score, -100000);
    });
  });

  group('buildAnalyses over a real game (scholar\'s mate)', () {
    const ucis = ['e2e4', 'e7e5', 'f1c4', 'b8c6', 'd1h5', 'g8f6', 'h5f7'];
    // Fabricated engine verdicts per position (best move, mover-POV cp).
    const evals = [
      PositionEval('e2e4', 20),
      PositionEval('e7e5', 15),
      PositionEval('f1c4', 25),
      PositionEval('b8c6', 20),
      PositionEval('d1h5', 30),
      PositionEval('d8f6', 10),
      PositionEval('h5f7', 100000),
      PositionEval('', -100000),
    ];

    List<MoveAnalysis> build() {
      final positions = <Position>[Chess.initial];
      for (final uci in ucis) {
        positions.add(positions.last.play(NormalMove.fromUci(uci)));
      }
      final sans = <String>[];
      for (var i = 0; i < ucis.length; i++) {
        sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
      }
      return buildAnalyses(
        positions: positions,
        sans: sans,
        ucis: ucis,
        evals: evals,
      );
    }

    test('Nf6 allowing mate is a blunder with the right best move', () {
      final analyses = build();
      final nf6 = analyses[5];
      expect(nf6.san, 'Nf6');
      expect(nf6.cls, MoveClass.blunder);
      expect(nf6.bestSan, 'Qf6');
    });

    test('Qxf7 is the best move and the final eval formats as M1', () {
      final analyses = build();
      expect(analyses[6].cls, MoveClass.best);
      expect(analyses[6].evalWhiteAfter, 100000);
      expect(formatEval(analyses[6].evalWhiteAfter), '#');
      expect(formatEval(99999), 'M1');
      expect(formatEval(-36), '-0.4');
      expect(formatEval(120), '+1.2');
    });
  });
}

void liveTests() {
  group('classifyPlayedMove (live strength)', () {
    test('Nf6 walking into mate is a blunder on f6', () async {
      final verdict = await classifyPlayedMove(
        fenBefore:
            'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3',
        uci: 'g8f6',
        fenAfter:
            'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
      );
      expect(verdict.cls, MoveClass.blunder);
      expect(verdict.badge, Square.f6);
    });

    test('the mating move is Best on f7', () async {
      final verdict = await classifyPlayedMove(
        fenBefore:
            'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 0 1',
        uci: 'h5f7',
        fenAfter:
            'r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 0 4',
      );
      expect(verdict.cls, MoveClass.best);
      expect(verdict.badge, Square.f7);
    });
  });
}
