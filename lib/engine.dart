import 'package:dartchess/dartchess.dart';

/// Play-vs-AI difficulty. Higher levels search deeper and use quiescence
/// search, so they stop hanging pieces and start seeing tactics.
enum AiLevel {
  easy('Easy'),
  medium('Medium'),
  hard('Hard');

  const AiLevel(this.label);
  final String label;
}

/// The engine's choice: the move and its score in centipawns, from the
/// perspective of the side to move (positive is good for the mover).
class EnginePick {
  const EnginePick(this.move, this.score);
  final Move move;
  final int score;
}

/// A small chess engine in pure Dart, built on dartchess: negamax with
/// alpha-beta pruning, MVV-LVA move ordering, quiescence search on
/// captures, and a material + piece-square-table evaluation.
///
/// It is deliberately NOT Stockfish: it plays casual club-level chess,
/// which is what a friendly phone game needs — at zero extra app size,
/// fully offline, with no WebView and no native code. Runs in an isolate
/// through [bestMoveUciForFen] so the board never freezes.
class ChessEngine {
  static const int _mate = 100000;
  static const int _inf = 1000000;
  static const int _nodeCap = 250000;

  int _nodes = 0;
  int _cap = _nodeCap;

  /// The best move for the side to move, or null when the game is over.
  EnginePick? bestMove(Position position, AiLevel level) {
    final moves = _orderedMoves(position, _legalMoves(position));
    if (moves.isEmpty) {
      return null;
    }
    _nodes = 0;
    final depth = switch (level) {
      AiLevel.easy => 1,
      AiLevel.medium => 2,
      AiLevel.hard => 3,
    };
    final useQuiescence = level != AiLevel.easy;

    Move? best;
    var bestScore = -_inf;
    final scored = <(Move, int)>[];
    for (final move in moves) {
      // Full window at the root: every move gets an exact score, which
      // the level logic (and the mate tests) rely on. Inner nodes still
      // prune with alpha-beta.
      final score =
          -_negamax(
            position.play(move),
            depth - 1,
            -_inf,
            _inf,
            1,
            useQuiescence,
          );
      scored.add((move, score));
      if (score > bestScore) {
        bestScore = score;
        best = move;
      }
    }

    if (level == AiLevel.easy) {
      // Easy plays like a relaxed human: any move close to the best is
      // fair game, including the occasional real blunder.
      final candidates =
          scored.where((s) => s.$2 >= bestScore - 150).toList()..shuffle();
      if (candidates.isNotEmpty) {
        return EnginePick(candidates.first.$1, candidates.first.$2);
      }
    }
    return EnginePick(best!, bestScore);
  }

  /// The expert pick used by game analysis: the same engine pushed to
  /// its strongest settings — iterative deepening to depth 4 with
  /// quiescence search and a node budget far beyond any play level.
  /// Returns the best move and its score for the side to move.
  EnginePick? analyzeMove(Position position) {
    final moves = _legalMoves(position);
    if (moves.isEmpty) {
      return null;
    }
    _nodes = 0;
    _cap = 3000000;
    EnginePick? best;
    for (var depth = 1; depth <= 4; depth++) {
      var alpha = -_inf;
      Move? depthBest;
      var depthBestScore = -_inf;
      for (final move in _orderedMoves(position, moves)) {
        final score =
            -_negamax(position.play(move), depth - 1, -_inf, -alpha, 1, true);
        if (score > depthBestScore) {
          depthBestScore = score;
          depthBest = move;
        }
        if (score > alpha) {
          alpha = score;
        }
      }
      if (depthBest != null) {
        best = EnginePick(depthBest, depthBestScore);
      }
      if (_nodes > _cap) {
        break;
      }
    }
    _cap = _nodeCap;
    return best;
  }

  int _negamax(
    Position position,
    int depth,
    int alpha,
    int beta,
    int ply,
    bool useQuiescence,
  ) {
    if (position.isGameOver) {
      return position.isCheckmate ? -_mate + ply : 0;
    }
    if (depth == 0) {
      return useQuiescence
          ? _quiescence(position, alpha, beta, ply, 0)
          : _evaluate(position);
    }
    _nodes++;
    if (_nodes > _cap) {
      return _evaluate(position);
    }
    var best = -_inf;
    for (final move in _orderedMoves(position, _legalMoves(position))) {
      final score =
          -_negamax(
            position.play(move),
            depth - 1,
            -beta,
            -alpha,
            ply + 1,
            useQuiescence,
          );
      if (score > best) {
        best = score;
      }
      if (score > alpha) {
        alpha = score;
      }
      if (alpha >= beta) {
        break;
      }
    }
    return best;
  }

