import 'dart:convert';
import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/puzzles.dart';

Puzzle fabricated() => const Puzzle(
  id: 'test1',
  fen: 'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3',
  moves: ['g8f6', 'h5f7'],
  rating: 600,
  level: 0,
  type: 'mateIn1',
);

void main() {
  group('bundled puzzle bank', () {
    late List<Puzzle> bank;

    setUpAll(() async {
      final raw = await io.File('assets/puzzles.json.gz').readAsBytes();
      final decoded = jsonDecode(utf8.decode(io.gzip.decode(raw)));
      bank =
          (decoded['puzzles'] as List<dynamic>)
              .map((e) => Puzzle.fromJson(e as Map<String, dynamic>))
              .toList();
    });

    test('holds exactly 5000 unique puzzles', () {
      expect(bank.length, 5000);
      expect(bank.map((p) => p.id).toSet().length, 5000);
    });

    test('every level x tactic cell holds at least 100 puzzles', () {
      for (var level = 0; level < 3; level++) {
        for (final type in puzzleTypeKeys) {
          final n = PuzzleBank.countFor(bank, level: level, type: type);
          expect(n, greaterThanOrEqualTo(100), reason: 'level $level $type');
        }
      }
      expect(PuzzleBank.countFor(bank, level: 0), 1667);
      expect(PuzzleBank.countFor(bank, level: 1), 1667);
      expect(PuzzleBank.countFor(bank, level: 2), 1666);
    });

    test('every puzzle line is fully legal and mates end in mate', () {
      for (final puzzle in bank) {
        Position position = Chess.fromSetup(Setup.parseFen(puzzle.fen));
        expect(puzzle.moves.length, greaterThanOrEqualTo(2));
        for (final uci in puzzle.moves) {
          final move = NormalMove.fromUci(uci);
          expect(
            position.isLegal(move),
            isTrue,
            reason: '${puzzle.id}: $uci illegal',
          );
          position = position.play(move);
        }
        if (puzzle.type == 'mateIn1' ||
            puzzle.type == 'mateIn2' ||
            puzzle.type == 'checkmate') {
          expect(position.isCheckmate, isTrue, reason: puzzle.id);
        }
      }
    });
  });

  group('puzzle session', () {
    test('setup move is applied and the solver plays the other side', () {
      final session = PuzzleSession(fabricated());
      expect(session.solverSide, Side.white);
      expect(session.isSolved, isFalse);
      expect(session.expectedUci, 'h5f7');
      expect(session.step, 1);
    });

    test('a wrong move is rejected and changes nothing', () {
      final session = PuzzleSession(fabricated());
      final fenBefore = session.position.fen;
      expect(session.tryMove(NormalMove.fromUci('h5e5')), isFalse);
      expect(session.position.fen, fenBefore);
      expect(session.isSolved, isFalse);
    });

    test('the mating move solves the puzzle', () {
      final session = PuzzleSession(fabricated());
      expect(session.tryMove(NormalMove.fromUci('h5f7')), isTrue);
      expect(session.isSolved, isTrue);
      expect(session.position.isCheckmate, isTrue);
    });

    test('opponent replies are auto-played between solver moves', () {
      // Real Lichess format: the FEN is before the opponent's setup
      // move (…Nf6), then the solver (White) plays Bxf7+, the scripted
      // Ke7 reply follows, and Qg5 ends the line.
      const puzzle = Puzzle(
        id: 'test2',
        fen:
            'r1bqkbnr/pppp1ppp/2n5/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 3 3',
        moves: ['g8f6', 'c4f7', 'e8e7', 'h5g5'],
        rating: 900,
        level: 0,
        type: 'fork',
      );
      final session = PuzzleSession(puzzle);
      expect(session.solverSide, Side.white);
      expect(session.expectedUci, 'c4f7');
      expect(session.tryMove(NormalMove.fromUci('c4f7')), isTrue);
      expect(session.step, 3);
      expect(session.expectedUci, 'h5g5');
      expect(session.tryMove(NormalMove.fromUci('h5g5')), isTrue);
      expect(session.isSolved, isTrue);
    });
  });
}
