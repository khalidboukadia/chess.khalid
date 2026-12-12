import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'book.dart';
import 'engine.dart';
import 'stockfish.dart';
import 'game.dart';
import 'l10n.dart';
import 'sound.dart';
import 'board_effects.dart';

// The app palette (same values as main.dart).
const Color _background = Color(0xFF0C0F0E);
const Color _surface1 = Color(0xFF161B19);
const Color _surface2 = Color(0xFF1F2623);
const Color _accent = Color(0xFF35E07E);
const Color _ink = Colors.white;

/// How good a played move was, Lichess/Chess.com style. Ordered from
/// best to worst for display purposes only.
enum MoveClass {
  brilliant,
  great,
  best,
  excellent,
  good,
  book,
  inaccuracy,
  mistake,
  blunder,
  miss,
}

Color classColor(MoveClass c) => switch (c) {
  MoveClass.brilliant => const Color(0xFF21C43A),
  MoveClass.great => const Color(0xFF629924),
  MoveClass.best => const Color(0xFF629924),
  MoveClass.excellent => const Color(0xFF629924),
  MoveClass.good => const Color(0xFF629924),
  MoveClass.book => const Color(0xFFA88865),
  MoveClass.inaccuracy => const Color(0xFFF075E1),
  MoveClass.mistake => const Color(0xFFE69D00),
  MoveClass.blunder => const Color(0xFFDF5353),
  MoveClass.miss => const Color(0xFFDF5353),
};

/// The class's icon from Lichess' own flair set (the exact PNG files
/// from lichess-org/lila, public/flair/img), or null for classes
/// Lichess ships no icon for (good keeps its checkmark glyph).
String? classIconAsset(MoveClass c) => switch (c) {
  MoveClass.brilliant => 'assets/flair/brilliant.png',
  MoveClass.great => 'assets/flair/great.png',
  MoveClass.best => 'assets/flair/best.png',
  MoveClass.excellent => 'assets/flair/excellent.png',
  MoveClass.good => null,
  MoveClass.book => 'assets/flair/book.png',
  MoveClass.inaccuracy => 'assets/flair/inaccuracy.png',
  MoveClass.mistake => 'assets/flair/mistake.png',
  MoveClass.blunder => 'assets/flair/blunder.png',
  MoveClass.miss => 'assets/flair/miss.png',
};

/// The class icon as a widget: Lichess' flair image when one exists,
/// the glyph in the class colour otherwise.
Widget classIconWidget(MoveClass c, {double size = 18}) {
  final asset = classIconAsset(c);
  if (asset != null) {
    return Image.asset(asset, width: size, height: size);
  }
  return Text(
    classGlyph(c),
    style: TextStyle(
      color: classColor(c),
      fontSize: size * 0.85,
      fontWeight: FontWeight.w800,
      fontFamilyFallback: const ['Noto Sans Symbols', 'Noto Sans Symbols 2'],
    ),
  );
}

/// The short glyph shown next to a move and (for the notable classes)
/// as a badge on the board, exactly like the Lichess analysis board.
String classGlyph(MoveClass c) => switch (c) {
  MoveClass.brilliant => '!!',
  MoveClass.great => '!',
  MoveClass.best => '★',
  MoveClass.excellent => '✓',
  MoveClass.good => '✓',
  MoveClass.book => 'B',
  MoveClass.inaccuracy => '?!',
  MoveClass.mistake => '?',
  MoveClass.blunder => '??',
  MoveClass.miss => '✕',
};

/// The badge drawn on the board for a move, or null for the quiet
/// classes (Lichess only badges the notable ones).
String? boardSymbol(MoveClass c) => switch (c) {
  MoveClass.excellent || MoveClass.good || MoveClass.book => null,
  _ => classGlyph(c),
};

