import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'sound.dart';
import 'storage.dart';

// The app palette (same values as main.dart).
const Color _background = Color(0xFF0C0F0E);
const Color _surface2 = Color(0xFF1F2623);
const Color _accent = Color(0xFF35E07E);
const Color _onAccent = Color(0xFF0B1610);
const Color _ink = Colors.white;

/// Difficulty bands by Lichess puzzle rating: easy up to 1200, medium
/// up to 1800, hard above.
const List<String> puzzleLevelKeys = ['easy', 'medium', 'hard'];

/// The tactic families, in display order. Keys match the extraction:
/// fork/pin from their themes, checkmate = the mate theme beyond mate
/// in 1/2, hangingPiece, and winningMaterial = Lichess' crushing theme.
const List<String> puzzleTypeKeys = [
  'fork',
  'pin',
  'checkmate',
  'mateIn1',
  'mateIn2',
  'hangingPiece',
  'winningMaterial',
];

String typeLabel(String type) => switch (type) {
  'fork' => tr('tFork'),
  'pin' => tr('tPin'),
  'checkmate' => tr('tCheckmate'),
  'mateIn1' => tr('tMateIn1'),
  'mateIn2' => tr('tMateIn2'),
  'hangingPiece' => tr('tHangingPiece'),
  _ => tr('tWinningMaterial'),
};

String levelLabel(int level) => switch (level) {
  0 => tr('easy'),
  1 => tr('medium'),
  _ => tr('hard'),
};

/// One Lichess puzzle from the bundled bank.
class Puzzle {
  const Puzzle({
    required this.id,
    required this.fen,
    required this.moves,
    required this.rating,
    required this.level,
    required this.type,
  });

  final String id;
  final String fen;

  /// The full line in UCI: the opponent's setup move first, then the
  /// solution alternating solver/opponent.
  final List<String> moves;
  final int rating;

  /// 0 easy, 1 medium, 2 hard.
  final int level;
  final String type;

  factory Puzzle.fromJson(Map<String, dynamic> json) => Puzzle(
    id: json['i'] as String,
    fen: json['f'] as String,
    moves: (json['m'] as String).split(' '),
    rating: json['r'] as int,
    level: json['l'] as int,
    type: json['t'] as String,
  );
}

/// The 5,000-puzzle bank, bundled as gzip-compressed JSON and loaded
/// fully offline (see assets/puzzles.json.gz).
class PuzzleBank {
  static List<Puzzle>? _cache;

  static Future<List<Puzzle>> load() async {
    final cached = _cache;
    if (cached != null) {
      return cached;
    }
    final data = await rootBundle.load('assets/puzzles.json.gz');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    final decoded = jsonDecode(utf8.decode(gzip.decode(bytes)));
    final list =
        (decoded['puzzles'] as List<dynamic>)
            .map((e) => Puzzle.fromJson(e as Map<String, dynamic>))
            .toList();
    _cache = list;
    return list;
  }

  static int countFor(List<Puzzle> bank, {int? level, String? type}) {
    return bank
        .where(
          (p) =>
              (level == null || p.level == level) &&
              (type == null || p.type == type),
        )
        .length;
  }

  static List<Puzzle> filter(
    List<Puzzle> bank, {
    int? level,
    String? type,
    Set<String> solvedFirst = const {},
  }) {
    final pool =
        bank
            .where(
              (p) =>
                  (level == null || p.level == level) &&
                  (type == null || p.type == type),
            )
            .toList();
    pool.shuffle(math.Random());
    // Unsolved puzzles come first; solved ones repeat at the end.
    pool.sort((a, b) {
      final aSolved = solvedFirst.contains(a.id) ? 1 : 0;
      final bSolved = solvedFirst.contains(b.id) ? 1 : 0;
      return aSolved.compareTo(bSolved);
    });
    return pool;
  }
}

/// One puzzle being solved: applies the opponent's setup move, then
/// checks each solver move against the Lichess line, auto-playing the
/// opponent's replies.
class PuzzleSession {
  PuzzleSession(this.puzzle) {
    _position = Chess.fromSetup(Setup.parseFen(puzzle.fen));
    _position = _position.play(NormalMove.fromUci(puzzle.moves[0]));
    _step = 1;
  }

  final Puzzle puzzle;
  late Position _position;
  late int _step;

  Position get position => _position;

  /// How many line moves have been applied (setup move included).
  int get step => _step;

  /// The side the solver plays (to move after the setup move).
  Side get solverSide =>
      Chess.fromSetup(Setup.parseFen(puzzle.fen)).turn.opposite;

  bool get isSolved => _step >= puzzle.moves.length;

