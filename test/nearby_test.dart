import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/main.dart';
import 'package:matewave/nearby.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('nearby wire protocol', () {
    test('moves round-trip through encode/parse', () {
      final wire = encodeMoves(['e2e4', 'e7e5', 'g1f3']);
      expect(wire, 'moves:e2e4,e7e5,g1f3');
      final parsed = parseNearbyMessage(wire);
      expect(parsed, isA<MovesMessage>());
      expect(
        (parsed as MovesMessage).movesUci,
        ['e2e4', 'e7e5', 'g1f3'],
      );
    });

    test('an empty move list is a valid state message', () {
      final parsed = parseNearbyMessage('moves:');
      expect(parsed, isA<MovesMessage>());
      expect((parsed as MovesMessage).movesUci, isEmpty);
    });

    test('control messages parse, garbage does not', () {
      expect(parseNearbyMessage('resign'), isA<ResignMessage>());
      expect(parseNearbyMessage('restart'), isA<RestartMessage>());
      expect(parseNearbyMessage('bye'), isA<ByeMessage>());
      expect(parseNearbyMessage('hello'), isNull);
      expect(parseNearbyMessage(''), isNull);
    });
  });

  testWidgets('lobby offers host and join', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: LobbyPage()),
    );
    await tester.pump();
    expect(find.text('Host a game · play White'), findsOneWidget);
    expect(find.text('Join a game · play Black'), findsOneWidget);
    expect(find.text('Two phones'), findsWidgets);
  });
}
