package cc.skysparkle.matewave.ui.components

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.tween
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import cc.skysparkle.matewave.engine.Board
import cc.skysparkle.matewave.engine.Move
import cc.skysparkle.matewave.engine.Piece
import cc.skysparkle.matewave.engine.PieceColor
import cc.skysparkle.matewave.engine.PieceType
import cc.skysparkle.matewave.settings.BoardAppearance
import cc.skysparkle.matewave.settings.PieceSet
import cc.skysparkle.matewave.settings.PieceSetState
import cc.skysparkle.matewave.ui.theme.HighlightCheck
import cc.skysparkle.matewave.ui.theme.HighlightHint
import cc.skysparkle.matewave.ui.theme.HighlightLastMove
import cc.skysparkle.matewave.ui.theme.HighlightMove
import kotlin.math.floor
import kotlin.math.roundToInt

/** The twelve pictures of the chosen piece set, decoded once and shared by the board and the other piece views. */
internal object PieceImages {
    @Volatile private var cache: Pair<PieceSet, Array<ImageBitmap>>? = null

    fun get(context: Context, set: PieceSet = PieceSetState.current): Array<ImageBitmap> {
        cache?.let { if (it.first == set) return it.second }
        synchronized(this) {
            cache?.let { if (it.first == set) return it.second }
            val options = BitmapFactory.Options().apply { inScaled = false }
            val types = PieceType.entries
            val loaded = Array(PieceColor.entries.size * types.size) { i ->
                val res = set.res(types[i % types.size], PieceColor.entries[i / types.size])
                BitmapFactory.decodeResource(context.resources, res, options).asImageBitmap()
            }
            // Only the set in use stays in memory.
            cache = set to loaded
            return loaded
        }
    }

    fun of(context: Context, type: PieceType, color: PieceColor): ImageBitmap = get(context)[indexOf(type, color)]

    fun indexOf(type: PieceType, color: PieceColor): Int = color.ordinal * PieceType.entries.size + type.ordinal
}

