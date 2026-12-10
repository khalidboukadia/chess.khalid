import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/board_effects.dart';
import 'package:material_ui/material_ui.dart';

Widget markers({
  Side? winner = Side.white,
  KingOutcome outcome = KingOutcome.checkmate,
}) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 360,
          height: 360,
          child: KingResultMarkers(
            boardSize: 360,
            orientation: Side.white,
            whiteKing: Square.e1,
            blackKing: Square.e8,
            winner: winner,
            outcome: outcome,
            winnerLabel: 'Winner',
            loserLabel: 'Checkmate',
            drawLabel: 'Draw',
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('squareRect', () {
    test('white orientation: a1 bottom-left, h8 top-right', () {
      expect(
        squareRect(Square.a1, 800, Side.white),
        const Rect.fromLTWH(0, 700, 100, 100),
      );
      expect(
        squareRect(Square.h8, 800, Side.white),
        const Rect.fromLTWH(700, 0, 100, 100),
      );
      expect(
        squareRect(Square.e4, 800, Side.white),
        const Rect.fromLTWH(400, 400, 100, 100),
      );
    });

    test('black orientation flips both axes', () {
      expect(
        squareRect(Square.a1, 800, Side.black),
        const Rect.fromLTWH(700, 0, 100, 100),
      );
      expect(
        squareRect(Square.h8, 800, Side.black),
        const Rect.fromLTWH(0, 700, 100, 100),
      );
    });
  });

  group('qualityTintScheme', () {
    test('no colour keeps the plain brown scheme', () {
      expect(qualityTintScheme(null), ChessboardColorScheme.brown);
    });

    test('a class colour tints the last-move highlight', () {
      const blunder = Color(0xFFDF5353);
      final scheme = qualityTintScheme(blunder);
      expect(scheme.lastMove.solidColor, blunder.withValues(alpha: 0.55));
      // Everything else stays the brown board.
      expect(scheme.lightSquare, ChessboardColorScheme.brown.lightSquare);
      expect(scheme.darkSquare, ChessboardColorScheme.brown.darkSquare);
    });
  });

  group('KingResultMarkers', () {
    testWidgets('big pills first, then corner badges stay', (tester) async {
      await tester.pumpWidget(markers());
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('king-pill-white')), findsOneWidget);
      expect(find.byKey(const ValueKey('king-pill-black')), findsOneWidget);
      expect(find.text('Winner'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      expect(find.byKey(const ValueKey('king-badge-white')), findsNothing);

      await tester.pump(const Duration(milliseconds: 1600));
      expect(find.byKey(const ValueKey('king-pill-white')), findsNothing);
      expect(find.byKey(const ValueKey('king-pill-black')), findsNothing);
      expect(find.byKey(const ValueKey('king-badge-white')), findsOneWidget);
      expect(find.byKey(const ValueKey('king-badge-black')), findsOneWidget);
    });

    testWidgets('a draw marks both kings 1/2', (tester) async {
      await tester.pumpWidget(markers(winner: null, outcome: KingOutcome.draw));
      await tester.pump(const Duration(milliseconds: 2000));
      expect(find.text('1/2'), findsNWidgets(2));
      expect(find.byKey(const ValueKey('king-badge-white')), findsOneWidget);
      expect(find.byKey(const ValueKey('king-badge-black')), findsOneWidget);
    });
  });
}