String className(MoveClass c) => switch (c) {
  MoveClass.brilliant => tr('clsBrilliant'),
  MoveClass.great => tr('clsGreat'),
  MoveClass.best => tr('clsBest'),
  MoveClass.excellent => tr('clsExcellent'),
  MoveClass.good => tr('clsGood'),
  MoveClass.book => tr('clsBook'),
  MoveClass.inaccuracy => tr('clsInaccuracy'),
  MoveClass.mistake => tr('clsMistake'),
  MoveClass.blunder => tr('clsBlunder'),
  MoveClass.miss => tr('clsMiss'),
};

/// Winning chances (0–100) for the side the centipawn score favours,
/// using Lichess' own conversion. Mate-range scores clamp to ~100.
double winPercent(int cp) {
  final capped = cp.clamp(-1500, 1500).toDouble();
  return 50 + 50 * (2 / (1 + math.exp(-0.00368208 * capped)) - 1);
}

/// Per-move accuracy from the win% drop (the formula Chess.com
/// publishes for its accuracy score).
double moveAccuracy(double winDrop) {
  final drop = math.max(0.0, winDrop);
  return (103.1668 * math.exp(-0.04354 * drop) - 3.1669)
      .clamp(0.0, 100.0)
      .toDouble();
}

/// Classifies a move from the mover's winning chances before and after
/// it. [isBest] means it matches the engine's top choice; [isSacrifice]
/// means it gives up material on the surface (see [isSacrifice]).
MoveClass classifyMove({
  required double winBefore,
  required double winAfter,
  required bool isBest,
  required bool isSacrifice,
}) {
  final drop = winBefore - winAfter;
  if (isBest || drop <= 0.5) {
    // Brilliant is rare: only the engine's own top move, a real
    // material sacrifice, and a position that is not already won
    // or lost. Everything else the engine loves is just Best.
    final brilliant =
        isBest && isSacrifice && winBefore >= 35 && winBefore <= 90;
    return brilliant ? MoveClass.brilliant : MoveClass.best;
  }
  if (winBefore >= 70 && drop >= 20) {
    return MoveClass.miss;
  }
  if (drop <= 1.5) {
    return MoveClass.great;
  }
  if (drop <= 3) {
    return MoveClass.excellent;
  }
  if (drop <= 6) {
    return MoveClass.good;
  }
  if (drop <= 12) {
    return MoveClass.inaccuracy;
  }
  if (drop <= 20) {
    return MoveClass.mistake;
  }
  return MoveClass.blunder;
}

int _pieceValue(Role role) => switch (role) {
  Role.pawn => 100,
  Role.knight => 300,
  Role.bishop => 320,
  Role.rook => 500,
  Role.queen => 900,
  Role.king => 20000,
};

/// Whether [move] hands material to the opponent on the surface: the
/// moved piece lands where a cheaper enemy piece can take it, and it is
/// not defended well enough to win the exchange. Only used — together
/// with "the engine agrees it's best" — to award Brilliant.
bool isSacrifice(Position before, Move move) {
  if (move is! NormalMove) {
    return false;
  }
  final Position after;
  try {
    after = before.play(move);
  } on PlayException {
    return false;
  }
  final dest = move.to;
  final piece = after.board.pieceAt(dest);
  if (piece == null || piece.color != before.turn) {
    return false;
  }
  if (piece.role == Role.king || piece.role == Role.pawn) {
    return false;
  }
  // What was captured on the way in offsets the loss: taking a
  // defended queen with a rook is a win, not a sacrifice.
  final captured = before.board.pieceAt(dest);
  final capturedValue = captured == null ? 0 : _pieceValue(captured.role);
  // Static exchange on the destination square: both sides capture
  // with their cheapest piece until one side stops. The mover's
  // net material loss must be real (a minor piece or more).
  List<int> valuesOf(Side side) {
    final values = <int>[];
    for (final square in after.board.attacksTo(dest, side).squares) {
      final attacker = after.board.pieceAt(square);
      if (attacker != null) {
        values.add(_pieceValue(attacker.role));
      }
    }
    return values..sort();
  }

  final attackers = valuesOf(before.turn.opposite);
  final defenders = valuesOf(before.turn);
  if (attackers.isEmpty) {
    return false;
  }
  // Gains list from the opponent's point of view.
  final gains = <int>[_pieceValue(piece.role)];
  var onSquare = attackers.removeAt(0);
  var turn = 0; // 0 = defender recaptures next
  while (true) {
    final pool = turn == 0 ? defenders : attackers;
    if (pool.isEmpty) {
      break;
    }
    gains.add(onSquare - gains.last);
    onSquare = pool.removeAt(0);
    turn = 1 - turn;
  }
  for (var i = gains.length - 2; i >= 0; i--) {
    gains[i] = -math.max(-gains[i], gains[i + 1]);
  }
  final netLoss = gains[0] - capturedValue;
  return netLoss >= 200;
}

