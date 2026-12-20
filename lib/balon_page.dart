import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'balon_service.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'skeleton.dart';

/// Ekran Flèch Pete Balon: syèl ble, nyaj, solèy, mòn vèt,
/// balon k ap monte ak figi souri, achè anba ak flèch la.
/// Foto + skor toude bò anlè, skor yo monte an tan reyèl.
/// Vise ak dwèt, lage pou tire; sèvè a valide chak pete.
const _palette = <Color>[
  Color(0xFF2F9BE8),
  Color(0xFF35C26E),
  Color(0xFFFF5D8F),
  Color(0xFF8B5CF6),
  Color(0xFFFF8A3D),
  Color(0xFF22B8CF),
];
const _gold = Color(0xFFFFC94D);

class BalonTable extends StatefulWidget {
  const BalonTable({
    super.key,
    required this.session,
    required this.myId,
    required this.otherId,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
  });

  final GameSession session;
  final String myId;
  final String otherId;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  @override
  State<BalonTable> createState() => _BalonTableState();
}

class _Arrow {
  _Arrow(this.from, this.to, this.startedAt);
  final Offset from;
  final Offset to;
  final DateTime startedAt;
  static const flightMs = 200;
  double progress(DateTime now) =>
      (now.difference(startedAt).inMilliseconds / flightMs).clamp(0.0, 1.0);
  Offset at(DateTime now) => Offset.lerp(from, to, progress(now))!;
  bool done(DateTime now) => progress(now) >= 1;
}

class _PopFx {
  _PopFx(this.at, this.color, this.points, this.startedAt);
  final Offset at;
  final Color color;
  final int points;
  final DateTime startedAt;
}

