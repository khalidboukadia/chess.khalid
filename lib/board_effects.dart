import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'appearance_data.dart';

/// Board visual effects in the chess.com style, as the owner asked
/// (2026-12-10, from his reference screenshots):
///
/// * Move-quality square tinting: the from/to squares of the graded
///   move take the class colour (the badge itself is unchanged).
/// * Game-result king markers ("Game Result Board Animations" on
///   chess.com): at the end of a game both kings are marked — the
///   winner's square fills green with a "Winner" pill, the loser's
///   fills red with a "Checkmate"/"Resigned" pill — then after about
///   a second the big markers smoothly shrink into small corner
///   badges (crown / fallen crown / flag, or "1/2" on both kings for
///   a draw) that stay on the board.

// Colours sampled from the owner's reference screenshot.
const Color kingWinColor = Color(0xFF80A54A);
const Color kingLoseColor = Color(0xFFCB3229);
const Color kingDrawColor = Color(0xFF6E7F8D);

/// The board colour scheme while a move-quality tint is showing:
/// the plain brown scheme, but with the last-move highlight made
/// transparent because the tint itself is drawn through the board's
/// squareHighlights (see [qualityTintHighlights]) — that is what
/// lets castling tint all four king/rook squares instead of only
/// the king-to-rook pair dartchess encodes. With no tint ([color]
/// null) the scheme is untouched and the usual last-move highlight
/// shows.
/// The premove highlight: chess.com marks the queued move's squares
/// in red (its support page: "the move will be highlighted in red on
/// the board"), where Lichess' brown scheme uses translucent blue.
/// The owner asked for the chess.com look exactly (2026-12-10).
const Color premoveColor = Color(0x80E53935);

/// Chosen board theme and piece set (Settings > Appearance).
/// All sharechess boards and piece sets, free.
final ValueNotifier<String> boardThemeNotifier = ValueNotifier('brown');
final ValueNotifier<String> pieceSetNotifier = ValueNotifier('cburnett');
final ValueNotifier<bool> multiPremoveNotifier = ValueNotifier(false);
final ValueNotifier<bool> saveEnabledNotifier = ValueNotifier(false);
final ValueNotifier<bool> moveHintsNotifier = ValueNotifier(true);

Map<String, ChessboardColorScheme> get allBoardThemes => {
  ...sharechessBoards,
  'brown': ChessboardColorScheme.brown,
  'green': ChessboardColorScheme.green,
  'blue': ChessboardColorScheme.blue,
};

/// Per-game theme override (two-phone showcase winner).
String? gameBoardOverride;
String? gamePiecesOverride;

ChessboardColorScheme get currentBoardScheme =>
    allBoardThemes[gameBoardOverride ?? boardThemeNotifier.value] ??
    ChessboardColorScheme.brown;

PieceAssets get currentPieceAssets =>
    (gamePiecesOverride ?? pieceSetNotifier.value) == 'cburnett'
        ? PieceSet.cburnett.assets
        : sharechessPieceSets[gamePiecesOverride ?? pieceSetNotifier.value] ??
            PieceSet.cburnett.assets;

ChessboardColorScheme qualityTintScheme(Color? color) {
  final scheme = currentBoardScheme;
  // Move dots must contrast with the board: dark dot on light
  // boards, bright dot on dark boards; switch can hide them.
  final dark = scheme.darkSquare.computeLuminance() < 0.25;
  final dots =
      moveHintsNotifier.value
          ? (dark ? const Color(0xB3FFFFFF) : const Color(0x8014551E))
          : const Color(0x00000000);
  if (color == null) {
    return scheme.copyWith(validPremoves: premoveColor, validMoves: dots);
  }
  return scheme.copyWith(
    lastMove: const HighlightDetails(solidColor: Color(0x00000000)),
    validPremoves: premoveColor,
    validMoves: dots,
  );
}

/// The rook squares' tint when castling: a different colour from
/// the king squares, at the owner's request (2026-12-10), so the
/// two pieces' paths read apart. Blue is free — no move class uses
/// it — and the king squares keep carrying the class colour.
const Color rookTintColor = Color(0xFF4A90D9);

/// The square highlights for a move-quality tint: the king (or
/// moved piece) squares filled with the class [color], the rook
/// squares of a castling move filled with [rookTintColor], both at
/// the strength the last-move highlight used before.
Map<Square, HighlightDetails> qualityTintHighlights({
  required Set<Square> kingSquares,
  required Set<Square> rookSquares,
  required Color color,
}) => {
  for (final square in kingSquares)
    square: HighlightDetails(solidColor: color.withValues(alpha: 0.55)),
  for (final square in rookSquares)
    square: HighlightDetails(solidColor: rookTintColor.withValues(alpha: 0.55)),
};

