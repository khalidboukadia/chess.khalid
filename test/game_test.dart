import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/game.dart';

Move uci(String u) => NormalMove.fromUci(u);

void main() {
  group('LocalGame', () {
    test('starts at the initial position with White to move', () {
      final game = LocalGame();
      expect(game.turn, Side.white);
      expect(game.sans, isEmpty);
      expect(game.lastMove, isNull);
      expect(game.canUndo, isFalse);
      expect(game.isGameOver, isFalse);
      expect(game.statusText, 'White to move');
    });

    test('plays legal moves and records SAN', () {
      final game = LocalGame();
      expect(game.play(uci('e2e4')), isTrue);
      expect(game.turn, Side.black);
      expect(game.sans, ['e4']);
      expect(game.lastMove, uci('e2e4'));
      expect(game.play(uci('e7e5')), isTrue);
      expect(game.sans, ['e4', 'e5']);
      expect(game.statusText, 'White to move');
    });

    test('rejects illegal moves without changing state', () {
      final game = LocalGame();
      expect(game.play(uci('e2e5')), isFalse);
      expect(game.play(uci('e7e5')), isFalse); // wrong side
      expect(game.sans, isEmpty);
      expect(game.turn, Side.white);
    });

    test('undo takes back one move at a time', () {
      final game = LocalGame();
      game.play(uci('e2e4'));
      game.play(uci('e7e5'));
      game.undo();
      expect(game.sans, ['e4']);
      expect(game.turn, Side.black);
      expect(game.lastMove, uci('e2e4'));
      game.undo();
      expect(game.sans, isEmpty);
      expect(game.canUndo, isFalse);
      expect(game.turn, Side.white);
    });

    test('a game round-trips through its UCI move list (saving)', () {
      final game = LocalGame();
      for (final m in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']) {
        expect(game.play(uci(m)), isTrue, reason: m);
      }
      expect(game.movesUci, ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']);
      final rebuilt = LocalGame.fromMoves(game.movesUci);
      expect(rebuilt.position.fen, game.position.fen);
      expect(rebuilt.sans, game.sans);
      expect(rebuilt.movesUci, game.movesUci);
    });

    test('restart clears the whole game', () {
      final game = LocalGame();
      game.play(uci('d2d4'));
      game.play(uci('d7d5'));
      game.restart();
      expect(game.sans, isEmpty);
      expect(game.position.fen, Chess.initial.fen);
    });

    test('castling works for White', () {
      final game = LocalGame();
      for (final m in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'f8c5']) {
        expect(game.play(uci(m)), isTrue, reason: m);
      }
      expect(game.play(uci('e1g1')), isTrue);
      expect(game.position.board.roleAt(Square.g1), Role.king);
      expect(game.position.board.roleAt(Square.f1), Role.rook);
      expect(game.sans.last, 'O-O');
    });

    test('en passant capture works', () {
      final game = LocalGame();
      for (final m in ['e2e4', 'a7a6', 'e4e5', 'd7d5']) {
        expect(game.play(uci(m)), isTrue, reason: m);
      }
      expect(game.play(uci('e5d6')), isTrue);
      expect(game.position.board.roleAt(Square.d6), Role.pawn);
      expect(game.position.board.roleAt(Square.d5), isNull);
      expect(game.sans.last, 'exd6');
    });

    test('promotion produces a queen', () {
      final game = LocalGame.fromPosition(
        Chess.fromSetup(Setup.parseFen('8/P7/8/8/8/8/k6K/8 w - - 0 1')),
      );
      expect(game.play(uci('a7a8q')), isTrue);
      expect(game.position.board.roleAt(Square.a8), Role.queen);
      // The new queen checks the black king down the open a-file.
      expect(game.sans.last, 'a8=Q+');
    });

    test("fool's mate is checkmate and Black wins", () {
      final game = LocalGame();
      for (final m in ['f2f3', 'e7e5', 'g2g4', 'd8h4']) {
        expect(game.play(uci(m)), isTrue, reason: m);
      }
      expect(game.isCheckmate, isTrue);
      expect(game.isGameOver, isTrue);
      expect(game.statusText, 'Checkmate · Black wins');
      expect(game.winner, Side.black);
      expect(game.isDraw, isFalse);
    });

    test('winner is null while the game is running', () {
      final game = LocalGame();
      game.play(uci('e2e4'));
      expect(game.winner, isNull);
      expect(game.isDraw, isFalse);
    });

    test('stalemate is detected as a draw', () {
      final game = LocalGame.fromPosition(
        Chess.fromSetup(Setup.parseFen('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1')),
      );
      expect(game.isStalemate, isTrue);
      expect(game.isGameOver, isTrue);
      expect(game.statusText, 'Stalemate · Draw');
      expect(game.winner, isNull);
      expect(game.isDraw, isTrue);
    });

    test('check is reported in the status', () {
      final game = LocalGame();
      for (final m in ['e2e4', 'e7e5', 'd1h5', 'b8c6', 'h5f7']) {
        expect(game.play(uci(m)), isTrue, reason: m);
      }
      // Qxf7+ — the black king is in check but can capture the queen.
      expect(game.isCheck, isTrue);
      expect(game.isCheckmate, isFalse);
      expect(game.statusText, 'Check · Black to move');
    });
  });
}
