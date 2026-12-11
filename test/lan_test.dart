import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/main.dart';
import 'package:matewave/lan.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  group('lan wire protocol', () {
    test('moves round-trip through encode/parse', () {
      final wire = encodeMoves(['e2e4', 'e7e5', 'g1f3']);
      expect(wire, 'moves:e2e4,e7e5,g1f3');
      final parsed = parseLanMessage(wire);
      expect(parsed, isA<MovesMessage>());
      expect((parsed as MovesMessage).movesUci, ['e2e4', 'e7e5', 'g1f3']);
    });

    test('an empty move list is a valid state message', () {
      final parsed = parseLanMessage('moves:');
      expect(parsed, isA<MovesMessage>());
      expect((parsed as MovesMessage).movesUci, isEmpty);
    });

    test('control messages parse, garbage does not', () {
      expect(parseLanMessage('resign'), isA<ResignMessage>());
      expect(parseLanMessage('restart'), isA<RestartMessage>());
      expect(parseLanMessage('bye'), isA<ByeMessage>());
      expect(parseLanMessage('hello'), isNull);
      expect(parseLanMessage(''), isNull);
    });
  });

  test('host and guest exchange moves over a real socket', () async {
    final host = LanBridge();
    final guest = LanBridge();
    addTearDown(host.stopAll);
    addTearDown(guest.stopAll);

    final hostConnected = host.events
        .firstWhere((e) => e.type == 'connected')
        .timeout(const Duration(seconds: 5));
    final guestPayload = guest.events
        .firstWhere((e) => e.type == 'payload')
        .timeout(const Duration(seconds: 5));

    await host.startHost('Host (White)');
    await guest.connectToAddress('127.0.0.1');
    await hostConnected;

    await host.send(const MovesMessage(['e2e4', 'e7e5']));
    final payload = await guestPayload;
    expect(payload.text, 'moves:e2e4,e7e5');
  });

  test('spectator receives relayed moves', () async {
    final host = LanBridge();
    final guest = LanBridge();
    final spectator = LanBridge();
    addTearDown(() async {
      await host.stopAll();
      await guest.stopAll();
      await spectator.stopAll();
    });
    final watched = spectator.events
        .firstWhere((e) => e.type == 'payload')
        .timeout(const Duration(seconds: 5));
    await host.startHost('Host (White)');
    await guest.connectToAddress('127.0.0.1');
    await spectator.connectToAddress('127.0.0.1', spectator: true);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    await guest.send(const MovesMessage(['e2e4']));
    final payload = await watched;
    expect(payload.text, 'moves:e2e4');
  });

  test('beacon payload parses', () {
    expect(parseBeacon('chesskhalid|Beacon Host|47474'), (
      'Beacon Host',
      47474,
    ));
    expect(parseBeacon('chesskhalid?'), isNull);
    expect(parseBeacon('other|x|1'), isNull);
  });

  testWidgets('lobby offers host and join', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LobbyPage()));
    await tester.pump();
    expect(find.text('Host a game · play White'), findsOneWidget);
    expect(find.text('Join a game · play Black'), findsOneWidget);
    expect(find.text('Two phones'), findsWidgets);
  });
}
