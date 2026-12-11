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
/// Difficulty bands (owner's order 2026-12-11): a page before the
/// journey where the player picks Easy, Medium or Hard on the
/// owner's wood, gold and diamond badges. The plaque on each badge
/// carries the Elo needed for its puzzles.
enum PuzzleBand {
  easy(0, 'badge_easy', 'easy', '< 1000', 'assets/journey'),
  medium(1000, 'badge_medium', 'medium', '> 1000', 'assets/journey_medium'),
  hard(1400, 'badge_hard', 'hard', '> 1400', 'assets/journey_hard');

  const PuzzleBand(
    this.minRating,
    this.badge,
    this.labelKey,
    this.elo,
    this.artDir,
  );

  /// First puzzle rating of the band; its 100 levels are the
  /// easiest 100 at or above it.
  final int minRating;
  final String badge;
  final String labelKey;
  final String elo;

  /// Each band has its own journey shape and art.
  final String artDir;
}

class PuzzleDifficultyPage extends StatelessWidget {
  const PuzzleDifficultyPage({super.key});

  @override
  Widget build(BuildContext context) {
    // Same language as the home page: near-black green ground,
    // surface cards, hairline borders, green accent.
    return Scaffold(
      backgroundColor: const Color(0xFF0C0F0E),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B19),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0xFF232B27)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        tr('menu'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                tr('puzzles'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 30,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                tr('puzzlesSub'),
                style: const TextStyle(color: Color(0xFF9DB3A8), fontSize: 15),
              ),
              const SizedBox(height: 28),
              const Spacer(),
              SizedBox(
                height: 360,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final band in PuzzleBand.values) ...[
                      Expanded(child: _BadgeChoice(band: band)),
                      if (band != PuzzleBand.hard) const SizedBox(width: 12),
                    ],
                  ],
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
      ),
    );
  }
}

class _BadgeChoice extends StatefulWidget {
  const _BadgeChoice({required this.band});

  final PuzzleBand band;

  @override
  State<_BadgeChoice> createState() => _BadgeChoiceState();
}

class _BadgeChoiceState extends State<_BadgeChoice> {
  bool _pressed = false;

