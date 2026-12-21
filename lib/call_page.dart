import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart' as lk;

import 'app_settings.dart';
import 'call_models.dart';
import 'call_service.dart';
import 'cached_image.dart';
import 'contacts_page.dart';

/// Écran unique pour appel entrant, appel sortant et appel vocal/vidéo actif.
class CallPage extends StatelessWidget {
  const CallPage({super.key, required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final service = CallService.instance;
    return ValueListenableBuilder<CallStateSnapshot>(
      valueListenable: service.state,
      builder: (context, snap, _) {
        return ValueListenableBuilder<bool>(
          valueListenable: service.callMinimized,
          builder: (context, minimized, _) {
            final canPop = minimized ||
                snap.phase == CallPhase.idle ||
                snap.phase == CallPhase.ended;
            return PopScope(
              canPop: canPop,
              onPopInvokedWithResult: (didPop, _) {
                if (didPop) return;
                if (snap.phase == CallPhase.ringingIncoming) {
                  service.declineCall();
                } else {
                  // Pwen 2: soti = minimize an ti bul, pa koupe.
                  service.minimizeCall();
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (context.mounted) Navigator.of(context).pop();
                  });
                }
              },
              child: ValueListenableBuilder<int>(
                valueListenable: service.mediaVersion,
                builder: (context, _, __) => _CallScaffold(
                  dark: dark,
                  snap: snap,
                  service: service,
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Pwen 2 Kendy: ti bul apèl sispann anndan app la. Deplase ak
/// dwèt, kole bò ekran an lè lage, mute + rakroche, klike foto a
/// relouvri paj apèl plen an. Nwayo LiveKit la pa manyen: bul la
/// li menm eta CallService la epi li rele menm metòd yo.
class CallBubbleOverlay extends StatefulWidget {
  const CallBubbleOverlay({super.key});

  @override
  State<CallBubbleOverlay> createState() => _CallBubbleOverlayState();
}

class _CallBubbleOverlayState extends State<CallBubbleOverlay> {
  Offset? _offset;
  static const double _width = 76;
  static const double _height = 118;

  @override
  Widget build(BuildContext context) {
    final service = CallService.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: service.callMinimized,
      builder: (context, minimized, _) {
        if (!minimized) return const SizedBox.shrink();
        return ValueListenableBuilder<CallStateSnapshot>(
          valueListenable: service.state,
          builder: (context, snap, _) {
            if (!snap.isActive) return const SizedBox.shrink();
            final size = MediaQuery.of(context).size;
            final padding = MediaQuery.of(context).padding;
            final offset = _offset ??
                Offset(size.width - _width - 14,
                    size.height - _height - padding.bottom - 110);
            final peerName = snap.peer?.name ?? '';
            final peerPhoto = snap.peer?.photoUrl;
            return Positioned(
              left: offset.dx.clamp(8, size.width - _width - 8),
              top: offset.dy.clamp(padding.top + 8,
                  size.height - _height - padding.bottom - 8),
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _offset = Offset(
                      (offset.dx + details.delta.dx)
                          .clamp(8, size.width - _width - 8),
                      (offset.dy + details.delta.dy).clamp(
                          padding.top + 8,
                          size.height - _height - padding.bottom - 8),
                    );
                  });
                },
                onPanEnd: (_) {
                  // Kole bò ekran ki pi pre a.
                  final current = _offset ?? offset;
                  setState(() {
                    _offset = Offset(
                      current.dx + _width / 2 < size.width / 2
                          ? 8
                          : size.width - _width - 8,
                      current.dy,
                    );
                  });
                },
                child: Material(
                  color: Colors.transparent,
                  child: Container(
                    width: _width,
                    height: _height,
                    padding: const EdgeInsets.fromLTRB(6, 8, 6, 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141417),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.35),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: service.restoreCall,
                          child: ClipOval(
                            child: SizedBox(
                              width: 46,
                              height: 46,
                              child: peerPhoto != null && peerPhoto.isNotEmpty
                                  ? CachedNetImage(
                                      url: peerPhoto,
                                      width: 46,
                                      height: 46,
                                    )
                                  : Container(
                                      color: const Color(0xFF2F7CF6),
                                      alignment: Alignment.center,
                                      child: Text(
                                        peerName.isEmpty
                                            ? '?'
                                            : peerName.characters.first
                                                .toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          snap.phase == CallPhase.connected
                              ? CallLogic.formatDuration(snap.duration)
                              : '…',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _BubbleButton(
                              icon: snap.micMuted
                                  ? Icons.mic_off_rounded
                                  : Icons.mic_rounded,
                              color: snap.micMuted
                                  ? const Color(0xFFEF4444)
                                  : Colors.white,
                              onTap: service.toggleMic,
                            ),
                            _BubbleButton(
                              icon: Icons.call_end_rounded,
                              color: const Color(0xFFEF4444),
                              onTap: service.hangup,
                            ),
                          ],
                        ),
                      ],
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

class _BubbleButton extends StatelessWidget {
  const _BubbleButton({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.12),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

class _CallScaffold extends StatelessWidget {
  const _CallScaffold({
    required this.dark,
    required this.snap,
    required this.service,
  });

  final bool dark;
  final CallStateSnapshot snap;
  final CallService service;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final isVideo = snap.callType == CallType.video;
    final videoActive = isVideo && snap.phase != CallPhase.ringingIncoming;
    final bg = (dark || videoActive) ? const Color(0xFF0B0B0D) : Colors.white;
    final fg = (dark || videoActive) ? Colors.white : const Color(0xFF111114);
    final sub =
        (dark || videoActive) ? const Color(0xFFB2B2BC) : const Color(0xFF72727D);

    final peerName = snap.peer?.name ?? '';
    final peerPhone = snap.peer?.phone ?? '';
    final peerPhoto = snap.peer?.photoUrl;
    final statusText = _statusLabel(t, snap);

    final remoteTrack = service.remoteVideoTrack;
    final localTrack = service.localVideoTrack;
    final showRemoteVideo =
        videoActive && snap.hasRemoteVideo && remoteTrack != null;
    final showLocalPip =
        videoActive && !snap.cameraOff && localTrack != null;

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (showRemoteVideo)
            lk.VideoTrackRenderer(
              remoteTrack,
              fit: lk.VideoViewFit.cover,
              mirrorMode: lk.VideoViewMirrorMode.off,
            ),
          if (videoActive && !showRemoteVideo)
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF17171F),
                    Color(0xFF0B0B0D),
                  ],
                ),
              ),
            ),
          if (showRemoteVideo)
            IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: 0.58),
                      Colors.transparent,
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.76),
                    ],
                    stops: const [0.0, 0.25, 0.65, 1.0],
                  ),
                ),
              ),
            ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
              child: Column(
                children: [
                  if (showRemoteVideo)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                peerName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                statusText,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFFD4D4DC),
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (showLocalPip) _LocalVideoPip(track: localTrack, mirror: snap.frontCamera),
                      ],
                    )
                  else ...[
                    if (showLocalPip)
                      Align(
                        alignment: Alignment.topRight,
                        child: _LocalVideoPip(
                          track: localTrack,
                          mirror: snap.frontCamera,
                        ),
                      )
                    else
                      const SizedBox(height: 28),
                    const Spacer(),
                    PersonAvatar(
                      name: peerName,
                      radius: 64,
                      photoUrl: peerPhoto,
                    ),
                    const SizedBox(height: 22),
                    Text(
                      peerName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (peerPhone.isNotEmpty)
                      Text(
                        peerPhone,
                        style: TextStyle(fontSize: 16, color: sub),
                      ),
                    const SizedBox(height: 14),
                    Text(
                      statusText,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: snap.phase == CallPhase.connected
                            ? const Color(0xFF22C55E)
                            : snap.phase == CallPhase.ended
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF8B7CF0),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(flex: 2),
                  ],
                  if (showRemoteVideo) const Spacer(),
                  _ControlsArea(
                    dark: dark || videoActive,
                    snap: snap,
                    service: service,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _statusLabel(String Function(String) t, CallStateSnapshot s) {
    switch (s.phase) {
      case CallPhase.idle:
        return '';
      case CallPhase.preparing:
      case CallPhase.calling:
        return t('callCalling');
      case CallPhase.ringingOutgoing:
        return t('callRinging');
      case CallPhase.ringingIncoming:
        return s.callType == CallType.video
            ? t('incomingVideoCall')
            : t('incomingAudioCall');
      case CallPhase.connecting:
        return t('callConnecting');
      case CallPhase.connected:
        return CallLogic.formatDuration(s.duration);
      case CallPhase.ended:
        switch (s.endReason) {
          case CallEndReason.declined:
            return t('callDeclined');
          case CallEndReason.busy:
            return t('callBusy');
          case CallEndReason.noAnswer:
            return t('callNoAnswer');
          case CallEndReason.missed:
            return t('callMissed');
          case CallEndReason.connectionLost:
            return t('callConnectionLost');
          case CallEndReason.permissionDenied:
            return t('callPermissionDenied');
          case CallEndReason.hangup:
          case CallEndReason.failed:
          case CallEndReason.none:
            return t('callEnded');
        }
    }
  }
}

class _LocalVideoPip extends StatelessWidget {
  const _LocalVideoPip({
    required this.track,
    required this.mirror,
  });

  final lk.VideoTrack track;
  final bool mirror;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 108,
      height: 152,
      decoration: BoxDecoration(
        color: const Color(0xFF1C1C22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.22),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: lk.VideoTrackRenderer(
        track,
        fit: lk.VideoViewFit.cover,
        mirrorMode:
            mirror ? lk.VideoViewMirrorMode.mirror : lk.VideoViewMirrorMode.off,
      ),
    );
  }
}

class _ControlsArea extends StatelessWidget {
  const _ControlsArea({
    required this.dark,
    required this.snap,
    required this.service,
  });

  final bool dark;
  final CallStateSnapshot snap;
  final CallService service;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;

    if (snap.phase == CallPhase.ended || snap.phase == CallPhase.idle) {
      return const SizedBox(height: 88);
    }

    if (snap.phase == CallPhase.ringingIncoming) {
      final isVideo = snap.callType == CallType.video;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _ActionCircle(
            icon: Icons.call_end_rounded,
            label: t('decline'),
            background: const Color(0xFFEF4444),
            foreground: Colors.white,
            size: 70,
            labelColor: dark ? Colors.white : const Color(0xFF111114),
            onTap: () => service.declineCall(),
          ),
          _ActionCircle(
            icon: isVideo ? Icons.videocam_rounded : Icons.call_rounded,
            label: t('answer'),
            background: const Color(0xFF22C55E),
            foreground: Colors.white,
            size: 70,
            labelColor: dark ? Colors.white : const Color(0xFF111114),
            onTap: () => service.answerCall(context),
          ),
        ],
      );
    }

    final isVideo = snap.callType == CallType.video;
    final neutralBg = dark ? const Color(0xFF23232A) : const Color(0xFFEFEFF4);
    final neutralFg = dark ? Colors.white : const Color(0xFF111114);
    final activeBg = dark ? Colors.white : const Color(0xFF111114);
    final activeFg = dark ? const Color(0xFF111114) : Colors.white;
    final labelColor = dark ? Colors.white : const Color(0xFF111114);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 18,
          runSpacing: 14,
          children: [
            _ActionCircle(
              icon: snap.micMuted ? Icons.mic_off_rounded : Icons.mic_rounded,
              label: t('mute'),
              background: snap.micMuted ? activeBg : neutralBg,
              foreground: snap.micMuted ? activeFg : neutralFg,
              size: 58,
              labelColor: labelColor,
              onTap: service.toggleMic,
            ),
            _ActionCircle(
              icon: snap.speakerOn
                  ? Icons.volume_up_rounded
                  : Icons.hearing_rounded,
              label: t('speaker'),
              background: snap.speakerOn ? activeBg : neutralBg,
              foreground: snap.speakerOn ? activeFg : neutralFg,
              size: 58,
              labelColor: labelColor,
              onTap: service.toggleSpeaker,
            ),
            if (isVideo) ...[
              _ActionCircle(
                icon: snap.cameraOff
                    ? Icons.videocam_off_rounded
                    : Icons.videocam_rounded,
                label: t('camera'),
                background: snap.cameraOff ? activeBg : neutralBg,
                foreground: snap.cameraOff ? activeFg : neutralFg,
                size: 58,
                labelColor: labelColor,
                onTap: service.toggleCamera,
              ),
              _ActionCircle(
                icon: Icons.cameraswitch_rounded,
                label: t('flipCamera'),
                background: neutralBg,
                foreground: neutralFg,
                size: 58,
                labelColor: labelColor,
                onTap: service.switchCamera,
              ),
            ],
          ],
        ),
        const SizedBox(height: 22),
        _ActionCircle(
          icon: Icons.call_end_rounded,
          label: t('hangup'),
          background: const Color(0xFFEF4444),
          foreground: Colors.white,
          size: 68,
          labelColor: labelColor,
          onTap: service.hangup,
        ),
      ],
    );
  }
}

class _ActionCircle extends StatelessWidget {
  const _ActionCircle({
    required this.icon,
    required this.label,
    required this.background,
    required this.foreground,
    required this.size,
    required this.labelColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color background;
  final Color foreground;
  final double size;
  final Color labelColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: background,
          shape: const CircleBorder(),
          child: IconButton(
            onPressed: onTap,
            icon: Icon(icon, color: foreground, size: size * 0.42),
            constraints: BoxConstraints.tightFor(width: size, height: size),
            padding: EdgeInsets.zero,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: labelColor,
          ),
        ),
      ],
    );
  }
}
