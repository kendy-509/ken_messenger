import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'r2_media_service.dart';

/// Eta lekti vokal la: ki mesaj, èske l ap jwe, pwogrè 0..1.
class VoicePlaybackState {
  const VoicePlaybackState({
    this.messageId,
    this.playing = false,
    this.progress = 0,
    this.conversationId,
    this.label = '',
    this.photoUrl,
    this.durationMs = 0,
    this.url,
    this.localPath,
  });

  final String? messageId;
  final bool playing;
  final double progress;

  /// Pwen 1: bul voice anlè a konnen ki diskisyon, ki moun, foto a.
  final String? conversationId;
  final String label;
  final String? photoUrl;
  final int durationMs;
  final String? url;
  final String? localPath;

  VoicePlaybackState copyWith({bool? playing, double? progress}) =>
      VoicePlaybackState(
        messageId: messageId,
        playing: playing ?? this.playing,
        progress: progress ?? this.progress,
        conversationId: conversationId,
        label: label,
        photoUrl: photoUrl,
        durationMs: durationMs,
        url: url,
        localPath: localPath,
      );
}

/// Pwen 3 Kendy: yon sèl player vokal global. Li viv deyò lis
/// mesaj yo, kidonk defile, soti diskisyon an oswa ale Akèy pa
/// kanpe vwa a. Yon sèl vwa alafwa; seek/waveform rete jan yo ye a.
/// Mikwo/anrejistreman pa manyen: se lekti sèlman.
class VoicePlayerService {
  VoicePlayerService._();

  static final VoicePlayerService instance = VoicePlayerService._();

  final ValueNotifier<VoicePlaybackState> state =
      ValueNotifier<VoicePlaybackState>(const VoicePlaybackState());

  /// Diskisyon ki louvri kounya a: bul anlè a kache ladan l
  /// (bul mesaj la deja la), li paret depi moun lan soti.
  final ValueNotifier<String?> openConversationId =
      ValueNotifier<String?>(null);

  AudioPlayer? _player;
  String? _startedId;
  int _durationMs = 0;
  double? _pendingSeek;

  AudioPlayer get _ensurePlayer {
    final existing = _player;
    if (existing != null) return existing;
    final player = AudioPlayer();
    _player = player;
    player.onPositionChanged.listen((position) {
      final current = state.value;
      if (current.messageId == null || _durationMs <= 0) return;
      state.value = current.copyWith(
        progress:
            (position.inMilliseconds / _durationMs).clamp(0.0, 1.0).toDouble(),
      );
    });
    player.onPlayerComplete.listen((_) {
      _startedId = null;
      _pendingSeek = null;
      state.value = const VoicePlaybackState();
    });
    return player;
  }

  /// Jwe / pòz. Retounen false si lekti a echwe (bul la montre erè).
  Future<bool> toggle({
    required String messageId,
    required String? url,
    required String? localPath,
    required int durationMs,
    String? conversationId,
    String label = '',
    String? photoUrl,
  }) async {
    if (url == null && localPath == null) return false;
    final current = state.value;
    final isThis = current.messageId == messageId;
    try {
      if (isThis && current.playing) {
        await _ensurePlayer.pause();
        state.value = current.copyWith(playing: false);
        return true;
      }
      _durationMs = durationMs;
      if (isThis && _startedId == messageId) {
        await _ensurePlayer.resume();
      } else {
        _startedId = messageId;
        final resolvedUrl =
            url != null ? await R2MediaService.instance.resolve(url) : null;
        if (url != null && (resolvedUrl == null || resolvedUrl.isEmpty)) {
          return false;
        }
        await _ensurePlayer.play(
          resolvedUrl != null
              ? UrlSource(resolvedUrl)
              : DeviceFileSource(localPath!),
        );
      }
      final pendingSeek = _pendingSeek;
      if (pendingSeek != null && durationMs > 0) {
        _pendingSeek = null;
        await _ensurePlayer.seek(
          Duration(milliseconds: (durationMs * pendingSeek).round()),
        );
      }
      state.value = VoicePlaybackState(
        messageId: messageId,
        playing: true,
        progress: isThis ? current.progress : (pendingSeek ?? 0),
        conversationId: conversationId ?? current.conversationId,
        label: label.isNotEmpty ? label : current.label,
        photoUrl: photoUrl ?? current.photoUrl,
        durationMs: durationMs,
        url: url,
        localPath: localPath,
      );
      return true;
    } catch (_) {
      if (_startedId == messageId) _startedId = null;
      state.value = VoicePlaybackState(
        messageId: messageId,
        playing: false,
        progress: isThis ? current.progress : 0,
        conversationId: conversationId ?? current.conversationId,
        label: label.isNotEmpty ? label : current.label,
        photoUrl: photoUrl ?? current.photoUrl,
        durationMs: durationMs,
        url: url,
        localPath: localPath,
      );
      return false;
    }
  }

  /// Glise sou waveform la: pandan l ap jwe, an pòz, oswa anvan l
  /// kòmanse (seek la aplike lè l kòmanse jwe).
  void seek({
    required String messageId,
    required double fraction,
    required int durationMs,
  }) {
    if (durationMs <= 0) return;
    final f = fraction.clamp(0.0, 1.0).toDouble();
    final current = state.value;
    final isThis = current.messageId == messageId;
    state.value = isThis
        ? current.copyWith(progress: f)
        : VoicePlaybackState(
            messageId: messageId,
            playing: false,
            progress: f,
            durationMs: durationMs,
          );
    if (_startedId == messageId) {
      unawaited(
        _ensurePlayer
            .seek(Duration(milliseconds: (durationMs * f).round()))
            .catchError((_) {}),
      );
    } else {
      _pendingSeek = f;
    }
  }

  /// Pwen 1: X anba bul la femen voice la net.
  Future<void> stop() async {
    _startedId = null;
    _pendingSeek = null;
    try {
      await _player?.stop();
    } catch (_) {}
    state.value = const VoicePlaybackState();
  }

  /// Re-jwe / poz depi bul anlè a.
  Future<bool> toggleCurrent() async {
    final current = state.value;
    if (current.messageId == null) return false;
    return toggle(
      messageId: current.messageId!,
      url: current.url,
      localPath: current.localPath,
      durationMs: current.durationMs,
      conversationId: current.conversationId,
      label: current.label,
      photoUrl: current.photoUrl,
    );
  }
}
