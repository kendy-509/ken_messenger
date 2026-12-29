import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'ken_avatar.dart';
import 'quiz_service.dart';

/// Ken Quiz Duel: ekran jwèt la jan preview a — score toude
/// jwè anlè, revèy won 10 segond, chip kategori, kat kesyon,
/// 4 repons A-D, joker 50/50 ak +5s anba. Eta a sou sèvè a,
/// vi maske a relve an tan reyèl lè patnè a aji.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7C5CFC);
const _rose = Color(0xFFE5487A);
const _green = Color(0xFF16A34A);
const _red = Color(0xFFD92D20);
const _amber = Color(0xFFF59E0B);

class QuizLogo extends StatelessWidget {
  const QuizLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_blue, _violet],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Center(
        child: Text('?',
            style: TextStyle(
                color: Colors.white,
                fontSize: 30,
                fontWeight: FontWeight.w900)),
      ),
    );
  }
}

class QuizTable extends StatefulWidget {
  const QuizTable({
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
  State<QuizTable> createState() => _QuizTableState();
}

class _QuizTableState extends State<QuizTable> {
  QuizState? _state;
  bool _busy = false;
  StreamSubscription<GameSession?>? _sessionSub;
  Timer? _ticker;
  Timer? _poll;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;

  /// Revèy lokal la: li kòmanse sou seconds_left sèvè a epi li
  /// desann dousman; sèvè a rete sèl jij tan an.
  double _secondsLeft = 0;
  DateTime _stateAt = DateTime.now();

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;

  @override
  void initState() {
    super.initState();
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
    // Revèy la desann chak 100 ms; lè l rive 0, nou relve vi a
    // (sèvè a pase reveal la pou kont li).
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final st = _state;
      if (st == null || st.phase != 'question') return;
      final left = _displaySecondsLeft();
      if (left <= 0) {
        _refresh();
      } else if (mounted) {
        setState(() {});
      }
    });
    // Sekirite rezo: ti relve chak 3 segond pandan match la
    // (repons patnè a ak « kesyon apre a » patnè a parèt menm
    // si realtime la pèdi; quiz_next pa touche game_sessions,
    // kidonk san relve sa a faz reveal la rete jele).
    _poll = Timer.periodic(const Duration(seconds: 3), (_) {
      final st = _state;
      if (st != null && st.phase != 'done') _refresh();
    });
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _ticker?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  double _displaySecondsLeft() {
    final st = _state;
    if (st == null) return 0;
    if (st.phase != 'question') return 0;
    final elapsed = DateTime.now().difference(_stateAt).inMilliseconds / 1000.0;
    return math.max(0, _secondsLeft - elapsed);
  }

  void _applyState(QuizState st) {
    _secondsLeft = st.secondsLeft;
    _stateAt = DateTime.now();
    if (mounted) setState(() => _state = st);
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await QuizService.instance.view(widget.session.id);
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

  Future<void> _run(Future<QuizState> Function() action) async {
    if (_busy) return;
    GameFx.play();
    final before = _state;
    setState(() => _busy = true);
    try {
      final st = await action();
      if (mounted) _applyState(st);
    } catch (e) {
      // Kous nòmal: patnè a deja pase kesyon an anvan nou
      // (quiz_not_reveal) oswa eta a deja avanse. Nou rafrechi
      // an silans; mesaj erè a parèt sèlman pou vrè erè.
      await _refresh();
      final after = _state;
      final advanced = before != null &&
          after != null &&
          (after.index != before.index || after.phase != before.phase);
      if (!advanced && !isBenignQuizRace(e) && mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _playerChip(String name, String? photo, int score, bool mine) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: mine ? _blue.withValues(alpha: 0.55) : Colors.transparent,
              width: 1.6),
        ),
        child: Row(
          children: [
            KenAvatar(radius: 17, photoUrl: photo),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name.isEmpty ? t('you') : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _fg)),
                  Text('$score ${t('quizPoints')}',
                      style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _blue)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _answerButton(QuizState st, int i) {
    final removed = st.removedMine.contains(i);
    final mine = st.myChoice == i;
    final other = st.otherChoice == i;
    final correct = st.correctIndex == i;
    Color bg = _card;
    Color border = widget.dark
        ? Colors.white.withValues(alpha: 0.10)
        : Colors.black.withValues(alpha: 0.07);
    Color fg = _fg;
    if (st.isReveal && correct) {
      bg = _green.withValues(alpha: 0.16);
      border = _green;
    } else if (st.isReveal && mine && !correct) {
      bg = _red.withValues(alpha: 0.14);
      border = _red;
    } else if (mine) {
      bg = _blue.withValues(alpha: 0.16);
      border = _blue;
    }
    final enabled = !removed &&
        st.phase == 'question' &&
        !st.iAnswered &&
        !_busy &&
        _displaySecondsLeft() > 0;
    return Opacity(
      opacity: removed ? 0.35 : 1,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: enabled
              ? () =>
                  _run(() => QuizService.instance.answer(widget.session.id, i))
              : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: border, width: 1.6),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: (st.isReveal && correct)
                        ? _green
                        : (mine ? _blue : _violet.withValues(alpha: 0.16)),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: Text('ABCD'[i],
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: (st.isReveal && correct) || mine
                                ? Colors.white
                                : _violet)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    i < st.answers.length ? st.answers[i] : '',
                    style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                        decoration:
                            removed ? TextDecoration.lineThrough : null),
                  ),
                ),
                if (st.isReveal && correct)
                  const Icon(Icons.check_circle_rounded,
                      color: _green, size: 22),
                if (mine)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: KenAvatar(radius: 11, photoUrl: widget.myPhotoUrl),
                  ),
                if (other)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child:
                        KenAvatar(radius: 11, photoUrl: widget.otherPhotoUrl),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _jokerButton({
    required String label,
    required IconData icon,
    required Color color,
    required bool used,
    required VoidCallback? onTap,
  }) {
    return Expanded(
      child: Opacity(
        opacity: used ? 0.4 : 1,
        child: Material(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: used ? null : onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: color.withValues(alpha: 0.55)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 18, color: color),
                  const SizedBox(width: 6),
                  Text(label,
                      style:
                          TextStyle(fontWeight: FontWeight.w900, color: color)),
                  if (used) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.check_rounded, size: 16, color: color),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    if (st == null) {
      return Container(
        padding: const EdgeInsets.all(26),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(
          children: [
            const QuizLogo(),
            const SizedBox(height: 14),
            Text(t('gameQuiz'),
                style: TextStyle(
                    fontSize: 19, fontWeight: FontWeight.w900, color: _fg)),
            const SizedBox(height: 6),
            Text(t('quizPreparing'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: _sub)),
          ],
        ),
      );
    }
    final left = _displaySecondsLeft();
    final fraction = st.durationSeconds == 0
        ? 0.0
        : (left / st.durationSeconds).clamp(0.0, 1.0);
    final categoryLabel = quizCategoryKeys[st.category] == null
        ? st.category
        : t(quizCategoryKeys[st.category]!);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _playerChip(widget.myName, widget.myPhotoUrl, st.scoreMine, true),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text('VS',
                  style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w900, color: _sub)),
            ),
            _playerChip(
                widget.otherName, widget.otherPhotoUrl, st.scoreOther, false),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Text('${t('quizQuestion')} ${st.index + 1}/${st.total}',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w800, color: _fg)),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (st.index + (st.isReveal ? 1 : 0)) / st.total,
                  minHeight: 7,
                  backgroundColor: _blue.withValues(alpha: 0.14),
                  valueColor: const AlwaysStoppedAnimation(_green),
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 46,
              height: 46,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CircularProgressIndicator(
                    value: st.phase == 'question' ? fraction : 0,
                    strokeWidth: 4.5,
                    backgroundColor: _amber.withValues(alpha: 0.18),
                    valueColor: AlwaysStoppedAnimation(
                        left <= 3 && st.phase == 'question' ? _red : _amber),
                  ),
                  Text(
                    st.phase == 'question' ? '${left.ceil()}' : '✓',
                    style: TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w900, color: _fg),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_blue, _violet],
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: _blue.withValues(alpha: 0.30),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _rose,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text('♪ $categoryLabel',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 12),
              Text(st.question ?? '',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      height: 1.3,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        const SizedBox(height: 14),
        for (var i = 0; i < 4; i++) ...[
          _answerButton(st, i),
          if (i < 3) const SizedBox(height: 10),
        ],
        const SizedBox(height: 14),
        if (st.phase == 'question') ...[
          if (st.iAnswered && !st.otherAnswered)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(t('quizWaitingOther'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _sub)),
            ),
          Row(
            children: [
              _jokerButton(
                label: '50/50',
                icon: Icons.call_split_rounded,
                color: _amber,
                used: st.joker5050Used,
                onTap: _busy || st.iAnswered
                    ? null
                    : () => _run(() =>
                        QuizService.instance.joker(widget.session.id, '5050')),
              ),
              const SizedBox(width: 10),
              _jokerButton(
                label: '+5s',
                icon: Icons.timer_rounded,
                color: _green,
                used: st.jokerTimeUsed,
                onTap: _busy
                    ? null
                    : () => _run(() =>
                        QuizService.instance.joker(widget.session.id, 'time')),
              ),
            ],
          ),
        ],
        if (st.phase == 'reveal') ...[
          Text(
            st.myChoice == null
                ? t('quizNoAnswer')
                : (st.myChoice == st.correctIndex
                    ? '${t('quizCorrect')} +${st.myPoints}'
                    : t('quizWrong')),
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: st.myChoice == st.correctIndex ? _green : _red),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _busy
                  ? null
                  : () =>
                      _run(() => QuizService.instance.next(widget.session.id)),
              style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              child: Text(
                  st.index + 1 >= st.total ? t('quizSeeResult') : t('quizNext'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w900)),
            ),
          ),
        ],
        if (st.phase == 'done') ...[
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                Text(
                  st.winner == 'mine'
                      ? '🏆 ${t('quizYouWin')}'
                      : (st.winner == 'draw'
                          ? '🤝 ${t('quizDraw')}'
                          : '🏆 ${widget.otherName} ${t('quizOtherWins')}'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w900, color: _fg),
                ),
                const SizedBox(height: 8),
                Text(
                  '${st.scoreMine} - ${st.scoreOther} · '
                  '${t('quizCorrectCount')}: ${st.correctMine}/${st.total} · '
                  '${widget.otherName}: ${st.correctOther}/${st.total}',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: _sub),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
