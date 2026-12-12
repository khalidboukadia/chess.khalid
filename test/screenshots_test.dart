import 'dart:io' as io;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:matewave/analysis.dart';
import 'package:matewave/board_effects.dart';
import 'package:matewave/board_entry.dart';
import 'package:matewave/book.dart';
import 'package:matewave/engine.dart';
import 'package:matewave/l10n.dart';
import 'package:matewave/main.dart';
import 'package:matewave/puzzle_journey.dart';
import 'package:matewave/puzzles.dart';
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

    // The app's own bundled fonts, exactly as shipped.
    final alphazet = FontLoader('Alphazet');
    for (final path in [
      'assets/fonts_alphazet_light.ttf',
      'assets/fonts_alphazet_semibold.ttf',
    ]) {
      final bytes = await io.File(path).readAsBytes();
      alphazet.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await alphazet.load();
    final ramis = FontLoader('RamisArabic');
    final ramisBytes = await io.File('assets/fonts_ramis.otf').readAsBytes();
    ramis.addFont(Future.value(ByteData.view(ramisBytes.buffer)));
    await ramis.load();

    // The real Material Icons, so buttons and rows show their glyphs.
    final icons = FontLoader('MaterialIcons');
    final iconBytes =
        await io.File(
          '/home/hatch/android-tools/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
        ).readAsBytes();
    icons.addFont(Future.value(ByteData.view(iconBytes.buffer)));
    await icons.load();

    // Symbols coverage (★ ✓ ✕) for the analysis glyphs: DejaVu stands
    // in for the Noto Sans Symbols family devices ship with.
    final dejavu = io.File('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf');
    if (dejavu.existsSync()) {
      final symbols = FontLoader('Noto Sans Symbols');
      symbols.addFont(
        Future.value(ByteData.view((await dejavu.readAsBytes()).buffer)),
      );
      await symbols.load();
    }

    // A saved game exists, so the home page shows its resume card too.
    final saved = SavedGame(
      movesUci: const ['e2e4', 'e7e5', 'g1f3', 'b8c6'],
      savedAt: DateTime(2026, 12, 9, 16, 42),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('matewave/storage'), (
          call,
        ) async {
          return switch (call.method) {
            'load' => saved.encode(),
            // Levels 1-2 of the journey solved, like the reference.
            'loadSolved' => '["HF4gF","hCBIn"]',
            _ => null,
          };
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('matewave/nsd'),
          (call) async => null,
        );
  });

  Widget themed(Widget home) => MaterialApp(
    theme: themeForLang(langNotifier.value),
    debugShowCheckedModeBanner: false,
    builder:
        (context, child) => Directionality(
          textDirection:
              langNotifier.value.isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
    home: home,
  );

  Future<void> shoot(
    WidgetTester tester,
    Widget page,
    String name, {
    Future<void> Function(WidgetTester)? prepare,
  }) async {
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
    if (prepare != null) {
      await prepare(tester);
    }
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
      themed(
        const OnlineGamePage(mySide: Side.white, debugMoves: ['e2e4', 'e7e5']),
      ),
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

  catalogue('analysis', (tester) async {
    // Scholar's mate with fabricated engine verdicts: Nf6 is the
    // blunder that allows mate, and the review shows its ?? badge and
    // the engine's mating arrow.
    const ucis = ['e2e4', 'e7e5', 'f1c4', 'b8c6', 'd1h5', 'g8f6', 'h5f7'];
    const evals = [
      PositionEval('e2e4', 20),
      PositionEval('e7e5', 15),
      PositionEval('f1c4', 25),
      PositionEval('b8c6', 20),
      PositionEval('d1h5', 30),
      PositionEval('d8f6', 10),
      PositionEval('h5f7', 100000),
      PositionEval('', -100000),
    ];
    final positions = <Position>[Chess.initial];
    for (final uci in ucis) {
      positions.add(positions.last.play(NormalMove.fromUci(uci)));
    }
    final sans = <String>[];
    for (var i = 0; i < ucis.length; i++) {
      sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
    }
    await tester.runAsync(BookDb.load);
    final analyses = buildAnalyses(
      positions: positions,
      sans: sans,
      ucis: ucis,
      evals: evals,
      isBook: BookDb.isBookMove,
    );
    await shoot(
      tester,
      themed(
        AnalysisPage(
          movesUci: ucis,
          precomputedAnalyses: analyses,
          precomputedEvals: evals,
        ),
      ),
      '12-analysis',
      prepare: (tester) async {
        await tester.tap(find.text('Nf6'));
        await tester.pumpAndSettle();
      },
    );
  });

  catalogue('puzzles in Arabic', (tester) async {
    langNotifier.value = AppLang.ar;
    addTearDown(() => langNotifier.value = AppLang.en);
    await tester.runAsync(PuzzleBank.load);
    await shoot(
      tester,
      themed(const PuzzleJourneyPage()),
      '15-puzzles-hub-ar',
      prepare: (tester) async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
        await tester.pump();
      },
    );
    final bank = await tester.runAsync(PuzzleBank.load);
    final sample = bank!.firstWhere((p) => p.level == 0 && p.type == 'mateIn1');
    await shoot(tester, themed(PuzzlePage(pool: [sample])), '16-puzzle-ar');
  });

  catalogue('analysis in Arabic', (tester) async {
    langNotifier.value = AppLang.ar;
    addTearDown(() => langNotifier.value = AppLang.en);
    const ucis = ['e2e4', 'e7e5', 'f1c4', 'b8c6', 'd1h5', 'g8f6', 'h5f7'];
    const evals = [
      PositionEval('e2e4', 20),
      PositionEval('e7e5', 15),
      PositionEval('f1c4', 25),
      PositionEval('b8c6', 20),
      PositionEval('d1h5', 30),
      PositionEval('d8f6', 10),
      PositionEval('h5f7', 100000),
      PositionEval('', -100000),
    ];
    final positions = <Position>[Chess.initial];
    for (final uci in ucis) {
      positions.add(positions.last.play(NormalMove.fromUci(uci)));
    }
    final sans = <String>[];
    for (var i = 0; i < ucis.length; i++) {
      sans.add(positions[i].makeSan(NormalMove.fromUci(ucis[i])).$2);
    }
    await tester.runAsync(BookDb.load);
    final analyses = buildAnalyses(
      positions: positions,
      sans: sans,
      ucis: ucis,
      evals: evals,
      isBook: BookDb.isBookMove,
    );
    await shoot(
      tester,
      themed(
        AnalysisPage(
          movesUci: ucis,
          precomputedAnalyses: analyses,
          precomputedEvals: evals,
        ),
      ),
      '17-analysis-ar',
      prepare: (tester) async {
        await tester.tap(find.text('Nf6'));
        await tester.pumpAndSettle();
      },
    );
  });

  catalogue('puzzles', (tester) async {
    await tester.runAsync(PuzzleBank.load);
    await shoot(
      tester,
      themed(const PuzzleJourneyPage()),
      '13-puzzles-hub',
      prepare: (tester) async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
        await tester.pump();
      },
    );
    final bank = await tester.runAsync(PuzzleBank.load);
    final sample = bank!.firstWhere((p) => p.level == 0 && p.type == 'mateIn1');
    await shoot(tester, themed(PuzzlePage(pool: [sample])), '14-puzzle');
  });

  catalogue('journey top level 100', (tester) async {
    await tester.runAsync(PuzzleBank.load);
    await shoot(
      tester,
      themed(const PuzzleJourneyPage()),
      '25-journey-top',
      prepare: (tester) async {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 400)),
        );
        await tester.pump();
        // Scroll to the very top: level 100 must show cleanly.
        await tester.drag(find.byType(Scrollable), const Offset(0, 9000));
        await tester.pumpAndSettle();
      },
    );
  });

  catalogue('puzzle difficulty badges', (tester) async {
    await shoot(tester, themed(const PuzzleDifficultyPage()), '26-difficulty');
  });

  catalogue('medium journey', (tester) async {
    await tester.runAsync(PuzzleBank.load);
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        themed(const PuzzleJourneyPage(band: PuzzleBand.medium)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/27-journey-medium.png'),
    );
  });

  catalogue('hard journey', (tester) async {
    await tester.runAsync(PuzzleBank.load);
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        themed(const PuzzleJourneyPage(band: PuzzleBand.hard)),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/28-journey-hard.png'),
    );
  });

  catalogue('theme showcase', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        themed(
          const Scaffold(
            body: ThemeShowcase(
              myBoard: 'green',
              myPieces: 'cburnett',
              peerBoard: 'mono_rose',
              peerPieces: 'adventurer',
              mySide: Side.white,
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump(const Duration(milliseconds: 700));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/29-showcase.png'),
    );
  });

  catalogue('settings page', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(themed(const SettingsPage()));
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/30-settings.png'),
    );
  });

  catalogue('king result markers', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    // Scholar's mate final position: the white queen on f7 mates the
    // black king on e8; White's king sits on e1.
    final controller = ChessboardController(
      game: const GameData(
        fen:
            'r1bqkb1r/pppp1Qpp/2n2n2/4p3/2B1P3/8/PPPP1PPP/RNB1K1NR b KQkq - 0 4',
        lastMove: NormalMove(from: Square.h5, to: Square.f7),
        playerSide: PlayerSide.none,
        validMoves: {},
        sideToMove: Side.black,
      ),
    );
    addTearDown(controller.dispose);
    const boardSize = 360.0;
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: Center(
            child: SizedBox(
              width: boardSize,
              height: boardSize,
              child: Stack(
                children: [
                  Chessboard(
                    controller: controller,
                    size: boardSize,
                    orientation: Side.white,
                  ),
                  const KingResultMarkers(
                    boardSize: boardSize,
                    orientation: Side.white,
                    whiteKing: Square.e1,
                    blackKing: Square.e8,
                    winner: Side.white,
                    outcome: KingOutcome.checkmate,
                    winnerLabel: 'Winner',
                    loserLabel: 'Checkmate',
                    drawLabel: 'Draw',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    // Big markers: red/green king squares with their pills.
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/18-king-markers.png'),
    );
    // Shrunk into the corner badges that stay.
    await tester.pump(const Duration(milliseconds: 1600));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/19-king-badges.png'),
    );
  });

  catalogue('castling quality tint and badge', (tester) async {
    // Black has just castled queenside (e8a8 in dartchess encoding):
    // the badge must sit on the king's real square c8 and the tint
    // must cover e8, c8, a8 and d8 — not the a8 corner from the
    // owner's screenshot.
    final before = Chess.fromSetup(
      Setup.parseFen('r3k2r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R b KQkq - 0 1'),
    );
    final squares = moveDisplaySquares(before, NormalMove.fromUci('e8a8'));
    final verdict = LiveVerdict(
      MoveClass.great,
      squares.badge,
      squares.kingTint,
      squares.rookTint,
    );
    final controller = ChessboardController(
      game: GameData(
        fen: '2kr3r/pppppppp/8/8/8/8/PPPPPPPP/R3K2R w KQ - 1 2',
        lastMove: displayLastMove(NormalMove.fromUci('e8a8'), 'O-O-O'),
        playerSide: PlayerSide.none,
        validMoves: const {},
        sideToMove: Side.white,
      ),
    );
    addTearDown(controller.dispose);
    await shoot(
      tester,
      themed(
        Scaffold(
          body: Center(
            child: Chessboard(
              controller: controller,
              size: 360,
              orientation: Side.white,
              settings: ChessboardSettings(
                colorScheme: qualityTintScheme(classColor(verdict.cls)),
              ),
              annotations: liveAnnotation(verdict),
              squareHighlights: qualityTintHighlights(
                kingSquares: verdict.kingTint,
                rookSquares: verdict.rookTint,
                color: classColor(verdict.cls),
              ),
            ),
          ),
        ),
      ),
      '20-castling-tint',
    );
  });

  catalogue('premove red squares', (tester) async {
    // White has queued e2e4 while Black is to move: chess.com marks
    // both squares red and the pawn stays on e2 until it plays.
    final controller = ChessboardController(
      game: const GameData(
        fen: 'rnbqkbnr/pppp1ppp/8/4p3/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 2',
        lastMove: NormalMove(from: Square.e7, to: Square.e5),
        playerSide: PlayerSide.white,
        validMoves: {},
        sideToMove: Side.black,
      ),
    );
    addTearDown(controller.dispose);
    controller.premove = NormalMove.fromUci('e2e4');
    await shoot(
      tester,
      themed(
        Scaffold(
          body: Center(
            child: Chessboard(
              controller: controller,
              size: 360,
              orientation: Side.white,
              settings: ChessboardSettings(
                colorScheme: qualityTintScheme(null),
                enablePremoves: true,
              ),
            ),
          ),
        ),
      ),
      '21-premove',
    );
  });

  catalogue('piece entry animation', (tester) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    final controller = ChessboardController(
      game: const GameData(
        fen: 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
        playerSide: PlayerSide.none,
        validMoves: {},
        sideToMove: Side.white,
      ),
    );
    addTearDown(controller.dispose);
    const boardSize = 360.0;
    await tester.pumpWidget(
      themed(
        Scaffold(
          body: Center(
            child: SizedBox(
              width: boardSize,
              height: boardSize,
              child: Stack(
                children: [
                  Chessboard(
                    controller: controller,
                    size: boardSize,
                    orientation: Side.white,
                    settings: const ChessboardSettings(
                      blindfoldMode: true,
                      pieceOrientationBehavior:
                          PieceOrientationBehavior.opponentUpsideDown,
                    ),
                  ),
                  Positioned.fill(
                    child: PieceEntryOverlay(
                      boardSize: boardSize,
                      orientation: Side.white,
                      fen:
                          'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
                      rotateTopPieces: true,
                      seed: 7,
                      onDone: () {},
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/22-entry-200ms.png'),
    );
    await tester.pump(const Duration(milliseconds: 250));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/23-entry-450ms.png'),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('screenshots/24-entry-750ms.png'),
    );
    await tester.pump(const Duration(milliseconds: 400));
  });
}
