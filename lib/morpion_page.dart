import 'dart:async';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'ken_log.dart';
import 'morpion_service.dart';

/// Morpion 5 anndan Ken Messenger: menm konsepsyon demo a Kendy
/// te apwouve a (lannwit ble fonse, X syan, O zoranj, liy jòn
/// viktwa), men 1v1 an tan reyèl sèlman — okenn bot. Tab la
/// chita sou tout ekran an san defile: wotè a kalkile apati
/// espas ki rete a, enfòmasyon yo konpak anlè, aksyon yo anba.
const _navy = Color(0xFF060F24);
const _navyCard = Color(0xFF0B1B3A);
const _cell = Color(0xFF12295C);
const _cyan = Color(0xFF38E1FF);
const _amber = Color(0xFFFBBF24);
const _winYellow = Color(0xFFFACC15);

class MorpionLogo extends StatelessWidget {
  const MorpionLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: _navy,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _cyan.withValues(alpha: 0.45)),
      ),
      child: CustomPaint(painter: _MorpionLogoPainter()),
    );
  }
}

class _MorpionLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 4;
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.4;
    for (var i = 1; i < 4; i++) {
      canvas.drawLine(
          Offset(cell * i, 4), Offset(cell * i, size.height - 4), grid);
      canvas.drawLine(
          Offset(4, cell * i), Offset(size.width - 4, cell * i), grid);
    }
    final xPaint = Paint()
      ..color = _cyan
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    final oPaint = Paint()
      ..color = _amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2;
    // 3 X an dyagonal + 1 O: lide 5 an liy la an ti fòm.
    for (var i = 0; i < 3; i++) {
      final cx = (i + 0.5) * cell + cell * 0.5;
      final cy = (i + 0.5) * cell;
      final r = cell * 0.26;
      canvas.drawLine(Offset(cx - r, cy - r), Offset(cx + r, cy + r), xPaint);
      canvas.drawLine(Offset(cx + r, cy - r), Offset(cx - r, cy + r), xPaint);
    }
    canvas.drawCircle(
        Offset(cell * 0.5, cell * 3.5), cell * 0.28, oPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class MorpionTable extends StatefulWidget {
  const MorpionTable({
    super.key,
    required this.dark,
    required this.session,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
    this.initialState,
  });

  final bool dark;
  final GameSession session;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  /// Tès widget sèlman: eta inisyal, okenn apèl sèvè.
  @visibleForTesting
  final MorpionState? initialState;

  @override
  State<MorpionTable> createState() => _MorpionTableState();
}

class _MorpionTableState extends State<MorpionTable>
    with WidgetsBindingObserver {
  MorpionState? _state;
  bool _busy = false;
  bool _refreshing = false;
  bool _refreshQueued = false;
  int _appliedSeq = -1;
  String? _lastSig;
  StreamSubscription<GameSession?>? _sessionSub;

  String get _myId {
    try {
      return GameService.instance.myId ?? widget.session.xPlayerId;
    } catch (_) {
      // Tès widget san Supabase: mwen se X pa defò.
      return widget.session.xPlayerId;
    }
  }
  String Function(String) get t => AppSettings.instance.t;
  bool get _iAmX => widget.session.xPlayerId == _myId;
  String get _myMark => _iAmX ? 'X' : 'O';
  bool get _myTurn =>
      _state != null && _state!.isActive && _state!.turnId == _myId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final injected = widget.initialState;
    if (injected != null) {
      _state = injected;
      _appliedSeq = injected.seq;
    } else {
      _refresh();
      // Advèsè a jwe: evènman realtime game_sessions la (turn/
      // updated_at chanje) deklanche yon sèl morpion_view.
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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sessionSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.initialState == null) {
      _refresh();
    }
  }

  void _applyState(MorpionState st) {
    if (st.seq < _appliedSeq) return;
    final isNew = st.seq > _appliedSeq;
    _appliedSeq = st.seq;
    if (!mounted) return;
    setState(() => _state = st);
    if (isNew && st.isFinished && st.winnerId != null) {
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
      final st = await MorpionService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('morpion_view', e);
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  Future<void> _tapCell(int cell) async {
    final st = _state;
    if (_busy || st == null || !_myTurn || st.board[cell] != '.') return;
    setState(() => _busy = true);
    GameFx.play(strength: 2);
    try {
      final next =
          await MorpionService.instance.move(widget.session.id, cell);
      if (mounted) _applyState(next);
    } catch (e) {
      logError('morpion_move', e);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
        _refresh();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0A1E42), _navy],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        children: [
          _header(st),
          const SizedBox(height: 8),
          _statusLine(st),
          const SizedBox(height: 10),
          // Tab la pran tout espas ki rete a, kare, san defile —
          // sou ti telefòn kou gwo, li toujou chita nèt.
          Expanded(
            child: Center(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final side = constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  return SizedBox(
                    width: side,
                    height: side,
                    child: st == null
                        ? const Center(
                            child: CircularProgressIndicator(color: _cyan))
                        : _board(st, side),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _header(MorpionState? st) {
    Widget player({
      required String name,
      required String? photo,
      required String mark,
      required int score,
      required int moves,
      required bool isTurn,
    }) {
      final color = mark == 'X' ? _cyan : _amber;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: _navyCard,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isTurn ? color : Colors.white.withValues(alpha: 0.10),
              width: isTurn ? 2 : 1,
            ),
            boxShadow: isTurn
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.35),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            children: [
              _avatar(photo, name, color),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                    Text('$mark · $moves ${t('morpionMoves')}',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: color)),
                  ],
                ),
              ),
              Text('$score',
                  style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: color)),
            ],
          ),
        ),
      );
    }

    final s = widget.session;
    return Row(
      children: [
        player(
          name: widget.myName.isEmpty ? t('you') : widget.myName,
          photo: widget.myPhotoUrl,
          mark: _myMark,
          score: s.scoreOf(_myId),
          moves: st?.countOf(_myMark) ?? 0,
          isTurn: _myTurn,
        ),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text('vs',
              style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: Colors.white54)),
        ),
        player(
          name: widget.otherName,
          photo: widget.otherPhotoUrl,
          mark: _iAmX ? 'O' : 'X',
          score: s.scoreOf(_iAmX ? s.oPlayerId : s.xPlayerId),
          moves: st?.countOf(_iAmX ? 'O' : 'X') ?? 0,
          isTurn: st != null && st.isActive && !_myTurn,
        ),
      ],
    );
  }

  Widget _avatar(String? url, String name, Color color) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: 19,
      backgroundColor: color.withValues(alpha: 0.18),
      child: has
          ? ClipOval(
              child: CachedNetImage(
                  url: url, width: 38, height: 38, cacheWidth: 114))
          : Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w900, color: color),
            ),
    );
  }

  Widget _statusLine(MorpionState? st) {
    final String text;
    final Color dot;
    if (st == null) {
      text = t('morpionLoading');
      dot = Colors.white38;
    } else if (st.isActive) {
      text = _myTurn
          ? '${t('gameYourTurn')} — ${t('morpionPlace')} $_myMark'
          : t('gameTheirTurn');
      dot = _myTurn ? _cyan : _amber;
    } else if (st.winnerId == null) {
      text = t('gameDraw');
      dot = Colors.white54;
    } else if (st.winnerId == _myId) {
      text = t('gameYouWin');
      dot = _cyan;
    } else {
      text = t('gameYouLose');
      dot = _amber;
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: dot,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(color: dot.withValues(alpha: 0.7), blurRadius: 8),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: Text(
              text,
              key: ValueKey(text),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w900,
                  color: Colors.white),
            ),
          ),
        ),
      ],
    );
  }

  Widget _board(MorpionState st, double side) {
    final gap = side * 0.008;
    return Stack(
      children: [
        GridView.builder(
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: MorpionRules.size,
            mainAxisSpacing: gap,
            crossAxisSpacing: gap,
          ),
          itemCount: MorpionRules.cells,
          itemBuilder: (context, i) {
            final mark = st.board[i];
            final inLine = st.winningLine?.contains(i) ?? false;
            final isLast = st.lastCell == i;
            final canTap = _myTurn && mark == '.' && !_busy;
            return Semantics(
              button: canTap,
              label: mark == '.'
                  ? '${t('morpionCell')} ${i ~/ 10 + 1}-${i % 10 + 1}'
                  : mark,
              child: Material(
                color: inLine
                    ? _winYellow.withValues(alpha: 0.28)
                    : _cell,
                borderRadius: BorderRadius.circular(side * 0.016),
                child: InkWell(
                  onTap: canTap ? () => _tapCell(i) : null,
                  borderRadius: BorderRadius.circular(side * 0.016),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(side * 0.016),
                      border: Border.all(
                        color: isLast && !inLine
                            ? (mark == 'X' ? _cyan : _amber)
                                .withValues(alpha: 0.85)
                            : Colors.white.withValues(alpha: 0.06),
                        width: isLast ? 1.6 : 1,
                      ),
                    ),
                    child: mark == '.'
                        ? const SizedBox.shrink()
                        : TweenAnimationBuilder<double>(
                            key: ValueKey(
                                '${widget.session.round}-$i-$mark'),
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutBack,
                            builder: (context, v, child) =>
                                Transform.scale(scale: v, child: child),
                            child: CustomPaint(
                              painter: _MorpionMarkPainter(mark),
                            ),
                          ),
                  ),
                ),
              ),
            );
          },
        ),
        if (st.winningLine != null && st.winningLine!.length >= 2)
          Positioned.fill(
            child: IgnorePointer(
              child: TweenAnimationBuilder<double>(
                key: ValueKey(
                    'morpion-line-${widget.session.round}-${st.winningLine}'),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 600),
                curve: Curves.easeInOut,
                builder: (context, v, _) => CustomPaint(
                  painter: _MorpionWinLinePainter(st.winningLine!, v),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MorpionMarkPainter extends CustomPainter {
  const _MorpionMarkPainter(this.mark);
  final String mark;

  @override
  void paint(Canvas canvas, Size size) {
    final color = mark == 'X' ? _cyan : _amber;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.17
      ..strokeCap = StrokeCap.round
      ..color = color;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.17
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: 0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final inset = size.width * 0.24;
    void draw(Paint p) {
      if (mark == 'X') {
        canvas.drawLine(Offset(inset, inset),
            Offset(size.width - inset, size.height - inset), p);
        canvas.drawLine(Offset(size.width - inset, inset),
            Offset(inset, size.height - inset), p);
      } else {
        canvas.drawCircle(Offset(size.width / 2, size.height / 2),
            size.width / 2 - inset, p);
      }
    }

    draw(glow);
    draw(paint);
  }

  @override
  bool shouldRepaint(_MorpionMarkPainter old) => old.mark != mark;
}

/// Liy jòn viktwa a ki trase l sou 5 kaz yo, jan demo a.
class _MorpionWinLinePainter extends CustomPainter {
  const _MorpionWinLinePainter(this.line, this.progress);
  final List<int> line;
  final double progress;

  Offset _center(int cell, Size size) {
    final cellW = size.width / MorpionRules.size;
    final cellH = size.height / MorpionRules.size;
    return Offset(
      cellW * (cell % MorpionRules.size) + cellW / 2,
      cellH * (cell ~/ MorpionRules.size) + cellH / 2,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final start = _center(line.first, size);
    final end = _center(line.last, size);
    // Pwolonje liy la yon ti kras chak bò, jan egzanp Kendy a.
    final dir = end - start;
    final len = dir.distance == 0 ? 1.0 : dir.distance;
    final ext = dir / len * (size.width / MorpionRules.size) * 0.42;
    final from = start - ext;
    final to = end + ext;
    final current = Offset.lerp(from, to, progress)!;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.018
      ..strokeCap = StrokeCap.round
      ..color = _winYellow;
    canvas.drawLine(from, current, paint);
  }

  @override
  bool shouldRepaint(_MorpionWinLinePainter old) =>
      old.progress != progress || old.line != line;
}
