import 'dart:io' as io;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/engine.dart';
import 'package:matewave/l10n.dart';
import 'package:matewave/main.dart';
import 'package:matewave/storage.dart';
import 'package:material_ui/material_ui.dart';

/// Renders every app window as a PNG under test/screenshots/ (run with
/// --update-goldens). Not a regression suite: a visual catalogue of the
/// app for design review, at a phone-like size with a real font loaded
/// (the default test font draws boxes).
/// True only on this dev machine, where the real fonts live; on CI the
/// catalogue skips itself instead of failing on missing files.
final bool _fontsReady =
    io.File(
      '/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf',
    ).existsSync() &&
    io.File(
      '/home/hatch/android-tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    ).existsSync();

void catalogue(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, body, skip: !_fontsReady);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    if (!_fontsReady) {
      return;
    }
    // flutter_test resolves each family+style to a single typeface, so
    // scripts that a phone covers by per-character fallback must be merged
    // into single files here (fontTools), or they render as boxes.
    Future<Uint8List?> merged(List<String> parts, String name) async {
      final out = io.File('${io.Directory.systemTemp.path}/$name');
      if (!await out.exists()) {
        final result = await io.Process.run('python3', [
          '-m',
          'fontTools.merge',
          '--output-file=${out.path}',
          ...parts,
        ]);
        if (result.exitCode != 0) {
          return null;
        }
      }
      return out.readAsBytes();
    }

    const noto = '/usr/share/fonts/truetype/noto';
    final loader = FontLoader('Roboto');
    // Every weight the app uses needs Arabic coverage in the SAME file:
    // a plain Latin Medium in the family would shadow the merged Bold for
    // w500/w600 Arabic runs. (Arabic ships only Regular/Bold here, so
    // Medium pairs with Arabic Regular and SemiBold with Arabic Bold.)
    for (final bytes in [
      await merged([
        '$noto/NotoSans-Regular.ttf',
        '$noto/NotoSansArabic-Regular.ttf',
      ], 'mw_roboto_ar_regular.ttf'),
      await merged([
        '$noto/NotoSans-Medium.ttf',
        '$noto/NotoSansArabic-Regular.ttf',
      ], 'mw_roboto_ar_medium.ttf'),
      await merged([
        '$noto/NotoSans-SemiBold.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ], 'mw_roboto_ar_semibold.ttf'),
      await merged([
        '$noto/NotoSans-Bold.ttf',
        '$noto/NotoSansArabic-Bold.ttf',
      ], 'mw_roboto_ar_bold.ttf'),
    ]) {
      if (bytes != null) {
        loader.addFont(Future.value(ByteData.view(bytes.buffer)));
      }
    }
    await loader.load();

    // The bundled Tifinagh font has no Latin glyphs or digits; merged with
    // Latin Noto it renders the way the phone's fallback shows it.
    final tifinagh = FontLoader('NotoTifinagh');
    final tifMerged = [
      await merged([
        'assets/fonts_tifinagh.ttf',
        '$noto/NotoSans-Regular.ttf',
      ], 'mw_tif_regular.ttf'),
      await merged([
        'assets/fonts_tifinagh.ttf',
        '$noto/NotoSans-Bold.ttf',
      ], 'mw_tif_bold.ttf'),
    ];
    if (tifMerged.every((b) => b == null)) {
      final plain = await io.File('assets/fonts_tifinagh.ttf').readAsBytes();
      tifinagh.addFont(Future.value(ByteData.view(plain.buffer)));
    } else {
      for (final bytes in tifMerged) {
        if (bytes != null) {
          tifinagh.addFont(Future.value(ByteData.view(bytes.buffer)));
        }
      }
    }
    await tifinagh.load();

    // The real Material Icons, so buttons and rows show their glyphs.
    final icons = FontLoader('MaterialIcons');
    final iconBytes =
        await io.File(
          '/home/hatch/android-tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes();
    icons.addFont(Future.value(ByteData.view(iconBytes.buffer)));
    await icons.load();

    // A saved game exists, so the home page shows its resume card too.
    final saved = SavedGame(
      movesUci: const ['e2e4', 'e7e5', 'g1f3', 'b8c6'],
      savedAt: DateTime(2026, 12, 9, 16, 42),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('matewave/storage'), (
          call,
        ) async {
          return call.method == 'load' ? saved.encode() : null;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('matewave/nearby'),
          (call) async => null,
        );
  });

  Widget themed(Widget home) => MaterialApp(
    theme: matewaveTheme,
    debugShowCheckedModeBanner: false,
    home: home,
  );

  Future<void> shoot(WidgetTester tester, Widget page, String name) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(page);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    // Widgets that appear only after async loads (the saved-game card)
    // bring images that can only decode in a real-async zone.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/$name.png'),
    );
  }

  catalogue('home', (tester) async {
    await shoot(tester, const MatewaveApp(), '01-home');
  });

  catalogue('local game mid-position', (tester) async {
    await shoot(
      tester,
      themed(
        const GamePage(
          resumeMoves: ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'a7a6'],
        ),
      ),
      '02-local-game',
    );
  });

  catalogue('save prompt', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        themed(const GamePage(resumeMoves: ['e2e4', 'e7e5', 'g1f3'])),
      );
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    await tester.tap(find.text('Menu'));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/03-save-prompt.png'),
    );
  });

  catalogue('result window', (tester) async {
    await shoot(
      tester,
      themed(const GamePage(resumeMoves: ['f2f3', 'e7e5', 'g2g4', 'd8h4'])),
      '04-result',
    );
  });

  catalogue('two phones lobby', (tester) async {
    await shoot(tester, themed(const LobbyPage()), '05-lobby');
  });

  catalogue('online game', (tester) async {
    await shoot(
      tester,
      themed(const OnlineGamePage(mySide: Side.white)),
      '06-online-game',
    );
  });

  catalogue('ai setup', (tester) async {
    await shoot(tester, themed(const AiSetupPage()), '07-ai-setup');
  });

  catalogue('home in Arabic', (tester) async {
    langNotifier.value = AppLang.ar;
    addTearDown(() => langNotifier.value = AppLang.en);
    await shoot(tester, const MatewaveApp(), '09-home-ar');
  });

  catalogue('home in Tamazight', (tester) async {
    langNotifier.value = AppLang.zgh;
    addTearDown(() => langNotifier.value = AppLang.en);
    await shoot(tester, const MatewaveApp(), '10-home-tam');
  });

  catalogue('local game in Arabic', (tester) async {
    langNotifier.value = AppLang.ar;
    addTearDown(() => langNotifier.value = AppLang.en);
    await shoot(
      tester,
      themed(
        const GamePage(
          resumeMoves: ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'a7a6'],
        ),
      ),
      '11-game-ar',
    );
  });

  catalogue('ai game', (tester) async {
    await shoot(
      tester,
      themed(const AiGamePage(humanSide: Side.white, level: AiLevel.hard)),
      '08-ai-game',
    );
  });
}
