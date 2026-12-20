import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'ludo_service.dart';

/// Ken Ludo v2: Ludo klasik 2 jwè, reyalis, pwòp style Ken Messenger.
/// Chak jwè wè pwòp bò pa l ANBA sou pwòp telefòn li, advèsè a ANLÈ
/// (rotasyon jeyometri 0°/180°, san mirwa; kat/nom/dez rete dwat).
/// Dez la bò kat jwè aktif la, li vire/tonbe, pyon legal yo klere
/// ak mak destinasyon, pyon an mache kaz pa kaz, kaptire a vole
/// retounen lakay. Dez la soti sou sèvè a, anti-triche.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7B61FF);
const _rose = Color(0xFFE5487A);
const _green = Color(0xFF22A06B);
const _gold = Color(0xFFFFC94D);

/// Kowodone (kolòn, ranje) 52 kaz wout la, depi kaz depa X (1,6).
final List<(int, int)> ludoTrack = _buildTrack();

List<(int, int)> _buildTrack() {
  final cells = <(int, int)>[];
  for (var c = 1; c <= 5; c++) {
    cells.add((c, 6));
  }
  for (var r = 5; r >= 0; r--) {
    cells.add((6, r));
  }
  cells.add((7, 0));
  for (var r = 0; r <= 5; r++) {
    cells.add((8, r));
  }
  for (var c = 9; c <= 14; c++) {
    cells.add((c, 6));
  }
  cells.add((14, 7));
  for (var c = 14; c >= 9; c--) {
    cells.add((c, 8));
  }
  for (var r = 9; r <= 14; r++) {
    cells.add((8, r));
  }
  cells.add((7, 14));
  for (var r = 14; r >= 9; r--) {
    cells.add((6, r));
  }
  for (var c = 5; c >= 0; c--) {
    cells.add((c, 8));
  }
  cells.add((0, 7));
  cells.add((0, 6));
  return cells;
}

/// Pozisyon kanonik yon pyon sou tablo a (kolòn, ranje) an fraksyon kaz.
/// X ble anwo agòch, O woz anba adwat nan eta kanonik sèvè a.
(double, double) ludoPawnCell(bool isX, int progress, int slot) {
  if (progress == LudoRules.base) {
    const spots = [(1.7, 1.7), (3.7, 1.7), (1.7, 3.7), (3.7, 3.7)];
    final s = spots[slot];
    return isX ? s : (14 - s.$1, 14 - s.$2);
  }
  if (progress == LudoRules.finished) {
    const spots = [(6.9, 6.9), (7.6, 6.9), (6.9, 7.6), (7.6, 7.6)];
    return spots[slot];
  }
  if (progress >= 51) {
    final i = progress - 51;
    return isX ? (1.0 + i, 7.0) : (13.0 - i, 7.0);
  }
  final abs = LudoRules.absoluteCell(isX, progress)!;
  final cell = ludoTrack[abs];
  return (cell.$1.toDouble(), cell.$2.toDouble());
}

/// Rotasyon vizyèl 180° (pa mirwa): pwòp bò jwè a anba, advèsè anlè.
/// Jwè X wè tablo a vire (baz ble li anba), jwè O wè l dwat
/// (baz woz li anba deja nan eta kanonik la).
bool ludoRotateFor(bool iAmX) => iAmX;

(double, double) ludoViewCell((double, double) cell, bool rotate) =>
    rotate ? (14 - cell.$1, 14 - cell.$2) : cell;

(double, double) ludoPawnViewCell(
  bool isX,
  int progress,
  int slot,
  bool rotate,
) => ludoViewCell(ludoPawnCell(isX, progress, slot), rotate);

/// Pwogrè destinasyon yon pyon legal ak dez la (mak destinasyon).
int ludoDestinationProgress(int progress, int dice) =>
    progress == LudoRules.base ? 0 : progress + dice;

class LudoLogo extends StatelessWidget {
  const LudoLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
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
      child: CustomPaint(painter: _LudoLogoPainter()),
    );
  }
}

