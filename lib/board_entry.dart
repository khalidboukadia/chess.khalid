import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';

import 'board_effects.dart';
import 'sound.dart';

/// The piece entry animation when a game opens (owner's request,
/// 2026-12-10): every piece slides in from its own player's side of
/// the board — the bottom army rises from the bottom edge, the top
/// army drops from the top edge — each piece on its own random
/// delay, so the army pours in differently every game.
///
/// It is an overlay: the real board underneath runs in blindfold
/// mode (squares and coordinates visible, pieces hidden) while this
/// layer slides the same cburnett pieces into place, clipped to the
/// board so they emerge from the edge. When it finishes it calls
/// [onDone] and the page un-blindfolds the board; the handover is
/// invisible because the overlay ends exactly on the real squares.
class PieceEntryOverlay extends StatefulWidget {
  const PieceEntryOverlay({
    super.key,
    required this.boardSize,
    required this.orientation,
    required this.fen,
    required this.rotateTopPieces,
    required this.onDone,
    this.seed,
  });

  final double boardSize;
  final Side orientation;

  /// The position whose pieces slide in (the game's opening position,
  /// or a resumed game's position).
  final String fen;

  /// Local two-player mode turns the far player's pieces to face
  /// them; the overlay must match or the handover would flip them.
  final bool rotateTopPieces;

  final VoidCallback onDone;

  /// Fixes the random delays (tests); null in the app, where every
  /// entry shuffles afresh.
  final int? seed;

  @override
  State<PieceEntryOverlay> createState() => _PieceEntryOverlayState();
}

class _EntryPiece {
  const _EntryPiece({
    required this.kind,
    required this.target,
    required this.fromBottom,
    required this.delayMs,
    required this.rotated,
  });

  final PieceKind kind;
  final Rect target;
  final bool fromBottom;
  final int delayMs;
  final bool rotated;
}

class _PieceEntryOverlayState extends State<PieceEntryOverlay>
    with SingleTickerProviderStateMixin {
  static const int _pieceMs = 600;
  static const int _totalMs = 1000;

  late final AnimationController _controller;
  late final List<_EntryPiece> _pieces;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _pieces = _computePieces();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: _totalMs),
    );
    _controller.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_done) {
        _done = true;
        widget.onDone();
      }
    });
    _controller.forward();
    // The owner's scatter sound runs with the pieces pouring in.
    BoardSound.play('scatter');
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<_EntryPiece> _computePieces() {
    final position = Chess.fromSetup(Setup.parseFen(widget.fen));
    final random = math.Random(widget.seed);
    final pieces = <_EntryPiece>[];
    for (final square in Square.values) {
      final piece = position.board.pieceAt(square);
      if (piece == null) {
        continue;
      }
      final fromBottom = piece.color == widget.orientation;
      pieces.add(
        _EntryPiece(
          kind: piece.kind,
          target: squareRect(square, widget.boardSize, widget.orientation),
          fromBottom: fromBottom,
          // Random start per piece, still from its player's side.
          delayMs: random.nextInt(380),
          rotated: widget.rotateTopPieces && !fromBottom,
        ),
      );
    }
    return pieces;
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return const SizedBox.shrink();
    }
    final square = widget.boardSize / 8;
    return AbsorbPointer(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final elapsed = _controller.value * _totalMs;
            return Stack(
              children: [
                for (final piece in _pieces) _pieceAt(piece, elapsed, square),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _pieceAt(_EntryPiece piece, double elapsedMs, double square) {
    final t = ((elapsedMs - piece.delayMs) / _pieceMs).clamp(0.0, 1.0);
    final eased = 1 - math.pow(1 - t, 3).toDouble(); // easeOutCubic
    final startTop =
        piece.fromBottom ? widget.boardSize + square * 0.1 : -square * 1.1;
    final top = startTop + (piece.target.top - startTop) * eased;
    Widget image = Image(
      image: PieceSet.cburnettAssets[piece.kind]!,
      width: square,
      height: square,
      filterQuality: FilterQuality.medium,
    );
    if (piece.rotated) {
      image = Transform.rotate(angle: math.pi, child: image);
    }
    return Positioned(left: piece.target.left, top: top, child: image);
  }
}