/// The opponent's last move in two-phone play, in a purple no
/// other highlight uses, so a player who looked away can see at
/// a glance what the friend just played (owner, 2026-12-11).
const Color opponentMoveColor = Color(0xFF8E44AD);

Map<Square, HighlightDetails> opponentMoveHighlights(
  Set<Square> kingSquares,
  Set<Square> rookSquares,
) => {
  for (final square in {...kingSquares, ...rookSquares})
    square: HighlightDetails(
      solidColor: opponentMoveColor.withValues(alpha: 0.55),
    ),
};

/// Where a played move's quality badge and square tint belong.
///
/// Normally the badge sits on the landing square and the tint covers
/// from/to. Castling is the exception: dartchess encodes it as the
/// king moving onto the rook's square (e1h1), which put the badge on
/// a1/h1-style corners and tinted the wrong pair (the owner's
/// screenshot, 2026-12-10). For castling the badge goes on the
/// king's real landing square and the tint covers all four squares
/// the king and rook left and landed on — the rook pair in its own
/// colour (see [rookTintColor]).
({Square badge, Set<Square> kingTint, Set<Square> rookTint}) moveDisplaySquares(
  Position before,
  NormalMove move,
) {
  final piece = before.board.pieceAt(move.from);
  final target = before.board.pieceAt(move.to);
  if (piece?.role == Role.king &&
      target?.role == Role.rook &&
      target?.color == piece?.color) {
    final queenside = move.to.file < move.from.file;
    final kingTo = Square.fromCoords(File(queenside ? 2 : 6), move.from.rank);
    final rookTo = Square.fromCoords(File(queenside ? 3 : 5), move.from.rank);
    return (
      badge: kingTo,
      kingTint: {move.from, kingTo},
      rookTint: {move.to, rookTo},
    );
  }
  return (badge: move.to, kingTint: {move.from, move.to}, rookTint: {});
}

/// The last move as the board should highlight it before any quality
/// verdict lands: castling shows the king's real from/to pair
/// instead of the king-to-rook encoding, everything else is itself.
Move? displayLastMove(Move? move, String? san) {
  if (move is NormalMove && san != null && san.startsWith('O-O')) {
    final queenside = san.startsWith('O-O-O');
    return NormalMove(
      from: move.from,
      to: Square.fromCoords(File(queenside ? 2 : 6), move.from.rank),
    );
  }
  return move;
}

/// The squares holding [side]'s pieces in [position].
Set<Square> piecesOf(Position position, Side side) => {
  for (final square in Square.values)
    if (position.board.pieceAt(square)?.color == side) square,
};

/// Detects attempts to play an illegal move, so the illegal-move
/// sound can play the way chess.com does it: dragging an own piece
/// onto a square it cannot move to, or tapping such a square while
/// a piece is selected. Chessground itself reports neither (only
/// completed moves and square touches), so the pages feed this the
/// touch-down square (onTouchedSquare) and the pointer-up square
/// (see [BoardTouchTracker]) plus whose pieces may move.
///
/// Pure logic, unit-tested; returns true exactly when the sound
/// should play.
class IllegalMoveDetector {
  Square? _selected;
  Square? _downSquare;
  Set<Square>? _downDests;
  bool _downWasSelected = false;

  void reset() {
    _selected = null;
    _downSquare = null;
    _downDests = null;
    _downWasSelected = false;
  }

  /// A move was actually played: any selection is gone.
  void onMovePlayed() => reset();

  /// Pointer went down on [square]. [ownPieces] are the squares of
  /// the pieces the user may move right now (empty when it is not
  /// their turn or the game is over); [validMoves] the legal moves.
  bool onTouchDown(
    Square square, {
    required Set<Square> ownPieces,
    required ValidMoves validMoves,
  }) {
    _downSquare = square;
    _downDests =
        ownPieces.contains(square)
            ? (validMoves[square] ?? const <Square>{})
            : null;
    _downWasSelected = _selected == square;
    final selected = _selected;
    if (selected != null && square != selected) {
      if ((validMoves[selected] ?? const <Square>{}).contains(square)) {
        _selected = null; // the move itself is about to happen
        return false;
      }
      if (ownPieces.contains(square)) {
        _selected = square; // switch selection, no complaint
        return false;
      }
      _selected = null;
      return true; // tapped an illegal destination
    }
    if (ownPieces.contains(square)) {
      _selected = square;
    }
    return false;
  }

  /// Pointer went up on [square] (null when released off the board).
  bool onPointerUp(Square? square) {
    final down = _downSquare;
    final dests = _downDests;
    final wasSelected = _downWasSelected;
    _downSquare = null;
    _downDests = null;
    _downWasSelected = false;
    if (down == null || square == null) {
      return false;
    }
    if (square == down) {
      // A plain tap: tapping the already-selected piece deselects it.
      if (wasSelected) {
        _selected = null;
      }
      return false;
    }
    if (dests == null) {
      return false; // did not drag an own movable piece
    }
    if (dests.contains(square)) {
      _selected = null; // legal drop; onMove handles the rest
      return false;
    }
    _selected = null;
    return true; // dragged onto an illegal square
  }
}

