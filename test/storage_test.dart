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

  test('history keeps at most 20, deleting two oldest at the cap', () {
    HistoryGame game(int n, {bool saved = false}) => HistoryGame(
      mode: 'local',
      result: 'white',
      movesUci: ['e2e4'],
      playedAt: DateTime(2026, 12, n),
      saved: saved,
    );
    // Newest first: 20 games -> two oldest (last two) deleted.
    final twenty = [for (var i = 20; i >= 1; i--) game(i)];
    final trimmed = GameHistory.trimHistory(twenty);
    expect(trimmed.length, 18);
    expect(trimmed.last.playedAt.day, 3);
    expect(GameHistory.trimHistory(twenty.sublist(0, 19)).length, 19);
    // Permanently saved games are never deleted.
    final withSaved = [for (var i = 20; i >= 1; i--) game(i, saved: i == 1)];
    final kept = GameHistory.trimHistory(withSaved);
    expect(kept.length, 18);
    expect(kept.any((g) => g.playedAt.day == 1 && g.saved), isTrue);
  });
}
