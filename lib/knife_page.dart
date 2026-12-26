import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'emoji_3d.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'ken_log.dart';
import 'knife_service.dart';

/// Knife Hit: menm konsepsyon ak demo Kendy a apwouve a, san
/// chanje anyen. Meni òganize san opsyon nivo (Expert + Rapide
/// fiks), wou bwa pi piti k ap vire ak 8 kawòt, chak moun 8 kouto
/// sèlman, kouto yo lwen wou a, tou pa lòt san reta, delè
/// 1 minit, son + vibrasyon. Tout valide sou sèvè a, 0 local,
/// 0 demo. Chak jwè wè pwòp kouto l ANBA, advèsè a ANLÈ.
const _teal = Color(0xFF1FB6A6);
const _coral = Color(0xFFF06449);
const _amber = Color(0xFFFFB020);
const _orange = Color(0xFFF97316);

class KnifeLogo extends StatelessWidget {
  const KnifeLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: const Color(0xFF2A1638),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.black.withValues(alpha: 0.10)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 6,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: CustomPaint(painter: _KnifeLogoPainter()),
    );
  }
}

class _KnifeLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2 + 3);
    canvas.drawCircle(c, 13, Paint()..color = const Color(0xFF8A5A2B));
    canvas.drawCircle(c, 10.5, Paint()..color = const Color(0xFFD9A45B));
    canvas.drawCircle(
      c,
      6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0xFFB07C3F),
    );
    // Kawòt anlè adwat.
    canvas.save();
    canvas.translate(c.dx + 10, c.dy - 10);
    canvas.rotate(0.7);
    final carrot = Path()
      ..moveTo(-3, 0)
      ..lineTo(3, 0)
      ..lineTo(0, 9)
      ..close();
    canvas.drawPath(carrot, Paint()..color = _orange);
    canvas.drawCircle(
        const Offset(0, -2), 2.6, Paint()..color = const Color(0xFF22A06B));
    canvas.restore();
    // Kouto anba, pwent anlè.
    canvas.save();
    canvas.translate(c.dx - 8, c.dy + 12);
    canvas.rotate(-0.5);
    drawKnife(canvas, 20, _teal);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Desine yon kouto: orijin nan pwent lam la, lam la desann
/// (direksyon +y), manch la anba. [length] longè total la.
void drawKnife(Canvas canvas, double length, Color handle) {
  final blade = length * 0.58;
  final w = length * 0.085;
  final bladePath = Path()
    ..moveTo(0, 0)
    ..quadraticBezierTo(w, blade * 0.35, w * 0.72, blade)
    ..lineTo(-w * 0.72, blade)
    ..quadraticBezierTo(-w, blade * 0.35, 0, 0)
    ..close();
  canvas.drawPath(
    bladePath,
    Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFFF4F7FA), Color(0xFFB9C6D4), Color(0xFFE8EEF4)],
      ).createShader(Rect.fromLTWH(-w, 0, w * 2, blade)),
  );
  canvas.drawLine(
    Offset(0, blade * 0.12),
    Offset(0, blade * 0.92),
    Paint()
      ..color = const Color(0xFF8FA3B8).withValues(alpha: 0.7)
      ..strokeWidth = 1,
  );
  // Gad an lò.
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(-w * 1.5, blade, w * 3, length * 0.055),
      const Radius.circular(2),
    ),
    Paint()..color = const Color(0xFFD9A441),
  );
  // Manch koulè ak bag.
  final handleTop = blade + length * 0.055;
  final handleH = length - handleTop;
  canvas.drawRRect(
    RRect.fromRectAndRadius(
      Rect.fromLTWH(-w * 0.95, handleTop, w * 1.9, handleH),
      Radius.circular(w),
    ),
    Paint()..color = handle,
  );
  for (var i = 1; i <= 3; i++) {
    final y = handleTop + handleH * i / 4;
    canvas.drawLine(
      Offset(-w * 0.95, y),
      Offset(w * 0.95, y),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.28)
        ..strokeWidth = 1.4,
    );
  }
  canvas.drawCircle(
    Offset(0, length - 1),
    w * 0.8,
    Paint()..color = const Color(0xFFD9A441),
  );
}

