import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'offline_media_cache.dart';
import 'r2_media_service.dart';
import 'vag4_service.dart';

/// Eta lekti vokal la: ki mesaj, èske l ap jwe, pwogrè 0..1.
class VoicePlaybackState {
  const VoicePlaybackState({
    this.messageId,
    this.playing = false,
    this.loading = false,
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
  final bool loading;
  final double progress;

  /// Pwen 1: bul voice anlè a konnen ki diskisyon, ki moun, foto a.
  final String? conversationId;
  final String label;
  final String? photoUrl;
  final int durationMs;
  final String? url;
  final String? localPath;

  VoicePlaybackState copyWith(
          {bool? playing, double? progress, bool? loading}) =>
      VoicePlaybackState(
        messageId: messageId,
        playing: playing ?? this.playing,
        loading: loading ?? this.loading,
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
  String? lastError;
  List<
      ({
        String id,
        String? url,
        String? localPath,
        int durationMs,
        String? conversationId,
        String label,
        String? photoUrl
      })> _queue = const [];
  void setQueue(
          List<
                  ({
                    String id,
                    String? url,
                    String? localPath,
                    int durationMs,
                    String? conversationId,
                    String label,
                    String? photoUrl
                  })>
              q) =>
      _queue = q;
  String get _uid {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Kach offline la mare ak kont lan (user_id + message_id);
  /// ansyen voice_cache la rete kòm rezèv lekti sèlman.
  Future<File> _cacheFile(String id) async {
    final uid = _uid;
    if (uid.isNotEmpty) {
      return OfflineMediaCache.instance
          .fileFor(uid, 'voice', id, extension: 'm4a');
    }
    final dir = await getApplicationDocumentsDirectory();
    final d = Directory('${dir.path}/voice_cache');
    await d.create(recursive: true);
    return File('${d.path}/$id.m4a');
  }

  Future<File?> _cachedVoice(String id) async {
    final uid = _uid;
    if (uid.isNotEmpty) {
      final hit = await OfflineMediaCache.instance
          .cachedFile(uid, 'voice', id, extension: 'm4a');
      if (hit != null) return hit;
    }
    final legacy = await _cacheFile(id);
    if (await legacy.exists() && await legacy.length() > 0) return legacy;
    return null;
  }

  Future<String?> _resolveRetry(String? url) async {
    var r = await R2MediaService.instance.resolve(url);
    if (r == null || r.isEmpty) {
      r = await R2MediaService.instance.resolve(url, forceRefresh: true);
    }
    return r;
  }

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
      final doneId = state.value.messageId;
      _startedId = null;
      _pendingSeek = null;
      state.value = const VoicePlaybackState();
      final idx = _queue.indexWhere((e) => e.id == doneId);
      if (idx >= 0 && idx + 1 < _queue.length) {
        final n = _queue[idx + 1];
        unawaited(toggle(
            messageId: n.id,
            url: n.url,
            localPath: n.localPath,
            durationMs: n.durationMs,
            conversationId: n.conversationId,
            label: n.label,
            photoUrl: n.photoUrl));
      }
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
      lastError = null;
      state.value = VoicePlaybackState(
          messageId: messageId,
          playing: false,
          loading: true,
          progress: isThis ? current.progress : 0,
          conversationId: conversationId ?? current.conversationId,
          label: label.isNotEmpty ? label : current.label,
          photoUrl: photoUrl ?? current.photoUrl,
          durationMs: durationMs,
          url: url,
          localPath: localPath);
      if (isThis && _startedId == messageId) {
        await _ensurePlayer.resume();
      } else {
        _startedId = messageId;
        String? playPath = localPath;
        String? resolvedUrl;
        final cache = await _cacheFile(messageId);
        // Fichye lokal la anvan rezo a: si l egziste, okenn
        // refresh URL siyé pa fèt, okenn snackbar erè offline.
        if (playPath == null || playPath.isEmpty) {
          final hit = await _cachedVoice(messageId);
          if (hit != null) playPath = hit.path;
        }
        if (playPath == null || playPath.isEmpty) {
          resolvedUrl = url != null ? await _resolveRetry(url) : null;
          if (url != null && (resolvedUrl == null || resolvedUrl.isEmpty)) {
            lastError = 'Connexion requise pour écouter ce vocal.';
            state.value = state.value.copyWith(loading: false);
            return false;
          }
          // Telechaje an cache pou offline pwochen fwa (san bloke lekti a).
          if (resolvedUrl != null) {
            unawaited(() async {
              try {
                final req = await HttpClient().getUrl(Uri.parse(resolvedUrl!));
                final res = await req.close();
                if (res.statusCode == 200) await res.pipe(cache.openWrite());
              } catch (_) {}
            }());
          }
        }
        await _ensurePlayer.play(
          playPath != null && playPath.isNotEmpty
              ? DeviceFileSource(playPath)
              : UrlSource(resolvedUrl!),
        );
      }
      await VoiceSpeedService.instance.applyTo(_ensurePlayer);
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
        loading: false,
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
      lastError = 'Connexion requise pour écouter ce vocal.';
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
  Future<void> applySpeed() async {
    if (_player != null) await VoiceSpeedService.instance.applyTo(_player!);
  }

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
