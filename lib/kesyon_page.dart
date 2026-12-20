import 'dart:async';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'kesyon_service.dart';

/// Kesyon kè: menm kesyon sou toude ekran, repons sekrè,
/// revelasyon ansanm. Ekran stab, san defile, ti eleman byen klase.
const _rose = Color(0xFFE5487A);
const _violet = Color(0xFF7C5CFC);
const _blue = Color(0xFF2F7CF6);

class KesyonTable extends StatefulWidget {
  const KesyonTable({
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
  State<KesyonTable> createState() => _KesyonTableState();
}

class _KesyonTableState extends State<KesyonTable> {
  KesyonState? _state;
  bool _busy = false;
  final _controller = TextEditingController();
  // Focus stab: chan an pa pèdi klavye a lè kesyon an chanje.
  final _answerFocus = FocusNode();
  int _lastIndex = -1;
  StreamSubscription<GameSession?>? _sessionSub;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;
  String _stateSig = '';

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);

  @override
  void initState() {
    super.initState();
    _refresh();
    // Chak aksyon patnè a manyen game_sessions: nou resevwa l an
    // tan reyèl epi nou relve vi maske a (1 ti RPC, san rafrechi).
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

  @override
  void dispose() {
    _sessionSub?.cancel();
    _controller.dispose();
    _answerFocus.dispose();
    super.dispose();
  }

  /// Aplike nouvo eta a: chak nouvo kesyon = chan vid (ansyen
  /// repons lan pa janm reparèt), epi focus la retounen sou
  /// chan an lè se tou pa w pou w reponn.
  void _applyState(KesyonState st) {
    // Menm eta a ankò (eko realtime aksyon pa w): pa rebati anyen.
    final sig =
        '${st.phase}|${st.part}|${st.iChoose}|${st.level}|${st.index}|${st.question}|${st.myAnswer}|${st.otherAnswered}|${st.otherAnswer}|${st.myPassed}|${st.otherPassed}|${st.together}|${st.passed}';
    if (sig == _stateSig) return;
    _stateSig = sig;
    if (st.index != _lastIndex) {
      _lastIndex = st.index;
      _controller.clear();
    }
    setState(() => _state = st);
    if (st.phase == 'question' && !st.iAnswered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_answerFocus.hasFocus) {
          _answerFocus.requestFocus();
        }
      });
    }
  }

  Future<void> _refresh() async {
    // Yon sèl RPC alafwa: si yon rafrechi deja ap mache, nou
    // make yon sèl lòt apre l, olye nou voye plizyè ansanm.
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await KesyonService.instance.view(widget.session.id);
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

  Future<void> _run(Future<KesyonState> Function() action) async {
    if (_busy) return;
    GameFx.play();
    setState(() => _busy = true);
    try {
      final st = await action();
      if (mounted) {
        // Touswit apre repons/pase a, chan an vid: ansyen mo a
        // pa rete tann pwochen kesyon an.
        _controller.clear();
        _applyState(st);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _avatar(String? url, String name) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: 17,
      backgroundColor: _rose.withValues(alpha: 0.16),
      child: has
          ? ClipOval(
              child: CachedNetImage(
                  url: url, width: 34, height: 34, cacheWidth: 102))
          : Text(name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: _rose)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _avatar(widget.myPhotoUrl, widget.myName),
            const SizedBox(width: 8),
            Expanded(
              child: Text(widget.myName.isEmpty ? t('you') : widget.myName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800, color: _fg)),
            ),
            const Icon(Icons.favorite_rounded, color: _rose, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(widget.otherName,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w800, color: _fg)),
            ),
            const SizedBox(width: 8),
            LiveGamePhotoBuilder(
              session: widget.session,
              fallbackUrl: widget.otherPhotoUrl,
              builder: (photo) => _avatar(photo, widget.otherName),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (st == null)
          const SizedBox(height: 180)
        else
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: KeyedSubtree(
              key: ValueKey('${st.phase}-${st.index}-${st.level}-${st.part}-${st.iChoose}'),
              child: switch (st.phase) {
                'level' => _levelCard(st),
                'question' => _questionCard(st),
                'reveal' => _revealCard(st),
                _ => _doneCard(st),
              },
            ),
          ),
      ],
    );
  }

  Widget _shell({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17102B), Color(0xFF2A1030)],
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _rose.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _levelCard(KesyonState st) {
    Widget level(String key, String label, String hint, Color color) {
      final mine = st.myLevel == key;
      final other = st.otherLevel == key;
      return Expanded(
        child: Material(
          color: mine ? color : Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            // Sèlman moun sèvè a bay tou a ka chwazi nivo pati a.
            onTap: (_busy || !st.iChoose)
                ? null
                : () => _run(() =>
                    KesyonService.instance.chooseLevel(widget.session.id, key)),
            borderRadius: BorderRadius.circular(16),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
              child: Column(
                children: [
                  Icon(Icons.favorite_rounded,
                      size: 20, color: mine ? Colors.white : color),
                  const SizedBox(height: 4),
                  Text(label,
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white)),
                  Text(hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.75))),
                  if (other)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text('♥ ${widget.otherName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFC2D4))),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return _shell(
      child: Column(
        children: [
          Text('${t('kesyonPart')} ${st.part}/2',
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white.withValues(alpha: 0.8))),
          const SizedBox(height: 6),
          // Mesaj klè: ki moun k ap chwazi kounya, sou toude ekran.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: (st.iChoose ? _rose : _blue).withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              st.iChoose
                  ? t('kesyonYourTurnChoose')
                  : '${widget.otherName} ${t('kesyonOtherChoosing')}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white),
            ),
          ),
          const SizedBox(height: 8),
          Text(
              st.iChoose
                  ? t('kesyonLevelHint')
                  : t('kesyonWaitingChoice'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 13, color: Colors.white.withValues(alpha: 0.75))),
          const SizedBox(height: 14),
          Opacity(
            opacity: st.iChoose ? 1 : 0.45,
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              level('dous', t('kesyonDous'), t('kesyonDousHint'), _blue),
              const SizedBox(width: 8),
              level('konplis', t('kesyonKonplis'), t('kesyonKonplisHint'),
                  _violet),
              const SizedBox(width: 8),
              level('pikan', t('kesyonPikan'), t('kesyonPikanHint'), _rose),
            ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _progress(KesyonState st) {
    return Row(
      children: [
        Text('${t('kesyonQuestion')} ${st.index + 1}/${st.total}',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.8))),
        const SizedBox(width: 10),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (st.index + 1) / st.total,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.15),
              valueColor: const AlwaysStoppedAnimation(_rose),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Text('♥ ${st.together}',
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFFFFC2D4))),
      ],
    );
  }

  Widget _questionCard(KesyonState st) {
    return _shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _progress(st),
          const SizedBox(height: 14),
          Text(st.question ?? '',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 19,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
          const SizedBox(height: 14),
          if (!st.iAnswered) ...[
            TextField(
              controller: _controller,
              focusNode: _answerFocus,
              autofocus: true,
              maxLength: 280,
              maxLines: 2,
              minLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 15),
              decoration: InputDecoration(
                hintText: t('kesyonAnswerHint'),
                hintStyle:
                    TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                counterText: '',
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.08),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(
                          () => KesyonService.instance.pass(widget.session.id)),
                  style: TextButton.styleFrom(
                      foregroundColor: Colors.white70,
                      minimumSize: const Size(0, 44)),
                  child: Text(t('kesyonPass'),
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700)),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final text = _controller.text.trim();
                          if (text.isEmpty) return;
                          _run(() => KesyonService.instance
                              .answer(widget.session.id, text));
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _rose,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(t('kesyonSend'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ] else ...[
            _answerBubble(
              name: widget.myName.isEmpty ? t('you') : widget.myName,
              text: st.myPassed ? t('kesyonPassed') : (st.myAnswer ?? ''),
              mine: true,
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                st.otherAnswered
                    ? t('kesyonRevealSoon')
                    : '${widget.otherName} ${t('kesyonThinking')}',
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.85)),
              ),
            ),
          ],
          if (st.otherAnswered && !st.iAnswered) ...[
            const SizedBox(height: 8),
            Center(
              child: Text('${widget.otherName} ${t('kesyonAnswered')}',
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFFFC2D4))),
            ),
          ],
        ],
      ),
    );
  }

  Widget _answerBubble(
      {required String name, required String text, required bool mine}) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? _rose : Colors.white.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Colors.white.withValues(alpha: 0.85))),
            const SizedBox(height: 2),
            Text(text,
                style: const TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w600,
                    color: Colors.white)),
          ],
        ),
      ),
    );
  }

  Widget _revealCard(KesyonState st) {
    return _shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _progress(st),
          const SizedBox(height: 12),
          Text(st.question ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15.5,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: Colors.white.withValues(alpha: 0.9))),
          const SizedBox(height: 14),
          _answerBubble(
            name: widget.myName.isEmpty ? t('you') : widget.myName,
            text: st.myPassed ? t('kesyonPassed') : (st.myAnswer ?? ''),
            mine: true,
          ),
          const SizedBox(height: 8),
          _answerBubble(
            name: widget.otherName,
            text: st.otherPassed ? t('kesyonPassed') : (st.otherAnswer ?? ''),
            mine: false,
          ),
          const SizedBox(height: 14),
          ElevatedButton(
            onPressed: _busy
                ? null
                : () =>
                    _run(() => KesyonService.instance.next(widget.session.id)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _rose,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 46),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(
                st.index + 1 >= st.total
                    ? t('kesyonSeeResult')
                    : t('kesyonNext'),
                style: const TextStyle(
                    fontSize: 15.5, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _doneCard(KesyonState st) {
    return _shell(
      child: Column(
        children: [
          const Icon(Icons.favorite_rounded, color: _rose, size: 40),
          const SizedBox(height: 8),
          Text('${st.together}/${st.total}',
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: Colors.white)),
          Text(t('kesyonTogether'),
              style: TextStyle(
                  fontSize: 14, color: Colors.white.withValues(alpha: 0.8))),
          if (st.passed > 0) ...[
            const SizedBox(height: 4),
            Text('${st.passed} ${t('kesyonPassedCount')}',
                style: TextStyle(
                    fontSize: 13, color: Colors.white.withValues(alpha: 0.65))),
          ],
        ],
      ),
    );
  }
}

/// Logo Kesyon kè: 2 kè ki kwaze.
class KesyonLogo extends StatelessWidget {
  const KesyonLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 50,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 2,
            child: Icon(Icons.favorite_rounded,
                size: 34, color: Color(0xFFFF8FAB)),
          ),
          Positioned(
            right: 2,
            top: 8,
            child: Icon(Icons.favorite_rounded,
                size: 30, color: Color(0xFFB79CFF)),
          ),
        ],
      ),
    );
  }
}
