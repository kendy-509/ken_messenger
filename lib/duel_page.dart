import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'duel_service.dart';
import 'game_fx.dart';
import 'game_mic.dart';
import 'game_service.dart';
import 'ken_log.dart';

/// Ken Duel Twati: landscape plen ekran, antre dirèk nan batay
/// la apre envitasyon an (san lobby), tan reyèl. De twati fas
/// a fas nan solèy k ap kouche, chak jwè deplase sou twati pa
/// l ak lozanj 4 flèch la, li kache dèyè kes/tank/miray, epi
/// yon sèl bouton TIRE analogik adwat fè vize + tire ansanm:
/// kenbe-trennen pou vize, lage pou tire.
/// Sèvè a deside chak mouvman ak chak tir; kliyan an anime.
class DuelLogo extends StatelessWidget {
  const DuelLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFF9A56), Color(0xFF7B2D8E)],
        ),
        borderRadius: BorderRadius.circular(13),
      ),
      child: CustomPaint(painter: _DuelLogoPainter()),
    );
  }
}

class _DuelLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final dark = Paint()..color = const Color(0xFF241430);
    // De twati.
    canvas.drawRect(const Rect.fromLTWH(3, 28, 16, 15), dark);
    canvas.drawRect(const Rect.fromLTWH(27, 28, 16, 15), dark);
    // Solèy la nan mitan.
    canvas.drawCircle(
        const Offset(23, 20), 6, Paint()..color = const Color(0xFFFFD166));
    // De pèsonaj + bal la.
    canvas.drawCircle(const Offset(11, 22), 3.4, dark);
    canvas.drawCircle(const Offset(35, 22), 3.4, dark);
    canvas.drawLine(
      const Offset(15, 24),
      const Offset(31, 24),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Bal la rapid epi dirèk (2600/s), tras kout, san trennen.
class _Bullet {
  _Bullet(
      {required this.byMe,
      required this.angle,
      required this.fromPos,
      this.fromJump = 0}) {
    final g = DuelRules.gun(true, fromPos, jump: fromJump);
    x = byMe ? g.x : DuelRules.sceneW - g.x;
    y = g.y;
    final facing = byMe ? 1 : -1;
    final ang = angle * math.pi / 180;
    vx = math.cos(ang) * 2600 * facing;
    vy = -math.sin(ang) * 2600;
  }
  final bool byMe;
  final double angle;
  final double fromPos;
  final double fromJump;
  double x = 0;
  double y = 0;
  double vx = 0;
  double vy = 0;
  bool done = false;
  double hitAge = 0;
  double hitX = 0;
  double hitY = 0;
  String hitKind = '';
}

class DuelTable extends StatefulWidget {
  const DuelTable({
    super.key,
    required this.session,
    required this.myName,
    required this.otherName,
    this.initialState,
    this.onLeave,
    this.onRematch,
    this.onOtherGames,
  });

  final GameSession session;
  final String myName;
  final String otherName;

  /// Tès widget sèlman: eta inisyal, okenn apèl sèvè.
  @visibleForTesting
  final DuelState? initialState;
  final VoidCallback? onLeave;
  final VoidCallback? onRematch;
  final VoidCallback? onOtherGames;

  @override
  State<DuelTable> createState() => _DuelTableState();
}

class _DuelTableState extends State<DuelTable>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  DuelState? _state;
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _appliedSeq = -1;
  int _animatedShotSeq = 0;
  String? _lastSig;
  StreamSubscription<GameSession?>? _sessionSub;
  late final AnimationController _ticker;
  Duration _lastTick = Duration.zero;
  double _time = 0;
  final List<_Bullet> _bullets = [];

  double _myPos = 60;
  double _otherPosShown = 60;
  int _moveDir = 0;
  double _aimAngle = 6;
  bool _aiming = false;
  // Bouton TIRE analogik la: kenbe-trennen vize, lage tire.
  bool _fireHolding = false;
  bool _fireDragged = false;
  Offset _fireDrag = Offset.zero;
  bool _crouching = false;
  double _jumpT = -1; // -1 atè, sinon tan depi sote a kòmanse
  double _otherJumpShown = 0;
  double _myFacing = 1;
  double _otherFacing = -1;
  double _myWalkPhase = 0;
  double _otherWalkPhase = 0;
  double _otherPrevShown = 60;
  bool _otherMoving = false;
  DateTime _lastMyShot = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastMoveSent = DateTime.fromMillisecondsSinceEpoch(0);
  double _lastMoveSentPos = 60;
  double _flash = 0;
  double _shake = 0;

  String get _myId {
    try {
      return GameService.instance.myId ?? widget.session.xPlayerId;
    } catch (_) {
      return widget.session.xPlayerId;
    }
  }

  String Function(String) get t => AppSettings.instance.t;
  bool get _iAmX => widget.session.xPlayerId == _myId;
  int get _myHp => _iAmX ? _state!.hpX : _state!.hpO;
  int get _otherHp => _iAmX ? _state!.hpO : _state!.hpX;
  int get _myWins => _iAmX ? _state!.winsX : _state!.winsO;
  int get _otherWins => _iAmX ? _state!.winsO : _state!.winsX;
  bool get _myBarrel => _iAmX ? _state!.barrelX : _state!.barrelO;
  bool get _otherBarrel => _iAmX ? _state!.barrelO : _state!.barrelX;
  bool get _otherCrouch =>
      _state == null ? false : (_iAmX ? _state!.crouchO : _state!.crouchX);
  double get _myJump => _jumpT < 0 ? 0 : DuelRules.jumpOffset(_jumpT);
  bool get _airborne => _jumpT >= 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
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
      _state = injected;
      _appliedSeq = injected.seq;
      _myPos = _iAmX ? injected.posX : injected.posO;
      _otherPosShown = _iAmX ? injected.posO : injected.posX;
      _otherPrevShown = _otherPosShown;
    } else {
      _refresh();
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
    _ticker.dispose();
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.initialState == null) {
      _refresh();
    }
  }

  void _onTick() {
    final now = _ticker.lastElapsedDuration ?? Duration.zero;
    var dt = (now - _lastTick).inMicroseconds / 1e6;
    _lastTick = now;
    if (dt <= 0 || dt > 0.1) dt = 1 / 60;
    _time += dt;
    if (_flash > 0) _flash = math.max(0, _flash - dt * 6);
    if (_shake > 0) _shake = math.max(0, _shake - dt * 3);
    // Mouvman mwen: dous, touswit, sèvè a valide an paralèl.
    if (_airborne) {
      _jumpT += dt;
      if (_jumpT >= DuelRules.jumpSeconds) {
        _jumpT = -1;
        GameFx.play(strength: 1);
        _maybeSendMove(force: true);
      } else {
        _maybeSendMove();
      }
    }
    if (_moveDir != 0 && _state != null && _state!.isActive) {
      _myPos = DuelRules.clampPos(_myPos + _moveDir * DuelRules.moveSpeed * dt);
      if (!_airborne) _myWalkPhase += dt * 11;
      _maybeSendMove();
    }
    // Orientasyon: kò a vire nan direksyon mouvman an, epi li
    // retounen dousman fas advèsè a lè l kanpe.
    final myTargetFacing = (_moveDir != 0 && _state != null && _state!.isActive)
        ? _moveDir.toDouble()
        : 1.0;
    _myFacing += (myTargetFacing - _myFacing) * math.min(1, dt * 14);
    // Advèsè a glise dousman vè pozisyon sèvè a.
    if (_state != null) {
      final target = _iAmX ? _state!.posO : _state!.posX;
      _otherPosShown += (target - _otherPosShown) * math.min(1, dt * 10);
      final dOther = _otherPosShown - _otherPrevShown;
      _otherPrevShown = _otherPosShown;
      _otherMoving = dOther.abs() > 0.05;
      if (_otherMoving) {
        // Pozisyon advèsè a monte = li avanse agoch sou ekran an.
        _otherWalkPhase += dOther.abs() * 0.09;
        final otherTarget = dOther > 0 ? -1.0 : 1.0;
        _otherFacing += (otherTarget - _otherFacing) * math.min(1, dt * 14);
      } else {
        _otherFacing += (-1 - _otherFacing) * math.min(1, dt * 8);
      }
      final otherJumpTarget = _iAmX ? _state!.jumpO : _state!.jumpX;
      _otherJumpShown +=
          (otherJumpTarget - _otherJumpShown) * math.min(1, dt * 16);
      if ((_otherJumpShown - otherJumpTarget).abs() < 0.5) {
        _otherJumpShown = otherJumpTarget;
      }
    }
    for (final b in _bullets) {
      if (b.done) {
        b.hitAge += dt;
        continue;
      }
      b.x += b.vx * dt;
      b.y += b.vy * dt;
      final hit = DuelRules.raycast(
        byX: b.byMe == _iAmX,
        angleDeg: b.angle,
        posX: _iAmX
            ? (b.byMe ? b.fromPos : _otherPosShown)
            : (b.byMe ? _otherPosShown : b.fromPos),
        posO: _iAmX
            ? (b.byMe ? _otherPosShown : b.fromPos)
            : (b.byMe ? b.fromPos : _otherPosShown),
        barrelX: _iAmX ? _myBarrel : _otherBarrel,
        barrelO: _iAmX ? _otherBarrel : _myBarrel,
        crouchX: _iAmX ? _crouching : _otherCrouch,
        crouchO: _iAmX ? _otherCrouch : _crouching,
        jumpX: _iAmX ? _myJump : _otherJumpShown,
        jumpO: _iAmX ? _otherJumpShown : _myJump,
      );
      final passed = b.byMe ? b.x >= hit.x : b.x <= DuelRules.sceneW - hit.x;
      if (passed || b.x < -30 || b.x > DuelRules.sceneW + 30) {
        b.done = true;
        b.hitX = b.byMe ? hit.x : DuelRules.sceneW - hit.x;
        b.hitY = hit.y;
        b.hitKind = hit.kind;
        if (hit.kind == 'barrel') _shake = 1;
        GameFx.play(strength: hit.kind == 'barrel' ? 3 : 2);
      }
    }
    _bullets.removeWhere((b) => b.done && b.hitAge > 0.6);
    if (mounted) setState(() {});
  }

  void _maybeSendMove({bool force = false}) {
    if (widget.initialState != null) return;
    final now = DateTime.now();
    if (!force &&
        now.difference(_lastMoveSent).inMilliseconds <
            (_airborne ? 110 : 220)) {
      return;
    }
    if (!force && !_airborne && (_myPos - _lastMoveSentPos).abs() < 4) {
      return;
    }
    _lastMoveSent = now;
    _lastMoveSentPos = _myPos;
    DuelService.instance
        .move(widget.session.id, _myPos, crouch: _crouching, jump: _myJump)
        .then((st) {
      if (mounted) _applyState(st, keepMyPos: true);
    }).catchError((Object e) {
      logError('duel_move', e);
    });
  }

  void _applyState(DuelState st, {bool keepMyPos = false}) {
    if (st.seq < _appliedSeq) return;
    _appliedSeq = st.seq;
    final shot = st.lastShot;
    if (shot != null && shot.seq > _animatedShotSeq) {
      _animatedShotSeq = shot.seq;
      final byMe = shot.byX == _iAmX;
      if (!byMe) {
        _bullets.add(_Bullet(
            byMe: false,
            angle: shot.angle,
            fromPos: shot.fromPos,
            fromJump: shot.fromJump));
        GameFx.play(strength: 1);
      }
    }
    if (!mounted) return;
    setState(() {
      _state = st;
      if (!keepMyPos) {
        _myPos = _iAmX ? st.posX : st.posO;
        _crouching = _iAmX ? st.crouchX : st.crouchO;
      }
    });
    if (st.isFinished && st.winnerId != null) {
      GameFx.play(strength: st.winnerId == _myId ? 3 : 1);
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await DuelService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('duel_view', e);
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  bool get _canShoot =>
      _state != null &&
      _state!.isActive &&
      DateTime.now().difference(_lastMyShot).inMilliseconds >= 550;

  Future<void> _fire() async {
    if (!_canShoot) return;
    _crouching = false;
    _lastMyShot = DateTime.now();
    _flash = 1;
    _bullets.add(_Bullet(
        byMe: true, angle: _aimAngle, fromPos: _myPos, fromJump: _myJump));
    GameFx.play(strength: 2);
    HapticFeedback.lightImpact();
    setState(() {});
    if (widget.initialState != null) return;
    try {
      // Voye pozisyon an anvan tir la pou sèvè a wè menm sèn nan.
      await DuelService.instance
          .move(widget.session.id, _myPos, crouch: false, jump: _myJump);
      final st = await DuelService.instance.shoot(widget.session.id, _aimAngle);
      if (mounted) _applyState(st, keepMyPos: true);
    } catch (e) {
      logError('duel_shoot', e);
      _refresh();
    }
  }

  // Yon sèl bouton TIRE: kenbe epi trennen monte/desann pou
  // vize (liy pwentiye a bouje an tan reyèl), lage dwèt la
  // bal la pati. Ti peze rapid san trennen = tir dwat devan.
  // Trennen tounen nan sant la epi lage = anile, pa tire.
  void _fireDown(PointerDownEvent e) {
    setState(() {
      _fireHolding = true;
      _fireDragged = false;
      _fireDrag = Offset.zero;
      _aiming = true;
    });
  }

  void _fireMove(PointerMoveEvent e) {
    if (!_fireHolding) return;
    setState(() {
      _fireDrag += e.delta;
      if (_fireDrag.distance > 14) _fireDragged = true;
      if (_fireDragged) {
        _aimAngle = (6 - _fireDrag.dy * 0.45 + _fireDrag.dx * 0.08)
            .clamp(DuelRules.minAngle, DuelRules.maxAngle)
            .toDouble();
      }
    });
  }

  bool get _fireCancelled => _fireDragged && _fireDrag.distance < 16;

  void _fireUp(PointerUpEvent e) {
    if (!_fireHolding) return;
    final cancelled = _fireCancelled;
    final quickTap = !_fireDragged;
    setState(() {
      _fireHolding = false;
      _fireDragged = false;
      _fireDrag = Offset.zero;
      _aiming = false;
      if (quickTap) _aimAngle = 0; // tir dwat devan
    });
    if (!cancelled) _fire();
  }

  void _fireCancel(PointerCancelEvent e) {
    setState(() {
      _fireHolding = false;
      _fireDragged = false;
      _fireDrag = Offset.zero;
      _aiming = false;
    });
  }

  // Akwoupi se kenbe-dwèt: bese pandan dwèt la kenbe flèch
  // desann lan, rekanpe touswit lè dwèt la retire.
  void _crouchDown() {
    if (_airborne || _crouching) return;
    setState(() => _crouching = true);
    GameFx.play(strength: 1);
    HapticFeedback.selectionClick();
    _maybeSendMove(force: true);
  }

  void _crouchUp() {
    if (!_crouching) return;
    setState(() => _crouching = false);
    _maybeSendMove(force: true);
  }

  void _jump() {
    if (_airborne || _state == null || !_state!.isActive) return;
    setState(() {
      _crouching = false;
      _jumpT = 0;
    });
    HapticFeedback.lightImpact();
    GameFx.play(strength: 1);
    _maybeSendMove(force: true);
  }

  Future<void> _confirmQuit() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('duelQuitTitle')),
        content: Text(t('duelQuitBody')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'stay'),
            child: Text(t('duelStay')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'other'),
            child: Text(t('duelOtherGames')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'quit'),
            child: Text(t('duelQuitYes')),
          ),
        ],
      ),
    );
    if (choice == 'quit') widget.onLeave?.call();
    if (choice == 'other') widget.onOtherGames?.call();
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return Scaffold(
      backgroundColor: const Color(0xFF1B1030),
      body: st == null
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(
              builder: (context, constraints) {
                final scale = math.min(constraints.maxWidth / DuelRules.sceneW,
                    constraints.maxHeight / DuelRules.sceneH);
                final w = DuelRules.sceneW * scale;
                final h = DuelRules.sceneH * scale;
                return Center(
                  child: SizedBox(
                    width: w,
                    height: h,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _DuelPainter(
                              time: _time,
                              myPos: _myPos,
                              otherPos: _otherPosShown,
                              myHp: _myHp,
                              otherHp: _otherHp,
                              myBarrel: _myBarrel,
                              otherBarrel: _otherBarrel,
                              aimAngle: _aimAngle,
                              aiming: _aiming,
                              flash: _flash,
                              shake: _shake,
                              bullets: _bullets,
                              myCrouch: _crouching,
                              otherCrouch: _otherCrouch,
                              myFacing: _myFacing,
                              otherFacing: _otherFacing,
                              myWalkPhase: _myWalkPhase,
                              otherWalkPhase: _otherWalkPhase,
                              myMoving: _moveDir != 0,
                              otherMoving: _otherMoving,
                              myJump: _myJump,
                              otherJump: _otherJumpShown,
                            ),
                          ),
                        ),
                        _hud(w, h),
                        _controls(w, h),
                        if (st.isFinished) _finishedOverlay(st),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _hud(double w, double h) {
    final st = _state!;
    Widget playerCard(String name, int hp, int wins, bool mine) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white24),
        ),
        child: Column(
          crossAxisAlignment:
              mine ? CrossAxisAlignment.start : CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14)),
                const SizedBox(width: 8),
                for (var i = 0; i < DuelRules.winsNeeded; i++)
                  Padding(
                    padding: const EdgeInsets.only(left: 3),
                    child: Icon(Icons.circle,
                        size: 9,
                        color: i < wins
                            ? const Color(0xFFFFD166)
                            : Colors.white24),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            SizedBox(
              width: 150,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(99),
                child: LinearProgressIndicator(
                  value: hp / DuelRules.startHp,
                  minHeight: 9,
                  backgroundColor: Colors.white24,
                  valueColor: AlwaysStoppedAnimation(hp > 34
                      ? const Color(0xFF2ED573)
                      : const Color(0xFFFF4757)),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Positioned(
      left: 14,
      right: 14,
      top: 10,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          playerCard(widget.myName, _myHp, _myWins, true),
          const Spacer(),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: Colors.white24),
                ),
                child: Text(
                  '${t('duelRound')} ${st.round} · $_myWins — $_otherWins',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 15),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GameVoiceButton(sessionId: widget.session.id),
                  _roundBtn(Icons.volume_up_rounded, () {
                    GameFx.sound.value = !GameFx.sound.value;
                    setState(() {});
                  }),
                  _roundBtn(Icons.flag_rounded, _confirmQuit),
                ],
              ),
            ],
          ),
          const Spacer(),
          playerCard(widget.otherName, _otherHp, _otherWins, false),
        ],
      ),
    );
  }

  Widget _roundBtn(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(left: 6),
      child: Material(
        color: Colors.black.withValues(alpha: 0.42),
        shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(9),
            child: Icon(icon, color: Colors.white, size: 19),
          ),
        ),
      ),
    );
  }

  Widget _controls(double w, double h) {
    final navBottom = MediaQuery.viewPaddingOf(context).bottom;
    // Lozanj la antre anndan ekran an, pa kole nan kwen an.
    final side = math.max(44.0, MediaQuery.viewPaddingOf(context).left + 32);
    // TIRE a pi anndan epi pi anlè: gwo pous dwat la alèz.
    final sideR = math.max(72.0, MediaQuery.viewPaddingOf(context).right + 56);
    final bottom = navBottom + 40;
    final bottomR = navBottom + 96;

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(color: Colors.black54, blurRadius: 6)])),
        );

    // Yon sèl senbòl flèch pou 4 bouton lozanj yo, menm style.
    Widget arrowBtn(IconData icon, Key key,
        {VoidCallback? onTap,
        ValueChanged<TapDownDetails>? onDown,
        VoidCallback? onUp,
        bool active = false}) {
      return GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onTapDown: onDown,
        onTapUp: (_) => onUp?.call(),
        onTapCancel: onUp,
        child: Container(
          width: 68,
          height: 68,
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF2E7CF6).withValues(alpha: 0.88)
                : Colors.black.withValues(alpha: 0.45),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white54, width: 1.6),
          ),
          child: Icon(icon, color: Colors.white, size: 36),
        ),
      );
    }

    void moveDown(int dir) => setState(() => _moveDir = dir);
    void moveUp() => setState(() => _moveDir = 0);

    // Lozanj (dyaman): monte anlè nan mitan (Vole), agoch/adwat
    // sou bò yo (Bouje), desann anba nan mitan (Akwoupi).
    final diamond = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 208,
          height: 208,
          child: Stack(
            children: [
              Positioned(
                left: 70,
                top: 0,
                child: arrowBtn(
                    Icons.keyboard_arrow_up_rounded, const Key('duel-jump'),
                    onTap: _jump, active: _airborne),
              ),
              Positioned(
                left: 0,
                top: 70,
                child: arrowBtn(Icons.keyboard_arrow_left_rounded,
                    const Key('duel-move-left'),
                    onDown: (_) => moveDown(-1), onUp: moveUp),
              ),
              Positioned(
                right: 0,
                top: 70,
                child: arrowBtn(Icons.keyboard_arrow_right_rounded,
                    const Key('duel-move-right'),
                    onDown: (_) => moveDown(1), onUp: moveUp),
              ),
              Positioned(
                left: 70,
                bottom: 0,
                child: arrowBtn(
                    Icons.keyboard_arrow_down_rounded, const Key('duel-crouch'),
                    onDown: (_) => _crouchDown(),
                    onUp: _crouchUp,
                    active: _crouching),
              ),
            ],
          ),
        ),
        label(t('duelMoveLabel')),
      ],
    );

    // Yon sèl bouton TIRE analogik: kenbe-trennen monte/desann
    // pou vize, lage pou tire, tounen nan sant la pou anile.
    // Ti flèch monte/desann diskrè sou bouton an menm montre
    // ou ka trennen l; sant la swiv dwèt la yon ti kras.
    final thumb = Offset(
      _fireDrag.dx.clamp(-24.0, 24.0),
      _fireDrag.dy.clamp(-24.0, 24.0),
    );
    final fireBtn = Listener(
      key: const Key('duel-fire'),
      behavior: HitTestBehavior.opaque,
      onPointerDown: _fireDown,
      onPointerMove: _fireMove,
      onPointerUp: _fireUp,
      onPointerCancel: _fireCancel,
      child: Container(
        width: 124,
        height: 124,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: _fireCancelled
                ? const [Color(0xFF8A8A93), Color(0xFF55555E)]
                : const [Color(0xFFFF6B4A), Color(0xFFD92D20)],
          ),
          border: Border.all(
              color: _aiming ? Colors.white : Colors.white54,
              width: _aiming ? 3 : 2),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFFD92D20).withValues(alpha: 0.5),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned(
              top: 7,
              child: Icon(Icons.keyboard_arrow_up_rounded,
                  color: Colors.white70, size: 22),
            ),
            const Positioned(
              bottom: 7,
              child: Icon(Icons.keyboard_arrow_down_rounded,
                  color: Colors.white70, size: 22),
            ),
            Transform.translate(
              offset: thumb,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                      _fireCancelled
                          ? Icons.close_rounded
                          : Icons.gps_fixed_rounded,
                      color: Colors.white,
                      size: 34),
                  Text(t('duelFire'),
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 16)),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    return Stack(
      children: [
        Positioned(left: side, bottom: bottom, child: diamond),
        Positioned(right: sideR, bottom: bottomR, child: fireBtn),
      ],
    );
  }

  Widget _finishedOverlay(DuelState st) {
    final iWon = st.winnerId == _myId;
    final winnerName = iWon ? widget.myName : widget.otherName;
    return Positioned.fill(
      child: Stack(
        children: [
          Container(color: Colors.black.withValues(alpha: 0.55)),
          if (iWon)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(painter: _ConfettiPainter(time: _time)),
              ),
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 104,
                  height: 104,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: iWon
                          ? const [Color(0xFFFFD166), Color(0xFFFF9A56)]
                          : const [Color(0xFF4A2E6B), Color(0xFF241430)],
                    ),
                    border: Border.all(color: Colors.white70, width: 3),
                    boxShadow: [
                      BoxShadow(
                        color: (iWon ? const Color(0xFFFFD166) : Colors.black)
                            .withValues(alpha: 0.55),
                        blurRadius: 28,
                      ),
                    ],
                  ),
                  child: Icon(
                    iWon
                        ? Icons.emoji_events_rounded
                        : Icons.sports_martial_arts_rounded,
                    color: Colors.white,
                    size: 56,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  iWon ? t('duelYouWin') : t('duelYouLose'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 10)],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  winnerName,
                  style: const TextStyle(
                    color: Color(0xFFFFD166),
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                Text('$_myWins — $_otherWins',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 22),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton.icon(
                      key: const Key('duel-rematch'),
                      onPressed: widget.onRematch,
                      icon: const Icon(Icons.replay_rounded),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF2F7CF6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 26, vertical: 14),
                      ),
                      label: Text(t('duelRematch'),
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      key: const Key('duel-quit'),
                      onPressed: widget.onLeave ?? widget.onOtherGames,
                      icon: const Icon(Icons.flag_rounded),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 26, vertical: 14),
                      ),
                      label: Text(t('duelQuitLabel'),
                          style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter({required this.time});
  final double time;

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFFFD166),
      Color(0xFF2ED573),
      Color(0xFF2F7CF6),
      Color(0xFFFF6B4A),
      Color(0xFFFF6B9D),
    ];
    final rnd = math.Random(42);
    for (var i = 0; i < 110; i++) {
      final seedX = rnd.nextDouble();
      final speed = 60 + rnd.nextDouble() * 130;
      final sway = math.sin(time * 2.4 + i * 1.7) * 16;
      final x = seedX * size.width + sway;
      final y =
          (rnd.nextDouble() * size.height + time * speed) % (size.height + 30);
      final paint = Paint()..color = colors[i % colors.length];
      canvas.save();
      canvas.translate(x, y - 15);
      canvas.rotate(time * (2 + i % 5) + i);
      canvas.drawRect(const Rect.fromLTWH(-4, -2.5, 8, 5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => true;
}

class _DuelPainter extends CustomPainter {
  _DuelPainter({
    required this.time,
    required this.myPos,
    required this.otherPos,
    required this.myHp,
    required this.otherHp,
    required this.myBarrel,
    required this.otherBarrel,
    required this.aimAngle,
    required this.aiming,
    required this.flash,
    required this.shake,
    required this.bullets,
    this.myCrouch = false,
    this.otherCrouch = false,
    this.myFacing = 1,
    this.otherFacing = -1,
    this.myWalkPhase = 0,
    this.otherWalkPhase = 0,
    this.myMoving = false,
    this.otherMoving = false,
    this.myJump = 0,
    this.otherJump = 0,
  });

  final double time;
  final double myPos;
  final double otherPos;
  final int myHp;
  final int otherHp;
  final bool myBarrel;
  final bool otherBarrel;
  final double aimAngle;
  final bool aiming;
  final double flash;
  final double shake;
  final List<_Bullet> bullets;
  final bool myCrouch;
  final bool otherCrouch;
  final double myFacing;
  final double otherFacing;
  final double myWalkPhase;
  final double otherWalkPhase;
  final bool myMoving;
  final bool otherMoving;
  final double myJump;
  final double otherJump;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / DuelRules.sceneW;
    final sy = size.height / DuelRules.sceneH;
    canvas.save();
    canvas.scale(sx, sy);
    if (shake > 0) {
      canvas.translate(
          math.sin(time * 70) * 7 * shake, math.cos(time * 63) * 5 * shake);
    }
    _sky(canvas);
    _city(canvas);
    _roof(canvas, true);
    _roof(canvas, false);
    _covers(canvas, true);
    _covers(canvas, false);
    if (myBarrel) _barrel(canvas, true);
    if (otherBarrel) _barrel(canvas, false);
    _aimLine(canvas);
    _player(canvas, true, myPos, myHp, const Color(0xFF2F7CF6),
        crouch: myCrouch,
        facing: myFacing,
        walkPhase: myWalkPhase,
        moving: myMoving,
        jump: myJump);
    _player(canvas, false, otherPos, otherHp, const Color(0xFFFF6B4A),
        crouch: otherCrouch,
        facing: otherFacing,
        walkPhase: otherWalkPhase,
        moving: otherMoving,
        jump: otherJump);
    _drawBullets(canvas);
    canvas.restore();
  }

  void _sky(Canvas canvas) {
    final rect = const Rect.fromLTWH(0, 0, DuelRules.sceneW, DuelRules.sceneH);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF2B1055),
            Color(0xFF7597DE),
            Color(0xFFFF9A56),
            Color(0xFFFFD166),
          ],
          stops: [0, 0.45, 0.78, 1],
        ).createShader(rect),
    );
    // Solèy k ap kouche nan mitan.
    canvas.drawCircle(const Offset(640, 442), 92,
        Paint()..color = const Color(0xFFFFE3A3).withValues(alpha: 0.55));
    canvas.drawCircle(
        const Offset(640, 442), 64, Paint()..color = const Color(0xFFFFD166));
    // Nyaj dous.
    final cloud = Paint()..color = Colors.white.withValues(alpha: 0.20);
    for (final (cx, cy, r) in [
      (230.0, 170.0, 46.0),
      (1030.0, 150.0, 54.0),
      (640.0, 150.0, 38.0),
    ]) {
      canvas.drawCircle(Offset(cx, cy), r, cloud);
      canvas.drawCircle(Offset(cx + r, cy + 8), r * 0.72, cloud);
      canvas.drawCircle(Offset(cx - r, cy + 10), r * 0.66, cloud);
    }
  }

  void _city(Canvas canvas) {
    final far = Paint()
      ..color = const Color(0xFF3A2560).withValues(alpha: 0.75);
    final near = Paint()..color = const Color(0xFF241430);
    final heights = [
      210.0,
      300.0,
      170.0,
      350.0,
      240.0,
      320.0,
      190.0,
      280.0,
      230.0,
      330.0,
      200.0,
      260.0
    ];
    for (var i = 0; i < heights.length; i++) {
      final x = i * 112.0 - 20;
      canvas.drawRect(
          Rect.fromLTWH(x, DuelRules.sceneH - heights[i], 96, heights[i]),
          i.isEven ? far : near);
    }
    // Fenèt limen.
    final win = Paint()
      ..color = const Color(0xFFFFD166).withValues(alpha: 0.85);
    final rnd = math.Random(7);
    for (var i = 0; i < 90; i++) {
      final x = rnd.nextDouble() * DuelRules.sceneW;
      final y = 380 + rnd.nextDouble() * 280;
      canvas.drawRect(Rect.fromLTWH(x, y, 7, 10), win);
    }
    // Ri anba a ant de bilding yo.
    canvas.drawRect(const Rect.fromLTWH(540, 640, 200, 80),
        Paint()..color = const Color(0xFF170D26));
  }

  void _roof(Canvas canvas, bool left) {
    final x = left ? DuelRules.leftRoofX : DuelRules.rightRoofX;
    // Bilding lan.
    canvas.drawRect(
      Rect.fromLTWH(x, DuelRules.roofTop, DuelRules.roofW, 220),
      Paint()..color = const Color(0xFF33204D),
    );
    // Twati a.
    canvas.drawRect(
      Rect.fromLTWH(x - 8, DuelRules.roofTop - 14, DuelRules.roofW + 16, 16),
      Paint()..color = const Color(0xFF4A2E6B),
    );
    canvas.drawRect(
      Rect.fromLTWH(x - 8, DuelRules.roofTop - 14, DuelRules.roofW + 16, 4),
      Paint()..color = const Color(0xFFFF9A56).withValues(alpha: 0.8),
    );
    // Fenèt bilding lan.
    final win = Paint()
      ..color = const Color(0xFFFFD166).withValues(alpha: 0.75);
    for (var r = 0; r < 2; r++) {
      for (var c = 0; c < 6; c++) {
        canvas.drawRect(
            Rect.fromLTWH(
                x + 34 + c * 78, DuelRules.roofTop + 34 + r * 62, 26, 34),
            win);
      }
    }
  }

  void _covers(Canvas canvas, bool left) {
    for (final c in DuelRules.covers(left)) {
      final rect = Rect.fromLTWH(c.x, c.y, c.w, c.h);
      switch (c.kind) {
        case 'tank':
          // Tank dlo sou pye.
          final leg = Paint()
            ..color = const Color(0xFF2A1A40)
            ..strokeWidth = 7;
          canvas.drawLine(Offset(c.x + 14, c.y + c.h),
              Offset(c.x + 6, DuelRules.roofTop), leg);
          canvas.drawLine(Offset(c.x + c.w - 14, c.y + c.h),
              Offset(c.x + c.w - 6, DuelRules.roofTop), leg);
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(16)),
            Paint()..color = const Color(0xFF8A5A33),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
                Rect.fromLTWH(c.x, c.y, c.w, 18), const Radius.circular(16)),
            Paint()..color = const Color(0xFF6E4525),
          );
          final band = Paint()
            ..color = const Color(0xFF4A2E17)
            ..strokeWidth = 4;
          canvas.drawLine(
              Offset(c.x + 4, c.y + 30), Offset(c.x + c.w - 4, c.y + 30), band);
          canvas.drawLine(
              Offset(c.x + 4, c.y + 52), Offset(c.x + c.w - 4, c.y + 52), band);
        case 'crate':
          canvas.drawRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(6)),
            Paint()..color = const Color(0xFFB07A45),
          );
          final edge = Paint()
            ..color = const Color(0xFF7A4E26)
            ..strokeWidth = 5
            ..style = PaintingStyle.stroke;
          canvas.drawRect(rect.deflate(3), edge);
          canvas.drawLine(rect.topLeft, rect.bottomRight, edge);
          canvas.drawLine(rect.topRight, rect.bottomLeft, edge);
        default: // wall
          canvas.drawRect(rect, Paint()..color = const Color(0xFF6B5B8E));
          final brick = Paint()
            ..color = const Color(0xFF4A3D66)
            ..strokeWidth = 3;
          for (var y = c.y + 22; y < c.y + c.h; y += 22) {
            canvas.drawLine(Offset(c.x, y), Offset(c.x + c.w, y), brick);
          }
      }
    }
  }

  void _barrel(Canvas canvas, bool left) {
    final b = DuelRules.barrel(left);
    final rect =
        Rect.fromCenter(center: Offset(b.x, b.y), width: 44, height: 60);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(8)),
      Paint()..color = const Color(0xFFD92D20),
    );
    final band = Paint()
      ..color = const Color(0xFF8F1D14)
      ..strokeWidth = 5;
    canvas.drawLine(Offset(rect.left + 3, b.y - 14),
        Offset(rect.right - 3, b.y - 14), band);
    canvas.drawLine(Offset(rect.left + 3, b.y + 14),
        Offset(rect.right - 3, b.y + 14), band);
    // Senbòl dife.
    canvas.drawCircle(
        Offset(b.x, b.y), 9, Paint()..color = const Color(0xFFFFD166));
    canvas.drawCircle(
        Offset(b.x, b.y + 2), 5, Paint()..color = const Color(0xFFFF6B4A));
  }

  void _aimLine(Canvas canvas) {
    if (!aiming && flash <= 0) {
      // Ti liy vize toujou vizib, dous.
    }
    final g = DuelRules.gun(true, myPos, jump: myJump);
    final ang = aimAngle * math.pi / 180;
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: aiming ? 0.9 : 0.55)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i <= 9; i++) {
      final d = i * 34.0;
      final p = Offset(g.x + math.cos(ang) * d, g.y - math.sin(ang) * d);
      canvas.drawCircle(p, aiming ? 4.5 : 3.5, paint);
    }
    if (flash > 0) {
      canvas.drawCircle(
        Offset(g.x + 16, g.y),
        22 * flash + 6,
        Paint()..color = const Color(0xFFFFD166).withValues(alpha: flash),
      );
    }
  }

  void _player(Canvas canvas, bool mine, double pos, int hp, Color color,
      {bool crouch = false,
      double facing = 1,
      double walkPhase = 0,
      bool moving = false,
      double jump = 0}) {
    final cx = DuelRules.playerCx(mine, pos);
    final aimFacing = mine ? 1.0 : -1.0;
    final feetY = DuelRules.roofTop - 2 - jump;
    final airborne = jump > 2 && hp > 0;
    final walking = moving && hp > 0 && !airborne;
    final bob = hp > 0
        ? (walking
            ? -math.sin(walkPhase).abs() * 4
            : math.sin(time * 3.2 + (mine ? 0 : 2)) * 2)
        : 0.0;
    // Lonbray a rete atè, li vin pi piti lè pèsonaj la anlè.
    final shadowScale = 1 - (jump / DuelRules.jumpHeight) * 0.45;
    canvas.drawOval(
      Rect.fromCenter(
          center: Offset(cx, DuelRules.roofTop),
          width: 52 * shadowScale,
          height: 12 * shadowScale),
      Paint()
        ..color =
            Colors.black.withValues(alpha: 0.35 * shadowScale.clamp(0.4, 1.0)),
    );
    canvas.save();
    canvas.translate(cx, feetY + bob);
    if (walking) canvas.rotate(facing.sign * 0.06);
    if (crouch && hp > 0) canvas.scale(1, 0.62);
    if (hp <= 0) {
      // Tonbe: pèsonaj la kouche sou twati a.
      canvas.rotate(aimFacing * -1.35);
      canvas.translate(0, -6);
    }
    final body = Paint()..color = color;
    final dark = Paint()..color = const Color(0xFF1E2430);
    final skin = Paint()..color = const Color(0xFFB07A52);
    // Janm.
    final legPaint = Paint()
      ..color = const Color(0xFF232A38)
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round;
    final swing = walking ? math.sin(walkPhase) * 17 : 0.0;
    final liftA = walking ? math.max(0.0, math.cos(walkPhase)) * 7 : 0.0;
    final liftB = walking ? math.max(0.0, -math.cos(walkPhase)) * 7 : 0.0;
    if (airborne) {
      // Janm pliye anba kò a pandan sote a.
      canvas.drawLine(
          const Offset(0, -42), Offset(-16 * facing.sign, -18), legPaint);
      canvas.drawLine(Offset(-16 * facing.sign, -18),
          Offset(-8 * facing.sign, -4), legPaint);
      canvas.drawLine(
          const Offset(0, -42), Offset(18 * facing.sign, -22), legPaint);
      canvas.drawLine(Offset(18 * facing.sign, -22),
          Offset(24 * facing.sign, -8), legPaint);
    } else {
      canvas.drawLine(const Offset(0, -42),
          Offset(-11 * facing.sign + swing, -2 - liftA), legPaint);
      canvas.drawLine(const Offset(0, -42),
          Offset(13 * facing.sign - swing, -2 - liftB), legPaint);
    }
    if (walking) {
      // Ti pousyè anba pye yo.
      final dust = Paint()..color = Colors.white.withValues(alpha: 0.28);
      canvas.drawCircle(Offset(-facing.sign * 16, -3), 5, dust);
      canvas.drawCircle(Offset(-facing.sign * 26, -1), 3.5, dust);
    }
    // Kò (jilè).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
          const Rect.fromLTWH(-17, -82, 34, 46), const Radius.circular(11)),
      body,
    );
    canvas.drawRect(const Rect.fromLTWH(-17, -58, 34, 7),
        Paint()..color = Colors.black.withValues(alpha: 0.25));
    // Bra + zam vize devan.
    final arm = Paint()
      ..color = color
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    // Bra lib la balanse nan direksyon mouvman an.
    final freeSwing = walking ? math.sin(walkPhase) * 12 : 0.0;
    canvas.drawLine(
        const Offset(0, -74), Offset(-facing.sign * 14 + freeSwing, -46), arm);
    final ang = mine ? aimAngle * math.pi / 180 : 0.08;
    final hand =
        Offset(aimFacing * (22 + math.cos(ang) * 14), -64 - math.sin(ang) * 14);
    canvas.drawLine(const Offset(0, -74), hand, arm);
    canvas.drawCircle(hand, 6, skin);
    final gunPaint = Paint()
      ..color = dark.color
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      hand,
      Offset(hand.dx + aimFacing * math.cos(ang) * 30,
          hand.dy - math.sin(ang) * 30),
      gunPaint,
    );
    // Tèt + kas.
    canvas.drawCircle(Offset(facing.sign * 3, -94), 14, skin);
    canvas.drawArc(
      const Rect.fromLTWH(-16, -112, 32, 26),
      math.pi,
      math.pi,
      true,
      Paint()..color = color,
    );
    canvas.drawRect(Rect.fromLTWH(facing.sign > 0 ? 5 : -23, -99, 18, 5),
        Paint()..color = color);
    canvas.restore();
  }

  void _drawBullets(Canvas canvas) {
    for (final b in bullets) {
      if (!b.done) {
        final tail = Offset(b.x - b.vx * 0.008, b.y - b.vy * 0.008);
        canvas.drawLine(
          tail,
          Offset(b.x, b.y),
          Paint()
            ..color = const Color(0xFFFFE3A3)
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round,
        );
        canvas.drawCircle(Offset(b.x, b.y), 4, Paint()..color = Colors.white);
      } else {
        final r = 12 + b.hitAge * 90;
        final alpha = (1 - b.hitAge / 0.6).clamp(0, 1).toDouble();
        final color = b.hitKind == 'barrel'
            ? const Color(0xFFFF6B4A)
            : const Color(0xFFFFD166);
        canvas.drawCircle(Offset(b.hitX, b.hitY), r,
            Paint()..color = color.withValues(alpha: alpha * 0.75));
        canvas.drawCircle(Offset(b.hitX, b.hitY), r * 0.55,
            Paint()..color = Colors.white.withValues(alpha: alpha));
        // Etensèl.
        final spark = Paint()
          ..color = color.withValues(alpha: alpha)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;
        for (var i = 0; i < 8; i++) {
          final a = i * math.pi / 4 + b.hitAge * 3;
          canvas.drawLine(
            Offset(
                b.hitX + math.cos(a) * r * 0.7, b.hitY + math.sin(a) * r * 0.7),
            Offset(b.hitX + math.cos(a) * r * 1.25,
                b.hitY + math.sin(a) * r * 1.25),
            spark,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DuelPainter old) => true;
}