/// The engine's verdict on one position: its best move and the score
/// in centipawns from the side to move's perspective.
class PositionEval {
  const PositionEval(this.bestUci, this.scoreCp);
  final String bestUci;
  final int scoreCp;
}

/// One analysed move of the game.
class MoveAnalysis {
  const MoveAnalysis({
    required this.san,
    required this.uci,
    required this.mover,
    required this.cls,
    required this.evalWhiteBefore,
    required this.evalWhiteAfter,
    required this.bestSan,
    required this.bestUci,
    required this.winBefore,
    required this.winAfter,
    required this.accuracy,
  });

  final String san;
  final String uci;
  final Side mover;
  final MoveClass cls;

  /// Evaluations in centipawns from White's perspective.
  final int evalWhiteBefore;
  final int evalWhiteAfter;

  /// The engine's preferred move in the position before this move.
  final String bestSan;
  final String bestUci;

  /// The mover's winning chances before and after the move.
  final double winBefore;
  final double winAfter;
  final double accuracy;

  bool get wasBest => cls == MoveClass.best || cls == MoveClass.brilliant;
}

/// Builds the per-move analyses from the per-position engine verdicts.
/// [evals] must hold one entry per position (moves + 1).
List<MoveAnalysis> buildAnalyses({
  required List<Position> positions,
  required List<String> sans,
  required List<String> ucis,
  required List<PositionEval> evals,
  bool Function(String fenBefore, String uci)? isBook,
}) {
  int evalWhite(int i) =>
      positions[i].turn == Side.white ? evals[i].scoreCp : -evals[i].scoreCp;
  final result = <MoveAnalysis>[];
  for (var i = 0; i < ucis.length; i++) {
    final mover = positions[i].turn;
    final before = evalWhite(i);
    final after = evalWhite(i + 1);
    final winBefore = winPercent(mover == Side.white ? before : -before);
    final winAfter = winPercent(mover == Side.white ? after : -after);
    final move = NormalMove.fromUci(ucis[i]);
    final bestUci = evals[i].bestUci;
    var bestSan = '';
    if (bestUci.isNotEmpty) {
      bestSan = positions[i].makeSan(NormalMove.fromUci(bestUci)).$2;
    }
    final isBestMove = bestUci.isNotEmpty && bestUci == ucis[i];
    var cls = classifyMove(
      winBefore: winBefore,
      winAfter: winAfter,
      isBest: isBestMove,
      isSacrifice: isSacrifice(positions[i], move),
    );
    // A known theory move is a Book move, unless the engine calls it
    // an error (or a brilliancy, which keeps its glory).
    if (isBook != null &&
        cls != MoveClass.brilliant &&
        cls != MoveClass.mistake &&
        cls != MoveClass.blunder &&
        cls != MoveClass.miss &&
        isBook(positions[i].fen, ucis[i])) {
      cls = MoveClass.book;
    }
    result.add(
      MoveAnalysis(
        san: sans[i],
        uci: ucis[i],
        mover: mover,
        cls: cls,
        evalWhiteBefore: before,
        evalWhiteAfter: after,
        bestSan: bestSan,
        bestUci: bestUci,
        winBefore: winBefore,
        winAfter: winAfter,
        accuracy: moveAccuracy(winBefore - winAfter),
      ),
    );
  }
  return result;
}

