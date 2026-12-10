import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/analysis.dart';
import 'package:matewave/book.dart';

void main() {
  group('opening book (Lichess chess-openings dataset)', () {
    late Map<String, List<String>> book;

    setUpAll(() async {
      final bytes = await io.File('assets/openings.json.gz').readAsBytes();
      book = BookDb.parseBytes(bytes);
    });

    bool isBook(String fen, String uci) =>
        book[BookDb.keyOf(fen)]?.contains(uci) ?? false;

    test('the dataset loads with thousands of positions', () {
      expect(book.length, greaterThan(4000));
    });

    test('the Ruy Lopez line is book from start to finish', () {
      Position position = Chess.initial;
      for (final uci in ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6']) {
        expect(isBook(position.fen, uci), isTrue, reason: uci);
        position = position.play(NormalMove.fromUci(uci));
      }
    });

    test('the main line is book and an unlisted move is not', () {
      Position position = Chess.initial;
      for (final uci in ['e2e4', 'c7c5', 'g1f3', 'd7d6', 'd2d4']) {
        position = position.play(NormalMove.fromUci(uci));
      }
      expect(isBook(position.fen, 'c5d4'), isTrue); // the main line
      // By construction: some legal move from a book position is not
      // among its listed continuations.
      final listed = book[BookDb.keyOf(position.fen)] ?? const <String>[];
      final unlisted = <String>[
        for (final entry in position.legalMoves.entries)
          for (final to in entry.value.squares)
            NormalMove(from: entry.key, to: to).uci,
      ].where((uci) => !listed.contains(uci)).toList();
      expect(unlisted, isNotEmpty);
      expect(isBook(position.fen, unlisted.first), isFalse);
    });

    test('buildAnalyses marks theory moves as Book', () {
      const ucis = ['e2e4', 'e7e5', 'g1f3'];
      final positions = <Position>[Chess.initial];
      for (final uci in ucis) {
        positions.add(positions.last.play(NormalMove.fromUci(uci)));
      }
      final sans = <String>[];
      for (var i = 0; i < ucis.length; i++) {
        sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
      }
      // Neutral evals: every move is "best" by the numbers.
      final evals = List.generate(
        ucis.length + 1,
        (i) => PositionEval(ucis[i < ucis.length ? i : i - 1], 20),
      );
      final analyses = buildAnalyses(
        positions: positions,
        sans: sans,
        ucis: ucis,
        evals: evals,
        isBook: isBook,
      );
      expect(analyses.every((a) => a.cls == MoveClass.book), isTrue);
    });

    test('a blunder in the opening stays a blunder, not Book', () {
      const ucis = ['e2e4', 'e7e5', 'd1h5'];
      final positions = <Position>[Chess.initial];
      for (final uci in ucis) {
        positions.add(positions.last.play(NormalMove.fromUci(uci)));
      }
      final sans = <String>[];
      for (var i = 0; i < ucis.length; i++) {
        sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
      }
      final evals = <PositionEval>[
        const PositionEval('e2e4', 20),
        const PositionEval('e7e5', 20),
        const PositionEval('g1f3', 20),
        // After Qh5 the side to move (Black) is winning big in this
        // fabricated verdict: Qh5 is a blunder.
        const PositionEval('e5e4', 900),
      ];
      final analyses = buildAnalyses(
        positions: positions,
        sans: sans,
        ucis: ucis,
        evals: evals,
        isBook: isBook,
      );
      expect(analyses[2].cls, isNot(MoveClass.book));
    });
  });

  group('Lichess flair icons', () {
    test('every class icon asset exists in the bundle', () {
      for (final cls in MoveClass.values) {
        final asset = classIconAsset(cls);
        if (asset == null) {
          continue;
        }
        expect(io.File(asset).existsSync(), isTrue, reason: asset);
      }
    });

    test('book has no board badge but has an icon', () {
      expect(boardSymbol(MoveClass.book), isNull);
      expect(classIconAsset(MoveClass.book), 'assets/flair/book.png');
    });
  });
}
