import 'dart:async';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import 'engine.dart';
import 'game.dart';
import 'lan.dart';
import 'online.dart';

import 'puzzle_journey.dart';
import 'sound.dart';
import 'stockfish.dart';
import 'analysis.dart';
import 'appearance_data.dart';
import 'board_effects.dart';
import 'l10n.dart';
import 'storage.dart';

// The Matewave palette, carried over from the previous (Kotlin) app so the
// Flutter version keeps the same visual identity.
const Color _background = Color(0xFF0C0F0E);

// Corner-radius system, one scale for the whole app:
// 8 small marks, 12 buttons/top-bar chips, 16 cards,
// 24 hero/dialog surfaces, 999 pills.
const Color _surface1 = Color(0xFF161B19);
const Color _surface2 = Color(0xFF1F2623);
const Color _accent = Color(0xFF35E07E);
const Color _onAccent = Color(0xFF0B1610);
const Color _ink = Colors.white;

/// The chess.com-style king markers overlaid on the board at game
/// end, keyed by [serial] so each finished game replays the
/// animation once.
Widget _kingMarkers({
  required LocalGame game,
  required Side? winner,
  required KingOutcome outcome,
  required double boardSize,
  required Side orientation,
  required int serial,
}) {
  return Positioned.fill(
    child: IgnorePointer(
      child: KingResultMarkers(
        key: ValueKey('king-markers-$serial'),
        boardSize: boardSize,
        orientation: orientation,
        whiteKing: game.position.board.kingOf(Side.white)!,
        blackKing: game.position.board.kingOf(Side.black)!,
        winner: winner,
        outcome: outcome,
        winnerLabel: tr('winner'),
        loserLabel:
            outcome == KingOutcome.resignation
                ? tr('resigned')
                : tr('checkmate'),
        drawLabel: game.isStalemate ? tr('stalemate') : tr('draw'),
      ),
    ),
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  langNotifier.value = AppLang.fromName(await GameStorage.loadLang());
  final settings = await GameStorage.loadSettings();
  if (settings != null) {
    final parts = settings.split('|');
    if (parts.length >= 2) {
      multiPremoveNotifier.value = parts[0] == '1';
      saveEnabledNotifier.value = parts[1] == '1';
      if (parts.length >= 3) {
        moveHintsNotifier.value = parts[2] == '1';
      }
    }
  }
  final appearance = await GameStorage.loadAppearance();
  if (appearance != null) {
    final parts = appearance.split('|');
    if (parts.length == 2) {
      boardThemeNotifier.value = parts[0];
      pieceSetNotifier.value = parts[1];
    }
  }
  runApp(const MatewaveApp());
}

/// The app's single theme: the Matewave palette plus one button language
/// on every screen — same height (a comfortable 48dp touch target), same
/// corners, same voice.
final ThemeData matewaveTheme = ThemeData(
  brightness: Brightness.dark,
  scaffoldBackgroundColor: _background,
  colorScheme: const ColorScheme.dark(
    primary: _accent,
    onPrimary: _onAccent,
    surface: _surface1,
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 48),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      textStyle: const TextStyle(
        fontFamily: 'Roboto',
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(0, 44),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
  ),
);

/// The theme for [lang], with the owner's bundled fonts: Alphazet for
/// English, Ramis Arabic for Arabic.
ThemeData themeForLang(AppLang lang) {
  final family = lang == AppLang.ar ? 'RamisArabic' : 'Alphazet';
  return matewaveTheme.copyWith(
    textTheme: matewaveTheme.textTheme.apply(fontFamily: family),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: TextStyle(
          fontFamily: family,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// The status line in the current language (game.dart stays in English;
/// this mirrors its wording).
String localStatus(LocalGame game) {
  if (game.isCheckmate) {
    final winner = game.turn.opposite;
    return '${tr('checkmate')} · ${tr(winner == Side.white ? 'white' : 'black')}${tr('winsSuffix')}';
  }
  if (game.isStalemate) {
    return '${tr('stalemate')} · ${tr('draw')}';
  }
  if (game.isDraw) {
    return tr('draw');
  }
  final toMove =
      game.turn == Side.white ? tr('whiteToMove') : tr('blackToMove');
  return game.isCheck ? '${tr('checkWord')} · $toMove' : toMove;
}

/// A level's name in the current language.
void _recordHistory(String mode, Side? winner, List<String> moves) {
  GameHistory.recordGame(
    HistoryGame(
      mode: mode,
      result:
          winner == null ? 'draw' : (winner == Side.white ? 'white' : 'black'),
      movesUci: moves,
      playedAt: DateTime.now(),
    ),
  );
}

String levelName(AiLevel level) => tr(switch (level) {
  AiLevel.easy => 'easy',
  AiLevel.medium => 'medium',
  AiLevel.hard => 'hard',
});

/// A side's name in the current language.
String sideName(Side side) => tr(side == Side.white ? 'white' : 'black');

class MatewaveApp extends StatelessWidget {
  const MatewaveApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppLang>(
      valueListenable: langNotifier,
      builder:
          // The key makes a language switch rebuild the whole app in the
          // new language: route contents do not rebuild on a theme change
          // alone, and the switcher lives on the home page anyway.
          (context, lang, _) => MaterialApp(
            key: ValueKey(lang),
            title: 'chess.khalid',
            debugShowCheckedModeBanner: false,
            theme: themeForLang(lang),
            builder:
                (context, child) => Directionality(
                  textDirection:
                      lang.isRtl ? TextDirection.rtl : TextDirection.ltr,
                  child: child!,
                ),
            home: const HomePage(),
          ),
    );
  }
}

/// Home: the app's single elegant card, in the old menu's design language —
/// knight badge, green card, a black king turned to face the other player
/// and a white knight facing this one. When an unfinished game has been
/// saved, a quiet resume card appears under it.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  SavedGame? _saved;

  @override
  void initState() {
    super.initState();
    _refreshSaved();
  }

  Future<void> _refreshSaved() async {
    final saved = await GameStorage.load();
    if (mounted) {
      setState(() => _saved = saved);
    }
  }

  Future<void> _openGame({List<String>? resumeMoves}) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => GamePage(resumeMoves: resumeMoves),
      ),
    );
    _refreshSaved();
  }

  Future<void> _discardSaved() async {
    await GameStorage.clear();
    _refreshSaved();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder:
              (context, constraints) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      child: Column(
                        children: [
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              _SettingsButton(),
                              SizedBox(width: 10),
                              _LangToggleButton(),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Image.asset(
                            'assets/app_icon.png',
                            width: 96,
                            height: 96,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'chess.khalid',
                            style: TextStyle(
                              color: _ink,
                              fontSize: 30,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 24),
                          _HomeHero(onTap: () => _openGame()),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _HomeTile(
                                  image: 'two',
                                  title: tr('twoPhones'),
                                  subtitle: tr('twoPhonesSub'),
                                  onTap:
                                      () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const LobbyPage(),
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _HomeTile(
                                  image: 'ai',
                                  title: tr('playVsAi'),
                                  subtitle: tr('aiSub'),
                                  onTap:
                                      () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const AiSetupPage(),
                                        ),
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: _HomeTile(
                                  image: 'puzzle',
                                  title: tr('puzzles'),
                                  subtitle: tr('puzzlesSub'),
                                  onTap:
                                      () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder:
                                              (_) =>
                                                  const PuzzleDifficultyPage(),
                                        ),
                                      ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _HomeTile(
                                  image: 'history',
                                  title: tr('history'),
                                  subtitle: tr('historySub'),
                                  onTap:
                                      () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => const HistoryPage(),
                                        ),
                                      ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _HomeOnline(
                            onTap:
                                () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const OnlineLobbyPage(),
                                  ),
                                ),
                          ),
                          if (_saved != null && saveEnabledNotifier.value) ...[
                            const SizedBox(height: 16),
                            _SavedGameCard(
                              saved: _saved!,
                              onResume:
                                  () =>
                                      _openGame(resumeMoves: _saved!.movesUci),
                              onDelete: _discardSaved,
                            ),
                          ],
                          const Spacer(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ),
    );
  }
}

/// The green "Local Chess" card with a subtle press animation.

Widget _homeIcon(String kind) {
  return switch (kind) {
    'two' => const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.smartphone, color: Color(0xFF2196F3), size: 44),
        Text('VS', style: TextStyle(color: _ink, fontWeight: FontWeight.w700)),
        Icon(Icons.smartphone, color: Color(0xFF00E676), size: 44),
      ],
    ),
    'ai' => const Icon(Icons.memory, color: Color(0xFFB388FF), size: 54),
    'puzzle' => const Icon(Icons.extension, color: Color(0xFFFFB300), size: 54),
    _ => const Icon(Icons.history, color: Color(0xFF00E5C7), size: 54),
  };
}

