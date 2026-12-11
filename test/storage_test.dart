import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/storage.dart';

void main() {
  group('SavedGame', () {
    test('encode/decode round-trips', () {
      final saved = SavedGame(
        movesUci: const ['e2e4', 'e7e5', 'g1f3'],
        savedAt: DateTime(2026, 12, 8, 19, 30),
      );
      final back = SavedGame.decode(saved.encode());
      expect(back, isNotNull);
      expect(back!.movesUci, saved.movesUci);
      expect(back.savedAt, saved.savedAt);
      expect(back.moveCount, 3);
      expect(back.toGame().sans, ['e4', 'e5', 'Nf3']);
    });

    test('decode rejects empty or corrupt data', () {
      expect(SavedGame.decode(null), isNull);
      expect(SavedGame.decode(''), isNull);
      expect(SavedGame.decode('not json'), isNull);
      expect(SavedGame.decode('{"moves":[],"savedAt":"2026-12-08"}'), isNull);
    });
  });

  test('history keeps at most 10, deleting two oldest at the cap', () {
    HistoryGame game(int n) => HistoryGame(
      mode: 'local',
      result: 'white',
      movesUci: ['e2e4'],
      playedAt: DateTime(2026, 12, n),
    );
    // Newest first: 10 games -> two oldest (last two) deleted.
    final ten = [for (var i = 10; i >= 1; i--) game(i)];
    final trimmed = GameHistory.trimHistory(ten);
    expect(trimmed.length, 8);
    expect(trimmed.last.playedAt.day, 3);
    expect(GameHistory.trimHistory(ten.sublist(0, 9)).length, 9);
  });
}
