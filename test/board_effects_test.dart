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
    test('no colour keeps the brown scheme with chess.com premove red', () {
      final scheme = qualityTintScheme(null);
      expect(scheme.validPremoves, premoveColor);
      expect(scheme.lastMove, ChessboardColorScheme.brown.lastMove);
      expect(scheme.lightSquare, ChessboardColorScheme.brown.lightSquare);
    });

    test('a class colour hides the last-move highlight (tint is drawn '
        'through squareHighlights instead)', () {
      const blunder = Color(0xFFDF5353);
      final scheme = qualityTintScheme(blunder);
      expect(scheme.lastMove.solidColor, const Color(0x00000000));
      // Everything else stays the brown board.
      expect(scheme.lightSquare, ChessboardColorScheme.brown.lightSquare);
      expect(scheme.darkSquare, ChessboardColorScheme.brown.darkSquare);
      final highlights = qualityTintHighlights(
        kingSquares: {Square.e2, Square.e4},
        rookSquares: {Square.a1},
        color: blunder,
      );
      expect(
        highlights[Square.e4]!.solidColor,
        blunder.withValues(alpha: 0.55),
      );
      // Rook squares get their own colour, not the class colour.
      expect(
        highlights[Square.a1]!.solidColor,
        rookTintColor.withValues(alpha: 0.55),
      );
    });
  });

  group('moveDisplaySquares / displayLastMove (castling)', () {
    // Position where both sides can castle either way.
    final position = Chess.fromSetup(
      Setup.parseFen('r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQkq - 0 1'),
    );

    test('kingside: badge on g1, tint covers king and rook squares', () {
      final squares = moveDisplaySquares(position, NormalMove.fromUci('e1h1'));
      expect(squares.badge, Square.g1);
      expect(squares.kingTint, {Square.e1, Square.g1});
      expect(squares.rookTint, {Square.h1, Square.f1});
    });

    test('queenside: badge on c1, tint covers king and rook squares', () {
      final squares = moveDisplaySquares(position, NormalMove.fromUci('e1a1'));
      expect(squares.badge, Square.c1);
      expect(squares.kingTint, {Square.e1, Square.c1});
      expect(squares.rookTint, {Square.a1, Square.d1});
    });

    test('a normal move badges and tints from/to', () {
      final squares = moveDisplaySquares(
        Chess.initial,
        NormalMove.fromUci('e2e4'),
      );
      expect(squares.badge, Square.e4);
      expect(squares.kingTint, {Square.e2, Square.e4});
      expect(squares.rookTint, isEmpty);
    });

    test('displayLastMove shows the king pair for castling only', () {
      expect(
        displayLastMove(NormalMove.fromUci('e8a8'), 'O-O-O'),
        NormalMove.fromUci('e8c8'),
      );
      expect(
        displayLastMove(NormalMove.fromUci('e1h1'), 'O-O'),
        NormalMove.fromUci('e1g1'),
      );
      expect(
        displayLastMove(NormalMove.fromUci('e2e4'), 'e4'),
        NormalMove.fromUci('e2e4'),
      );
      expect(displayLastMove(null, null), isNull);
    });
  });

  group('IllegalMoveDetector', () {
    final own = {Square.e2, Square.g1};
    final valid = <Square, Set<Square>>{
      Square.e2: {Square.e3, Square.e4},
      Square.g1: {Square.f3, Square.h3},
    };

    test('dragging a piece onto an illegal square fires once', () {
      final d = IllegalMoveDetector();
      expect(
        d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid),
        isFalse,
      );
      expect(d.onPointerUp(Square.e5), isTrue);
      // The next plain tap does not re-fire.
      expect(
        d.onTouchDown(Square.e5, ownPieces: own, validMoves: valid),
        isFalse,
      );
      expect(d.onPointerUp(Square.e5), isFalse);
    });

    test('dragging onto a legal square is silent', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      expect(d.onPointerUp(Square.e4), isFalse);
    });

    test('tap-select then tap an illegal square fires', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      expect(d.onPointerUp(Square.e2), isFalse); // selected
      expect(
        d.onTouchDown(Square.d5, ownPieces: own, validMoves: valid),
        isTrue,
      );
    });

    test('tap-select then tap a legal square is silent', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      d.onPointerUp(Square.e2);
      expect(
        d.onTouchDown(Square.e4, ownPieces: own, validMoves: valid),
        isFalse,
      );
    });

    test('switching selection to another own piece is silent', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      d.onPointerUp(Square.e2);
      expect(
        d.onTouchDown(Square.g1, ownPieces: own, validMoves: valid),
        isFalse,
      );
      expect(d.onPointerUp(Square.g1), isFalse);
      // Now g1 is selected; an illegal tap fires for it.
      expect(
        d.onTouchDown(Square.g3, ownPieces: own, validMoves: valid),
        isTrue,
      );
    });

    test('tapping the selected piece again deselects silently', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      d.onPointerUp(Square.e2);
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      expect(d.onPointerUp(Square.e2), isFalse);
      expect(
        d.onTouchDown(Square.d5, ownPieces: own, validMoves: valid),
        isFalse,
      );
    });

    test('not your turn: nothing fires', () {
      final d = IllegalMoveDetector();
      expect(
        d.onTouchDown(Square.e7, ownPieces: const {}, validMoves: const {}),
        isFalse,
      );
      expect(d.onPointerUp(Square.e5), isFalse);
    });

    test('releasing off the board is silent', () {
      final d = IllegalMoveDetector();
      d.onTouchDown(Square.e2, ownPieces: own, validMoves: valid);
      expect(d.onPointerUp(null), isFalse);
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
