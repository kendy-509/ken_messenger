import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'game_service.dart';
import 'ludo_service.dart';

/// Ken Ludo: tablo 15x15 klasik, Motion UI ble/vyolè Ken Messenger.
/// De foto fas a fas, limyè sou moun ki gen tou a, dez anime
/// (chif la soti sou sèvè a), pyon legal yo limen epi klike,
/// pyon an mache kaz pa kaz. Yon sèl ekran stab, san spinner.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7B61FF);
const _rose = Color(0xFFE5487A);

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

/// Pozisyon yon pyon sou tablo a (kolòn, ranje) an fraksyon kaz.
/// [slot] se nimewo pyon an (0..3) pou baz ak sant la.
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
    // Kolòn lakay: X ranje 7 kolòn 1..5, O ranje 7 kolòn 13..9.
    final i = progress - 51;
    return isX ? (1.0 + i, 7.0) : (13.0 - i, 7.0);
  }
  final abs = LudoRules.absoluteCell(isX, progress)!;
  final cell = ludoTrack[abs];
  return (cell.$1.toDouble(), cell.$2.toDouble());
}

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
    quad(0, q, const Color(0xFF22A06B));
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
  StreamSubscription<GameSession?>? _sessionSub;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _appliedSeq = -1;

  /// Pwon jan yo afiche a (animasyon kaz pa kaz ap mache sou li).
  List<int> _dispX = List.filled(4, LudoRules.base);
  List<int> _dispO = List.filled(4, LudoRules.base);
  bool _animating = false;
  LudoState? _pendingAnim;

  late final AnimationController _pulse;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;
  String get _me =>
      widget.myName.trim().isEmpty ? t('you') : widget.myName.trim();
  String get _other =>
      widget.otherName.trim().isEmpty ? t('you') : widget.otherName.trim();

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
    WidgetsBinding.instance.addObserver(this);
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
    _pulse.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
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

  void _applyState(LudoState st) {
    if (st.seq < _appliedSeq) return;
    final first = _appliedSeq < 0;
    _appliedSeq = st.seq;
    setState(() => _state = st);
    if (first) {
      setState(() {
        _dispX = List.from(st.pawnsX);
        _dispO = List.from(st.pawnsO);
      });
      return;
    }
    _pendingAnim = st;
    if (!_animating) _runAnim();
  }

  /// Pwon an mache kaz pa kaz jous li rive kote sèvè a di a;
  /// pyon kaptire a retounen lakay apre.
  Future<void> _runAnim() async {
    _animating = true;
    while (mounted && _pendingAnim != null) {
      final target = _pendingAnim!;
      _pendingAnim = null;
      // Jwenn pyon ki avanse a (yon sèl pa mouvman).
      var stepped = true;
      while (mounted && stepped) {
        stepped = false;
        for (final isX in [true, false]) {
          final disp = isX ? _dispX : _dispO;
          final goal = isX ? target.pawnsX : target.pawnsO;
          for (var i = 0; i < 4; i++) {
            if (disp[i] >= 0 && goal[i] > disp[i]) {
              setState(() {
                if (isX) {
                  _dispX = List.from(_dispX)..[i] = disp[i] + 1;
                } else {
                  _dispO = List.from(_dispO)..[i] = disp[i] + 1;
                }
              });
              stepped = true;
              await Future<void>.delayed(const Duration(milliseconds: 170));
              break;
            }
          }
          if (stepped) break;
        }
      }
      if (!mounted) break;
      // Rès la (soti baz, kaptire, fini): mete ajou dirèk.
      if (_dispX.join() != target.pawnsX.join() ||
          _dispO.join() != target.pawnsO.join()) {
        setState(() {
          _dispX = List.from(target.pawnsX);
          _dispO = List.from(target.pawnsO);
        });
        await Future<void>.delayed(const Duration(milliseconds: 220));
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
    });
    HapticFeedback.lightImpact();
    final rng = math.Random();
    final ticker = Timer.periodic(const Duration(milliseconds: 80), (_) {
      if (mounted) setState(() => _rollFace = 1 + rng.nextInt(6));
    });
    try {
      final results = await Future.wait([
        LudoService.instance.roll(widget.session.id),
        Future<void>.delayed(const Duration(milliseconds: 560)),
      ]);
      final next = results[0] as LudoState;
      if (mounted) {
        setState(() => _rollFace = next.lastDice ?? _rollFace);
        _applyState(next);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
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
    HapticFeedback.selectionClick();
    try {
      final next = await LudoService.instance.move(widget.session.id, pawn);
      if (mounted) _applyState(next);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
      _refresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _statusText(LudoState st) {
    if (st.finishedGame) {
      return st.winnerIsMe == true ? t('gameYouWin') : t('gameYouLose');
    }
    switch (st.lastEvent) {
      case 'no_move':
        return t('ludoNoMove');
      case 'three_six':
        return t('ludoThreeSix');
      case 'captured':
        return t('ludoCaptured');
      case 'pawn_home':
        return t('ludoPawnHome');
      case 'extra':
        return t('ludoExtra');
    }
    if (st.myTurn && st.phase == 'roll') return t('ludoRollHint');
    if (st.myTurn && st.phase == 'move') return t('ludoChoosePawn');
    return '$_other ${t('ludoPlaying')}';
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    if (st == null) {
      // Premye chajman: tablo a parèt touswit (san spinner),
      // eta sèvè a ranpli l nan yon bat je.
      return _board(null);
    }
    return Column(
      children: [
        _playersRow(st),
        const SizedBox(height: 10),
        _board(st),
        const SizedBox(height: 10),
        _diceRow(st),
      ],
    );
  }

  Widget _avatar(String? url, String name, double size) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: _blue.withValues(alpha: 0.15),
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
                fontWeight: FontWeight.w800,
                color: _blue,
              ),
            ),
    );
  }

  Widget _playersRow(LudoState st) {
    Widget player({
      required String name,
      required String? photo,
      required Color color,
      required int home,
      required bool isTurn,
    }) {
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isTurn ? color : Colors.transparent,
              width: 2,
            ),
            boxShadow: isTurn
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              _avatar(photo, name, 38),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        for (var i = 0; i < 4; i++)
                          Padding(
                            padding: const EdgeInsets.only(right: 3),
                            child: Icon(
                              Icons.home_rounded,
                              size: 14,
                              color: i < home
                                  ? color
                                  : _sub.withValues(alpha: 0.35),
                            ),
                          ),
                        Text(
                          '$home/4',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _sub,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final myColor = st.iAmX ? _blue : _rose;
    final otherColor = st.iAmX ? _rose : _blue;
    return Row(
      children: [
        player(
          name: _me,
          photo: widget.myPhotoUrl,
          color: myColor,
          home: st.myHome,
          isTurn: !st.finishedGame && st.myTurn,
        ),
        const SizedBox(width: 10),
        player(
          name: _other,
          photo: widget.otherPhotoUrl,
          color: otherColor,
          home: st.otherHome,
          isTurn: !st.finishedGame && !st.myTurn,
        ),
      ],
    );
  }

  Widget _board(LudoState? st) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: _violet.withValues(alpha: 0.28),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final side = constraints.maxWidth;
                  final cell = side / 15;
                  return Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _BoardPainter(dark: widget.dark),
                        ),
                      ),
                      if (st != null) ..._pawnWidgets(st, cell),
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

  List<Widget> _pawnWidgets(LudoState st, double cell) {
    // Konte pyon sou menm kaz pou yo pa kouvri youn lòt nèt.
    final positions = <String, List<(bool, int)>>{};
    for (final isX in [true, false]) {
      final disp = isX ? _dispX : _dispO;
      for (var i = 0; i < 4; i++) {
        final c = ludoPawnCell(isX, disp[i], i);
        positions.putIfAbsent('${c.$1}-${c.$2}', () => []).add((isX, i));
      }
    }
    final widgets = <Widget>[];
    for (final entry in positions.entries) {
      final group = entry.value;
      for (var k = 0; k < group.length; k++) {
        final (isX, slot) = group[k];
        final disp = isX ? _dispX : _dispO;
        final c = ludoPawnCell(isX, disp[slot], slot);
        final stacked = group.length > 1;
        final size = cell * (stacked ? 0.62 : 0.82);
        final dx = stacked ? (k % 2 - 0.5) * cell * 0.42 : 0.0;
        final dy = stacked ? (k ~/ 2 - 0.5) * cell * 0.42 : 0.0;
        final isMine = isX == st.iAmX;
        final legal =
            isMine &&
            st.myTurn &&
            st.phase == 'move' &&
            st.legal.contains(slot) &&
            !_busy;
        widgets.add(
          AnimatedPositioned(
            key: ValueKey('ludo-pawn-$isX-$slot'),
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeInOut,
            left: c.$1 * cell + (cell - size) / 2 + dx,
            top: c.$2 * cell + (cell - size) / 2 + dy,
            width: size,
            height: size,
            child: Semantics(
              button: legal,
              label: '${t('ludoPawn')} ${slot + 1}',
              child: GestureDetector(
                onTap: legal ? () => _movePawn(slot) : null,
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, child) {
                    final scale = legal ? 1 + _pulse.value * 0.16 : 1.0;
                    return Transform.scale(scale: scale, child: child);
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

  Widget _diceRow(LudoState st) {
    final canRoll = st.myTurn && st.phase == 'roll' && !_busy;
    final face = _rolling ? _rollFace : (st.dice ?? st.lastDice ?? 6);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Text(
                _statusText(st),
                key: ValueKey(_statusText(st)),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: _fg,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Semantics(
            button: canRoll,
            label: t('ludoRoll'),
            child: GestureDetector(
              onTap: canRoll ? _roll : null,
              child: AnimatedScale(
                scale: canRoll ? 1.0 : 0.92,
                duration: const Duration(milliseconds: 200),
                child: _DiceFace(value: face, active: canRoll || _rolling),
              ),
            ),
          ),
          if (canRoll) ...[
            const SizedBox(width: 10),
            ElevatedButton(
              onPressed: _roll,
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                t('ludoRoll'),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Pawn extends StatelessWidget {
  const _Pawn({required this.color, required this.legal});

  final Color color;
  final bool legal;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color.lerp(color, Colors.white, 0.45)!, color],
        ),
        border: Border.all(
          color: legal ? const Color(0xFFFFC94D) : Colors.white,
          width: legal ? 2.6 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: legal ? 0.65 : 0.45),
            blurRadius: legal ? 10 : 5,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _DiceFace extends StatelessWidget {
  const _DiceFace({required this.value, required this.active});

  final int value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Colors.white, Color(0xFFE9EDF7)],
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? _blue : Colors.black.withValues(alpha: 0.10),
          width: active ? 2.2 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: _blue.withValues(alpha: active ? 0.40 : 0.15),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: CustomPaint(painter: _DicePainter(value)),
    );
  }
}

class _DicePainter extends CustomPainter {
  const _DicePainter(this.value);
  final int value;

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
    final paint = Paint()..color = const Color(0xFF1B2A4A);
    for (final s in spots[value.clamp(1, 6)]!) {
      canvas.drawCircle(
        Offset(s.$1 * size.width, s.$2 * size.height),
        size.width * 0.085,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DicePainter old) => old.value != value;
}

/// Tablo a: baz 4 kwen, wout blan, kolòn lakay koulè, kaz sekirite
/// zetwal/kè, sant triyang. X ble anwo agòch, O woz anba adwat.
class _BoardPainter extends CustomPainter {
  const _BoardPainter({required this.dark});
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 15;
    final bg = Paint()
      ..color = dark ? const Color(0xFF14141A) : const Color(0xFFF4F6FC);
    canvas.drawRect(Offset.zero & size, bg);

    Rect rect(double c, double r, [double w = 1, double h = 1]) =>
        Rect.fromLTWH(c * cell, r * cell, w * cell, h * cell);

    // Baz yo.
    void base(double c, double r, Color color) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect(c, r, 6, 6), Radius.circular(cell * 0.5)),
        Paint()..color = color.withValues(alpha: dark ? 0.30 : 0.20),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect(c + 0.9, r + 0.9, 4.2, 4.2),
          Radius.circular(cell * 0.45),
        ),
        Paint()..color = dark ? const Color(0xFF1D1D24) : Colors.white,
      );
      for (final s in [(1.7, 1.7), (3.7, 1.7), (1.7, 3.7), (3.7, 3.7)]) {
        canvas.drawCircle(
          Offset((c + s.$1 + 0.5) * cell, (r + s.$2 + 0.5) * cell),
          cell * 0.52,
          Paint()..color = color.withValues(alpha: 0.28),
        );
        canvas.drawCircle(
          Offset((c + s.$1 + 0.5) * cell, (r + s.$2 + 0.5) * cell),
          cell * 0.52,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4
            ..color = color.withValues(alpha: 0.65),
        );
      }
    }

    base(0, 0, _blue);
    base(9, 0, _violet);
    base(0, 9, const Color(0xFF22A06B));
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

    // Wout prensipal la.
    for (var i = 0; i < ludoTrack.length; i++) {
      final (c, r) = ludoTrack[i];
      Color? fill;
      if (i == 0) fill = _blue.withValues(alpha: 0.55);
      if (i == 26) fill = _rose.withValues(alpha: 0.55);
      if (i == 13) fill = _violet.withValues(alpha: 0.35);
      if (i == 39) fill = const Color(0xFF22A06B).withValues(alpha: 0.35);
      drawCell(c, r, fill);
      if (LudoRules.safeCells.contains(i)) {
        _drawStar(
          canvas,
          Offset((c + 0.5) * cell, (r + 0.5) * cell),
          cell * 0.30,
          dark ? Colors.white54 : const Color(0xFF8A8A93),
        );
      }
    }

    // Kolòn lakay yo (4 koulè klasik, X/O yo pi fò).
    for (var i = 1; i <= 5; i++) {
      drawCell(i, 7, _blue.withValues(alpha: 0.75)); // X
      drawCell(14 - i, 7, _rose.withValues(alpha: 0.75)); // O
      drawCell(7, i, _violet.withValues(alpha: 0.45));
      drawCell(7, 14 - i, const Color(0xFF22A06B).withValues(alpha: 0.45));
    }

    // Sant la: 4 triyang.
    final center = rect(6, 6, 3, 3);
    final mid = center.center;
    void tri(Offset a, Offset b, Color color) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy)
        ..lineTo(mid.dx, mid.dy)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.85));
    }

    tri(center.topLeft, center.bottomLeft, _blue);
    tri(center.topLeft, center.topRight, _violet);
    tri(center.topRight, center.bottomRight, _rose);
    tri(center.bottomLeft, center.bottomRight, const Color(0xFF22A06B));
    canvas.drawRect(center, border);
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
  bool shouldRepaint(_BoardPainter old) => old.dark != dark;
}
