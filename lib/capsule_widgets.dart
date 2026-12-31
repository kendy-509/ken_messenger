import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'capsule_service.dart';
import 'r2_media_service.dart';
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

/// Sans-serif pwòp + chif tabular pou dat/lè/bouton/deskripsyon
/// kapsil yo (serif la rete sèlman pou tit la).
TextStyle _sans(double size, FontWeight weight, [Color? color]) => TextStyle(
      fontFamily: KenDesign.sans,
      fontSize: size,
      fontWeight: weight,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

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
    this.photos = const [],
    this.videos = const [],
  });

  final CapsuleMode mode;
  final DateTime unlockAt;
  final String text;
  final List<List<int>> photos;

  /// Videyo yo (max 15 segond, menm règ diskisyon an).
  final List<({List<int> bytes, String ext})> videos;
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
  // Chwa Kendy 2026-12-26: minit egzak (1, 2, 3, 4...) oswa
  // èdtan, oswa dat & lè egzak. Defò: minit.
  String _unit = 'minutes';
  int _amount = 5;
  bool _sending = false;
  String? _error;
  final List<List<int>> _photos = [];
  final List<({List<int> bytes, String ext})> _videos = [];

  @override
  void initState() {
    super.initState();
    _unlockAt = DateTime.now().add(const Duration(minutes: 5));
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  void _applyDuration() {
    if (_unit == 'date') return;
    // Max 30 jou: 43200 minit / 720 èdtan.
    final amount = _amount.clamp(1, _unit == 'minutes' ? 43200 : 720);
    setState(() {
      _amount = amount;
      _unlockAt = DateTime.now().add(_unit == 'minutes'
          ? Duration(minutes: amount)
          : Duration(hours: amount));
      _error = null;
    });
  }

  Widget _unitChip(String unit, String labelKey) {
    final selected = _unit == unit;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _unit = unit);
          if (unit != 'date') _applyDuration();
        },
        child: AnimatedContainer(
          duration: kenMotionDuration(context, 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: selected ? _capsuleGradient : null,
            color: selected
                ? null
                : (dark ? const Color(0xFF1F2430) : const Color(0xFFF1F3F8)),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            _t(labelKey),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: selected
                  ? Colors.white
                  : (dark ? Colors.white : Colors.black87),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _pickDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: (_unlockAt?.isAfter(now) ?? false) &&
              _unlockAt!.isBefore(now.add(const Duration(days: 30)))
          ? _unlockAt!
          : now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 30)),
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
    // Repons a Segond Egzak: chwazi segond la tou (0-59).
    var second = 0;
    final chosenSecond = await showDialog<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('⏱️ Seconde exacte'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${second.toString().padLeft(2, '0')} s',
                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
            Slider(
              value: second.toDouble(), min: 0, max: 59, divisions: 59,
              label: '$second',
              onChanged: (v) => setLocal(() => second = v.round()),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, 0),
                child: const Text('00 s')),
            FilledButton(onPressed: () => Navigator.pop(ctx, second),
                child: const Text('OK')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    final picked = DateTime(date.year, date.month, date.day, time.hour,
        time.minute, chosenSecond ?? 0);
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

  Future<void> _pickPhotos() async {
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 82,
      maxWidth: 1440,
      limit: 10,
    );
    if (picked.isEmpty || !mounted) return;
    final bytes = <List<int>>[];
    for (final file in picked.take(10 - _photos.length)) {
      bytes.add(await file.readAsBytes());
    }
    if (!mounted) return;
    setState(() => _photos.addAll(bytes));
  }

  /// Videyo kapsil la: menm règ 15 segond diskisyon an.
  /// Videyo pi long pase 15 segond refize klè, li pa monte.
  Future<void> _pickVideo() async {
    if (_photos.length + _videos.length >= 10) return;
    final picked =
        await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final controller = VideoPlayerController.file(File(picked.path));
    try {
      await controller.initialize().timeout(const Duration(seconds: 15));
      final seconds = controller.value.duration.inMilliseconds / 1000;
      if (seconds > 15.5) {
        if (mounted) setState(() => _error = _t('capsuleVideoTooLong'));
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _error = _t('capsuleError'));
      return;
    } finally {
      await controller.dispose();
    }
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    final ext = picked.path.split('.').last.toLowerCase();
    setState(() {
      _error = null;
      _videos.add((bytes: bytes, ext: ext.isEmpty ? 'mp4' : ext));
    });
  }

  Future<void> _send() async {
    final text = _textController.text.trim();
    if (text.isEmpty && _photos.isEmpty && _videos.isEmpty) {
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
    final draft = CapsuleDraft(mode: _mode, unlockAt: unlockAt, text: text, photos: List.of(_photos), videos: List.of(_videos));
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
          mediaItems: [
            for (final photo in draft.photos)
              (
                bytes: photo,
                ext: 'jpg',
                contentType: 'image/jpeg',
                isVideo: false
              ),
            for (final video in draft.videos)
              (
                bytes: video.bytes,
                ext: video.ext,
                contentType: 'video/${video.ext == 'mov' ? 'quicktime' : 'mp4'}',
                isVideo: true
              ),
          ],
          secretKind: draft.photos.isEmpty && draft.videos.isEmpty
              ? CapsuleSecretKind.text
              : CapsuleSecretKind.photo,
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
              style: _sans(
                15,
                FontWeight.w800,
                dark ? Colors.white : Colors.black87,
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
                                  style: KenDesign.title(
                                    size: 21,
                                    color: dark ? Colors.white : Colors.black87,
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
                                    style: _sans(
                                      13,
                                      FontWeight.w500,
                                      dark ? Colors.white60 : Colors.black54,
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
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickPhotos,
                              icon: const Icon(Icons.photo_library_rounded,
                                  size: 20),
                              label: Text(_t('capsulePhotos'), maxLines: 1, style: _sans(14, FontWeight.w700)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _violet,
                                side: const BorderSide(
                                    color: _violet, width: 1.2),
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _pickVideo,
                              icon: const Icon(Icons.videocam_rounded,
                                  size: 20),
                              label: Text(_t('capsuleVideoShort'), maxLines: 1, style: _sans(14, FontWeight.w700)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: _violet,
                                side: const BorderSide(
                                    color: _violet, width: 1.2),
                                minimumSize: const Size.fromHeight(48),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (_videos.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (var i = 0; i < _videos.length; i++)
                              Chip(
                                avatar: const Icon(Icons.play_circle_rounded,
                                    size: 18, color: _violet),
                                label: Text('${_t('capsuleVideo')} ${i + 1}'),
                                onDeleted: () =>
                                    setState(() => _videos.removeAt(i)),
                              ),
                          ],
                        ),
                      ],
                      if (_photos.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 76,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: _photos.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(width: 8),
                            itemBuilder: (context, i) => Stack(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: Image.memory(
                                    Uint8List.fromList(_photos[i]),
                                    width: 76,
                                    height: 76,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Positioned(
                                  top: 2,
                                  right: 2,
                                  child: GestureDetector(
                                    onTap: () =>
                                        setState(() => _photos.removeAt(i)),
                                    child: Container(
                                      decoration: const BoxDecoration(
                                        color: Colors.black54,
                                        shape: BoxShape.circle,
                                      ),
                                      padding: const EdgeInsets.all(3),
                                      child: const Icon(Icons.close_rounded,
                                          color: Colors.white, size: 15),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 18),
                      _stepTitle(
                        2,
                        _mode == CapsuleMode.capsule
                            ? 'capsuleStepWhenOpen'
                            : 'capsuleStepWhenSend',
                      ),
                      Row(
                        children: [
                          _unitChip('minutes', 'capsuleUnitMinutes'),
                          const SizedBox(width: 8),
                          _unitChip('hours', 'capsuleUnitHours'),
                          const SizedBox(width: 8),
                          _unitChip('date', 'capsulePickDateTime'),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (_unit != 'date') ...[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            IconButton.filledTonal(
                              onPressed: _amount > 1
                                  ? () {
                                      _amount--;
                                      _applyDuration();
                                    }
                                  : null,
                              icon: const Icon(Icons.remove_rounded),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              width: 110,
                              child: TextField(
                                key: const ValueKey('capsuleAmount'),
                                controller: TextEditingController(
                                    text: '$_amount')
                                  ..selection = TextSelection.collapsed(
                                      offset: '$_amount'.length),
                                keyboardType: TextInputType.number,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'Roboto',
                                  fontFeatures: [
                                    FontFeature.tabularFigures()
                                  ],
                                ),
                                decoration: InputDecoration(
                                  suffixText: _unit == 'minutes'
                                      ? 'min'
                                      : _t('capsuleUnitHours'),
                                  filled: true,
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    borderSide: BorderSide.none,
                                  ),
                                ),
                                onChanged: (value) {
                                  final parsed = int.tryParse(value);
                                  if (parsed != null && parsed > 0) {
                                    _amount = parsed;
                                    _applyDuration();
                                  }
                                },
                              ),
                            ),
                            const SizedBox(width: 12),
                            IconButton.filledTonal(
                              onPressed: () {
                                _amount++;
                                _applyDuration();
                              },
                              icon: const Icon(Icons.add_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _unlockAt == null
                              ? ''
                              : _formatDateTime(_unlockAt!),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            fontFamily: 'Roboto',
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ] else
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
                      const SizedBox(height: 8),
                      Text(
                        _t('capsuleMax30'),
                        textAlign: TextAlign.center,
                        style: _sans(
                          12.5,
                          FontWeight.w600,
                          dark ? Colors.white54 : Colors.black45,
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
                              style: _sans(13.5, FontWeight.w600)
                                  .copyWith(height: 1.35),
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
                      // Padding anba: 10h59 etap 3 a pa koupe ankò.
                      const SizedBox(height: 28),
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
                            style: _sans(16, FontWeight.w800, Colors.white),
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
    this.metaLabel,
    this.metaTicks,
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

  /// Lè voye a (ex: 6h23) ki chita anndan kat la anba dwat.
  final String? metaLabel;

  /// Tik yo (✓✓) bò lè a, si se mesaj pa mwen.
  final Widget? metaTicks;

  @override
  State<CapsuleCard> createState() => _CapsuleCardState();
}

class _CapsuleCardState extends State<CapsuleCard>
    with TickerProviderStateMixin {
  Timer? _timer;
  late DateTime _now;
  CapsuleSecret? _secret;
  bool _opening = false;
  bool _lockedMessage = false;
  bool _autoTried = false;
  late final AnimationController _shakeController;
  late final AnimationController _pulseController;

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
    // Pulsasyon limyè trè dous (fèmen) + shimmer (pare).
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);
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
    _pulseController.dispose();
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
    if (_opening) return;
    // Prive tout tan: kontni kapsil la pa janm parèt anklè nan
    // lis la. Chak peze louvri l an plen ekran (260 ms scale
    // morph), soti = li re-retounen kache anndan kat la.
    final cached = _secret;
    if (cached != null && _payload?.mode == CapsuleMode.capsule) {
      await _showFullscreen(cached);
      return;
    }
    if (_secret != null) return;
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
      if (_payload?.mode == CapsuleMode.capsule && !silent) {
        await _showFullscreen(secret);
      }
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

  Future<void> _showFullscreen(CapsuleSecret secret) async {
    final payload = _payload;
    if (payload == null || !mounted) return;
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 260),
        reverseTransitionDuration: const Duration(milliseconds: 260),
        pageBuilder: (_, __, ___) => _CapsuleFullscreenPage(
          secret: secret,
          payload: payload,
          voiceView: _voiceView(secret, payload),
        ),
        transitionsBuilder: (_, animation, __, child) {
          final curved =
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.86, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Widget _lockedView(CapsulePayload payload) {
    final remaining = capsuleRemainingAt(now: _now, unlockAt: payload.unlockAt);
    final ready = remaining == Duration.zero;
    String two(int n) => n.toString().padLeft(2, '0');
    final local = payload.unlockAt.toLocal();
    final dateLabel =
        '${two(local.day)}/${two(local.month)} à ${two(local.hour)}:${two(local.minute)}';
    return AnimatedBuilder(
      animation: _pulseController,
      builder: (context, _) {
        final pulse = Curves.easeInOut.transform(_pulseController.value);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Kadna a: fèmen + pulsasyon dous; pare = dekadnase
            // + shimmer limyè k ap pase sou sèk la.
            Container(
              width: 58,
              height: 58,
              decoration: BoxDecoration(
                color: Colors.white
                    .withValues(alpha: ready ? 0.24 : 0.14 + pulse * 0.08),
                shape: BoxShape.circle,
                border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white
                        .withValues(alpha: ready ? 0.35 : pulse * 0.18),
                    blurRadius: ready ? 22 : 10 + pulse * 10,
                    spreadRadius: ready ? 2 : pulse * 2,
                  ),
                ],
              ),
              child: Icon(
                ready
                    ? Icons.lock_open_rounded
                    : (payload.mode == CapsuleMode.scheduled
                        ? Icons.schedule_rounded
                        : Icons.lock_rounded),
                color: Colors.white,
                size: 28,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              _t(payload.mode == CapsuleMode.scheduled
                  ? 'capsuleModeScheduled'
                  : 'capsuleModeCapsule'),
              style: _sans(15, FontWeight.w800, Colors.white)
                  .copyWith(letterSpacing: 0.4),
            ),
            const SizedBox(height: 4),
            if (!ready) ...[
              // Kont a rebou an dirèk, chif tabular.
              Text(
                '${_t('capsuleOpensIn')} ${formatCapsuleCountdown(remaining)}',
                style: _sans(20, FontWeight.w800, Colors.white),
              ),
              const SizedBox(height: 2),
              Text(
                dateLabel,
                style: _sans(12.5, FontWeight.w600,
                    Colors.white.withValues(alpha: 0.85)),
              ),
            ] else
              Text(
                dateLabel,
                style: _sans(12.5, FontWeight.w600,
                    Colors.white.withValues(alpha: 0.85)),
              ),
            const SizedBox(height: 10),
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
                        Text(_t('capsuleOpening'),
                            style: _sans(13, FontWeight.w600, Colors.white)),
                      ],
                    )
                  : ready
                      // Pil « Touchez pour ouvrir » ak shimmer.
                      ? Container(
                          key: const ValueKey('ready-pill'),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white
                                .withValues(alpha: 0.20 + pulse * 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: Colors.white.withValues(alpha: 0.45)),
                          ),
                          child: Text(
                            _lockedMessage
                                ? _t('capsuleLocked')
                                : _t('capsuleTapToOpen'),
                            style: _sans(13, FontWeight.w800, Colors.white),
                          ),
                        )
                      : Text(
                          _lockedMessage
                              ? _t('capsuleLocked')
                              : _t('capsuleKeepSecret'),
                          key: const ValueKey('hint'),
                          textAlign: TextAlign.center,
                          style: _sans(13, FontWeight.w600,
                              Colors.white.withValues(alpha: 0.9)),
                        ),
            ),
          ],
        );
      },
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
            secret.mediaItems.isNotEmpty) ...[
          GestureDetector(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => _CapsulePhotoViewer(items: secret.mediaItems),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  secret.mediaItems.first.isVideo
                      ? Container(
                          height: 220,
                          color: Colors.black54,
                          child: const Icon(Icons.play_circle_rounded,
                              color: Colors.white, size: 64),
                        )
                      : CachedNetImage(
                    url: secret.mediaItems.first.url,
                    height: 220,
                    fit: BoxFit.cover,
                    placeholder: Container(
                      height: 220,
                      color: Colors.white.withValues(alpha: 0.15),
                      child: const Icon(Icons.photo_rounded,
                          color: Colors.white70, size: 40),
                    ),
                  ),
                  if (secret.mediaItems.length > 1)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '1/${secret.mediaItems.length}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                ],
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
      return const SizedBox.shrink();
    }
    final secret = _secret;
    // Prive tout tan: mòd capsule a toujou montre kat kadnase/
    // pare a nan lis la, menm apre l fin ouvri yon fwa.
    final showInline =
        secret != null && payload.mode == CapsuleMode.scheduled;
    return AnimatedBuilder(
      animation: _shakeController,
      builder: (context, child) {
        final t = _shakeController.value;
        final offset = math.sin(t * math.pi * 4) * 8 * (1 - t);
        return Transform.translate(offset: Offset(offset, 0), child: child);
      },
      child: GestureDetector(
        onTap: showInline ? null : () => unawaited(_tryOpen()),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 10),
          decoration: BoxDecoration(
            gradient: _capsuleGradient,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: _violet.withValues(alpha: 0.38),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeOutCubic,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale:
                        Tween<double>(begin: 0.92, end: 1).animate(animation),
                    child: child,
                  ),
                ),
                child: showInline
                    ? KeyedSubtree(
                        key: const ValueKey('opened'),
                        child: _openedView(secret, payload),
                      )
                    : KeyedSubtree(
                        key: const ValueKey('locked'),
                        child: _lockedView(payload),
                      ),
              ),
              // Lè + tik anndan kat la, anba dwat (6h23 ✓✓).
              if (widget.metaLabel != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        widget.metaLabel!,
                        style: _sans(11.5, FontWeight.w600,
                            Colors.white.withValues(alpha: 0.85)),
                      ),
                      if (widget.metaTicks != null) ...[
                        const SizedBox(width: 4),
                        widget.metaTicks!,
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Plen ekran prive kapsil la: kontni a parèt isit la sèlman,
/// lè w soti li re-retounen kache anndan kat la.
class _CapsuleFullscreenPage extends StatelessWidget {
  const _CapsuleFullscreenPage({
    required this.secret,
    required this.payload,
    required this.voiceView,
  });

  final CapsuleSecret secret;
  final CapsulePayload payload;
  final Widget voiceView;

  @override
  Widget build(BuildContext context) {
    final caption = secret.body?.trim();
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: _capsuleGradient),
        child: SafeArea(
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded,
                        color: Colors.white),
                  ),
                  const Icon(Icons.lock_open_rounded,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 6),
                  Text(_t('capsuleOpened'),
                      style: _sans(14, FontWeight.w800, Colors.white)),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (secret.kind == CapsuleSecretKind.photo &&
                          secret.mediaItems.isNotEmpty) ...[
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => _CapsulePhotoViewer(
                                  items: secret.mediaItems),
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: secret.mediaItems.first.isVideo
                                ? Container(
                                    height: 320,
                                    color: Colors.black54,
                                    child: const Icon(
                                        Icons.play_circle_rounded,
                                        color: Colors.white,
                                        size: 72),
                                  )
                                : CachedNetImage(
                                    url: secret.mediaItems.first.url,
                                    height: 320,
                                    fit: BoxFit.cover,
                                    placeholder: Container(
                                      height: 320,
                                      color: Colors.white
                                          .withValues(alpha: 0.15),
                                      child: const Icon(Icons.photo_rounded,
                                          color: Colors.white70, size: 48),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (secret.kind == CapsuleSecretKind.voice) voiceView,
                      if (caption != null && caption.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        SelectableText(
                          caption,
                          style: _sans(18, FontWeight.w600, Colors.white)
                              .copyWith(height: 1.4),
                        ),
                      ],
                    ],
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


/// Visualiser foto + videyo kapsil la: pase dwèt (swipe) ant
/// yo, zoom foto ak dwèt, videyo jwe/peze pou pòz, kontè 1/N.
class _CapsulePhotoViewer extends StatefulWidget {
  const _CapsulePhotoViewer({required this.items});
  final List<({String url, bool isVideo})> items;
  @override
  State<_CapsulePhotoViewer> createState() => _CapsulePhotoViewerState();
}

class _CapsulePhotoViewerState extends State<_CapsulePhotoViewer> {
  int _index = 0;
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_index + 1}/${widget.items.length}'),
      ),
      body: SafeArea(
        child: PageView.builder(
          itemCount: widget.items.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => widget.items[i].isVideo
              ? _CapsuleVideoPage(url: widget.items[i].url)
              : InteractiveViewer(
                  child: Center(
                    child: CachedNetImage(
                      url: widget.items[i].url,
                      fit: BoxFit.contain,
                      placeholder: const Icon(Icons.photo_rounded,
                          color: Colors.white54, size: 48),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _CapsuleVideoPage extends StatefulWidget {
  const _CapsuleVideoPage({required this.url});
  final String url;
  @override
  State<_CapsuleVideoPage> createState() => _CapsuleVideoPageState();
}

class _CapsuleVideoPageState extends State<_CapsuleVideoPage> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    try {
      final resolved = await R2MediaService.instance.resolve(widget.url);
      if (resolved == null || !mounted) {
        if (mounted) setState(() => _failed = true);
        return;
      }
      final controller =
          VideoPlayerController.networkUrl(Uri.parse(resolved));
      await controller.initialize().timeout(const Duration(seconds: 20));
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      await controller.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (_failed) {
      return const Center(
        child: Icon(Icons.videocam_off_rounded,
            color: Colors.white54, size: 48),
      );
    }
    if (controller == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return GestureDetector(
      onTap: () => setState(() {
        controller.value.isPlaying ? controller.pause() : controller.play();
      }),
      child: Center(
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio == 0
              ? 16 / 9
              : controller.value.aspectRatio,
          child: VideoPlayer(controller),
        ),
      ),
    );
  }
}