class _HomeHero extends StatelessWidget {
  const _HomeHero({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 210,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF063D1E), Color(0xFF0B7A38), Color(0xFF19C25B)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF2EE06F), width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            PositionedDirectional(
              end: 0,
              top: 0,
              bottom: 0,
              width: 150,
              child: Stack(
                children: [
                  PositionedDirectional(
                    end: 34,
                    bottom: 12,
                    child: Image(
                      image: currentPieceAssets[PieceKind.whiteKing]!,
                      width: 92,
                      height: 92,
                    ),
                  ),
                  PositionedDirectional(
                    end: 4,
                    bottom: 22,
                    child: Image(
                      image: currentPieceAssets[PieceKind.blackKing]!,
                      width: 92,
                      height: 92,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tr('localChess'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    tr('localChessSub'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0A5C2A),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.play_arrow, color: Colors.white),
                        const SizedBox(width: 6),
                        Text(
                          tr('playNow'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeTile extends StatelessWidget {
  const _HomeTile({
    required this.image,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String image;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 184,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF15181D),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: _homeIcon(image)),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _ink.withValues(alpha: 0.6),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            PositionedDirectional(
              end: 0,
              bottom: 0,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.chevron_right, color: _ink, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeOnline extends StatelessWidget {
  const _HomeOnline({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 104,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF2B1055), Color(0xFF123A8F)],
          ),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFF3D5AFE)),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            const SizedBox(width: 14),
            const Icon(Icons.public, color: Color(0xFF4FC3F7), size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        tr('onlineTitle'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00B36B),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          tr('newBadge'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr('onlineSub2'),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: 38,
              height: 38,
              margin: const EdgeInsetsDirectional.only(end: 14),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.chevron_right, color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalChessCard extends StatefulWidget {
  const _LocalChessCard({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_LocalChessCard> createState() => _LocalChessCardState();
}

class _LocalChessCardState extends State<_LocalChessCard> {
  double _scale = 1;

  void _setScale(double value) {
    if (_scale != value) {
      setState(() => _scale = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final assets = currentPieceAssets;
    return GestureDetector(
      onTapDown: (_) => _setScale(0.97),
      onTapUp: (_) => _setScale(1),
      onTapCancel: () => _setScale(1),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _scale,
        duration: const Duration(milliseconds: 120),
        child: Container(
          width: double.infinity,
          height: 230,
          decoration: BoxDecoration(
            color: _accent,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: _accent.withValues(alpha: 0.22),
                blurRadius: 28,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Stack(
            children: [
              PositionedDirectional(
                top: 10,
                end: 12,
                child: Transform.rotate(
                  angle: math.pi,
                  child: Image(
                    image: assets[PieceKind.blackKing]!,
                    width: 104,
                    height: 104,
                  ),
                ),
              ),
              PositionedDirectional(
                bottom: 10,
                end: 12,
                child: Image(
                  image: assets[PieceKind.whiteKnight]!,
                  width: 104,
                  height: 104,
                ),
              ),
              PositionedDirectional(
                start: 20,
                top: 0,
                bottom: 0,
                width: 200,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('localChess'),
                      style: TextStyle(
                        color: _onAccent,
                        fontSize: 24,
                        height: 30 / 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      tr('localChessSub'),
                      style: const TextStyle(
                        color: Color(0xB30B1610),
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The saved-game card shown on the home page when an unfinished game is
/// stored on the phone: tap to resume it, or discard it with the trash icon.
class _SavedGameCard extends StatelessWidget {
  const _SavedGameCard({
    required this.saved,
    required this.onResume,
    required this.onDelete,
  });

  final SavedGame saved;
  final VoidCallback onResume;
  final VoidCallback onDelete;

  String get _when {
    final t = saved.savedAt;
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    return '${t.day}/${t.month} · $hh:$mm';
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _ink.withValues(alpha: 0.07)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onResume,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(
                  child: Image.asset(
                    'assets/save.png',
                    width: 26,
                    height: 26,
                    color: _accent,
                    colorBlendMode: BlendMode.srcIn,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('savedGame'),
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${saved.moveCount} ${tr('moves')} · $_when',
                      style: TextStyle(
                        color: _ink.withValues(alpha: 0.55),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                tr('resume'),
                style: const TextStyle(
                  color: _accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              IconButton(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_outline, size: 20),
                color: _ink.withValues(alpha: 0.55),
                tooltip: tr('discardSaved'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The chess screen: Lichess' Chessground board ruled by dartchess, two
/// players on one phone. The board itself never flips — White is always at
/// the bottom — while each side's pieces are turned to face their own
/// player. Each end of the phone has that player's own bar, readable from
/// their side, with undo and restart.

/// One unified header chip used by every game top bar.
class _HeaderChip extends StatelessWidget {
  const _HeaderChip({required this.icon, required this.label, this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final chip = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: _surface2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _ink.withValues(alpha: 0.07)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: _ink),
          const SizedBox(width: 7),
          Text(
            label,
            style: const TextStyle(
              color: _ink,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return chip;
    }
    return GestureDetector(onTap: onTap, child: chip);
  }
}

class GamePage extends StatefulWidget {
  const GamePage({super.key, this.resumeMoves});

  /// UCI moves of a saved game to resume, or null for a fresh game.
  final List<String>? resumeMoves;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> {
  late final LocalGame _game;
  late final ChessboardController _controller;
  final ScrollController _historyController = ScrollController();
  bool _resultDismissed = false;
  bool _showSavePrompt = false;

  @override
  void initState() {
    super.initState();
    _game =
        widget.resumeMoves == null
            ? LocalGame()
            : LocalGame.fromMoves(widget.resumeMoves!);
    _controller = ChessboardController(game: _buildGameData());
    _startShowcase();
    // Start Stockfish now so the first move's grade does not wait
    // for the engine process to spawn.
    StockfishEngine.ensureStarted();
  }

  void _startShowcase() {
    final boards = allBoardThemes.keys.toList()..shuffle();
    final pieces = sharechessPieceSets.keys.toList()..shuffle();
    _otherBoard = boards.first;
    _otherPieces = pieces.first;
    _mineWins = DateTime.now().microsecond.isEven;
    gameBoardOverride = _mineWins ? boardThemeNotifier.value : _otherBoard;
    gamePiecesOverride = _mineWins ? pieceSetNotifier.value : _otherPieces;
    _showcaseTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) setState(() => _themeShowcase = false);
    });
  }

  @override
  void dispose() {
    _showcaseTimer?.cancel();
    gameBoardOverride = null;
    gamePiecesOverride = null;
    _resultTimer?.cancel();
    _controller.dispose();
    _historyController.dispose();
    super.dispose();
  }

  GameData _buildGameData() {
    final position = _game.position;
    return GameData(
      fen: position.fen,
      lastMove: displayLastMove(
        _game.lastMove,
        _game.sans.isEmpty ? null : _game.sans.last,
      ),
      playerSide:
          position.turn == Side.white ? PlayerSide.white : PlayerSide.black,
      validMoves: makeLegalMoves(position),
      sideToMove: position.turn,
      kingSquareInCheck:
          position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  void _syncBoard() {
    _controller.updatePosition(_buildGameData());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_historyController.hasClients) {
        _historyController.jumpTo(_historyController.position.maxScrollExtent);
      }
    });
  }

  Map<Square, Annotation> _liveAnnotations = const {};
  Timer? _liveTimer;
  LiveVerdict? _liveVerdict;
  final IllegalMoveDetector _illegal = IllegalMoveDetector();
  int _liveToken = 0;

  /// Game-result king markers: when the game ends they play on the
  /// board first, and the result card follows once they have shrunk
  /// to their corner badges.
  bool _resultReady = false;
  bool _resultArmed = false;
  int _resultSerial = 0;
  bool _themeShowcase = true;
  Timer? _showcaseTimer;
  late final String _otherBoard;
  late final String _otherPieces;
  late final bool _mineWins;
  Timer? _resultTimer;

  void _armResultEffect() {
    if (_resultArmed) {
      return;
    }
    _resultArmed = true;
    _recordHistory('local', _game.winner, _game.movesUci);
    _resultSerial++;
    _resultReady = false;
    _resultTimer?.cancel();
    _resultTimer = Timer(const Duration(milliseconds: 1750), () {
      if (mounted) {
        setState(() => _resultReady = true);
      }
    });
  }

  void _disarmResultEffect() {
    _resultArmed = false;
    _resultReady = false;
    _resultTimer?.cancel();
  }

  /// Live analysis: a moment after a move, the engine grades it and
  /// the badge (!!, ?, ...) appears on its landing square. Runs in an
  /// isolate so play never waits; a token drops verdicts that arrive
  /// after the game has moved on (undo, restart, a faster next move).
  void _classifyLastMove(String fenBefore, String uci, String fenAfter) {
    final token = ++_liveToken;
    final sansCount = _game.sans.length;
    classifyPlayedMove(fenBefore: fenBefore, uci: uci, fenAfter: fenAfter)
        .then((verdict) {
          if (!mounted ||
              token != _liveToken ||
              _game.sans.length != sansCount) {
            return;
          }
          setState(() {
            _liveAnnotations = liveAnnotation(verdict);
            _liveVerdict = verdict;
          });
          // The quality mark stays at most two seconds; the next
          // move clears it sooner through _clearLive.
          _liveTimer?.cancel();
          _liveTimer = Timer(const Duration(seconds: 2), () {
            if (mounted) {
              setState(() {
                _liveAnnotations = const {};
                _liveVerdict = null;
              });
            }
          });
        })
        .catchError((Object _) {});
  }

  void _clearLive() {
    _liveTimer?.cancel();
    _liveToken++;
    _liveAnnotations = const {};
    _liveVerdict = null;
    _illegal.reset();
    _controller.premove = null;
  }

  void _onTouchedSquare(Square square) {
    final position = _game.position;
    final illegal = _illegal.onTouchDown(
      square,
      ownPieces:
          _game.isGameOver ? const {} : piecesOf(position, position.turn),
      validMoves: _game.isGameOver ? const {} : makeLegalMoves(position),
    );
    if (illegal) {
      BoardSound.play('illegal');
    }
  }

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    _illegal.onMovePlayed();
    final fenBefore = _game.position.fen;
    if (_game.play(move)) {
      _resultDismissed = false;
      setState(_syncBoard);
      _classifyLastMove(fenBefore, move.uci, _game.position.fen);
      if (_game.isGameOver) {
        _armResultEffect();
        BoardSound.play(
          BoardSound.endSound(winner: _game.winner, perspective: null),
        );
      } else {
        BoardSound.play(BoardSound.forSan(_game.sans.last));
      }
      if (_game.isGameOver && widget.resumeMoves != null) {
        // A resumed game that reached its end is consumed.
        GameStorage.clear();
      }
    }
  }

  /// Leaving mid-game asks first: save it, or go without saving. With no
  /// moves played (or the game already over) there is nothing to save and
  /// the menu opens straight away.
  void _onMenuPressed() {
    if (_game.sans.isEmpty || _game.isGameOver || !saveEnabledNotifier.value) {
      Navigator.of(context).pop();
    } else {
      setState(() => _showSavePrompt = true);
    }
  }

  Future<void> _saveAndExit() async {
    await GameStorage.save(_game);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _undo() {
    if (!_game.canUndo) {
      return;
    }
    BoardSound.play('move');
    _game.undo();
    _clearLive();
    _disarmResultEffect();
    setState(_syncBoard);
  }

  void _restart() {
    _game.restart();
    _resultDismissed = false;
    _clearLive();
    _disarmResultEffect();
    setState(_syncBoard);
  }

  void _dismissResult() {
    setState(() => _resultDismissed = true);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ChessboardSettings(
      pieceAssets: currentPieceAssets,
      // Lichess' own look: brown board, cburnett pieces (the package defaults),
      // pieces of the far player turned to face them, no premoves or drawing
      // in a face-to-face game. The last-move squares take the graded
      // move's class colour once its verdict lands.
      colorScheme: qualityTintScheme(
        _liveVerdict == null ? null : classColor(_liveVerdict!.cls),
      ),
      pieceOrientationBehavior: PieceOrientationBehavior.opponentUpsideDown,
      blindfoldMode: false,
      enablePremoves: false,
      drawShape: DrawShapeOptions(enable: false),
      animationDuration: Duration(milliseconds: 200),
    );

    // The board never flips: White always plays from the bottom, Black from
    // the top, and each side's pieces are turned to face their own player
    // (PieceOrientationBehavior.opponentUpsideDown in the settings above).
    const orientation = Side.white;
    final topSide = orientation.opposite;

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                // The board takes the full width, but never more than the height
                // left over by the bars around it, so the screen fits any phone.
                const chromeHeight = 196.0;
                final boardSize = math.min(
                  constraints.maxWidth,
                  math.max(0.0, constraints.maxHeight - chromeHeight),
                );
                return Column(
                  children: [
                    _header(context),
                    const Spacer(),
                    _playerBar(topSide, rotated: true),
                    SizedBox(
                      width: boardSize,
                      height: boardSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          BoardTouchTracker(
                            boardSize: boardSize,
                            orientation: orientation,
                            detector: _illegal,
                            onIllegal: () => BoardSound.play('illegal'),
                            child: Chessboard(
                              controller: _controller,
                              size: boardSize,
                              settings: settings,
                              orientation: orientation,
                              onMove: _onMove,
                              onTouchedSquare: _onTouchedSquare,
                              annotations: _liveAnnotations,
                              squareHighlights:
                                  _liveVerdict == null
                                      ? const {}
                                      : qualityTintHighlights(
                                        kingSquares: _liveVerdict!.kingTint,
                                        rookSquares: _liveVerdict!.rookTint,
                                        color: classColor(_liveVerdict!.cls),
                                      ),
                            ),
                          ),
                          if (_game.isGameOver)
                            _kingMarkers(
                              game: _game,
                              winner: _game.winner,
                              outcome:
                                  _game.isCheckmate
                                      ? KingOutcome.checkmate
                                      : KingOutcome.draw,
                              boardSize: boardSize,
                              orientation: orientation,
                              serial: _resultSerial,
                            ),
                        ],
                      ),
                    ),
                    _playerBar(orientation, rotated: false),
                    _historyStrip(),
                    const Spacer(),
                  ],
                );
              },
            ),
            if (_themeShowcase)
              Positioned.fill(
                child: ThemeShowcase(
                  myBoard: boardThemeNotifier.value,
                  myPieces: pieceSetNotifier.value,
                  peerBoard: _otherBoard,
                  peerPieces: _otherPieces,
                  mySide: Side.white,
                  mineWins: _mineWins,
                ),
              ),
            if (_game.isGameOver && _resultReady && !_resultDismissed)
              ResultOverlay(
                winner: _game.winner,
                reason:
                    _game.isCheckmate
                        ? tr('checkmate')
                        : (_game.isStalemate ? tr('stalemate') : tr('draw')),
                onRematch: _restart,
                onDismiss: _dismissResult,
                onMenu: () => Navigator.of(context).pop(),
                onAnalysis:
                    _game.movesUci.isEmpty
                        ? null
                        : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder:
                                (_) => AnalysisPage(movesUci: _game.movesUci),
                          ),
                        ),
              ),
            if (_showSavePrompt && saveEnabledNotifier.value)
              SavePromptOverlay(
                moveCount: _game.sans.length,
                onSave: _saveAndExit,
                onDiscard: () => Navigator.of(context).pop(),
                onCancel: () => setState(() => _showSavePrompt = false),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _HeaderChip(
            icon: Icons.arrow_back,
            label: tr('menu'),
            onTap: _onMenuPressed,
          ),
          const Spacer(),
        ],
      ),
    );
  }

  /// One player's bar. The far player's bar is rotated so they can read it
  /// from their side of the phone.
  Widget _playerBar(Side side, {required bool rotated}) {
    final bar = Container(
      color: _surface1,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: side == Side.white ? Colors.white : Colors.black,
              shape: BoxShape.circle,
              border: Border.all(color: _ink.withValues(alpha: 0.4)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            sideName(side),
            style: const TextStyle(color: _ink, fontSize: 14),
          ),
          const Spacer(),
          IconButton(
            onPressed: _game.canUndo ? _undo : null,
            icon: Icon(
              langNotifier.value.isRtl ? Icons.redo : Icons.undo,
              size: 20,
            ),
            color: _ink,
            tooltip: tr('undo'),
          ),
        ],
      ),
    );
    return rotated ? RotatedBox(quarterTurns: 2, child: bar) : bar;
  }

  Widget _historyStrip() {
    final sans = _game.sans;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: AlignmentDirectional.centerStart,
      child:
          sans.isEmpty
              ? Text(
                tr('noMovesYet'),
                style: TextStyle(color: _ink.withValues(alpha: 0.4)),
              )
              : ListView.builder(
                controller: _historyController,
                scrollDirection: Axis.horizontal,
                itemCount: sans.length,
                itemBuilder: (context, i) {
                  final label =
                      i.isEven ? '${i ~/ 2 + 1}. ${sans[i]}' : sans[i];
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _surface2,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          label,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color:
                                i == sans.length - 1
                                    ? _accent
                                    : _ink.withValues(alpha: 0.55),
                            fontSize: 13,
                            fontWeight:
                                i == sans.length - 1
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
    );
  }
}

/// The end-of-game window, in the home page's design language. Because the
/// two players sit opposite each other, it is a pair of cards: one at each
/// end of the phone, each readable from that player's side — the winner
/// gets the WIN card, the loser the LOSE card, and a draw gives both the
/// DRAW handshake.
class ResultOverlay extends StatefulWidget {
  const ResultOverlay({
    super.key,
    required this.winner,
    required this.reason,
    required this.onRematch,
    required this.onDismiss,
    required this.onMenu,
    this.onAnalysis,
  });

  /// The winning side, or null when the game was drawn.
  final Side? winner;

  /// How the game ended: 'Checkmate', 'Stalemate' or 'Draw'.
  final String reason;

  final VoidCallback onRematch;
  final VoidCallback onDismiss;
  final VoidCallback onMenu;
  final VoidCallback? onAnalysis;

  @override
  State<ResultOverlay> createState() => _ResultOverlayState();
}

class _ResultOverlayState extends State<ResultOverlay>
    with TickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    )..forward();
    _animation = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: Container(
        color: _background.withValues(alpha: 0.86),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.94, end: 1).animate(_animation),
          child: Column(
            children: [
              RotatedBox(
                quarterTurns: 2,
                child: _ResultCard(
                  side: Side.black,
                  winner: widget.winner,
                  reason: widget.reason,
                  onRematch: widget.onRematch,
                  onDismiss: widget.onDismiss,
                  onMenu: widget.onMenu,
                  onAnalysis: widget.onAnalysis,
                ),
              ),
              const Spacer(),
              _ResultCard(
                side: Side.white,
                winner: widget.winner,
                reason: widget.reason,
                onRematch: widget.onRematch,
                onDismiss: widget.onDismiss,
                onMenu: widget.onMenu,
                onAnalysis: widget.onAnalysis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One player's result card. Wins and draws use the home card's green;
/// the losing card stays dark, with its line-art icon tinted light so it
/// reads on the dark surface (the winning icons keep their original black
/// line art, which sits perfectly on the green).
class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.side,
    required this.winner,
    required this.reason,
    required this.onRematch,
    required this.onDismiss,
    required this.onMenu,
    this.onAnalysis,
  });

  final Side side;
  final Side? winner;
  final String reason;
  final VoidCallback onRematch;
  final VoidCallback onDismiss;
  final VoidCallback onMenu;
  final VoidCallback? onAnalysis;

  bool get _isDraw => winner == null;
  bool get _isWin => winner == side;
  bool get _celebrated => _isDraw || _isWin;

  String get _asset =>
      _isDraw
          ? 'assets/draw.png'
          : (_isWin ? 'assets/win.png' : 'assets/lose.png');

  String get _title =>
      _isDraw ? tr('draw') : (_isWin ? tr('youWin') : tr('youLose'));

  @override
  Widget build(BuildContext context) {
    final background = _celebrated ? _accent : _surface2;
    final foreground = _celebrated ? _onAccent : _ink;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            _asset,
            height: 104,
            color: _celebrated ? null : _ink,
            colorBlendMode: _celebrated ? null : BlendMode.srcIn,
          ),
          const SizedBox(height: 6),
          Text(
            _title,
            style: TextStyle(
              color: foreground,
              fontSize: 24,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            '${sideName(side)} · $reason',
            style: TextStyle(
              color: foreground.withValues(alpha: 0.75),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onRematch,
                style: FilledButton.styleFrom(
                  backgroundColor: _celebrated ? _onAccent : _accent,
                  foregroundColor: _celebrated ? _accent : _onAccent,
                ),
                child: Text(tr('rematch')),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: onDismiss,
                style: TextButton.styleFrom(foregroundColor: foreground),
                child: Text(tr('viewBoard')),
              ),
              TextButton(
                onPressed: onMenu,
                style: TextButton.styleFrom(foregroundColor: foreground),
                child: Text(tr('menu')),
              ),
              if (onAnalysis != null)
                TextButton.icon(
                  onPressed: onAnalysis,
                  icon: const Icon(Icons.analytics_outlined, size: 18),
                  label: Text(tr('analysis')),
                  style: TextButton.styleFrom(foregroundColor: foreground),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The save prompt shown when leaving an unfinished game, in the same
/// green-card language as the home page and the result window: save the
/// game for later, leave without saving, or keep playing.
class SavePromptOverlay extends StatelessWidget {
  const SavePromptOverlay({
    super.key,
    required this.moveCount,
    required this.onSave,
    required this.onDiscard,
    required this.onCancel,
  });

  final int moveCount;
  final VoidCallback onSave;
  final VoidCallback onDiscard;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _background.withValues(alpha: 0.86),
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
        decoration: BoxDecoration(
          color: _accent,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset('assets/save.png', height: 96),
            const SizedBox(height: 8),
            Text(
              tr('saveTitle'),
              style: TextStyle(
                color: _onAccent,
                fontSize: 24,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '$moveCount ${tr('movesPlayed')}',
              style: TextStyle(
                color: _onAccent.withValues(alpha: 0.75),
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: onSave,
                  style: FilledButton.styleFrom(
                    backgroundColor: _onAccent,
                    foregroundColor: _accent,
                  ),
                  child: Text(tr('save')),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: onDiscard,
                  style: TextButton.styleFrom(foregroundColor: _onAccent),
                  child: Text(tr('dontSave')),
                ),
                TextButton(
                  onPressed: onCancel,
                  style: TextButton.styleFrom(foregroundColor: _onAccent),
                  child: Text(tr('keepPlaying')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The two-phones card on the home page: each player on his own phone,
/// connected directly (Bluetooth / Wi-Fi Direct), no internet.
/// One home list card: dark surface, hairline border, the icon resting in
/// a tile — the shared shape of the Two phones / Play vs AI / Saved rows,
/// so every row on the home page reads as one family.
class _ListCard extends StatelessWidget {
  const _ListCard({
    required this.leading,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.trailing,
  });

  final Widget? trailing;
  final Widget leading;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _surface1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: _ink.withValues(alpha: 0.07)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _surface2,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Center(child: leading),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: _ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: _ink.withValues(alpha: 0.55),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              trailing ??
                  Icon(
                    langNotifier.value.isRtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    color: _ink.withValues(alpha: 0.55),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The language switcher: the owner's language icon, small in the
/// home page's top corner. There are only two languages, so tapping
/// it switches straight to the other one — no popup menu (owner's
/// spec, 2026-12-10). The choice is remembered on the phone.
class _LangToggleButton extends StatelessWidget {
  const _LangToggleButton();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        final next = langNotifier.value == AppLang.ar ? AppLang.en : AppLang.ar;
        langNotifier.value = next;
        GameStorage.saveLang(next.name);
      },
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: _surface1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _ink.withValues(alpha: 0.07)),
        ),
        alignment: Alignment.center,
        child: Image.asset(
          'assets/lang_icon.png',
          width: 24,
          height: 24,
          color: _ink,
          colorBlendMode: BlendMode.srcIn,
        ),
      ),
    );
  }
}

/// Settings gear beside the language toggle.
class _SettingsButton extends StatelessWidget {
  const _SettingsButton();

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap:
          () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => const SettingsPage())),
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: _surface1,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _ink.withValues(alpha: 0.07)),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.settings, color: _ink, size: 24),
      ),
    );
  }
}

/// Full settings page; developer/version info last.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  Future<void> _save() => GameStorage.saveSettings(
    '${multiPremoveNotifier.value ? 1 : 0}|${saveEnabledNotifier.value ? 1 : 0}|${moveHintsNotifier.value ? 1 : 0}',
  );

  Widget _switchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: _surface1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _ink.withValues(alpha: 0.07)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: _ink.withValues(alpha: 0.55),
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: _onAccent,
            activeTrackColor: _accent,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                _HeaderChip(
                  icon: Icons.arrow_back,
                  label: tr('menu'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tr('settings'),
              style: const TextStyle(
                color: _ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap:
                  () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AppearancePage(),
                    ),
                  ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _surface1,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _ink.withValues(alpha: 0.07)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.palette_outlined, color: _accent),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        tr('appearance'),
                        style: const TextStyle(
                          color: _ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      langNotifier.value.isRtl
                          ? Icons.chevron_left
                          : Icons.chevron_right,
                      color: _ink.withValues(alpha: 0.5),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _switchRow(
              title: tr('multiPremove'),
              subtitle: tr('multiPremoveSub'),
              value: multiPremoveNotifier.value,
              onChanged: (v) {
                setState(() => multiPremoveNotifier.value = v);
                _save();
              },
            ),
            const SizedBox(height: 12),
            _switchRow(
              title: tr('saveGameSetting'),
              subtitle: tr('saveGameSub'),
              value: saveEnabledNotifier.value,
              onChanged: (v) {
                setState(() => saveEnabledNotifier.value = v);
                _save();
              },
            ),
            const SizedBox(height: 12),
            _switchRow(
              title: tr('moveHints'),
              subtitle: tr('moveHintsSub'),
              value: moveHintsNotifier.value,
              onChanged: (v) {
                setState(() => moveHintsNotifier.value = v);
                _save();
              },
            ),
            const SizedBox(height: 32),
            Text(
              '${tr('developer')}: Khalid Boukadia',
              style: TextStyle(
                color: _ink.withValues(alpha: 0.7),
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${tr('version')}: 2.0.0',
              style: TextStyle(
                color: _ink.withValues(alpha: 0.7),
                fontSize: 15,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AppearancePage extends StatefulWidget {
  const AppearancePage({super.key});
  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage> {
  int _tab = 0; // 0 boards, 1 pieces, 2 sets

  Future<void> _save() => GameStorage.saveAppearance(
    '${boardThemeNotifier.value}|${pieceSetNotifier.value}',
  );

  Widget _tile({
    required bool selected,
    required Widget child,
    required String label,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: _surface1,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: selected ? _accent : _ink.withValues(alpha: 0.15),
                width: selected ? 3 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: child,
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 80,
            height: 28,
            child: Text(
              label.replaceAll('_', ' '),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: selected ? _accent : _ink.withValues(alpha: 0.7),
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final boards = allBoardThemes;
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                _HeaderChip(
                  icon: Icons.arrow_back,
                  label: tr('menu'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tr('appearance'),
              style: const TextStyle(
                color: _ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: _surface1,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  for (final tab in [0, 1, 2])
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _tab = tab),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _tab == tab ? _accent : Colors.transparent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            tab == 2
                                ? '${tr('themeSets')} · ${_themePairs.length}'
                                : tab == 1
                                ? '${tr('pieceSet')} · ${sharechessPieceSets.length}'
                                : '${tr('boardTheme')} · ${boards.length}',
                            style: TextStyle(
                              color:
                                  _tab == tab
                                      ? _onAccent
                                      : _ink.withValues(alpha: 0.7),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_tab == 0) ...[
              Text(
                '${tr('boardTheme')} · ${boards.length}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final entry in boards.entries)
                    _tile(
                      selected: boardThemeNotifier.value == entry.key,
                      label: entry.key,
                      onTap: () {
                        setState(() => boardThemeNotifier.value = entry.key);
                        _save();
                      },
                      child: GridView.count(
                        crossAxisCount: 2,
                        physics: const NeverScrollableScrollPhysics(),
                        children: [
                          ColoredBox(color: entry.value.lightSquare),
                          ColoredBox(color: entry.value.darkSquare),
                          ColoredBox(color: entry.value.darkSquare),
                          ColoredBox(color: entry.value.lightSquare),
                        ],
                      ),
                    ),
                ],
              ),
            ],
            if (_tab == 1) ...[
              Text(
                '${tr('pieceSet')} · ${sharechessPieceSets.length}',
                style: const TextStyle(
                  color: _ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final entry in sharechessPieceSets.entries)
                    _tile(
                      selected: pieceSetNotifier.value == entry.key,
                      label: entry.key,
                      onTap: () {
                        setState(() => pieceSetNotifier.value = entry.key);
                        _save();
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Image(
                          image: entry.value[PieceKind.blackKnight]!,
                        ),
                      ),
                    ),
                ],
              ),
            ],
            if (_tab == 2) ...[
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final pair in _themePairs)
                    _tile(
                      selected:
                          boardThemeNotifier.value == pair.$1 &&
                          pieceSetNotifier.value == pair.$2,
                      label: pair.$3,
                      onTap: () {
                        setState(() {
                          boardThemeNotifier.value = pair.$1;
                          pieceSetNotifier.value = pair.$2;
                        });
                        _save();
                      },
                      child: Stack(
                        children: [
                          GridView.count(
                            crossAxisCount: 2,
                            physics: const NeverScrollableScrollPhysics(),
                            children: [
                              ColoredBox(color: boards[pair.$1]!.lightSquare),
                              ColoredBox(color: boards[pair.$1]!.darkSquare),
                              ColoredBox(color: boards[pair.$1]!.darkSquare),
                              ColoredBox(color: boards[pair.$1]!.lightSquare),
                            ],
                          ),
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Image(
                                image:
                                    sharechessPieceSets[pair.$2]![PieceKind
                                        .blackKnight]!,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Board + piece pairings that suit each other, inspired by the
/// matching names/themes in sharechess (it has no presets itself).
const List<(String, String, String)> _themePairs = [
  ('halloween_green', 'anarchy_halloween', 'Halloween'),
  ('halloween_purple', 'condal_halloween', 'Halloween night'),
  ('wood1', 'alpha_wood', 'Wood'),
  ('wood5', 'staunty_wood', 'Classic wood'),
  ('wood9', 'tatiana_wood', 'Warm wood'),
  ('grass1', 'adventurer_grass', 'Grass'),
  ('rainbow', 'fly-or-dream_rainbow', 'Rainbow'),
  ('leather1', 'caliente_wood', 'Leather'),
  ('lines_paper', 'alpha_ink', 'Paper ink'),
  ('clouds_rose', 'adventurer_berry', 'Rose clouds'),
  ('clouds_cucumber', 'alpha_mint', 'Mint clouds'),
  ('asphalt1', 'anarchy', 'Asphalt'),
  ('smooth_forest', 'adventurer_grass', 'Forest'),
  ('smooth_sunset', 'adventurer_brown', 'Sunset'),
  ('contrast_a', 'alpha', 'Contrast'),
  ('chessception_brown', 'checkers_wood', 'Chessception'),
];

class ReplayPage extends StatefulWidget {
  const ReplayPage({super.key, required this.movesUci});

  final List<String> movesUci;

  @override
  State<ReplayPage> createState() => _ReplayPageState();
}

class _ReplayPageState extends State<ReplayPage> {
  int _index = 0;
  late final ChessboardController _controller;

  LocalGame get _game =>
      LocalGame.fromMoves(widget.movesUci.sublist(0, _index));

  GameData _data() {
    final game = _game;
    return GameData(
      fen: game.position.fen,
      lastMove: displayLastMove(game.lastMove, game.sans.lastOrNull),
      playerSide: PlayerSide.none,
      validMoves: const {},
      sideToMove: game.turn,
      kingSquareInCheck:
          game.isCheck ? game.position.board.kingOf(game.turn) : null,
    );
  }

  @override
  void initState() {
    super.initState();
    _index = widget.movesUci.length;
    _controller = ChessboardController(game: _data());
  }

  @override
  void dispose() {
    _replyTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Timer? _replyTimer;

  void _goTo(int index) {
    final clamped = index.clamp(0, widget.movesUci.length);
    if (clamped == _index) {
      return;
    }
    _replyTimer?.cancel();
    setState(() {
      _index = clamped;
      _controller.updatePosition(_data());
    });
    BoardSound.play('move');
  }

  /// Right arrow: my move appears, then the opponent's reply
  /// follows after a short delay, like watching the game again.
  void _next() {
    if (_index >= widget.movesUci.length) {
      return;
    }
    _goTo(_index + 1);
    if (_index < widget.movesUci.length) {
      _replyTimer = Timer(const Duration(milliseconds: 700), () {
        if (mounted) {
          _goTo(_index + 1);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = _game;
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                children: [
                  _HeaderChip(
                    icon: Icons.arrow_back,
                    label: tr('menu'),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  _HeaderChip(
                    icon: Icons.history,
                    label: '$_index/${widget.movesUci.length}',
                  ),
                ],
              ),
            ),
            const Spacer(),
            LayoutBuilder(
              builder: (context, constraints) {
                return Chessboard(
                  controller: _controller,
                  size: constraints.maxWidth,
                  orientation: Side.white,
                  settings: ChessboardSettings(
                    pieceAssets: currentPieceAssets,
                    colorScheme: qualityTintScheme(null),
                    enablePremoves: false,
                    drawShape: DrawShapeOptions(enable: false),
                    animationDuration: Duration(milliseconds: 200),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            Text(
              game.sans.isEmpty ? '' : game.sans.last,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: () => _goTo(0),
                  icon: const Icon(Icons.first_page, color: _ink, size: 30),
                ),
                IconButton(
                  onPressed: () => _goTo(_index - 1),
                  icon: Icon(
                    langNotifier.value.isRtl
                        ? Icons.chevron_right
                        : Icons.chevron_left,
                    color: _ink,
                    size: 34,
                  ),
                ),
                IconButton(
                  onPressed: _next,
                  icon: Icon(
                    langNotifier.value.isRtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    color: _ink,
                    size: 34,
                  ),
                ),
                IconButton(
                  onPressed: () => _goTo(widget.movesUci.length),
                  icon: const Icon(Icons.last_page, color: _ink, size: 30),
                ),
              ],
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

/// Board themes and piece sets picker (all sharechess, free).
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<HistoryGame>? _games;

  @override
  void initState() {
    super.initState();
    GameHistory.loadHistory().then((games) {
      if (mounted) {
        setState(() => _games = games);
      }
    });
  }

  Future<void> _deleteGame(int index) async {
    final games = List<HistoryGame>.of(_games!)..removeAt(index);
    setState(() => _games = games);
    await GameHistory.saveAll(games);
  }

  Future<void> _toggleSaved(int index) async {
    final games = List<HistoryGame>.of(_games!);
    games[index] = games[index].copyWith(saved: !games[index].saved);
    setState(() => _games = games);
    await GameHistory.saveAll(games);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back, color: _ink),
                  ),
                  Text(
                    tr('history'),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Builder(
                builder: (context) {
                  final games = _games ?? const <HistoryGame>[];
                  if (games.isEmpty) {
                    return Center(
                      child: Text(
                        tr('noHistory'),
                        style: TextStyle(
                          color: _ink.withValues(alpha: 0.6),
                          fontSize: 16,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: games.length,
                    itemBuilder: (context, i) {
                      final game = games[i];
                      final mode = switch (game.mode) {
                        'ai' => tr('playVsAi'),
                        'online' => tr('twoPhones'),
                        _ => tr('localChess'),
                      };
                      final result = switch (game.result) {
                        'white' => tr('white'),
                        'black' => tr('black'),
                        _ => tr('draw'),
                      };
                      final date =
                          '${game.playedAt.day}/${game.playedAt.month} '
                          '${game.playedAt.hour.toString().padLeft(2, '0')}:'
                          '${game.playedAt.minute.toString().padLeft(2, '0')}';
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _ListCard(
                          leading: const Icon(
                            Icons.emoji_events_outlined,
                            color: _accent,
                            size: 24,
                          ),
                          title: '$mode · $result',
                          subtitle:
                              '${game.movesUci.length} ${tr('moves')} · $date',
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                onPressed: () => _toggleSaved(i),
                                icon: Icon(
                                  game.saved
                                      ? Icons.bookmark
                                      : Icons.bookmark_border,
                                  color:
                                      game.saved
                                          ? _accent
                                          : _ink.withValues(alpha: 0.55),
                                ),
                              ),
                              IconButton(
                                onPressed: () => _deleteGame(i),
                                icon: Icon(
                                  Icons.delete_outline,
                                  color: _ink.withValues(alpha: 0.55),
                                ),
                              ),
                            ],
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder:
                                    (_) => ReplayPage(movesUci: game.movesUci),
                              ),
                            );
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Online lobby: create a private room and share its code, or
/// join a friend's room with his code. Internet only; the game
/// itself is the same page as two-phone LAN play.
class OnlineLobbyPage extends StatefulWidget {
  const OnlineLobbyPage({super.key});
  @override
  State<OnlineLobbyPage> createState() => _OnlineLobbyPageState();
}

class _OnlineLobbyPageState extends State<OnlineLobbyPage> {
  final TextEditingController _code = TextEditingController();
  int _clockMinutes = 0;
  String? _myCode;
  String _status = '';

  String get _theme => '${boardThemeNotifier.value}|${pieceSetNotifier.value}';

  Future<void> _create() async {
    if (!onlineConfigured) {
      setState(() => _status = tr('onlineSoon'));
      return;
    }
    final code = newRoomCode();
    final room = OnlineRoom(code, isHost: true);
    setState(() {
      _myCode = code;
      _status = tr('shareCode');
    });
    await room.create(theme: _theme, clock: _clockMinutes);
    final guest = await room.waitGuestTheme();
    if (!mounted || guest == null) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder:
            (_) => OnlineGamePage(
              mySide: Side.white,
              clockMinutes: _clockMinutes,
              room: room,
            ),
      ),
    );
  }

  Future<void> _join() async {
    if (!onlineConfigured) {
      setState(() => _status = tr('onlineSoon'));
      return;
    }
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) return;
    final room = OnlineRoom(code, isHost: false);
    final joined = await room.join(theme: _theme);
    if (!mounted) return;
    if (joined == null) {
      setState(() => _status = tr('roomNotFound'));
      return;
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder:
            (_) => OnlineGamePage(
              mySide: Side.black,
              clockMinutes: joined.clock,
              room: room,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                _HeaderChip(
                  icon: Icons.arrow_back,
                  label: tr('menu'),
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              tr('onlineMulti'),
              style: const TextStyle(
                color: _ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              tr('clockQuestion'),
              style: const TextStyle(color: _ink, fontSize: 16),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final minutes in [0, 10])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 10),
                    child: ChoiceChip(
                      label: Text(minutes == 0 ? tr('noClock') : '10 min'),
                      selected: _clockMinutes == minutes,
                      onSelected:
                          (_) => setState(() => _clockMinutes = minutes),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _create,
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                foregroundColor: _onAccent,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(tr('createRoom')),
            ),
            if (_myCode != null) ...[
              const SizedBox(height: 16),
              Center(
                child: Text(
                  _myCode!,
                  style: const TextStyle(
                    color: _accent,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 6,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 32),
            TextField(
              controller: _code,
              textCapitalization: TextCapitalization.characters,
              style: const TextStyle(color: _ink, letterSpacing: 4),
              decoration: InputDecoration(
                labelText: tr('roomCode'),
                labelStyle: TextStyle(color: _ink.withValues(alpha: 0.6)),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: _join,
              style: OutlinedButton.styleFrom(
                foregroundColor: _accent,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              child: Text(tr('joinRoom')),
            ),
            if (_status.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                _status,
                textAlign: TextAlign.center,
                style: TextStyle(color: _ink.withValues(alpha: 0.7)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The two-phone lobby: one player hosts (White), the other joins (Black).
/// The phones find each other by themselves — tap and play.
class LobbyPage extends StatefulWidget {
  const LobbyPage({super.key});

  @override
  State<LobbyPage> createState() => _LobbyPageState();
}

class _LobbyPageState extends State<LobbyPage> {
  final LanBridge _bridge = LanBridge.instance;
  StreamSubscription<LanEvent>? _sub;
  final List<({String id, String name})> _found = [];
  String _status = tr('lobbyExplain');
  bool _searching = false;
  bool _isHost = false;
  bool _spectator = false;
  int _clockMinutes = 0;
  bool _navigated = false;
  String? _hostAddress;
  final TextEditingController _addressController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _sub = _bridge.events.listen(_onEvent);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _addressController.dispose();
    if (!_navigated) {
      _bridge.stopAll();
    }
    super.dispose();
  }

  void _onEvent(LanEvent event) {
    if (!mounted) {
      return;
    }
    switch (event.type) {
      case 'found':
        setState(() {
          if (event.id != null && !_found.any((f) => f.id == event.id)) {
            _found.add((id: event.id!, name: event.name ?? tr('phone')));
          }
        });
      case 'lost':
        setState(() => _found.removeWhere((f) => f.id == event.id));
      case 'connected':
        _goToGame();
      case 'disconnected':
        setState(() => _status = tr('connectionDropped'));
    }
  }

  void _goToGame() {
    if (_navigated) {
      return;
    }
    _navigated = true;
    if (!_isHost) {
      _bridge.stopSearch();
    }
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder:
            (_) =>
                _spectator
                    ? const SpectatorPage()
                    : OnlineGamePage(
                      mySide: _isHost ? Side.white : Side.black,
                      clockMinutes: _isHost ? _clockMinutes : 0,
                    ),
      ),
    );
  }

  Future<void> _host() async {
    _isHost = true;
    await _bridge.startHost('${tr('hostWord')} (${tr('white')})');
    final address = await _bridge.localAddress();
    if (!mounted) {
      return;
    }
    setState(() {
      _searching = true;
      _hostAddress = address;
      _status = tr('waitingHost');
    });
  }

  Future<void> _join({bool spectator = false}) async {
    _isHost = false;
    _spectator = spectator;
    await _bridge.startJoin();
    setState(() {
      _searching = true;
      _status = tr('searching');
    });
  }

  void _connectByAddress() {
    final address = _addressController.text.trim();
    if (address.isEmpty) {
      return;
    }
    setState(() => _status = '${tr('connectingTo')} $address…');
    _bridge.connectToAddress(address, spectator: _spectator);
  }

  Future<void> _cancelSearch() async {
    await _bridge.stopAll();
    setState(() {
      _searching = false;
      _hostAddress = null;
      _found.clear();
      _status = tr('lobbyExplain');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _HeaderChip(
                    icon: Icons.arrow_back,
                    label: tr('menu'),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tr('twoPhones'),
                style: TextStyle(
                  color: _ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('lobbyNoInternet'),
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.55),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                _status,
                style: const TextStyle(color: _accent, fontSize: 15),
              ),
              const SizedBox(height: 20),
              if (!_searching) ...[
                Text(
                  tr('clockQuestion'),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final minutes in [0, 10]) ...[
                      Expanded(
                        child: ChoiceChip(
                          label: Center(
                            child: Text(
                              minutes == 0
                                  ? tr('noClock')
                                  : '10 ${tr('minutes')}',
                            ),
                          ),
                          selected: _clockMinutes == minutes,
                          onSelected:
                              (_) => setState(() => _clockMinutes = minutes),
                          selectedColor: _accent,
                          backgroundColor: _surface2,
                          labelStyle: TextStyle(
                            color: _clockMinutes == minutes ? _onAccent : _ink,
                            fontWeight: FontWeight.w600,
                          ),
                          showCheckmark: false,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                      if (minutes == 0) const SizedBox(width: 12),
                    ],
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _host,
                  icon: const Icon(Icons.wifi_tethering, size: 20),
                  label: Text(tr('hostGame')),
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    foregroundColor: _onAccent,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _join(),
                  icon: const Icon(Icons.search, size: 20),
                  label: Text(tr('joinGame')),
                  style: FilledButton.styleFrom(
                    backgroundColor: _surface2,
                    foregroundColor: _ink,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => _join(spectator: true),
                  icon: const Icon(Icons.visibility_outlined, size: 20),
                  label: Text(tr('watchGame')),
                  style: FilledButton.styleFrom(
                    backgroundColor: _surface2,
                    foregroundColor: _ink,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ] else ...[
                if (!_isHost)
                  Expanded(
                    child:
                        _found.isEmpty
                            ? Center(
                              child: Text(
                                tr('noGamesFound'),
                                style: TextStyle(
                                  color: _ink.withValues(alpha: 0.5),
                                ),
                              ),
                            )
                            : ListView.builder(
                              itemCount: _found.length,
                              itemBuilder: (context, i) {
                                final f = _found[i];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Material(
                                    color: _surface1,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                      side: BorderSide(
                                        color: _ink.withValues(alpha: 0.07),
                                      ),
                                    ),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () {
                                        setState(
                                          () =>
                                              _status =
                                                  '${tr('connectingTo')} ${f.name}…',
                                        );
                                        _bridge.connect(
                                          f.id,
                                          spectator: _spectator,
                                        );
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 44,
                                              height: 44,
                                              decoration: BoxDecoration(
                                                color: _surface2,
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                              ),
                                              child: const Icon(
                                                Icons.smartphone,
                                                color: _accent,
                                                size: 24,
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    f.name,
                                                    style: const TextStyle(
                                                      color: _ink,
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  Text(
                                                    tr('tapToConnect'),
                                                    style: TextStyle(
                                                      color: _ink.withValues(
                                                        alpha: 0.55,
                                                      ),
                                                      fontSize: 13,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(
                                              langNotifier.value.isRtl
                                                  ? Icons.chevron_left
                                                  : Icons.chevron_right,
                                              color: _ink.withValues(
                                                alpha: 0.55,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                  )
                else
                  Expanded(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: _accent),
                          if (_hostAddress != null) ...[
                            const SizedBox(height: 24),
                            Text(
                              tr('yourAddress'),
                              style: TextStyle(
                                color: _ink.withValues(alpha: 0.55),
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _hostAddress!,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                if (!_isHost) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _addressController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(color: _ink),
                          decoration: InputDecoration(
                            hintText: tr('enterAddress'),
                            hintStyle: TextStyle(
                              color: _ink.withValues(alpha: 0.4),
                            ),
                            filled: true,
                            fillColor: _surface1,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _connectByAddress,
                        style: FilledButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: _onAccent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 16,
                          ),
                        ),
                        child: Text(tr('connectBtn')),
                      ),
                    ],
                  ),
                ],
                TextButton(
                  onPressed: _cancelSearch,
                  style: TextButton.styleFrom(foregroundColor: _ink),
                  child: Text(tr('cancel')),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The two-phone game screen: same board and rules as the local game, but
/// only your own pieces move on your phone; every move travels to the
/// other phone as the full move list, so the boards never drift apart.
/// Watching a two-phone game from a third phone: the board is
/// read-only and follows every move the host relays.
class SpectatorPage extends StatefulWidget {
  const SpectatorPage({super.key});

  @override
  State<SpectatorPage> createState() => _SpectatorPageState();
}

class _SpectatorPageState extends State<SpectatorPage> {
  final LanBridge _bridge = LanBridge.instance;
  StreamSubscription<LanEvent>? _sub;
  LocalGame _game = LocalGame();
  late final ChessboardController _controller;
  bool _left = false;

  GameData _data() => GameData(
    fen: _game.position.fen,
    lastMove: displayLastMove(_game.lastMove, _game.sans.lastOrNull),
    playerSide: PlayerSide.none,
    validMoves: const {},
    sideToMove: _game.turn,
    kingSquareInCheck:
        _game.isCheck ? _game.position.board.kingOf(_game.turn) : null,
  );

  @override
  void initState() {
    super.initState();
    _controller = ChessboardController(game: _data());
    _sub = _bridge.events.listen((event) {
      if (!mounted) {
        return;
      }
      if (event.type == 'payload' && event.text != null) {
        final message = parseLanMessage(event.text!);
        if (message is MovesMessage) {
          setState(() {
            _game = LocalGame.fromMoves(message.movesUci);
            _controller.updatePosition(_data());
          });
          BoardSound.play('move');
        } else if (message is RestartMessage) {
          setState(() {
            _game = LocalGame();
            _controller.updatePosition(_data());
          });
        }
      } else if (event.type == 'disconnected') {
        setState(() => _left = true);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _controller.dispose();
    _bridge.stopAll();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final moves = _game.movesUci;
    Map<Square, HighlightDetails> highlights = const {};
    if (moves.isNotEmpty) {
      final before = LocalGame.fromMoves(moves.sublist(0, moves.length - 1));
      final squares = moveDisplaySquares(
        before.position,
        NormalMove.fromUci(moves.last),
      );
      highlights = opponentMoveHighlights(squares.kingTint, squares.rookTint);
    }
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back, color: _ink),
                  ),
                  const Icon(Icons.visibility_outlined, color: _accent),
                  const SizedBox(width: 8),
                  Text(
                    tr('watching'),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            if (_left)
              Text(
                tr('connectionDropped'),
                style: const TextStyle(color: _accent, fontSize: 15),
              ),
            const Spacer(),
            LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.maxWidth;
                return Chessboard(
                  controller: _controller,
                  size: size,
                  orientation: Side.white,
                  settings: ChessboardSettings(
                    pieceAssets: currentPieceAssets,
                    colorScheme: qualityTintScheme(opponentMoveColor),
                    enablePremoves: false,
                    drawShape: const DrawShapeOptions(enable: false),
                    animationDuration: const Duration(milliseconds: 200),
                  ),
                  squareHighlights: highlights,
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              _game.sans.isEmpty ? '' : _game.sans.last,
              style: const TextStyle(
                color: _ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

/// Chess.com theme showcase: opponent's board/pieces on top half,
/// mine on bottom half, VS in the middle, no player cards.
class ThemeShowcase extends StatefulWidget {
  const ThemeShowcase({
    super.key,
    required this.myBoard,
    required this.myPieces,
    required this.peerBoard,
    required this.peerPieces,
    required this.mySide,
    this.mineWins = true,
  });

  final String myBoard;
  final String myPieces;
  final String peerBoard;
  final String peerPieces;
  final Side mySide;
  final bool mineWins;

  @override
  State<ThemeShowcase> createState() => _ThemeShowcaseState();
}

class _ThemeShowcaseState extends State<ThemeShowcase>
    with TickerProviderStateMixin {
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );
  late final AnimationController _enter = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );

  @override
  void initState() {
    super.initState();
    _enter.forward();
    Future<void>.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) {
        _sweep.forward();
      }
    });
  }

  @override
  void dispose() {
    _sweep.dispose();
    _enter.dispose();
    super.dispose();
  }

  String get myBoard => widget.myBoard;
  String get myPieces => widget.myPieces;
  String get peerBoard => widget.peerBoard;
  String get peerPieces => widget.peerPieces;
  Side get mySide => widget.mySide;

  PieceAssets _assetsFor(String pieces) =>
      pieces == 'cburnett'
          ? PieceSet.cburnett.assets
          : sharechessPieceSets[pieces] ?? PieceSet.cburnett.assets;

  List<PieceKind> _backRank(bool top) {
    final black = top ? mySide == Side.white : mySide == Side.black;
    return black
        ? const [
          PieceKind.blackRook,
          PieceKind.blackKnight,
          PieceKind.blackBishop,
          PieceKind.blackQueen,
          PieceKind.blackKing,
          PieceKind.blackBishop,
          PieceKind.blackKnight,
          PieceKind.blackRook,
        ]
        : const [
          PieceKind.whiteRook,
          PieceKind.whiteKnight,
          PieceKind.whiteBishop,
          PieceKind.whiteQueen,
          PieceKind.whiteKing,
          PieceKind.whiteBishop,
          PieceKind.whiteKnight,
          PieceKind.whiteRook,
        ];
  }

  /// Full board squares only: the entering pieces are the pieces,
  /// no static copies underneath.
  Widget _boardSquares(String board, {String? pieces, bool top = true}) {
    final scheme = allBoardThemes[board] ?? ChessboardColorScheme.brown;
    return LayoutBuilder(
      builder: (context, constraints) {
        final sq = constraints.maxWidth / 8;
        return SizedBox(
          height: sq * 8,
          child: Stack(
            children: [
              for (var r = 0; r < 8; r++)
                for (var c = 0; c < 8; c++)
                  Positioned(
                    left: c * sq,
                    top: r * sq,
                    width: sq,
                    height: sq,
                    child: ColoredBox(
                      color:
                          (r + c).isEven
                              ? scheme.lightSquare
                              : scheme.darkSquare,
                    ),
                  ),
              if (pieces != null)
                for (var c = 0; c < 8; c++) ...[
                  Positioned(
                    left: c * sq,
                    top: top ? 0 : sq * 7,
                    width: sq,
                    height: sq,
                    child: Image(image: _assetsFor(pieces)[_backRank(top)[c]]!),
                  ),
                  Positioned(
                    left: c * sq,
                    top: top ? sq : sq * 6,
                    width: sq,
                    height: sq,
                    child: Image(
                      image:
                          _assetsFor(pieces)[top
                              ? (mySide == Side.white
                                  ? PieceKind.blackPawn
                                  : PieceKind.whitePawn)
                              : (mySide == Side.white
                                  ? PieceKind.whitePawn
                                  : PieceKind.blackPawn)]!,
                    ),
                  ),
                ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: _background,
      alignment: Alignment.center,
      child: AnimatedBuilder(
        animation: Listenable.merge([_sweep, _enter]),
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_sweep.value);
          final enter = Curves.easeOutCubic.transform(_enter.value);
          // Winner sweeps over the whole board: mine rises from the
          // bottom, the opponent's descends from the top.
          final winnerFactor = 0.5 + 0.5 * t;
          return Stack(
            alignment: Alignment.center,
            children: [
              Transform.translate(
                offset: Offset(
                  0,
                  (widget.mineWins ? -1 : 1) *
                      (1 - enter) *
                      MediaQuery.of(context).size.width /
                      2,
                ),
                child: _boardSquares(
                  widget.mineWins ? peerBoard : myBoard,
                  pieces: widget.mineWins ? peerPieces : myPieces,
                  top: widget.mineWins,
                ),
              ),
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final h = constraints.maxHeight * winnerFactor;
                    return Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: widget.mineWins ? null : 0,
                          bottom: widget.mineWins ? 0 : null,
                          height: h,
                          child: ClipRect(
                            child: OverflowBox(
                              alignment:
                                  widget.mineWins
                                      ? Alignment.bottomCenter
                                      : Alignment.topCenter,
                              minHeight: constraints.maxHeight,
                              maxHeight: constraints.maxHeight,
                              child: _boardSquares(
                                widget.mineWins ? myBoard : peerBoard,
                                pieces: widget.mineWins ? myPieces : peerPieces,
                                top: !widget.mineWins,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (t < 0.5)
                Transform.scale(
                  scale: 0.6 + 0.4 * Curves.easeOutBack.transform(enter),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _surface2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'VS',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class OnlineGamePage extends StatefulWidget {
  const OnlineGamePage({
    super.key,
    required this.mySide,
    this.debugMoves,
    this.clockMinutes = 0,
    this.room,
  });

  /// Online room when playing over the internet; null = LAN.
  final OnlineRoom? room;

  /// Minutes per player chosen by the host; 0 = no clock.
  final int clockMinutes;

  /// Test hook: start from these moves.
  final List<String>? debugMoves;

  /// The colour this phone plays.
  final Side mySide;

  @override
  State<OnlineGamePage> createState() => _OnlineGamePageState();
}

class _OnlineGamePageState extends State<OnlineGamePage> {
  final LanBridge _bridge = LanBridge.instance;

  void _sendRaw(String text) {
    final room = widget.room;
    if (room != null) {
      room.send(text);
    } else {
      _bridge.sendRaw(text);
    }
  }

  StreamSubscription<LanEvent>? _sub;
  LocalGame _game = LocalGame();
  late final ChessboardController _controller;
  final ScrollController _historyController = ScrollController();
  Side? _resignedBy;
  Side? _flaggedBy;
  int _clockMs = 0;
  int _whiteMs = 0;
  int _blackMs = 0;
  Timer? _clockTimer;
  bool _peerLeft = false;
  bool _resultDismissed = false;
  String? _peerBoard;
  String? _peerPieces;
  bool _showcase = false;

  late Side _mySide = widget.mySide;
  Side get _peerSide => _mySide.opposite;
  bool get _isOver =>
      _game.isGameOver || _resignedBy != null || _flaggedBy != null;
  Side? get _winner =>
      _flaggedBy != null
          ? _flaggedBy!.opposite
          : (_resignedBy != null ? _resignedBy!.opposite : _game.winner);
  String get _reason {
    if (_resignedBy != null) {
      return tr('resignation');
    }
    if (_game.isCheckmate) {
      return tr('checkmate');
    }
    if (_game.isStalemate) {
      return tr('stalemate');
    }
    return tr('draw');
  }

  @override
  void initState() {
    super.initState();
    _game = LocalGame.fromMoves(widget.debugMoves ?? const []);
    if (widget.clockMinutes > 0) {
      _setClock(widget.clockMinutes * 60 * 1000);
      _sendRaw('clock:${widget.clockMinutes}');
    }
    if (widget.debugMoves == null) {
      _sendRaw('theme:${boardThemeNotifier.value}|${pieceSetNotifier.value}');
    }
    _controller = ChessboardController(game: _buildGameData());
    _controller.addListener(_premoveSound);
    _sub = _bridge.events.listen(_onEvent);
    widget.room?.messages.listen(
      (raw) => _onEvent(LanEvent('payload', text: raw)),
    );
    // Start Stockfish now so the first move's grade does not wait
    // for the engine process to spawn.
    StockfishEngine.ensureStarted();
  }

  @override
  void dispose() {
    gameBoardOverride = null;
    gamePiecesOverride = null;
    _resultTimer?.cancel();
    _clockTimer?.cancel();
    _sub?.cancel();
    _controller.removeListener(_premoveSound);
    _controller.dispose();
    _historyController.dispose();
    super.dispose();
  }

  GameData _buildGameData() {
    final position = _game.position;
    final myTurn = position.turn == _mySide && !_isOver;
    return GameData(
      fen: position.fen,
      lastMove: displayLastMove(
        _game.lastMove,
        _game.sans.isEmpty ? null : _game.sans.last,
      ),
      playerSide: _mySide == Side.white ? PlayerSide.white : PlayerSide.black,
      validMoves:
          myTurn ? makeLegalMoves(position) : const <Square, Set<Square>>{},
      sideToMove: position.turn,
      kingSquareInCheck:
          position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  void _syncBoard() {
    _controller.updatePosition(_buildGameData());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_historyController.hasClients) {
        _historyController.jumpTo(_historyController.position.maxScrollExtent);
      }
    });
  }

  Map<Square, Annotation> _liveAnnotations = const {};
  Timer? _liveTimer;
  LiveVerdict? _liveVerdict;
  final IllegalMoveDetector _illegal = IllegalMoveDetector();
  int _liveToken = 0;

  /// Replays only the friend's last move: step back one second,
  /// then play that move again so captures are clear.
  bool _replaying = false;
  void _replayPeerMove() {
    final moves = _game.movesUci;
    if (_replaying || moves.isEmpty || _game.turn != _mySide) {
      return;
    }
    _replaying = true;
    final before = LocalGame.fromMoves(moves.sublist(0, moves.length - 1));
    _controller.updatePosition(
      GameData(
        fen: before.position.fen,
        playerSide: PlayerSide.none,
        validMoves: const {},
        sideToMove: before.turn,
      ),
    );
    Timer(const Duration(milliseconds: 1000), () {
      if (!mounted) {
        return;
      }
      _controller.updatePosition(_buildGameData());
      _replaying = false;
    });
  }

  /// Game-result king markers: when the game ends they play on the
  /// board first, and the result card follows once they have shrunk
  /// to their corner badges.
  bool _resultReady = false;
  bool _resultArmed = false;
  int _resultSerial = 0;

  Timer? _resultTimer;

  void _armResultEffect() {
    if (_resultArmed) {
      return;
    }
    _resultArmed = true;
    _recordHistory('online', _winner, _game.movesUci);
    _resultSerial++;
    _resultReady = false;
    _resultTimer?.cancel();
    _resultTimer = Timer(const Duration(milliseconds: 1750), () {
      if (mounted) {
        setState(() => _resultReady = true);
      }
    });
  }

  void _disarmResultEffect() {
    _resultArmed = false;
    _resultReady = false;
    _resultTimer?.cancel();
  }

  /// Live analysis: a moment after a move, the engine grades it and
  /// the badge (!!, ?, ...) appears on its landing square. Runs in an
  /// isolate so play never waits; a token drops verdicts that arrive
  /// after the game has moved on (undo, restart, a faster next move).
  void _classifyLastMove(String fenBefore, String uci, String fenAfter) {
    final token = ++_liveToken;
    final sansCount = _game.sans.length;
    classifyPlayedMove(fenBefore: fenBefore, uci: uci, fenAfter: fenAfter)
        .then((verdict) {
          if (!mounted ||
              token != _liveToken ||
              _game.sans.length != sansCount) {
            return;
          }
          setState(() {
            _liveAnnotations = liveAnnotation(verdict);
            _liveVerdict = verdict;
          });
          // The quality mark stays at most two seconds; the next
          // move clears it sooner through _clearLive.
          _liveTimer?.cancel();
          _liveTimer = Timer(const Duration(seconds: 2), () {
            if (mounted) {
              setState(() {
                _liveAnnotations = const {};
                _liveVerdict = null;
              });
            }
          });
        })
        .catchError((Object _) {});
  }

  void _clearLive() {
    _liveTimer?.cancel();
    _liveToken++;
    _liveAnnotations = const {};
    _liveVerdict = null;
    _illegal.reset();
    _controller.premove = null;
  }

  void _playSound() {
    if (_game.sans.isEmpty) {
      return;
    }
    if (_game.isGameOver) {
      BoardSound.play(
        BoardSound.endSound(winner: _game.winner, perspective: _mySide),
      );
      return;
    }
    BoardSound.play(BoardSound.forSan(_game.sans.last));
  }

  void _onTouchedSquare(Square square) {
    final position = _game.position;
    final myTurn = _game.turn == _mySide && !_isOver;
    final illegal = _illegal.onTouchDown(
      square,
      ownPieces: myTurn ? piecesOf(position, _mySide) : const {},
      validMoves: myTurn ? makeLegalMoves(position) : const {},
    );
    if (illegal) {
      BoardSound.play('illegal');
    }
  }

  void _setClock(int ms) {
    _clockMs = ms;
    _whiteMs = ms;
    _blackMs = ms;
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (!mounted || _isOver || _clockMs == 0) {
        return;
      }
      setState(() {
        if (_game.turn == Side.white) {
          _whiteMs -= 200;
        } else {
          _blackMs -= 200;
        }
        // A tick every second through the last ten seconds of my clock
        // (sound file to be swapped for the owner's pick).
        final myMs = _mySide == Side.white ? _whiteMs : _blackMs;
        if (_game.turn == _mySide && myMs <= 10000 && myMs > 0) {
          final second = myMs ~/ 1000;
          if (second != _lastTickSecond) {
            _lastTickSecond = second;
            BoardSound.play('tick');
          }
        }
        if (_whiteMs <= 0 || _blackMs <= 0) {
          _flaggedBy = _whiteMs <= 0 ? Side.white : Side.black;
          _armResultEffect();
          BoardSound.play(
            BoardSound.endSound(winner: _winner, perspective: _mySide),
          );
        }
      });
    });
  }

  String _clockText(int ms) {
    final clamped = ms.clamp(0, 3599000);
    final total = (clamped / 1000).ceil();
    final base = '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
    // Lichess shows tenths in the last seconds.
    if (clamped < 20000) {
      return '$base.${(clamped % 1000) ~/ 100}';
    }
    return base;
  }

  int _lastTickSecond = -1;

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    _illegal.onMovePlayed();
    if (_isOver || _game.turn != _mySide) {
      return;
    }
    final fenBefore = _game.position.fen;
    if (_game.play(move)) {
      _resultDismissed = false;
      setState(_syncBoard);
      _playSound();
      _classifyLastMove(fenBefore, move.uci, _game.position.fen);
      if (_isOver) {
        _armResultEffect();
      }
      _sendRaw(encodeMoves(_game.movesUci));
      if (_clockMs > 0) {
        _sendRaw('times:$_whiteMs,$_blackMs');
      }
    }
  }

  void _onEvent(LanEvent event) {
    if (!mounted) {
      return;
    }
    switch (event.type) {
      case 'payload':
        final raw = event.text ?? '';
        if (raw.startsWith('clock:')) {
          final minutes = int.tryParse(raw.substring(6)) ?? 0;
          if (minutes > 0) {
            setState(() => _setClock(minutes * 60 * 1000));
          }
          return;
        }
        if (raw.startsWith('theme:')) {
          final parts = raw.substring(6).split('|');
          if (parts.length == 2) {
            setState(() {
              _peerBoard = parts[0];
              _peerPieces = parts[1];
              _showcase = true;
            });
            Timer(const Duration(milliseconds: 3200), () {
              if (mounted) {
                setState(() => _showcase = false);
              }
            });
            // Host picks randomly whose theme the game uses.
            if (widget.mySide == Side.white) {
              final mine = math.Random().nextBool();
              final board = mine ? boardThemeNotifier.value : parts[0];
              final pieces = mine ? pieceSetNotifier.value : parts[1];
              gameBoardOverride = board;
              gamePiecesOverride = pieces;
              _sendRaw('pick:$board|$pieces');
            }
          }
          return;
        }
        if (raw.startsWith('pick:')) {
          final parts = raw.substring(5).split('|');
          if (parts.length == 2) {
            setState(() {
              gameBoardOverride = parts[0];
              gamePiecesOverride = parts[1];
            });
          }
          return;
        }
        if (raw.startsWith('times:')) {
          final parts = raw.substring(6).split(',');
          if (parts.length == 2) {
            setState(() {
              _whiteMs = int.tryParse(parts[0]) ?? _whiteMs;
              _blackMs = int.tryParse(parts[1]) ?? _blackMs;
            });
          }
          return;
        }
        final message = parseLanMessage(raw);
        switch (message) {
          case MovesMessage(:final movesUci):
            if (!_sameMoves(movesUci, _game.movesUci)) {
              // Keep the queued premove: _clearLive would wipe it
              // before _tryPremove can play it.
              final queuedPremove = _controller.premove;
              _clearLive();
              _controller.premove = queuedPremove;
              setState(() {
                _game = LocalGame.fromMoves(movesUci);
                _resultDismissed = false;
                _syncBoard();
              });
              _playSound();
              if (_isOver) {
                _armResultEffect();
              }
              _tryPremove();
            }
          case ResignMessage():
            _controller.premove = null;
            setState(() => _resignedBy = _peerSide);
            _armResultEffect();
            BoardSound.play(
              BoardSound.endSound(winner: _winner, perspective: _mySide),
            );
          case RestartMessage():
            _swapSidesAndRestart();
          case ByeMessage():
            setState(() => _peerLeft = true);
          case null:
            break;
        }
      case 'disconnected':
        setState(() => _peerLeft = true);
    }
  }

  /// Plays the queued premove the instant my turn starts, chess.com
  /// style; a premove the friend's move made illegal is cancelled.
  Move? _lastPremove;
  final List<Move> _premoveQueue = [];

  /// The owner's chess.com premove sound, when a premove is queued.
  void _premoveSound() {
    final premove = _controller.premove;
    if (premove != null && premove != _lastPremove) {
      BoardSound.play('premove');
      if (multiPremoveNotifier.value && !_premoveQueue.contains(premove)) {
        _premoveQueue.add(premove);
      }
    }
    _lastPremove = premove;
  }

  void _tryPremove() {
    final premove =
        _premoveQueue.isNotEmpty
            ? _premoveQueue.removeAt(0)
            : _controller.premove;
    if (premove == null) {
      return;
    }
    _controller.premove = _premoveQueue.isNotEmpty ? _premoveQueue.first : null;
    if (!_isOver && _game.turn == _mySide && _game.position.isLegal(premove)) {
      _onMove(premove);
    } else {
      _premoveQueue.clear();
      _controller.premove = null;
    }
  }

  bool _sameMoves(List<String> a, List<String> b) {
    if (a.length != b.length) {
      return false;
    }
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) {
        return false;
      }
    }
    return true;
  }

  Future<void> _confirmResign() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            tr('resign'),
            style: const TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            tr('resignConfirm'),
            style: TextStyle(color: _ink.withValues(alpha: 0.75), fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(tr('resign')),
            ),
          ],
        );
      },
    );
    if (yes == true) {
      _resign();
    }
  }

  void _resign() {
    if (_isOver) {
      return;
    }
    _controller.premove = null;
    _sendRaw('resign');
    setState(() => _resignedBy = _mySide);
    _armResultEffect();
    BoardSound.play(BoardSound.endSound(winner: _winner, perspective: _mySide));
  }

  void _rematch() {
    _sendRaw('restart');
    _swapSidesAndRestart();
  }

  /// Rematch alternates White: host one game, guest the next.
  void _swapSidesAndRestart() {
    _clearLive();
    _disarmResultEffect();
    _clockTimer?.cancel();
    setState(() {
      _mySide = _mySide.opposite;
      _game = LocalGame();
      _resignedBy = null;
      _flaggedBy = null;
      _resultDismissed = false;
      _syncBoard();
    });
    if (_clockMs > 0) {
      _setClock(_clockMs);
    }
  }

  /// Back never leaves the board by accident: ask first.
  Future<void> _askLeave() async {
    if (_isOver) {
      await _leave();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder:
          (context) => AlertDialog(
            backgroundColor: _surface1,
            title: Text(
              tr('leaveQuestion'),
              style: const TextStyle(color: _ink, fontWeight: FontWeight.w700),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(tr('stay'), style: const TextStyle(color: _ink)),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _onAccent,
                ),
                child: Text(tr('leave')),
              ),
            ],
          ),
    );
    if (leave == true) {
      await _leave();
    }
  }

  Future<void> _leave() async {
    _sendRaw('bye');
    await _bridge.stopAll();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  /// Own last move: quality tint. Friend's last move: purple,
  /// so it is obvious what they played if you looked away.
  Map<Square, HighlightDetails> _boardHighlights() {
    final verdict = _liveVerdict;
    if (verdict != null) {
      return qualityTintHighlights(
        kingSquares: verdict.kingTint,
        rookSquares: verdict.rookTint,
        color: classColor(verdict.cls),
      );
    }
    final moves = _game.movesUci;
    if (moves.isEmpty) {
      return const {};
    }
    final lastMover = moves.length.isOdd ? Side.white : Side.black;
    if (lastMover != _peerSide) {
      return const {};
    }
    final before = LocalGame.fromMoves(moves.sublist(0, moves.length - 1));
    final squares = moveDisplaySquares(
      before.position,
      NormalMove.fromUci(moves.last),
    );
    return opponentMoveHighlights(squares.kingTint, squares.rookTint);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ChessboardSettings(
      pieceAssets: currentPieceAssets,
      // Separate phones: every piece faces the player holding the phone,
      // and your own colour is always at the bottom of your screen.
      // Premoves work the chess.com way: queue a move during the
      // friend's turn (red squares), it plays the instant yours
      // starts if still legal, tap the piece to cancel.
      colorScheme: qualityTintScheme(
        _liveVerdict == null
            ? (_boardHighlights().isEmpty ? null : opponentMoveColor)
            : classColor(_liveVerdict!.cls),
      ),
      blindfoldMode: false,
      enablePremoves: true,
      drawShape: DrawShapeOptions(enable: false),
      animationDuration: Duration(milliseconds: 200),
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _askLeave();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: Stack(
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  const chromeHeight = 196.0;
                  final boardSize = math.min(
                    constraints.maxWidth,
                    math.max(0.0, constraints.maxHeight - chromeHeight),
                  );
                  return Column(
                    children: [
                      _header(),
                      const Spacer(),
                      _bar(_peerSide, you: false),
                      SizedBox(
                        width: boardSize,
                        height: boardSize,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            BoardTouchTracker(
                              boardSize: boardSize,
                              orientation: _mySide,
                              detector: _illegal,
                              onIllegal: () => BoardSound.play('illegal'),
                              child: Chessboard(
                                controller: _controller,
                                size: boardSize,
                                settings: settings,
                                orientation: _mySide,
                                onMove: _onMove,
                                onTouchedSquare: _onTouchedSquare,
                                annotations: _liveAnnotations,
                                squareHighlights: _boardHighlights(),
                              ),
                            ),
                            if (_isOver)
                              _kingMarkers(
                                game: _game,
                                winner: _winner,
                                outcome:
                                    _resignedBy != null
                                        ? KingOutcome.resignation
                                        : (_game.isCheckmate
                                            ? KingOutcome.checkmate
                                            : KingOutcome.draw),
                                boardSize: boardSize,
                                orientation: _mySide,
                                serial: _resultSerial,
                              ),
                          ],
                        ),
                      ),
                      _bar(_mySide, you: true),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: Row(
                          children: [
                            Expanded(child: _historyStrip()),
                            GestureDetector(
                              onTap:
                                  _game.movesUci.isNotEmpty &&
                                          _game.turn == _mySide
                                      ? _replayPeerMove
                                      : null,
                              child: Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: _surface1,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _ink.withValues(alpha: 0.07),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Icon(
                                  Icons.replay,
                                  color:
                                      _game.movesUci.isNotEmpty &&
                                              _game.turn == _mySide
                                          ? _accent
                                          : _ink.withValues(alpha: 0.3),
                                  size: 24,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                    ],
                  );
                },
              ),
              if (_showcase && _peerBoard != null)
                Positioned.fill(
                  child: ThemeShowcase(
                    myBoard: boardThemeNotifier.value,
                    myPieces: pieceSetNotifier.value,
                    peerBoard: _peerBoard!,
                    peerPieces: _peerPieces!,
                    mySide: _mySide,
                    mineWins:
                        gameBoardOverride == boardThemeNotifier.value &&
                        gamePiecesOverride == pieceSetNotifier.value,
                  ),
                ),
              if (_peerLeft && !_isOver)
                Container(
                  color: _background.withValues(alpha: 0.86),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                    decoration: BoxDecoration(
                      color: _surface2,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          tr('friendLeft'),
                          style: TextStyle(
                            color: _ink,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 10),
                        FilledButton(
                          onPressed: _leave,
                          style: FilledButton.styleFrom(
                            backgroundColor: _accent,
                            foregroundColor: _onAccent,
                          ),
                          child: Text(tr('backToMenu')),
                        ),
                      ],
                    ),
                  ),
                ),
              if (_isOver && _resultReady && !_resultDismissed)
                Container(
                  color: _background.withValues(alpha: 0.86),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _ResultCard(
                    side: _mySide,
                    winner: _winner,
                    reason: _reason,
                    onRematch: _rematch,
                    onDismiss: () => setState(() => _resultDismissed = true),
                    onMenu: _leave,
                    onAnalysis:
                        _game.movesUci.isEmpty
                            ? null
                            : () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder:
                                    (_) => AnalysisPage(
                                      movesUci: _game.movesUci,
                                      perspective: _mySide,
                                    ),
                              ),
                            ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Row(
        children: [
          _HeaderChip(
            icon: Icons.arrow_back,
            label: tr('menu'),
            onTap: _askLeave,
          ),
          const Spacer(),
          _HeaderChip(
            icon: Icons.flag_outlined,
            label: tr('resign'),
            onTap: _isOver ? null : _confirmResign,
          ),
        ],
      ),
    );
  }

  Widget _bar(Side side, {required bool you}) {
    final isTurn = _game.turn == side && !_isOver;
    return Container(
      color: _surface1,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: side == Side.white ? Colors.white : Colors.black,
              shape: BoxShape.circle,
              border: Border.all(color: _ink.withValues(alpha: 0.4)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            you ? '${tr('you')} (${sideName(side)})' : sideName(side),
            style: const TextStyle(color: _ink, fontSize: 14),
          ),
          if (isTurn)
            Text(
              _game.isCheck ? tr('checkSuffix') : tr('toMove'),
              style: const TextStyle(color: _accent, fontSize: 14),
            ),
          const Spacer(),
          if (_clockMs > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                // Lichess clock: dark box, red in the last minute
                // for the player to move.
                color:
                    isTurn &&
                            (side == Side.white ? _whiteMs : _blackMs) <= 60000
                        ? const Color(0xFFB71C1C)
                        : const Color(0xFF262421),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Transform.scale(
                // Short heartbeat pulse in the last minute.
                scale:
                    isTurn &&
                            (side == Side.white ? _whiteMs : _blackMs) <= 60000
                        ? 1 +
                            0.07 *
                                (1 -
                                    ((side == Side.white
                                                ? _whiteMs
                                                : _blackMs) %
                                            1000) /
                                        1000)
                        : 1,
                child: Text(
                  _clockText(side == Side.white ? _whiteMs : _blackMs),
                  style: TextStyle(
                    color:
                        (side == Side.white ? _whiteMs : _blackMs) <= 60000
                            ? const Color(0xFFFF5252)
                            : _ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _historyStrip() {
    final sans = _game.sans;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: AlignmentDirectional.centerStart,
      child:
          sans.isEmpty
              ? Text(
                tr('noMovesYet'),
                style: TextStyle(color: _ink.withValues(alpha: 0.4)),
              )
              : ListView.builder(
                controller: _historyController,
                scrollDirection: Axis.horizontal,
                itemCount: sans.length,
                itemBuilder: (context, i) {
                  final label =
                      i.isEven ? '${i ~/ 2 + 1}. ${sans[i]}' : sans[i];
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _surface2,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          label,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color:
                                i == sans.length - 1
                                    ? _accent
                                    : _ink.withValues(alpha: 0.55),
                            fontSize: 13,
                            fontWeight:
                                i == sans.length - 1
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
    );
  }
}

/// The Play vs AI card on the home page.
/// Play vs AI setup: pick your colour and the engine's strength.
class AiSetupPage extends StatefulWidget {
  const AiSetupPage({super.key});

  @override
  State<AiSetupPage> createState() => _AiSetupPageState();
}

class _AiSetupPageState extends State<AiSetupPage> {
  Side _side = Side.white;
  AiLevel _level = AiLevel.medium;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _HeaderChip(
                    icon: Icons.arrow_back,
                    label: tr('menu'),
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                tr('playVsAi'),
                style: TextStyle(
                  color: _ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('aiSetupSub'),
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.55),
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 32),
              Text(
                tr('playAs'),
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.7),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _choiceButton(
                    label: tr('white'),
                    selected: _side == Side.white,
                    onTap: () => setState(() => _side = Side.white),
                  ),
                  const SizedBox(width: 10),
                  _choiceButton(
                    label: tr('black'),
                    selected: _side == Side.black,
                    onTap: () => setState(() => _side = Side.black),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Text(
                tr('difficulty'),
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.7),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final level in AiLevel.values) ...[
                    _choiceButton(
                      label: levelName(level),
                      selected: _level == level,
                      onTap: () => setState(() => _level = level),
                    ),
                    const SizedBox(width: 10),
                  ],
                ],
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder:
                          (_) => AiGamePage(humanSide: _side, level: _level),
                    ),
                  );
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: _onAccent,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
                child: Text(
                  tr('startGame'),
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: selected ? _accent : _surface2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side:
              selected
                  ? BorderSide.none
                  : BorderSide(color: _ink.withValues(alpha: 0.07)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(
              label,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? _onAccent : _ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The Play vs AI game screen: you against the built-in engine. The engine
/// thinks in an isolate, so the board stays smooth; its replies come with
/// the same Lichess sounds as every other mode.
class AiGamePage extends StatefulWidget {
  const AiGamePage({super.key, required this.humanSide, required this.level});

  final Side humanSide;
  final AiLevel level;

  @override
  State<AiGamePage> createState() => _AiGamePageState();
}

class _AiGamePageState extends State<AiGamePage> {
  final LocalGame _game = LocalGame();
  late final ChessboardController _controller;
  final ScrollController _historyController = ScrollController();
  bool _thinking = false;
  bool _resigned = false;
  bool _resultDismissed = false;

  Side get _human => widget.humanSide;
  Side get _engineSide => _human.opposite;
  bool get _isOver => _game.isGameOver || _resigned;
  Side? get _winner => _resigned ? _engineSide : _game.winner;
  String get _reason {
    if (_resigned) {
      return tr('resignation');
    }
    if (_game.isCheckmate) {
      return tr('checkmate');
    }
    if (_game.isStalemate) {
      return tr('stalemate');
    }
    return tr('draw');
  }

  @override
  void initState() {
    super.initState();
    _controller = ChessboardController(game: _buildGameData());
    _controller.addListener(_premoveSound);
    // Start Stockfish now so the first move's grade does not wait
    // for the engine process to spawn.
    StockfishEngine.ensureStarted();
    _startShowcase();
  }

  void _startShowcase() {
    final boards = allBoardThemes.keys.toList()..shuffle();
    final pieces = sharechessPieceSets.keys.toList()..shuffle();
    _otherBoard = boards.first;
    _otherPieces = pieces.first;
    _mineWins = DateTime.now().microsecond.isEven;
    gameBoardOverride = _mineWins ? boardThemeNotifier.value : _otherBoard;
    gamePiecesOverride = _mineWins ? pieceSetNotifier.value : _otherPieces;
    _showcaseTimer = Timer(const Duration(milliseconds: 3200), () {
      if (mounted) {
        setState(() => _themeShowcase = false);
        if (_game.turn == _engineSide && !_game.isGameOver) {
          _engineTurn();
        }
      }
    });
  }

  @override
  void dispose() {
    _showcaseTimer?.cancel();
    gameBoardOverride = null;
    gamePiecesOverride = null;
    _resultTimer?.cancel();
    _controller.removeListener(_premoveSound);
    _controller.dispose();
    _historyController.dispose();
    super.dispose();
  }

  GameData _buildGameData() {
    final position = _game.position;
    final humanTurn = position.turn == _human && !_thinking && !_isOver;
    return GameData(
      fen: position.fen,
      lastMove: displayLastMove(
        _game.lastMove,
        _game.sans.isEmpty ? null : _game.sans.last,
      ),
      playerSide: _human == Side.white ? PlayerSide.white : PlayerSide.black,
      validMoves:
          humanTurn ? makeLegalMoves(position) : const <Square, Set<Square>>{},
      sideToMove: position.turn,
      kingSquareInCheck:
          position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  void _syncBoard() {
    _controller.updatePosition(_buildGameData());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_historyController.hasClients) {
        _historyController.jumpTo(_historyController.position.maxScrollExtent);
      }
    });
  }

  Map<Square, Annotation> _liveAnnotations = const {};
  Timer? _liveTimer;
  LiveVerdict? _liveVerdict;
  final IllegalMoveDetector _illegal = IllegalMoveDetector();
  int _liveToken = 0;

  /// Game-result king markers: when the game ends they play on the
  /// board first, and the result card follows once they have shrunk
  /// to their corner badges.
  bool _resultReady = false;
  bool _resultArmed = false;
  int _resultSerial = 0;
  bool _themeShowcase = true;
  Timer? _showcaseTimer;
  late final String _otherBoard;
  late final String _otherPieces;
  late final bool _mineWins;
  Timer? _resultTimer;

  void _armResultEffect() {
    if (_resultArmed) {
      return;
    }
    _resultArmed = true;
    _recordHistory('ai', _winner, _game.movesUci);
    _resultSerial++;
    _resultReady = false;
    _resultTimer?.cancel();
    _resultTimer = Timer(const Duration(milliseconds: 1750), () {
      if (mounted) {
        setState(() => _resultReady = true);
      }
    });
  }

  void _disarmResultEffect() {
    _resultArmed = false;
    _resultReady = false;
    _resultTimer?.cancel();
  }

  /// Live analysis: a moment after a move, the engine grades it and
  /// the badge (!!, ?, ...) appears on its landing square. Runs in an
  /// isolate so play never waits; a token drops verdicts that arrive
  /// after the game has moved on (undo, restart, a faster next move).
  void _classifyLastMove(String fenBefore, String uci, String fenAfter) {
    final token = ++_liveToken;
    final sansCount = _game.sans.length;
    classifyPlayedMove(fenBefore: fenBefore, uci: uci, fenAfter: fenAfter)
        .then((verdict) {
          if (!mounted ||
              token != _liveToken ||
              _game.sans.length != sansCount) {
            return;
          }
          setState(() {
            _liveAnnotations = liveAnnotation(verdict);
            _liveVerdict = verdict;
          });
          // The quality mark stays at most two seconds; the next
          // move clears it sooner through _clearLive.
          _liveTimer?.cancel();
          _liveTimer = Timer(const Duration(seconds: 2), () {
            if (mounted) {
              setState(() {
                _liveAnnotations = const {};
                _liveVerdict = null;
              });
            }
          });
        })
        .catchError((Object _) {});
  }

  void _clearLive() {
    _liveTimer?.cancel();
    _liveToken++;
    _liveAnnotations = const {};
    _liveVerdict = null;
    _illegal.reset();
    _controller.premove = null;
  }

  void _playSound() {
    if (_game.sans.isEmpty) {
      return;
    }
    if (_game.isGameOver) {
      BoardSound.play(
        BoardSound.endSound(winner: _game.winner, perspective: _human),
      );
      return;
    }
    BoardSound.play(BoardSound.forSan(_game.sans.last));
  }

  void _onTouchedSquare(Square square) {
    final position = _game.position;
    final humanTurn = _game.turn == _human && !_thinking && !_isOver;
    final illegal = _illegal.onTouchDown(
      square,
      ownPieces: humanTurn ? piecesOf(position, _human) : const {},
      validMoves: humanTurn ? makeLegalMoves(position) : const {},
    );
    if (illegal) {
      BoardSound.play('illegal');
    }
  }

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    _illegal.onMovePlayed();
    if (_isOver || _thinking || _game.turn != _human) {
      return;
    }
    final fenBefore = _game.position.fen;
    if (_game.play(move)) {
      _resultDismissed = false;
      setState(_syncBoard);
      _playSound();
      _classifyLastMove(fenBefore, move.uci, _game.position.fen);
      if (!_game.isGameOver) {
        _engineTurn();
      } else {
        _armResultEffect();
      }
    }
  }

  /// How long the engine takes to answer, in total, so it feels like a
  /// person thinking rather than a machine gun: a level-based base plus
  /// a random part, different every move. Easy answers quickly, Hard
  /// ponders a little longer.
  Duration get _thinkTime {
    final (base, spread) = switch (widget.level) {
      AiLevel.easy => (500, 700),
      AiLevel.medium => (800, 1000),
      AiLevel.hard => (1100, 1400),
    };
    return Duration(milliseconds: base + math.Random().nextInt(spread));
  }

  Future<void> _engineTurn() async {
    if (_isOver || _game.turn != _engineSide) {
      return;
    }
    setState(() {
      _thinking = true;
      _syncBoard();
    });
    final stopwatch = Stopwatch()..start();
    String? uci;
    // Real Stockfish plays, capped by skill per level; the Dart
    // engine is only a fallback if Stockfish cannot start.
    final (skill, searchMs, varietyCp) = switch (widget.level) {
      AiLevel.easy => (2, 120, 140),
      AiLevel.medium => (8, 300, 70),
      AiLevel.hard => (20, 800, 30),
    };
    uci = await StockfishEngine.playMove(
      _game.position.fen,
      skill: skill,
      moveTimeMs: searchMs,
      varietyCp: varietyCp,
    );
    if (uci == null) {
      try {
        uci = await compute(bestMoveUciForFen, (
          _game.position.fen,
          widget.level.index,
        ));
      } catch (_) {
        final pick = ChessEngine().bestMove(_game.position, widget.level);
        uci = pick?.move.uci;
      }
    }
    // If the engine decided faster than a human would, hold the move
    // until the thinking time has passed.
    final remaining = _thinkTime - stopwatch.elapsed;
    if (remaining > Duration.zero) {
      await Future<void>.delayed(remaining);
    }
    if (!mounted || uci == null) {
      if (mounted) {
        setState(() => _thinking = false);
      }
      return;
    }
    final move = NormalMove.fromUci(uci);
    final fenBefore = _game.position.fen;
    if (_game.play(move)) {
      _playSound();
      _classifyLastMove(fenBefore, move.uci, _game.position.fen);
      if (_game.isGameOver) {
        _armResultEffect();
      }
    }
    setState(() {
      _thinking = false;
      _syncBoard();
    });
    _tryPremove();
  }

  /// Plays the queued premove the instant the human's turn starts,
  /// chess.com style; a premove the engine's reply made illegal is
  /// simply cancelled.
  Move? _lastPremove;
  final List<Move> _premoveQueue = [];

  /// The owner's chess.com premove sound, when a premove is queued.
  void _premoveSound() {
    final premove = _controller.premove;
    if (premove != null && premove != _lastPremove) {
      BoardSound.play('premove');
      if (multiPremoveNotifier.value && !_premoveQueue.contains(premove)) {
        _premoveQueue.add(premove);
      }
    }
    _lastPremove = premove;
  }

  void _tryPremove() {
    final premove =
        _premoveQueue.isNotEmpty
            ? _premoveQueue.removeAt(0)
            : _controller.premove;
    if (premove == null) {
      return;
    }
    _controller.premove = _premoveQueue.isNotEmpty ? _premoveQueue.first : null;
    if (!_isOver && _game.turn == _human && _game.position.isLegal(premove)) {
      _onMove(premove);
    } else {
      _premoveQueue.clear();
      _controller.premove = null;
    }
  }

  void _undo() {
    if (_thinking || !_game.canUndo) {
      return;
    }
    BoardSound.play('move');
    // Take back the engine's reply and your last move together, so it is
    // your turn again on the position you remember.
    _game.undo();
    if (_game.canUndo && _game.turn != _human) {
      _game.undo();
    }
    _resigned = false;
    _resultDismissed = false;
    _clearLive();
    _disarmResultEffect();
    setState(_syncBoard);
    if (_game.turn == _engineSide && !_game.isGameOver) {
      _engineTurn();
    }
  }

  void _restart() {
    _game.restart();
    _resigned = false;
    _resultDismissed = false;
    _clearLive();
    _disarmResultEffect();
    setState(_syncBoard);
    if (_game.turn == _engineSide) {
      _engineTurn();
    }
  }

  Future<void> _confirmResign() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Text(
            tr('resign'),
            style: const TextStyle(
              color: _ink,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          content: Text(
            tr('resignConfirm'),
            style: TextStyle(color: _ink.withValues(alpha: 0.75), fontSize: 14),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(tr('cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(tr('resign')),
            ),
          ],
        );
      },
    );
    if (yes == true) {
      _resign();
    }
  }

  void _resign() {
    if (_isOver) {
      return;
    }
    _controller.premove = null;
    setState(() => _resigned = true);
    _armResultEffect();
    BoardSound.play(
      BoardSound.endSound(winner: _engineSide, perspective: _human),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ChessboardSettings(
      pieceAssets: currentPieceAssets,
      colorScheme: qualityTintScheme(
        _liveVerdict == null ? null : classColor(_liveVerdict!.cls),
      ),
      blindfoldMode: false,
      // Premoves the chess.com way, while the engine thinks.
      enablePremoves: true,
      drawShape: DrawShapeOptions(enable: false),
      animationDuration: Duration(milliseconds: 200),
    );
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                const chromeHeight = 196.0;
                final boardSize = math.min(
                  constraints.maxWidth,
                  math.max(0.0, constraints.maxHeight - chromeHeight),
                );
                return Column(
                  children: [
                    _header(),
                    const Spacer(),
                    _bar(_engineSide, isEngine: true),
                    SizedBox(
                      width: boardSize,
                      height: boardSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          BoardTouchTracker(
                            boardSize: boardSize,
                            orientation: _human,
                            detector: _illegal,
                            onIllegal: () => BoardSound.play('illegal'),
                            child: Chessboard(
                              controller: _controller,
                              size: boardSize,
                              settings: settings,
                              orientation: _human,
                              onMove: _onMove,
                              onTouchedSquare: _onTouchedSquare,
                              annotations: _liveAnnotations,
                              squareHighlights:
                                  _liveVerdict == null
                                      ? const {}
                                      : qualityTintHighlights(
                                        kingSquares: _liveVerdict!.kingTint,
                                        rookSquares: _liveVerdict!.rookTint,
                                        color: classColor(_liveVerdict!.cls),
                                      ),
                            ),
                          ),
                          if (_isOver)
                            _kingMarkers(
                              game: _game,
                              winner: _winner,
                              outcome:
                                  _resigned
                                      ? KingOutcome.resignation
                                      : (_game.isCheckmate
                                          ? KingOutcome.checkmate
                                          : KingOutcome.draw),
                              boardSize: boardSize,
                              orientation: _human,
                              serial: _resultSerial,
                            ),
                        ],
                      ),
                    ),
                    _bar(_human, isEngine: false),
                    _historyStrip(),
                    const Spacer(),
                  ],
                );
              },
            ),
            if (_themeShowcase)
              Positioned.fill(
                child: ThemeShowcase(
                  myBoard: boardThemeNotifier.value,
                  myPieces: pieceSetNotifier.value,
                  peerBoard: _otherBoard,
                  peerPieces: _otherPieces,
                  mySide: _human,
                  mineWins: _mineWins,
                ),
              ),
            if (_isOver && _resultReady && !_resultDismissed)
              Container(
                color: _background.withValues(alpha: 0.86),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ResultCard(
                  side: _human,
                  winner: _winner,
                  reason: _reason,
                  onRematch: _restart,
                  onDismiss: () => setState(() => _resultDismissed = true),
                  onMenu: () => Navigator.of(context).pop(),
                  onAnalysis:
                      _game.movesUci.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder:
                                  (_) => AnalysisPage(
                                    movesUci: _game.movesUci,
                                    perspective: _human,
                                  ),
                            ),
                          ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          _HeaderChip(
            icon: Icons.arrow_back,
            label: tr('menu'),
            onTap: () => Navigator.of(context).pop(),
          ),
          const Spacer(),
          _HeaderChip(
            icon: Icons.smart_toy_outlined,
            label: '${tr('aiWord')} · ${levelName(widget.level)}',
          ),
          const SizedBox(width: 8),
          _HeaderChip(
            icon: Icons.flag_outlined,
            label: tr('resign'),
            onTap: _isOver ? null : _confirmResign,
          ),
        ],
      ),
    );
  }

  Widget _bar(Side side, {required bool isEngine}) {
    final isTurn = _game.turn == side && !_isOver;
    return Container(
      color: _surface1,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        children: [
          const SizedBox(width: 4),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: side == Side.white ? Colors.white : Colors.black,
              shape: BoxShape.circle,
              border: Border.all(color: _ink.withValues(alpha: 0.4)),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            isEngine
                ? '${tr('aiWord')} (${sideName(side)})'
                : '${tr('you')} (${sideName(side)})',
            style: const TextStyle(color: _ink, fontSize: 14),
          ),
          if (isTurn)
            Text(
              _game.isCheck ? tr('checkSuffix') : tr('toMove'),
              style: const TextStyle(color: _accent, fontSize: 14),
            ),
          const Spacer(),
          if (!isEngine) ...[
            IconButton(
              onPressed: _game.canUndo && !_thinking ? _undo : null,
              icon: Icon(
                langNotifier.value.isRtl ? Icons.redo : Icons.undo,
                size: 20,
              ),
              color: _ink,
              tooltip: tr('undo'),
            ),
            IconButton(
              onPressed: _thinking ? null : _restart,
              icon: const Icon(Icons.refresh, size: 20),
              color: _ink,
              tooltip: tr('restart'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _historyStrip() {
    final sans = _game.sans;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      alignment: AlignmentDirectional.centerStart,
      child:
          sans.isEmpty
              ? Text(
                tr('noMovesYet'),
                style: TextStyle(color: _ink.withValues(alpha: 0.4)),
              )
              : ListView.builder(
                controller: _historyController,
                scrollDirection: Axis.horizontal,
                itemCount: sans.length,
                itemBuilder: (context, i) {
                  final label =
                      i.isEven ? '${i ~/ 2 + 1}. ${sans[i]}' : sans[i];
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _surface2,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          label,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            color:
                                i == sans.length - 1
                                    ? _accent
                                    : _ink.withValues(alpha: 0.55),
                            fontSize: 13,
                            fontWeight:
                                i == sans.length - 1
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
    );
  }
}
