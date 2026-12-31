import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'game_fx.dart';
import 'game_mic.dart';
import 'game_service.dart';
import 'katapilt_service.dart';
import 'ken_log.dart';
import 'screen_capture_service.dart';

/// Katapilt Kay anndan Ken Messenger: menm konsepsyon Kendy te
/// apwouve a — landscape plen ekran, antre dirèk nan batay la
/// apre envitasyon an (san lobby), tan reyèl san tou pa tou,
/// vize dous ak liy pwentiye aksesib, boulet rapid, boulet dife,
/// eksplozyon, pwoteksyon, anviwònman konplè, moun pi reyèl,
/// HUD Mikwo/Rekòmanse/Son/Kite anlè san bare tir yo, ikon
/// nòmal an sèk. Sèvè a deside chak tir; kliyan an anime.
class KatapiltLogo extends StatelessWidget {
  const KatapiltLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF7EC8F7), Color(0xFF3E9BE0)],
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: CustomPaint(painter: _KatapiltLogoPainter()),
    );
  }
}

class _KatapiltLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final wood = Paint()..color = const Color(0xFF8A4B21);
    final dark = Paint()..color = const Color(0xFF5E3312);
    // Tou a.
    canvas.drawRect(Rect.fromLTWH(6, 22, 13, 18), wood);
    canvas.drawRect(Rect.fromLTWH(27, 22, 13, 18), wood);
    canvas.drawRect(Rect.fromLTWH(6, 18, 13, 5), dark);
    canvas.drawRect(Rect.fromLTWH(27, 18, 13, 5), dark);
    // Katapilt + boulet an lè a.
    canvas.drawLine(
      const Offset(10, 18),
      const Offset(22, 8),
      Paint()
        ..color = const Color(0xFF5E3312)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      const Offset(27, 7),
      4.5,
      Paint()..color = const Color(0xFF2B2F36),
    );
    canvas.drawCircle(
      const Offset(25.5, 5.5),
      1.4,
      Paint()..color = Colors.white70,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Boulet la viv nan kowòdone KANONIK sèvè a (X agoch, O
/// adwat) depi startX jous impactX; ekran an se sèlman miwa
/// worldToScreenX la lè n ap desine l. Konsa toude telefòn yo
/// wè menm trajectoire a: soti devan katapilt tirè a, frape
/// devan kay advèsè a anvan.
class _Projectile {
  _Projectile({
    required this.kind,
    required this.byX,
    required this.angle,
    required this.power,
    required this.hpX,
    required this.hpO,
    this.targetHitX,
    this.targetHitY,
    double originDy = 0,
  }) {
    final origin = KatapiltRules.launchOrigin(byX, dy: originDy);
    x = origin.x;
    y = origin.y;
    final vel = KatapiltRules.velocity(byX, angle, power);
    vx = vel.vx;
    vy = vel.vy;
  }

  final String kind;

  /// Tirè a kanonik: true = X (agoch kanonik), false = O.
  final bool byX;
  final double angle;
  final double power;
  final List<double> hpX;
  final List<double> hpO;

  /// Pwen enpak sèvè a, kowòdone kanonik (hit_x brit la):
  /// eksplozyon an fèt egzakteman kote domaj la aplike a.
  double? targetHitX;
  double? targetHitY;
  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  double age = 0;
  bool done = false;
  double? hitX;
  double? hitY;
  double hitAge = 0;

  /// smokeTrail: pwen kanonik dèyè boulet la, miwa lè n desine.
  final List<Offset> trail = [];
}

/// Pousyè efondrèman an: ti nyaj tan k ap monte epi disparèt
/// lè yon blok tonbe chita sou sipò li.
class _Dust {
  _Dust(this.x, this.y, this.vx);
  final double x;
  final double y;
  final double vx;
  double age = 0;
}

class KatapiltTable extends StatefulWidget {
  const KatapiltTable({
    super.key,
    required this.session,
    required this.myName,
    required this.otherName,
    this.initialState,
    this.debugStateUpdates,
    this.onLeave,
    this.onRestart,
    this.onRematch,
    this.onOtherGames,
  });

  final GameSession session;
  final String myName;
  final String otherName;

  /// Tès widget sèlman: eta inisyal, okenn apèl sèvè.
  @visibleForTesting
  final KatapiltState? initialState;

  /// Tès widget sèlman: pouse nouvo eta sèvè simule (pendingImpact).
  @visibleForTesting
  final Stream<KatapiltState>? debugStateUpdates;
  final VoidCallback? onLeave;
  final VoidCallback? onRestart;
  final VoidCallback? onRematch;
  final VoidCallback? onOtherGames;

  @override
  State<KatapiltTable> createState() => _KatapiltTableState();
}

class _KatapiltTableState extends State<KatapiltTable>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  KatapiltState? _state;
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _appliedSeq = -1;
  int _animatedShotSeq = 0;
  String? _lastSig;
  StreamSubscription<GameSession?>? _sessionSub;
  Timer? _pollTimer;
  DateTime _lastPollAt = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastActivityAt = DateTime.now();
  bool _foreground = true;
  StreamSubscription<void>? _screenshotSub;
  Timer? _toastTimer;
  String? _toast;
  late final AnimationController _ticker;
  double _time = 0;
  Duration _lastTick = Duration.zero;
  final List<_Projectile> _projectiles = [];
  String _selected = 'normal';
  bool _aiming = false;
  Offset _aimStart = Offset.zero;
  Offset _aimPull = Offset.zero;
  DateTime _lastMyShot = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;

  // pendingImpact + plafon Dife + animasyon enpak/efondrèman.
  final KatapiltImpactGate _gate = KatapiltImpactGate();
  final KatapiltAmmoCap _ammoCap = KatapiltAmmoCap();
  StreamSubscription<KatapiltState>? _debugSub;
  double _displayPctX = 100;
  double _displayPctO = 100;
  final List<double> _fallDyX = List.filled(37, 0);
  final List<double> _fallDyO = List.filled(37, 0);
  final List<double> _fallVyX = List.filled(37, 0);
  final List<double> _fallVyO = List.filled(37, 0);
  bool _fallInit = false;
  final List<_Dust> _dust = [];
  double _shakeAge = 99;
  double _shakeAmp = 0;
  double _topDyMine = 0;
  double _topDyOther = 0;
  double? _finishAt;
  bool _finalFxDone = false;

  String get _myId {
    try {
      return GameService.instance.myId ?? widget.session.xPlayerId;
    } catch (_) {
      return widget.session.xPlayerId;
    }
  }

  String Function(String) get t => AppSettings.instance.t;
  bool get _iAmX => widget.session.xPlayerId == _myId;

  /// Ganyan efikas: sèvè a, oswa papòt defèt 2% la (kay la
  /// kraze ase, moun nan tonbe touche atè, defèt deklare menm
  /// si 2-3 blok rete a 1%).
  bool? _winnerIsMe(KatapiltState st) {
    if (st.winnerId != null) return st.winnerId == _myId;
    final loser = st.defeatSide;
    if (loser == null) return null;
    return loser != _iAmX;
  }

  // Mwen toujou agoch, advèsè a adwat, jan konsepsyon an ye a.
  Map<String, int> get _myAmmo => _iAmX ? _state!.ammoX : _state!.ammoO;
  int get _myShield => _iAmX ? _state!.shieldX : _state!.shieldO;

  bool get _inFlight => _projectiles.any((p) => !p.done);

  /// Desant katapilt/gèrye a pou yon bò kanonik, dapre wotè
  /// kay la apre efondrèman an.
  double _topDyFor(bool canonicalLeft) {
    final st = _state;
    if (st == null) return 0;
    return KatapiltRules.towerTopDy(canonicalLeft ? st.hpX : st.hpO);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Landscape plen ekran pandan batay la sèlman.
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _ticker =
        AnimationController(vsync: this, duration: const Duration(days: 1))
          ..addListener(_onTick)
          ..forward();
    final injected = widget.initialState;
    if (injected != null) {
      _state = _ammoCap.apply(injected);
      _appliedSeq = injected.seq;
      _animatedShotSeq = injected.lastShot?.seq ?? 0;
      _displayPctX = _state!.hpPct(true);
      _displayPctO = _state!.hpPct(false);
      _topDyMine = _topDyFor(_iAmX);
      _topDyOther = _topDyFor(!_iAmX);
      if (_state!.isEffectivelyFinished) _finishAt = 0;
      _debugSub = widget.debugStateUpdates?.listen(_applyState);
    } else {
      _refresh();
      // Polling sekou adaptatif (KatapiltPollPolicy): realtime
      // la rete prensipal (sessionStream anba a), polling la
      // 450 ms pandan echanj aktif la pou enpak advèsè a pa
      // rete tann 1,2 s, 2,8 s lè pati a kalm (Egress), poz
      // an aryèplan. Si yon evènman realtime pèdi, advèsè a
      // wè kanmenm boulet la (seq la deside).
      _pollTimer = Timer.periodic(KatapiltPollPolicy.tick, (_) {
        if (!mounted) return;
        final now = DateTime.now();
        if (KatapiltPollPolicy.shouldPoll(
          sinceLastPoll: now.difference(_lastPollAt),
          sinceActivity: now.difference(_lastActivityAt),
          inFlight: _inFlight,
          foreground: _foreground,
          active: _state == null || _state!.isActive,
        )) {
          _lastPollAt = now;
          _refresh();
        }
      });
      // Capture d'écran pandan batay la: ti toast diskre nan
      // kwen anlè a sèlman, pa gwo kat nan mitan teren an.
      _screenshotSub = ScreenCaptureService.instance.events.listen(
        (_) => _showToast(t('screenshotMine')),
        onError: (_) {},
      );
      _sessionSub = GameService.instance
          .sessionStream(widget.session.conversationId)
          .listen((s) {
        if (s == null || s.id != widget.session.id) return;
        final sig = '${s.status}|${s.updatedAt}';
        if (sig != _lastSig) {
          _lastSig = sig;
          _refresh();
        }
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionSub?.cancel();
    _pollTimer?.cancel();
    _screenshotSub?.cancel();
    _toastTimer?.cancel();
    _debugSub?.cancel();
    _ticker.dispose();
    // Retounen nan portrait nòmal app la.
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && widget.initialState == null) {
      _lastActivityAt = DateTime.now();
      _refresh();
    }
  }

  void _onTick() {
    final now = _ticker.lastElapsedDuration ?? Duration.zero;
    var dt = (now - _lastTick).inMicroseconds / 1e6;
    _lastTick = now;
    if (dt <= 0 || dt > 0.1) dt = 1 / 60;
    _time += dt;
    _shakeAge += dt;
    for (final p in _projectiles) {
      if (p.done) {
        p.hitAge += dt;
        continue;
      }
      p.age += dt;
      p.vy += KatapiltRules.gravity * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.trail.add(Offset(p.x, p.y));
      if (p.trail.length > 26) p.trail.removeAt(0);
      final hit = KatapiltRules.collide(
        p.x,
        p.y,
        13,
        hpLeft: p.hpX,
        hpRight: p.hpO,
      );
      // Enpak sèvè a gen priyorite: lè boulet la rive nan pwen
      // an (oswa pase l), eksplozyon an fèt la menm.
      final tx = p.targetHitX;
      final reachedTarget =
          tx != null && p.age > 0.15 && (p.byX ? p.x >= tx : p.x <= tx);
      if (hit != null ||
          reachedTarget ||
          p.x < -80 ||
          p.x > KatapiltRules.sceneW + 80 ||
          p.y > KatapiltRules.sceneH + 60) {
        p.done = true;
        p.hitX = reachedTarget ? tx : (hit?.x ?? p.x);
        p.hitY = reachedTarget ? (p.targetHitY ?? p.y) : (hit?.y ?? p.y);
        // t_impact: eksplozyon/debri (painter) + shake + son +
        // lage pendingImpact la (kraze/HP/fen) TOUT ansanm.
        _shakeAge = 0;
        _shakeAmp = p.kind == 'boom' ? 10 : (p.kind == 'fire' ? 7 : 4);
        GameFx.play(strength: p.kind == 'normal' ? 2 : 3);
        _releasePending();
      }
    }
    _projectiles.removeWhere((p) => p.done && p.hitAge > 1.25);
    // Sekirite: pending la pa janm rete kole si boulet la
    // disparèt oswa sèvè a pran twòp tan.
    if (_gate.hasPending &&
        (!_inFlight ||
            DateTime.now().difference(_gate.pendingSince!).inSeconds > 4)) {
      _releasePending();
    }
    _tickFall(dt);
    // HP lerp: pousantaj afiche a desann dousman apre enpak la.
    final st = _state;
    if (st != null) {
      final k = (dt * 3.2).clamp(0, 1).toDouble();
      _displayPctX += (st.hpPct(true) - _displayPctX) * k;
      _displayPctO += (st.hpPct(false) - _displayPctO) * k;
      // Katapilt/gèrye desann dousman ak wotè kay la.
      _topDyMine += (_topDyFor(_iAmX) - _topDyMine) * (dt * 2.4).clamp(0, 1);
      _topDyOther += (_topDyFor(!_iAmX) - _topDyOther) * (dt * 2.4).clamp(0, 1);
    }
    for (final d in _dust) {
      d.age += dt;
    }
    _dust.removeWhere((d) => d.age > 0.85);
    if (mounted) setState(() {});
  }

  /// Lage eta annatant la nan t_impact la.
  void _releasePending() {
    final pending = _gate.release();
    if (pending == null || !mounted) return;
    setState(() => _state = pending);
    _onDisplayedFinished(pending);
  }

  void _onDisplayedFinished(KatapiltState st) {
    if (st.isEffectivelyFinished && _finishAt == null) {
      _finishAt = _time;
      GameFx.play(strength: _winnerIsMe(st) == true ? 3 : 1);
      // Eksplozyon final sou kay pèdan an + lafimen (painter).
      if (!_finalFxDone && _winnerIsMe(st) != null) {
        _finalFxDone = true;
        final loserX = st.defeatSide ??
            (st.winnerId != widget.session.xPlayerId);
        final cx = KatapiltRules.towerCx(loserX);
        _shakeAge = 0;
        _shakeAmp = 12;
        for (var i = 0; i < 14; i++) {
          _dust.add(_Dust(
            KatapiltRules.worldToScreenX(cx + (i - 7) * 13, _iAmX),
            KatapiltRules.platformTop - 60 - (i % 4) * 42,
            (i - 7) * 6.0,
          ));
        }
      }
    }
    if (!st.isEffectivelyFinished) {
      _finishAt = null;
      _finalFxDone = false;
    }
  }

  /// Gravite efondrèman an: blok san sipò tonbe ak vitès,
  /// pousyè lè yo chita, katapilt la desann apre (topDy).
  void _tickFall(double dt) {
    final st = _state;
    if (st == null) return;
    void fall(
        List<double> hp, List<double> dy, List<double> vy, bool canonicalLeft) {
      final targets = KatapiltRules.settledDy(hp);
      final defs = KatapiltRules.blocks;
      for (var i = 0; i < defs.length; i++) {
        if (!_fallInit) {
          dy[i] = targets[i];
          continue;
        }
        if (targets[i] < dy[i] - 0.5) {
          dy[i] = targets[i]; // reset/Rekòmanse: remonte touswit
          vy[i] = 0;
        } else if (dy[i] < targets[i] - 0.5) {
          vy[i] += 1900 * dt;
          dy[i] += vy[i] * dt;
          if (dy[i] >= targets[i]) {
            dy[i] = targets[i];
            final landedHard = vy[i] > 260;
            vy[i] = 0;
            if (landedHard) {
              final bx =
                  KatapiltRules.blockScreenX(defs[i], canonicalLeft, _iAmX);
              final by = KatapiltRules.blockPos(defs[i], canonicalLeft).y +
                  dy[i] +
                  KatapiltRules.blockH;
              for (var j = 0; j < 4; j++) {
                _dust.add(_Dust(bx + 6 + j * 8, by - 3, (j - 1.5) * 22));
              }
              if (_shakeAmp < 3 || _shakeAge > 0.3) {
                _shakeAge = 0;
                _shakeAmp = 3;
              }
            }
          }
        } else {
          dy[i] = targets[i];
          vy[i] = 0;
        }
      }
    }

    fall(st.hpX, _fallDyX, _fallVyX, true);
    fall(st.hpO, _fallDyO, _fallVyO, false);
    _fallInit = true;
  }

  void _applyState(KatapiltState raw) {
    if (raw.seq < _appliedSeq) return;
    if (raw.seq > _appliedSeq) _lastActivityAt = DateTime.now();
    _appliedSeq = raw.seq;
    // Dife max 3 menm si sèvè a voye 4 (depase a sonje).
    final st = _ammoCap.apply(raw);
    final shot = st.lastShot;
    if (shot != null && shot.seq > _animatedShotSeq) {
      _animatedShotSeq = shot.seq;
      final byMe = shot.byX == _iAmX;
      // Tir pa m lan deja anime lokalman lè m lage dwèt la;
      // repons sèvè a ba l pwen enpak kanonik egzak la.
      if (byMe) {
        if (shot.hitX != null) {
          for (final p in _projectiles) {
            if (!p.done && p.byX == _iAmX && p.targetHitX == null) {
              p.targetHitX = shot.hitX;
              p.targetHitY = shot.hitY;
              break;
            }
          }
        }
      } else {
        // Advèsè a: boulet kanonik apati katapilt pa l la
        // (devan kay li), miwa a mete l adwat sou ekran mwen.
        // HP pre-tir la pou kolizyon an: eta afiche a, pa nouvo
        // HP domaje a (li rete annatant jous t_impact).
        final shown = _state;
        _projectiles.add(
          _Projectile(
            kind: shot.kind,
            byX: shot.byX,
            angle: shot.angle,
            power: shot.power,
            hpX: shown?.hpX ?? st.hpX,
            hpO: shown?.hpO ?? st.hpO,
            targetHitX: shot.hitX,
            targetHitY: shot.hitY,
            originDy: _topDyFor(shot.byX),
          ),
        );
        GameFx.play(strength: 1);
      }
    }
    if (!mounted) return;
    // pendingImpact: si boulet la nan lè a epi HP a desann,
    // nouvo HP/blok/fen an rete annatant jous t_impact la;
    // minisyon elatriye aplike touswit.
    final result = _gate.offer(_state, st, inFlight: _inFlight);
    if (result.reset) {
      _projectiles.clear();
      _dust.clear();
      _displayPctX = st.hpPct(true);
      _displayPctO = st.hpPct(false);
      _fallInit = false;
    }
    setState(() => _state = result.display);
    if (!result.held) _onDisplayedFinished(result.display);
  }

  /// Ti toast diskre nan kwen anlè adwat la, li disparèt pou
  /// kont li: erè tir ak capture d'écran, pa janm gwo kat
  /// nan mitan teren an, pa janm erè an silans.
  void _showToast(String message) {
    if (!mounted) return;
    _toastTimer?.cancel();
    setState(() => _toast = message);
    _toastTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _toast = null);
    });
  }

  String _shotErrorMessage(Object e) {
    final msg = e.toString();
    if (msg.contains('reloading')) return t('katapiltReloading');
    if (msg.contains('no_ammo')) return t('katapiltNoAmmo');
    return t('katapiltShotFailed');
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await KatapiltService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('katapilt_view', e);
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  ({double angle, double power})? get _aimShot {
    if (!_aiming) return null;
    // Rale dèyè/anba pou vize devan/anlè, jan konsepsyon an ye a.
    final pull = _aimPull;
    final len = pull.distance;
    if (len < 14) return null;
    final clamped =
        len > KatapiltRules.pullMax ? pull / len * KatapiltRules.pullMax : pull;
    final vel = -clamped * KatapiltRules.powerScale;
    final ang = math.atan2(-vel.dy, vel.dx);
    final power = clamped.distance / KatapiltRules.pullMax * 100;
    // Menm limit ak sèvè a (ang 6..82, fòs 5..100): anvan sa
    // vize a te ka bay 5,73° epi sèvè a te refize tir la
    // an silans (invalid_shot), kontè yo pa t janm chanje.
    return KatapiltRules.clampShot(ang * 180 / math.pi, power);
  }

  bool get _canShoot {
    if (_state == null ||
        !_state!.isActive ||
        _state!.defeatSide != null ||
        _busy) {
      return false;
    }
    if (DateTime.now().difference(_lastMyShot).inMilliseconds < 1000) {
      return false;
    }
    return (_myAmmo[_selected] ?? 0) > 0;
  }

  Future<void> _fire() async {
    final shot = _aimShot;
    _aiming = false;
    _aimPull = Offset.zero;
    if (shot == null || !_canShoot) {
      if (mounted) setState(() {});
      return;
    }
    _lastMyShot = DateTime.now();
    _lastActivityAt = _lastMyShot;
    final kind = _selected;
    // Animasyon touswit, sèvè a valide an paralèl.
    _projectiles.add(
      _Projectile(
        kind: kind,
        byX: _iAmX,
        angle: shot.angle,
        power: shot.power,
        hpX: List.of(_state!.hpX),
        hpO: List.of(_state!.hpO),
        originDy: _topDyMine,
      ),
    );
    GameFx.play(strength: 2);
    if ((_myAmmo[kind] ?? 0) <= 1 && kind != 'normal') {
      _selected = 'normal';
    }
    // Kontè a desann touswit sou ekran an; eta sèvè a (HP,
    // minisyon, blok, last_shot, seq) ranplase l lè l rive.
    setState(() => _state = _state!.withAmmoSpent(_iAmX, kind));
    if (widget.initialState != null) return;
    try {
      final st = await KatapiltService.instance.shoot(
        widget.session.id,
        kind,
        shot.angle,
        shot.power,
      );
      if (mounted) _applyState(st);
    } catch (e) {
      // Erè a pa janm vale an silans: log + mesaj klè pou
      // jwè a, epi refresh la remete vrè chif sèvè a.
      logError('katapilt_shoot', e);
      _showToast(_shotErrorMessage(e));
      _refresh();
    }
  }

  Future<void> _activateShield() async {
    if (_state == null || !_state!.isActive || _myShield <= 0 || _busy) {
      return;
    }
    GameFx.play(strength: 2);
    if (widget.initialState != null) return;
    setState(() => _busy = true);
    try {
      final st = await KatapiltService.instance.shield(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('katapilt_shield', e);
      _showToast(t('katapiltShotFailed'));
      _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmQuit() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('katapiltQuitTitle')),
        content: Text(t('katapiltQuitBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'stay'),
            child: Text(t('katapiltStay')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'other'),
            child: Text(t('katapiltOtherGames')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'quit'),
            child: Text(t('katapiltQuitYes')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'quit') widget.onLeave?.call();
    if (choice == 'other') widget.onOtherGames?.call();
  }

  Future<void> _confirmRestart() async {
    if (_state == null || !_state!.isActive) return;
    final ask = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('katapiltRestartTitle')),
        content: Text(t('katapiltRestartBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(t('katapiltStay')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(t('katapiltRestartAsk')),
          ),
        ],
      ),
    );
    if (ask != true || !mounted) return;
    if (widget.initialState != null) {
      setState(() => _state = _state!.withRestartRequest(_myId));
      return;
    }
    try {
      final st =
          await KatapiltService.instance.restartRequest(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('katapilt_restart_request', e);
      _refresh();
    }
  }

  Future<void> _respondRestart(bool accept) async {
    if (widget.initialState != null) {
      setState(() => _state = _state!.withRestartRequest(null));
      return;
    }
    try {
      final st = await KatapiltService.instance
          .restartRespond(widget.session.id, accept);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('katapilt_restart_respond', e);
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return Scaffold(
      backgroundColor: const Color(0xFF87CEEB),
      body: st == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final scale = math.min(
                  constraints.maxWidth / KatapiltRules.sceneW,
                  constraints.maxHeight / KatapiltRules.sceneH,
                );
                final sceneW = KatapiltRules.sceneW * scale;
                final sceneH = KatapiltRules.sceneH * scale;
                return Center(
                  child: SizedBox(
                    width: sceneW,
                    height: sceneH,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanStart: (d) {
                              if (!st.isActive) return;
                              _aiming = true;
                              _aimStart = d.localPosition / scale;
                              _aimPull = Offset.zero;
                              setState(() {});
                            },
                            onPanUpdate: (d) {
                              if (!_aiming) return;
                              _aimPull = d.localPosition / scale - _aimStart;
                              setState(() {});
                            },
                            onPanEnd: (_) => _fire(),
                            onPanCancel: () {
                              _aiming = false;
                              _aimPull = Offset.zero;
                              setState(() {});
                            },
                            child: CustomPaint(
                              painter: _KatapiltPainter(
                                state: st,
                                iAmX: _iAmX,
                                myName: widget.myName.isEmpty
                                    ? t('you')
                                    : widget.myName,
                                otherName: widget.otherName,
                                time: _time,
                                projectiles: _projectiles,
                                aimShot: _aimShot,
                                displayPctX: _displayPctX,
                                displayPctO: _displayPctO,
                                fallDyX: _fallDyX,
                                fallDyO: _fallDyO,
                                dust: _dust,
                                shake: _shakeAge < 0.38
                                    ? Offset(
                                        math.sin(_shakeAge * 90) *
                                            _shakeAmp *
                                            (1 - _shakeAge / 0.38),
                                        math.cos(_shakeAge * 115) *
                                            _shakeAmp *
                                            0.6 *
                                            (1 - _shakeAge / 0.38),
                                      )
                                    : Offset.zero,
                                topDyMine: _topDyMine,
                                topDyOther: _topDyOther,
                                finishT: _finishAt == null
                                    ? null
                                    : _time - _finishAt!,
                                winnerIsMe: _winnerIsMe(st),
                                labels: (
                                  ball: t('katapiltBall'),
                                  fire: t('katapiltFire'),
                                  boom: t('katapiltBoom'),
                                ),
                              ),
                            ),
                          ),
                        ),
                        // Zouti anlè nan mitan: Mikwo · Rekòmanse · Son · Kite.
                        Positioned(
                          top: 8 * scale,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: Container(
                              padding: EdgeInsets.symmetric(
                                horizontal: 14 * scale,
                                vertical: 8 * scale,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xCC1B2430),
                                borderRadius: BorderRadius.circular(20 * scale),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.6,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  _toolCircle(
                                    scale,
                                    label: t('katapiltMic'),
                                    // GameVoiceButton an gen gwosè fiks
                                    // 42px: san FittedBox la li te
                                    // depase sèk 52*scale la epi
                                    // sipèpoze Recommencer sou
                                    // telefòn (scale ~0,5).
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: GameVoiceButton(
                                        sessionId: widget.session.id,
                                        compact: true,
                                      ),
                                    ),
                                  ),
                                  _toolCircle(
                                    scale,
                                    label: t('katapiltRestart'),
                                    icon: Icons.restart_alt_rounded,
                                    onTap: _confirmRestart,
                                  ),
                                  ValueListenableBuilder<bool>(
                                    valueListenable: GameFx.sound,
                                    builder: (context, sound, _) => _toolCircle(
                                      scale,
                                      label: t('katapiltSound'),
                                      icon: sound
                                          ? Icons.volume_up_rounded
                                          : Icons.volume_off_rounded,
                                      onTap: () => GameFx.sound.value = !sound,
                                    ),
                                  ),
                                  _toolCircle(
                                    scale,
                                    label: t('katapiltQuit'),
                                    icon: Icons.grid_view_rounded,
                                    onTap: _confirmQuit,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        // Zam yo anba agoch: ikon nòmal an sèk + badj.
                        Positioned(
                          left: 14 * scale,
                          bottom: 18 * scale,
                          child: Container(
                            padding: EdgeInsets.fromLTRB(
                              16 * scale,
                              14 * scale,
                              4 * scale,
                              10 * scale,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xCC1B2430),
                              borderRadius: BorderRadius.circular(20 * scale),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                                width: 1.6,
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                _weaponCircle(
                                  scale,
                                  'normal',
                                  t('katapiltBall'),
                                  _myAmmo['normal'] ?? 0,
                                ),
                                _weaponCircle(
                                  scale,
                                  'fire',
                                  t('katapiltFire'),
                                  _myAmmo['fire'] ?? 0,
                                ),
                                _weaponCircle(
                                  scale,
                                  'boom',
                                  t('katapiltBoom'),
                                  _myAmmo['boom'] ?? 0,
                                ),
                                _weaponCircle(
                                  scale,
                                  'shield',
                                  t('katapiltShield'),
                                  _myShield,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (st.restartRequestedBy != null && st.isActive)
                          Positioned(
                            top: 112 * scale,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 22 * scale,
                                  vertical: 10 * scale,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE61B2430),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFF5C542),
                                    width: 2,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      st.restartRequestedBy == _myId
                                          ? t('katapiltRestartWaiting')
                                          : t('katapiltRestartOtherAsk'),
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 20 * scale,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    SizedBox(width: 16 * scale),
                                    if (st.restartRequestedBy == _myId)
                                      TextButton(
                                        onPressed: () => _respondRestart(false),
                                        child: Text(
                                          t('katapiltCancelRequest'),
                                        ),
                                      )
                                    else ...[
                                      FilledButton(
                                        onPressed: () => _respondRestart(true),
                                        child: Text(t('katapiltAccept')),
                                      ),
                                      SizedBox(width: 8 * scale),
                                      OutlinedButton(
                                        onPressed: () => _respondRestart(false),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.white,
                                        ),
                                        child: Text(t('katapiltRefuse')),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        if (_aimShot != null)
                          Positioned(
                            bottom: 96 * scale,
                            left: 0,
                            right: 0,
                            child: Center(
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 26 * scale,
                                  vertical: 10 * scale,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xE61B2430),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: const Color(0xFFF5C542),
                                    width: 2,
                                  ),
                                ),
                                child: Text(
                                  '${t('katapiltAngle')} ${_aimShot!.angle.round()}° · ${t('katapiltPower')} ${_aimShot!.power.round()}%',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 24 * scale,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (_toast != null)
                          Positioned(
                            top: 108 * scale,
                            right: 14 * scale,
                            child: Container(
                              constraints:
                                  BoxConstraints(maxWidth: 430 * scale),
                              padding: EdgeInsets.symmetric(
                                horizontal: 16 * scale,
                                vertical: 8 * scale,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xE61B2430),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1.2,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.info_outline_rounded,
                                    color: Colors.white,
                                    size: 18 * scale,
                                  ),
                                  SizedBox(width: 8 * scale),
                                  Flexible(
                                    child: Text(
                                      _toast!,
                                      maxLines: 2,
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 16 * scale,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (st.isEffectivelyFinished &&
                            (_finishAt == null || _time - _finishAt! > 1.95))
                          Positioned.fill(
                            child: Container(
                              color: Colors.black.withValues(alpha: 0.45),
                              child: Center(
                                child: Container(
                                  padding: EdgeInsets.all(28 * scale),
                                  decoration: BoxDecoration(
                                    color: const Color(0xF21B2430),
                                    borderRadius: BorderRadius.circular(
                                      24 * scale,
                                    ),
                                    border: Border.all(
                                      color: const Color(0xFFF5C542),
                                      width: 2,
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _winnerIsMe(st) == null
                                            ? t('katapiltDraw')
                                            : _winnerIsMe(st)!
                                                ? t('katapiltYouWin')
                                                : t('katapiltYouLose'),
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 40 * scale,
                                          fontWeight: FontWeight.w900,
                                        ),
                                      ),
                                      SizedBox(height: 18 * scale),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          FilledButton(
                                            onPressed: () =>
                                                widget.onRematch?.call(),
                                            child: Text(t('katapiltRematch')),
                                          ),
                                          SizedBox(width: 12 * scale),
                                          OutlinedButton(
                                            onPressed: () =>
                                                widget.onOtherGames?.call(),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: Colors.white,
                                            ),
                                            child: Text(
                                              t('katapiltOtherGames'),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _toolCircle(
    double scale, {
    required String label,
    IconData? icon,
    Widget? child,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 7 * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: const Color(0xE62B3442),
            shape: CircleBorder(
              side: BorderSide(
                color: Colors.white.withValues(alpha: 0.55),
                width: 1.6,
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox(
                width: 52 * scale,
                height: 52 * scale,
                child:
                    child ?? Icon(icon, color: Colors.white, size: 26 * scale),
              ),
            ),
          ),
          SizedBox(height: 3 * scale),
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 13 * scale,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }

  Widget _weaponCircle(double scale, String kind, String label, int count) {
    final selected = kind != 'shield' && _selected == kind;
    return Padding(
      padding: EdgeInsets.only(right: 12 * scale),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Material(
                color: const Color(0xE62B3442),
                shape: CircleBorder(
                  side: BorderSide(
                    color: selected
                        ? const Color(0xFFF5C542)
                        : Colors.white.withValues(alpha: 0.55),
                    width: selected ? 3.4 : 1.6,
                  ),
                ),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: count <= 0
                      ? null
                      : () {
                          if (kind == 'shield') {
                            _activateShield();
                          } else {
                            setState(() => _selected = kind);
                          }
                        },
                  child: SizedBox(
                    width: 72 * scale,
                    height: 72 * scale,
                    child: CustomPaint(painter: _WeaponIconPainter(kind)),
                  ),
                ),
              ),
              Positioned(
                top: -6 * scale,
                right: -4 * scale,
                child: Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: 7 * scale,
                    vertical: 2 * scale,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF5C542),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 15 * scale,
                      fontWeight: FontWeight.w900,
                      color: const Color(0xFF3A2A00),
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 4 * scale),
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: 14 * scale,
              fontWeight: FontWeight.w600,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 4)],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeaponIconPainter extends CustomPainter {
  _WeaponIconPainter(this.kind);
  final String kind;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width * 0.27;
    switch (kind) {
      case 'fire':
        final flame = Path()
          ..moveTo(c.dx, c.dy - r * 1.25)
          ..quadraticBezierTo(
            c.dx + r,
            c.dy - r * 0.2,
            c.dx + r * 0.72,
            c.dy + r * 0.55,
          )
          ..quadraticBezierTo(
            c.dx + r * 0.4,
            c.dy + r * 1.05,
            c.dx,
            c.dy + r * 1.05,
          )
          ..quadraticBezierTo(
            c.dx - r * 0.4,
            c.dy + r * 1.05,
            c.dx - r * 0.72,
            c.dy + r * 0.55,
          )
          ..quadraticBezierTo(c.dx - r, c.dy - r * 0.2, c.dx, c.dy - r * 1.25);
        canvas.drawPath(flame, Paint()..color = const Color(0xFFF97316));
        canvas.drawCircle(
          Offset(c.dx, c.dy + r * 0.45),
          r * 0.42,
          Paint()..color = const Color(0xFFFACC15),
        );
      case 'boom':
        canvas.drawCircle(c, r, Paint()..color = const Color(0xFF1F2430));
        canvas.drawCircle(
          Offset(c.dx - r * 0.35, c.dy - r * 0.35),
          r * 0.28,
          Paint()..color = Colors.white70,
        );
        final fuse = Paint()
          ..color = const Color(0xFFB45309)
          ..strokeWidth = size.width * 0.045
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round;
        canvas.drawArc(
          Rect.fromCircle(
            center: Offset(c.dx + r * 0.35, c.dy - r * 1.05),
            radius: r * 0.55,
          ),
          math.pi * 0.9,
          math.pi * 0.9,
          false,
          fuse,
        );
        final spark = Paint()
          ..color = const Color(0xFFF59E0B)
          ..strokeWidth = size.width * 0.04
          ..strokeCap = StrokeCap.round;
        final s = Offset(c.dx + r * 0.95, c.dy - r * 1.35);
        for (var i = 0; i < 6; i++) {
          final a = i * math.pi / 3;
          canvas.drawLine(
            s,
            s + Offset(math.cos(a), math.sin(a)) * r * 0.42,
            spark,
          );
        }
      case 'shield':
        final shield = Path()
          ..moveTo(c.dx, c.dy - r * 1.2)
          ..lineTo(c.dx + r * 0.95, c.dy - r * 0.75)
          ..quadraticBezierTo(
            c.dx + r * 0.95,
            c.dy + r * 0.45,
            c.dx,
            c.dy + r * 1.2,
          )
          ..quadraticBezierTo(
            c.dx - r * 0.95,
            c.dy + r * 0.45,
            c.dx - r * 0.95,
            c.dy - r * 0.75,
          )
          ..close();
        canvas.drawPath(shield, Paint()..color = const Color(0xFF38BDF8));
        final cross = Paint()..color = Colors.white;
        canvas.drawRect(
          Rect.fromCenter(center: c, width: r * 0.42, height: r * 1.35),
          cross,
        );
        canvas.drawRect(
          Rect.fromCenter(center: c, width: r * 1.15, height: r * 0.42),
          cross,
        );
      default:
        canvas.drawCircle(c, r, Paint()..color = const Color(0xFF2B2F36));
        canvas.drawCircle(
          Offset(c.dx - r * 0.35, c.dy - r * 0.35),
          r * 0.3,
          Paint()..color = Colors.white70,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _WeaponIconPainter old) => old.kind != kind;
}

/// Sèn batay la: menm anviwònman konplè ak konsepsyon an.
class _KatapiltPainter extends CustomPainter {
  _KatapiltPainter({
    required this.state,
    required this.iAmX,
    required this.myName,
    required this.otherName,
    required this.time,
    required this.projectiles,
    required this.aimShot,
    required this.labels,
    required this.displayPctX,
    required this.displayPctO,
    required this.fallDyX,
    required this.fallDyO,
    required this.dust,
    required this.shake,
    required this.topDyMine,
    required this.topDyOther,
    required this.finishT,
    required this.winnerIsMe,
  });

  final KatapiltState state;
  final bool iAmX;
  final String myName;
  final String otherName;
  final double time;
  final List<_Projectile> projectiles;
  final ({double angle, double power})? aimShot;
  final ({String ball, String fire, String boom}) labels;

  /// HP afiche a (lerp apre t_impact), pa HP brit sèvè a.
  final double displayPctX;
  final double displayPctO;

  /// Desant efondrèman chak blok, bò kanonik X/O.
  final List<double> fallDyX;
  final List<double> fallDyO;
  final List<_Dust> dust;
  final Offset shake;

  /// Desant katapilt/gèrye ak wotè kay la (mwen / advèsè).
  final double topDyMine;
  final double topDyOther;

  /// Segond depi fen pati a afiche; null = pati a poko fini.
  final double? finishT;
  final bool? winnerIsMe;

  double _sx(double canonicalX) =>
      KatapiltRules.worldToScreenX(canonicalX, iAmX);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / KatapiltRules.sceneW;
    canvas.scale(scale);
    canvas.translate(shake.dx, shake.dy);
    _sky(canvas);
    _landscape(canvas);
    _tower(canvas, true);
    _tower(canvas, false);
    _dustClouds(canvas);
    _finishFx(canvas);
    _aim(canvas);
    _projectiles(canvas);
    canvas.translate(-shake.dx, -shake.dy);
    _hud(canvas, true);
    _hud(canvas, false);
  }

  void _dustClouds(Canvas canvas) {
    for (final d in dust) {
      final k = (d.age / 0.85).clamp(0, 1).toDouble();
      final center = Offset(d.x + d.vx * d.age, d.y - d.age * 26);
      canvas.drawCircle(
        center,
        9 + k * 22,
        Paint()
          ..color = const Color(0xFFD6C7B2).withValues(alpha: 0.5 * (1 - k)),
      );
      canvas.drawCircle(
        center + const Offset(10, 4),
        6 + k * 15,
        Paint()
          ..color = const Color(0xFFB8A88F).withValues(alpha: 0.4 * (1 - k)),
      );
    }
  }

  /// Fen pati a: lafimen k ap monte sou kay pèdan an,
  /// selebrasyon (konfeti/etensèl) bò genyan an.
  void _finishFx(Canvas canvas) {
    final ft = finishT;
    if (ft == null || winnerIsMe == null) return;
    final loserLeft = !winnerIsMe!;
    final loserCx = KatapiltRules.towerCx(loserLeft);
    // Lafimen gri k ap monte pandan plizyè segond.
    for (var i = 0; i < 7; i++) {
      final rise = ((ft * 34 + i * 46) % 300).toDouble();
      final alpha = (0.42 * (1 - rise / 300)).clamp(0, 0.42).toDouble();
      canvas.drawCircle(
        Offset(loserCx + math.sin(ft * 1.4 + i * 2.1) * 22,
            KatapiltRules.platformTop - 70 - rise),
        20 + rise * 0.09,
        Paint()..color = const Color(0xFF4B5563).withValues(alpha: alpha),
      );
    }
    // Eksplozyon final la nan premye moman an.
    if (ft < 0.7) {
      final k = (ft / 0.7).clamp(0, 1).toDouble();
      final center = Offset(loserCx, KatapiltRules.platformTop - 150);
      canvas.drawCircle(
        center,
        130 * (0.3 + k * 0.9),
        Paint()
          ..color = const Color(0xFFF97316).withValues(alpha: 0.7 * (1 - k)),
      );
      canvas.drawCircle(
        center,
        70 * (0.3 + k * 0.9),
        Paint()
          ..color = const Color(0xFFFDE047).withValues(alpha: 0.85 * (1 - k)),
      );
    }
    // Konfeti selebrasyon bò genyan an.
    final winCx = KatapiltRules.towerCx(!loserLeft);
    const colors = [
      Color(0xFFF5C542),
      Color(0xFF4ADE80),
      Color(0xFF38BDF8),
      Color(0xFFF472B6),
    ];
    for (var i = 0; i < 36; i++) {
      final fall = ((ft * (70 + (i % 5) * 18) + i * 53) % 340).toDouble();
      final x = winCx - 130 + (i * 37) % 260 + math.sin(ft * 3 + i) * 8;
      final y = 180 + fall;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(ft * 4 + i);
      canvas.drawRect(
        const Rect.fromLTWH(-5, -3, 10, 6),
        Paint()..color = colors[i % 4],
      );
      canvas.restore();
    }
  }

  void _sky(Canvas canvas) {
    final sky = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF6EC1F2), Color(0xFFBFE6FB)],
      ).createShader(const Rect.fromLTWH(0, 0, 1280, 720));
    canvas.drawRect(const Rect.fromLTWH(0, 0, 1280, 720), sky);
    // Solèy ak reyon k ap respire.
    // Solèy la deplase agoch zouti anlè yo pou tèks yo lizib.
    const sun = Offset(452, 158);
    final rayPaint = Paint()
      ..color = const Color(0xFFFDE68A).withValues(alpha: 0.75)
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 12; i++) {
      final a = i * math.pi / 6 + time * 0.05;
      final r1 = 46 + math.sin(time * 2 + i) * 3;
      canvas.drawLine(
        sun + Offset(math.cos(a), math.sin(a)) * r1,
        sun + Offset(math.cos(a), math.sin(a)) * (r1 + 16),
        rayPaint,
      );
    }
    canvas.drawCircle(sun, 42, Paint()..color = const Color(0xFFFDE047));
    canvas.drawCircle(sun, 36, Paint()..color = const Color(0xFFFACC15));
    // Nyaj k ap bouje.
    final cloudPaint = Paint()..color = Colors.white;
    for (var i = 0; i < 5; i++) {
      final baseX = (i * 310 + time * (7 + i * 2)) % 1500 - 110;
      final y = 150.0 + (i % 3) * 42;
      final s = 0.8 + (i % 3) * 0.22;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(baseX, y),
          width: 150 * s,
          height: 46 * s,
        ),
        cloudPaint,
      );
      canvas.drawCircle(Offset(baseX - 34 * s, y - 12 * s), 27 * s, cloudPaint);
      canvas.drawCircle(Offset(baseX + 30 * s, y - 16 * s), 32 * s, cloudPaint);
    }
    // Zwazo.
    final bird = Paint()
      ..color = const Color(0xFF334155)
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 4; i++) {
      final x = (i * 340 + time * 26) % 1400 - 60;
      final y = 120.0 + i * 26 + math.sin(time * 2 + i) * 5;
      final flap = math.sin(time * 9 + i * 1.7) * 5;
      canvas.drawLine(Offset(x - 11, y - flap), Offset(x, y), bird);
      canvas.drawLine(Offset(x, y), Offset(x + 11, y - flap), bird);
    }
  }

  void _landscape(Canvas canvas) {
    // Montay.
    final mountain = Path()
      ..moveTo(300, 560)
      ..lineTo(640, 300)
      ..lineTo(980, 560)
      ..close();
    canvas.drawPath(mountain, Paint()..color = const Color(0xFF7FA8C9));
    final snow = Path()
      ..moveTo(586, 352)
      ..lineTo(640, 300)
      ..lineTo(694, 352)
      ..lineTo(664, 338)
      ..lineTo(640, 356)
      ..lineTo(616, 338)
      ..close();
    canvas.drawPath(snow, Paint()..color = Colors.white);
    final side = Paint()..color = const Color(0xFF93B8D4);
    canvas.drawPath(
      Path()
        ..moveTo(60, 580)
        ..lineTo(300, 380)
        ..lineTo(500, 580)
        ..close(),
      side,
    );
    canvas.drawPath(
      Path()
        ..moveTo(780, 580)
        ..lineTo(1010, 390)
        ..lineTo(1240, 580)
        ..close(),
      side,
    );
    // Ti mòn vèt.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(430, 690), width: 760, height: 330),
      Paint()..color = const Color(0xFF8ED081),
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(880, 700), width: 760, height: 340),
      Paint()..color = const Color(0xFF7BC96F),
    );
    // Lak k ap briye.
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(640, 656), width: 500, height: 54),
      Paint()..color = const Color(0xFF4FB3E8),
    );
    final shine = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 6; i++) {
      final x = 470 + i * 62 + math.sin(time * 1.6 + i * 2) * 9;
      final y = 644.0 + (i % 3) * 11;
      canvas.drawLine(Offset(x, y), Offset(x + 34, y), shine);
    }
    // Tè + flè.
    canvas.drawRect(
      const Rect.fromLTWH(0, 688, 1280, 32),
      Paint()..color = const Color(0xFF57A639),
    );
    final flowerColors = [
      const Color(0xFFF472B6),
      const Color(0xFFFACC15),
      Colors.white,
      const Color(0xFFC084FC),
    ];
    for (var i = 0; i < 46; i++) {
      final x = (i * 173) % 1260 + 10.0;
      final y = 696 + (i * 37) % 18;
      canvas.drawCircle(
        Offset(x, y.toDouble()),
        2.6,
        Paint()..color = flowerColors[i % 4],
      );
    }
    // Pyebwa.
    for (final tx in [330.0, 408.0, 872.0, 950.0, 38.0, 1242.0]) {
      _tree(canvas, tx, 688, tx < 100 || tx > 1200 ? 1.25 : 1.0);
    }
    // Wòch.
    final rock = Paint()..color = const Color(0xFF9AA3AD);
    for (final rx in [300.0, 790.0, 840.0]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rx, 664, 52, 24),
          const Radius.circular(7),
        ),
        rock,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(rx + 12, 646, 34, 20),
          const Radius.circular(6),
        ),
        Paint()..color = const Color(0xFFB6BFC9),
      );
    }
  }

  void _tree(Canvas canvas, double x, double groundY, double s) {
    final sway = math.sin(time * 1.3 + x) * 2.2;
    canvas.drawRect(
      Rect.fromLTWH(x - 6 * s, groundY - 52 * s, 12 * s, 52 * s),
      Paint()..color = const Color(0xFF7A4A21),
    );
    final greens = [
      const Color(0xFF2E7D32),
      const Color(0xFF43A047),
      const Color(0xFF66BB6A),
    ];
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(
          x + sway + (i - 1) * 22 * s,
          groundY - (78 + (i == 1 ? 20 : 0)) * s,
        ),
        (30 - i * 2) * s,
        Paint()..color = greens[i],
      );
    }
  }

  /// [left] = bò ekran an (mwen agoch). Bò kanonik la soti
  /// nan miwa a: kolòn blok yo vire ak menm worldToScreenX la,
  /// kidonk devan kay la rete devan sou toude ekran yo.
  void _tower(Canvas canvas, bool left) {
    final cx = KatapiltRules.towerCx(left);
    final facing = left ? 1 : -1;
    final canonicalLeft = iAmX ? left : !left;
    final hp = canonicalLeft ? state.hpX : state.hpO;
    final fallDy = canonicalLeft ? fallDyX : fallDyO;
    final topDy = left ? topDyMine : topDyOther;
    // Platfòm wòch.
    final platform = Path()
      ..moveTo(cx - 118, KatapiltRules.platformTop)
      ..lineTo(cx + 118, KatapiltRules.platformTop)
      ..lineTo(cx + 92, 682)
      ..lineTo(cx - 92, 682)
      ..close();
    canvas.drawPath(platform, Paint()..color = const Color(0xFF8B95A1));
    canvas.drawRect(
      Rect.fromLTWH(cx - 122, KatapiltRules.platformTop - 8, 244, 12),
      Paint()..color = const Color(0xFFA7B0BA),
    );
    for (var i = 0; i < 4; i++) {
      final y = KatapiltRules.platformTop + 22 + i * 22;
      canvas.drawLine(
        Offset(cx - 104 + i * 5, y),
        Offset(cx + 104 - i * 5, y),
        Paint()
          ..color = const Color(0xFF6E7885)
          ..strokeWidth = 2,
      );
    }
    // Blok yo.
    final defs = KatapiltRules.blocks;
    for (var i = 0; i < defs.length; i++) {
      if (i < hp.length && hp[i] <= 0) continue;
      final b = defs[i];
      final base = KatapiltRules.blockPos(b, canonicalLeft);
      final p = (
        x: KatapiltRules.blockScreenX(b, canonicalLeft, iAmX),
        y: base.y + (i < fallDy.length ? fallDy[i] : 0),
      );
      final rect = Rect.fromLTWH(
        p.x,
        p.y,
        KatapiltRules.blockW,
        KatapiltRules.blockH,
      );
      final wood =
          b.type == 'W' || b.type == 'n' || b.type == 'd' || b.type == 'B';
      canvas.drawRect(
        rect,
        Paint()
          ..color = wood ? const Color(0xFFB06A32) : const Color(0xFF9AA3AD),
      );
      canvas.drawRect(
        Rect.fromLTWH(p.x, p.y, KatapiltRules.blockW, 5),
        Paint()
          ..color = wood ? const Color(0xFFC98248) : const Color(0xFFB9C2CC),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = const Color(0xFF5E4630).withValues(alpha: 0.55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );
      if (b.type == 'n') {
        // Fenèt.
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: rect.center, width: 13, height: 17),
            const Radius.circular(5),
          ),
          Paint()..color = const Color(0xFF26303C),
        );
        canvas.drawCircle(
          rect.center + const Offset(-2, -3),
          2.2,
          Paint()..color = const Color(0xFFFDE68A),
        );
      } else if (b.type == 'd') {
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(p.x + 8, p.y + 7, 18, 24),
            topLeft: const Radius.circular(9),
            topRight: const Radius.circular(9),
          ),
          Paint()..color = const Color(0xFF4A2E17),
        );
        canvas.drawCircle(
          Offset(p.x + 21, p.y + 20),
          2,
          Paint()..color = const Color(0xFFF5C542),
        );
      }
      // Fant lè blok la blese.
      final ratio = i < hp.length ? hp[i] / b.maxHp : 1.0;
      if (ratio < 0.72) {
        final crack = Paint()
          ..color = Colors.black.withValues(alpha: 0.5)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke;
        final seed = (left ? 0 : 100) + b.row * 10 + b.col;
        canvas.drawLine(
          Offset(p.x + 6 + seed % 8, p.y + 3),
          Offset(p.x + 16 + seed % 6, p.y + 15),
          crack,
        );
        canvas.drawLine(
          Offset(p.x + 16 + seed % 6, p.y + 15),
          Offset(p.x + 10 + seed % 9, p.y + 28),
          crack,
        );
        if (ratio < 0.4) {
          canvas.drawLine(
            Offset(p.x + 26, p.y + 5),
            Offset(p.x + 20, p.y + 20),
            crack,
          );
        }
      }
    }
    // Boukliye pwoteksyon.
    final shieldOn = state.shieldActive(canonicalLeft);
    if (shieldOn) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 452), width: 250, height: 300),
        Paint()..color = const Color(0xFF22D3EE).withValues(alpha: 0.16),
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(cx, 452), width: 250, height: 300),
        Paint()
          ..color = const Color(0xFF22D3EE).withValues(alpha: 0.8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }
    _catapult(canvas, cx, facing, left, topDy);
    // Pose fen pati a: genyan an selebre, pèdan an bese tèt
    // epi tonbe; HP 0 san fen ofisyèl = menm defèt la.
    final pct = canonicalLeft ? displayPctX : displayPctO;
    final pose = finishT != null && winnerIsMe != null
        ? (left == winnerIsMe ? 'winner' : 'loser')
        : (pct <= 0.5 ? 'loser' : 'normal');
    _character(canvas, cx, facing, left, topDy, pose, finishT ?? 0);
    // Flanbo.
    for (final fx in [cx - 96, cx + 96]) {
      canvas.drawRect(
        Rect.fromLTWH(fx - 3, KatapiltRules.slabTop - 30 + topDy, 6, 30),
        Paint()..color = const Color(0xFF5E3312),
      );
      final flicker = math.sin(time * 11 + fx) * 2.4;
      canvas.drawCircle(
        Offset(fx, KatapiltRules.slabTop - 40 + topDy + flicker * 0.3),
        11 + flicker * 0.4,
        Paint()..color = const Color(0xFFF97316),
      );
      canvas.drawCircle(
        Offset(fx, KatapiltRules.slabTop - 40 + topDy),
        6,
        Paint()..color = const Color(0xFFFDE047),
      );
    }
    // Drapo.
    final flagX = cx - facing * 78;
    canvas.drawRect(
      Rect.fromLTWH(flagX, KatapiltRules.platformTop - 6, 4, 58),
      Paint()..color = const Color(0xFF5E3312),
    );
    final wave = math.sin(time * 5 + cx) * 3;
    final flag = Path()
      ..moveTo(flagX + 4, KatapiltRules.platformTop - 4)
      ..quadraticBezierTo(
        flagX + 4 + facing * 20,
        KatapiltRules.platformTop + 2 + wave,
        flagX + 4 + facing * 34,
        KatapiltRules.platformTop + 8,
      )
      ..quadraticBezierTo(
        flagX + 4 + facing * 18,
        KatapiltRules.platformTop + 16 - wave,
        flagX + 4,
        KatapiltRules.platformTop + 22,
      )
      ..close();
    canvas.drawPath(
      flag,
      Paint()..color = left ? const Color(0xFF2563EB) : const Color(0xFFDC2626),
    );
  }

  void _catapult(Canvas canvas, double cx, int facing, bool left, double dy) {
    final pivot = Offset(cx + facing * 30, (KatapiltRules.slabTop + dy) - 14);
    final wood = Paint()..color = const Color(0xFF8A4B21);
    final dark = Paint()..color = const Color(0xFF5E3312);
    // Baz + wou.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 52, (KatapiltRules.slabTop + dy) - 22, 104, 13),
        const Radius.circular(5),
      ),
      wood,
    );
    for (final wx in [cx - 38, cx + 38]) {
      canvas.drawCircle(Offset(wx, (KatapiltRules.slabTop + dy) - 6), 13, dark);
      canvas.drawCircle(
        Offset(wx, (KatapiltRules.slabTop + dy) - 6),
        5,
        Paint()..color = const Color(0xFFF5C542),
      );
    }
    // Bra a.
    final armPaint = Paint()
      ..color = const Color(0xFFA8642E)
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    final armEnd = pivot + Offset(facing * 44, -38);
    canvas.drawLine(pivot, armEnd, armPaint);
    canvas.drawCircle(pivot, 8, dark);
    // Boulet pare nan gode a + pil boulet.
    canvas.drawCircle(
      armEnd + Offset(facing * 4, -6),
      12,
      Paint()..color = const Color(0xFF2B2F36),
    );
    canvas.drawCircle(
      armEnd + Offset(facing * 4 - 4, -10),
      3.6,
      Paint()..color = Colors.white70,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset(
          cx - facing * (18 + i * 17),
          (KatapiltRules.slabTop + dy) - 30 + (i == 1 ? -9 : 0),
        ),
        9.5,
        Paint()..color = const Color(0xFF3A4048),
      );
    }
  }

  /// Pose: normal / winner (sote, bra anlè, selebrasyon) /
  /// loser (bese tèt, bra tonbe, kò a woule tonbe atè).
  void _character(Canvas canvas, double cx, int facing, bool left, double dy,
      String pose, double poseT) {
    final feetY = KatapiltRules.slabTop + dy;
    final x = cx - facing * 50;
    final winner = pose == 'winner';
    final loser = pose == 'loser';
    // Pwogrè defèt la (Kendy 2026-12-26): viktwa a deklare
    // sèlman lè moun nan tonbe atè epi touche atè a. Bese
    // tèt anvan, apre tonbe ak gravite jous groundY, woule
    // atè a; kat viktwa a tann touche a (1,7 s + repo).
    final bow = loser ? (poseT / 0.4).clamp(0, 1).toDouble() : 0.0;
    final fall = loser ? ((poseT - 0.4) / 1.3).clamp(0, 1).toDouble() : 0.0;
    final touchedGround = fall >= 1;
    final jump =
        winner && poseT > 1.7 ? -math.sin((poseT - 1.7) * 6).abs() * 20 : 0.0;
    final bob =
        (winner || loser) ? jump : math.sin(time * 2.2 + (left ? 0 : 2)) * 1.6;
    canvas.save();
    if (fall > 0) {
      // Tonbe ak gravite (akselerasyon) depi platfòm la jous
      // atè a, woule pandan l ap tonbe, repoze atè a.
      final drop = (KatapiltRules.groundY - feetY).clamp(0, 400).toDouble();
      final dyFall = drop * fall * fall;
      final rot = (fall * fall * (3 - 2 * fall)) * 1.35;
      // Tonbe nan direksyon mitan teren an, pa deyò ekran an.
      final fallX = x + facing * fall * 230;
      canvas.translate(fallX, feetY + dyFall);
      canvas.rotate(-facing * rot);
      canvas.translate(-x, -(feetY + dyFall));
      if (touchedGround) {
        // Pousyè touche atè a.
        final dustPaint = Paint()
          ..color = const Color(0xFFD6C7A8).withValues(alpha: 0.55);
        for (var i = 0; i < 5; i++) {
          canvas.drawOval(
            Rect.fromCenter(
              center: Offset(x + facing * 230 - 34 + i * 17,
                    KatapiltRules.groundY + 4),
              width: 26,
              height: 9,
            ),
            dustPaint,
          );
        }
      }
    }
    final skin = Paint()..color = const Color(0xFF8D5524);
    final tunic = Paint()
      ..color = left ? const Color(0xFF2563EB) : const Color(0xFFDC2626);
    final dark = Paint()..color = const Color(0xFF26303C);
    // Lonbraj.
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, feetY + 3), width: 52, height: 10),
      Paint()..color = Colors.black.withValues(alpha: 0.22),
    );
    // Janm + bot.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 13, feetY - 44 + bob, 11, 40),
        const Radius.circular(5),
      ),
      dark,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 3, feetY - 44 + bob, 11, 40),
        const Radius.circular(5),
      ),
      dark,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 15, feetY - 8, 17, 8),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF4A2E17),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 1, feetY - 8, 17, 8),
        const Radius.circular(3),
      ),
      Paint()..color = const Color(0xFF4A2E17),
    );
    // Tinik + senti + sang.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 17, feetY - 86 + bob, 34, 48),
        const Radius.circular(9),
      ),
      tunic,
    );
    canvas.drawRect(
      Rect.fromLTWH(x - 17, feetY - 52 + bob, 34, 8),
      Paint()..color = const Color(0xFF4A2E17),
    );
    canvas.drawRect(
      Rect.fromLTWH(x - 5, feetY - 52 + bob, 10, 8),
      Paint()..color = const Color(0xFFF5C542),
    );
    canvas.drawLine(
      Offset(x - 14, feetY - 84 + bob),
      Offset(x + 14, feetY - 56 + bob),
      Paint()
        ..color = const Color(0xFF5E3312)
        ..strokeWidth = 6,
    );
    // Bra.
    final armPaint = Paint()
      ..color = skin.color
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    if (winner) {
      // Toude bra anlè, l ap selebre.
      canvas.drawLine(Offset(x - 15, feetY - 78 + bob),
          Offset(x - 30, feetY - 112 + bob), armPaint);
      canvas.drawLine(Offset(x + 15, feetY - 78 + bob),
          Offset(x + 30, feetY - 112 + bob), armPaint);
    } else if (loser) {
      // Bra yo tonbe, san fòs.
      canvas.drawLine(Offset(x - 15, feetY - 78 + bob + bow * 8),
          Offset(x - 20, feetY - 40 + bob), armPaint);
      canvas.drawLine(Offset(x + 15, feetY - 78 + bob + bow * 8),
          Offset(x + 20, feetY - 40 + bob), armPaint);
    } else {
      canvas.drawLine(
        Offset(x - 15, feetY - 78 + bob),
        Offset(x - 22, feetY - 48 + bob),
        armPaint,
      );
      canvas.drawLine(
        Offset(x + 15, feetY - 78 + bob),
        Offset(x + facing * 26, feetY - 58 + bob),
        armPaint,
      );
    }
    // Tèt + figi.
    final head = Offset(x + facing * bow * 7, feetY - 102 + bob + bow * 15);
    canvas.drawCircle(head, 17, skin);
    canvas.drawCircle(
      head + Offset(facing * 6, -1),
      2.1,
      Paint()..color = const Color(0xFF1F2430),
    );
    canvas.drawArc(
      Rect.fromCircle(center: head + const Offset(0, 5), radius: 7),
      0.25,
      2.2,
      false,
      Paint()
        ..color = const Color(0xFF5E3312)
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
    // Kas metal ak plim.
    canvas.drawArc(
      Rect.fromCircle(center: head, radius: 18.5),
      math.pi,
      math.pi,
      false,
      Paint()..color = const Color(0xFFC7D0DA),
    );
    canvas.drawRect(
      Rect.fromLTWH(head.dx - 19, head.dy - 4, 38, 5),
      Paint()..color = const Color(0xFF9AA3AD),
    );
    final plume = Path()
      ..moveTo(head.dx - facing * 4, head.dy - 18)
      ..quadraticBezierTo(
        head.dx - facing * 22,
        head.dy - 30,
        head.dx - facing * 30,
        head.dy - 14,
      )
      ..quadraticBezierTo(
        head.dx - facing * 16,
        head.dy - 16,
        head.dx - facing * 4,
        head.dy - 12,
      )
      ..close();
    canvas.drawPath(
      plume,
      Paint()..color = left ? const Color(0xFF3B82F6) : const Color(0xFFEF4444),
    );
    canvas.restore();
  }

  void _aim(Canvas canvas) {
    final shot = aimShot;
    if (shot == null) return;
    // Trajectoire kanonik apati bò pa m nan; chak pwen pase
    // nan menm miwa a lè n desine l.
    final traj = KatapiltRules.trajectory(
      iAmX,
      shot.angle,
      shot.power,
      hpLeft: state.hpX,
      hpRight: state.hpO,
      originDy: topDyMine,
    );
    for (var i = 0; i < traj.points.length; i++) {
      final p = traj.points[i];
      final r = 7.5 - (i / traj.points.length) * 2.5;
      canvas.drawCircle(
        Offset(_sx(p.x), p.y),
        r + 1.6,
        Paint()..color = Colors.black.withValues(alpha: 0.28),
      );
      canvas.drawCircle(
          Offset(_sx(p.x), p.y), r, Paint()..color = Colors.white);
    }
    // Makè jòn k ap bat kote l ap tonbe.
    final pulse = 13 + math.sin(time * 7) * 3;
    canvas.drawCircle(
      Offset(_sx(traj.hitX), traj.hitY),
      pulse,
      Paint()
        ..color = const Color(0xFFFACC15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
    canvas.drawCircle(
      Offset(_sx(traj.hitX), traj.hitY),
      4.5,
      Paint()..color = const Color(0xFFFACC15),
    );
  }

  void _projectiles(Canvas canvas) {
    for (final p in projectiles) {
      if (p.done) {
        // Eksplozyon/enpak.
        final t = (p.hitAge / 0.55).clamp(0, 1);
        final center = Offset(_sx(p.hitX ?? p.x), p.hitY ?? p.y);
        final baseR = p.kind == 'boom'
            ? 74.0
            : p.kind == 'fire'
                ? 56.0
                : 40.0;
        canvas.drawCircle(
          center,
          baseR * (0.35 + t * 0.85),
          Paint()
            ..color = (p.kind == 'normal'
                    ? const Color(0xFFD6C7B2)
                    : const Color(0xFFF97316))
                .withValues(alpha: 0.75 * (1 - t)),
        );
        canvas.drawCircle(
          center,
          baseR * 0.5 * (0.35 + t * 0.85),
          Paint()
            ..color = const Color(0xFFFDE047).withValues(alpha: 0.85 * (1 - t)),
        );
        // Debri blok yo k ap vole apre enpak la.
        final debris = Paint()
          ..color =
              const Color(0xFF8A5A33).withValues(alpha: (1 - t).toDouble());
        for (var i = 0; i < 10; i++) {
          final a = i * 2.39996; // ang lò, debri gaye regilye
          final dist = baseR * (0.3 + t * 1.15) * (0.55 + (i % 4) * 0.18);
          final fall = t * t * 46;
          canvas.drawCircle(
            center +
                Offset(math.cos(a) * dist, math.sin(a) * dist * 0.72 + fall),
            (5.5 - t * 3).toDouble(),
            debris,
          );
        }
        // Lafimen k ap monte apre eksplozyon an fin pase.
        if (p.hitAge > 0.3) {
          final s = ((p.hitAge - 0.3) / 0.95).clamp(0, 1).toDouble();
          for (var i = 0; i < 5; i++) {
            canvas.drawCircle(
              center +
                  Offset(math.sin(i * 2.4 + s * 3) * 16, -s * (46 + i * 13)),
              12 + s * 20 + i * 2,
              Paint()
                ..color =
                    const Color(0xFF6B7280).withValues(alpha: 0.34 * (1 - s)),
            );
          }
        }
        continue;
      }
      final pos = Offset(_sx(p.x), p.y);
      // smokeTrail: lafimen dèyè boulet la, pwen kanonik yo
      // pase nan menm miwa a (worldToScreenX).
      for (var i = 0; i < p.trail.length; i += 2) {
        final tp = p.trail[i];
        final k = i / p.trail.length;
        canvas.drawCircle(
          Offset(_sx(tp.dx), tp.dy),
          4 + k * 8,
          Paint()
            ..color = (p.kind == 'normal'
                    ? const Color(0xFF9CA3AF)
                    : const Color(0xFF6B7280))
                .withValues(alpha: 0.10 + k * 0.22),
        );
      }
      if (p.kind != 'normal') {
        // Flanm dèyè boulet la (vitès ekran an = miwa vitès
        // kanonik la: vx chanje siy lè m O).
        final screenVx = iAmX ? p.vx : -p.vx;
        for (var i = 1; i <= 4; i++) {
          final back = pos - Offset(screenVx, p.vy) * (0.016 * i);
          canvas.drawCircle(
            back,
            13 - i * 2.2,
            Paint()
              ..color =
                  const Color(0xFFF97316).withValues(alpha: 0.55 - i * 0.11),
          );
        }
      }
      final r = p.kind == 'boom' ? 16.5 : (p.kind == 'fire' ? 15.0 : 13.5);
      canvas.drawCircle(
        pos,
        r,
        Paint()
          ..color = p.kind == 'fire'
              ? const Color(0xFFEA580C)
              : const Color(0xFF2B2F36),
      );
      canvas.drawCircle(
        pos + Offset(-r * 0.35, -r * 0.35),
        r * 0.3,
        Paint()..color = Colors.white70,
      );
    }
  }

  void _hud(Canvas canvas, bool left) {
    final isMe = left;
    final name = isMe ? myName : otherName;
    final canonicalLeft = iAmX ? left : !left;
    // HP lerp la: pousantaj la desann dousman apre t_impact.
    final pct =
        (canonicalLeft ? displayPctX : displayPctO).round().clamp(0, 100);
    final ammo = canonicalLeft ? state.ammoX : state.ammoO;
    final x = left ? 14.0 : 1280.0 - 14 - 330;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(x, 12, 330, 92),
      const Radius.circular(16),
    );
    canvas.drawRRect(rect, Paint()..color = const Color(0xE61B2430));
    canvas.drawRRect(
      rect,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );
    canvas.drawCircle(
      Offset(x + 24, 38),
      8,
      Paint()..color = left ? const Color(0xFF3B82F6) : const Color(0xFFEF4444),
    );
    _text(
      canvas,
      name.toUpperCase(),
      Offset(x + 42, 22),
      25,
      FontWeight.w800,
      Colors.white,
      maxWidth: 205,
    );
    _text(
      canvas,
      '$pct%',
      Offset(x + 330 - 74, 22),
      25,
      FontWeight.w800,
      Colors.white,
    );
    // Ba lavi.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 16, 56, 298, 13),
        const Radius.circular(999),
      ),
      Paint()..color = const Color(0xFF374151),
    );
    final barColor = pct > 50
        ? const Color(0xFF4ADE80)
        : pct > 25
            ? const Color(0xFFFACC15)
            : const Color(0xFFF87171);
    if (pct > 0) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 16, 56, 298 * pct / 100, 13),
          const Radius.circular(999),
        ),
        Paint()..color = barColor,
      );
    }
    _text(
      canvas,
      '${labels.ball} ${ammo['normal'] ?? 0}   ${labels.fire} ${(ammo['fire'] ?? 0).clamp(0, KatapiltRules.startFire)}   ${labels.boom} ${ammo['boom'] ?? 0}',
      Offset(x + 16, 74),
      19,
      FontWeight.w600,
      Colors.white,
      maxWidth: 300,
    );
  }

  void _text(
    Canvas canvas,
    String text,
    Offset pos,
    double size,
    FontWeight weight,
    Color color, {
    double maxWidth = 400,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
            fontSize: size,
            fontWeight: weight,
            color: color,
            fontFamily: 'Roboto'),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, pos);
  }

  @override
  bool shouldRepaint(covariant _KatapiltPainter old) => true;
}
