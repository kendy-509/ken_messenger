import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'capsule_service.dart';
import 'ui_polish.dart';
import 'voice_player_service.dart';

/// Vag 2 #6 — Widget Kapsil Tan + Mesaj Planifye.
///
/// - [showCapsuleSheet] : fèy kreyasyon an ( mòd + selektè
///   dat/lè/minit pèsonalize sèlman, san chip rapid ).
/// - [CapsuleCard] : kat kadnase a nan diskisyon an ( dégradé
///   vyolèt/ble, dekont vivan, shake si w peze twò bonè, ouvèti
///   an AnimatedSwitcher scale ).
/// - [ScheduledBanner] : lis mesaj planifye mwen yo + anile.
///
/// Tout tèks pase pa `AppSettings.instance.t('capsule...')`:
/// kowòdonatè a ajoute kle yo nan app_settings.dart ( lis konplè
/// ak tradiksyon fr/ht/en/es nan rapò a ).

const Color _violet = Color(0xFF7C3AED);
const Color _blue = Color(0xFF2563EB);

const LinearGradient _capsuleGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [_violet, _blue],
);

String _t(String key) => AppSettings.instance.t(key);

String _formatDateTime(DateTime value) {
  String two(int n) => n.toString().padLeft(2, '0');
  final local = value.toLocal();
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}

// ---------------------------------------------------------------------------
// Fèy kreyasyon an
// ---------------------------------------------------------------------------

/// Sa itilizatè a chwazi nan fèy la ( tèks sèlman pou kounya;
/// foto/vokal pase dirèkteman pa CapsuleService.createCapsule ).
class CapsuleDraft {
  const CapsuleDraft({
    required this.mode,
    required this.unlockAt,
    required this.text,
  });

  final CapsuleMode mode;
  final DateTime unlockAt;
  final String text;
}

/// Louvri fèy kreyasyon kapsil/planifye a. Retounen true si
/// mesaj la voye. Si [onSend] null, li rele
/// `CapsuleService.instance.createCapsule` dirèkteman.
Future<bool?> showCapsuleSheet(
  BuildContext context, {
  required String conversationId,
  Future<void> Function(CapsuleDraft draft)? onSend,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _CapsuleSheet(
      conversationId: conversationId,
      onSend: onSend,
    ),
  );
}

class _CapsuleSheet extends StatefulWidget {
  const _CapsuleSheet({required this.conversationId, this.onSend});

  final String conversationId;
  final Future<void> Function(CapsuleDraft draft)? onSend;

  @override
  State<_CapsuleSheet> createState() => _CapsuleSheetState();
}

