import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'offline_cache.dart';

/// Ken Motion — bibliyotèk animasyon natif 60fps pou Ken Messenger.
///
/// Règ dirab:
/// - Zewo package, zewo `BackdropFilter` (lou sou arm32) : sèlman
///   `AnimationController`, `CustomPainter` lejè (< 30 particules),
///   `Transform`/`Opacity` (GPU, pa gen relayout), `RepaintBoundary`.
/// - Koub ofisyèl : [kenCurve] = easeOutCubic, [kenCurveBack] =
///   easeOutBack (rebond dous).
/// - Chak widget respekte `MediaQuery.disableAnimations` : si li vre,
///   okenn animasyon repetitif, tranzisyon yo vin enstantane, eta final
///   la parèt touswit (aksesibilite + telefòn fèb).
/// - Chak controller dispose nan `dispose()` — okenn ticker ki rete.
///
/// Widget yo : ScratchReveal, BreathingLetter, PhotoPin,
/// PromiseCardCheck, CalmRead, ChronologyGlow, MoodGlow,
/// LiveChecklist, AudioSecondBounce, Ambiance24h, AuraRing,
/// BirthdaySparkle, BioFadeSlide, KenThemeTransition.

/// Koub prensipal Ken Motion (dous, rapid nan kòmansman).
const Curve kenCurve = Curves.easeOutCubic;

/// Koub rebond Ken Motion (ti depasman elastik nan fen an).
const Curve kenCurveBack = Curves.easeOutBack;

/// Maksimòm particules nan nenpòt CustomPainter Ken Motion (< 30,
/// pou arm32 rete 60fps).
const int kenMaxParticles = 28;

/// Sere yon kantite particules mande nan limit [kenMaxParticles].
int kenParticleCount(int requested) {
  if (requested < 1) return 1;
  if (requested > kenMaxParticles) return kenMaxParticles;
  return requested;
}

/// True si itilizatè a / sistèm lan mande pa gen animasyon.
bool kenAnimationsDisabled(BuildContext context) {
  return MediaQuery.maybeOf(context)?.disableAnimations ?? false;
}

double _fract(double v) => v - v.floorToDouble();

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

// ---------------------------------------------------------------------------
// MoodGlow — atitid / koulè halo
// ---------------------------------------------------------------------------

/// Atitid pou [MoodGlow] : Or (lò), Rose (wòz), Bleu (ble).
enum KenMood { or, rose, bleu }

/// Koulè halo chak atitid.
Color kenMoodColor(KenMood mood) {
  switch (mood) {
    case KenMood.or:
      return const Color(0xFFF5B841);
    case KenMood.rose:
      return const Color(0xFFF472B6);
    case KenMood.bleu:
      return const Color(0xFF60A5FA);
  }
}

// ---------------------------------------------------------------------------
// Ambiance24h — kalite anbyans
// ---------------------------------------------------------------------------

/// Anbyans [Ambiance24h] : lapli, zetwal, konfeti.
enum KenAmbiance { pluie, etoiles, confettis }

// ---------------------------------------------------------------------------
// KenThemeTransition — mòd tèm
// ---------------------------------------------------------------------------

/// Mòd tèm Ken Messenger : Prè, Konfò Je, OLED, Orè (dore).
enum KenThemeMode { pre, konfoJe, oled, ore }

/// Palèt yon mòd tèm.
class KenThemePalette {
  const KenThemePalette({
    required this.background,
    required this.surface,
    required this.foreground,
    required this.accent,
  });

  final Color background;
  final Color surface;
  final Color foreground;
  final Color accent;
}

/// Palèt ofisyèl chak [KenThemeMode].
KenThemePalette kenThemePalette(KenThemeMode mode) {
  switch (mode) {
    case KenThemeMode.pre:
      // Mòd Prè : nwa-ble dous, konfòtab lannwit.
      return const KenThemePalette(
        background: Color(0xFF12161C),
        surface: Color(0xFF1C232E),
        foreground: Color(0xFFF2F5F9),
        accent: Color(0xFF4DA3FF),
      );
    case KenThemeMode.konfoJe:
      // Konfò Je : papye cho, limyè ble redui.
      return const KenThemePalette(
        background: Color(0xFFFBF3E4),
        surface: Color(0xFFFFF9EE),
        foreground: Color(0xFF3B2F1E),
        accent: Color(0xFFC98A2D),
      );
    case KenThemeMode.oled:
      // OLED : nwa pi, ekonomi batri sou ekran AMOLED.
      return const KenThemePalette(
        background: Color(0xFF000000),
        surface: Color(0xFF0A0A0A),
        foreground: Color(0xFFFFFFFF),
        accent: Color(0xFF4DA3FF),
      );
    case KenThemeMode.ore:
      // Orè : nwa dore, aksan lò.
      return const KenThemePalette(
        background: Color(0xFF141003),
        surface: Color(0xFF221A05),
        foreground: Color(0xFFFFF3D6),
        accent: Color(0xFFF5B841),
      );
  }
}

// ---------------------------------------------------------------------------
// ScratchReveal — « Gratter pou wè »
// ---------------------------------------------------------------------------

/// Make selil griyaj [grid]×[grid] ki nan reyon [brushRadius] otou
/// [point] (kòdone lokal nan yon sifas [size]). Sèvi pou estime
/// pousantaj grate a san kalkil lou : chak nouvo pwen make sèlman
/// selil ki pre l yo.
void kenMarkScratchCells(
  Set<int> cells,
  Offset point,
  Size size,
  double brushRadius,
  int grid,
) {
  if (size.width <= 0 || size.height <= 0 || grid <= 0) return;
  final cellW = size.width / grid;
  final cellH = size.height / grid;
  final minGx = math.max(0, ((point.dx - brushRadius) / cellW).floor());
  final maxGx = math.min(grid - 1, ((point.dx + brushRadius) / cellW).floor());
  final minGy = math.max(0, ((point.dy - brushRadius) / cellH).floor());
  final maxGy = math.min(grid - 1, ((point.dy + brushRadius) / cellH).floor());
  for (var gy = minGy; gy <= maxGy; gy++) {
    for (var gx = minGx; gx <= maxGx; gx++) {
      final center = Offset((gx + 0.5) * cellW, (gy + 0.5) * cellH);
      if ((center - point).distance <= brushRadius) {
        cells.add(gy * grid + gx);
      }
    }
  }
}

/// Pousantaj sifas grate a (0..1) apati selil make yo.
double kenScratchCoverage(Set<int> cells, int grid) {
  if (grid <= 0) return 0;
  return cells.length / (grid * grid);
}