@Composable
fun ChessBoardView(
    board: Board,
    selectedSquare: Int?,
    legalTargets: List<Move>,
    kingInCheckSquare: Int?,
    flipped: Boolean,
    onSquareClick: (Int) -> Unit,
    modifier: Modifier = Modifier,
    lastMove: Move? = null,
    hintSquare: Int? = null,
    interactionEnabled: Boolean = true,
    /** A square briefly tinted to confirm or reject a move (puzzles). */
    flashSquare: Int? = null,
    flashColor: Color = Color.Transparent,
    /** Overrides the last-move setting; null follows it. */
    highlightLastMove: Boolean? = null
) {
    val context = LocalContext.current
    // Read once: the appearance changes only in settings, while no board is on screen.
    val appearance = remember { BoardAppearance(context) }
    val theme = remember { appearance.theme }
    val showCoords = remember { appearance.showCoordinates }
    val lastMoveSetting = remember { appearance.showLastMove }
    val showLastMove = highlightLastMove ?: lastMoveSetting
    val showCheck = remember { appearance.showCheckHighlight }

    val pieceSet = PieceSetState.current
    val pieceImages = remember(pieceSet) { PieceImages.get(context, pieceSet) }

    val targetMask = remember(legalTargets) {
        var mask = 0L
        for (m in legalTargets) mask = mask or (1L shl m.to)
        mask
    }

    val coordPaint = remember {
        Paint().apply { isAntiAlias = true; typeface = Typeface.DEFAULT_BOLD }
    }

    val currentOnSquareClick by rememberUpdatedState(onSquareClick)
    val currentBoard by rememberUpdatedState(board)
    val currentSelected by rememberUpdatedState(selectedSquare)
    val currentTargetMask by rememberUpdatedState(targetMask)

    // Piece animation, as in Lichess (chessground): pieces slide to their new square with an
    // ease-in-out-cubic curve and captured pieces fade out, both over 150 ms.
    val motion = remember { PieceMotion() }
    var progress by remember { mutableFloatStateOf(1f) }
    val animationsOn = remember { animatorScale(context) > 0f }
    val snapshot = motion.snapshot
    if (snapshot == null) {
        motion.snapshot = board.squares.copyOf()
    } else if (!snapshot.contentEquals(board.squares)) {
        motion.prepare(snapshot, board.squares)
        motion.snapshot = board.squares.copyOf()
        motion.version++
        progress = if (animationsOn && motion.active) 0f else 1f
    }
    LaunchedEffect(motion.version) {
        if (motion.version > 0 && animationsOn && motion.active) {
            animate(0f, 1f, animationSpec = tween(PIECE_ANIM_MS, easing = LinearEasing)) { v, _ -> progress = v }
            progress = 1f
        }
    }

    var dragSquare by remember { mutableStateOf<Int?>(null) }
    var dragPos by remember { mutableStateOf<Offset?>(null) }

    Spacer(
        modifier = modifier
            .fillMaxWidth()
            .aspectRatio(1f)
            .pointerInput(flipped, interactionEnabled) {
                if (interactionEnabled) {
                    detectTapGestures { tap ->
                        val cellPx = size.width / 8f
                        val col = floor(tap.x / cellPx).toInt().coerceIn(0, 7)
                        val row = floor(tap.y / cellPx).toInt().coerceIn(0, 7)
                        val displayRank = if (flipped) row else 7 - row
                        val displayFile = if (flipped) 7 - col else col
                        currentOnSquareClick(displayRank * 8 + displayFile)
                    }
                }
            }
            .pointerInput(flipped, interactionEnabled) {
                if (interactionEnabled) {
                    detectDragGesturesAfterLongPress(
                        onDragStart = { start ->
                            val src = squareAt(start.x, start.y, size.width.toFloat(), flipped)
                            val piece = if (src >= 0) currentBoard.pieceAt(src) else null

                            if (piece != null && piece.color == currentBoard.sideToMove) {
                                dragSquare = src
                                dragPos = start

                                if (currentSelected != src) currentOnSquareClick(src)
                            }
                        },
                        onDrag = { change, _ ->
                            if (dragSquare != null) dragPos = change.position
                        },
                        onDragEnd = {
                            val src = dragSquare
                            val pos = dragPos
                            dragSquare = null
                            dragPos = null
                            if (src != null && pos != null && currentSelected == src) {
                                val target = squareAt(pos.x, pos.y, size.width.toFloat(), flipped)
                                if (target >= 0 && target != src &&
                                    ((currentTargetMask shr target) and 1L) != 0L
                                ) {
                                    motion.skip = intArrayOf(src, target)
                                    currentOnSquareClick(target)
                                }
                            }
                        },
                        onDragCancel = {
                            dragSquare = null
                            dragPos = null
                        }
                    )
                }
            }
            .drawWithCache {
                // Sizes and text metrics change only with the board size.
                val cell = size.width / 8f
                val pieceSize = cell * 0.86f
                val inset = (cell - pieceSize) / 2f
                val pieceDst = IntSize(pieceSize.roundToInt(), pieceSize.roundToInt())
                val liftedSize = pieceSize * LIFT_SCALE
                val liftedDst = IntSize(liftedSize.roundToInt(), liftedSize.roundToInt())
                val hoverStroke = Stroke(width = cell * 0.07f)
                onDrawBehind {
                    val lastFrom = if (showLastMove) (lastMove?.from ?: -1) else -1
                    val lastTo = if (showLastMove) (lastMove?.to ?: -1) else -1
                    val selected = selectedSquare ?: -1
                    val checkSquare = if (showCheck) (kingInCheckSquare ?: -1) else -1
                    val hint = hintSquare ?: -1
                    val flash = flashSquare ?: -1

                    val dSq = dragSquare
                    val dPos = dragPos
                    val liftedSq = if (dSq != null && dPos != null && selected == dSq) dSq else -1
                    val liftedAt: Offset? = if (liftedSq >= 0) dPos else null

                    for (row in 0 until 8) {
                        for (col in 0 until 8) {
                            val displayRank = if (flipped) row else 7 - row
                            val displayFile = if (flipped) 7 - col else col
                            val sqIndex = displayRank * 8 + displayFile
                            val isLight = (displayRank + displayFile) % 2 == 1
                            var color = if (isLight) theme.light else theme.dark
                            if (sqIndex == lastFrom || sqIndex == lastTo) color = HighlightLastMove
                            if (sqIndex == hint) color = HighlightHint
                            if (sqIndex == selected) color = HighlightMove
                            if (sqIndex == checkSquare) color = HighlightCheck
                            drawRect(
                                color = color,
                                topLeft = Offset(col * cell, row * cell),
                                size = Size(cell, cell)
                            )
                            if (sqIndex == flash) {
                                drawRect(color = flashColor, topLeft = Offset(col * cell, row * cell), size = Size(cell, cell))
                            }

                            if (showCoords) {
                                val labelColor = if (isLight) theme.dark else theme.light
                                if (row == 7) {
                                    drawCoordinate(
                                        FILE_LABELS[displayFile],
                                        Offset(col * cell + cell * 0.78f, row * cell + cell * 0.80f),
                                        cell, labelColor, coordPaint
                                    )
                                }
                                if (col == 0) {
                                    drawCoordinate(
                                        RANK_LABELS[displayRank],
                                        Offset(col * cell + cell * 0.10f, row * cell + cell * 0.22f),
                                        cell, labelColor, coordPaint
                                    )
                                }
                            }
                            if ((targetMask shr sqIndex) and 1L != 0L) {
                                drawCircle(
                                    color = HighlightMove,
                                    radius = cell * 0.14f,
                                    center = Offset(col * cell + cell / 2, row * cell + cell / 2)
                                )
                            }
                        }
                    }

                    val t = progress
                    val animating = t < 1f
                    val slide = if (animating) 1f - SLIDE_EASING.transform(t) else 0f

                    // A captured piece fades out under the piece that takes its square.
                    if (animating) {
                        val alpha = 1f - FADE_EASING.transform(t)
                        for ((sq, piece) in motion.fading) {
                            val col = if (flipped) 7 - sq % 8 else sq % 8
                            val row = if (flipped) sq / 8 else 7 - sq / 8
                            drawImage(
                                image = pieceImages[PieceImages.indexOf(piece.type, piece.color)],
                                dstOffset = IntOffset(
                                    (col * cell + inset).roundToInt(),
                                    (row * cell + inset).roundToInt()
                                ),
                                dstSize = pieceDst,
                                alpha = alpha,
                                filterQuality = FilterQuality.Medium
                            )
                        }
                    }

                    for (row in 0 until 8) {
                        for (col in 0 until 8) {
                            val displayRank = if (flipped) row else 7 - row
                            val displayFile = if (flipped) 7 - col else col
                            val pieceSq = displayRank * 8 + displayFile
                            if (pieceSq == liftedSq) continue
                            val piece = board.pieceAt(pieceSq) ?: continue
                            var x = col * cell + inset
                            var y = row * cell + inset
                            if (animating) {
                                val from = motion.moving[pieceSq]
                                if (from != null && from.first == piece) {
                                    val fromCol = if (flipped) 7 - from.second % 8 else from.second % 8
                                    val fromRow = if (flipped) from.second / 8 else 7 - from.second / 8
                                    x += (fromCol - col) * cell * slide
                                    y += (fromRow - row) * cell * slide
                                }
                            }
                            drawImage(
                                image = pieceImages[PieceImages.indexOf(piece.type, piece.color)],
                                dstOffset = IntOffset(x.roundToInt(), y.roundToInt()),
                                dstSize = pieceDst,
                                filterQuality = FilterQuality.Medium
                            )
                        }
                    }

                    if (liftedAt != null) {
                        val liftedPiece = board.pieceAt(liftedSq)
                        if (liftedPiece != null) {
                            val hover = squareAt(liftedAt.x, liftedAt.y, size.width, flipped)
                            if (hover >= 0 && ((targetMask shr hover) and 1L) != 0L) {
                                val hRank = hover / 8
                                val hFile = hover % 8
                                val hRow = if (flipped) hRank else 7 - hRank
                                val hCol = if (flipped) 7 - hFile else hFile
                                drawRect(
                                    color = Color.White.copy(alpha = 0.75f),
                                    topLeft = Offset(hCol * cell, hRow * cell),
                                    size = Size(cell, cell),
                                    style = hoverStroke
                                )
                            }
                            val cx = liftedAt.x
                            val cy = liftedAt.y - cell * 0.55f
                            drawOval(
                                color = Color.Black.copy(alpha = 0.30f),
                                topLeft = Offset(liftedAt.x - liftedSize * 0.36f, liftedAt.y + cell * 0.05f),
                                size = Size(liftedSize * 0.72f, liftedSize * 0.28f)
                            )
                            drawImage(
                                image = pieceImages[PieceImages.indexOf(liftedPiece.type, liftedPiece.color)],
                                dstOffset = IntOffset(
                                    (cx - liftedSize / 2f).roundToInt(),
                                    (cy - liftedSize / 2f).roundToInt()
                                ),
                                dstSize = liftedDst,
                                filterQuality = FilterQuality.Medium
                            )
                        }
                    }
                }
            }
    )
}

