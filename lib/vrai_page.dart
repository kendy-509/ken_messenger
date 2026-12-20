import 'dart:async';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'vrai_service.dart';

/// Vrai Amour: de foto fas a fas, kè woz k ap bat nan mitan,
/// kat kesyon gradient ak non yo, bwat chwa Motion. Yon moun
/// chwazi, lòt la wè chwa a an dirèk, tou a vire. Ekran stab,
/// san defile, san klavye, san spinner.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7B61FF);
const _rose = Color(0xFFE5487A);

class VraiTable extends StatefulWidget {
  const VraiTable({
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
  State<VraiTable> createState() => _VraiTableState();
}

class _VraiTableState extends State<VraiTable>
    with SingleTickerProviderStateMixin {
  VraiState? _state;
  bool _busy = false;
  StreamSubscription<GameSession?>? _sessionSub;
  StreamSubscription<Map<String, dynamic>?>? _profileSub;
  String _profileName = '';
  String? _profilePhotoUrl;
  String _lastSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;
  String _stateSig = '';
  late final AnimationController _heart;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  // Non anrejistre yo sèlman, janm « Vous »: pa m nan soti nan
  // pwofil mwen an (kach enstantane + sèvè), lòt la pase nan widget la.
  String get _me {
    final fromProfile = _profileName.trim();
    if (fromProfile.isNotEmpty) return fromProfile;
    final passed = widget.myName.trim();
    return passed.isEmpty ? 'Ken Messenger' : passed;
  }

  String get _other {
    final passed = widget.otherName.trim();
    return passed.isEmpty ? 'Ken Messenger' : passed;
  }

  String? get _myPhoto =>
      (_profilePhotoUrl != null && _profilePhotoUrl!.isNotEmpty)
          ? _profilePhotoUrl
          : widget.myPhotoUrl;

  @override
  void initState() {
    super.initState();
    _heart = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);
    _refresh();
    // Non + foto anrejistre m yo dirèkteman nan pwofil la: kach la
    // emèt enstantaneman, sèvè a konfime an background, san flash.
    _profileSub = AuthService.instance.myProfileStream().listen((profile) {
      if (!mounted || profile == null) return;
      final name = (profile['display_name'] as String?)?.trim() ?? '';
      final photo = profile['photo_url'] as String?;
      if (name == _profileName && photo == _profilePhotoUrl) return;
      setState(() {
        _profileName = name;
        _profilePhotoUrl = photo;
      });
    });
    // Chak aksyon patnè a manyen game_sessions: nou resevwa l an
    // tan reyèl epi nou relve vi a (1 ti RPC, san rafrechi).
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
    _heart.dispose();
    _sessionSub?.cancel();
    _profileSub?.cancel();
    super.dispose();
  }

  void _applyState(VraiState st) {
    final sig =
        '${st.phase}|${st.index}|${st.question}|${st.iChoose}|${st.choiceIndex}|${st.passed}|${st.answered}|${st.passedCount}|${st.history.length}';
    if (sig == _stateSig) return;
    _stateSig = sig;
    setState(() => _state = st);
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await VraiService.instance.view(widget.session.id);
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

  Future<void> _run(Future<VraiState> Function() action) async {
    if (_busy) return;
    GameFx.play();
    setState(() => _busy = true);
    try {
      final st = await action();
      if (mounted) _applyState(st);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Kesyon an pale ak non yo: moun k ap chwazi a anvan, epi
  /// [Son prénom] vin non lòt moun lan.
  String _questionText(VraiState st) {
    final chooser = st.iChoose ? _me : _other;
    final partner = st.iChoose ? _other : _me;
    final q = (st.question ?? '')
        .replaceAll('[Son prénom]', partner)
        .replaceAll('[Ton prénom]', chooser);
    if (q.isEmpty) return chooser;
    return '$chooser, ${q[0].toLowerCase()}${q.substring(1)}';
  }

  String _choiceText(VraiState st, String raw) {
    final partner = st.iChoose ? _other : _me;
    final chooser = st.iChoose ? _me : _other;
    return raw
        .replaceAll('[Son prénom]', partner)
        .replaceAll('[Ton prénom]', chooser);
  }

  Widget _photo(String? url, String name, bool glowing) {
    final has = url != null && url.isNotEmpty;
    return Column(
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(colors: [_blue, _violet]),
            boxShadow: glowing
                ? [
                    BoxShadow(
                      color: _blue.withValues(alpha: 0.55),
                      blurRadius: 18,
                      spreadRadius: 2,
                    ),
                  ]
                : null,
          ),
          child: CircleAvatar(
            radius: 30,
            backgroundColor: _rose.withValues(alpha: 0.16),
            child: has
                ? ClipOval(
                    child: CachedNetImage(
                        url: url, width: 60, height: 60, cacheWidth: 180))
                : Text(
                    name.trim().isEmpty
                        ? '?'
                        : name.trim()[0].toUpperCase(),
                    style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: _rose)),
          ),
        ),
        const SizedBox(height: 5),
        SizedBox(
          width: 92,
          child: Text(name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w800, color: _fg)),
        ),
      ],
    );
  }

  Widget _header(VraiState? st) {
    final myTurn = st != null && st.phase != 'done' && st.iChoose;
    final otherTurn = st != null && st.phase != 'done' && !st.iChoose;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _photo(_myPhoto, _me, myTurn),
        const SizedBox(width: 14),
        Padding(
          padding: const EdgeInsets.only(top: 18),
          child: AnimatedBuilder(
            animation: _heart,
            builder: (context, child) {
              final scale = 1 + _heart.value * 0.18;
              return Transform.scale(scale: scale, child: child);
            },
            child: const Icon(Icons.favorite_rounded, color: _rose, size: 30),
          ),
        ),
        const SizedBox(width: 14),
        LiveGamePhotoBuilder(
          session: widget.session,
          fallbackUrl: widget.otherPhotoUrl,
          builder: (photo) => _photo(photo, _other, otherTurn),
        ),
      ],
    );
  }

  Widget _dots(VraiState st) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < st.total; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: i == st.index && st.phase != 'done' ? 22 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i < st.index || st.phase == 'done'
                  ? _rose
                  : (i == st.index
                      ? _blue
                      : _fg.withValues(alpha: 0.18)),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          if (i < st.total - 1) const SizedBox(width: 5),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(st),
        const SizedBox(height: 12),
        if (st == null)
          const SizedBox(height: 220)
        else ...[
          _dots(st),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 350),
            child: KeyedSubtree(
              key: ValueKey('${st.phase}-${st.index}'),
              child: st.phase == 'done' ? _doneCard(st) : _playCard(st),
            ),
          ),
        ],
      ],
    );
  }

  Widget _playCard(VraiState st) {
    final reveal = st.phase == 'reveal';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [_blue, _violet],
            ),
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: _blue.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            children: [
              Text('${t('vraiQuestion')} ${st.index + 1}/${st.total}',
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white.withValues(alpha: 0.85))),
              const SizedBox(height: 8),
              Text(_questionText(st),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 19,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              const SizedBox(height: 8),
              Text(
                reveal
                    ? (st.passed
                        ? '${st.iChoose ? _me : _other} ${t('vraiPassed')}'
                        : '${st.iChoose ? _me : _other} ${t('vraiChose')} ❤️')
                    : (st.iChoose
                        ? t('vraiYourTurn').replaceAll('{name}', _me)
                        : '$_other ${t('vraiChoosing')}'),
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.9)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _choices(st),
        const SizedBox(height: 12),
        if (reveal)
          ElevatedButton(
            onPressed: _busy
                ? null
                : () => _run(() => VraiService.instance.next(widget.session.id)),
            style: ElevatedButton.styleFrom(
              backgroundColor: _rose,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            child: Text(
                st.index + 1 >= st.total
                    ? t('vraiSeeResult')
                    : t('vraiNext'),
                style:
                    const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          )
        else if (st.iChoose)
          Center(
            child: TextButton(
              onPressed: _busy
                  ? null
                  : () =>
                      _run(() => VraiService.instance.pass(widget.session.id)),
              style: TextButton.styleFrom(
                  foregroundColor: _fg.withValues(alpha: 0.65),
                  minimumSize: const Size(0, 44)),
              child: Text(t('vraiPass'),
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w700)),
            ),
          ),
      ],
    );
  }

  Widget _choices(VraiState st) {
    final reveal = st.phase == 'reveal';
    final canTap = !reveal && st.iChoose && !_busy;
    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 320;
        final width =
            twoCols ? (constraints.maxWidth - 10) / 2 : constraints.maxWidth;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (var i = 0; i < st.choices.length; i++)
              SizedBox(
                width: width,
                child: _ChoiceBox(
                  label: _choiceText(st, st.choices[i]),
                  selected: reveal && st.choiceIndex == i,
                  dimmed: reveal && st.choiceIndex != i,
                  pale: !st.iChoose && !reveal,
                  delayMs: i * 70,
                  onTap: canTap
                      ? () => _run(
                          () => VraiService.instance.choose(widget.session.id, i))
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _doneCard(VraiState st) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF17102B), Color(0xFF2A1030)],
        ),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: _rose.withValues(alpha: 0.25),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.favorite_rounded, color: _rose, size: 40),
          const SizedBox(height: 8),
          Text('${st.answered}/${st.total}',
              textAlign: TextAlign.center,
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w900,
                  color: Colors.white)),
          Text(t('vraiDone'),
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 14, color: Colors.white.withValues(alpha: 0.85))),
          if (st.history.isNotEmpty) ...[
            const SizedBox(height: 14),
            for (final h in st.history)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                          h.question
                              .replaceAll(
                                  '[Son prénom]', h.mine ? _other : _me)
                              .replaceAll(
                                  '[Ton prénom]', h.mine ? _me : _other),
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.85))),
                      const SizedBox(height: 2),
                      Text(
                          h.passed
                              ? '${h.mine ? _me : _other} ${t('vraiPassed')}'
                              : '${h.mine ? _me : _other} ❤️ ${(h.choice ?? '')
                                  .replaceAll('[Son prénom]',
                                      h.mine ? _other : _me)
                                  .replaceAll('[Ton prénom]',
                                      h.mine ? _me : _other)}',
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFFFFC2D4))),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Bwat chwa: antre youn apre lòt, touche = retresi + rebondi,
/// seleksyon = gradient + koch blan.
class _ChoiceBox extends StatefulWidget {
  const _ChoiceBox({
    required this.label,
    required this.selected,
    required this.dimmed,
    required this.pale,
    required this.delayMs,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool dimmed;
  final bool pale;
  final int delayMs;
  final VoidCallback? onTap;

  @override
  State<_ChoiceBox> createState() => _ChoiceBoxState();
}

class _ChoiceBoxState extends State<_ChoiceBox> {
  bool _shown = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(Duration(milliseconds: widget.delayMs), () {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark ? const Color(0xFF1B1B21) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 320),
      opacity: !_shown ? 0 : (widget.dimmed ? 0.45 : (widget.pale ? 0.6 : 1)),
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 320),
        offset: _shown ? Offset.zero : const Offset(0, 0.12),
        child: AnimatedScale(
          duration: Duration(milliseconds: _pressed ? 90 : 320),
          scale: _pressed ? 0.96 : 1,
          curve: _pressed ? Curves.easeOut : Curves.elasticOut,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: widget.onTap,
              onTapDown: widget.onTap == null
                  ? null
                  : (_) => setState(() => _pressed = true),
              onTapUp: widget.onTap == null
                  ? null
                  : (_) => setState(() => _pressed = false),
              onTapCancel: () => setState(() => _pressed = false),
              borderRadius: BorderRadius.circular(18),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                constraints: const BoxConstraints(minHeight: 54),
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  gradient: widget.selected
                      ? const LinearGradient(colors: [_blue, _violet])
                      : null,
                  color: widget.selected ? null : base,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: widget.selected
                        ? Colors.transparent
                        : _blue.withValues(alpha: 0.25),
                  ),
                  boxShadow: widget.selected
                      ? [
                          BoxShadow(
                            color: _blue.withValues(alpha: 0.4),
                            blurRadius: 14,
                            offset: const Offset(0, 5),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(widget.label,
                          style: TextStyle(
                              fontSize: 14.5,
                              height: 1.25,
                              fontWeight: FontWeight.w700,
                              color: widget.selected ? Colors.white : fg)),
                    ),
                    if (widget.selected) ...[
                      const SizedBox(width: 6),
                      const Icon(Icons.check_circle_rounded,
                          color: Colors.white, size: 20),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Logo Vrai Amour: kè woz nan sèk gradient ble/vyolè.
class VraiLogo extends StatelessWidget {
  const VraiLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 50,
      height: 44,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Icon(Icons.favorite_rounded, size: 38, color: Color(0xFFFF8FAB)),
          Icon(Icons.favorite_rounded, size: 18, color: Colors.white),
        ],
      ),
    );
  }
}