/// Pèsistans revelasyon Gratter a (pwen 13b): id mesaj revele
/// yo nan OfflineCache (kle `scratch_revealed`, mare ak kont
/// lan, plafon 500 dènye yo), chaje an memwa pou voile la pa
/// janm flache apre defile/soti/re-antre/relouvri. Limit onèt:
/// lokal sèlman — nouvo telefòn = grate ankò.
class ScratchRevealStore {
  ScratchRevealStore._();
  static final ScratchRevealStore instance = ScratchRevealStore._();

  static const int maxRevealed = 500;
  final Map<String, List<String>> _byOwner = {};
  final Set<String> _loadedOwners = {};

  bool isRevealed(String? ownerId, String? messageId) {
    if (ownerId == null || messageId == null) return false;
    return _byOwner[ownerId]?.contains(messageId) ?? false;
  }

  Future<void> load(String? ownerId) async {
    if (ownerId == null || ownerId.isEmpty) return;
    if (_loadedOwners.contains(ownerId)) return;
    _loadedOwners.add(ownerId);
    try {
      final data = await OfflineCache.instance.load(ownerId);
      final raw = data?['scratch_revealed'];
      if (raw is List) {
        _byOwner[ownerId] = [
          for (final e in raw) e.toString(),
        ];
      }
    } catch (_) {}
  }

  Future<void> markRevealed(String? ownerId, String? messageId) async {
    if (ownerId == null || ownerId.isEmpty || messageId == null) return;
    await load(ownerId);
    final list = _byOwner.putIfAbsent(ownerId, () => []);
    if (list.contains(messageId)) return;
    list.add(messageId);
    while (list.length > maxRevealed) {
      list.removeAt(0);
    }
    try {
      await OfflineCache.instance
          .saveMerged(ownerId, {'scratch_revealed': List.of(list)});
    } catch (_) {}
  }

  /// Pou tès yo sèlman.
  void resetForTest() {
    _byOwner.clear();
    _loadedOwners.clear();
  }
}

/// « Gratter pou wè » : yon voile dore shimmer kouvri [child] la,
/// itilizatè a grate l ak dwèt li (gomme `BlendMode.clear`).
/// Lè ~70% sifas la grate, voile la fonn, telefòn lan vibre
/// (`HapticFeedback.mediumImpact`) epi [onRevealed] rele yon sèl fwa.
///
/// Si animasyon yo dezaktive, yon senp tape revele kontni an
/// enstantaneman (aksesibilite), grate a mache toujou.
class ScratchReveal extends StatefulWidget {
  const ScratchReveal({
    super.key,
    required this.child,
    this.onRevealed,
    this.threshold = 0.70,
    this.brushRadius = 30,
    this.grid = 10,
    this.veilColors = const [
      Color(0xFFC9A227),
      Color(0xFFF6E27A),
      Color(0xFFC9A227),
    ],
    this.hint = 'Gratter pou wè',
    this.hintColor = const Color(0xFF4A3800),
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
    this.initialRevealed = false,
    this.messageId,
    this.ownerId,
  });

  /// Kontni kache anba voile la (defini gwosè widget la).
  final Widget child;

  /// Rele yon sèl fwa lè voile la fin revele.
  final VoidCallback? onRevealed;

  /// Pousantaj grate ki deklanche revelasyon an (defò 70%).
  final double threshold;

  /// Reyon gomme a an pixel lojik.
  final double brushRadius;

  /// Rezolisyon griyaj estimasyon an (grid×grid selil).
  final int grid;

  /// Koulè degrade voile shimmer la (baz, limyè, baz).
  final List<Color> veilColors;

  /// Tèks endis sou voile la.
  final String hint;

  final Color hintColor;
  final BorderRadius borderRadius;

  /// Deja revele (pa egzanp pwòp kat moun ki voye a): voile la
  /// pa janm parèt.
  final bool initialRevealed;

  /// Pèsistans (pwen 13b): si toude la, revelasyon an sove nan
  /// OfflineCache mare ak kont lan epi li rete revele.
  final String? messageId;
  final String? ownerId;

  @override
  State<ScratchReveal> createState() => _ScratchRevealState();
}