/// Jewometri arèn nan, menm pwopòsyon ak konsepsyon Kendy a:
/// wou pi piti, kouto pare yo lwen wou a, pwent yo vè wou a.
class KnifeArenaGeometry {
  KnifeArenaGeometry._();

  static const double arenaHeight = 448;
  static const double knifeLength = 62;

  /// Wou a pi piti pase Build #59 la (0.295 -> 0.235).
  static double wheelRadius(Size size) =>
      math.min(size.width, size.height) * 0.235;

  /// Distans sant -> pwent kouto pare a. Espas ant pwent la ak
  /// bò wou a depase yon longè kouto: pa pre menm.
  static double readyTipDistance(double radius) => radius + knifeLength * 1.05;

  /// drawKnife: orijin nan pwent la, kò a desann (+y).
  /// Kouto anba a: pwent anlè vè wou a, manch anba -> wotasyon 0.
  /// Kouto anlè a: pwent anba vè wou a, manch anlè -> wotasyon pi.
  static double knifeRotation({required bool mine}) => mine ? 0 : math.pi;
}

/// Gwo bouton lanse a: tout lajè a, etikèt la toujou vizib,
/// zòn touche a pa janm sere pa lis kouto yo.
class KnifeThrowButton extends StatelessWidget {
  const KnifeThrowButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      key: const ValueKey('knife-throw-button'),
      width: double.infinity,
      height: 64,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.cut_rounded, size: 24),
        label: Text(
          label,
          maxLines: 1,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.6,
          ),
        ),
        style: FilledButton.styleFrom(
          backgroundColor: _amber,
          foregroundColor: const Color(0xFF2A1602),
          disabledBackgroundColor: _amber.withValues(alpha: 0.35),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
      ),
    );
  }
}

class KnifeTable extends StatefulWidget {
  const KnifeTable({
    super.key,
    required this.dark,
    required this.session,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
    this.initialState,
    this.nowOverride,
  });

  final bool dark;
  final GameSession session;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  /// Tès widget sèlman: eta inisyal + revèy fo pou kont a rebou
  /// a (3 -> 2 -> 1 -> disparèt). Nan pwodiksyon yo rete null,
  /// eta a vini sou sèvè a jan l te ye a.
  @visibleForTesting
  final KnifeState? initialState;
  @visibleForTesting
  final DateTime Function()? nowOverride;

  @override
  State<KnifeTable> createState() => _KnifeTableState();
}

