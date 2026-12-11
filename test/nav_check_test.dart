import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/analysis.dart';
import 'package:matewave/l10n.dart';
import 'package:dartchess/dartchess.dart';

void main() {
  testWidgets('analysis nav arrows move the right way EN and AR', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    const ucis = ['e2e4', 'e7e5', 'f1c4', 'b8c6', 'd1h5', 'g8f6', 'h5f7'];
    const sans = ['e4', 'e5', 'Bc4', 'Nc6', 'Qh5', 'Nf6', 'Qxf7#'];
    final evals = List.filled(8, const PositionEval('', 0));
    final positions = <Position>[Chess.initial];
    for (final uci in ucis) {
      positions.add(positions.last.play(NormalMove.fromUci(uci)));
    }
    final analyses = buildAnalyses(
      positions: positions,
      sans: sans,
      ucis: ucis,
      evals: evals,
      isBook: (_, __) => false,
    );
    for (final lang in [AppLang.en, AppLang.ar]) {
      langNotifier.value = lang;
      await tester.pumpWidget(
        MaterialApp(
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(0.7)),
                child: child!,
              ),
          home: Directionality(
            textDirection: lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
            child: AnalysisPage(
              movesUci: ucis,
              precomputedAnalyses: analyses,
              precomputedEvals: evals,
            ),
          ),
        ),
      );
      await tester.pump();
      // Start at first move via move list tap.
      await tester.tap(find.text('e4').first);
      await tester.pump();
      expect(find.textContaining('e4 ·'), findsWidgets);
      // Next arrow: EN chevron_right, AR chevron_left.
      final nextIcon = lang.isRtl ? Icons.chevron_left : Icons.chevron_right;
      await tester.tap(find.byIcon(nextIcon));
      await tester.pump();
      expect(
        find.textContaining('e5 ·'),
        findsWidgets,
        reason: 'next in $lang',
      );
      final prevIcon = lang.isRtl ? Icons.chevron_right : Icons.chevron_left;
      await tester.tap(find.byIcon(prevIcon));
      await tester.pump();
      expect(
        find.textContaining('e4 ·'),
        findsWidgets,
        reason: 'prev in $lang',
      );
    }
    langNotifier.value = AppLang.en;
  });
}
