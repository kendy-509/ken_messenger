import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'emoji_3d.dart';
import 'nav.dart';
import 'vibe_service.dart';

/// Vag 2 #2 — Vibe/Mood 24h: UI a.
///
/// 3 moso pou kowòdonatè a branche:
/// - [showVibeSheet]: fèy « Mon vibe (24h) » (chips emoji + nòt
///   ≤40 + Publier/Effacer) — apati pwofil la oswa avatar pa m
///   nan StatusRow a.
/// - [VibeBubble] / [VibeBubbleForUser]: ti bil won emoji +
///   premye mo yo, pou mete anlè avatar a (Stack + Positioned).
///   Bil la separe de avatar a: li pa janm bloke klik statut
///   la (san onTap, li kite klik la pase anba l).
/// - [showVibeCard]: kat vibe yon lòt moun (emoji, nòt, tan ki
///   rete, bouton Répondre).
///
/// Estil: nwa/blan/ble app la, AnimatedSwitcher +
/// Curves.easeOutCubic, HapticFeedback.lightImpact sou chips
/// yo ak bouton yo. Tout tèks pase pa AppSettings.t (kle
/// `vibe*` yo + `publish`/`reply` ki deja egziste).

const Color _blue = Color(0xFF2F7CF6);
const Color _fgLight = Color(0xFF111114);
const Color _subLight = Color(0xFF8A8A93);
const Color _subDark = Color(0xFF9A9AA2);
const Color _surfaceDark = Color(0xFF1C1C20);
const Color _sheetDark = Color(0xFF0B0B0D);
const Color _danger = Color(0xFFE5484D);

/// Tèks tan ki rete a: « Encore 5 h » / « Encore 42 min » /
/// « Ce vibe a expiré » (tradwi, kle vibeRemaining*).
String formatVibeRemaining(UserVibe vibe, [DateTime? now]) {
  final t = AppSettings.instance.t;
  final parts = VibeLogic.remainingParts(vibe.remaining(now));
  if (parts.hours > 0) {
    return t('vibeRemainingHours').replaceAll('{h}', '${parts.hours}');
  }
  if (parts.minutes > 0) {
    return t('vibeRemainingMinutes').replaceAll('{m}', '${parts.minutes}');
  }
  return t('vibeExpired');
}

/// Re-bati [builder] lè tèm lan oswa lang lan chanje, pou
/// fèy/kat/bil la rete ajou menm si yo louvri pandan chanjman an.
Widget _themed(Widget Function(bool dark) builder) {
  return AnimatedBuilder(
    animation: Listenable.merge([
      AppSettings.instance.dark,
      AppSettings.instance.language,
    ]),
    builder: (context, _) => builder(AppSettings.instance.dark.value),
  );
}

// --------------------------------------------------------------------
// Bil anlè avatar a
// --------------------------------------------------------------------

/// Ti bil won vibe la: emoji + premye mo nòt la, lonbraj dou.
///
/// Entegrasyon (StatusRow / pwofil): mete l nan yon Stack anlè
/// avatar a, pa egzanp `Positioned(top: -6, left: 0, right: 0,
/// child: Center(child: VibeBubbleForUser(userId: id, ...)))`.
/// San [onTap], bil la kite klik la pase (IgnorePointer): klik
/// statut/avatar anba a rete mache nòmalman. Ak [onTap], se bil
/// la sèlman ki pran klik la, rès avatar a pa touche.
/// Yon vibe ekspire pa montre anyen (SizedBox.shrink).
class VibeBubble extends StatelessWidget {
  const VibeBubble({
    super.key,
    required this.vibe,
    this.onTap,
    this.maxWidth = 92,
  });

  final UserVibe vibe;
  final VoidCallback? onTap;

  /// Lajè maksimòm bil la; tèks la koupe ak « … » apre sa.
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    if (vibe.isExpired()) return const SizedBox.shrink();
    final words = vibe.firstWords;
    final pill = _themed((dark) {
      final fg = dark ? Colors.white : _fgLight;
      return Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: dark ? _surfaceDark : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: dark
                ? Colors.white.withValues(alpha: 0.14)
                : Colors.black.withValues(alpha: 0.08),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: dark ? 0.45 : 0.14),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            KenEmoji3D(vibe.emoji, size: 15),
            if (words.isNotEmpty) ...[
              const SizedBox(width: 3),
              Flexible(
                child: Text(
                  words,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    });
    // Chanjman vibe la anime dousman (fade + ti scale depi anba).
    final animated = AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
          alignment: Alignment.bottomCenter,
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey<String>('${vibe.emoji}|${vibe.note}'),
        child: pill,
      ),
    );
    if (onTap == null) return IgnorePointer(child: animated);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.lightImpact();
        onTap!();
      },
      child: animated,
    );
  }
}

