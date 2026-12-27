import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'voice_player_service.dart';

const _blue = Color(0xFF2F7CF6);

/// Pwen 1 Kendy: ti bul voice anlè tout paj yo lè moun lan kite
/// konvèsasyon an (ale Akèy oswa lòt diskisyon). Animasyon ba
/// voice la pandan l ap jwe, jwe/pòz, pwogrè, epi ti X anba
/// bul la pou fèmen l nèt. Anndan diskisyon voice la menm,
/// bul la kache (bul mesaj la deja la).
class VoiceBubbleOverlay extends StatelessWidget {
  const VoiceBubbleOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    final service = VoicePlayerService.instance;
    return ValueListenableBuilder<VoicePlaybackState>(
      valueListenable: service.state,
      builder: (context, playback, _) {
        return ValueListenableBuilder<String?>(
          valueListenable: service.openConversationId,
          builder: (context, openConv, _) {
            final visible = playback.messageId != null &&
                playback.conversationId != openConv;
            return IgnorePointer(
              ignoring: !visible,
              child: AnimatedSlide(
                offset: visible ? Offset.zero : const Offset(0, -1.4),
                duration: const Duration(milliseconds: 380),
                curve: Curves.easeOutCubic,
                child: AnimatedOpacity(
                  opacity: visible ? 1 : 0,
                  duration: const Duration(milliseconds: 280),
                  child: SafeArea(
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _VoicePill(playback: playback),
                            const SizedBox(height: 6),
                            Semantics(
                              button: true,
                              label: AppSettings.instance.t('closeVoice'),
                              child: Material(
                                color: const Color(0xFF111114),
                                shape: const CircleBorder(),
                                elevation: 6,
                                child: InkWell(
                                  key: const ValueKey('voice-bubble-close'),
                                  customBorder: const CircleBorder(),
                                  onTap: service.stop,
                                  child: const SizedBox(
                                    width: 30,
                                    height: 30,
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 17,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _VoicePill extends StatelessWidget {
  const _VoicePill({required this.playback});
  final VoicePlaybackState playback;

  @override
  Widget build(BuildContext context) {
    final service = VoicePlayerService.instance;
    final total = (playback.durationMs / 1000).round();
    final elapsed = (playback.durationMs * playback.progress / 1000).floor();
    String fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    return Container(
      key: const ValueKey('voice-bubble-overlay'),
      constraints: const BoxConstraints(maxWidth: 330),
      padding: const EdgeInsets.fromLTRB(8, 8, 16, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF111114),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: AppSettings.instance
                .t(playback.playing ? 'pauseListen' : 'listen'),
            child: GestureDetector(
              onTap: service.toggleCurrent,
              child: Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: _blue,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  playback.playing
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          if (playback.photoUrl != null && playback.photoUrl!.isNotEmpty) ...[
            ClipOval(
              child: CachedNetImage(
                url: playback.photoUrl!,
                width: 34,
                height: 34,
                fit: BoxFit.cover,
                permanent: true,
              ),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (playback.label.isNotEmpty)
                  Text(
                    playback.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 3),
                _AnimatedBars(
                  playing: playback.playing,
                  progress: playback.progress,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '${fmt(elapsed)} / ${fmt(total)}',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.75),
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Ba voice yo danse pandan lekti a; sa ki pase yo ble.
class _AnimatedBars extends StatefulWidget {
  const _AnimatedBars({required this.playing, required this.progress});
  final bool playing;
  final double progress;

  @override
  State<_AnimatedBars> createState() => _AnimatedBarsState();
}

class _AnimatedBarsState extends State<_AnimatedBars>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.playing) _anim.repeat();
  }

  @override
  void didUpdateWidget(_AnimatedBars old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_anim.isAnimating) {
      _anim.repeat();
    } else if (!widget.playing && _anim.isAnimating) {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const count = 18;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++) ...[
            Container(
              width: 3,
              height: 6 +
                  12 *
                      (0.35 +
                          0.65 *
                              (0.5 +
                                  0.5 *
                                      math.sin(
                                        _anim.value * math.pi * 2 + i * 0.9,
                                      ))),
              decoration: BoxDecoration(
                color: i / count <= widget.progress
                    ? _blue
                    : Colors.white.withValues(alpha: 0.32),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            if (i < count - 1) const SizedBox(width: 2.5),
          ],
        ],
      ),
    );
  }
}
