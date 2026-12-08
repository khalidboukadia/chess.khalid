import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/sound.dart';

void main() {
  group('BoardSound.forSan (Lichess standard set)', () {
    test('a quiet move plays the move sound', () {
      expect(BoardSound.forSan('e4', gameOver: false), 'move');
      expect(BoardSound.forSan('Nf3', gameOver: false), 'move');
    });

    test('castling plays the move sound (no dedicated file in the set)', () {
      expect(BoardSound.forSan('O-O', gameOver: false), 'move');
      expect(BoardSound.forSan('O-O-O', gameOver: false), 'move');
    });

    test('a capture plays the capture sound', () {
      expect(BoardSound.forSan('exd5', gameOver: false), 'capture');
      expect(BoardSound.forSan('Nxe5', gameOver: false), 'capture');
    });

    test('promotion plays as a move, capture-promotion as a capture', () {
      expect(BoardSound.forSan('e8=Q', gameOver: false), 'move');
      expect(BoardSound.forSan('exd8=Q', gameOver: false), 'capture');
    });

    test('check is silent, exactly as the set aliases it to Silence', () {
      expect(BoardSound.forSan('Qxf7+', gameOver: false), isNull);
      expect(BoardSound.forSan('Bb5+', gameOver: false), isNull);
    });

    test('any game-ending move plays the end (generic notify) sound', () {
      expect(BoardSound.forSan('Qh4#', gameOver: true), 'end');
      expect(BoardSound.forSan('Kg1', gameOver: true), 'end');
    });
  });
}