/// Formats a White-perspective centipawn score the Lichess way:
/// +1.2, -0.7, or M3 for a forced mate.
String formatEval(int evalWhite) {
  if (evalWhite.abs() >= 100000) {
    return '#';
  }
  if (evalWhite.abs() >= 99000) {
    final mateIn = (100000 - evalWhite.abs() + 1) ~/ 2;
    return evalWhite > 0 ? 'M$mateIn' : '-M$mateIn';
  }
  final pawns = evalWhite / 100.0;
  final sign = pawns > 0 ? '+' : '';
  return '$sign${pawns.toStringAsFixed(1)}';
}

/// The Lichess-style game review screen: the same chessground board,
/// an evaluation bar, the engine's best-move arrows drawn on the board,
/// !! / ? badges on the moves that earned them, and the full move list
/// with a glyph and colour per move. Analysis runs on the app's own
/// Dart engine at its expert settings (see [ChessEngine.analyzeMove]).
class AnalysisPage extends StatefulWidget {
  const AnalysisPage({
    super.key,
    required this.movesUci,
    this.perspective,
    this.precomputedAnalyses,
    this.precomputedEvals,
  });

  /// The finished game's moves, UCI notation.
  final List<String> movesUci;

  /// The side the user played (null for a local two-player game): the
  /// board starts oriented for them.
  final Side? perspective;

  /// Test/screenshot hooks: skip the engine and show these instead.
  final List<MoveAnalysis>? precomputedAnalyses;
  final List<PositionEval>? precomputedEvals;

  @override
  State<AnalysisPage> createState() => _AnalysisPageState();
}

class _AnalysisPageState extends State<AnalysisPage> {
  late final List<Position> _positions;
  late final List<String> _sans;
  late List<PositionEval> _evals;
  List<MoveAnalysis> _analyses = const [];
  late ChessboardController _controller;
  late Side _orientation;
  int _index = 0;
  int _done = 0;
  bool _computing = true;
  bool _cancelled = false;
  final Map<int, List<String>> _pvCache = {};
  int _pvToken = 0;

  @override
  void initState() {
    super.initState();
    _positions = <Position>[Chess.initial];
    for (final uci in widget.movesUci) {
      _positions.add(_positions.last.play(NormalMove.fromUci(uci)));
    }
    _sans = LocalGame.fromMoves(widget.movesUci).sans;
    _orientation = widget.perspective ?? Side.white;
    _index = _positions.length - 1;
    _controller = ChessboardController(game: _dataFor(_index));
    final preEvals = widget.precomputedEvals;
    final preAnalyses = widget.precomputedAnalyses;
    if (preEvals != null && preAnalyses != null) {
      _evals = preEvals;
      _analyses = preAnalyses;
      _computing = false;
      _done = _positions.length;
      WidgetsBinding.instance.addPostFrameCallback((_) => _ensurePv(_index));
    } else {
      _evals = const [];
      _runAnalysis();
    }
  }

  @override
  void dispose() {
    _cancelled = true;
    _controller.dispose();
    super.dispose();
  }