  int _quiescence(Position position, int alpha, int beta, int ply, int qDepth) {
    if (position.isGameOver) {
      return position.isCheckmate ? -_mate + ply : 0;
    }
    final inCheck = position.isCheck;
    final standPat = _evaluate(position);
    if (!inCheck) {
      if (qDepth >= 6) {
        return standPat;
      }
      if (standPat >= beta) {
        return beta;
      }
      if (standPat > alpha) {
        alpha = standPat;
      }
    }
    final moves = _legalMoves(position);
    final captures =
        inCheck
            ? _orderedMoves(position, moves)
            : _orderedMoves(
              position,
              moves.where((m) => _isCapture(position, m)).toList(),
            );
    for (final move in captures) {
      final score =
          -_quiescence(position.play(move), -beta, -alpha, ply + 1, qDepth + 1);
      if (score >= beta) {
        return beta;
      }
      if (score > alpha) {
        alpha = score;
      }
    }
    return alpha;
  }

  bool _isCapture(Position position, Move move) {
    if (move is! NormalMove) {
      return false;
    }
    if (position.board.pieceAt(move.to) != null) {
      return true;
    }
    // En passant: a pawn moving diagonally onto an empty square.
    final piece = position.board.pieceAt(move.from);
    return piece?.role == Role.pawn && move.from.file != move.to.file;
  }

  /// All legal moves of the position, expanding pawn moves to the last
  /// rank into the four promotion choices.
  List<Move> _legalMoves(Position position) {
    final result = <Move>[];
    position.legalMoves.forEach((from, targets) {
      final piece = position.board.pieceAt(from);
      for (final to in targets.squares) {
        if (piece?.role == Role.pawn && (to.rank == 0 || to.rank == 7)) {
          for (final promotion in const [
            Role.queen,
            Role.rook,
            Role.bishop,
            Role.knight,
          ]) {
            result.add(NormalMove(from: from, to: to, promotion: promotion));
          }
        } else {
          result.add(NormalMove(from: from, to: to));
        }
      }
    });
    return result;
  }

  /// Captures first (most valuable victim, least valuable attacker),
  /// then promotions: the ordering that makes alpha-beta prune hard.
  List<Move> _orderedMoves(Position position, List<Move> moves) {
    int orderScore(Move move) {
      var score = 0;
      if (move is NormalMove) {
        final victim = position.board.pieceAt(move.to);
        if (victim != null) {
          score +=
              10 * _pieceValue(victim.role) -
              _pieceValue(position.board.pieceAt(move.from)!.role);
        } else if (_isCapture(position, move)) {
          score += 10 * _pieceValue(Role.pawn);
        }
        if (move.promotion != null) {
          score += _pieceValue(move.promotion!);
        }
      }
      return score;
    }

    final decorated =
        moves.map((m) => (orderScore(m), m)).toList()
          ..sort((a, b) => b.$1.compareTo(a.$1));
    return decorated.map((d) => d.$2).toList();
  }

  static int _pieceValue(Role role) => switch (role) {
    Role.pawn => 100,
    Role.knight => 320,
    Role.bishop => 330,
    Role.rook => 500,
    Role.queen => 900,
    Role.king => 20000,
  };

  /// Static evaluation in centipawns, from the side-to-move perspective:
  /// material plus piece-square tables (white's point of view, mirrored
  /// for black).
  int _evaluate(Position position) {
    var score = 0;
    for (final (square, piece) in position.board.pieces) {
      final table = switch (piece.role) {
        Role.pawn => _pawnTable,
        Role.knight => _knightTable,
        Role.bishop => _bishopTable,
        Role.rook => _rookTable,
        Role.queen => _queenTable,
        Role.king => _kingTable,
      };
      // Tables are written rank 8 first. White reads them flipped,
      // black reads them as written (its own back rank is rank 8).
      final index =
          piece.color == Side.white
              ? (7 - square.rank) * 8 + square.file
              : square.rank * 8 + square.file;
      final value = _pieceValue(piece.role) + table[index];
      score += piece.color == Side.white ? value : -value;
    }
    return position.turn == Side.white ? score : -score;
  }

