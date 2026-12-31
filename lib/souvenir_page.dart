import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'ken_avatar.dart';
import 'streak_service.dart';
import 'ui_polish.dart';
import 'voice_player_service.dart';

/// Vag 2 #9 — Badj streak + paj Kat Souvni.
///
/// Estil Ken Messenger: nwa/blan/ble, animasyon easeOutCubic.
/// Foto yo pase pa CachedNetImage (kach disk + dual-read R2/https
/// anndan l), vokal yo jwe pa VoicePlayerService global la.
/// Pataj kat la: RepaintBoundary → PNG → menm kanal natif ak QR la
/// (`ken_messenger/share` / shareImage, phone vid = selektè
/// WhatsApp). share_plus PA nan pubspec la, nou pa ajoute depandans.

const _blue = Color(0xFF2F7CF6);
const _shareChannel = MethodChannel('ken_messenger/share');

class _Palette {
  const _Palette(this.dark);
  final bool dark;
  Color get bg => dark ? const Color(0xFF0B0B0D) : const Color(0xFFF6F6F8);
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get card => dark ? const Color(0xFF17171B) : Colors.white;
  Color get chip => dark ? const Color(0xFF1E1E24) : const Color(0xFFECECF0);
}

/// Ti badj flanm « 🔥 N » ak pulsasyon dou. Li pa deside pou kont
/// li si l dwe parèt: sèvi ak [StreakLogic.badgeVisible] anvan
/// (Discussions: apati 2; header chat: apati 1).
class StreakBadge extends StatefulWidget {
  const StreakBadge({
    super.key,
    required this.count,
    this.onTap,
    this.compact = false,
  });

  /// Kantite jou streak la (deja pase nan effectiveCount).
  final int count;
  final VoidCallback? onTap;

  /// Vèsyon pi piti pou lis Discussions la.
  final bool compact;

  @override
  State<StreakBadge> createState() => _StreakBadgeState();
}

class _StreakBadgeState extends State<StreakBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Respekte « retire animasyon » sistèm lan: flanm lan rete fiks.
    if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.stop();
    } else if (!_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppSettings.instance.dark.value;
    final scale = Tween<double>(begin: 1, end: 1.14).animate(
      CurvedAnimation(parent: _pulse, curve: Curves.easeOutCubic),
    );
    final badge = Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.compact ? 7 : 9,
        vertical: widget.compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF2A1E12) : const Color(0xFFFFF1E2),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ScaleTransition(
            scale: scale,
            child: Text(
              '🔥',
              style: TextStyle(fontSize: widget.compact ? 12 : 14),
            ),
          ),
          const SizedBox(width: 3),
          Text(
            StreakLogic.formatCount(widget.count),
            style: TextStyle(
              fontSize: widget.compact ? 12 : 13,
              fontWeight: FontWeight.w700,
              color: dark ? const Color(0xFFFFB26B) : const Color(0xFFB85C00),
            ),
          ),
        ],
      ),
    );
    if (widget.onTap == null) return badge;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        widget.onTap!();
      },
      child: badge,
    );
  }
}

/// Paj Kat Souvni yon diskisyon: premye jou, streak + rekò, total
/// mesaj/vokal/foto, galri foto (griy) + lis vokal, epi bouton
/// « Partager la carte ». Tout chaje an asenkron ak skeleton:
/// paj la louvri touswit, done yo ranplase fòm yo san bloke.
class SouvenirPage extends StatefulWidget {
  const SouvenirPage({
    super.key,
    required this.conversationId,
    required this.otherName,
    this.otherPhotoUrl,
  });

  final String conversationId;
  final String otherName;

  /// Foto lòt moun lan (`r2://...` oswa https, dual-read).
  final String? otherPhotoUrl;

  @override
  State<SouvenirPage> createState() => _SouvenirPageState();
}