class _KnifeTableState extends State<KnifeTable>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  KnifeState? _state;
  bool _busy = false;
  int _appliedSeq = -1;
  Duration _clockOffset = Duration.zero;
  Timer? _ticker;
  int? _lastCountdown;
  final ValueNotifier<int> _frame = ValueNotifier<int>(0);
  final ValueNotifier<int> _second = ValueNotifier<int>(0);
  Timer? _bannerTimer;
  String? _banner;
  bool _finishSent = false;
  StreamSubscription<GameSession?>? _sessionSub;
  StreamSubscription<Map<String, dynamic>?>? _profileSub;
  String _profileName = '';
  String? _profilePhoto;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;

  late final AnimationController _flight;
  late final AnimationController _pulse;
  bool _flightMine = true;
  // Lanse enstantane: vòl la kòmanse menm moman peze a (oswa menm
  // moman evènman realtime advèsè a), san tann repons sèvè a.
  // Efè yo (kawòt/clash/plante) tann eta sèvè a, ki rete otorite.
  bool _optimisticFlight = false;
  bool _throwing = false;
  bool _hideLastKnife = false;
  bool _clashFall = false;
  int? _popupCarrot;

  String Function(String) get t => AppSettings.instance.t;

  /// Non anrejistre yo sèlman, okenn « Vous » janm.
  String get _me {
    if (_profileName.trim().isNotEmpty) return _profileName.trim();
    final passed = widget.myName.trim();
    return passed.isEmpty ? 'Ken Messenger' : passed;
  }

  String get _other {
    final passed = widget.otherName.trim();
    return passed.isEmpty ? 'Ken Messenger' : passed;
  }

  String? get _myPhoto => (_profilePhoto != null && _profilePhoto!.isNotEmpty)
      ? _profilePhoto
      : widget.myPhotoUrl;

  DateTime get _now =>
      widget.nowOverride?.call().toUtc() ??
      DateTime.now().toUtc().add(_clockOffset);

  @override
  void initState() {
    super.initState();
    _flight = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    );
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addObserver(this);
    final injected = widget.initialState;
    if (injected != null) {
      // Tès widget sèlman: eta a deja la, okenn apèl sèvè.
      _state = injected;
      _appliedSeq = injected.seq;
      _lastCountdown = _countdown(injected);
    } else {
      _profileSub = AuthService.instance.myProfileStream().listen((profile) {
        if (!mounted || profile == null) return;
        setState(() {
          _profileName = (profile['display_name'] ?? '').toString();
          _profilePhoto = profile['photo_url']?.toString();
        });
      });
      _refresh();
      _sessionSub = GameService.instance
          .sessionStream(widget.session.conversationId)
          .listen((s) {
        if (s == null || s.id != widget.session.id) return;
        final sig = '${s.status}|${s.turnId}|${s.updatedAt}';
        if (sig != _lastSig) {
          _lastSig = sig;
          // Advèsè a fèk lanse: tou a retounen ban mwen (oswa pati
          // a fini) — vòl li a kòmanse touswit sou evènman realtime
          // la, san tann dezyèm apèl knife_view la.
          final st = _state;
          final myId = st == null
              ? null
              : (st.iAmX ? widget.session.xPlayerId : widget.session.oPlayerId);
          if (st != null &&
              st.isActive &&
              !st.myTurn &&
              _countdown(st) == null &&
              !_flight.isAnimating &&
              !_throwing &&
              (s.turnId == myId || s.status == 'finished')) {
            _startFlight(false);
          }
          _refresh();
        }
      });
    }
    // Wou a vire fluide san rebati tout ekran an (vag 3): frame
    // lan repaint arèn nan sèlman, segond lan mete revèy la ajou
    // 1 fwa pa segond. Header/skor/bouton pa rebati 60 fwa/s.
    _ticker = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!mounted) return;
      final st = _state;
      if (st == null || !st.isActive) return;
      _frame.value++;
      final sec = _secondsLeft(st);
      if (sec != _second.value) _second.value = sec;
      // Kont a rebou a: rebati arèn nan yon sèl fwa pa tranzisyon
      // (3 -> 2 -> 1 -> fini), sinon overlay a ak bouton LANCER a
      // jele sou premye valè yo (regresyon vag 3, Build #68).
      // Pandan pati a menm, okenn rebati: frame lan repaint sèlman.
      final cd = _countdown(st);
      if (cd != _lastCountdown) {
        _lastCountdown = cd;
        setState(() {});
      }
      final deadline = st.deadline;
      if (deadline != null && !_finishSent && !_now.isBefore(deadline)) {
        _finishSent = true;
        unawaited(_call(() => KnifeService.instance.finish(widget.session.id)));
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _bannerTimer?.cancel();
    _sessionSub?.cancel();
    _profileSub?.cancel();
    _frame.dispose();
    _second.dispose();
    _flight.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _fx({int strength = 1}) => GameFx.play(strength: strength);

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await KnifeService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      // Pa janm silans: tras la rete, eta a rete jan l te ye a.
      logError('knife_view', e);
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  Future<void> _call(Future<KnifeState> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final st = await action();
      if (mounted) _applyState(st);
    } catch (e) {
      // Erè a parèt klè devan moun lan, pa janm silans: bouton
      // an pa janm mò san eksplikasyon (koreksyon lanse 2026-12-19).
      logError('knife_action', e);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('error'))),
        );
        _refresh();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _startFlight(bool mine) {
    _flightMine = mine;
    _optimisticFlight = true;
    _hideLastKnife = true;
    _clashFall = false;
    _popupCarrot = null;
    _fx(strength: 1); // son lanse a, menm moman an
    _flight.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      final st = _state;
      // Eta sèvè a deja rive: efè yo kounya. Sinon _applyState
      // ap fè yo lè l rive, san relanse vòl la.
      if (_optimisticFlight &&
          st != null &&
          st.seq > _flightSeq &&
          (st.lastEvent == 'planted' ||
              st.lastEvent == 'carrot' ||
              st.lastEvent == 'clash')) {
        _optimisticFlight = false;
        _throwEffects(st);
      } else {
        setState(() => _hideLastKnife = false);
      }
    });
  }

  int _flightSeq = -1;

  void _throwEffects(KnifeState st) {
    setState(() {
      _hideLastKnife = false;
      if (st.lastEvent == 'clash') _clashFall = true;
      if (st.lastEvent == 'carrot') _popupCarrot = st.lastCarrot;
    });
    if (st.lastEvent == 'carrot') {
      _fx(strength: 3); // kawòt +10
      _showBanner(
        '${_flightMine ? _me : _other} · +${KnifeRules.carrotPoints}',
      );
    } else if (st.lastEvent == 'clash') {
      _fx(strength: 3); // metal kouto kont kouto
      Timer(const Duration(milliseconds: 120), () => _fx(strength: 3));
      _showBanner(t('knifeClash'));
    } else {
      _fx(strength: 2); // kouto plante nan bwa a
    }
    Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _clashFall = false;
          _popupCarrot = null;
        });
      }
    });
  }

  /// Peze LANCER / arèn: kouto a vole ENSTANTANEMAN, demann sèvè
  /// a ale an paralèl ak moman peze a. Sèvè a rete otorite sou
  /// rezilta a; erè a parèt klè, pa janm silans.
  Future<void> _onThrowPressed() async {
    if (_throwing || _busy || _flight.isAnimating) return;
    final pressedAtMs = _now.millisecondsSinceEpoch;
    _flightSeq = _appliedSeq;
    setState(() => _throwing = true);
    _startFlight(true);
    try {
      final st = await KnifeService.instance
          .throwKnife(widget.session.id, pressedAtMs: pressedAtMs);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('knife_throw', e);
      _optimisticFlight = false;
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(t('error'))),
        );
        _refresh();
      }
    } finally {
      if (mounted) setState(() => _throwing = false);
    }
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _banner = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1900), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  void _applyState(KnifeState st) {
    if (st.seq < _appliedSeq) return;
    final first = _appliedSeq < 0;
    final isNew = st.seq > _appliedSeq;
    _appliedSeq = st.seq;
    _clockOffset = st.serverNow.difference(DateTime.now().toUtc());
    if (!st.isActive) _finishSent = false;
    setState(() => _state = st);
    if (first || !isNew) return;

    switch (st.lastEvent) {
      case 'planted':
      case 'carrot':
      case 'clash':
        _flightMine = st.lastByX == st.iAmX;
        if (_optimisticFlight) {
          // Vòl la te deja kòmanse nan moman peze a / realtime la:
          // pa relanse l, pa double son an. Si vòl la fini deja,
          // efè yo touswit; sinon fen vòl la ap fè yo.
          _hideLastKnife = st.lastEvent != 'clash' && _flight.isAnimating;
          if (!_flight.isAnimating) {
            _optimisticFlight = false;
            _throwEffects(st);
          }
        } else {
          _flightSeq = _appliedSeq - 1;
          _startFlight(_flightMine);
        }
      case 'time_up':
        _fx(strength: 2);
        _showBanner(t('knifeTimeUp'));
      case 'done':
        _fx(strength: 3);
    }
  }

  double _wheelAngle(KnifeState st) {
    final started = st.startedAt;
    if (started == null) return st.startAngle;
    final at = _now.isBefore(started) ? started : _now;
    return KnifeRules.wheelAngleAt(
      startAngle: st.startAngle,
      startedAt: started,
      at: at,
    );
  }

  int _secondsLeft(KnifeState st) {
    final deadline = st.deadline;
    if (deadline == null) return KnifeRules.durationSeconds;
    final ms = deadline.difference(_now).inMilliseconds;
    if (ms <= 0) return 0;
    return (ms / 1000).ceil();
  }

  int? _countdown(KnifeState st) {
    final started = st.startedAt;
    if (started == null || !st.isActive) return null;
    final ms = started.difference(_now).inMilliseconds;
    if (ms <= 0) return null;
    return (ms / 1000).ceil();
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    if (st == null) {
      return const SizedBox(
        height: 420,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2A1638), Color(0xFF1B0F26), Color(0xFF120A1C)],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      clipBehavior: Clip.antiAlias,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(st.isMenu),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
        builder: (context, v, child) => Opacity(
          opacity: v,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - v)),
            child: child,
          ),
        ),
        child: st.isMenu ? _buildMenu(st) : _buildArena(st),
      ),
    );
  }

  // ---- Meni òganize a, jan konsepsyon an ----
  Widget _buildMenu(KnifeState st) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        children: [
          Text(
            'KNIFE HIT',
            style: TextStyle(
              fontSize: 30,
              fontWeight: FontWeight.w900,
              letterSpacing: 2,
              color: _amber,
              shadows: [
                Shadow(
                  color: _orange.withValues(alpha: 0.65),
                  blurRadius: 18,
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            t('knifeAim'),
            style: const TextStyle(color: Color(0xFFCDBFE0), fontSize: 14),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _menuPlayer(_me, _myPhoto, _teal),
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _amber, width: 2),
                ),
                child: const Text(
                  'VS',
                  style: TextStyle(
                    color: _amber,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
              ),
              LiveGamePhotoBuilder(
                session: widget.session,
                fallbackUrl: widget.otherPhotoUrl,
                builder: (photo) => _menuPlayer(_other, photo, _coral),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              _chip(Icons.timer_rounded, t('knifeMinute')),
              _chip(null, t('knifeCarrotsChip')),
              _chip(Icons.cut_rounded, t('knifeEach')),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _rule('🥕', t('knifeRuleCarrot')),
                _rule('🎯', t('knifeRuleMiss')),
                _rule('⚡', t('knifeRuleClash')),
                _rule('🏆', t('knifeRuleEight')),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                  child: _toggle(t('knifeSound'), GameFx.sound.value, (v) {
                setState(() => GameFx.sound.value = v);
              })),
              const SizedBox(width: 10),
              Expanded(
                  child:
                      _toggle(t('knifeVibration'), GameFx.vibrate.value, (v) {
                setState(() => GameFx.vibrate.value = v);
              })),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 52,
            child: FilledButton.icon(
              onPressed: _busy || st.iAmReady
                  ? null
                  : () => _call(
                        () => KnifeService.instance.ready(widget.session.id),
                      ),
              icon: const Icon(Icons.play_arrow_rounded, size: 26),
              label: Text(
                st.iAmReady ? t('knifeWaitingReady') : t('knifePlay'),
                style: const TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _amber,
                foregroundColor: const Color(0xFF2A1602),
                disabledBackgroundColor: _amber.withValues(alpha: 0.45),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
            ),
          ),
          if (st.otherReady && !st.iAmReady) ...[
            const SizedBox(height: 10),
            Text(
              t('knifeReadyOther').replaceAll('{name}', _other),
              style: const TextStyle(color: _teal, fontWeight: FontWeight.w700),
            ),
          ],
        ],
      ),
    );
  }

  Widget _menuPlayer(String name, String? photo, Color color) {
    return Expanded(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: color, width: 2.5),
            ),
            child: _avatar(photo, name, 46, color),
          ),
          const SizedBox(height: 5),
          Text(
            name.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }

  Widget _avatar(String? url, String name, double size, Color color) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: color.withValues(alpha: 0.85),
      child: has
          ? ClipOval(
              child: CachedNetImage(
                url: url,
                width: size,
                height: size,
                cacheWidth: (size * 3).round(),
              ),
            )
          : Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: TextStyle(
                fontSize: size * 0.4,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
    );
  }

  Widget _chip(IconData? icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: _amber),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _rule(String emoji, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          KenEmoji3D(emoji, size: 19),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFFE7DEF2),
                fontSize: 12.5,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: Colors.white,
            activeTrackColor: _teal,
          ),
        ],
      ),
    );
  }

  // ---- Arèn nan ----
  Widget _buildArena(KnifeState st) {
    final countdown = _countdown(st);
    final canThrow = st.isActive &&
        st.myTurn &&
        countdown == null &&
        st.myLeft > 0 &&
        !_busy &&
        !_throwing &&
        !_flight.isAnimating;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
          child: ValueListenableBuilder<int>(
            valueListenable: _second,
            builder: (context, _, __) => Row(
              children: [
                _scoreCard(_me, _myPhoto, st.myScore, st.myLeft, _teal,
                    st.myTurn && st.isActive),
                _timerRing(_secondsLeft(st), st),
                LiveGamePhotoBuilder(
                  session: widget.session,
                  fallbackUrl: widget.otherPhotoUrl,
                  builder: (photo) => _scoreCard(_other, photo, st.otherScore,
                      st.otherLeft, _coral, !st.myTurn && st.isActive),
                ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: KnifeArenaGeometry.arenaHeight,
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  key: const ValueKey('knife-arena-tap'),
                  behavior: HitTestBehavior.opaque,
                  onTap: canThrow ? _onThrowPressed : null,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([_flight, _pulse, _frame]),
                    builder: (context, _) => CustomPaint(
                      painter: _ArenaPainter(
                        state: st,
                        wheelAngle: _wheelAngle(st),
                        flight: _flight.value,
                        flightMine: _flightMine,
                        flying: _flight.isAnimating,
                        hideLastKnife: _hideLastKnife,
                        clashFall: _clashFall,
                        popupCarrot: _popupCarrot,
                        pulse: _pulse.value,
                      ),
                    ),
                  ),
                ),
              ),
              if (_banner != null)
                Positioned(
                  top: 8,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(999),
                        border:
                            Border.all(color: _amber.withValues(alpha: 0.7)),
                      ),
                      child: Text(
                        _banner!,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
              if (countdown != null)
                Positioned.fill(
                  child: Center(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _second,
                      builder: (context, _, __) {
                        final cd = _countdown(st);
                        return Text(
                          cd == null ? '' : '$cd',
                          style: TextStyle(
                            fontSize: 92,
                            fontWeight: FontWeight.w900,
                            color: _amber,
                            shadows: [
                              Shadow(
                                color: _orange.withValues(alpha: 0.8),
                                blurRadius: 30,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              if (st.finishedGame) _resultOverlay(st),
            ],
          ),
        ),
        if (!st.finishedGame) ...[
          Text(
            st.myTurn
                ? t('knifeYourTurn').replaceAll('{name}', _me)
                : t('knifeYourTurn').replaceAll('{name}', _other),
            style: TextStyle(
              color: st.myTurn ? _teal : const Color(0xFFCDBFE0),
              fontWeight: FontWeight.w800,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _stock(_me, st.myLeft, _teal)),
                    const SizedBox(width: 12),
                    Expanded(child: _stock(_other, st.otherLeft, _coral)),
                  ],
                ),
                const SizedBox(height: 10),
                KnifeThrowButton(
                  label: t('knifeThrow'),
                  onPressed: canThrow ? _onThrowPressed : null,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _scoreCard(String name, String? photo, int score, int left,
      Color color, bool activeTurn) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: activeTurn ? color : Colors.white.withValues(alpha: 0.10),
            width: activeTurn ? 2 : 1,
          ),
          boxShadow: activeTurn
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.35),
                    blurRadius: 14,
                  ),
                ]
              : null,
        ),
        child: Row(
          children: [
            _avatar(photo, name, 26, color),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 12.5,
                    ),
                  ),
                  Text(
                    '🥕 × ${score ~/ KnifeRules.carrotPoints}',
                    style: const TextStyle(
                      color: Color(0xFFCDBFE0),
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              '$score',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w900,
                fontSize: 20,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _timerRing(int seconds, KnifeState st) {
    final fraction = st.isActive ? seconds / KnifeRules.durationSeconds : 1.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Column(
        children: [
          SizedBox(
            width: 50,
            height: 50,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CircularProgressIndicator(
                  value: fraction.clamp(0.0, 1.0),
                  strokeWidth: 5,
                  backgroundColor: Colors.white.withValues(alpha: 0.12),
                  color: seconds <= 10 && st.isActive ? _coral : _amber,
                ),
                Text(
                  '0:${seconds.toString().padLeft(2, '0')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            t('knifeTime'),
            style: const TextStyle(
              color: Color(0xFFCDBFE0),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _stock(String name, int left, Color color) {
    return Column(
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < KnifeRules.knivesEach; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1),
                child: Icon(
                  Icons.cut_rounded,
                  size: 13,
                  color:
                      i < left ? color : Colors.white.withValues(alpha: 0.18),
                ),
              ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          '$left',
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 17,
          ),
        ),
      ],
    );
  }

  Widget _resultOverlay(KnifeState st) {
    final winner = st.effectiveWinnerIsMe;
    final title = winner == null
        ? t('knifeDraw')
        : winner
            ? t('knifeYouWin')
            : t('knifeYouLose');
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.45),
        alignment: Alignment.center,
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 28),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF3A1D52), Color(0xFF241233)],
            ),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _amber.withValues(alpha: 0.6)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(winner == false ? '💪' : '🏆',
                  style: const TextStyle(fontSize: 44)),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w900,
                  fontSize: 21,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${st.myScore} — ${st.otherScore}',
                style: const TextStyle(
                  color: _amber,
                  fontWeight: FontWeight.w900,
                  fontSize: 30,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArenaPainter extends CustomPainter {
  _ArenaPainter({
    required this.state,
    required this.wheelAngle,
    required this.flight,
    required this.flightMine,
    required this.flying,
    required this.hideLastKnife,
    required this.clashFall,
    required this.popupCarrot,
    required this.pulse,
  });

  final KnifeState state;
  final double wheelAngle;
  final double flight;
  final bool flightMine;
  final bool flying;
  final bool hideLastKnife;
  final bool clashFall;
  final int? popupCarrot;
  final double pulse;

  /// Chak jwè wè pwòp kouto l anba: si mwen se O, arèn nan vire 180°.
  double get _rot => state.iAmX ? 0 : math.pi;

  Offset _polar(Offset c, double r, double angle) =>
      c + Offset(math.cos(angle) * r, math.sin(angle) * r);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    // Wou a pi piti, jan Kendy mande a: espas la sere, risk reyèl.
    final r = KnifeArenaGeometry.wheelRadius(size);
    const knifeLen = KnifeArenaGeometry.knifeLength;

    // Limyè spot anlè a.
    final spot = Path()
      ..moveTo(c.dx - 26, 0)
      ..lineTo(c.dx + 26, 0)
      ..lineTo(c.dx + r * 1.25, c.dy + r * 0.4)
      ..lineTo(c.dx - r * 1.25, c.dy + r * 0.4)
      ..close();
    canvas.drawPath(
      spot,
      Paint()..color = Colors.white.withValues(alpha: 0.055),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(c.dx, c.dy + r + 58),
        width: r * 2.1,
        height: 26,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.35),
    );

    // Kawòt yo (anba wou a an pati, fèy yo deyò).
    for (var i = 0; i < KnifeRules.carrots; i++) {
      if (!state.carrotsLeft[i]) continue;
      final a = KnifeRules.carrotAngle(i) + wheelAngle + _rot;
      _drawCarrot(canvas, c, r, a);
    }

    // Wou bwa a: ekòs, gradyan, bag, fant, sant.
    canvas.drawCircle(c, r + 7, Paint()..color = const Color(0xFF5D3A17));
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFE3B26E), Color(0xFFC98F45), Color(0xFF9C6527)],
          stops: [0.0, 0.62, 1.0],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
    for (var i = 1; i <= 5; i++) {
      canvas.drawCircle(
        c,
        r * i / 6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = const Color(0xFF8A5A2B).withValues(alpha: 0.45),
      );
    }
    for (var i = 0; i < 7; i++) {
      final a = wheelAngle + _rot + i * 0.9;
      canvas.drawLine(
        _polar(c, r * 0.25, a),
        _polar(c, r * 0.92, a + 0.12),
        Paint()
          ..color = const Color(0xFF7A4E20).withValues(alpha: 0.5)
          ..strokeWidth = 1.4,
      );
    }
    canvas.drawCircle(c, 11, Paint()..color = const Color(0xFF8A5A2B));
    canvas.drawCircle(c, 5, Paint()..color = const Color(0xFF5D3A17));

    // Kouto plante yo, yo vire ak wou a.
    void planted(List<double> angles, Color color, bool mine) {
      for (final a in angles) {
        if (hideLastKnife &&
            state.lastAngle != null &&
            (a - state.lastAngle!).abs() < 0.0001 &&
            mine == (state.lastByX == state.iAmX)) {
          continue;
        }
        final view = a + wheelAngle + _rot;
        final tip = _polar(c, r - 16, view);
        canvas.save();
        canvas.translate(tip.dx, tip.dy);
        canvas.rotate(view - math.pi / 2);
        drawKnife(canvas, knifeLen, color);
        canvas.restore();
      }
    }

    planted(state.myKnives, _teal, true);
    planted(state.otherKnives, _coral, false);

    // +10 sou kawòt ki sot soti a.
    if (popupCarrot != null) {
      final a = KnifeRules.carrotAngle(popupCarrot!) + wheelAngle + _rot;
      final pos = _polar(c, r + 34, a);
      final tp = TextPainter(
        text: const TextSpan(
          text: '+10',
          style: TextStyle(
            color: _amber,
            fontWeight: FontWeight.w900,
            fontSize: 21,
            shadows: [Shadow(color: Colors.black54, blurRadius: 6)],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, pos - Offset(tp.width / 2, tp.height / 2));
    }

    // Kouto pare yo: lwen wou a, pa pre menm. Pa m anba, pa lòt anlè.
    if (state.isActive && !state.finishedGame) {
      if (state.myLeft > 0 && !(flying && flightMine)) {
        _readyKnife(canvas, c, r, knifeLen, mine: true);
      }
      if (state.otherLeft > 0 && !(flying && !flightMine)) {
        _readyKnife(canvas, c, r, knifeLen, mine: false);
      }
    }

    // Kouto k ap vole a.
    if (flying) {
      final from = _readyTip(c, r, knifeLen, mine: flightMine);
      final entry = flightMine ? math.pi / 2 : -math.pi / 2;
      final to = _polar(c, r - 16, entry);
      final pos = Offset.lerp(from, to, Curves.easeIn.transform(flight))!;
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(KnifeArenaGeometry.knifeRotation(mine: flightMine));
      drawKnife(canvas, knifeLen, flightMine ? _teal : _coral);
      canvas.restore();
    }

    // Kouto kont kouto: de yo tonbe.
    if (clashFall) {
      final entry = flightMine ? math.pi / 2 : -math.pi / 2;
      final base = _polar(c, r + 6, entry);
      for (final dir in [-1.0, 1.0]) {
        canvas.save();
        canvas.translate(base.dx + dir * 22, base.dy + (flightMine ? 26 : -26));
        canvas.rotate(
            dir * 0.9 + KnifeArenaGeometry.knifeRotation(mine: flightMine));
        drawKnife(canvas, knifeLen, dir < 0 ? _teal : _coral);
        canvas.restore();
      }
    }
  }

  Offset _readyTip(Offset c, double r, double knifeLen, {required bool mine}) {
    // Lwen wou a klè: pwent la a 1.22 longè kouto depi bò wou a.
    final dist = KnifeArenaGeometry.readyTipDistance(r);
    return Offset(c.dx, c.dy + (mine ? dist : -dist));
  }

  void _readyKnife(Canvas canvas, Offset c, double r, double knifeLen,
      {required bool mine}) {
    final tip = _readyTip(c, r, knifeLen, mine: mine);
    final active = state.myTurn == mine;
    if (active) {
      canvas.drawCircle(
        Offset(tip.dx, tip.dy + (mine ? knifeLen / 2 : -knifeLen / 2)),
        knifeLen * 0.62 + pulse * 5,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = (mine ? _teal : _coral).withValues(alpha: 0.55),
      );
    }
    canvas.save();
    canvas.translate(tip.dx, tip.dy);
    canvas.rotate(KnifeArenaGeometry.knifeRotation(mine: mine));
    drawKnife(canvas, knifeLen, mine ? _teal : _coral);
    canvas.restore();
  }

  void _drawCarrot(Canvas canvas, Offset c, double r, double angle) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(angle);
    // Kò kawòt la soti nan wou a, pwent anndan.
    final body = Path()
      ..moveTo(r - 18, 0)
      ..lineTo(r + 16, -8)
      ..quadraticBezierTo(r + 22, 0, r + 16, 8)
      ..close();
    canvas.drawPath(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFF9A3D), Color(0xFFF06414)],
        ).createShader(Rect.fromLTWH(r - 18, -9, 42, 18)),
    );
    canvas.drawLine(
      Offset(r + 4, -5),
      Offset(r + 4, 5),
      Paint()
        ..color = const Color(0xFFC24E0A).withValues(alpha: 0.7)
        ..strokeWidth = 2,
    );
    // Fèy vèt yo deyò.
    for (final da in [-0.45, 0.0, 0.45]) {
      canvas.save();
      canvas.translate(r + 19, 0);
      canvas.rotate(da);
      final leaf = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(9, -4, 17, 0)
        ..quadraticBezierTo(9, 4, 0, 0)
        ..close();
      canvas.drawPath(leaf, Paint()..color = const Color(0xFF22A06B));
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArenaPainter old) => true;
}