private const val LIFT_SCALE = 1.6f

/** Lichess animates a move in 150 ms. */
private const val PIECE_ANIM_MS = 150
/** Flutter's Curves.easeInOutCubic, used by Lichess for sliding pieces. */
private val SLIDE_EASING = CubicBezierEasing(0.645f, 0.045f, 0.355f, 1f)
/** Flutter's Curves.easeInQuad, used by Lichess for pieces fading out. */
private val FADE_EASING = CubicBezierEasing(0.55f, 0.085f, 0.68f, 0.53f)

private fun animatorScale(context: Context): Float = runCatching {
    android.provider.Settings.Global.getFloat(
        context.contentResolver, android.provider.Settings.Global.ANIMATOR_DURATION_SCALE, 1f
    )
}.getOrDefault(1f)

/**
 * What moved between two positions, worked out the way chessground does it: every piece that
 * appeared on a square slides in from the closest square that lost the same piece; pieces that
 * lost their square without sliding anywhere (captured) fade out.
 */
private class PieceMotion {
    var snapshot: Array<Piece?>? = null
    var version = 0
    /** Squares (the dragged piece's origin and drop) that must not animate: it is already there. */
    var skip: IntArray? = null
    /** Destination square -> piece and the square it comes from. */
    var moving: Map<Int, Pair<Piece, Int>> = emptyMap()
    var fading: Map<Int, Piece> = emptyMap()
    val active: Boolean get() = moving.isNotEmpty() || fading.isNotEmpty()