class _BalonTableState extends State<BalonTable>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final Stream<BalonState?> _stream;
  late final Ticker _ticker;
  BalonState? _state;
  _Arrow? _arrow;
  final List<_PopFx> _fx = [];
  final Set<int> _pendingPops = {};
  DateTime _lastShot = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastFinishTry = DateTime.fromMillisecondsSinceEpoch(0);
  int _streak = 0;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final ValueNotifier<int> _second = ValueNotifier<int>(0);
  final ValueNotifier<Offset?> _aimNotifier = ValueNotifier<Offset?>(null);

  String Function(String) get t => AppSettings.instance.t;
  GameSession get s => widget.session;
  bool get _iAmX => widget.myId == s.xPlayerId;

  @override
  void initState() {
    super.initState();
    _stream = BalonService.instance.stream(s.id);
    WidgetsBinding.instance.addObserver(this);
    BalonService.instance.resync(s.id);
    // Frame lan repaint sèn lan sèlman (vag 3), segond lan mete
    // ba skor la ajou 1 fwa pa segond: tout ekran an pa rebati
    // 60-120 fwa pa segond ankò.
    _ticker = createTicker((_) {
      if (!mounted) return;
      _frame.value++;
      final st = _state;
      if (st != null) {
        final remain =
            (st.endsAt.difference(st.serverNow()).inMilliseconds / 1000)
                .ceil();
        if (remain != _second.value) _second.value = remain;
      }
      _maybeFinish();
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _frame.dispose();
    _second.dispose();
    _aimNotifier.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      BalonService.instance.resync(s.id);
    }
  }

  /// Lè sèvè a (offset mezire sou server_now): revèy telefòn lan
  /// pa deside balon yo ni fen pati a.
  DateTime _serverNow() => _state?.serverNow() ?? DateTime.now();

  void _maybeFinish() {
    final st = _state;
    if (st == null || !s.isActive) return;
    final now = _serverNow();
    if (now.isAfter(st.endsAt) &&
        now.difference(_lastFinishTry).inSeconds >= 2) {
      _lastFinishTry = now;
      BalonService.instance.finish(s.id).catchError((_) => s);
    }
  }

  /// Balon vizib yo nan moman [now], sou yon sèn [size].
  List<({int id, Offset center, double radius, int points, Color color})>
  _balloons(BalonState st, Size size, DateTime now) {
    final elapsed = now.difference(st.startsAt).inMilliseconds;
    final popped = st.poppedOf(_iAmX).toSet();
    final out =
        <({int id, Offset center, double radius, int points, Color color})>[];
    for (var id = 0; id < balonCount; id++) {
      final age = elapsed - id * balonSpawnMs;
      if (age < 0 || age > balonLifetimeMs) continue;
      if (popped.contains(id) || _pendingPops.contains(id)) continue;
      final frac = age / balonLifetimeMs;
      final sway = math.sin(age / 450 + balonSwayPhase(st.seed, id)) * 10;
      final x = balonX(st.seed, id) * size.width + sway;
      final y = size.height + 40 - frac * (size.height + 110);
      final points = balonPoints(st.seed, id);
      out.add((
        id: id,
        center: Offset(x, y),
        radius: points == 3 ? 21 : 25,
        points: points,
        color: points == 3 ? _gold : _palette[balonColorIndex(st.seed, id)],
      ));
    }
    return out;
  }

  void _shoot(Offset target, Size size) {
    final st = _state;
    final now = _serverNow();
    if (st == null || !s.isActive) return;
    if (now.isBefore(st.startsAt) || now.isAfter(st.endsAt)) return;
    final localNow = DateTime.now();
    if (localNow.difference(_lastShot).inMilliseconds < 320) return;
    _lastShot = localNow;
    GameFx.play(strength: 2);
    final from = Offset(size.width / 2, size.height - 54);
    // Direksyon an pwolonje jous flèch la soti nan sèn lan.
    final dir = target - from;
    final dist = dir.distance == 0 ? 1.0 : dir.distance;
    final to = from + dir / dist * (size.height + 120);
    setState(() => _arrow = _Arrow(from, to, localNow));
    // Tès frape a nan moman flèch la pase: balon ki pi pre
    // trajectoire a, nan reyon li + yon ti maj.
    Timer(const Duration(milliseconds: _Arrow.flightMs), () {
      if (!mounted) return;
      final balloons = _balloons(st, size, _serverNow());
      ({int id, Offset center, double radius, int points, Color color})? hit;
      var best = double.infinity;
      for (final b in balloons) {
        // Distans pèpandikilè balon an ak liy flèch la.
        final ap = b.center - from;
        final along = ap.dx * dir.dx / dist + ap.dy * dir.dy / dist;
        if (along < 0) continue;
        final closest = from + dir / dist * along;
        final d = (b.center - closest).distance;
        if (d < b.radius + 6 && d < best) {
          best = d;
          hit = b;
        }
      }
      if (hit == null) {
        setState(() => _streak = 0);
        return;
      }
      final h = hit;
      // Balon an kache touswit, men efè pete a ak konbo a parèt
      // SÈLMAN lè sèvè a konfime pete a epi skor la monte —
      // efè a pa janm bay manti ankò.
      setState(() => _pendingPops.add(h.id));
      BalonService.instance
          .pop(s.id, h.id)
          .then((_) {
            if (!mounted) return;
            setState(() {
              _pendingPops.remove(h.id);
              _streak++;
              _fx.add(_PopFx(h.center, h.color, h.points, DateTime.now()));
            });
          })
          .catchError((_) {
            // Sèvè a refize apre re-esè a: balon an retounen,
            // san efè, konbo a tonbe.
            if (mounted) {
              setState(() {
                _pendingPops.remove(h.id);
                _streak = 0;
              });
            }
          });
    });
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<BalonState?>(
      stream: _stream,
      builder: (context, snap) {
        _state = snap.data ?? _state;
        final st = _state;
        if (st == null) {
          return SkeletonBoard(dark: AppSettings.instance.dark.value);
        }
        // Chan an stab: sèn lan pran tout wotè ki rete a, paj la
        // pa defile pandan w ap vise/tire (Kendy 2026-12-20).
        return Column(
          children: [
            ValueListenableBuilder<int>(
              valueListenable: _second,
              builder: (context, _, __) => _scoreBar(st),
            ),
            const SizedBox(height: 10),
            Expanded(child: _scene(st)),
          ],
        );
      },
    );
  }

  Widget _avatar(String? url, String name) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: 17,
      backgroundColor: Colors.white.withValues(alpha: 0.25),
      child: has
          ? ClipOval(child: CachedNetImage(url: url, width: 34, height: 34, cacheWidth: 102))
          : Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
    );
  }

  /// Foto + non + pwen + balon pete, toude bò; tan an nan mitan.
  Widget _scoreBar(BalonState st) {
    final now = st.serverNow();
    final remainMs = st.endsAt
        .difference(now)
        .inMilliseconds
        .clamp(0, balonDurationMs);
    final remainS = (remainMs / 1000).ceil();
    Widget side({
      required String name,
      required String? photo,
      required int points,
      required int pops,
      required bool mine,
    }) {
      final row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _avatar(photo, name),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: mine
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
              Text(
                '$points ${t('balonPoints')} · $pops 🎈',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
        ],
      );
      return Expanded(
        child: Align(
          alignment: mine ? Alignment.centerLeft : Alignment.centerRight,
          child: mine
              ? row
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          '$points ${t('balonPoints')} · $pops 🎈',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 7),
                    _avatar(photo, name),
                  ],
                ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF1D6FE0), Color(0xFF7C5CFC)],
        ),
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2F7CF6).withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          side(
            name: widget.myName.isEmpty ? t('you') : widget.myName,
            photo: widget.myPhotoUrl,
            points: st.pointsOf(_iAmX),
            pops: st.popsOf(_iAmX),
            mine: true,
          ),
          Column(
            children: [
              Text(
                s.isFinished ? '🏁' : '${remainS}s',
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                ),
              ),
              Text(
                '${t('gameRound')} ${s.round}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          LiveGamePhotoBuilder(
            session: s,
            fallbackUrl: widget.otherPhotoUrl,
            builder: (photo) => side(
              name: widget.otherName,
              photo: photo,
              points: st.pointsOf(!_iAmX),
              pops: st.popsOf(!_iAmX),
              mine: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _scene(BalonState st) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(
          constraints.maxWidth,
          constraints.maxHeight.isFinite ? constraints.maxHeight : 520,
        );
        return AnimatedBuilder(
          animation: Listenable.merge([_frame, _aimNotifier]),
          builder: (context, _) {
        // Lè sèvè a pou tout bagay (vag 3): ba tan an ak
        // countdown lan pa sèvi ak revèy telefòn lan ankò.
        final now = st.serverNow();
        final balloons = _balloons(st, size, st.serverNow());
        final countdownMs =
            st.startsAt.difference(st.serverNow()).inMilliseconds;
        final finished = s.isFinished || s.status == 'abandoned';
        return ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: GestureDetector(
            onPanStart: (d) => _aimNotifier.value = d.localPosition,
            onPanUpdate: (d) => _aimNotifier.value = d.localPosition,
            onPanEnd: (_) {
              final aim = _aimNotifier.value;
              _aimNotifier.value = null;
              if (aim != null) _shoot(aim, size);
            },
            onTapDown: (d) => _shoot(d.localPosition, size),
            child: CustomPaint(
              size: size,
              painter: _ScenePainter(
                balloons: balloons,
                aim: _aimNotifier.value,
                arrow: _arrow,
                fx: _fx
                    .where(
                      (f) =>
                          DateTime.now().difference(f.startedAt).inMilliseconds <
                          650,
                    )
                    .toList(),
                now: DateTime.now(),
                streak: _streak,
              ),
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: Stack(
                  children: [
                    // Ba tan an anlè sèn lan.
                    Positioned(
                      top: 12,
                      left: 18,
                      right: 18,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value:
                              (st.endsAt.difference(now).inMilliseconds /
                                      balonDurationMs)
                                  .clamp(0.0, 1.0),
                          minHeight: 8,
                          backgroundColor: Colors.white.withValues(alpha: 0.45),
                          valueColor: const AlwaysStoppedAnimation(
                            Color(0xFF35C26E),
                          ),
                        ),
                      ),
                    ),
                    if (countdownMs > 0 && s.isActive)
                      Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 26,
                            vertical: 16,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: Text(
                            '${(countdownMs / 1000).ceil()}',
                            style: const TextStyle(
                              fontSize: 54,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    if (finished) _resultOverlay(st),
                    if (s.isActive && countdownMs <= 0)
                      Positioned(
                        bottom: 10,
                        left: 0,
                        right: 0,
                        child: Text(
                          t('balonAimHint'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white.withValues(alpha: 0.9),
                            shadows: const [
                              Shadow(color: Colors.black38, blurRadius: 6),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
          },
        );
      },
    );
  }

  /// Rezilta final la: balon pete + pwen toude bò, gayan an.
  Widget _resultOverlay(BalonState st) {
    final myPoints = st.pointsOf(_iAmX);
    final otherPoints = st.pointsOf(!_iAmX);
    final String title;
    if (s.status == 'abandoned') {
      title = s.winnerId == widget.myId ? t('gameYouWin') : t('gameAbandoned');
    } else if (myPoints == otherPoints) {
      title = t('gameDraw');
    } else {
      title = myPoints > otherPoints ? t('gameYouWin') : t('gameYouLose');
    }
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 28),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 18),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🏆', style: TextStyle(fontSize: 40)),
            const SizedBox(height: 6),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              '${widget.myName.isEmpty ? t('you') : widget.myName}: '
              '${st.popsOf(_iAmX)} 🎈 · $myPoints ${t('balonPoints')}\n'
              '${widget.otherName}: ${st.popsOf(!_iAmX)} 🎈 · '
              '$otherPoints ${t('balonPoints')}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                height: 1.45,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.balloons,
    required this.aim,
    required this.arrow,
    required this.fx,
    required this.now,
    required this.streak,
  });

  final List<({int id, Offset center, double radius, int points, Color color})>
  balloons;
  final Offset? aim;
  final _Arrow? arrow;
  final List<_PopFx> fx;
  final DateTime now;
  final int streak;

  @override
  void paint(Canvas canvas, Size size) {
    // Syèl la.
    final sky = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF4FB3F5), Color(0xFFBFE9FF)],
      ).createShader(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, sky);

    // Solèy la.
    canvas.drawCircle(
      Offset(size.width - 52, 58),
      30,
      Paint()..color = const Color(0xFFFFD93D),
    );
    canvas.drawCircle(
      Offset(size.width - 52, 58),
      42,
      Paint()..color = const Color(0xFFFFD93D).withValues(alpha: 0.30),
    );

    // Nyaj yo (yo deplase dousman).
    final drift = (now.millisecondsSinceEpoch / 90) % (size.width + 220);
    _cloud(canvas, Offset(drift - 110, 66), 1.0);
    _cloud(
      canvas,
      Offset((drift * 0.6 + 180) % (size.width + 220) - 110, 128),
      0.7,
    );
    _cloud(
      canvas,
      Offset((drift * 0.8 + 60) % (size.width + 220) - 110, 196),
      0.55,
    );

    // Mòn vèt yo.
    final hill = Paint()..color = const Color(0xFF7ED6A5);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.18, size.height + 30),
        width: size.width * 0.95,
        height: 190,
      ),
      hill,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.88, size.height + 46),
        width: size.width * 0.9,
        height: 170,
      ),
      Paint()..color = const Color(0xFF5CC78C),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, size.height - 34, size.width, 34),
      Paint()..color = const Color(0xFF2FA866),
    );

    // Balon yo.
    for (final b in balloons) {
      _balloon(canvas, b.center, b.radius, b.color, b.points);
    }

    // Efè pete yo: ti zetwal + pwen yo.
    for (final f in fx) {
      final age = now.difference(f.startedAt).inMilliseconds / 650;
      final paint = Paint()
        ..color = f.color.withValues(alpha: (1 - age).clamp(0.0, 1.0))
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final r1 = 8 + age * 26;
        canvas.drawLine(
          f.at + Offset(math.cos(a) * r1 * 0.55, math.sin(a) * r1 * 0.55),
          f.at + Offset(math.cos(a) * r1, math.sin(a) * r1),
          paint,
        );
      }
      final tp = TextPainter(
        text: TextSpan(
          text: '+${f.points}',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            color: Colors.white.withValues(alpha: (1 - age).clamp(0.0, 1.0)),
            shadows: const [Shadow(color: Colors.black45, blurRadius: 5)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, f.at + Offset(-tp.width / 2, -34 - age * 26));
    }

    // Achè a + ak la anba nan mitan.
    final base = Offset(size.width / 2, size.height - 54);
    final aimPoint = aim ?? Offset(size.width / 2, size.height * 0.4);
    final angle = math.atan2(aimPoint.dy - base.dy, aimPoint.dx - base.dx);

    // Trajectoire a pandan w ap vise.
    if (aim != null) {
      final dot = Paint()..color = Colors.white.withValues(alpha: 0.85);
      for (var i = 1; i <= 7; i++) {
        final p = base + Offset(math.cos(angle), math.sin(angle)) * (i * 34.0);
        canvas.drawCircle(p, 3.2, dot);
      }
    }

    _archer(canvas, base, angle);

    // Flèch k ap vole a.
    final a = arrow;
    if (a != null && !a.done(now)) {
      final pos = a.at(now);
      final dir = (a.to - a.from);
      final ang = math.atan2(dir.dy, dir.dx);
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(ang);
      canvas.drawLine(
        const Offset(-26, 0),
        const Offset(10, 0),
        Paint()
          ..color = const Color(0xFF8B5A2B)
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round,
      );
      final head = Path()
        ..moveTo(20, 0)
        ..lineTo(8, -5)
        ..lineTo(8, 5)
        ..close();
      canvas.drawPath(head, Paint()..color = const Color(0xFF5B6B7A));
      canvas.restore();
    }

    // Konbo a.
    if (streak >= 3) {
      final tp = TextPainter(
        text: TextSpan(
          text: '🔥 x$streak',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w900,
            color: Colors.white,
            shadows: [Shadow(color: Colors.black45, blurRadius: 6)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(16, size.height - 92));
    }
  }

  void _cloud(Canvas canvas, Offset c, double scale) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.92);
    canvas.drawOval(
      Rect.fromCenter(center: c, width: 118 * scale, height: 44 * scale),
      paint,
    );
    canvas.drawCircle(c + Offset(-30 * scale, 4 * scale), 24 * scale, paint);
    canvas.drawCircle(c + Offset(6 * scale, -12 * scale), 30 * scale, paint);
    canvas.drawCircle(c + Offset(38 * scale, 2 * scale), 22 * scale, paint);
  }

  void _balloon(
    Canvas canvas,
    Offset center,
    double radius,
    Color color,
    int points,
  ) {
    final rect = Rect.fromCenter(
      center: center,
      width: radius * 1.72,
      height: radius * 2.05,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          colors: [
            Color.lerp(color, Colors.white, 0.45)!,
            color,
            Color.lerp(color, Colors.black, 0.18)!,
          ],
        ).createShader(rect),
    );
    // Ti ne anba + fisèl la.
    final knot = Path()
      ..moveTo(center.dx - 4, center.dy + radius * 1.02)
      ..lineTo(center.dx + 4, center.dy + radius * 1.02)
      ..lineTo(center.dx, center.dy + radius * 1.22)
      ..close();
    canvas.drawPath(knot, Paint()..color = color);
    final string = Path()
      ..moveTo(center.dx, center.dy + radius * 1.22)
      ..quadraticBezierTo(
        center.dx + 7,
        center.dy + radius * 1.55,
        center.dx - 2,
        center.dy + radius * 1.9,
      );
    canvas.drawPath(
      string,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    // Refle a.
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(-radius * 0.34, -radius * 0.42),
        width: radius * 0.42,
        height: radius * 0.62,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.55),
    );
    // Figi souri a.
    final face = Paint()..color = Colors.white;
    canvas.drawCircle(
      center + Offset(-radius * 0.3, -radius * 0.08),
      2.6,
      face,
    );
    canvas.drawCircle(center + Offset(radius * 0.3, -radius * 0.08), 2.6, face);
    canvas.drawArc(
      Rect.fromCenter(
        center: center + Offset(0, radius * 0.08),
        width: radius * 0.85,
        height: radius * 0.7,
      ),
      0.25,
      math.pi - 0.5,
      false,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round,
    );
    if (points > 1) {
      final tp = TextPainter(
        text: TextSpan(
          text: '$points',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w900,
            color: Colors.white,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, center + Offset(-tp.width / 2, radius * 0.52));
    }
  }

  void _archer(Canvas canvas, Offset base, double angle) {
    // Kò a.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: base + const Offset(0, 26),
          width: 34,
          height: 40,
        ),
        const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFF1E7A5A),
    );
    canvas.drawRect(
      Rect.fromCenter(center: base + const Offset(0, 40), width: 34, height: 7),
      Paint()..color = _gold,
    );
    // Tèt la + chapo a.
    canvas.drawCircle(
      base + const Offset(0, -2),
      15,
      Paint()..color = const Color(0xFFFFD9B3),
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: base + const Offset(0, -6),
        width: 40,
        height: 26,
      ),
      math.pi,
      math.pi,
      true,
      Paint()..color = const Color(0xFF1E7A5A),
    );
    final face = Paint()..color = const Color(0xFF333333);
    canvas.drawCircle(base + const Offset(-5, -2), 1.8, face);
    canvas.drawCircle(base + const Offset(5, -2), 1.8, face);
    canvas.drawArc(
      Rect.fromCenter(center: base + const Offset(0, 2), width: 14, height: 10),
      0.3,
      math.pi - 0.6,
      false,
      Paint()
        ..color = const Color(0xFF333333)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round,
    );
    // Ak la, li vire selon vise a.
    canvas.save();
    canvas.translate(base.dx, base.dy - 6);
    canvas.rotate(angle + math.pi / 2);
    final bow = Path()
      ..moveTo(-34, 16)
      ..quadraticBezierTo(0, -22, 34, 16);
    canvas.drawPath(
      bow,
      Paint()
        ..color = const Color(0xFF8B5A2B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawLine(
      const Offset(-34, 16),
      const Offset(34, 16),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..strokeWidth = 1.6,
    );
    // Flèch pare a.
    canvas.drawLine(
      const Offset(0, 16),
      const Offset(0, -30),
      Paint()
        ..color = const Color(0xFF8B5A2B)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    final head = Path()
      ..moveTo(0, -40)
      ..lineTo(-5, -28)
      ..lineTo(5, -28)
      ..close();
    canvas.drawPath(head, Paint()..color = const Color(0xFF5B6B7A));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => true;
}

/// Vrè logo Flèch Pete Balon an: balon lò + flèch desine.
class BalonLogo extends StatelessWidget {
  const BalonLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 46,
      height: 46,
      child: CustomPaint(painter: _BalonLogoPainter()),
    );
  }
}

class _BalonLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.42, size.height * 0.42);
    final rect = Rect.fromCenter(center: center, width: 30, height: 36);
    canvas.drawOval(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-0.35, -0.4),
          colors: [Color(0xFFFFE3A3), _gold, Color(0xFFE8A93D)],
        ).createShader(rect),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: center + const Offset(-6, -8),
        width: 8,
        height: 12,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.6),
    );
    // Flèch la k ap antre nan balon an.
    canvas.drawLine(
      Offset(size.width * 0.98, size.height * 0.06),
      center + const Offset(8, -4),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round,
    );
    final head = Path()
      ..moveTo(center.dx + 2, center.dy - 2)
      ..lineTo(center.dx + 13, center.dy - 10)
      ..lineTo(center.dx + 12, center.dy + 3)
      ..close();
    canvas.drawPath(head, Paint()..color = Colors.white);
    // Fisèl la.
    final string = Path()
      ..moveTo(center.dx, center.dy + 19)
      ..quadraticBezierTo(
        center.dx + 6,
        center.dy + 26,
        center.dx - 2,
        center.dy + 33,
      );
    canvas.drawPath(
      string,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
  }

  @override
  bool shouldRepaint(_BalonLogoPainter old) => false;
}
