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
/// wood cubes. Giant knight statues, bare trees and wood props
/// decorate the dark wood-grain map, all drawn by code to match the
/// reference composition (no chess.com assets are copied).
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
      'check',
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
      left: center.dx - 26,
      top: JourneyGeometry.contentHeight - center.dy - 146,
      child: IgnorePointer(
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white, width: 2),
                image: const DecorationImage(
                  image: AssetImage('assets/journey/avatar.png'),
                  fit: BoxFit.cover,
                ),
              ),
            ),
            CustomPaint(size: const Size(16, 9), painter: _BubbleTailPainter()),
          ],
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

class _BubbleTailPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path =
        Path()
          ..moveTo(0, 0)
          ..lineTo(size.width, 0)
          ..lineTo(size.width / 2, size.height)
          ..close();
    canvas.drawPath(path, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
  /// background-removed; drawn shapes remain as fallback while the
  /// images load.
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
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF38240F),
    );
    final random = math.Random(11);
    // Vertical planks with grain.
    for (var x = 0.0; x < size.width; x += 92) {
      final shade = 0.9 + random.nextDouble() * 0.25;
      canvas.drawRect(
        Rect.fromLTWH(x, 0, 92, size.height),
        Paint()
          ..color = Color.fromRGBO(
            (62 * shade).round(),
            (40 * shade).round(),
            (20 * shade).round(),
            1,
          ),
      );
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        Paint()
          ..color = const Color(0xFF241605)
          ..strokeWidth = 2,
      );
      for (var g = 0; g < 7; g++) {
        final gx = x + 8 + random.nextDouble() * 76;
        final path = Path()..moveTo(gx, 0);
        for (var y = 0.0; y <= size.height; y += 160) {
          path.lineTo(gx + math.sin(y / 300 + gx) * 5, y);
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = const Color(0xFF2C1A08).withValues(alpha: 0.5)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        );
      }
    }
    // Scattered twigs and stones.
    for (var i = 0; i < 90; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      if (random.nextBool()) {
        canvas.drawOval(
          Rect.fromCenter(center: Offset(x, y), width: 16, height: 9),
          Paint()..color = const Color(0xFF4A3520),
        );
      }
    }
  }

  void _decor(Canvas canvas, Size size) {
    // Bare trees along both edges.
    for (var i = 0; i < 14; i++) {
      final yFromBottom = 300.0 + i * 640;
      final left = i.isEven;
      _tree(
        canvas,
        Offset(left ? 6 : size.width - 6, _cy(yFromBottom, size)),
        left ? 1 : -1,
        150 + (i % 3) * 36.0,
        Color(i % 2 == 0 ? 0xFF8A6A48 : 0xFF6E5A44),
      );
    }
    // Giant statues flanking the path: knights and bishops,
    // light and dark, alternating sides as the path climbs.
    for (var i = 0; i < 8; i++) {
      final level = 7 + i * 13;
      final node = JourneyGeometry.nodeCenter(level, size.width);
      final left = i.isEven;
      final bishop = i % 4 >= 2;
      final knight = art[left ? 'knight_light' : 'knight_dark'];
      final ground = Offset(
        left ? size.width * 0.15 : size.width * 0.85,
        _cy(node.dy + 30, size),
      );
      if (bishop) {
        _bishopStatue(canvas, ground, height: 205, light: left);
      } else if (knight != null) {
        const height = 205.0;
        final width = height * knight.width / knight.height;
        canvas.drawImageRect(
          knight,
          Rect.fromLTWH(
            0,
            0,
            knight.width.toDouble(),
            knight.height.toDouble(),
          ),
          Rect.fromLTWH(
            ground.dx - width / 2,
            ground.dy - height,
            width,
            height,
          ),
          Paint()..filterQuality = FilterQuality.medium,
        );
      } else {
        _knightStatue(canvas, ground, height: 195, light: left, flip: !left);
      }
    }
    // Puzzle-piece prop at the start, plank beside it.
    _puzzlePiece(canvas, Offset(size.width * 0.16, _cy(120, size)), 150);
    canvas.save();
    canvas.translate(size.width * 0.84, _cy(90, size));
    canvas.rotate(-0.5);
    canvas.drawRect(
      const Rect.fromLTWH(-95, -34, 190, 68),
      Paint()..color = const Color(0xFFA8743C),
    );
    for (var g = -2; g <= 2; g++) {
      canvas.drawLine(
        Offset(-95, g * 13.0),
        Offset(95, g * 13.0 + 4),
        Paint()
          ..color = const Color(0xFF7E5226)
          ..strokeWidth = 2,
      );
    }
    canvas.restore();
  }

  void _tree(
    Canvas canvas,
    Offset base,
    double dir,
    double height,
    Color color,
  ) {
    final paint =
        Paint()
          ..color = color
          ..strokeCap = StrokeCap.round;
    void branch(
      Offset from,
      double angle,
      double length,
      double width,
      int depth,
    ) {
      final to =
          from + Offset(math.cos(angle) * length, -math.sin(angle) * length);
      paint.strokeWidth = width;
      canvas.drawLine(from, to, paint);
      if (depth == 0) {
        return;
      }
      branch(to, angle + 0.42 * dir, length * 0.72, width * 0.66, depth - 1);
      branch(to, angle - 0.30 * dir, length * 0.78, width * 0.7, depth - 1);
    }

    branch(base, math.pi / 2 - 0.18 * dir, height * 0.42, 9, 5);
  }

  void _knightStatue(
    Canvas canvas,
    Offset groundCenter, {
    required double height,
    required bool light,
    required bool flip,
  }) {
    final body = light ? const Color(0xFFD9B98C) : const Color(0xFF4A3423);
    final shade = light ? const Color(0xFFB28A5C) : const Color(0xFF2E1F13);
    final mane = light ? const Color(0xFFC49A68) : const Color(0xFF8A5A33);
    canvas.save();
    canvas.translate(groundCenter.dx, groundCenter.dy);
    if (flip) {
      canvas.scale(-1, 1);
    }
    final s = height / 120;
    canvas.scale(s, s);
    // Ground shadow + base.
    canvas.drawOval(
      const Rect.fromLTWH(-42, -7, 84, 14),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-36, -15, 72, 18),
      Paint()..color = shade,
    );
    canvas.drawRect(
      const Rect.fromLTWH(-30, -24, 60, 12),
      Paint()..color = body,
    );
    // Head and neck silhouette: ears up, forehead sloping to a
    // boxy muzzle, jaw notch back into a slim chest.
    final head =
        Path()
          ..moveTo(-20, -22)
          ..cubicTo(-25, -46, -24, -68, -15, -86)
          ..lineTo(-8, -108)
          ..quadraticBezierTo(-6, -115, 0, -111)
          ..lineTo(4, -102)
          ..lineTo(10, -112)
          ..quadraticBezierTo(14, -116, 17, -109)
          ..lineTo(18, -99)
          ..cubicTo(30, -92, 40, -80, 44, -66)
          ..lineTo(45, -56)
          ..quadraticBezierTo(45, -48, 36, -48)
          ..lineTo(20, -50)
          ..cubicTo(24, -42, 26, -34, 26, -22)
          ..close();
    canvas.drawPath(head, Paint()..color = body);
    // Mane along the back of the neck.
    final manePath =
        Path()
          ..moveTo(-14, -90)
          ..cubicTo(-26, -72, -30, -52, -26, -24)
          ..lineTo(-14, -24)
          ..cubicTo(-17, -52, -12, -72, -4, -88)
          ..close();
    canvas.drawPath(manePath, Paint()..color = mane);
    // Eye and muzzle.
    canvas.drawCircle(const Offset(16, -88), 3.2, Paint()..color = shade);
    canvas.drawCircle(const Offset(40, -60), 2.6, Paint()..color = shade);
    // Wood grain curves.
    final grain =
        Paint()
          ..color = shade.withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
    for (var i = 0; i < 3; i++) {
      final path =
          Path()
            ..moveTo(-18 + i * 12.0, -28)
            ..cubicTo(
              -14 + i * 12.0,
              -52,
              -6 + i * 11.0,
              -74,
              6 + i * 10.0,
              -94,
            );
      canvas.drawPath(path, grain);
    }
    canvas.restore();
  }

  /// A wooden bishop statue in the same style as the knights:
  /// mitre with its diagonal cut, ball finial, collar and base.
  void _bishopStatue(
    Canvas canvas,
    Offset groundCenter, {
    required double height,
    required bool light,
  }) {
    final body = light ? const Color(0xFFE3C298) : const Color(0xFF4A3423);
    final shade = light ? const Color(0xFFC49A68) : const Color(0xFF2E1F13);
    final rim = light ? const Color(0xFFF0D7B0) : const Color(0xFF8A5A33);
    canvas.save();
    canvas.translate(groundCenter.dx, groundCenter.dy);
    final s = height / 120;
    canvas.scale(s, s);
    canvas.drawOval(
      const Rect.fromLTWH(-42, -7, 84, 14),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawOval(
      const Rect.fromLTWH(-33, -15, 66, 17),
      Paint()..color = shade,
    );
    canvas.drawOval(
      const Rect.fromLTWH(-27, -26, 54, 14),
      Paint()..color = body,
    );
    // Stem and collar.
    final stem =
        Path()
          ..moveTo(-16, -27)
          ..cubicTo(-13, -38, -11, -44, -13, -52)
          ..lineTo(13, -52)
          ..cubicTo(11, -44, 13, -38, 16, -27)
          ..close();
    canvas.drawPath(stem, Paint()..color = body);
    canvas.drawOval(
      const Rect.fromLTWH(-20, -58, 40, 12),
      Paint()..color = shade,
    );
    // Mitre.
    final mitre =
        Path()
          ..moveTo(-19, -54)
          ..cubicTo(-22, -78, -13, -98, 0, -106)
          ..cubicTo(13, -98, 22, -78, 19, -54)
          ..quadraticBezierTo(0, -47, -19, -54)
          ..close();
    canvas.drawPath(mitre, Paint()..color = body);
    // The diagonal cut.
    canvas.save();
    canvas.clipPath(mitre);
    canvas.translate(2, -84);
    canvas.rotate(0.7);
    canvas.drawRect(
      const Rect.fromLTWH(-2.5, -20, 5, 40),
      Paint()..color = shade,
    );
    canvas.restore();
    // Ball finial.
    canvas.drawCircle(const Offset(0, -110), 7, Paint()..color = rim);
    canvas.drawCircle(
      const Offset(-2, -113),
      2.4,
      Paint()..color = Colors.white.withValues(alpha: 0.5),
    );
    // Wood grain curves.
    final grain =
        Paint()
          ..color = shade.withValues(alpha: 0.5)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
    for (var i = -1; i <= 1; i++) {
      final path =
          Path()
            ..moveTo(i * 11.0, -56)
            ..cubicTo(i * 13.0, -74, i * 9.0, -90, i * 4.0, -102);
      canvas.drawPath(path, grain);
    }
    canvas.restore();
  }

  void _puzzlePiece(Canvas canvas, Offset center, double size) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(0.35);
    final s = size / 100;
    canvas.scale(s, s);
    final path =
        Path()
          ..moveTo(-50, -34)
          ..lineTo(-14, -34)
          ..cubicTo(-14, -52, 14, -52, 14, -34)
          ..lineTo(50, -34)
          ..lineTo(50, 6)
          ..cubicTo(68, 6, 68, 34, 50, 34)
          ..lineTo(50, 50)
          ..lineTo(-50, 50)
          ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFB57E46));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xFF7E5226)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    canvas.restore();
  }

  void _cube(Canvas canvas, Size size, int index) {
    final node = JourneyGeometry.nodeCenter(index, size.width);
    final cx = node.dx;
    final topY = _cy(node.dy, size);
    final done = solved.contains(levels[index].id);
    final image = art[done ? 'cube_green' : 'cube_wood'];
    if (image == null) {
      _drawnCube(canvas, cx, topY, done, index);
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
    if (done) {
      final check = art['check'];
      if (check != null) {
        const checkWidth = 46.0;
        final checkHeight = checkWidth * check.height / check.width;
        canvas.drawImageRect(
          check,
          Rect.fromLTWH(0, 0, check.width.toDouble(), check.height.toDouble()),
          Rect.fromLTWH(
            cx - checkWidth / 2,
            topY - checkHeight / 2,
            checkWidth,
            checkHeight,
          ),
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
    } else {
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

  void _drawnCube(Canvas canvas, double cx, double topY, bool done, int index) {
    const w = 68.0; // top rhombus width
    const h = 38.0; // top rhombus height
    const depth = 40.0;
    final top = done ? const Color(0xFF7CC24F) : const Color(0xFFDCA96E);
    final left = done ? const Color(0xFF4C9433) : const Color(0xFF96622F);
    final right = done ? const Color(0xFF39702A) : const Color(0xFF75481F);

    final topFace =
        Path()
          ..moveTo(cx, topY - h / 2)
          ..lineTo(cx + w / 2, topY)
          ..lineTo(cx, topY + h / 2)
          ..lineTo(cx - w / 2, topY)
          ..close();
    final leftFace =
        Path()
          ..moveTo(cx - w / 2, topY)
          ..lineTo(cx, topY + h / 2)
          ..lineTo(cx, topY + h / 2 + depth)
          ..lineTo(cx - w / 2, topY + depth)
          ..close();
    final rightFace =
        Path()
          ..moveTo(cx + w / 2, topY)
          ..lineTo(cx, topY + h / 2)
          ..lineTo(cx, topY + h / 2 + depth)
          ..lineTo(cx + w / 2, topY + depth)
          ..close();

    // Soft shadow under the cube.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, topY + h / 2 + depth + 4),
        width: w * 1.05,
        height: 18,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawPath(leftFace, Paint()..color = left);
    canvas.drawPath(rightFace, Paint()..color = right);
    // Vertical grain on the sides.
    final grain =
        Paint()
          ..color = Colors.black.withValues(alpha: 0.18)
          ..strokeWidth = 2;
    for (var i = 1; i <= 3; i++) {
      final t = i / 4;
      canvas.drawLine(
        Offset(cx - w / 2 + w / 2 * t, topY + h / 2 * t),
        Offset(cx - w / 2 + w / 2 * t, topY + h / 2 * t + depth),
        grain,
      );
      canvas.drawLine(
        Offset(cx + w / 2 - w / 2 * t, topY + h / 2 * t),
        Offset(cx + w / 2 - w / 2 * t, topY + h / 2 * t + depth),
        grain,
      );
    }
    canvas.drawPath(topFace, Paint()..color = top);
    final edge =
        Paint()
          ..color = const Color(0xFF3A2410)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6;
    canvas.drawPath(topFace, edge);
    canvas.drawPath(leftFace, edge);
    canvas.drawPath(rightFace, edge);

    if (done) {
      final check =
          Path()
            ..moveTo(cx - 13, topY)
            ..lineTo(cx - 4, topY + 9)
            ..lineTo(cx + 15, topY - 11);
      canvas.drawPath(
        check,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    } else {
      canvas.drawCircle(
        Offset(cx, topY),
        16,
        Paint()..color = const Color(0xFF2A211C),
      );
      final text = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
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
    // Green glow.
    canvas.drawCircle(
      Offset(cx, baseY - 26),
      52,
      Paint()
        ..shader = RadialGradient(
          colors: [
            _accent.withValues(alpha: 0.5),
            _accent.withValues(alpha: 0.0),
          ],
        ).createShader(
          Rect.fromCircle(center: Offset(cx, baseY - 26), radius: 52),
        ),
    );
    // White pawn figure: the owner's cutout when loaded.
    final pawn = art['pawn'];
    if (pawn != null) {
      const height = 68.0;
      final width = height * pawn.width / pawn.height;
      canvas.drawImageRect(
        pawn,
        Rect.fromLTWH(0, 0, pawn.width.toDouble(), pawn.height.toDouble()),
        Rect.fromLTWH(cx - width / 2, baseY - height + 4, width, height),
        Paint()..filterQuality = FilterQuality.medium,
      );
      return;
    }
    final body = Paint()..color = const Color(0xFFF2F2F2);
    final shade = Paint()..color = const Color(0xFFC9C9C9);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY + 2), width: 46, height: 12),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY - 4), width: 42, height: 14),
      shade,
    );
    final torso =
        Path()
          ..moveTo(cx - 13, baseY - 6)
          ..cubicTo(
            cx - 11,
            baseY - 26,
            cx - 8,
            baseY - 32,
            cx - 12,
            baseY - 40,
          )
          ..lineTo(cx + 12, baseY - 40)
          ..cubicTo(cx + 8, baseY - 32, cx + 11, baseY - 26, cx + 13, baseY - 6)
          ..close();
    canvas.drawPath(torso, body);
    canvas.drawOval(
      Rect.fromCenter(center: Offset(cx, baseY - 42), width: 30, height: 11),
      shade,
    );
    canvas.drawCircle(Offset(cx, baseY - 58), 13, body);
    canvas.drawCircle(
      Offset(cx - 4, baseY - 63),
      4,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _JourneyPainter oldDelegate) =>
      oldDelegate.solved != solved ||
      oldDelegate.current != current ||
      oldDelegate.art != art;
}