class _LudoLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final q = size.width / 2;
    void quad(double x, double y, Color c) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x + 3, y + 3, q - 6, q - 6),
          const Radius.circular(7),
        ),
        Paint()..color = c.withValues(alpha: 0.22),
      );
      canvas.drawCircle(Offset(x + q / 2, y + q / 2), 5.2, Paint()..color = c);
      canvas.drawCircle(
        Offset(x + q / 2, y + q / 2),
        5.2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = Colors.white,
      );
    }

    quad(0, 0, _blue);
    quad(q, 0, _violet);
    quad(0, q, _green);
    quad(q, q, _rose);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LudoTable extends StatefulWidget {
  const LudoTable({
    super.key,
    required this.dark,
    required this.session,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
  });

  final bool dark;
  final GameSession session;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  @override
  State<LudoTable> createState() => _LudoTableState();
}

class _LudoTableState extends State<LudoTable>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  LudoState? _state;
  bool _busy = false;
  bool _rolling = false;
  int _rollFace = 6;
  double _diceTurns = 0;
  StreamSubscription<GameSession?>? _sessionSub;
  StreamSubscription<Map<String, dynamic>?>? _profileSub;
  String _profileName = '';
  String? _profilePhoto;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _appliedSeq = -1;
  int _autoSeq = -1;
  bool _sound = true;
  bool _vibrate = true;
  String? _banner;
  Timer? _bannerTimer;

  List<int> _dispX = List.filled(4, LudoRules.base);
  List<int> _dispO = List.filled(4, LudoRules.base);
  bool _animating = false;
  LudoState? _pendingAnim;
  (bool, int)? _hop;
  final Set<String> _flyKeys = {};

  late final AnimationController _pulse;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;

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

  String? get _myPhoto =>
      (_profilePhoto != null && _profilePhoto!.isNotEmpty)
          ? _profilePhoto
          : widget.myPhotoUrl;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addObserver(this);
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
            _refresh();
          }
        });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionSub?.cancel();
    _profileSub?.cancel();
    _bannerTimer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _tick({bool strong = false}) {
    // Dous epi kout, pa twò fò, paramèt pataje tout jwèt yo.
    GameFx.sound.value = _sound;
    GameFx.vibrate.value = _vibrate;
    GameFx.play(strength: strong ? 2 : 1);
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await LudoService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (_) {
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  void _showBanner(String text) {
    _bannerTimer?.cancel();
    setState(() => _banner = text);
    _bannerTimer = Timer(const Duration(milliseconds: 1700), () {
      if (mounted) setState(() => _banner = null);
    });
  }

  void _applyState(LudoState st) {
    if (st.seq < _appliedSeq) return;
    final first = _appliedSeq < 0;
    final isNew = st.seq > _appliedSeq;
    _appliedSeq = st.seq;
    setState(() => _state = st);
    if (first) {
      setState(() {
        _dispX = List.from(st.pawnsX);
        _dispO = List.from(st.pawnsO);
      });
    } else {
      _pendingAnim = st;
      if (!_animating) _runAnim();
    }
    if (isNew && !first) {
      switch (st.lastEvent) {
        case 'captured':
          _showBanner('⚔️ ${t('ludoCaptured')}');
          _tick(strong: true);
        case 'pawn_home':
          _showBanner('🏠 ${t('ludoPawnHome')}');
          _tick(strong: true);
        case 'extra':
          _showBanner('🎲 ${t('ludoExtra')}');
        case 'no_move':
          _showBanner(t('ludoNoMove'));
        case 'three_six':
          _showBanner(t('ludoThreeSix'));
      }
    }
    // Yon sèl mouvman legal: jwe l otomatikman apre yon ti poz.
    if (st.myTurn &&
        st.phase == 'move' &&
        st.legal.length == 1 &&
        _autoSeq != st.seq &&
        !_busy) {
      _autoSeq = st.seq;
      final pawn = st.legal.first;
      Future<void>.delayed(const Duration(milliseconds: 750), () {
        if (mounted && _state?.seq == st.seq) _movePawn(pawn);
      });
    }
  }

  /// Pwon an mache kaz pa kaz; pyon kaptire a vole retounen lakay.
  Future<void> _runAnim() async {
    _animating = true;
    while (mounted && _pendingAnim != null) {
      final target = _pendingAnim!;
      _pendingAnim = null;
      var stepped = true;
      while (mounted && stepped) {
        stepped = false;
        for (final isX in [true, false]) {
          final disp = isX ? _dispX : _dispO;
          final goal = isX ? target.pawnsX : target.pawnsO;
          for (var i = 0; i < 4; i++) {
            if (disp[i] >= 0 && goal[i] > disp[i]) {
              setState(() {
                _hop = (isX, i);
                if (isX) {
                  _dispX = List.from(_dispX)..[i] = disp[i] + 1;
                } else {
                  _dispO = List.from(_dispO)..[i] = disp[i] + 1;
                }
              });
              _tick();
              stepped = true;
              await Future<void>.delayed(const Duration(milliseconds: 210));
              break;
            }
          }
          if (stepped) break;
        }
      }
      if (!mounted) break;
      setState(() => _hop = null);
      if (_dispX.join() != target.pawnsX.join() ||
          _dispO.join() != target.pawnsO.join()) {
        // Kaptire: pyon ki retounen baz la vole (animasyon long).
        final fly = <String>{};
        for (final isX in [true, false]) {
          final disp = isX ? _dispX : _dispO;
          final goal = isX ? target.pawnsX : target.pawnsO;
          for (var i = 0; i < 4; i++) {
            if (disp[i] >= 0 && goal[i] == LudoRules.base) {
              fly.add('$isX-$i');
            }
          }
        }
        setState(() {
          _flyKeys
            ..clear()
            ..addAll(fly);
          _dispX = List.from(target.pawnsX);
          _dispO = List.from(target.pawnsO);
        });
        await Future<void>.delayed(
          Duration(milliseconds: fly.isEmpty ? 240 : 680),
        );
        if (mounted) setState(() => _flyKeys.clear());
      }
    }
    _animating = false;
  }

  Future<void> _roll() async {
    final st = _state;
    if (_busy || st == null || !st.myTurn || st.phase != 'roll') return;
    setState(() {
      _busy = true;
      _rolling = true;
      _diceTurns += 2;
    });
    _tick(strong: true);
    final rng = math.Random();
    final ticker = Timer.periodic(const Duration(milliseconds: 75), (_) {
      if (mounted) setState(() => _rollFace = 1 + rng.nextInt(6));
    });
    try {
      final results = await Future.wait([
        LudoService.instance.roll(widget.session.id),
        Future<void>.delayed(const Duration(milliseconds: 720)),
      ]);
      final next = results[0] as LudoState;
      if (mounted) {
        setState(() => _rollFace = next.lastDice ?? _rollFace);
        _tick();
        _applyState(next);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t('error'))));
      }
      _refresh();
    } finally {
      ticker.cancel();
      if (mounted) {
        setState(() {
          _busy = false;
          _rolling = false;
        });
      }
    }
  }

  Future<void> _movePawn(int pawn) async {
    final st = _state;
    if (_busy || st == null || !st.myTurn || st.phase != 'move') return;
    if (!st.legal.contains(pawn)) return;
    setState(() => _busy = true);
    _tick();
    try {
      final next = await LudoService.instance.move(widget.session.id, pawn);
      if (mounted) _applyState(next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t('error'))));
      }
      _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusText(LudoState st) {
    if (st.finishedGame) {
      return st.winnerIsMe == true
          ? '🏆 $_me'
          : '🏆 $_other';
    }
    if (st.myTurn && st.phase == 'roll') return '$_me · ${t('ludoTapDice')}';
    if (st.myTurn && st.phase == 'move') return t('ludoChoosePawn');
    return '$_other ${t('ludoPlaying')}';
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    if (st == null) return _board(null, false);
    // Advèsè anlè, tablo a, mwen anba: pwòp bò pa m anba toujou.
    return Column(
      children: [
        LiveGamePhotoBuilder(
          session: widget.session,
          fallbackUrl: widget.otherPhotoUrl,
          builder: (photo) => _playerCard(
            name: _other,
            photo: photo,
          color: st.iAmX ? _rose : _blue,
          home: st.otherHome,
          isTurn: !st.finishedGame && !st.myTurn,
            diceValue: !st.myTurn ? (st.dice ?? st.lastDice ?? 6) : null,
            canRoll: false,
          ),
        ),
        const SizedBox(height: 10),
        _board(st, ludoRotateFor(st.iAmX)),
        const SizedBox(height: 10),
        _playerCard(
          name: _me,
          photo: _myPhoto,
          color: st.iAmX ? _blue : _rose,
          home: st.myHome,
          isTurn: !st.finishedGame && st.myTurn,
          diceValue: _rolling
              ? _rollFace
              : (st.myTurn ? (st.dice ?? st.lastDice ?? 6) : null),
          canRoll: st.myTurn && st.phase == 'roll' && !_busy,
          status: _statusText(st),
          mine: true,
        ),
      ],
    );
  }

  Widget _avatar(String? url, String name, Color color, double size) {
    final has = url != null && url.isNotEmpty;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2.4),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: ClipOval(
        child: has
            ? CachedNetImage(
                url: url,
                width: size,
                height: size,
                cacheWidth: (size * 3).round(),
              )
            : Container(
                color: color.withValues(alpha: 0.16),
                alignment: Alignment.center,
                child: Text(
                  name.trim().isEmpty ? 'K' : name.trim()[0].toUpperCase(),
                  style: TextStyle(
                    fontSize: size * 0.42,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
      ),
    );
  }

  Widget _playerCard({
    required String name,
    required String? photo,
    required Color color,
    required int home,
    required bool isTurn,
    required int? diceValue,
    required bool canRoll,
    String? status,
    bool mine = false,
  }) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: isTurn ? color : Colors.transparent,
          width: 2.2,
        ),
        boxShadow: isTurn
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ]
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Row(
        children: [
          _avatar(photo, name, color, 44),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: _fg,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    for (var i = 0; i < 4; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: Icon(
                          Icons.home_rounded,
                          size: 15,
                          color: i < home
                              ? color
                              : _sub.withValues(alpha: 0.35),
                        ),
                      ),
                    Text(
                      '$home/4',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _sub,
                      ),
                    ),
                    if (status != null) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: Text(
                            status,
                            key: ValueKey(status),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isTurn ? color : _sub,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (mine) ...[
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _sound = !_sound),
              icon: Icon(
                _sound ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                size: 20,
                color: _sub,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _vibrate = !_vibrate),
              icon: Icon(
                _vibrate
                    ? Icons.vibration_rounded
                    : Icons.phone_android_rounded,
                size: 20,
                color: _sub,
              ),
            ),
          ],
          if (diceValue != null)
            Semantics(
              button: canRoll,
              label: t('ludoRoll'),
              child: GestureDetector(
                onTap: canRoll ? _roll : null,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    final scale = canRoll ? 1 + _pulse.value * 0.07 : 1.0;
                    return Transform.scale(scale: scale, child: child);
                  },
                  child: AnimatedRotation(
                    turns: mine && _rolling ? _diceTurns : 0,
                    duration: const Duration(milliseconds: 720),
                    curve: Curves.easeOutCubic,
                    child: _DiceFace(
                      value: diceValue,
                      active: canRoll || (mine && _rolling),
                      color: color,
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(width: 58),
        ],
      ),
    );
  }

  Widget _board(LudoState? st, bool rotate) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_blue, _violet, _rose],
              ),
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: _violet.withValues(alpha: 0.35),
                  blurRadius: 26,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(23),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final side = constraints.maxWidth;
                  final cell = side / 15;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _BoardPainter(
                            dark: widget.dark,
                            rotate: rotate,
                          ),
                        ),
                      ),
                      if (st != null) ..._destinationMarkers(st, cell, rotate),
                      if (st != null) ..._pawnWidgets(st, cell, rotate),
                      if (_banner != null)
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 250),
                              child: Container(
                                key: ValueKey(_banner),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: _gold.withValues(alpha: 0.7),
                                  ),
                                ),
                                child: Text(
                                  _banner!,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (st != null && st.finishedGame)
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: 0.45),
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  '🏆',
                                  style: TextStyle(fontSize: 56),
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  st.winnerIsMe == true ? _me : _other,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                Text(
                                  '${st.myHome} - ${st.otherHome}',
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _destinationMarkers(LudoState st, double cell, bool rotate) {
    if (!st.myTurn || st.phase != 'move' || st.dice == null || _busy) {
      return const [];
    }
    final widgets = <Widget>[];
    for (final slot in st.legal) {
      final dest = ludoDestinationProgress(st.myPawns[slot], st.dice!);
      final c = ludoPawnViewCell(st.iAmX, dest, slot, rotate);
      widgets.add(
        Positioned(
          left: c.$1 * cell + cell * 0.14,
          top: c.$2 * cell + cell * 0.14,
          width: cell * 0.72,
          height: cell * 0.72,
          child: AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) => Opacity(
              opacity: 0.45 + _pulse.value * 0.5,
              child: child,
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: _gold, width: 2.6),
                color: _gold.withValues(alpha: 0.18),
              ),
            ),
          ),
        ),
      );
    }
    return widgets;
  }

  List<Widget> _pawnWidgets(LudoState st, double cell, bool rotate) {
    final positions = <String, List<(bool, int)>>{};
    for (final isX in [true, false]) {
      final disp = isX ? _dispX : _dispO;
      for (var i = 0; i < 4; i++) {
        final c = ludoPawnViewCell(isX, disp[i], i, rotate);
        positions.putIfAbsent('${c.$1}-${c.$2}', () => []).add((isX, i));
      }
    }
    final widgets = <Widget>[];
    // Pwon legal yo anlè pou peze fasil.
    final entries = positions.entries.toList()
      ..sort((a, b) {
        bool hasLegal(MapEntry<String, List<(bool, int)>> e) => e.value.any(
          (p) => p.$1 == st.iAmX && st.legal.contains(p.$2),
        );
        return (hasLegal(a) ? 1 : 0) - (hasLegal(b) ? 1 : 0);
      });
    for (final entry in entries) {
      final group = entry.value;
      for (var k = 0; k < group.length; k++) {
        final (isX, slot) = group[k];
        final disp = isX ? _dispX : _dispO;
        final c = ludoPawnViewCell(isX, disp[slot], slot, rotate);
        final stacked = group.length > 1;
        final size = cell * (stacked ? 0.66 : 0.92);
        final dx = stacked ? (k % 2 - 0.5) * cell * 0.44 : 0.0;
        final dy = stacked ? (k ~/ 2 - 0.5) * cell * 0.44 : 0.0;
        final isMine = isX == st.iAmX;
        final legal =
            isMine &&
            st.myTurn &&
            st.phase == 'move' &&
            st.legal.contains(slot) &&
            !_busy;
        final flying = _flyKeys.contains('$isX-$slot');
        final hopping = _hop == (isX, slot);
        widgets.add(
          AnimatedPositioned(
            key: ValueKey('ludo-pawn-$isX-$slot'),
            duration: Duration(milliseconds: flying ? 650 : 200),
            curve: flying ? Curves.easeInOutCubic : Curves.easeInOut,
            left: c.$1 * cell + (cell - size) / 2 + dx,
            top: c.$2 * cell + (cell - size) / 2 + dy,
            width: size,
            height: size,
            child: Semantics(
              button: legal,
              label: '${t('ludoPawn')} ${slot + 1}',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: legal ? () => _movePawn(slot) : null,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    var scale = legal ? 1 + _pulse.value * 0.14 : 1.0;
                    if (hopping) scale *= 1.22;
                    if (flying) scale *= 1.3;
                    return Transform.translate(
                      offset: Offset(0, hopping ? -cell * 0.16 : 0),
                      child: Transform.scale(scale: scale, child: child),
                    );
                  },
                  child: _Pawn(color: isX ? _blue : _rose, legal: legal),
                ),
              ),
            ),
          ),
        );
      }
    }
    return widgets;
  }
}