/// Wraps a chessboard and reports pointer-up squares to an
/// [IllegalMoveDetector], playing [onIllegal] when it fires. The
/// touch-down half is fed by the board's own onTouchedSquare, which
/// the page wires to the same detector.
class BoardTouchTracker extends StatelessWidget {
  const BoardTouchTracker({
    super.key,
    required this.boardSize,
    required this.orientation,
    required this.detector,
    required this.onIllegal,
    required this.child,
  });

  final double boardSize;
  final Side orientation;
  final IllegalMoveDetector detector;
  final VoidCallback onIllegal;
  final Widget child;

  Square? _squareAt(Offset local) {
    if (boardSize <= 0) {
      return null;
    }
    final col = (local.dx / (boardSize / 8)).floor();
    final row = (local.dy / (boardSize / 8)).floor();
    if (col < 0 || col > 7 || row < 0 || row > 7) {
      return null;
    }
    final file = orientation == Side.black ? 7 - col : col;
    final rank = orientation == Side.black ? row : 7 - row;
    return Square.fromCoords(File(file), Rank(rank));
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerUp: (event) {
        if (detector.onPointerUp(_squareAt(event.localPosition))) {
          onIllegal();
        }
      },
      child: child,
    );
  }
}

/// The on-screen rect of [square] on a board of [boardSize] shown
/// from [orientation]'s side. Same geometry as chessground itself.
Rect squareRect(Square square, double boardSize, Side orientation) {
  final s = boardSize / 8;
  final x = orientation == Side.black ? 7 - square.file : square.file;
  final y = orientation == Side.black ? square.rank : 7 - square.rank;
  return Rect.fromLTWH(x * s, y * s, s, s);
}

/// How the game ended, for the king markers.
enum KingOutcome { checkmate, resignation, draw }

enum _BadgeKind { crown, fallenCrown, flag, half }

class _KingMark {
  const _KingMark({
    required this.side,
    required this.square,
    required this.color,
    required this.label,
    required this.badge,
  });

  final Side side;
  final Square square;
  final Color color;
  final String label;
  final _BadgeKind badge;
}

/// The animated king markers, overlaid on the board at game end.
///
/// Plays once when it appears: big square fills + label pills for
/// about a second, then a smooth shrink into corner badges that
/// remain. The parent keeps it mounted while the game is over (so
/// the badges survive dismissing the result card) and keys it per
/// game so a rematch replays the animation.
class KingResultMarkers extends StatefulWidget {
  const KingResultMarkers({
    super.key,
    required this.boardSize,
    required this.orientation,
    required this.whiteKing,
    required this.blackKing,
    required this.winner,
    required this.outcome,
    required this.winnerLabel,
    required this.loserLabel,
    required this.drawLabel,
  });

  final double boardSize;
  final Side orientation;
  final Square whiteKing;
  final Square blackKing;

  /// Null for a draw.
  final Side? winner;
  final KingOutcome outcome;
  final String winnerLabel;

  /// "Checkmate" or "Resigned", matching [outcome].
  final String loserLabel;

  /// "Draw" or "Stalemate", for [KingOutcome.draw].
  final String drawLabel;

  @override
  State<KingResultMarkers> createState() => _KingResultMarkersState();
}

class _KingResultMarkersState extends State<KingResultMarkers>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_KingMark> get _marks {
    _KingMark mark(Side side, Square square) {
      if (widget.outcome == KingOutcome.draw || widget.winner == null) {
        return _KingMark(
          side: side,
          square: square,
          color: kingDrawColor,
          label: widget.drawLabel,
          badge: _BadgeKind.half,
        );
      }
      if (side == widget.winner) {
        return _KingMark(
          side: side,
          square: square,
          color: kingWinColor,
          label: widget.winnerLabel,
          badge: _BadgeKind.crown,
        );
      }
      return _KingMark(
        side: side,
        square: square,
        color: kingLoseColor,
        label: widget.loserLabel,
        badge:
            widget.outcome == KingOutcome.resignation
                ? _BadgeKind.flag
                : _BadgeKind.fallenCrown,
      );
    }

