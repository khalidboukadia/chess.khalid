import 'package:chessground/chessground.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/main.dart';

void main() {
  testWidgets('home shows the Local Chess card and opens the board',
      (tester) async {
    await tester.pumpWidget(const MatewaveApp());
    await tester.pumpAndSettle();

    expect(find.text('Local Chess'), findsOneWidget);
    expect(find.text('Face to face on one screen'), findsOneWidget);

    await tester.tap(find.text('Local Chess'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(find.byType(Chessboard), findsOneWidget);
    expect(find.text('White'), findsOneWidget);
    expect(find.text('Black'), findsOneWidget);
  });
}