/// Pwon pin 3D brilyan: gradyan, pwen limyè, lonbraj, bag blan/lò.
class _Pawn extends StatelessWidget {
  const _Pawn({required this.color, required this.legal});

  final Color color;
  final bool legal;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _PawnPainter(color: color, legal: legal));
  }
}

class _PawnPainter extends CustomPainter {
  const _PawnPainter({required this.color, required this.legal});
  final Color color;
  final bool legal;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final center = Offset(w / 2, h * 0.42);
    // Lonbraj eliptik anba.
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w / 2, h * 0.90),
        width: w * 0.78,
        height: h * 0.20,
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.28),
    );
    // Kò pin lan.
    final body = Path()
      ..moveTo(w * 0.50, h * 0.94)
      ..quadraticBezierTo(w * 0.16, h * 0.66, w * 0.18, h * 0.42)
      ..arcToPoint(
        Offset(w * 0.82, h * 0.42),
        radius: Radius.circular(w * 0.32),
        clockwise: true,
      )
      ..quadraticBezierTo(w * 0.84, h * 0.66, w * 0.50, h * 0.94)
      ..close();
    final light = Color.lerp(color, Colors.white, 0.55)!;
    final dark = Color.lerp(color, Colors.black, 0.28)!;
    canvas.drawPath(
      body,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [light, color, dark],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = legal ? 2.6 : 1.8
        ..color = legal ? _gold : Colors.white,
    );
    if (legal) {
      canvas.drawCircle(
        center,
        w * 0.46,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = _gold.withValues(alpha: 0.55),
      );
    }
    // Sèk anndan + pwen limyè.
    canvas.drawCircle(center, w * 0.20, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      w * 0.20,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = dark.withValues(alpha: 0.55),
    );
    canvas.drawCircle(
      Offset(w * 0.36, h * 0.26),
      w * 0.09,
      Paint()..color = Colors.white.withValues(alpha: 0.85),
    );
  }

  @override
  bool shouldRepaint(_PawnPainter old) =>
      old.color != color || old.legal != legal;
}

