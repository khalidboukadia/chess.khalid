import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/main.dart';
import 'package:material_ui/material_ui.dart';

Widget host(Widget child) {
  return MaterialApp(home: Scaffold(body: child));
}

void main() {
  testWidgets('a win shows WIN to the winner and LOSE to the loser',
      (tester) async {
    await tester.pumpWidget(host(ResultOverlay(
      winner: Side.white,
      reason: 'Checkmate',
      onRematch: () {},
      onDismiss: () {},
      onMenu: () {},
    )));
    await tester.pumpAndSettle();

    expect(find.text('You win!'), findsOneWidget);
    expect(find.text('You lose'), findsOneWidget);
    expect(find.text('White · Checkmate'), findsOneWidget);
    expect(find.text('Black · Checkmate'), findsOneWidget);
    expect(find.text('Rematch'), findsNWidgets(2));
  });

  testWidgets('a draw shows the DRAW card to both players', (tester) async {
    await tester.pumpWidget(host(ResultOverlay(
      winner: null,
      reason: 'Stalemate',
      onRematch: () {},
      onDismiss: () {},
      onMenu: () {},
    )));
    await tester.pumpAndSettle();

    expect(find.text('Draw'), findsNWidgets(2));
    expect(find.text('White · Stalemate'), findsOneWidget);
    expect(find.text('Black · Stalemate'), findsOneWidget);
  });

  testWidgets('rematch buttons call back', (tester) async {
    var rematches = 0;
    await tester.pumpWidget(host(ResultOverlay(
      winner: Side.black,
      reason: 'Checkmate',
      onRematch: () => rematches++,
      onDismiss: () {},
      onMenu: () {},
    )));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Rematch').first);
    expect(rematches, 1);
  });
}