    fun prepare(old: Array<Piece?>, new: Array<Piece?>) {
        val skipped = skip
        skip = null
        val appeared = ArrayList<Int>()
        val vanished = ArrayList<Int>()
        for (sq in 0 until 64) {
            if (skipped != null && sq in skipped) continue
            if (old[sq] == new[sq]) continue
            if (new[sq] != null) appeared.add(sq)
            if (old[sq] != null) vanished.add(sq)
        }
        // A whole new position (puzzle, new game, takeback far back) is shown at once.
        if (appeared.size + vanished.size > MAX_ANIMATED_CHANGES) {
            moving = emptyMap(); fading = emptyMap()
            return
        }
        val slides = HashMap<Int, Pair<Piece, Int>>()
        val origins = HashSet<Int>()
        for (to in appeared) {
            val piece = new[to] ?: continue
            var best = -1
            var bestDist = Int.MAX_VALUE
            for (from in vanished) {
                if (old[from] != piece) continue
                val dx = to % 8 - from % 8
                val dy = to / 8 - from / 8
                val d = dx * dx + dy * dy
                if (d < bestDist) { bestDist = d; best = from }
            }
            if (best >= 0) { slides[to] = piece to best; origins.add(best) }
        }
        val gone = HashMap<Int, Piece>()
        for (sq in vanished) if (sq !in origins) old[sq]?.let { gone[sq] = it }
        moving = slides
        fading = gone
    }
}

private const val MAX_ANIMATED_CHANGES = 8

private fun squareAt(x: Float, y: Float, boardPx: Float, flipped: Boolean): Int {
    if (x < 0f || y < 0f || x >= boardPx || y >= boardPx) return -1
    val cellPx = boardPx / 8f
    val col = floor(x / cellPx).toInt().coerceIn(0, 7)
    val row = floor(y / cellPx).toInt().coerceIn(0, 7)
    val displayRank = if (flipped) row else 7 - row
    val displayFile = if (flipped) 7 - col else col
    return displayRank * 8 + displayFile
}

private val FILE_LABELS = Array(8) { ('a' + it).toString() }
private val RANK_LABELS = Array(8) { (it + 1).toString() }

private fun DrawScope.drawCoordinate(
    text: String,
    position: Offset,
    cell: Float,
    color: Color,
    paint: Paint
) {
    paint.color = color.toArgb()
    paint.textSize = cell * 0.20f
    drawContext.canvas.nativeCanvas.drawText(text, position.x, position.y, paint)
}