class _SouvenirPageState extends State<SouvenirPage> {
  final _cardKey = GlobalKey();
  bool _loading = true;
  bool _sharing = false;
  ConversationStreak? _streak;
  ConversationMemories? _memories;
  SouvenirGallery _gallery = const SouvenirGallery();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final service = StreakService.instance;
    // 3 lekti an paralèl: okenn pa bloke lòt la, paj la pa tann.
    final results = await Future.wait<Object?>([
      service.fetch(widget.conversationId),
      service.memories(widget.conversationId),
      service.gallery(widget.conversationId),
    ]);
    if (!mounted) return;
    setState(() {
      _streak = results[0] as ConversationStreak?;
      _memories = results[1] as ConversationMemories?;
      _gallery = results[2] as SouvenirGallery;
      _loading = false;
    });
  }

  Future<void> _shareCard() async {
    if (_sharing) return;
    final t = AppSettings.instance.t;
    setState(() => _sharing = true);
    var shared = false;
    try {
      final boundary = _cardKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary != null) {
        final image = await boundary.toImage(pixelRatio: 3);
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        if (bytes != null) {
          final dir = await getTemporaryDirectory();
          final file = File('${dir.path}/ken_messenger_souvenir.png');
          await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
          shared = await _shareChannel.invokeMethod<bool>('shareImage', {
                'path': file.path,
                'text': t('souvenirShareText')
                    .replaceAll('{name}', widget.otherName),
                'phone': '',
              }) ??
              false;
        }
      }
    } catch (_) {
      shared = false;
    }
    if (!mounted) return;
    setState(() => _sharing = false);
    if (!shared) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('souvenirShareFailed'))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: AppSettings.instance.dark,
      builder: (context, dark, _) {
        return ValueListenableBuilder<String>(
          valueListenable: AppSettings.instance.language,
          builder: (context, lang, child) =>
              _buildPage(context, _Palette(dark)),
        );
      },
    );
  }

  Widget _buildPage(BuildContext context, _Palette p) {
    final t = AppSettings.instance.t;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kenSystemUiStyle(dark: p.dark, background: p.bg),
      child: Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        foregroundColor: p.fg,
        elevation: 0,
        title: Text(
          t('souvenirTitle'),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 28),
        children: [
          RepaintBoundary(
            key: _cardKey,
            child: _buildCard(p),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 52,
            child: KenPressScale(
              scale: 0.96,
              durationMs: 120,
              haptic: !(_loading || _sharing),
              child: ElevatedButton.icon(
              onPressed: _loading || _sharing ? null : _shareCard,
                style: ElevatedButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                disabledBackgroundColor: p.dark
                    ? const Color(0xFF23232A)
                    : const Color(0xFFE2E8F0),
                disabledForegroundColor: p.dark
                    ? const Color(0xFF8A8A93)
                    : const Color(0xFF94A3B8),
                minimumSize: const Size(0, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
                icon: const Icon(Icons.share_rounded, size: 20),
                label: Text(
                  t('souvenirShare'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 26),
          if (_loading)
            _SkeletonBlock(palette: p)
          else if (_gallery.isEmpty)
            _buildEmpty(p)
          else ...[
            if (_gallery.photos.isNotEmpty) ...[
              _sectionTitle(p, t('souvenirGallery')),
              const SizedBox(height: 12),
              _buildPhotoGrid(p),
              const SizedBox(height: 26),
            ],
            if (_gallery.voices.isNotEmpty) ...[
              _sectionTitle(p, t('souvenirVoiceList')),
              const SizedBox(height: 12),
              for (final voice in _gallery.voices)
                _VoiceRow(
                  key: ValueKey(voice.id),
                  voice: voice,
                  palette: p,
                  conversationId: widget.conversationId,
                  otherName: widget.otherName,
                  otherPhotoUrl: widget.otherPhotoUrl,
                ),
            ],
          ],
        ],
      ),
      ),
    );
  }

  Widget _sectionTitle(_Palette p, String text) {
    return Text(
      text,
      style: TextStyle(
        color: p.fg,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _buildEmpty(_Palette p) {
    final t = AppSettings.instance.t;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          const Text('🖼️', style: TextStyle(fontSize: 40)),
          const SizedBox(height: 12),
          Text(
            t('souvenirEmpty'),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: p.fg,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t('souvenirEmptyText'),
            textAlign: TextAlign.center,
            style: TextStyle(color: p.sub, fontSize: 13.5, height: 1.4),
          ),
        ],
      ),
    );
  }

  /// Kat la menm (se li RepaintBoundary a kaptire pou pataj la):
  /// foto + non, premye jou, streak/rekò, 3 total yo.
  Widget _buildCard(_Palette p) {
    final t = AppSettings.instance.t;
    final streak = _streak;
    final displayCount = streak?.displayCount ?? 0;
    final best = streak?.displayBest ?? 0;
    final memories = _memories;
    final first = memories?.firstMessageAt;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: p.dark ? 0.35 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          _Avatar(
            photoUrl: widget.otherPhotoUrl,
            name: widget.otherName,
            palette: p,
            size: 76,
          ),
          const SizedBox(height: 12),
          Text(
            widget.otherName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: p.fg,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          if (_loading)
            _SkeletonLine(palette: p, width: 170)
          else
            Text(
              first == null
                  ? t('souvenirNoMessageYet')
                  : t('souvenirSince')
                      .replaceAll('{date}', StreakLogic.formatDate(first))
                      .replaceAll(
                        '{days}',
                        '${StreakLogic.daysTogether(first, DateTime.now())}',
                      ),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.sub, fontSize: 13.5),
            ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (StreakLogic.badgeVisible(displayCount, inHeader: true))
                StreakBadge(count: displayCount)
              else
                const Text('🔥', style: TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  _loading
                      ? '…'
                      : t(displayCount <= 1
                              ? 'streakDayOne'
                              : 'streakDays')
                          .replaceAll('{count}', '$displayCount'),
                  style: TextStyle(
                    color: p.fg,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (!_loading && best > 0) ...[
            const SizedBox(height: 6),
            Text(
              t('streakBest').replaceAll('{count}', '$best'),
              style: TextStyle(color: p.sub, fontSize: 13),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              _Stat(
                palette: p,
                icon: Icons.chat_bubble_rounded,
                value: _loading
                    ? null
                    : StreakLogic.formatCount(memories?.totalMessages ?? 0),
                label: t('souvenirMessages'),
              ),
              _Stat(
                palette: p,
                icon: Icons.mic_rounded,
                value: _loading
                    ? null
                    : StreakLogic.formatCount(memories?.totalVoice ?? 0),
                label: t('souvenirVoices'),
              ),
              _Stat(
                palette: p,
                icon: Icons.photo_camera_rounded,
                value: _loading
                    ? null
                    : StreakLogic.formatCount(memories?.totalPhotos ?? 0),
                label: t('souvenirPhotos'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Text(
            'Ken Messenger',
            style: TextStyle(
              color: _blue,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoGrid(_Palette p) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _gallery.photos.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
      ),
      itemBuilder: (context, index) {
        final photo = _gallery.photos[index];
        return GestureDetector(
          onTap: () => _openPhoto(photo),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: CachedNetImage(
              url: photo.mediaUrl,
              fit: BoxFit.cover,
              cacheWidth: 360,
              placeholder: ColoredBox(color: p.chip),
              errorWidget: ColoredBox(
                color: p.chip,
                child: Icon(Icons.image_not_supported_rounded, color: p.sub),
              ),
            ),
          ),
        );
      },
    );
  }

  void _openPhoto(SouvenirMedia photo) {
    final p = _Palette(AppSettings.instance.dark.value);
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: CachedNetImage(
                url: photo.mediaUrl,
                fit: BoxFit.contain,
                cacheWidth: 1080,
                placeholder: SizedBox(
                  height: 240,
                  child: ColoredBox(color: p.chip),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              StreakLogic.formatDate(photo.createdAt),
              style: const TextStyle(color: Colors.white, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.photoUrl,
    required this.name,
    required this.palette,
    required this.size,
  });

  final String? photoUrl;
  final String name;
  final _Palette palette;
  final double size;

  @override
  Widget build(BuildContext context) =>
      KenAvatar(radius: size / 2, photoUrl: photoUrl, dark: palette.dark);
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.palette,
    required this.icon,
    required this.value,
    required this.label,
  });

  final _Palette palette;
  final IconData icon;

  /// Null pandan chajman an: skeleton nan plas chif la.
  final String? value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
        decoration: BoxDecoration(
          color: palette.chip,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: KenDesign.accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: KenDesign.accent),
            ),
            const SizedBox(height: 6),
            if (value == null)
              _SkeletonLine(palette: palette, width: 36)
            else
              Text(
                value!,
                style: TextStyle(
                  color: palette.fg,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: palette.sub, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Yon liy vokal: bouton jwe/pòz (VoicePlayerService global la,
/// menm ak bul chat yo), dire, dat.
class _VoiceRow extends StatelessWidget {
  const _VoiceRow({
    super.key,
    required this.voice,
    required this.palette,
    required this.conversationId,
    required this.otherName,
    required this.otherPhotoUrl,
  });

  final SouvenirMedia voice;
  final _Palette palette;
  final String conversationId;
  final String otherName;
  final String? otherPhotoUrl;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 14, 8),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          ValueListenableBuilder<VoicePlaybackState>(
            valueListenable: VoicePlayerService.instance.state,
            builder: (context, state, _) {
              final playing = state.messageId == voice.id && state.playing;
              return IconButton(
                onPressed: () => unawaited(
                  VoicePlayerService.instance.toggle(
                    messageId: voice.id,
                    url: voice.mediaUrl,
                    localPath: null,
                    durationMs: voice.durationMs,
                    conversationId: conversationId,
                    label: otherName,
                    photoUrl: otherPhotoUrl,
                  ),
                ),
                icon: Icon(
                  playing ? Icons.pause_circle_filled : Icons.play_circle_fill,
                  color: _blue,
                  size: 34,
                ),
              );
            },
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '🎙️ ${StreakLogic.formatDurationMs(voice.durationMs)}',
                  style: TextStyle(
                    color: p.fg,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  StreakLogic.formatDate(voice.createdAt),
                  style: TextStyle(color: p.sub, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Ti liy skeleton (san spinner) pandan done yo ap chaje.
class _SkeletonLine extends StatefulWidget {
  const _SkeletonLine({required this.palette, required this.width});
  final _Palette palette;
  final double width;

  @override
  State<_SkeletonLine> createState() => _SkeletonLineState();
}

class _SkeletonLineState extends State<_SkeletonLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 1).animate(
        CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
      ),
      child: Container(
        width: widget.width,
        height: 13,
        decoration: BoxDecoration(
          color: widget.palette.chip,
          borderRadius: BorderRadius.circular(7),
        ),
      ),
    );
  }
}

/// Skeleton galri a: griy fòm gri pandan foto/vokal yo ap chaje.
class _SkeletonBlock extends StatelessWidget {
  const _SkeletonBlock({required this.palette});
  final _Palette palette;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SkeletonLine(palette: palette, width: 130),
        const SizedBox(height: 14),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: 6,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 6,
            crossAxisSpacing: 6,
          ),
          itemBuilder: (context, _) => DecoratedBox(
            decoration: BoxDecoration(
              color: palette.chip,
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
      ],
    );
  }
}


/// Overlay selebrasyon 3 jou konsekitif: gwo flanm ki agrandi
/// dousman ak glow, tèks klè, fade-out apre ~2 segonn.
/// IgnorePointer bò chat_page: li pa bloke manyen moun nan.
class Streak3Celebration extends StatefulWidget {
  const Streak3Celebration({super.key});

  @override
  State<Streak3Celebration> createState() => _Streak3CelebrationState();
}

class _Streak3CelebrationState extends State<Streak3Celebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        final scale = 0.6 + 0.4 * Curves.easeOutBack.transform(
            (t / 0.35).clamp(0.0, 1.0));
        final opacity = t < 0.15
            ? t / 0.15
            : (t > 0.8 ? (1 - t) / 0.2 : 1.0);
        return Center(
          child: Opacity(
            opacity: opacity.clamp(0.0, 1.0),
            child: Transform.scale(
              scale: scale,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.72),
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.orange.withValues(alpha: 0.55),
                      blurRadius: 42,
                      spreadRadius: 6,
                    ),
                  ],
                ),
                child: const Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('🔥', style: TextStyle(fontSize: 84)),
                    SizedBox(height: 10),
                    Text(
                      '3 jours consécutifs !',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
