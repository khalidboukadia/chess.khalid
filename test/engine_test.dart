import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/engine.dart';

Position fromFen(String fen) => Chess.fromSetup(Setup.parseFen(fen));

void main() {
  group('ChessEngine', () {
    test('finds a mate in one', () {
      // Scholar's-mate pattern: more than one move mates here, so assert
      // the outcome (checkmate), not one specific move.
      final position = fromFen(
        'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 0 1',
      );
      final pick = ChessEngine().bestMove(position, AiLevel.medium);
      expect(pick, isNotNull);
      expect(pick!.score, greaterThan(90000), reason: 'mate score');
      expect(position.play(pick.move).isCheckmate, isTrue);
    });

    test('takes a hanging queen', () {
      final position = fromFen('8/8/8/3q4/4P3/8/8/4K2k w - - 0 1');
      final pick = ChessEngine().bestMove(position, AiLevel.medium);
      expect(pick?.move.uci, 'e4d5');
    });

    test('promotes to a queen', () {
      final position = fromFen('8/P7/8/8/8/8/k6K/8 w - - 0 1');
      final pick = ChessEngine().bestMove(position, AiLevel.medium);
      expect(pick?.move.uci, 'a7a8q');
    });

    test('returns a legal move in the starting position', () {
      final position = Chess.initial;
      for (final level in AiLevel.values) {
        final pick = ChessEngine().bestMove(position, level);
        expect(pick, isNotNull, reason: '$level');
        expect(position.isLegal(pick!.move), isTrue, reason: '$level');
      }
    });

    test('the isolate entry point answers with UCI', () {
      final uci = bestMoveUciForFen(
        ('8/8/8/3q4/4P3/8/8/4K2k w - - 0 1', AiLevel.medium.index),
      );
      expect(uci, 'e4d5');
    });
  });
}