  static const List<int> _pawnTable = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    50,
    10,
    10,
    20,
    30,
    30,
    20,
    10,
    10,
    5,
    5,
    10,
    25,
    25,
    10,
    5,
    5,
    0,
    0,
    0,
    20,
    20,
    0,
    0,
    0,
    5,
    -5,
    -10,
    0,
    0,
    -10,
    -5,
    5,
    5,
    10,
    10,
    -20,
    -20,
    10,
    10,
    5,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
  ];

  static const List<int> _knightTable = [
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
    -40,
    -20,
    0,
    0,
    0,
    0,
    -20,
    -40,
    -30,
    0,
    10,
    15,
    15,
    10,
    0,
    -30,
    -30,
    5,
    15,
    20,
    20,
    15,
    5,
    -30,
    -30,
    0,
    15,
    20,
    20,
    15,
    0,
    -30,
    -30,
    5,
    10,
    15,
    15,
    10,
    5,
    -30,
    -40,
    -20,
    0,
    5,
    5,
    0,
    -20,
    -40,
    -50,
    -40,
    -30,
    -30,
    -30,
    -30,
    -40,
    -50,
  ];

  static const List<int> _bishopTable = [
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    5,
    10,
    10,
    5,
    0,
    -10,
    -10,
    5,
    5,
    10,
    10,
    5,
    5,
    -10,
    -10,
    0,
    10,
    10,
    10,
    10,
    0,
    -10,
    -10,
    10,
    10,
    10,
    10,
    10,
    10,
    -10,
    -10,
    5,
    0,
    0,
    0,
    0,
    5,
    -10,
    -20,
    -10,
    -10,
    -10,
    -10,
    -10,
    -10,
    -20,
  ];

  static const List<int> _rookTable = [
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    0,
    5,
    10,
    10,
    10,
    10,
    10,
    10,
    5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    -5,
    0,
    0,
    0,
    0,
    0,
    0,
    -5,
    0,
    0,
    0,
    5,
    5,
    0,
    0,
    0,
  ];

  static const List<int> _queenTable = [
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
    -10,
    0,
    0,
    0,
    0,
    0,
    0,
    -10,
    -10,
    0,
    5,
    5,
    5,
    5,
    0,
    -10,
    -5,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    0,
    0,
    5,
    5,
    5,
    5,
    0,
    -5,
    -10,
    5,
    5,
    5,
    5,
    5,
    0,
    -10,
    -10,
    0,
    5,
    0,
    0,
    0,
    0,
    -10,
    -20,
    -10,
    -10,
    -5,
    -5,
    -10,
    -10,
    -20,
  ];

  static const List<int> _kingTable = [
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -30,
    -40,
    -40,
    -50,
    -50,
    -40,
    -40,
    -30,
    -20,
    -30,
    -30,
    -40,
    -40,
    -30,
    -30,
    -20,
    -10,
    -20,
    -20,
    -20,
    -20,
    -20,
    -20,
    -10,
    20,
    20,
    0,
    0,
    0,
    0,
    20,
    20,
    20,
    30,
    10,
    0,
    0,
    10,
    30,
    20,
  ];
}

/// Isolate entry point for `compute`: takes a FEN and a level index,
/// returns the engine's move in UCI (or null when the game is over).
/// Pure Dart and offline, like everything else in the app.
String? bestMoveUciForFen((String, int) input) {
  final position = Chess.fromSetup(Setup.parseFen(input.$1));
  final pick = ChessEngine().bestMove(position, AiLevel.values[input.$2]);
  return pick?.move.uci;
}

/// Isolate entry for game analysis: for one FEN, returns the engine's
/// best move UCI ('' when the game is over) and its score in centipawns
/// from the perspective of the side to move. A checkmated side to move
/// scores as mated (-100000 scale, like the engine's mate score).
(String, int) analyzeFen(String fen) {
  final position = Chess.fromSetup(Setup.parseFen(fen));
  if (position.isCheckmate) {
    return ('', -100000);
  }
  if (position.isGameOver) {
    return ('', 0);
  }
  final pick = ChessEngine().analyzeMove(position);
  if (pick == null) {
    return ('', 0);
  }
  return (pick.move.uci, pick.score);
}

/// Isolate entry for LIVE move classification: same shape as
/// [analyzeFen], but at the Hard play level's strength (depth 3), so a
/// verdict on the move just played lands about a second later instead
/// of several. The post-game review keeps the expert [analyzeFen].
(String, int) analyzeFenLive(String fen) {
  final position = Chess.fromSetup(Setup.parseFen(fen));
  if (position.isCheckmate) {
    return ('', -100000);
  }
  if (position.isGameOver) {
    return ('', 0);
  }
  final pick = ChessEngine().bestMove(position, AiLevel.hard);
  if (pick == null) {
    return ('', 0);
  }
  return (pick.move.uci, pick.score);
}
