import 'package:dartchess/dartchess.dart';

/// One local two-player game of chess, ruled by dartchess.
///
/// Holds the current position plus the full history so the UI can offer
/// undo, restart, a SAN move list and last-move highlighting. No AI, no
/// networking: both players share this one state on one phone.
class LocalGame {
  LocalGame() : _position = Chess.initial;

  /// Starts a game from an arbitrary legal position (used by tests).
  LocalGame.fromPosition(Position position) : _position = position;

  /// Rebuilds a game by replaying UCI moves from the start position,
  /// stopping at the first illegal one (a saved game always replays fully).
  factory LocalGame.fromMoves(Iterable<String> ucis) {
    final game = LocalGame();
    for (final uci in ucis) {
      final Move move;
      try {
        move = NormalMove.fromUci(uci);
      } catch (_) {
        break;
      }
      if (!game.play(move)) {
        break;
      }
    }
    return game;
  }

  Position _position;
  final List<Position> _previousPositions = <Position>[];
  final List<Move> _moves = <Move>[];
  final List<String> _sans = <String>[];

  Position get position => _position;

  /// The move that produced the current position, if any.
  Move? get lastMove => _moves.isEmpty ? null : _moves.last;

  /// SAN notation of every move played so far, in order.
  List<String> get sans => List<String>.unmodifiable(_sans);

  /// UCI notation of every move played so far, in order (for saving).
  List<String> get movesUci =>
      List<String>.unmodifiable(_moves.map((m) => m.uci));

  bool get canUndo => _previousPositions.isNotEmpty;

  Side get turn => _position.turn;
  bool get isCheck => _position.isCheck;
  bool get isCheckmate => _position.isCheckmate;
  bool get isStalemate => _position.isStalemate;
  bool get isGameOver => _position.isGameOver;

  /// The winning side once the game is decided, or null for a draw or
  /// while the game is still running.
  Side? get winner => _position.isCheckmate ? _position.turn.opposite : null;

  /// True when the game ended without a winner (stalemate, or another
  /// drawn ending such as insufficient material).
  bool get isDraw => _position.isGameOver && !_position.isCheckmate;

  /// Plays [move] if it is legal in the current position.
  ///
  /// Returns true when the move was played. Illegal moves change nothing.
  bool play(Move move) {
    if (!_position.isLegal(move)) {
      return false;
    }
    final (next, san) = _position.makeSan(move);
    _previousPositions.add(_position);
    _moves.add(move);
    _sans.add(san);
    _position = next;
    return true;
  }

  /// Takes back the last move, if there is one.
  void undo() {
    if (_previousPositions.isEmpty) {
      return;
    }
    _position = _previousPositions.removeLast();
    _moves.removeLast();
    _sans.removeLast();
  }

  /// Back to the initial position with an empty history.
  void restart() {
    _position = Chess.initial;
    _previousPositions.clear();
    _moves.clear();
    _sans.clear();
  }

  /// One-line state of the game, e.g. "White to move", "Checkmate · Black wins".
  String get statusText {
    if (_position.isCheckmate) {
      return 'Checkmate · ${_sideName(_position.turn.opposite)} wins';
    }
    if (_position.isStalemate) {
      return 'Stalemate · Draw';
    }
    if (_position.isGameOver) {
      return 'Draw';
    }
    final side = _sideName(_position.turn);
    return _position.isCheck ? 'Check · $side to move' : '$side to move';
  }

  static String _sideName(Side side) => side == Side.white ? 'White' : 'Black';
}