  /// The move the solver must find now, in UCI ('' when solved).
  String get expectedUci => isSolved ? '' : puzzle.moves[_step];

  /// Tries a solver move. Correct: it is played and the opponent's
  /// scripted reply follows. Wrong: nothing changes, returns false.
  bool tryMove(Move move) {
    if (isSolved || move.uci != puzzle.moves[_step]) {
      return false;
    }
    _position = _position.play(move);
    _step++;
    if (_step < puzzle.moves.length) {
      _position = _position.play(NormalMove.fromUci(puzzle.moves[_step]));
      _step++;
    }
    return true;
  }

  /// Legal moves for the solver in the current position.
  ValidMoves get validMoves => makeLegalMoves(_position);
}

/// The puzzles home: pick a difficulty and a tactic independently
/// (each with its puzzle count), then start solving.
class PuzzlesHubPage extends StatefulWidget {
  const PuzzlesHubPage({super.key});

  @override
  State<PuzzlesHubPage> createState() => _PuzzlesHubPageState();
}

class _PuzzlesHubPageState extends State<PuzzlesHubPage> {
  List<Puzzle>? _bank;
  Set<String> _solved = {};
  int? _level;
  String? _type;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final bank = await PuzzleBank.load();
    final solved = await SolvedPuzzles.loadSolved();
    if (mounted) {
      setState(() {
        _bank = bank;
        _solved = solved;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bank = _bank;
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back, size: 18),
                    label: Text(tr('menu')),
                    style: TextButton.styleFrom(foregroundColor: _ink),
                  ),
                ),
                Text(
                  tr('puzzles'),
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            if (bank == null)
              const Expanded(
                child: Center(child: CircularProgressIndicator(color: _accent)),
              )
            else
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  children: [
                    Text(
                      '\u2066${_solved.length} / ${bank.length}\u2069 ${tr('solvedOf')}',
                      style: TextStyle(
                        color: _ink.withValues(alpha: 0.65),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _sectionTitle(tr('difficulty')),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chip(
                          label: '${tr('all')} · ${bank.length}',
                          selected: _level == null,
                          onTap: () => setState(() => _level = null),
                        ),
                        for (var level = 0; level < 3; level++)
                          _chip(
                            label:
                                '${levelLabel(level)} · ${PuzzleBank.countFor(bank, level: level, type: _type)}',
                            selected: _level == level,
                            onTap: () => setState(() => _level = level),
                          ),
                      ],
                    ),
                    const SizedBox(height: 22),
                    _sectionTitle(tr('tactic')),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _chip(
                          label:
                              '${tr('all')} · ${PuzzleBank.countFor(bank, level: _level)}',
                          selected: _type == null,
                          onTap: () => setState(() => _type = null),
                        ),
                        for (final type in puzzleTypeKeys)
                          _chip(
                            label:
                                '${typeLabel(type)} · ${PuzzleBank.countFor(bank, level: _level, type: type)}',
                            selected: _type == type,
                            onTap: () => setState(() => _type = type),
                          ),
                      ],
                    ),
                    const SizedBox(height: 30),
                    FilledButton(
                      onPressed: () {
                        final pool = PuzzleBank.filter(
                          bank,
                          level: _level,
                          type: _type,
                          solvedFirst: _solved,
                        );
                        Navigator.of(context)
                            .push(
                              MaterialPageRoute<void>(
                                builder: (_) => PuzzlePage(pool: pool),
                              ),
                            )
                            .then((_) => _load());
                      },
                      child: Text(
                        '${tr('startPuzzles')} · ${PuzzleBank.countFor(bank, level: _level, type: _type)}',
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

  Widget _sectionTitle(String text) {
    return Text(
      text,
      style: const TextStyle(
        color: _ink,
        fontSize: 15,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _chip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? _accent : _surface2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? _accent : _ink.withValues(alpha: 0.12),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _onAccent : _ink,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

/// Solving one puzzle on the Lichess board: the setup move plays
/// itself, then every solver move is checked against the real line.
class PuzzlePage extends StatefulWidget {
  const PuzzlePage({super.key, required this.pool, this.startIndex = 0});

  final List<Puzzle> pool;
  final int startIndex;

  @override
  State<PuzzlePage> createState() => _PuzzlePageState();
}

class _PuzzlePageState extends State<PuzzlePage> {
  late int _index;
  late PuzzleSession _session;
  late ChessboardController _controller;
  String _feedback = '';
  bool _feedbackGood = true;
  bool _showHint = false;
  bool _recorded = false;

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex;
    _session = PuzzleSession(widget.pool[_index]);
    _controller = ChessboardController(game: _data());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  GameData _data() {
    final position = _session.position;
    return GameData(
      fen: position.fen,
      lastMove:
          _session.step > 0
              ? NormalMove.fromUci(_session.puzzle.moves[_session.step - 1])
              : null,
      playerSide:
          _session.isSolved
              ? PlayerSide.none
              : (_session.solverSide == Side.white
                  ? PlayerSide.white
                  : PlayerSide.black),
      validMoves: _session.isSolved ? const {} : _session.validMoves,
      sideToMove: position.turn,
      kingSquareInCheck:
          position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  void _sync() {
    _controller.updatePosition(_data());
  }

  void _onMove(Move move, {bool? viaDragAndDrop}) {
    final san = _session.position.makeSan(move).$2;
    if (_session.tryMove(move)) {
      if (_session.isSolved) {
        BoardSound.play('win');
      } else {
        final sound = BoardSound.forSan(san);
        if (sound != null) {
          BoardSound.play(sound);
        }
      }
      setState(() {
        _feedback = _session.isSolved ? tr('puzzleSolved') : tr('correctMove');
        _feedbackGood = true;
        _showHint = false;
        _sync();
      });
      if (_session.isSolved && !_recorded) {
        _recorded = true;
        _recordSolved();
      }
    } else {
      setState(() {
        _feedback = tr('wrongMove');
        _feedbackGood = false;
        _sync(); // snap the piece back
      });
    }
  }

  Future<void> _recordSolved() async {
    final solved = await SolvedPuzzles.loadSolved();
    solved.add(_session.puzzle.id);
    await SolvedPuzzles.saveSolved(solved);
  }

  void _reset() {
    setState(() {
      _session = PuzzleSession(widget.pool[_index]);
      _feedback = '';
      _showHint = false;
      _recorded = false;
      _sync();
    });
  }

  void _next() {
    if (_index + 1 >= widget.pool.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _session = PuzzleSession(widget.pool[_index]);
      _feedback = '';
      _showHint = false;
      _recorded = false;
      _sync();
    });
  }

  @override
  Widget build(BuildContext context) {
    final puzzle = widget.pool[_index];
    final solver = _session.solverSide;
    final isMateType =
        puzzle.type == 'mateIn1' ||
        puzzle.type == 'mateIn2' ||
        puzzle.type == 'checkmate';
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back, size: 18),
                  label: Text(tr('menu')),
                  style: TextButton.styleFrom(foregroundColor: _ink),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _surface2,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${tr('puzzle')} ${puzzle.rating} · ${typeLabel(puzzle.type)} · ${levelLabel(puzzle.level)}',
                    style: const TextStyle(color: _ink, fontSize: 12.5),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: solver == Side.white ? Colors.white : Colors.black,
                      shape: BoxShape.circle,
                      border: Border.all(color: _ink.withValues(alpha: 0.4)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${solver == Side.white ? tr('white') : tr('black')} · ${isMateType ? tr('findMate') : tr('findBestMove')}',
                    style: const TextStyle(
                      color: _ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return Chessboard(
                    controller: _controller,
                    size: constraints.maxWidth,
                    orientation: solver,
                    settings: const ChessboardSettings(
                      enablePremoves: false,
                      drawShape: DrawShapeOptions(enable: false),
                      animationDuration: Duration(milliseconds: 200),
                    ),
                    onMove: _onMove,
                    shapes:
                        _showHint && !_session.isSolved
                            ? {
                              Arrow(
                                color: _accent.withValues(alpha: 0.85),
                                orig:
                                    NormalMove.fromUci(
                                      _session.expectedUci,
                                    ).from,
                                dest:
                                    NormalMove.fromUci(_session.expectedUci).to,
                              ),
                            }
                            : const {},
                  );
                },
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 24,
              child:
                  _feedback.isEmpty
                      ? null
                      : Text(
                        _feedback,
                        style: TextStyle(
                          color:
                              _feedbackGood ? _accent : const Color(0xFFD64541),
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed:
                      _session.isSolved
                          ? null
                          : () => setState(() => _showHint = !_showHint),
                  icon: const Icon(Icons.lightbulb_outline, size: 19),
                  label: Text(tr('hint')),
                  style: TextButton.styleFrom(foregroundColor: _ink),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: _reset,
                  icon: const Icon(Icons.refresh, size: 19),
                  label: Text(tr('reset')),
                  style: TextButton.styleFrom(foregroundColor: _ink),
                ),
                const SizedBox(width: 6),
                FilledButton.icon(
                  onPressed: _next,
                  icon: Icon(
                    langNotifier.value.isRtl
                        ? Icons.skip_previous
                        : Icons.skip_next,
                    size: 19,
                  ),
                  label: Text(tr('nextPuzzle')),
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
