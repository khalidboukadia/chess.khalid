import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/sound.dart';

void main() {
  group('BoardSound.forSan (Lichess sets, non-final moves)', () {
    test('a quiet move plays the move sound', () {
      expect(BoardSound.forSan('e4'), 'move');
      expect(BoardSound.forSan('Nf3'), 'move');
    });

    test('castling plays the chess.com castle sound', () {
      expect(BoardSound.forSan('O-O'), 'castle');
      expect(BoardSound.forSan('O-O-O'), 'castle');
      expect(BoardSound.forSan('O-O+'), 'castle');
    });

    test('a capture plays the capture sound', () {
      expect(BoardSound.forSan('exd5'), 'capture');
      expect(BoardSound.forSan('Nxe5'), 'capture');
    });

    test('promotion plays as a move, capture-promotion as a capture', () {
      expect(BoardSound.forSan('e8=Q'), 'move');
      expect(BoardSound.forSan('exd8=Q'), 'capture');
    });

    test('check plays the check sound (owner-supplied chess.com file)', () {
      expect(BoardSound.forSan('Bb5+'), 'check');
      expect(BoardSound.forSan('Qh5+'), 'check');
    });

    test('a checking capture plays check, not capture', () {
      expect(BoardSound.forSan('Qxf7+'), 'check');
      expect(BoardSound.forSan('exd8=Q+'), 'check');
    });
  });

  group('BoardSound.endSound (owner-picked win/lose/draw set)', () {
    test('a draw for everyone', () {
      expect(
        BoardSound.endSound(winner: null, perspective: Side.white),
        'draw',
      );
      expect(BoardSound.endSound(winner: null, perspective: null), 'draw');
    });

    test('local mode has no perspective: a decisive end plays win', () {
      expect(BoardSound.endSound(winner: Side.black, perspective: null), 'win');
    });

    test('win and lose follow the perspective side', () {
      expect(
        BoardSound.endSound(winner: Side.white, perspective: Side.white),
        'win',
      );
      expect(
        BoardSound.endSound(winner: Side.black, perspective: Side.white),
        'lose',
      );
      expect(
        BoardSound.endSound(winner: Side.white, perspective: Side.black),
        'lose',
      );
    });
  });
}