  Future<void> _runAnalysis() async {
    final evals = <PositionEval>[];
    for (var i = 0; i < _positions.length; i++) {
      if (_cancelled) {
        return;
      }
      final fen = _positions[i].fen;
      final result = await evalExpertFen(fen);
      evals.add(PositionEval(result.$1, result.$2));
      if (mounted) {
        setState(() => _done = i + 1);
      }
    }
    if (!mounted || _cancelled) {
      return;
    }
    try {
      await BookDb.load();
    } catch (_) {
      // No book data: the review simply has no Book moves.
    }
    if (!mounted || _cancelled) {
      return;
    }
    setState(() {
      _evals = evals;
      _analyses = buildAnalyses(
        positions: _positions,
        sans: _sans,
        ucis: widget.movesUci,
        evals: evals,
        isBook: BookDb.isBookMove,
      );
      _computing = false;
      _controller.updatePosition(_dataFor(_index));
    });
    _ensurePv(_index);
  }

  GameData _dataFor(int index) {
    final position = _positions[index];
    return GameData(
      fen: position.fen,
      lastMove:
          index > 0
              ? displayLastMove(
                NormalMove.fromUci(widget.movesUci[index - 1]),
                _sans[index - 1],
              )
              : null,
      playerSide: PlayerSide.none,
      validMoves: const {},
      sideToMove: position.turn,
      kingSquareInCheck:
          position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  void _goTo(int index) {
    final clamped = index.clamp(0, _positions.length - 1);
    if (clamped == _index) {
      return;
    }
    BoardSound.play('move');
    setState(() {
      _index = clamped;
      _controller.updatePosition(_dataFor(_index));
    });
    _ensurePv(_index);
  }

  /// Chains the engine's best moves from the shown position (best move,
  /// best reply, one more) so the board can draw the principal
  /// variation as fading arrows, like Lichess. Runs on demand per
  /// position and caches the result.
  Future<void> _ensurePv(int index) async {
    if (_computing || _pvCache.containsKey(index)) {
      return;
    }
    final token = ++_pvToken;
    final line = <String>[];
    var position = _positions[index];
    var bestUci = index < _evals.length ? _evals[index].bestUci : '';
    if (widget.precomputedEvals != null) {
      if (bestUci.isNotEmpty) {
        setState(() => _pvCache[index] = [bestUci]);
      }
      return;
    }
    for (var step = 0; step < 3; step++) {
      if (bestUci.isEmpty || position.isGameOver) {
        break;
      }
      line.add(bestUci);
      position = position.play(NormalMove.fromUci(bestUci));
      if (step < 2) {
        final result = await evalExpertFen(position.fen);
        bestUci = result.$1;
      }
    }
    if (!mounted || _cancelled || token != _pvToken) {
      return;
    }
    setState(() => _pvCache[index] = line);
  }

  Set<Shape> _shapes() {
    final line = _pvCache[_index];
    if (line == null || line.isEmpty) {
      return const {};
    }
    final colors = <Color>[
      _accent.withValues(alpha: 0.9),
      const Color(0xFF4A90D9).withValues(alpha: 0.75),
      const Color(0xFF4A90D9).withValues(alpha: 0.5),
    ];
    final shapes = <Shape>{};
    var position = _positions[_index];
    for (var i = 0; i < line.length; i++) {
      final move = NormalMove.fromUci(line[i]);
      // Castling is encoded king-to-rook; the arrow must point
      // where the king actually lands.
      final dest = moveDisplaySquares(position, move).badge;
      shapes.add(Arrow(color: colors[i], orig: move.from, dest: dest));
      position = position.play(move);
    }
    return shapes;
  }

  Map<Square, Annotation> _annotations() {
    if (_index == 0 || _index - 1 >= _analyses.length) {
      return const {};
    }
    final analysis = _analyses[_index - 1];
    final symbol = boardSymbol(analysis.cls);
    if (symbol == null) {
      return const {};
    }
    final move = NormalMove.fromUci(analysis.uci);
    final badge = moveDisplaySquares(_positions[_index - 1], move).badge;
    return {badge: Annotation(symbol: symbol, color: classColor(analysis.cls))};
  }

  int _evalWhiteAt(int index) {
    if (index >= _evals.length) {
      return 0;
    }
    return _positions[index].turn == Side.white
        ? _evals[index].scoreCp
        : -_evals[index].scoreCp;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            if (_computing)
              _progress()
            else ...[
              _summaryCard(),
              const SizedBox(height: 8),
              _boardRow(),
              const SizedBox(height: 6),
              _infoLine(),
              _controls(),
              const Divider(color: _surface2, height: 1),
              Expanded(child: _moveList()),
            ],
          ],
        ),
      ),
    );
  }

  Widget _header() {
    return Row(
      children: [
        TextButton.icon(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back, size: 18),
          label: Text(tr('menu')),
          style: TextButton.styleFrom(foregroundColor: _ink),
        ),
        const Spacer(),
        Text(
          tr('analysis'),
          style: const TextStyle(
            color: _ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        IconButton(
          onPressed: () => setState(() => _orientation = _orientation.opposite),
          icon: const Icon(Icons.swap_vert, size: 22),
          color: _ink,
          tooltip: tr('flipBoard'),
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _progress() {
    final total = _positions.length;
    return Expanded(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CircularProgressIndicator(color: _accent),
              const SizedBox(height: 20),
              Text(
                tr('analyzing'),
                style: const TextStyle(color: _ink, fontSize: 16),
              ),
              const SizedBox(height: 6),
              Text(
                '$_done / $total',
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.6),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: total == 0 ? 0 : _done / total,
                color: _accent,
                backgroundColor: _surface2,
              ),
              const SizedBox(height: 16),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(tr('cancel')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryCard() {
    Widget sideSummary(Side side) {
      final moves = _analyses.where((a) => a.mover == side).toList();
      final accuracy =
          moves.isEmpty
              ? 0.0
              : moves.map((a) => a.accuracy).reduce((a, b) => a + b) /
                  moves.length;
      final counts = <MoveClass, int>{};
      for (final move in moves) {
        counts[move.cls] = (counts[move.cls] ?? 0) + 1;
      }
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 86,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    side == Side.white ? tr('white') : tr('black'),
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${tr('accuracy')} ${accuracy.toStringAsFixed(0)}',
                    style: TextStyle(
                      color: _ink.withValues(alpha: 0.65),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final cls in MoveClass.values)
                    if ((counts[cls] ?? 0) > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: classColor(cls).withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            classIconWidget(cls, size: 14),
                            const SizedBox(width: 4),
                            Text(
                              '${counts[cls]}',
                              style: TextStyle(
                                color: classColor(cls),
                                fontSize: 12,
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
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: _surface1,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _ink.withValues(alpha: 0.07)),
      ),
      child: Column(
        children: [sideSummary(Side.white), sideSummary(Side.black)],
      ),
    );
  }

  Widget _boardRow() {
    final evalWhite = _evalWhiteAt(_index);
    final whiteShare = winPercent(evalWhite) / 100.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final boardSize = constraints.maxWidth - 34;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Container(
                width: 20,
                height: boardSize,
                decoration: BoxDecoration(
                  color: const Color(0xFF3A3A3A),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: _ink.withValues(alpha: 0.15)),
                ),
                child: Column(
                  children: [
                    Expanded(
                      flex: ((1 - whiteShare) * 1000).round(),
                      child: const SizedBox(),
                    ),
                    Expanded(
                      flex: (whiteShare * 1000).round(),
                      child: Container(
                        decoration: const BoxDecoration(
                          color: Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.vertical(
                            bottom: Radius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Chessboard(
                controller: _controller,
                size: boardSize,
                orientation: _orientation,
                settings: ChessboardSettings(
                  pieceAssets: currentPieceAssets,
                  // The shown move's from/to squares take its class
                  // colour, same as the badge on its landing square.
                  colorScheme: qualityTintScheme(
                    _index > 0 && _index - 1 < _analyses.length
                        ? classColor(_analyses[_index - 1].cls)
                        : null,
                  ),
                  enablePremoves: false,
                  drawShape: const DrawShapeOptions(enable: false),
                  animationDuration: const Duration(milliseconds: 200),
                ),
                shapes: _shapes(),
                annotations: _annotations(),
                squareHighlights:
                    _index > 0 && _index - 1 < _analyses.length
                        ? qualityTintHighlights(
                          kingSquares:
                              moveDisplaySquares(
                                _positions[_index - 1],
                                NormalMove.fromUci(_analyses[_index - 1].uci),
                              ).kingTint,
                          rookSquares:
                              moveDisplaySquares(
                                _positions[_index - 1],
                                NormalMove.fromUci(_analyses[_index - 1].uci),
                              ).rookTint,
                          color: classColor(_analyses[_index - 1].cls),
                        )
                        : const {},
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _infoLine() {
    final evalWhite = _evalWhiteAt(_index);
    if (_index == 0) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Row(
          children: [
            Text(
              formatEval(evalWhite),
              style: const TextStyle(
                color: _accent,
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              tr('startPosition'),
              style: TextStyle(
                color: _ink.withValues(alpha: 0.7),
                fontSize: 14,
              ),
            ),
          ],
        ),
      );
    }
    final analysis = _analyses[_index - 1];
    final color = classColor(analysis.cls);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: classIconWidget(analysis.cls, size: 16),
          ),
          const SizedBox(width: 8),
          Text(
            '${analysis.san} · ${className(analysis.cls)}',
            style: const TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            formatEval(evalWhite),
            style: const TextStyle(
              color: _accent,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (!analysis.wasBest && analysis.bestSan.isNotEmpty) ...[
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                '${tr('bestWas')} ${analysis.bestSan}',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.65),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _controls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: () => _goTo(0),
          icon: Icon(
            langNotifier.value.isRtl ? Icons.skip_next : Icons.skip_previous,
          ),
          color: _ink,
        ),
        IconButton(
          onPressed: () => _goTo(_index - 1),
          icon: Icon(
            langNotifier.value.isRtl ? Icons.chevron_right : Icons.chevron_left,
            size: 30,
          ),
          color: _ink,
        ),
        IconButton(
          onPressed: () => _goTo(_index + 1),
          icon: Icon(
            langNotifier.value.isRtl ? Icons.chevron_left : Icons.chevron_right,
            size: 30,
          ),
          color: _ink,
        ),
        IconButton(
          onPressed: () => _goTo(_positions.length - 1),
          icon: Icon(
            langNotifier.value.isRtl ? Icons.skip_previous : Icons.skip_next,
          ),
          color: _ink,
        ),
      ],
    );
  }

  Widget _moveList() {
    final rows = <Widget>[];
    for (var moveNo = 0; moveNo * 2 < _analyses.length; moveNo++) {
      final white = _analyses[moveNo * 2];
      final black =
          moveNo * 2 + 1 < _analyses.length ? _analyses[moveNo * 2 + 1] : null;
      rows.add(
        Row(
          children: [
            SizedBox(
              width: 40,
              child: Text(
                '${moveNo + 1}.',
                textAlign: TextAlign.center,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  color: _ink.withValues(alpha: 0.55),
                  fontSize: 14,
                ),
              ),
            ),
            Expanded(child: _moveCell(white, moveNo * 2 + 1)),
            Expanded(
              child:
                  black == null
                      ? const SizedBox()
                      : _moveCell(black, moveNo * 2 + 2),
            ),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(vertical: 6),
      children: rows,
    );
  }

  Widget _moveCell(MoveAnalysis analysis, int positionIndex) {
    final selected = _index == positionIndex;
    return GestureDetector(
      onTap: () => _goTo(positionIndex),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? _surface2 : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border:
              selected
                  ? Border.all(color: _accent.withValues(alpha: 0.5))
                  : null,
        ),
        child: Row(
          children: [
            Text(
              analysis.san,
              style: TextStyle(
                color: _ink,
                fontSize: 14.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(width: 6),
            classIconWidget(analysis.cls, size: 16),
          ],
        ),
      ),
    );
  }
}

/// A live verdict on the move just played: its class and the square it
/// landed on (where the badge is drawn).
class LiveVerdict {
  const LiveVerdict(this.cls, this.badge, this.kingTint, this.rookTint);
  final MoveClass cls;

  /// Where the quality badge sits (the king's landing square when
  /// castling) and the tinted squares while it shows: the moved
  /// piece's from/to in the class colour, plus the rook's pair in
  /// its own colour when castling. See moveDisplaySquares.
  final Square badge;
  final Set<Square> kingTint;
  final Set<Square> rookTint;
}

/// Expert evaluation of one position: Stockfish (300ms) when the
/// native engine is available, the Dart engine at expert depth
/// otherwise. Same (bestMoveUci, scoreCp) shape as [analyzeFen].
///
/// 300ms, not the original 800ms: a 40-move review was 41 sequential
/// searches ≈ 33 seconds of waiting (the owner flagged the analysis
/// page as slow, 2026-12-10). Stockfish 13 at 300ms is still far
/// stronger than the win%-band classification needs, and positions
/// already evaluated during live play are reused from the engine
/// cache, so reviewing a just-played game is near-instant.
Future<(String, int)> evalExpertFen(String fen) async {
  final sf = await StockfishEngine.evaluate(fen, moveTimeMs: 1000);
  if (sf != null) {
    return sf;
  }
  try {
    return await compute(analyzeFen, fen);
  } catch (_) {
    return analyzeFen(fen);
  }
}

/// Live evaluation of one position: Stockfish (150ms) when
/// available, the Dart engine at live depth otherwise. 150ms of
/// Stockfish is far stronger than the classification bands need,
/// and keeps the badge/tint delay after a move barely noticeable;
/// the position before the move is normally already in the eval
/// cache from the previous move, so one search is all that runs.
Future<(String, int)> evalLiveFen(String fen) async {
  final sf = await StockfishEngine.evaluate(fen, moveTimeMs: 500);
  if (sf != null) {
    return sf;
  }
  try {
    return await compute(analyzeFenLive, fen);
  } catch (_) {
    return analyzeFenLive(fen);
  }
}

/// Classifies the move that took the game from [fenBefore] to
/// [fenAfter], at live strength ([analyzeFenLive]). Runs in an isolate
/// so the board never waits for it; the verdict simply arrives a
/// moment after the move.
Future<LiveVerdict> classifyPlayedMove({
  required String fenBefore,
  required String uci,
  required String fenAfter,
}) async {
  final before = await evalLiveFen(fenBefore);
  final after = await evalLiveFen(fenAfter);
  final position = Chess.fromSetup(Setup.parseFen(fenBefore));
  final move = NormalMove.fromUci(uci);
  final squares = moveDisplaySquares(position, move);
  await BookDb.load().catchError((_) => <String, List<String>>{});
  var cls = classifyMove(
    winBefore: winPercent(before.$2),
    winAfter: winPercent(-after.$2),
    isBest: before.$1 == uci,
    isSacrifice: isSacrifice(position, move),
  );
  // Book moves show the book badge live too, unless the move is
  // actually bad (a known line can still lose).
  if (BookDb.isBookMove(fenBefore, uci) &&
      cls != MoveClass.brilliant &&
      cls != MoveClass.mistake &&
      cls != MoveClass.blunder &&
      cls != MoveClass.miss) {
    cls = MoveClass.book;
  }
  return LiveVerdict(cls, squares.badge, squares.kingTint, squares.rookTint);
}

/// The board badge for a live verdict, in the class colour.
Map<Square, Annotation> liveAnnotation(LiveVerdict verdict) => {
  verdict.badge: Annotation(
    symbol: classGlyph(verdict.cls),
    color: classColor(verdict.cls),
  ),
};
