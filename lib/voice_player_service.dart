import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

/// Eta lekti vokal la: ki mesaj, èske l ap jwe, pwogrè 0..1.
class VoicePlaybackState {
  const VoicePlaybackState({
    this.messageId,
    this.playing = false,
    this.progress = 0,
  });

  final String? messageId;
  final bool playing;
  final double progress;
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
      state.value = VoicePlaybackState(
        messageId: current.messageId,
        playing: current.playing,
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
  }) async {
    if (url == null && localPath == null) return false;
    final current = state.value;
    final isThis = current.messageId == messageId;
    try {
      if (isThis && current.playing) {
        await _ensurePlayer.pause();
        state.value = VoicePlaybackState(
          messageId: messageId,
          playing: false,
          progress: current.progress,
        );
        return true;
      }
      _durationMs = durationMs;
      if (isThis && _startedId == messageId) {
        await _ensurePlayer.resume();
      } else {
        _startedId = messageId;
        await _ensurePlayer.play(
          url != null ? UrlSource(url) : DeviceFileSource(localPath!),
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
      );
      return true;
    } catch (_) {
      if (_startedId == messageId) _startedId = null;
      state.value = VoicePlaybackState(
        messageId: messageId,
        playing: false,
        progress: isThis ? current.progress : 0,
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
    state.value = VoicePlaybackState(
      messageId: messageId,
      playing: isThis && current.playing,
      progress: f,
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
}