class _CapsuleSheetState extends State<_CapsuleSheet> {
  final TextEditingController _textController = TextEditingController();
  CapsuleMode _mode = CapsuleMode.capsule;
  // Pa gen lè pa defò: moun lan pèsonalize dat, lè ak minit li
  // egzakteman nan selektè a (lòd Kendy 2026-12-26).
  DateTime? _unlockAt;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: (_unlockAt?.isAfter(now) ?? false) ? _unlockAt! : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5, now.month, now.day),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      // Minit egzak: selektè a pèmèt chwazi minit lib.
      initialTime: TimeOfDay.fromDateTime(
          _unlockAt ?? now.add(const Duration(hours: 1))),
      builder: (pickerContext, child) => MediaQuery(
        data:
            MediaQuery.of(pickerContext).copyWith(alwaysUse24HourFormat: false),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (time == null || !mounted) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    setState(() {
      if (capsuleUnlockValid(picked, DateTime.now())) {
        _unlockAt = picked;
        _error = null;
      } else {
        _error = _t('capsuleUnlockPast');
      }
    });
  }

  String get _preview {
    final unlockAt = _unlockAt;
    if (unlockAt == null) return _t('capsuleChooseDateTimeFirst');
    final now = DateTime.now();
    final local = unlockAt.toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(local.year, local.month, local.day);
    String two(int n) => n.toString().padLeft(2, '0');
    final date = '${two(local.day)}/${two(local.month)}/${local.year}';
    final String when;
    if (day == today) {
      when = '${_t('capsuleSummaryToday')} ($date)';
    } else if (day == today.add(const Duration(days: 1))) {
      when = '${_t('capsuleSummaryTomorrow')} ($date)';
    } else {
      when = date;
    }
    // Rezime a se yon fraz klè: sa k ap pase a, ki jou, ki lè.
    return _t(_mode == CapsuleMode.capsule
            ? 'capsuleSummaryOpen'
            : 'capsuleSummarySend')
        .replaceAll('{when}', when)
        .replaceAll('{time}', _previewTime(local));
  }

  /// Lè a nan fòma lang aktif la: fr/es an 24 è, ht ak
  /// maten/aswè, en an AM/PM.
  String _previewTime(DateTime local) {
    String two(int n) => n.toString().padLeft(2, '0');
    switch (AppSettings.instance.language.value) {
      case 'fr':
      case 'es':
        return '${local.hour}h${two(local.minute)}';
      case 'ht':
        var hour = local.hour % 12;
        if (hour == 0) hour = 12;
        return '$hour:${two(local.minute)} '
            '${local.hour < 12 ? 'maten' : 'aswè'}';
      default:
        return formatCapsuleTimeAmPm(local);
    }
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      setState(() => _error = _t('capsuleEmptyText'));
      return;
    }
    final unlockAt = _unlockAt;
    if (unlockAt == null) {
      setState(() => _error = _t('capsuleChooseDateTimeFirst'));
      return;
    }
    if (!unlockAt.isAfter(DateTime.now().add(const Duration(seconds: 5)))) {
      setState(() => _error = _t('capsuleUnlockPast'));
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    final draft = CapsuleDraft(mode: _mode, unlockAt: unlockAt, text: text);
    try {
      final onSend = widget.onSend;
      if (onSend != null) {
        await onSend(draft);
      } else {
        await CapsuleService.instance.createCapsule(
          conversationId: widget.conversationId,
          mode: draft.mode,
          unlockAt: draft.unlockAt,
          text: draft.text,
        );
      }
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = _t('capsuleError');
      });
    }
  }

  Widget _modeOption(
      CapsuleMode mode, IconData icon, String labelKey, String infoKey) {
    final selected = _mode == mode;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: KenPressScale(
        child: GestureDetector(
          onTap: () {
            HapticFeedback.selectionClick();
            setState(() => _mode = mode);
          },
          child: AnimatedContainer(
            duration: kenMotionDuration(context, 220),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              gradient: selected ? _capsuleGradient : null,
              color: selected
                  ? null
                  : (dark ? const Color(0xFF1F2430) : const Color(0xFFF1F3F8)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected
                      ? Colors.white
                      : (dark ? Colors.white70 : Colors.black54),
                ),
                const SizedBox(height: 6),
                Text(
                  _t(labelKey),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: selected
                        ? Colors.white
                        : (dark ? Colors.white : Colors.black87),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _t(infoKey),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.3,
                    fontFamily: 'Roboto',
                    color: selected
                        ? Colors.white.withValues(alpha: 0.92)
                        : (dark ? Colors.white60 : Colors.black54),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tit yon etap: ti sèk nimewo + tèks klè, pou moun swiv
  /// ekran an san reflechi.
  Widget _stepTitle(int number, String labelKey) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(
              gradient: _capsuleGradient,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                '$number',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  fontFamily: 'Roboto',
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _t(labelKey),
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: dark ? Colors.white : Colors.black87,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    // Ba navigasyon telefòn nan (ba Android anba ekran an):
    // bouton Voye a dwe chita byen anlè l ak yon espas klè.
    // Fon panèl la desann jous anba ekran an, men padding
    // anndan an = wotè ba navigasyon an + 20 espas konfò.
    // Lè klavye a louvri, panèl la monte anlè klavye a epi
    // padding la retounen 16 (pa doub konte).
    final keyboard = media.viewInsets.bottom;
    final bottomPadding =
        keyboard > 0 ? 16.0 : media.viewPadding.bottom + 20;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: SafeArea(
        top: false,
        bottom: false,
        child: Container(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF12151D) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 44,
                          height: 5,
                          decoration: BoxDecoration(
                            color: dark ? Colors.white24 : Colors.black12,
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: const BoxDecoration(
                              gradient: _capsuleGradient,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.hourglass_top_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _t('capsuleTitle'),
                                  style: const TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 280),
                                  switchInCurve: Curves.easeOutCubic,
                                  child: Text(
                                    _t(
                                      _mode == CapsuleMode.capsule
                                          ? 'capsuleModeCapsuleHint'
                                          : 'capsuleModeScheduledHint',
                                    ),
                                    key: ValueKey(_mode),
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: dark
                                          ? Colors.white60
                                          : Colors.black54,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          _modeOption(
                            CapsuleMode.capsule,
                            Icons.lock_clock_rounded,
                            'capsuleModeCapsule',
                            'capsuleModeCapsuleInfo',
                          ),
                          const SizedBox(width: 10),
                          _modeOption(
                            CapsuleMode.scheduled,
                            Icons.schedule_send_rounded,
                            'capsuleModeScheduled',
                            'capsuleModeScheduledInfo',
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _stepTitle(1, 'capsuleStepWrite'),
                      TextField(
                        controller: _textController,
                        maxLines: 4,
                        minLines: 2,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: InputDecoration(
                          hintText: _t('capsuleWriteHint'),
                          filled: true,
                          fillColor: dark
                              ? const Color(0xFF1F2430)
                              : const Color(0xFFF1F3F8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(18),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.all(16),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _stepTitle(
                        2,
                        _mode == CapsuleMode.capsule
                            ? 'capsuleStepWhenOpen'
                            : 'capsuleStepWhenSend',
                      ),
                      // Yon sèl bouton klè: moun lan pèsonalize dat li,
                      // lè li ak minit li egzakteman (lòd Kendy).
                      KenPressScale(
                        child: OutlinedButton.icon(
                          onPressed: _pickDateTime,
                          icon: const Icon(Icons.calendar_month_rounded,
                              size: 20),
                          label: Text(
                            _unlockAt == null
                                ? _t('capsulePickDateTimeFull')
                                : _formatDateTime(_unlockAt!),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Roboto',
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: _violet,
                            side: BorderSide(
                              color: _unlockAt == null ? _violet : _blue,
                              width: 1.4,
                            ),
                            minimumSize: const Size.fromHeight(52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      _stepTitle(3, 'capsuleStepCheck'),
                      Row(
                        children: [
                          const Icon(Icons.event_available_rounded,
                              size: 18, color: _violet),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _preview,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              KenPressScale(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: _capsuleGradient,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ElevatedButton(
                    onPressed: _sending ? null : _send,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(54),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                    child: _sending
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            _t(_mode == CapsuleMode.capsule
                                ? 'capsuleSend'
                                : 'capsuleSendScheduled'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Kat kapsil la nan diskisyon an
// ---------------------------------------------------------------------------

/// Kat yon mesaj `kind='capsule'`. Kowòdonatè a pase [messageId]
/// a ak [body] a ( JSON payload la ) apati ChatMessage la.
///
/// - Dekont vivan chak segonn ( lè lokal pou afichaj sèlman ).
/// - Klik: nou toujou mande RPC a ( sèvè a deside ); si li
///   refize, kat la shake + haptic + mesaj « rete kadnase ».
/// - Mòd scheduled, lè a pase: li louvri otomatikman ( mesaj
///   planifye a parèt kòm kontni, pa kòm kadna ).
/// - Mòd capsule, lè a pase: klik pou louvri ( seremoni an ).
class CapsuleCard extends StatefulWidget {
  const CapsuleCard({
    super.key,
    required this.messageId,
    required this.body,
    required this.isMine,
    this.conversationId,
    this.opener,
    this.clock,
  });

  final String messageId;

  /// `messages.body` la ( JSON {v:1, mode, unlockAt} ).
  final String body;
  final bool isMine;
  final String? conversationId;

  /// Pou tès yo: ranplase apèl RPC a.
  final Future<CapsuleSecret> Function(String messageId)? opener;

  /// Pou tès yo: ranplase revèy lokal la.
  final DateTime Function()? clock;

  @override
  State<CapsuleCard> createState() => _CapsuleCardState();
}

class _CapsuleCardState extends State<CapsuleCard>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  late DateTime _now;
  CapsuleSecret? _secret;
  bool _opening = false;
  bool _lockedMessage = false;
  bool _autoTried = false;
  late final AnimationController _shakeController;

  CapsulePayload? get _payload => CapsulePayload.decode(widget.body);

  DateTime _readNow() => widget.clock?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _now = _readNow();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = _readNow());
      _maybeAutoOpen();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoOpen());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _shakeController.dispose();
    super.dispose();
  }

  void _maybeAutoOpen() {
    final payload = _payload;
    if (payload == null || _secret != null || _opening || _autoTried) return;
    if (payload.mode != CapsuleMode.scheduled) return;
    if (_now.isBefore(payload.unlockAt)) return;
    _autoTried = true;
    unawaited(_tryOpen(silent: true));
  }

  Future<void> _tryOpen({bool silent = false}) async {
    if (_opening || _secret != null) return;
    setState(() {
      _opening = true;
      _lockedMessage = false;
    });
    try {
      final opener = widget.opener ?? CapsuleService.instance.openCapsule;
      final secret = await opener(widget.messageId);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _secret = secret;
        _opening = false;
      });
    } on CapsuleLockedException {
      if (!mounted) return;
      setState(() {
        _opening = false;
        _lockedMessage = true;
      });
      if (!silent) {
        HapticFeedback.heavyImpact();
        unawaited(_shakeController.forward(from: 0));
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _opening = false);
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_t('capsuleError'))),
        );
      }
    }
  }

  Widget _lockedView(CapsulePayload payload) {
    final remaining = capsuleRemainingAt(now: _now, unlockAt: payload.unlockAt);
    final ready = remaining == Duration.zero;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 58,
          height: 58,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.18),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
          ),
          child: Icon(
            ready
                ? Icons.lock_open_rounded
                : (payload.mode == CapsuleMode.scheduled
                    ? Icons.schedule_rounded
                    : Icons.hourglass_top_rounded),
            color: Colors.white,
            size: 28,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _t(
            payload.mode == CapsuleMode.scheduled
                ? 'capsuleModeScheduled'
                : 'capsuleModeCapsule',
          ),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 4),
        if (!ready) ...[
          Text(
            _t('capsuleOpensIn'),
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.8),
              fontSize: 12.5,
            ),
          ),
          Text(
            formatCapsuleCountdown(remaining),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
        Text(
          '${_t('capsuleScheduledFor')} ${_formatDateTime(payload.unlockAt)}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.85),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          child: _opening
              ? Row(
                  key: const ValueKey('opening'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _t('capsuleOpening'),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ],
                )
              : Text(
                  _lockedMessage
                      ? _t('capsuleLocked')
                      : _t(ready ? 'capsuleTapToOpen' : 'capsuleKeepSecret'),
                  key: ValueKey(_lockedMessage ? 'locked' : 'hint'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ],
    );
  }

  Widget _voiceView(CapsuleSecret secret, CapsulePayload payload) {
    final voiceId = 'capsule-${widget.messageId}';
    return ValueListenableBuilder<VoicePlaybackState>(
      valueListenable: VoicePlayerService.instance.state,
      builder: (context, state, _) {
        final isThis = state.messageId == voiceId;
        final playing = isThis && state.playing;
        return Row(
          children: [
            GestureDetector(
              onTap: () async {
                HapticFeedback.selectionClick();
                final ok = await VoicePlayerService.instance.toggle(
                  messageId: voiceId,
                  url: secret.mediaUrl,
                  localPath: null,
                  durationMs: payload.durationMs,
                  conversationId: widget.conversationId,
                  label: _t('capsuleVoice'),
                );
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(_t('capsuleError'))),
                  );
                }
              },
              child: Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: _violet,
                  size: 28,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _t('capsuleVoice'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: isThis ? state.progress : 0,
                      minHeight: 5,
                      backgroundColor: Colors.white.withValues(alpha: 0.3),
                      valueColor:
                          const AlwaysStoppedAnimation<Color>(Colors.white),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _openedView(CapsuleSecret secret, CapsulePayload payload) {
    final caption = secret.body?.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.lock_open_rounded, color: Colors.white, size: 18),
            const SizedBox(width: 6),
            Text(
              _t('capsuleOpened'),
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.9),
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (secret.kind == CapsuleSecretKind.photo &&
            secret.mediaUrl != null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: CachedNetImage(
              url: secret.mediaUrl!,
              height: 220,
              fit: BoxFit.cover,
              placeholder: Container(
                height: 220,
                color: Colors.white.withValues(alpha: 0.15),
                child: const Icon(
                  Icons.photo_rounded,
                  color: Colors.white70,
                  size: 40,
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (secret.kind == CapsuleSecretKind.voice) _voiceView(secret, payload),
        if (caption != null && caption.isNotEmpty) ...[
          if (secret.kind == CapsuleSecretKind.voice)
            const SizedBox(height: 10),
          SelectableText(
            caption,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.35,
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final payload = _payload;
    if (payload == null) {
      // Body a pa yon payload kapsil valab: pa janm montre JSON brit la.
      return const SizedBox.shrink();
    }
    final secret = _secret;
    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final offset = math.sin(t * math.pi * 4) * 8 * (1 - t);
        return Transform.translate(offset: Offset(offset, 0), child: child);
      },
      child: GestureDetector(
        onTap: secret == null ? () => unawaited(_tryOpen()) : null,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 320),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: _capsuleGradient,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: _violet.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeOutCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.92, end: 1).animate(animation),
                child: child,
              ),
            ),
            child: secret == null
                ? KeyedSubtree(
                    key: const ValueKey('locked'),
                    child: _lockedView(payload),
                  )
                : KeyedSubtree(
                    key: const ValueKey('opened'),
                    child: _openedView(secret, payload),
                  ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Banner mesaj planifye mwen yo
// ---------------------------------------------------------------------------

/// Lis mesaj planifye mwen yo nan diskisyon an, ak bouton anile.
/// Li kache tèt li nèt lè pa gen anyen planifye.
class ScheduledBanner extends StatefulWidget {
  const ScheduledBanner({
    super.key,
    required this.conversationId,
    this.loader,
    this.onCancel,
  });

  final String conversationId;

  /// Pou tès yo: ranplase chajman sèvè a.
  final Future<List<CapsuleMeta>> Function()? loader;

  /// Pou tès yo: ranplase anilasyon sèvè a.
  final Future<void> Function(String messageId)? onCancel;

  @override
  State<ScheduledBanner> createState() => _ScheduledBannerState();
}

class _ScheduledBannerState extends State<ScheduledBanner> {
  List<CapsuleMeta> _items = const [];
  Timer? _timer;
  StreamSubscription<void>? _subscription;
  bool _reloading = false;
  DateTime _now = DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(_reload());
    _subscription = CapsuleService.instance.changes.listen((_) {
      unawaited(_reload());
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
      if (_items.any((item) => !item.unlockAt.isAfter(_now))) {
        unawaited(_reload());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  Future<void> _reload() async {
    if (_reloading) return;
    _reloading = true;
    try {
      final loader = widget.loader ??
          () => CapsuleService.instance.myScheduled(widget.conversationId);
      final items = await loader();
      if (!mounted) return;
      setState(() => _items = items);
    } catch (_) {
      // Banner a rete jan l ye a; pwochen aksyon an ap re-eseye.
    } finally {
      _reloading = false;
    }
  }

  Future<void> _confirmCancel(CapsuleMeta item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(_t('capsuleCancel')),
        content: Text(_t('capsuleCancelConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(_t('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(_t('capsuleCancel')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final onCancel = widget.onCancel ?? CapsuleService.instance.cancelCapsule;
      await onCancel(item.messageId);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('capsuleCancelled'))),
      );
      await _reload();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_t('capsuleError'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible =
        _items.where((item) => item.unlockAt.isAfter(_now)).toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        gradient: _capsuleGradient,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.schedule_send_rounded,
                  color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Text(
                _t('capsuleBannerTitle'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          for (final item in visible)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_t('capsuleScheduledFor')} '
                      '${_formatDateTime(item.unlockAt)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      formatCapsuleCountdown(
                        capsuleRemainingAt(now: _now, unlockAt: item.unlockAt),
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => unawaited(_confirmCancel(item)),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: _t('capsuleCancel'),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