  void _open() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PuzzleJourneyPage(band: widget.band),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The circle in the middle of the badge is the button: press
    // it and it sinks in, then the puzzles open.
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) {
        Future<void>.delayed(const Duration(milliseconds: 160), () {
          if (mounted) {
            setState(() => _pressed = false);
            _open();
          }
        });
      },
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedScale(
            scale: _pressed ? 0.96 : 1,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Image.asset(
                  'assets/journey/${widget.band.badge}.png',
                  width: 100,
                  filterQuality: FilterQuality.medium,
                ),
                Positioned(
                  top: 6,
                  child: SizedBox(
                    width: 54,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        widget.band.elo,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                          color: Colors.white,
                          fontFamily: 'Alphazet',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          shadows: [
                            Shadow(color: Colors.black54, blurRadius: 3),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PuzzleJourneyPage extends StatefulWidget {
  const PuzzleJourneyPage({
    super.key,
    this.band = PuzzleBand.easy,
    this.debugHopFrom,
  });

  final PuzzleBand band;

  /// Test hook: play the pawn hop from this level on open, so the
  /// animation can be recorded frame by frame.
  final int? debugHopFrom;

  @override
  State<PuzzleJourneyPage> createState() => _PuzzleJourneyPageState();
}

class _PuzzleJourneyPageState extends State<PuzzleJourneyPage>
    with SingleTickerProviderStateMixin {
  /// Pawn hop to the next level after a solve, chess.com style:
  /// the pawn leaps cube to cube and lands on the new level.
  late final AnimationController _hop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 950),
  );
  int? _hopFrom;

  List<Puzzle>? _levels;
  Set<String> _solved = {};
  Map<String, ui.Image> _art = {};

  /// Art decoded once per band, so re-entering a tour is instant.
  static final Map<PuzzleBand, Map<String, ui.Image>> _artCache = {};
  final ScrollController _scroll = ScrollController();
  bool _scrolledToCurrent = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _hop.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadArt() async {
    final cached = _artCache[widget.band];
    if (cached != null) {
      setState(() => _art = cached);
      return;
    }
    final names = [
      'knight_light',
      'knight_dark',
      'cube_wood',
      'cube_green',
      'pawn',
      'puzzle_piece',
      'plank',
      'arrow',
      'tree_light',
      'tree_dark',
      'twig',
      'wood_bg',
      'cube_current',
      if (widget.band != PuzzleBand.easy) ...['coins', 'gem', 'scepter_blue'],
    ];
    // Decode each sprite near its display size (2x for sharpness)
    // so the map holds little texture memory on a low-end phone.
    const targetWidths = {
      'knight_light': 220,
      'knight_dark': 240,
      'cube_wood': 160,
      'cube_green': 160,
      'cube_current': 160,
      'pawn': 140,
      'puzzle_piece': 420,
      'plank': 400,
      'arrow': 160,
      'tree_light': 520,
      'tree_dark': 520,
      'twig': 160,
      'wood_bg': 720,
      'coins': 200,
      'gem': 120,
      'scepter_blue': 500,
    };
    final art = <String, ui.Image>{};
    for (final name in names) {
      final data = await rootBundle.load(
        '${widget.band.artDir}/$name.${name == 'wood_bg' ? 'jpg' : 'png'}',
      );
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: targetWidths[name],
      );
      art[name] = (await codec.getNextFrame()).image;
    }
    _artCache[widget.band] = art;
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
      _levels =
          levels
              .where((p) => p.rating >= widget.band.minRating)
              .take(100)
              .toList();
      _solved = solved;
    });
    _scrollToCurrent();
    final hopFrom = widget.debugHopFrom;
    if (hopFrom != null) {
      _hopFrom = hopFrom;
      Future<void>.delayed(const Duration(milliseconds: 1200), () {
        if (mounted) {
          _hop.forward(from: 0);
        }
      });
    }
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
    final before = _current;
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
      // The pawn hops to the next puzzle, then the page climbs.
      if (_current > before) {
        _hopFrom = before;
        // The pawn hops over every puzzle solved in this sitting;
        // past four hops the animation speeds up so a long run
        // does not drag.
        final hops = _current - before;
        _hop.duration = Duration(
          milliseconds:
              hops <= 4
                  ? 950 * hops
                  : (950 * 4 + (hops - 4) * 180).clamp(0, 6000),
        );
        _hop.forward(from: 0);
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) {
          return;
        }
        final width = MediaQuery.sizeOf(context).width;
        final nodeY = JourneyGeometry.nodeCenter(_current, width).dy;
        final target = nodeY - _scroll.position.viewportDimension * 0.35;
        _scroll.animateTo(
          target.clamp(0.0, _scroll.position.maxScrollExtent),
          duration: const Duration(milliseconds: 700),
          curve: Curves.easeOutCubic,
        );
      });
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
                  // Light, smooth climb: bouncing physics and a
                  // cache band so flings never wait on layout.
                  physics: const BouncingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  child: SizedBox(
                    width: width,
                    height: JourneyGeometry.contentHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: RepaintBoundary(
                            child: AnimatedBuilder(
                              animation: _hop,
                              builder:
                                  (context, _) => CustomPaint(
                                    painter: _JourneyPainter(
                                      levels: levels,
                                      solved: _solved,
                                      current: _current,
                                      art: _art,
                                      band: widget.band,
                                      hopFrom:
                                          _hop.isAnimating ? _hopFrom : null,
                                      hopT:
                                          _hop.isAnimating ? _hop.value : null,
                                    ),
                                  ),
                            ),
                          ),
                        ),
                        for (var i = 0; i < levels.length; i++)
                          _nodeTapTarget(i, width),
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
      left: center.dx - 38,
      top: JourneyGeometry.contentHeight - center.dy - 46,
      width: 76,
      height: 84,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _openLevel(index),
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
                    style: TextStyle(color: Colors.white, fontSize: 15),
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
                  style: TextStyle(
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
                  style: TextStyle(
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
  static const double stepY = 34;
  static const double bottomPad = 175;
  static const double topPad = 150;
  static const int count = 100;

  static double get contentHeight => bottomPad + (count - 1) * stepY + topPad;

  static Offset nodeCenter(int index, double width) {
    // Measured pixel by pixel on the reference discs: a triangular
    // wave, dx 40 and dy 34 per level, level 5 at the left turn,
    // level 10 at the right, level 1 down-right of level 3.
    final p = (index - 4) % 10;
    final tri = p <= 5 ? -1 + 0.4 * p : 1 - 0.4 * (p - 5);
    final x = width * 0.497 + tri * width * 0.278;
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
    required this.band,
    this.hopFrom,
    this.hopT,
  });

  final List<Puzzle> levels;
  final Set<String> solved;
  final int current;

  /// Level the pawn is hopping from, and hop progress 0..1;
  /// both null when the pawn stands on the current cube.
  final int? hopFrom;
  final double? hopT;

  /// The owner's segment cutouts (knights, cubes, pawn, check),
  /// background-removed. No code-drawn scenery: the owner removed
  /// it all and will send a bitmap print (2026-12-11).
  final Map<String, ui.Image> art;
  final PuzzleBand band;
  bool get _medium => band != PuzzleBand.easy;

  // Canvas y grows downward; geometry y grows upward from the bottom.
  double _cy(double yFromBottom, Size size) => size.height - yFromBottom;

  /// Visible band of the map, so scrolling 100 levels only paints
  /// what is on screen (plus a margin for tall sprites).
  Rect _visible = Rect.largest;

  bool _onScreen(Offset center) => _visible.contains(center);

  @override
  void paint(Canvas canvas, Size size) {
    _visible = canvas.getLocalClipBounds().inflate(240);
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
    final bg = art['wood_bg'];
    if (bg == null) {
      return;
    }
    // Tile the owner's wood texture up the whole map, mirrored
    // every other tile so the seams disappear.
    final tileHeight = size.width * bg.height / bg.width;
    var flip = false;
    for (var y = size.height; y > -tileHeight; y -= tileHeight) {
      if (y < _visible.top - tileHeight || y - tileHeight > _visible.bottom) {
        flip = !flip;
        continue;
      }
      canvas.save();
      if (flip) {
        canvas.translate(0, 2 * y - tileHeight);
        canvas.scale(1, -1);
      }
      canvas.drawImageRect(
        bg,
        Rect.fromLTWH(0, 0, bg.width.toDouble(), bg.height.toDouble()),
        Rect.fromLTWH(0, y - tileHeight, size.width, tileHeight),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
      flip = !flip;
    }
  }

  void _sprite(
    Canvas canvas,
    String name,
    Offset center, {
    required double width,
    double rotation = 0,
    bool flip = false,
    double opacity = 1,
  }) {
    final image = art[name];
    if (image == null || !_onScreen(center)) {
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
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, opacity),
    );
    canvas.restore();
  }

  void _decor(Canvas canvas, Size size) {
    if (_medium) {
      _decorMedium(canvas, size);
      return;
    }
    // Bare trees along both edges, alternating light and dark.
    for (var i = 0; i < 10; i++) {
      final node = JourneyGeometry.nodeCenter(
        8 + (i ~/ 2) * 20 + (i.isOdd ? 5 : 0),
        size.width,
      );
      final left = i.isEven;
      _sprite(
        canvas,
        left ? 'tree_light' : 'tree_dark',
        Offset(left ? 8 : size.width - 8, _cy(node.dy, size) - 60),
        width: left ? 205 : 245,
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
    // Giant knight statues: dark on the right by the first
    // levels, light on the left above it, repeating up the path
    // as in the reference.
    for (var i = 0; i < 10; i++) {
      final level = 3 + (i ~/ 2) * 20 + (i.isOdd ? 5 : 0);
      final node = JourneyGeometry.nodeCenter(level, size.width);
      final left = i.isOdd;
      _sprite(
        canvas,
        left ? 'knight_light' : 'knight_dark',
        Offset(
          left ? size.width * 0.24 : size.width * 0.82,
          _cy(node.dy, size) - 38,
        ),
        width: left ? 80 : 92,
      );
    }
    // Start props: puzzle piece and plank, arrow sign mid-path.
    _sprite(
      canvas,
      'puzzle_piece',
      Offset(size.width * 0.13, _cy(52, size)),
      width: 175,
    );
    _sprite(
      canvas,
      'plank',
      Offset(size.width * 0.87, _cy(38, size)),
      width: 160,
      rotation: -0.32,
    );
    for (var i = 0; i < 4; i++) {
      final node = JourneyGeometry.nodeCenter(9 + i * 26, size.width);
      _sprite(
        canvas,
        'arrow',
        Offset(size.width / 2, _cy(node.dy, size)),
        width: 62,
        rotation: i.isEven ? 0 : 3.14,
      );
    }
  }

  /// Medium (Champion) decor, composed from the owner's
  /// reference: gold puzzle and trophy at the start, crowns
  /// flanking the path, scepters and orbs, coins and a gem,
  /// repeating every twenty levels up the map.
  void _decorMedium(Canvas canvas, Size size) {
    for (var block = 0; block < 5; block++) {
      final base = block * 20;
      double yAt(int level, double dy) {
        final node = JourneyGeometry.nodeCenter(base + level, size.width);
        return _cy(node.dy, size) + dy;
      }

      _sprite(
        canvas,
        'puzzle_piece',
        Offset(size.width * 0.10, yAt(0, 66)),
        width: 190,
      );
      _sprite(
        canvas,
        'tree_dark',
        Offset(size.width * 0.80, yAt(3, -6)),
        width: band == PuzzleBand.hard ? 104 : 118,
      );
      _sprite(
        canvas,
        'knight_light',
        Offset(size.width * 0.17, yAt(9, 0)),
        width: band == PuzzleBand.hard ? 150 : 132,
      );
      _sprite(
        canvas,
        'knight_dark',
        Offset(size.width * 0.80, yAt(15, 0)),
        width: band == PuzzleBand.hard ? 128 : 138,
      );
      _sprite(
        canvas,
        'tree_light',
        Offset(size.width * 0.30, yAt(17, -8)),
        width: band == PuzzleBand.hard ? 92 : 210,
        rotation: 0.0,
      );
      _sprite(
        canvas,
        'arrow',
        Offset(size.width * 0.15, yAt(18, -34)),
        width: 66,
      );
      _sprite(
        canvas,
        'plank',
        Offset(size.width * 0.88, yAt(0, 58)),
        width: 92,
      );
      _sprite(
        canvas,
        'coins',
        Offset(size.width * 0.12, yAt(7, 26)),
        width: 52,
      );
      _sprite(canvas, 'gem', Offset(size.width * 0.27, yAt(7, 18)), width: 30);
      _sprite(
        canvas,
        'twig',
        Offset(size.width * 0.44, yAt(10, 30)),
        width: 30,
      );
      _sprite(
        canvas,
        'coins',
        Offset(size.width * 0.88, yAt(12, 42)),
        width: 46,
      );
      _sprite(
        canvas,
        'scepter_blue',
        Offset(size.width * 0.72, yAt(0, 118)),
        width: band == PuzzleBand.hard ? 150 : 190,
        rotation: band == PuzzleBand.hard ? 0 : 0.5,
      );
    }
  }

  void _cube(Canvas canvas, Size size, int index) {
    final node = JourneyGeometry.nodeCenter(index, size.width);
    final cx = node.dx;
    final topY = _cy(node.dy, size);
    if (!_onScreen(Offset(cx, topY))) {
      return;
    }
    final done = solved.contains(levels[index].id);
    // The cube the pawn just left turns green while it hops,
    // not before: it starts as its normal square and transforms.
    final segments = hopFrom == null ? 1 : (current - hopFrom!).clamp(1, 100);
    final seg =
        hopT == null ? 0 : (hopT! * segments).floor().clamp(0, segments - 1);
    final transforming =
        hopFrom != null && hopT != null && index == hopFrom! + seg;
    // The path alternates one normal cube, one white-topped
    // cube, as in the reference; completed levels are green.
    final notYetReached =
        hopFrom != null && hopT != null && index > hopFrom! + seg;
    final image =
        art[done && !transforming && !notYetReached
            ? 'cube_green'
            : index.isOdd
            ? 'cube_current'
            : 'cube_wood'];
    if (image == null) {
      return;
    }
    final width = _medium ? 56.0 : 64.0;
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
    if (transforming) {
      final green = art['cube_green'];
      if (green != null) {
        final localT = (hopT! * segments - seg).clamp(0.0, 1.0);
        final t = ((localT - 0.25) / 0.5).clamp(0.0, 1.0);
        final eased = t * t * (3 - 2 * t);
        final pop = 1 + 0.09 * (1 - (2 * eased - 1) * (2 * eased - 1));
        final gw = width * pop;
        final gh = gw * green.height / green.width;
        canvas.drawImageRect(
          green,
          Rect.fromLTWH(0, 0, green.width.toDouble(), green.height.toDouble()),
          Rect.fromLTWH(cx - gw / 2, topY - gh * 0.30, gw, gh),
          Paint()
            ..filterQuality = FilterQuality.medium
            ..color = Colors.white.withValues(alpha: eased),
        );
      }
    }
    if (!done && index != current) {
      // 2.5D number: the disc and digits lie flattened on the
      // isometric top face, as in the reference.
      canvas.save();
      canvas.translate(cx, topY - 3);
      canvas.scale(1, 0.96);
      // On the dark-topped square the disc is white with a black
      // number; on the cream square, black disc, white number.
      final darkTop = _medium ? false : index.isEven;
      canvas.drawCircle(
        Offset.zero,
        13,
        Paint()..color = darkTop ? Colors.white : const Color(0xFF191919),
      );
      final text = TextPainter(
        text: TextSpan(
          text: '${index + 1}',
          style: TextStyle(
            color: darkTop ? const Color(0xFF191919) : Colors.white,
            // Three digits shrink so 100 stays inside its disc.
            fontSize: index + 1 >= 100 ? 11.5 : 15,
            fontWeight: FontWeight.w800,
            fontFamily: 'Alphazet',
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
      canvas.restore();
    }
  }

  void _pawnMarker(Canvas canvas, Size size) {
    final pawn = art['pawn'];
    if (pawn == null) {
      return;
    }
    final target = JourneyGeometry.nodeCenter(current, size.width);
    var ground = target;
    var lift = 0.0;
    var squashX = 1.0;
    var squashY = 1.0;
    final from = hopFrom;
    final hopProgress = hopT;
    if (from != null && hopProgress != null) {
      // One hop per solved level: split the progress into
      // segments, each with its own crouch, flight and landing.
      final segments = (current - from).clamp(1, 100);
      final seg = (hopProgress * segments).floor().clamp(0, segments - 1);
      final t = (hopProgress * segments - seg).clamp(0.0, 1.0);
      // Physics hop: crouch, launch, gravity arc, land with a
      // squash and settle, like a real piece hopping squares.
      final a = JourneyGeometry.nodeCenter(from + seg, size.width);
      final target = JourneyGeometry.nodeCenter(from + seg + 1, size.width);
      if (t < 0.16) {
        // Anticipation crouch on the solved cube.
        final k = t / 0.16;
        ground = a;
        squashY = 1 - 0.18 * k;
        squashX = 1 + 0.10 * k;
      } else if (t < 0.84) {
        // Flight: horizontal ease, vertical gravity parabola.
        final k = (t - 0.16) / 0.68;
        final eased = k * k * (3 - 2 * k);
        ground = Offset.lerp(a, target, eased)!;
        lift = 58 * 4 * k * (1 - k);
        final stretch = 1 + 0.10 * (1 - (2 * k - 1).abs());
        squashY = stretch;
        squashX = 2 - stretch;
      } else {
        // Landing squash and settle on the next cube.
        final k = (t - 0.84) / 0.16;
        final bounce = (1 - k) * (1 - k);
        ground = target;
        squashY = 1 - 0.20 * bounce;
        squashX = 1 + 0.12 * bounce;
      }
    }
    final cx = ground.dx;
    final groundY = _cy(ground.dy, size) + 6;
    // Contact shadow: tight and dark on the cube, smaller and
    // fainter the higher the pawn flies.
    final shadowScale = (1 - lift / 130).clamp(0.45, 1.0);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, groundY + 2),
        width: 46 * shadowScale,
        height: 13 * shadowScale,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.38 * shadowScale),
    );
    final height = _medium ? 58.0 : 70.0;
    final width = height * pawn.width / pawn.height;
    final w = width * squashX;
    final h = height * squashY;
    canvas.drawImageRect(
      pawn,
      Rect.fromLTWH(0, 0, pawn.width.toDouble(), pawn.height.toDouble()),
      Rect.fromLTWH(cx - w / 2, groundY - lift - h + 6, w, h),
      Paint()..filterQuality = FilterQuality.medium,
    );
  }

  @override
  bool shouldRepaint(covariant _JourneyPainter oldDelegate) =>
      oldDelegate.solved != solved ||
      oldDelegate.current != current ||
      oldDelegate.art != art ||
      oldDelegate.hopFrom != hopFrom ||
      oldDelegate.hopT != hopT;
}