class _DiceFace extends StatelessWidget {
  const _DiceFace({
    required this.value,
    required this.active,
    required this.color,
  });

  final int value;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 58,
      height: 58,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE4E9F6)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: active ? color : Colors.black.withValues(alpha: 0.10),
          width: active ? 2.6 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: active ? 0.45 : 0.16),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: CustomPaint(painter: _DicePainter(value, color)),
    );
  }
}

class _DicePainter extends CustomPainter {
  const _DicePainter(this.value, this.color);
  final int value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const spots = <int, List<(double, double)>>{
      1: [(0.5, 0.5)],
      2: [(0.28, 0.28), (0.72, 0.72)],
      3: [(0.25, 0.25), (0.5, 0.5), (0.75, 0.75)],
      4: [(0.28, 0.28), (0.72, 0.28), (0.28, 0.72), (0.72, 0.72)],
      5: [(0.25, 0.25), (0.75, 0.25), (0.5, 0.5), (0.25, 0.75), (0.75, 0.75)],
      6: [
        (0.28, 0.22),
        (0.72, 0.22),
        (0.28, 0.5),
        (0.72, 0.5),
        (0.28, 0.78),
        (0.72, 0.78),
      ],
    };
    final paint = Paint()
      ..color = value == 6 ? _rose : const Color(0xFF1B2A4A);
    for (final s in spots[value.clamp(1, 6)]!) {
      final c = Offset(s.$1 * size.width, s.$2 * size.height);
      canvas.drawCircle(
        c + const Offset(0.8, 1.2),
        size.width * 0.088,
        Paint()..color = Colors.black.withValues(alpha: 0.18),
      );
      canvas.drawCircle(c, size.width * 0.088, paint);
    }
  }

  @override
  bool shouldRepaint(_DicePainter old) =>
      old.value != value || old.color != color;
}

