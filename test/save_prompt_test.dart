import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/main.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('save prompt offers save, discard and keep playing',
      (tester) async {
    var saves = 0, discards = 0, cancels = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SavePromptOverlay(
          moveCount: 17,
          onSave: () => saves++,
          onDiscard: () => discards++,
          onCancel: () => cancels++,
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Save this game?'), findsOneWidget);
    expect(find.text('17 moves played'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.tap(find.text("Don't save"));
    await tester.tap(find.text('Keep playing'));
    expect(saves, 1);
    expect(discards, 1);
    expect(cancels, 1);
  });
}