/// Bil vibe [userId] a ki koute [VibeService] la dirèkteman:
/// parèt/disparèt/anime pou kont li lè vibe la chanje oswa
/// ekspire. Pa gen vibe → pa gen anyen (pa gen espas vid).
/// [onTapVibe] resevwa vibe aktyèl la (pou [showVibeCard] oswa
/// [showVibeSheet] si se pa mwen an).
class VibeBubbleForUser extends StatelessWidget {
  const VibeBubbleForUser({
    super.key,
    required this.userId,
    this.onTapVibe,
    this.maxWidth = 92,
  });

  final String userId;
  final void Function(UserVibe vibe)? onTapVibe;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, UserVibe>>(
      valueListenable: VibeService.instance.vibesNotifier,
      builder: (context, vibes, _) {
        final vibe = vibes[userId];
        final active = (vibe != null && !vibe.isExpired()) ? vibe : null;
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeOutCubic,
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
              alignment: Alignment.bottomCenter,
              child: child,
            ),
          ),
          child: active == null
              ? const SizedBox.shrink(key: ValueKey<String>('vibe-none'))
              : VibeBubble(
                  key: ValueKey<String>('vibe-${active.userId}'),
                  vibe: active,
                  maxWidth: maxWidth,
                  onTap: onTapVibe == null
                      ? null
                      : () => onTapVibe!(active),
                ),
        );
      },
    );
  }
}

// --------------------------------------------------------------------
// Fèy « Mon vibe (24h) »
// --------------------------------------------------------------------

/// Louvri fèy piblikasyon vibe la: chips emoji, nòt ≤40
/// karaktè, Publier, epi Effacer si m deja gen yon vibe.
/// Retounen true si yon vibe pibliye oswa efase, false sinon.
/// Erè sèvè yo parèt an snackbar, fèy la rete louvri.
Future<bool> showVibeSheet(BuildContext context) async {
  final dark = AppSettings.instance.dark.value;
  final result = await safeShowModalBottomSheet<bool>(
    context: context,
    guardKey: 'vibe-sheet',
    isScrollControlled: true,
    backgroundColor: dark ? _sheetDark : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (context) => const _VibeSheet(),
  );
  return result ?? false;
}

class _VibeSheet extends StatefulWidget {
  const _VibeSheet();

  @override
  State<_VibeSheet> createState() => _VibeSheetState();
}