class _ScratchRevealState extends State<ScratchReveal>
    with TickerProviderStateMixin {
  final List<Offset> _points = <Offset>[];
  final Set<int> _cells = <int>{};
  bool _revealed = false;
  bool _veilGone = false;

  late final AnimationController _shimmer;
  late final AnimationController _fade;

  @override
  void initState() {
    super.initState();
    if (widget.initialRevealed ||
        ScratchRevealStore.instance
            .isRevealed(widget.ownerId, widget.messageId)) {
      _revealed = true;
      _veilGone = true;
    } else if (widget.ownerId != null && widget.messageId != null) {
      // Kach la poko chaje an memwa: chaje l, si kat la te deja
      // revele voile la disparèt san animasyon (pa grate ankò).
      ScratchRevealStore.instance.load(widget.ownerId).then((_) {
        if (!mounted || _revealed) return;
        if (ScratchRevealStore.instance
            .isRevealed(widget.ownerId, widget.messageId)) {
          setState(() {
            _revealed = true;
            _veilGone = true;
          });
          _shimmer.stop();
        }
      });
    }
    _shimmer = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed && mounted) {
          setState(() => _veilGone = true);
        }
      });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context) || _revealed) {
      _shimmer.stop();
    } else if (!_shimmer.isAnimating) {
      _shimmer.repeat();
    }
  }

  @override
  void dispose() {
    _shimmer.dispose();
    _fade.dispose();
    super.dispose();
  }

  void _addPoint(Offset point, Size size) {
    if (_revealed) return;
    // Entèpole segman an pou yon glise rapid konte tout chemen an.
    final last = _points.isEmpty ? point : _points.last;
    final dist = (point - last).distance;
    final steps = math.max(1, (dist / (widget.brushRadius / 2)).ceil());
    for (var i = 1; i <= steps; i++) {
      final p = Offset.lerp(last, point, i / steps)!;
      kenMarkScratchCells(_cells, p, size, widget.brushRadius, widget.grid);
    }
    if (_points.isEmpty || dist > 3) {
      _points.add(point);
      // Plafon wo san retire kou vizib yo (pwen 13b): ansyen
      // plafon 600/200 la te re-kouvri zòn deja grate yo.
      // Pwen yo ajoute sèlman chak >3px, 2000 rete lejè arm32.
      if (_points.length > 2000) _points.removeRange(0, 500);
    }
    setState(() {});
    if (kenScratchCoverage(_cells, widget.grid) >= widget.threshold) {
      _reveal();
    }
  }

  void _reveal() {
    if (_revealed) return;
    _revealed = true;
    _shimmer.stop();
    HapticFeedback.mediumImpact();
    ScratchRevealStore.instance
        .markRevealed(widget.ownerId, widget.messageId);
    widget.onRevealed?.call();
    if (kenAnimationsDisabled(context)) {
      setState(() => _veilGone = true);
    } else {
      _fade.forward();
    }
  }

  void _onPan(DragUpdateDetails details) {
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    _addPoint(details.localPosition, box.size);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: Stack(
        children: [
          widget.child,
          if (!_veilGone)
            Positioned.fill(
              child: IgnorePointer(
                ignoring: _revealed,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: disabled ? _reveal : null,
                  onPanStart: (d) {
                    final box = context.findRenderObject() as RenderBox?;
                    if (box != null && box.hasSize) {
                      _addPoint(d.localPosition, box.size);
                    }
                  },
                  onPanUpdate: _onPan,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_shimmer, _fade]),
                    builder: (context, _) {
                      final opacity = 1 - kenCurve.transform(_fade.value);
                      return Opacity(
                        opacity: opacity.clamp(0.0, 1.0),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            RepaintBoundary(
                              child: CustomPaint(
                                painter: _ScratchVeilPainter(
                                  points: _points,
                                  pointCount: _points.length,
                                  brushRadius: widget.brushRadius,
                                  shimmer: disabled ? 0.35 : _shimmer.value,
                                  colors: widget.veilColors,
                                ),
                              ),
                            ),
                            Center(
                              child: IgnorePointer(
                                child: Text(
                                  widget.hint,
                                  style: TextStyle(
                                    color: widget.hintColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScratchVeilPainter extends CustomPainter {
  const _ScratchVeilPainter({
    required this.points,
    required this.pointCount,
    required this.brushRadius,
    required this.shimmer,
    required this.colors,
  });

  final List<Offset> points;
  final int pointCount;
  final double brushRadius;
  final double shimmer;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    // saveLayer : BlendMode.clear pèse sèlman voile la, pa kontni anba a.
    canvas.saveLayer(rect, Paint());
    final gradient = LinearGradient(
      begin: Alignment(-1.5 + 3 * shimmer, -0.6),
      end: Alignment(-0.5 + 3 * shimmer, 0.6),
      colors: colors,
    );
    canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
    if (points.isNotEmpty) {
      final eraser = Paint()
        ..blendMode = BlendMode.clear
        ..style = PaintingStyle.stroke
        ..strokeWidth = brushRadius * 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final p in points.skip(1)) {
        path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(path, eraser);
      // Yon sèl pwen (tape) : sèk gomme a.
      canvas.drawCircle(
        points.first,
        brushRadius,
        Paint()..blendMode = BlendMode.clear,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScratchVeilPainter old) {
    return old.shimmer != shimmer ||
        old.pointCount != pointCount ||
        old.brushRadius != brushRadius ||
        old.colors != colors;
  }
}

// ---------------------------------------------------------------------------
// BreathingLetter — anvlòp 3D k ap respire
// ---------------------------------------------------------------------------

/// Anvlòp k ap respire dousman (echèl 1 → 1.025) ; lè w tape l,
/// rabè a louvri an 3D (wotasyon X ak pèspektiv, 450ms easeOutBack),
/// lèt la ([child]) parèt epi yon ti eksplozyon particules
/// (CustomPainter, < 30) soti nan sant lan. Tape ankò pou fèmen l.
class BreathingLetter extends StatefulWidget {
  const BreathingLetter({
    super.key,
    required this.child,
    this.onOpened,
    this.initiallyOpen = false,
    this.width = 280,
    this.height = 180,
    this.envelopeColor = const Color(0xFF2563EB),
    this.particleCount = 24,
  });

  /// Kontni lèt la, vizib lè anvlòp la louvri.
  final Widget child;

  /// Rele lè anvlòp la fin louvri (tape).
  final VoidCallback? onOpened;

  final bool initiallyOpen;
  final double width;
  final double height;
  final Color envelopeColor;

  /// Kantite particules eksplozyon an (sere anba 30).
  final int particleCount;

  @override
  State<BreathingLetter> createState() => _BreathingLetterState();
}

class _BreathingLetterState extends State<BreathingLetter>
    with TickerProviderStateMixin {
  late bool _open;
  late final AnimationController _flip;
  late final AnimationController _breath;
  late final AnimationController _burst;

  @override
  void initState() {
    super.initState();
    _open = widget.initiallyOpen;
    _flip = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
      value: _open ? 1 : 0,
    );
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
    _burst = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _breath.stop();
      _flip.value = _open ? 1 : 0;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _flip.dispose();
    _breath.dispose();
    _burst.dispose();
    super.dispose();
  }

  void _toggle() {
    final disabled = kenAnimationsDisabled(context);
    setState(() => _open = !_open);
    if (disabled) {
      _flip.value = _open ? 1 : 0;
      _burst.value = 0;
    } else if (_open) {
      _flip.forward();
      _burst.forward(from: 0);
    } else {
      _flip.reverse();
    }
    if (_open) widget.onOpened?.call();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    final flapColor = Color.lerp(widget.envelopeColor, Colors.black, 0.18)!;
    return GestureDetector(
      onTap: _toggle,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: AnimatedBuilder(
          animation: Listenable.merge([_flip, _breath, _burst]),
          builder: (context, _) {
            final flipT = kenCurveBack.transform(_clamp01(_flip.value));
            final breathScale = disabled
                ? 1.0
                : 1 + 0.025 * _breath.value * (1 - _clamp01(_flip.value));
            return Transform.scale(
              scale: breathScale,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Kò anvlòp la.
                  Positioned.fill(
                    child: Container(
                      decoration: BoxDecoration(
                        color: widget.envelopeColor,
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                  ),
                  // Lèt la monte epi parèt pandan rabè a louvri.
                  Positioned.fill(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Opacity(
                        opacity: _clamp01(_flip.value),
                        child: Transform.translate(
                          offset: Offset(0, 24 * (1 - _clamp01(_flip.value))),
                          child: Center(child: widget.child),
                        ),
                      ),
                    ),
                  ),
                  // Rabè 3D a : wotasyon X otou bò anlè a.
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: widget.height * 0.48,
                    child: Transform(
                      alignment: Alignment.topCenter,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.001)
                        ..rotateX(-2.35 * flipT),
                      child: CustomPaint(
                        painter: _EnvelopeFlapPainter(color: flapColor),
                      ),
                    ),
                  ),
                  // So kè a lè anvlòp la fèmen.
                  if (_flip.value < 0.5)
                    Center(
                      child: Opacity(
                        opacity: 1 - _clamp01(_flip.value * 2),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.favorite,
                            color: widget.envelopeColor,
                            size: 24,
                          ),
                        ),
                      ),
                    ),
                  // Particules eksplozyon an.
                  if (!disabled && _burst.value > 0 && _burst.value < 1)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _BurstPainter(
                              progress: _burst.value,
                              count: kenParticleCount(widget.particleCount),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _EnvelopeFlapPainter extends CustomPainter {
  const _EnvelopeFlapPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_EnvelopeFlapPainter old) => old.color != color;
}

/// Ti eksplozyon particules depi sant lan (detèminist, san Random
/// chak frame : pozisyon yo soti nan fòmil dore a).
class _BurstPainter extends CustomPainter {
  const _BurstPainter({required this.progress, required this.count});

  final double progress;
  final int count;

  static const List<Color> _colors = [
    Color(0xFFF5B841),
    Color(0xFFF472B6),
    Color(0xFF60A5FA),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = Offset(size.width / 2, size.height / 2);
    final maxRadius = math.min(size.width, size.height) * 0.62;
    final eased = kenCurve.transform(progress);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final angle = i * 2.39996; // ang dore : distribisyon regilye
      final dist = (0.35 + 0.65 * _fract(i * 0.37)) * maxRadius * eased;
      final pos = center +
          Offset(math.cos(angle) * dist, math.sin(angle) * dist) +
          Offset(0, -18 * progress);
      paint.color = _colors[i % _colors.length]
          .withValues(alpha: (1 - progress).clamp(0.0, 1.0));
      canvas.drawCircle(pos, 2 + 2 * _fract(i * 0.53), paint);
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) {
    return old.progress != progress || old.count != count;
  }
}

// ---------------------------------------------------------------------------
// PhotoPin — epeng foto ak radar
// ---------------------------------------------------------------------------

/// Epeng sou yon foto : anneau radar k ap pulse (2 vag ki agrandi
/// epi fonn), epi yon bulle ([child]) ki parèt anlè epeng lan ak
/// `AnimatedScale` easeOutBack lè w tape epeng lan. Bulle a depase
/// kad epeng lan (Stack clip none) — mete l nan yon Stack sou foto a.
class PhotoPin extends StatefulWidget {
  const PhotoPin({
    super.key,
    required this.child,
    this.color = const Color(0xFF2563EB),
    this.bubbleColor = Colors.white,
    this.size = 44,
    this.initiallyExpanded = false,
    this.onToggled,
  });

  /// Kontni bulle a (foto, tèks, elatriye).
  final Widget child;

  final Color color;
  final Color bubbleColor;

  /// Dyamèt epeng lan.
  final double size;

  final bool initiallyExpanded;

  /// Rele ak nouvo eta a lè w tape epeng lan.
  final ValueChanged<bool>? onToggled;

  @override
  State<PhotoPin> createState() => _PhotoPinState();
}

class _PhotoPinState extends State<PhotoPin>
    with SingleTickerProviderStateMixin {
  late bool _expanded;
  late final AnimationController _radar;

  @override
  void initState() {
    super.initState();
    _expanded = widget.initiallyExpanded;
    _radar = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _radar.stop();
    } else if (!_radar.isAnimating) {
      _radar.repeat();
    }
  }

  @override
  void dispose() {
    _radar.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    widget.onToggled?.call(_expanded);
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Anneau radar yo.
          AnimatedBuilder(
            animation: _radar,
            builder: (context, _) {
              return Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < 2; i++)
                    Builder(
                      builder: (context) {
                        final t =
                            disabled ? 0.45 : (_radar.value + i / 2) % 1.0;
                        final diameter = size * (0.65 + 0.95 * t);
                        return Container(
                          width: diameter,
                          height: diameter,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: widget.color
                                  .withValues(alpha: (1 - t) * 0.45),
                              width: 2,
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
          // Epeng lan menm.
          GestureDetector(
            onTap: _toggle,
            child: Container(
              width: size * 0.72,
              height: size * 0.72,
              decoration: BoxDecoration(
                color: widget.color,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: Icon(
                Icons.place,
                color: Colors.white,
                size: size * 0.42,
              ),
            ),
          ),
          // Bulle a anlè epeng lan.
          Positioned(
            left: -90,
            right: -90,
            bottom: size * 0.78,
            child: Center(
              child: IgnorePointer(
                ignoring: !_expanded,
                child: AnimatedScale(
                  scale: _expanded ? 1 : 0,
                  duration: disabled
                      ? Duration.zero
                      : const Duration(milliseconds: 280),
                  curve: kenCurveBack,
                  alignment: Alignment.bottomCenter,
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: widget.bubbleColor,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.14),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// PromiseCardCheck — kat pwomès ak koche anime
// ---------------------------------------------------------------------------

/// Kat pwomès : lè [checked] pase vre, koche a trase nan sèk la
/// (480ms easeOutCubic), yon brillance vèt travèse kat la epi
/// telefòn lan vibre lejèman. Tape kat la rele [onChanged].
class PromiseCardCheck extends StatefulWidget {
  const PromiseCardCheck({
    super.key,
    required this.title,
    this.subtitle,
    this.checked = false,
    this.onChanged,
    this.color = const Color(0xFF22C55E),
  });

  final String title;
  final String? subtitle;
  final bool checked;
  final ValueChanged<bool>? onChanged;

  /// Koulè koche / brillance la (vèt defò).
  final Color color;

  @override
  State<PromiseCardCheck> createState() => _PromiseCardCheckState();
}

class _PromiseCardCheckState extends State<PromiseCardCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 480),
      value: widget.checked ? 1 : 0,
    );
  }

  @override
  void didUpdateWidget(PromiseCardCheck oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.checked == widget.checked) return;
    if (kenAnimationsDisabled(context)) {
      _ctrl.value = widget.checked ? 1 : 0;
    } else if (widget.checked) {
      _ctrl.forward();
    } else {
      _ctrl.reverse();
    }
    if (widget.checked) HapticFeedback.lightImpact();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: widget.onChanged == null
            ? null
            : () => widget.onChanged!(!widget.checked),
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            final t = kenCurve.transform(_ctrl.value);
            // Brillance la pi fò nan mitan animasyon an.
            final shine = math.sin(math.pi * _clamp01(_ctrl.value));
            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: widget.color.withValues(alpha: 0.04 + 0.08 * t),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Color.lerp(
                    Colors.grey.withValues(alpha: 0.35),
                    widget.color,
                    t,
                  )!,
                  width: 1.4,
                ),
              ),
              child: Stack(
                children: [
                  Row(
                    children: [
                      RepaintBoundary(
                        child: CustomPaint(
                          size: const Size(30, 30),
                          painter: _CheckPainter(
                            progress: t,
                            color: widget.color,
                            drawCircle: true,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                            if (widget.subtitle != null)
                              Text(
                                widget.subtitle!,
                                style: TextStyle(
                                  color: Colors.grey.shade600,
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  // Brillance vèt k ap travèse kat la.
                  if (shine > 0.01 && _ctrl.value < 1)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment(-1.6 + 3.2 * t, -0.4),
                                end: Alignment(-0.6 + 3.2 * t, 0.4),
                                colors: [
                                  Colors.transparent,
                                  widget.color.withValues(alpha: 0.20 * shine),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Koche trase pwogresivman (chemen an koupe selon [progress]).
/// Avèk [drawCircle], sèk la trase anvan koche a.
class _CheckPainter extends CustomPainter {
  const _CheckPainter({
    required this.progress,
    required this.color,
    required this.drawCircle,
    this.strokeWidth = 2.6,
  });

  final double progress;
  final Color color;
  final bool drawCircle;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) / 2 - strokeWidth;
    if (drawCircle) {
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..color = color.withValues(alpha: 0.18),
      );
      if (progress > 0) {
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          -math.pi / 2,
          2 * math.pi * _clamp01(progress),
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth
            ..strokeCap = StrokeCap.round
            ..color = color,
        );
      }
    }
    final checkT =
        drawCircle ? _clamp01((progress - 0.2) / 0.8) : _clamp01(progress);
    if (checkT <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.30, size.height * 0.52)
      ..lineTo(size.width * 0.45, size.height * 0.68)
      ..lineTo(size.width * 0.72, size.height * 0.34);
    final metric = path.computeMetrics().first;
    final partial = metric.extractPath(0, metric.length * checkT);
    canvas.drawPath(
      partial,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) {
    return old.progress != progress ||
        old.color != color ||
        old.drawCircle != drawCircle ||
        old.strokeWidth != strokeWidth;
  }
}

// ---------------------------------------------------------------------------
// CalmRead — lekti kalm sou appui long
// ---------------------------------------------------------------------------

/// Appui long sou [child] louvri yon lekti kalm an plen ekran :
/// zoom + fondu 180ms easeOutCubic. Tape deyò kontni an fèmen l
/// ak yon fèmti elastik (320ms, easeOutBack an ranvèse).
///
/// [expandedChild] se vèsyon agrandi a (pi gwo tèks) ; si w pa bay
/// li, se [child] la ki parèt an gwo. Pa mete Tooltip sou widget
/// sa a : li ta vòlè jès appui long lan.
class CalmRead extends StatefulWidget {
  const CalmRead({
    super.key,
    required this.child,
    this.expandedChild,
    this.backgroundColor = const Color(0xE6000000),
  });

  final Widget child;
  final Widget? expandedChild;

  /// Koulè fon plen ekran an (avèk alpha li).
  final Color backgroundColor;

  @override
  State<CalmRead> createState() => _CalmReadState();
}

class _CalmReadState extends State<CalmRead>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final CurvedAnimation _curve;
  OverlayEntry? _entry;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
      reverseDuration: const Duration(milliseconds: 320),
    );
    _curve = CurvedAnimation(
      parent: _ctrl,
      curve: kenCurve,
      reverseCurve: kenCurveBack,
    );
  }

  @override
  void dispose() {
    _removeEntry();
    _curve.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  void _removeEntry() {
    _entry?.remove();
    _entry = null;
  }

  void _open() {
    if (_entry != null) return;
    final disabled = kenAnimationsDisabled(context);
    final entry = OverlayEntry(
      builder: (overlayContext) {
        return AnimatedBuilder(
          animation: _curve,
          builder: (context, _) {
            final t = _curve.value;
            final opacity = _clamp01(t);
            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _close,
                    child: ColoredBox(
                      color: widget.backgroundColor.withValues(
                          alpha: widget.backgroundColor.a * opacity),
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Opacity(
                      opacity: opacity,
                      child: Transform.scale(
                        scale: 0.92 + 0.08 * t,
                        child: Material(
                          color: Colors.transparent,
                          child: widget.expandedChild ?? widget.child,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    _entry = entry;
    Overlay.of(context).insert(entry);
    if (disabled) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  void _close() {
    if (_entry == null) return;
    if (kenAnimationsDisabled(context)) {
      _ctrl.value = 0;
      _removeEntry();
      return;
    }
    final entry = _entry;
    _ctrl.reverse().whenComplete(() {
      if (_entry == entry) _removeEntry();
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: _open,
      child: widget.child,
    );
  }
}

// ---------------------------------------------------------------------------
// ChronologyGlow — glow bref sou sib la
// ---------------------------------------------------------------------------

/// Glow bref (700ms) otou [child] chak fwa [pulse] chanje valè —
/// pa egzanp lè w tape yon dat nan kronoloji a epi mesaj sib la
/// dwe briye yon ti moman. Entansite a swiv sin(π·t) : li monte,
/// li desann, li disparèt nèt.
class ChronologyGlow extends StatefulWidget {
  const ChronologyGlow({
    super.key,
    required this.child,
    this.pulse = 0,
    this.color = const Color(0xFFF5B841),
    this.glowOnMount = false,
    this.borderRadius = const BorderRadius.all(Radius.circular(16)),
  });

  final Widget child;

  /// Kontè : ogmante l pou deklanche yon glow.
  final int pulse;

  final Color color;
  final bool glowOnMount;
  final BorderRadius borderRadius;

  @override
  State<ChronologyGlow> createState() => _ChronologyGlowState();
}

class _ChronologyGlowState extends State<ChronologyGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    if (widget.glowOnMount) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !kenAnimationsDisabled(context)) {
          _ctrl.forward();
        }
      });
    }
  }

  @override
  void didUpdateWidget(ChronologyGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pulse != widget.pulse && !kenAnimationsDisabled(context)) {
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final intensity =
            math.sin(math.pi * _clamp01(_ctrl.value)).clamp(0.0, 1.0);
        return Container(
          decoration: BoxDecoration(
            borderRadius: widget.borderRadius,
            boxShadow: intensity <= 0.01
                ? const []
                : [
                    BoxShadow(
                      color: widget.color.withValues(alpha: 0.55 * intensity),
                      blurRadius: 8 + 20 * intensity,
                      spreadRadius: 2 * intensity,
                    ),
                  ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

// ---------------------------------------------------------------------------
// MoodGlow — halo atitid k ap respire
// ---------------------------------------------------------------------------

/// Halo diskre k ap respire dèyè [child] selon atitid la
/// (Or / Rose / Bleu). Chanjman atitid la pase nan yon
/// `AnimatedSwitcher` (fondu 450ms). Respirasyon an lant
/// (2400ms ale-retou) pou l pa deranje lekti a.
class MoodGlow extends StatefulWidget {
  const MoodGlow({
    super.key,
    required this.mood,
    required this.child,
    this.intensity = 0.35,
  });

  final KenMood mood;
  final Widget child;

  /// Fòs halo a (0..1, defò diskre 0.35).
  final double intensity;

  @override
  State<MoodGlow> createState() => _MoodGlowState();
}

class _MoodGlowState extends State<MoodGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
      value: 0.5,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _breath.stop();
      _breath.value = 0.5;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Positioned(
          left: -28,
          right: -28,
          top: -28,
          bottom: -28,
          child: IgnorePointer(
            child: AnimatedSwitcher(
              duration:
                  disabled ? Duration.zero : const Duration(milliseconds: 450),
              child: KeyedSubtree(
                key: ValueKey<KenMood>(widget.mood),
                child: AnimatedBuilder(
                  animation: _breath,
                  builder: (context, _) {
                    final alpha =
                        widget.intensity * (0.70 + 0.30 * _breath.value);
                    return DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          colors: [
                            kenMoodColor(widget.mood)
                                .withValues(alpha: alpha.clamp(0.0, 1.0)),
                            kenMoodColor(widget.mood).withValues(alpha: 0),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        widget.child,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// LiveChecklist — lis koche vivan
// ---------------------------------------------------------------------------

/// Yon liy nan [LiveChecklist].
class KenChecklistItem {
  const KenChecklistItem(this.label, {this.done = false});

  final String label;
  final bool done;
}

/// Lis travay vivan : chak liy gen yon koche trase pwogresivman
/// epi yon barrure fluide ki travèse tèks la (380ms easeOutCubic,
/// `TweenAnimationBuilder` — okenn controller pou dispose).
/// Tape yon liy rele [onToggle] ak endèks la ak nouvo eta a.
class LiveChecklist extends StatelessWidget {
  const LiveChecklist({
    super.key,
    required this.items,
    this.onToggle,
    this.color = const Color(0xFF22C55E),
  });

  final List<KenChecklistItem> items;
  final void Function(int index, bool done)? onToggle;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < items.length; i++)
          _LiveCheckRow(
            item: items[i],
            color: color,
            disabled: disabled,
            onTap: onToggle == null ? null : () => onToggle!(i, !items[i].done),
          ),
      ],
    );
  }
}

class _LiveCheckRow extends StatelessWidget {
  const _LiveCheckRow({
    required this.item,
    required this.color,
    required this.disabled,
    required this.onTap,
  });

  final KenChecklistItem item;
  final Color color;
  final bool disabled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: item.done ? 1 : 0),
            duration:
                disabled ? Duration.zero : const Duration(milliseconds: 380),
            curve: kenCurve,
            builder: (context, t, _) {
              return Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color.withValues(alpha: 0.14 * t),
                      border: Border.all(
                        color: Color.lerp(
                          Colors.grey.withValues(alpha: 0.55),
                          color,
                          t,
                        )!,
                        width: 1.6,
                      ),
                    ),
                    child: RepaintBoundary(
                      child: CustomPaint(
                        painter: _CheckPainter(
                          progress: t,
                          color: color,
                          drawCircle: false,
                          strokeWidth: 2.2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Stack(
                      alignment: Alignment.centerLeft,
                      children: [
                        Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 15,
                            color: Color.lerp(
                              null,
                              Colors.grey.shade500,
                              t,
                            ),
                          ),
                        ),
                        // Barrure fluide la.
                        FractionallySizedBox(
                          widthFactor: t,
                          child: Container(
                            height: 2,
                            color: color.withValues(alpha: 0.85),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// AudioSecondBounce — rebond onde a segond sib la
// ---------------------------------------------------------------------------

/// Onde mesaj vokal : ba yo rete kalm, epi lè lekti a rive nan
/// segond sib la ([targetSecond], pa egzanp moman yon reyaksyon),
/// onde a rebondi yon vag (650ms, pwopagasyon ba pa ba).
/// Ou ka deklanche l tou manyèlman ak [bouncePulse].
class AudioSecondBounce extends StatefulWidget {
  const AudioSecondBounce({
    super.key,
    this.barCount = 24,
    this.progress = 0,
    this.currentSecond = 0,
    this.targetSecond = 0,
    this.bouncePulse = 0,
    this.height = 44,
    this.color = const Color(0xFF9CA3AF),
    this.playedColor = const Color(0xFF2563EB),
  });

  final int barCount;

  /// Pousantaj lekti a (0..1) : ba ki deja pase yo an [playedColor].
  final double progress;

  /// Segond lekti aktyèl la.
  final double currentSecond;

  /// Segond sib la : rebond lan deklanche lè lekti a travèse l.
  /// 0 = pa gen sib otomatik.
  final double targetSecond;

  /// Kontè manyèl : ogmante l pou fòse yon rebond.
  final int bouncePulse;

  final double height;
  final Color color;
  final Color playedColor;

  @override
  State<AudioSecondBounce> createState() => _AudioSecondBounceState();
}

class _AudioSecondBounceState extends State<AudioSecondBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce;

  @override
  void initState() {
    super.initState();
    _bounce = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    );
  }

  @override
  void didUpdateWidget(AudioSecondBounce oldWidget) {
    super.didUpdateWidget(oldWidget);
    final crossedTarget = widget.targetSecond > 0 &&
        oldWidget.currentSecond < widget.targetSecond &&
        widget.currentSecond >= widget.targetSecond;
    final pulsed = oldWidget.bouncePulse != widget.bouncePulse;
    if ((crossedTarget || pulsed) && !kenAnimationsDisabled(context)) {
      _bounce.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _bounce,
        builder: (context, _) {
          return CustomPaint(
            size: Size(double.infinity, widget.height),
            painter: KenWavePainter(
              progress: _clamp01(widget.progress),
              bounce: _bounce.value,
              barCount: widget.barCount < 1 ? 1 : widget.barCount,
              color: widget.color,
              playedColor: widget.playedColor,
            ),
          );
        },
      ),
    );
  }
}

/// Painter onde a (piblik pou tès / reitilizasyon).
/// [bounce] 0..1 : vag rebond lan pwopaje goch → dwat.
class KenWavePainter extends CustomPainter {
  const KenWavePainter({
    required this.progress,
    required this.bounce,
    required this.barCount,
    required this.color,
    required this.playedColor,
  });

  final double progress;
  final double bounce;
  final int barCount;
  final Color color;
  final Color playedColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (barCount <= 0 || size.width <= 0) return;
    final slot = size.width / barCount;
    final barWidth = math.max(2.0, slot * 0.55);
    final paint = Paint();
    for (var i = 0; i < barCount; i++) {
      final base = 0.30 + 0.70 * (0.5 + 0.5 * math.sin(i * 1.93));
      var factor = base;
      if (bounce > 0 && bounce < 1) {
        final phase = _clamp01(bounce * 1.2 - (i / barCount) * 0.2);
        final boost = 0.6 * math.sin(math.pi * phase) * (1 - bounce * 0.35);
        factor = (base * (1 + boost)).clamp(0.08, 1.0);
      }
      final barHeight = math.max(3.0, size.height * factor);
      final x = i * slot + (slot - barWidth) / 2;
      final y = (size.height - barHeight) / 2;
      paint.color = (i / barCount) < progress ? playedColor : color;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, barWidth, barHeight),
          Radius.circular(barWidth / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(KenWavePainter old) {
    return old.progress != progress ||
        old.bounce != bounce ||
        old.barCount != barCount ||
        old.color != color ||
        old.playedColor != playedColor;
  }
}

// ---------------------------------------------------------------------------
// Ambiance24h — lapli / zetwal / konfeti
// ---------------------------------------------------------------------------

/// Anbyans 24h an overlay : lapli ki tonbe, zetwal k ap briye oswa
/// konfeti k ap vole — CustomPainter, mwens pase 30 particules,
/// pozisyon detèminist (san Random chak frame). Mete l sou yon
/// [child] (overlay IgnorePointer) oswa pou kont li nan yon sifas
/// ki gen gwosè defini.
class Ambiance24h extends StatefulWidget {
  const Ambiance24h({
    super.key,
    required this.ambiance,
    this.child,
    this.particleCount = 26,
    this.color,
  });

  final KenAmbiance ambiance;
  final Widget? child;

  /// Kantite particules (sere anba 30).
  final int particleCount;

  /// Koulè prensipal (lapli/zetwal) ; konfeti yo miltikolò.
  final Color? color;

  @override
  State<Ambiance24h> createState() => _Ambiance24hState();
}

class _Ambiance24hState extends State<Ambiance24h>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  Duration get _duration {
    switch (widget.ambiance) {
      case KenAmbiance.pluie:
        return const Duration(milliseconds: 1400);
      case KenAmbiance.etoiles:
        return const Duration(milliseconds: 2600);
      case KenAmbiance.confettis:
        return const Duration(milliseconds: 2200);
    }
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncAnimation();
  }

  @override
  void didUpdateWidget(Ambiance24h oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ambiance != widget.ambiance) {
      _ctrl.duration = _duration;
      _syncAnimation(restart: true);
    }
  }

  void _syncAnimation({bool restart = false}) {
    if (kenAnimationsDisabled(context)) {
      _ctrl.stop();
    } else if (restart || !_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    final layer = IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              size: Size.infinite,
              painter: KenAmbiancePainter(
                t: disabled ? 0.35 : _ctrl.value,
                ambiance: widget.ambiance,
                count: kenParticleCount(widget.particleCount),
                color: widget.color,
              ),
            );
          },
        ),
      ),
    );
    final child = widget.child;
    if (child == null) return layer;
    return Stack(
      children: [
        child,
        Positioned.fill(child: layer),
      ],
    );
  }
}

/// Painter anbyans la (piblik pou tès / reitilizasyon).
/// [count] dwe deja sere pa [kenParticleCount].
class KenAmbiancePainter extends CustomPainter {
  const KenAmbiancePainter({
    required this.t,
    required this.ambiance,
    required this.count,
    this.color,
  });

  /// Pwogrè bouk la (0..1).
  final double t;
  final KenAmbiance ambiance;
  final int count;
  final Color? color;

  static const List<Color> _confettiColors = [
    Color(0xFFF472B6),
    Color(0xFFF5B841),
    Color(0xFF60A5FA),
    Color(0xFF22C55E),
    Color(0xFFA78BFA),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    switch (ambiance) {
      case KenAmbiance.pluie:
        _paintRain(canvas, size);
        break;
      case KenAmbiance.etoiles:
        _paintStars(canvas, size);
        break;
      case KenAmbiance.confettis:
        _paintConfetti(canvas, size);
        break;
    }
  }

  void _paintRain(Canvas canvas, Size size) {
    final base = color ?? const Color(0xFF93C5FD);
    final paint = Paint()
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      final x = _fract(i * 0.618) * size.width;
      final speed = 0.7 + 0.6 * _fract(i * 0.29);
      final y = _fract(_fract(i * 0.381) + t * speed) * size.height;
      final len = 10 + 8 * _fract(i * 0.53);
      paint.color = base.withValues(alpha: 0.35);
      // Ti pant 2px pou lapli a sanble vivan.
      canvas.drawLine(Offset(x, y), Offset(x - 2, y + len), paint);
    }
  }

  void _paintStars(Canvas canvas, Size size) {
    final base = color ?? const Color(0xFFF6E27A);
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final x = _fract(i * 0.618 + 0.07) * size.width;
      final y = _fract(i * 0.381 + 0.13) * size.height;
      final twinkle =
          0.25 + 0.75 * math.sin(math.pi * _fract(t + i * 0.17)).abs();
      final r = (2.2 + 2.4 * _fract(i * 0.43)) * (0.7 + 0.3 * twinkle);
      paint.color = base.withValues(alpha: twinkle.clamp(0.0, 1.0));
      canvas.drawPath(_starPath(Offset(x, y), r), paint);
    }
  }

  void _paintConfetti(Canvas canvas, Size size) {
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final speed = 0.45 + 0.4 * _fract(i * 0.29);
      final y = _fract(_fract(i * 0.381) + t * speed) * size.height;
      final sway = math.sin(2 * math.pi * (t + i * 0.23)) * 14;
      final x = _fract(i * 0.618) * size.width + sway;
      final angle = 2 * math.pi * _fract(t * (0.6 + _fract(i * 0.31)) + i);
      paint.color =
          _confettiColors[i % _confettiColors.length].withValues(alpha: 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(angle);
      canvas.drawRect(const Rect.fromLTWH(-2.5, -4, 5, 8), paint);
      canvas.restore();
    }
  }

  /// Ti zetwal 4 pwent.
  static Path _starPath(Offset center, double r) {
    final path = Path();
    for (var k = 0; k < 8; k++) {
      final angle = k * math.pi / 4 - math.pi / 2;
      final radius = k.isEven ? r : r * 0.38;
      final p =
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      if (k == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    return path..close();
  }

  @override
  bool shouldRepaint(KenAmbiancePainter old) {
    return old.t != t ||
        old.ambiance != ambiance ||
        old.count != count ||
        old.color != color;
  }
}

// ---------------------------------------------------------------------------
// AuraRing — halo pulsant lant otou avatar
// ---------------------------------------------------------------------------

/// Halo lant k ap pulse otou yon avatar ([child], gwosè [size]) :
/// anneau degrade (sweep gradient) ki respire an 2600ms ale-retou.
/// Layout la pran [size] + 12 pou anneau a pa koupe.
class AuraRing extends StatefulWidget {
  const AuraRing({
    super.key,
    required this.child,
    this.size = 56,
    this.colors = const [Color(0xFFF5B841), Color(0xFFF472B6)],
  });

  /// Avatar la (foto won, inisyal, elatriye).
  final Widget child;

  final double size;

  /// Koulè degrade anneau a (2+ koulè).
  final List<Color> colors;

  @override
  State<AuraRing> createState() => _AuraRingState();
}

class _AuraRingState extends State<AuraRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _breath;

  @override
  void initState() {
    super.initState();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
      value: 0.5,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _breath.stop();
      _breath.value = 0.5;
    } else if (!_breath.isAnimating) {
      _breath.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.size + 12;
    return SizedBox(
      width: total,
      height: total,
      child: Stack(
        alignment: Alignment.center,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _breath,
              builder: (context, _) {
                return CustomPaint(
                  size: Size(total, total),
                  painter: _AuraPainter(
                    t: _breath.value,
                    avatarSize: widget.size,
                    colors: widget.colors,
                  ),
                );
              },
            ),
          ),
          SizedBox(
            width: widget.size,
            height: widget.size,
            child: widget.child,
          ),
        ],
      ),
    );
  }
}

class _AuraPainter extends CustomPainter {
  const _AuraPainter({
    required this.t,
    required this.avatarSize,
    required this.colors,
  });

  final double t;
  final double avatarSize;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = avatarSize / 2 + 3 + 2 * t;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final alpha = 0.45 + 0.40 * t;
    final gradient = SweepGradient(
      colors: [
        for (final c in colors) c.withValues(alpha: alpha),
        colors.first.withValues(alpha: alpha),
      ],
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..shader = gradient.createShader(rect),
    );
    // Halo mou dèyè anneau a (san blur lou : 2 sèk alpha fèb).
    canvas.drawCircle(
      center,
      radius + 3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..color = colors.first.withValues(alpha: 0.10 + 0.08 * t),
    );
  }

  @override
  bool shouldRepaint(_AuraPainter old) {
    return old.t != t || old.avatarSize != avatarSize || old.colors != colors;
  }
}

// ---------------------------------------------------------------------------
// BirthdaySparkle — scintillement 🎂
// ---------------------------------------------------------------------------

/// Scintillement otou yon gato anivèsè (defò 🎂) : ti zetwal dore
/// k ap briye an wonn, CustomPainter < 30 particules, bouk 1500ms.
class BirthdaySparkle extends StatefulWidget {
  const BirthdaySparkle({
    super.key,
    this.child = const Text('🎂', style: TextStyle(fontSize: 40)),
    this.size = 76,
    this.sparkleCount = 14,
    this.color = const Color(0xFFF5B841),
  });

  final Widget child;
  final double size;

  /// Kantite scintillements (sere anba 30).
  final int sparkleCount;

  final Color color;

  @override
  State<BirthdaySparkle> createState() => _BirthdaySparkleState();
}

class _BirthdaySparkleState extends State<BirthdaySparkle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          widget.child,
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(
                child: AnimatedBuilder(
                  animation: _ctrl,
                  builder: (context, _) {
                    return CustomPaint(
                      painter: _SparklePainter(
                        t: disabled ? 0.3 : _ctrl.value,
                        count: kenParticleCount(widget.sparkleCount),
                        color: widget.color,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SparklePainter extends CustomPainter {
  const _SparklePainter({
    required this.t,
    required this.count,
    required this.color,
  });

  final double t;
  final int count;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final ringRadius = math.min(size.width, size.height) * 0.44;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final angle = i * 2.39996 + t * 0.6;
      final radius = ringRadius * (0.78 + 0.30 * _fract(i * 0.41));
      final pos =
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      final twinkle =
          0.2 + 0.8 * math.sin(math.pi * _fract(t + i * 0.19)).abs();
      paint.color = color.withValues(alpha: twinkle.clamp(0.0, 1.0));
      canvas.drawPath(
        KenAmbiancePainter._starPath(pos, 3 + 3.5 * twinkle),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) {
    return old.t != t || old.count != count || old.color != color;
  }
}

// ---------------------------------------------------------------------------
// BioFadeSlide — antre bio fondu + glise
// ---------------------------------------------------------------------------

/// Antre dous pou yon bio / tèks pwofil : fondu + glise monte
/// 420ms easeOutCubic lè widget la parèt. Chanje [replayKey] pou
/// rejwe animasyon an (pa egzanp nouvo bio). [delay] pèmèt yon
/// ti reta an kaskad san Timer (Interval nan menm controller a).
class BioFadeSlide extends StatefulWidget {
  const BioFadeSlide({
    super.key,
    required this.child,
    this.replayKey,
    this.delay = Duration.zero,
    this.duration = const Duration(milliseconds: 420),
    this.offset = 16,
  });

  final Widget child;

  /// Chanje valè sa a pou rejwe antre a.
  final Object? replayKey;

  final Duration delay;
  final Duration duration;

  /// Distans glise a an pixel (depi anba).
  final double offset;

  @override
  State<BioFadeSlide> createState() => _BioFadeSlideState();
}

class _BioFadeSlideState extends State<BioFadeSlide>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late CurvedAnimation _curve;
  bool _started = false;

  Duration get _total => widget.delay + widget.duration;

  CurvedAnimation _makeCurve() {
    final totalMs = _total.inMilliseconds;
    final begin = totalMs <= 0
        ? 0.0
        : (widget.delay.inMilliseconds / totalMs).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: _ctrl,
      curve: Interval(begin, 1, curve: kenCurve),
    );
  }

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _total);
    _curve = _makeCurve();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (kenAnimationsDisabled(context)) {
      _ctrl.value = 1;
    } else {
      _ctrl.forward();
    }
  }

  @override
  void didUpdateWidget(BioFadeSlide oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.delay != widget.delay ||
        oldWidget.duration != widget.duration) {
      _ctrl.duration = _total;
      _curve.dispose();
      _curve = _makeCurve();
    }
    if (oldWidget.replayKey != widget.replayKey) {
      if (kenAnimationsDisabled(context)) {
        _ctrl.value = 1;
      } else {
        _ctrl.forward(from: 0);
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _clamp01(_curve.value);
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, widget.offset * (1 - t)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

// ---------------------------------------------------------------------------
// KenThemeTransition — tranzisyon mòd tèm 250ms
// ---------------------------------------------------------------------------

/// Tranzisyon mòd tèm (Prè / Konfò Je / OLED / Orè) :
/// `AnimatedContainer` 250ms easeOutCubic sou fon an, epi
/// `AnimatedDefaultTextStyle` 250ms sou koulè tèks la — chanjman
/// mòd la fonn dousman olye l koupe sèk. Bay [palette] pou
/// ranplase palèt ofisyèl la si w vle.
class KenThemeTransition extends StatelessWidget {
  const KenThemeTransition({
    super.key,
    required this.mode,
    required this.child,
    this.palette,
    this.padding = EdgeInsets.zero,
    this.borderRadius = BorderRadius.zero,
  });

  final KenThemeMode mode;
  final Widget child;
  final KenThemePalette? palette;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    final colors = palette ?? kenThemePalette(mode);
    final duration =
        disabled ? Duration.zero : const Duration(milliseconds: 250);
    return AnimatedContainer(
      duration: duration,
      curve: kenCurve,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.background,
        borderRadius: borderRadius,
      ),
      child: AnimatedDefaultTextStyle(
        duration: duration,
        curve: kenCurve,
        style: TextStyle(color: colors.foreground),
        child: IconTheme(
          data: IconThemeData(color: colors.foreground),
          child: child,
        ),
      ),
    );
  }
}
