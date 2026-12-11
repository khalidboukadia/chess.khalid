import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import 'l10n.dart';
import 'puzzles.dart';
import 'storage.dart';

/// The puzzles journey (owner's order 2026-12-11, from his chess.com
/// screenshots): the 100 easiest puzzles of the bank as numbered
/// levels on a winding isometric wooden path. Completed levels are
/// green cubes with a check, the current level carries the pawn and
/// avatar bubble under a green glow, upcoming levels are numbered
/// wood cubes. Every visual asset comes from the owner's bitmap
/// sprite sheet (2026-12-11): knights, cubes, pawn, glow, avatar,
/// trees, twigs, puzzle piece, plank and arrow. Nothing is drawn
/// by code except the level-number discs.
///
/// Later shapes for the other puzzle groups will sit beside this
/// one; for now Puzzles opens straight onto this journey.
class PuzzleJourneyPage extends StatefulWidget {
  const PuzzleJourneyPage({super.key});

  @override
  State<PuzzleJourneyPage> createState() => _PuzzleJourneyPageState();
}

class _PuzzleJourneyPageState extends State<PuzzleJourneyPage> {
  List<Puzzle>? _levels;
  Set<String> _solved = {};
  Map<String, ui.Image> _art = {};
  final ScrollController _scroll = ScrollController();
  bool _scrolledToCurrent = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadArt() async {
    const names = [
      'knight_light',
      'knight_dark',
      'cube_wood',
      'cube_green',
      'pawn',
      'glow',
      'puzzle_piece',
      'plank',
      'arrow',
      'tree_light',
      'tree_dark',
      'twig',
    ];
    final art = <String, ui.Image>{};
    for (final name in names) {
      final data = await rootBundle.load('assets/journey/$name.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      art[name] = (await codec.getNextFrame()).image;
    }
    if (mounted) {
      setState(() => _art = art);
    }
  }

  Future<void> _load() async {
    _loadArt();
    final bank = await PuzzleBank.load();
    final solved = await SolvedPuzzles.loadSolved();
    final levels = [...bank]..sort((a, b) => a.rating.compareTo(b.rating));
    if (!mounted) {
      return;
    }
    setState(() {
      _levels = levels.take(100).toList();
      _solved = solved;
    });
    _scrollToCurrent();
  }

  int get _current {
    final levels = _levels!;
    final index = levels.indexWhere((p) => !_solved.contains(p.id));
    return index == -1 ? levels.length - 1 : index;
  }

  int get _doneCount => _levels!.where((p) => _solved.contains(p.id)).length;

  void _scrollToCurrent() {
    if (_scrolledToCurrent) {
      return;
    }
    _scrolledToCurrent = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients || _levels == null) {
        return;
      }
      final width = MediaQuery.sizeOf(context).width;
      final nodeY = JourneyGeometry.nodeCenter(_current, width).dy;
      // Reversed scroll: offset 0 is the bottom of the map, where
      // level 1 lives. Land the current level in the lower third.
      final target = nodeY - _scroll.position.viewportDimension * 0.35;
      _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
    });
  }

  Future<void> _openLevel(int index) async {
    final levels = _levels!;
    if (index > _current) {
      return; // Locked until the levels before it are solved.
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PuzzlePage(pool: levels, startIndex: index),
      ),
    );
    final solved = await SolvedPuzzles.loadSolved();
    if (mounted) {
      setState(() => _solved = solved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final levels = _levels;
    return Scaffold(
      backgroundColor: const Color(0xFF2E1D11),
      body: Stack(
        children: [
          if (levels == null)
            const Center(child: CircularProgressIndicator(color: _accent))
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return SingleChildScrollView(
                  controller: _scroll,
                  reverse: true,
                  child: SizedBox(
                    width: width,
                    height: JourneyGeometry.contentHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _JourneyPainter(
                              levels: levels,
                              solved: _solved,
                              current: _current,
                              art: _art,
                            ),
                          ),
                        ),
                        for (var i = 0; i < levels.length; i++)
                          _nodeTapTarget(i, width),
                        _avatarBubble(width),
                      ],
                    ),
                  ),
                );
              },
            ),
          _header(),
        ],
      ),
    );
  }

  Widget _nodeTapTarget(int index, double width) {
    final center = JourneyGeometry.nodeCenter(index, width);
    return Positioned(
      left: center.dx - 44,
      top: JourneyGeometry.contentHeight - center.dy - 58,
      width: 88,
      height: 104,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openLevel(index),
      ),
    );
  }

  Widget _avatarBubble(double width) {
    final center = JourneyGeometry.nodeCenter(_current, width);
    return Positioned(
      left: center.dx - 27,
      top: JourneyGeometry.contentHeight - center.dy - 152,
      child: IgnorePointer(
        child: Image.asset(
          'assets/journey/avatar.png',
          width: 54,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
  }

  Widget _header() {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            _headerChip(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.arrow_back, size: 18, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    tr('menu'),
                    style: const TextStyle(color: Colors.white, fontSize: 15),
                  ),
                ],
              ),
              onTap: () => Navigator.of(context).pop(),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _headerChip(
                child: Text(
                  tr('puzzles'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (_levels != null) ...[
              const SizedBox(width: 10),
              _headerChip(
                child: Text(
                  '$_doneCount/100',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: _accent,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _headerChip({required Widget child, VoidCallback? onTap}) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
      ),
      child: child,
    );
    if (onTap == null) {
      return chip;
    }
    return GestureDetector(onTap: onTap, child: chip);
  }
}

const Color _accent = Color(0xFF35E07E);

/// Shared geometry: node positions measured from the BOTTOM of the
/// map (level 1 at the bottom, the path winds upward).
class JourneyGeometry {
  static const double stepY = 80;
  static const double bottomPad = 210;
  static const double topPad = 190;
  static const int count = 100;

  static double get contentHeight => bottomPad + (count - 1) * stepY + topPad;

  static Offset nodeCenter(int index, double width) {
    final x = width / 2 + math.sin(index * 0.62) * width * 0.30;
    final yFromBottom = bottomPad + index * stepY;
    return Offset(x, yFromBottom);
  }
}

class _JourneyPainter extends CustomPainter {
  _JourneyPainter({
    required this.levels,
    required this.solved,
    required this.current,
    required this.art,
  });

  final List<Puzzle> levels;
  final Set<String> solved;
  final int current;

  /// The owner's segment cutouts (knights, cubes, pawn, check),
  /// background-removed. No code-drawn scenery: the owner removed
  /// it all and will send a bitmap print (2026-12-11).
  final Map<String, ui.Image> art;

  // Canvas y grows downward; geometry y grows upward from the bottom.
  double _cy(double yFromBottom, Size size) => size.height - yFromBottom;

  @override
  void paint(Canvas canvas, Size size) {
    _background(canvas, size);
    _decor(canvas, size);
    // Farther (higher) cubes first so nearer ones overlap them.
    for (var i = levels.length - 1; i >= 0; i--) {
      _cube(canvas, size, i);
    }
    _pawnMarker(canvas, size);
  }

  void _background(Canvas canvas, Size size) {
    // Plain ground for now: the owner removed every code-drawn
    // asset and will send a bitmap print for the map (2026-12-11).
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF38240F),
    );
  }

  void _sprite(
    Canvas canvas,
    String name,
    Offset center, {
    required double width,
    double rotation = 0,
    bool flip = false,
  }) {
    final image = art[name];
    if (image == null) {
      return;
    }
    final height = width * image.height / image.width;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    if (rotation != 0) {
      canvas.rotate(rotation);
    }
    if (flip) {
      canvas.scale(-1, 1);
    }
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(-width / 2, -height / 2, width, height),
      Paint()..filterQuality = FilterQuality.medium,
    );
    canvas.restore();
  }

  void _decor(Canvas canvas, Size size) {
    // Bare trees along both edges, alternating light and dark.
    for (var i = 0; i < 14; i++) {
      final yFromBottom = 420.0 + i * 600;
      final left = i.isEven;
      _sprite(
        canvas,
        left ? 'tree_light' : 'tree_dark',
        Offset(left ? 34 : size.width - 34, _cy(yFromBottom, size)),
        width: left ? 190 : 150,
        flip: !left,
      );
    }
    // Scattered twigs.
    final random = math.Random(7);
    for (var i = 0; i < 26; i++) {
      _sprite(
        canvas,
        'twig',
        Offset(
          30 + random.nextDouble() * (size.width - 60),
          random.nextDouble() * size.height,
        ),
        width: 44 + random.nextDouble() * 26,
        rotation: random.nextDouble() * 3.14,
      );
    }
    // Giant knight statues alternating light/dark and sides.
    for (var i = 0; i < 8; i++) {
      final level = 7 + i * 13;
      final node = JourneyGeometry.nodeCenter(level, size.width);
      final left = i.isEven;
      _sprite(
        canvas,
        left ? 'knight_light' : 'knight_dark',
        Offset(
          left ? size.width * 0.15 : size.width * 0.85,
          _cy(node.dy + 30, size) - 102,
        ),
        width: 126,
      );
    }
    // Start props: puzzle piece and plank, arrow sign mid-path.
    _sprite(
      canvas,
      'puzzle_piece',
      Offset(size.width * 0.17, _cy(105, size)),
      width: 200,
    );
    _sprite(
      canvas,
      'plank',
      Offset(size.width * 0.85, _cy(80, size)),
      width: 210,
      rotation: -0.32,
    );
    for (var i = 0; i < 4; i++) {
      final node = JourneyGeometry.nodeCenter(10 + i * 26, size.width);
      _sprite(
        canvas,
        'arrow',
        Offset(size.width / 2, _cy(node.dy, size)),
        width: 76,
        rotation: i.isEven ? 0 : 3.14,
      );
    }
  }

  void _cube(Canvas canvas, Size size, int index) {
    final node = JourneyGeometry.nodeCenter(index, size.width);
    final cx = node.dx;
    final topY = _cy(node.dy, size);
    final done = solved.contains(levels[index].id);
    final image = art[done ? 'cube_green' : 'cube_wood'];
    if (image == null) {
      return;
    }
    const width = 88.0;
    final height = width * image.height / image.width;
    // Shadow, then the cube with its top panel centred on the node.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, topY + height * 0.62),
        width: width * 1.05,
        height: 18,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromLTWH(cx - width / 2, topY - height * 0.30, width, height),
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (!done) {
      canvas.drawCircle(
        Offset(cx, topY),
        15,
        Paint()..color = const Color(0xFF2A211C),
      );
      final text = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w800,
            fontFamily: 'Alphazet',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(cx - text.width / 2, topY - text.height / 2));
    }
  }

  void _pawnMarker(Canvas canvas, Size size) {
    final node = JourneyGeometry.nodeCenter(current, size.width);
    final cx = node.dx;
    final baseY = _cy(node.dy, size) + 6;
    // Green glow from the bitmap sheet.
    _sprite(canvas, 'glow', Offset(cx, baseY - 24), width: 112);
    // White pawn figure: the owner's cutout.
    final pawn = art['pawn'];
    if (pawn == null) {
      return;
    }
    const height = 68.0;
    final width = height * pawn.width / pawn.height;
    canvas.drawImageRect(
      pawn,
      Rect.fromLTWH(0, 0, pawn.width.toDouble(), pawn.height.toDouble()),
      Rect.fromLTWH(cx - width / 2, baseY - height + 4, width, height),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _JourneyPainter oldDelegate) =>
      oldDelegate.solved != solved ||
      oldDelegate.current != current ||
      oldDelegate.art != art;
}