class _VibeSheetState extends State<_VibeSheet> {
  late String _emoji;
  String? _glow;
  late final TextEditingController _noteController;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final mine = VibeService.instance.myVibe;
    _emoji = (mine != null && VibeLogic.isValidEmoji(mine.emoji))
        ? mine.emoji
        : VibeLogic.emojis.first;
    _noteController = TextEditingController(text: mine?.note ?? '');
    _glow = mine?.glow;
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  Future<void> _publish() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    final t = AppSettings.instance.t;
    try {
      await VibeService.instance.publish(_emoji, _noteController.text, glow: _glow);
      if (!mounted) return;
      _showMessage(t('vibePublished'));
      Navigator.of(context).pop(true);
    } on VibeException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(e.message);
    }
  }

  Future<void> _clear() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    final t = AppSettings.instance.t;
    try {
      await VibeService.instance.clear();
      if (!mounted) return;
      _showMessage(t('vibeCleared'));
      Navigator.of(context).pop(true);
    } on VibeException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final hasVibe = VibeService.instance.myVibe != null;
    return _themed((dark) {
      final fg = dark ? Colors.white : _fgLight;
      final sub = dark ? _subDark : _subLight;
      return Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 12,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sub.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t('vibeTitle'),
                style: TextStyle(
                  color: fg,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                t('vibeSubtitle'),
                style: TextStyle(color: sub, fontSize: 13),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final emoji in VibeLogic.emojis)
                    _EmojiChip(
                      emoji: emoji,
                      selected: emoji == _emoji,
                      dark: dark,
                      onTap: _busy
                          ? null
                          : () {
                              HapticFeedback.lightImpact();
                              setState(() => _emoji = emoji);
                            },
                    ),
                ],
              ),
              const SizedBox(height: 18),
              Text('✨ Mood Glow', style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 10),
              Row(children: [
                for (final (id, label, color) in const [('or','Or',Color(0xFFF5B841)),('rose','Rose',Color(0xFFF472B6)),('bleu','Bleu',Color(0xFF60A5FA))])
                  Padding(padding: const EdgeInsets.only(right: 14),
                    child: GestureDetector(
                      onTap: _busy ? null : () { HapticFeedback.lightImpact(); setState(() => _glow = _glow == id ? null : id); },
                      child: Column(children: [
                        Container(width: 44, height: 44,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: color,
                            border: Border.all(color: _glow == id ? fg : Colors.transparent, width: 3),
                            boxShadow: [BoxShadow(color: color.withValues(alpha: .55), blurRadius: 14, spreadRadius: 2)]),
                          child: _glow == id ? const Icon(Icons.check, color: Colors.white) : null),
                        const SizedBox(height: 5),
                        Text(label, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ]))),
              ]),
              const SizedBox(height: 18),
              TextField(
                controller: _noteController,
                enabled: !_busy,
                maxLength: VibeLogic.maxNoteLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _publish(),
                style: TextStyle(color: fg, fontSize: 15),
                decoration: InputDecoration(
                  hintText: t('vibeNoteHint'),
                  hintStyle: TextStyle(color: sub),
                  filled: true,
                  fillColor: dark ? _surfaceDark : const Color(0xFFF2F2F5),
                  counterStyle: TextStyle(color: sub, fontSize: 11),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: _blue, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 50,
                child: ElevatedButton(
                  onPressed: _busy ? null : _publish,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeOutCubic,
                    child: _busy
                        ? const SizedBox(
                            key: ValueKey<String>('vibe-busy'),
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            t('publish'),
                            key: const ValueKey<String>('vibe-publish'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
              if (hasVibe) ...[
                const SizedBox(height: 6),
                TextButton(
                  onPressed: _busy ? null : _clear,
                  style: TextButton.styleFrom(foregroundColor: _danger),
                  child: Text(
                    t('vibeClear'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

class _EmojiChip extends StatelessWidget {
  const _EmojiChip({
    required this.emoji,
    required this.selected,
    required this.dark,
    required this.onTap,
  });

  final String emoji;
  final bool selected;
  final bool dark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        width: 52,
        height: 52,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected
              ? _blue.withValues(alpha: dark ? 0.28 : 0.14)
              : (dark ? _surfaceDark : const Color(0xFFF2F2F5)),
          border: Border.all(
            color: selected ? _blue : Colors.transparent,
            width: 2,
          ),
        ),
        child: AnimatedScale(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          scale: selected ? 1.18 : 1,
          child: KenEmoji3D(emoji, size: 30),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------
// Kat vibe yon lòt moun
// --------------------------------------------------------------------

/// Louvri kat vibe [vibe] la: gwo emoji, nòt la, tan ki rete a,
/// epi bouton Répondre si [onReply] bay (kat la fèmen anvan
/// [onReply] rele, pou kowòdonatè a louvri diskisyon an).
/// [ownerName] parèt kòm tit si li bay, sinon « Vibe ».
Future<void> showVibeCard(
  BuildContext context, {
  required UserVibe vibe,
  String? ownerName,
  VoidCallback? onReply,
}) async {
  final dark = AppSettings.instance.dark.value;
  await safeShowModalBottomSheet<void>(
    context: context,
    guardKey: 'vibe-card',
    backgroundColor: dark ? _sheetDark : Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _VibeCard(
      vibe: vibe,
      ownerName: ownerName,
      onReply: onReply == null
          ? null
          : () {
              Navigator.of(sheetContext).pop();
              onReply();
            },
    ),
  );
}

class _VibeCard extends StatelessWidget {
  const _VibeCard({required this.vibe, this.ownerName, this.onReply});

  final UserVibe vibe;
  final String? ownerName;
  final VoidCallback? onReply;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return _themed((dark) {
      final fg = dark ? Colors.white : _fgLight;
      final sub = dark ? _subDark : _subLight;
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: sub.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Center(
                child: Container(
                  width: 84,
                  height: 84,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _blue.withValues(alpha: dark ? 0.24 : 0.12),
                  ),
                  child: KenEmoji3D(vibe.emoji, size: 54),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                (ownerName != null && ownerName!.isNotEmpty)
                    ? ownerName!
                    : t('vibeLabel'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: fg,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (vibe.note.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  vibe.note,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: fg, fontSize: 16, height: 1.3),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.schedule, size: 15, color: sub),
                  const SizedBox(width: 4),
                  Text(
                    formatVibeRemaining(vibe),
                    style: TextStyle(color: sub, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (onReply != null) ...[
                SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      HapticFeedback.lightImpact();
                      onReply!();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    icon: const Icon(Icons.reply, size: 19),
                    label: Text(
                      t('reply'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                style: TextButton.styleFrom(foregroundColor: sub),
                child: Text(
                  t('vibeClose'),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }
}