    return [
      mark(Side.white, widget.whiteKing),
      mark(Side.black, widget.blackKing),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        // Big markers: pop in fast, hold ~1s, then fade/shrink away.
        final popIn = Curves.easeOut.transform((t / 0.10).clamp(0.0, 1.0));
        final shrink = Curves.easeInOut.transform(
          ((t - 0.62) / 0.30).clamp(0.0, 1.0),
        );
        final big = popIn * (1 - shrink);
        // Corner badges spring in as the big markers shrink.
        final badge = Curves.easeOutBack.transform(
          ((t - 0.66) / 0.34).clamp(0.0, 1.0),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (final mark in _marks) ...[
              if (big > 0) _bigMark(mark, big),
              if (badge > 0) _badge(mark, badge),
            ],
          ],
        );
      },
    );
  }

  Widget _bigMark(_KingMark mark, double big) {
    final rect = squareRect(mark.square, widget.boardSize, widget.orientation);
    final square = rect.width;
    final pillFont = (square * 0.30).clamp(11.0, 16.0);
    final pillHeight = pillFont * 1.9;
    // Pill centred on the king square, overlapping its top edge. It
    // may float above the board when the king is on the top rank,
    // as on chess.com, instead of covering the icon.
    final pillTop = rect.top - pillHeight / 2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // Solid square fill, as in the reference.
        Positioned.fromRect(
          rect: rect,
          child: Opacity(opacity: big, child: ColoredBox(color: mark.color)),
        ),
        // White icon in the middle of the square.
        Positioned.fromRect(
          rect: rect,
          child: Opacity(
            opacity: big,
            child: Center(child: _markIcon(mark.badge, square * 0.62)),
          ),
        ),
        // Label pill.
        Positioned(
          top: pillTop,
          left: 0,
          right: 0,
          child: Opacity(
            opacity: big,
            child: Transform.scale(
              scale: 0.8 + 0.2 * big,
              child: Align(
                alignment: Alignment(
                  ((rect.center.dx / widget.boardSize) * 2 - 1).clamp(
                    -0.92,
                    0.92,
                  ),
                  0,
                ),
                child: Container(
                  key: ValueKey('king-pill-${mark.side.name}'),
                  padding: EdgeInsets.symmetric(
                    horizontal: pillFont * 0.9,
                    vertical: pillFont * 0.32,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x40000000),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    mark.label,
                    style: TextStyle(
                      color: mark.color,
                      fontSize: pillFont,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _badge(_KingMark mark, double badgeT) {
    final rect = squareRect(mark.square, widget.boardSize, widget.orientation);
    final diameter = rect.width * 0.46;
    // Centred on the square's top-right corner (viewer perspective),
    // clamped so it never leaves the board.
    final cx = rect.right.clamp(diameter / 2, widget.boardSize - diameter / 2);
    final cy = rect.top.clamp(diameter / 2, widget.boardSize - diameter / 2);
    return Positioned(
      left: cx - diameter / 2,
      top: cy - diameter / 2,
      width: diameter,
      height: diameter,
      child: Transform.scale(
        scale: badgeT,
        child: Container(
          key: ValueKey('king-badge-${mark.side.name}'),
          decoration: BoxDecoration(
            color: mark.color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 1.6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 4,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Center(child: _markIcon(mark.badge, diameter * 0.62)),
        ),
      ),
    );
  }

  Widget _markIcon(_BadgeKind kind, double size) {
    switch (kind) {
      case _BadgeKind.crown:
        return CustomPaint(
          size: Size(size, size),
          painter: const _CrownPainter(Colors.white),
        );
      case _BadgeKind.fallenCrown:
        // The mated king's crown, tipped over.
        return Transform.rotate(
          angle: -1.15,
          child: CustomPaint(
            size: Size(size, size),
            painter: const _CrownPainter(Colors.white),
          ),
        );
      case _BadgeKind.flag:
        return Icon(Icons.flag, color: Colors.white, size: size * 0.9);
      case _BadgeKind.half:
        return Text(
          '1/2',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.52,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        );
    }
  }
}

/// A simple crown silhouette, drawn in a square box.
class _CrownPainter extends CustomPainter {
  const _CrownPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;
    final crown =
        Path()
          ..moveTo(w * 0.06, h * 0.74)
          ..lineTo(w * 0.12, h * 0.28)
          ..lineTo(w * 0.34, h * 0.50)
          ..lineTo(w * 0.50, h * 0.16)
          ..lineTo(w * 0.66, h * 0.50)
          ..lineTo(w * 0.88, h * 0.28)
          ..lineTo(w * 0.94, h * 0.74)
          ..close();
    canvas.drawPath(crown, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.06, h * 0.80, w * 0.88, h * 0.12),
        Radius.circular(h * 0.05),
      ),
      paint,
    );
    // Points on the crown tips.
    for (final (cx, cy) in [(0.12, 0.24), (0.50, 0.12), (0.88, 0.24)]) {
      canvas.drawCircle(Offset(w * cx, h * cy), math.min(w, h) * 0.055, paint);
    }
  }

  @override
  bool shouldRepaint(_CrownPainter oldDelegate) => oldDelegate.color != color;
}
