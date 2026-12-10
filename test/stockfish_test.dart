import 'dart:io' as io;

import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/stockfish.dart';

void main() {
  group('UCI score parsing', () {
    test('centipawn scores pass through', () {
      expect(
        parseInfoScore(
          'info depth 22 seldepth 31 multipv 1 score cp 39 nodes 1606640 pv g7g6',
        ),
        39,
      );
      expect(parseInfoScore('info depth 10 score cp -128 pv a7a6'), -128);
    });

    test('mate scores map onto the app convention', () {
      expect(parseInfoScore('info depth 30 score mate 1 pv h5f7'), 99999);
      expect(parseInfoScore('info depth 30 score mate 3 pv h5f7'), 99997);
      expect(parseInfoScore('info depth 30 score mate -2 pv h5f7'), -99998);
      expect(parseInfoScore('info depth 30 score mate 0 pv h5f7'), -100000);
    });

    test('lines without a score return null', () {
      expect(
        parseInfoScore('info depth 22 currmove f8a3 currmovenumber 27'),
        isNull,
      );
      expect(parseInfoScore('bestmove g7g6 ponder h5f3'), isNull);
    });
  });

  group('real engine (local desktop build)', () {
    const localBin =
        '/home/hatch/workspace/stockfish/Stockfish-sf_13/src/stockfish';

    test('finds the mate in 1 and reports a mate score', () async {
      if (!io.File(localBin).existsSync()) {
        // No desktop engine on this machine (e.g. CI): the UCI client
        // is covered by the parser tests and on-device use.
        return;
      }
      StockfishEngine.debugPathOverride = localBin;
      addTearDown(() => StockfishEngine.debugPathOverride = null);
      final result = await StockfishEngine.evaluate(
        'r1bqkbnr/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4',
        moveTimeMs: 400,
      );
      expect(result, isNotNull);
      expect(result!.$1, 'h5f7');
      expect(result.$2, greaterThan(90000));
    }, timeout: const Timeout(Duration(seconds: 60)));
  });
}