/// Tablo a: baz 4 kwen, wout blan, kolòn lakay koulè, kaz sekirite
/// zetwal, flèch depa, sant triyang. [rotate] vire jeyometri a 180°
/// pou pwòp bò jwè a anba; koulè yo rete idantite jwè yo.
class _BoardPainter extends CustomPainter {
  const _BoardPainter({required this.dark, required this.rotate});
  final bool dark;
  final bool rotate;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 15;
    if (rotate) {
      canvas.translate(size.width, size.height);
      canvas.rotate(math.pi);
    }
    final bg = Paint()
      ..color = dark ? const Color(0xFF14141A) : const Color(0xFFF4F6FC);
    canvas.drawRect(Offset.zero & size, bg);

    Rect rect(double c, double r, [double w = 1, double h = 1]) =>
        Rect.fromLTWH(c * cell, r * cell, w * cell, h * cell);

    void base(double c, double r, Color color) {
      final outer = RRect.fromRectAndRadius(
        rect(c, r, 6, 6),
        Radius.circular(cell * 0.5),
      );
      canvas.drawRRect(
        outer,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              color.withValues(alpha: dark ? 0.42 : 0.30),
              color.withValues(alpha: dark ? 0.22 : 0.14),
            ],
          ).createShader(rect(c, r, 6, 6)),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect(c + 0.9, r + 0.9, 4.2, 4.2),
          Radius.circular(cell * 0.45),
        ),
        Paint()..color = dark ? const Color(0xFF1D1D24) : Colors.white,
      );
      for (final s in [(1.7, 1.7), (3.7, 1.7), (1.7, 3.7), (3.7, 3.7)]) {
        final center = Offset((c + s.$1 + 0.5) * cell, (r + s.$2 + 0.5) * cell);
        canvas.drawCircle(
          center,
          cell * 0.52,
          Paint()..color = color.withValues(alpha: 0.24),
        );
        canvas.drawCircle(
          center,
          cell * 0.52,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = color.withValues(alpha: 0.75),
        );
      }
    }

    base(0, 0, _blue);
    base(9, 0, _violet);
    base(0, 9, _green);
    base(9, 9, _rose);

    final cellPaint = Paint()
      ..color = dark ? const Color(0xFF23232C) : Colors.white;
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = dark
          ? Colors.white.withValues(alpha: 0.10)
          : Colors.black.withValues(alpha: 0.10);

    void drawCell(int c, int r, [Color? fill]) {
      final rr = RRect.fromRectAndRadius(
        rect(c.toDouble(), r.toDouble()).deflate(0.7),
        Radius.circular(cell * 0.16),
      );
      canvas.drawRRect(rr, fill == null ? cellPaint : (Paint()..color = fill));
      canvas.drawRRect(rr, border);
    }

    for (var i = 0; i < ludoTrack.length; i++) {
      final (c, r) = ludoTrack[i];
      Color? fill;
      if (i == 0) fill = _blue.withValues(alpha: 0.60);
      if (i == 26) fill = _rose.withValues(alpha: 0.60);
      if (i == 13) fill = _violet.withValues(alpha: 0.38);
      if (i == 39) fill = _green.withValues(alpha: 0.38);
      drawCell(c, r, fill);
      if (LudoRules.safeCells.contains(i)) {
        _drawStar(
          canvas,
          Offset((c + 0.5) * cell, (r + 0.5) * cell),
          cell * 0.32,
          (i == 0 || i == 26) ? Colors.white : _gold,
        );
      }
    }

    for (var i = 1; i <= 5; i++) {
      drawCell(i, 7, _blue.withValues(alpha: 0.80));
      drawCell(14 - i, 7, _rose.withValues(alpha: 0.80));
      drawCell(7, i, _violet.withValues(alpha: 0.48));
      drawCell(7, 14 - i, _green.withValues(alpha: 0.48));
    }

    final center = rect(6, 6, 3, 3);
    final mid = center.center;
    void tri(Offset a, Offset b, Color color) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(mid.dx, mid.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.88));
    }

    tri(center.topLeft, center.bottomLeft, _blue);
    tri(center.topLeft, center.topRight, _violet);
    tri(center.topRight, center.bottomRight, _rose);
    tri(center.bottomLeft, center.bottomRight, _green);
    canvas.drawRect(center, border);
    canvas.drawCircle(
      mid,
      cell * 0.30,
      Paint()..color = Colors.white.withValues(alpha: 0.92),
    );
    _drawStar(canvas, mid, cell * 0.22, _gold);
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Color color) {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? radius : radius * 0.45;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(
        center.dx + r * math.cos(angle),
        center.dy + r * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.dark != dark || old.rotate != rotate;
}
