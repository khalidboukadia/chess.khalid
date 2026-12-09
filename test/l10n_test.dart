import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/l10n.dart';
import 'package:matewave/main.dart';

void main() {
  tearDown(() => langNotifier.value = AppLang.en);

  test('every key resolves in all three languages', () {
    // Probe a spread of keys across screens; a missing translation falls
    // back to the key itself, which must never happen.
    const keys = [
      'localChess',
      'twoPhones',
      'playVsAi',
      'menu',
      'yourTurn',
      'checkmate',
      'startGame',
      'waitingHost',
      'discardSaved',
    ];
    for (final lang in AppLang.values) {
      langNotifier.value = lang;
      for (final key in keys) {
        expect(tr(key), isNot(key), reason: '$key missing in $lang');
        expect(tr(key), isNotEmpty);
      }
    }
  });

  test('the three languages really differ', () {
    langNotifier.value = AppLang.en;
    final en = tr('localChess');
    langNotifier.value = AppLang.ar;
    final ar = tr('localChess');
    langNotifier.value = AppLang.zgh;
    final zgh = tr('localChess');
    expect(en, 'Local Chess');
    expect(ar, 'شطرنج محلي');
    expect(zgh, contains('ⵛⵟⵕⵏⵊ'));
    expect(AppLang.ar.isRtl, isTrue);
    expect(AppLang.zgh.isRtl, isFalse);
  });

  testWidgets('home page follows the language switcher state', (tester) async {
    langNotifier.value = AppLang.ar;
    await tester.pumpWidget(const MatewaveApp());
    await tester.pumpAndSettle();
    expect(find.text('شطرنج محلي'), findsOneWidget);
    expect(find.text('هاتفان'), findsOneWidget);

    langNotifier.value = AppLang.zgh;
    await tester.pumpAndSettle();
    expect(find.text('ⵛⵟⵕⵏⵊ ⴰⴷⵖⴰⵔⴰⵏ'), findsOneWidget);
  });
}
