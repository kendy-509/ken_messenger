import 'dart:convert';

/// Modèles, états et utilitaires purs pour les appels vocaux et vidéo
/// Ken Messenger (LiveKit). Sans dépendance native, 100 % testable unitairement.

enum CallType { audio, video }

enum CallPhase {
  idle,
  preparing,
  calling,
  ringingOutgoing,
  ringingIncoming,
  connecting,
  connected,
  ended,
}

/// Source d'une piste média, miroir pur de `lk.TrackSource` :
/// la séparation caméra / écran se teste sans LiveKit natif.
enum CallTrackSource {
  camera,
  microphone,
  screenShareVideo,
  screenShareAudio,
  unknown,
}

/// Résultat pur de la séparation des pistes vidéo d'un participant :
/// la caméra et l'écran partagé ne se mélangent jamais.
class CallVideoTrackSelection<T> {
  const CallVideoTrackSelection({this.camera, this.screen});

  final T? camera;
  final T? screen;
}

/// Konfigirasyon son apèl la (pwen 5): vwa klè, ti band.
/// AEC/NS/AGC nan kaptasyon an; Opus speech 32 kbps max
/// (ranje 24-32) ak DTX + RED nan piblikasyon an, si SDK a
/// sipòte yo (livekit_client 2.15: wi, toude). Adaptive
/// stream + dynacast rete aktive pou videyo a.
class CallAudioConfig {
  CallAudioConfig._();

  static const bool echoCancellation = true;
  static const bool noiseSuppression = true;
  static const bool autoGainControl = true;

  /// Bitrate max Opus pou vwa a (speech 24-32 kbps).
  static const int speechBitrate = 32000;
  static const bool dtx = true;
  static const bool red = true;

  static const bool adaptiveStream = true;
  static const bool dynacast = true;
}

enum CallEndReason {
  none,
  hangup,
  declined,
  busy,
  missed,
  noAnswer,
  connectionLost,
  permissionDenied,
  failed,
}

class CallPeerInfo {
  const CallPeerInfo({
    required this.id,
    required this.name,
    required this.phone,
    this.photoUrl,
  });

  final String id;
  final String name;
  final String phone;
  final String? photoUrl;
}

class LiveKitCredentials {
  const LiveKitCredentials({
    required this.url,
    required this.token,
    this.room,
  });

  final String url;
  final String token;
  final String? room;
}

class CallStateSnapshot {
  const CallStateSnapshot({
    this.callId,
    required this.phase,
    this.endReason = CallEndReason.none,
    this.callType = CallType.audio,
    this.isIncoming = false,
    this.peer,
    this.duration = Duration.zero,
    this.micMuted = false,
    this.speakerOn = false,
    this.cameraOff = false,
    this.frontCamera = true,
    this.hasRemoteVideo = false,
    this.localScreenSharing = false,
    this.remoteScreenSharing = false,
    this.errorMessage,
  });

  const CallStateSnapshot.idle()
      : callId = null,
        phase = CallPhase.idle,
        endReason = CallEndReason.none,
        callType = CallType.audio,
        isIncoming = false,
        peer = null,
        duration = Duration.zero,
        micMuted = false,
        speakerOn = false,
        cameraOff = false,
        frontCamera = true,
        hasRemoteVideo = false,
        localScreenSharing = false,
        remoteScreenSharing = false,
        errorMessage = null;

  final String? callId;
  final CallPhase phase;
  final CallEndReason endReason;
  final CallType callType;
  final bool isIncoming;
  final CallPeerInfo? peer;
  final Duration duration;
  final bool micMuted;
  final bool speakerOn;
  final bool cameraOff;
  final bool frontCamera;
  final bool hasRemoteVideo;

  /// Partage d'écran local actif (piste `screenShareVideo` publiée).
  final bool localScreenSharing;

  /// Le correspondant partage son écran (piste distante reçue).
  final bool remoteScreenSharing;
  final String? errorMessage;

  bool get isActive => phase != CallPhase.idle && phase != CallPhase.ended;

  CallStateSnapshot copyWith({
    String? callId,
    CallPhase? phase,
    CallEndReason? endReason,
    CallType? callType,
    bool? isIncoming,
    CallPeerInfo? peer,
    Duration? duration,
    bool? micMuted,
    bool? speakerOn,
    bool? cameraOff,
    bool? frontCamera,
    bool? hasRemoteVideo,
    bool? localScreenSharing,
    bool? remoteScreenSharing,
    String? errorMessage,
  }) {
    return CallStateSnapshot(
      callId: callId ?? this.callId,
      phase: phase ?? this.phase,
      endReason: endReason ?? this.endReason,
      callType: callType ?? this.callType,
      isIncoming: isIncoming ?? this.isIncoming,
      peer: peer ?? this.peer,
      duration: duration ?? this.duration,
      micMuted: micMuted ?? this.micMuted,
      speakerOn: speakerOn ?? this.speakerOn,
      cameraOff: cameraOff ?? this.cameraOff,
      frontCamera: frontCamera ?? this.frontCamera,
      hasRemoteVideo: hasRemoteVideo ?? this.hasRemoteVideo,
      localScreenSharing: localScreenSharing ?? this.localScreenSharing,
      remoteScreenSharing: remoteScreenSharing ?? this.remoteScreenSharing,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class CallLogic {
  CallLogic._();

  static const Duration ringTimeout = Duration(seconds: 45);
  static const Duration connectingTimeout = Duration(seconds: 25);
  static const Duration reconnectGrace = Duration(seconds: 15);

  /// Nom de room LiveKit unique par appel : directement l'id de la ligne `calls`.
  static String liveKitRoomName(String callId) => callId.trim();

  /// Normalise l'URL LiveKit en WebSocket (`wss://` ou `ws://`).
  static String normalizeLiveKitUrl(String raw) {
    var value = raw.trim();
    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    if (value.isEmpty) return '';
    if (value.startsWith('https://')) {
      return 'wss://${value.substring('https://'.length)}';
    }
    if (value.startsWith('http://')) {
      return 'ws://${value.substring('http://'.length)}';
    }
    if (value.startsWith('wss://') || value.startsWith('ws://')) {
      return value;
    }
    return 'wss://$value';
  }

  /// Extrait `{url, token, room}` depuis la réponse de l'Edge Function `livekit-token`.
  static LiveKitCredentials? parseLiveKitTokenResponse(dynamic raw) {
    dynamic data = raw;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return null;
      try {
        data = jsonDecode(trimmed);
      } catch (_) {
        return null;
      }
    }
    final map = asStringMap(data);
    if (map == null) return null;

    final rawUrl = map['url']?.toString() ?? '';
    final url = normalizeLiveKitUrl(rawUrl);
    final token = (map['token']?.toString() ?? '').trim();
    if (url.isEmpty || token.isEmpty) return null;

    final room = map['room']?.toString().trim();
    return LiveKitCredentials(
      url: url,
      token: token,
      room: (room == null || room.isEmpty) ? null : room,
    );
  }

  /// Un appel n'est honnêtement connecté (et son chrono ne démarre)
  /// que lorsque la room est connectée ET que le correspondant est présent.
  static bool isLiveKitCallConnected({
    required bool roomConnected,
    required bool hasRemoteParticipant,
  }) {
    return roomConnected && hasRemoteParticipant;
  }

  /// Convertit de façon sûre un JSONB Realtime (`Map<dynamic, dynamic>`)
  /// vers `Map<String, dynamic>` sans lever de TypeError.
  static Map<String, dynamic>? asStringMap(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((k, v) => MapEntry(k.toString(), v));
    }
    return null;
  }

  static String formatDuration(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
    }
    return '$mm:$ss';
  }

  static bool isSelfCall(String? myUserId, String? targetUserId) {
    if (myUserId == null || targetUserId == null) return false;
    final a = myUserId.trim();
    final b = targetUserId.trim();
    return a.isNotEmpty && a == b;
  }

  static bool isTerminalStatus(String? status) {
    return status == 'declined' ||
        status == 'busy' ||
        status == 'missed' ||
        status == 'ended' ||
        status == 'failed';
  }

  static CallEndReason endReasonFromStatus(
    String? status, {
    required bool wasConnected,
    required bool isIncoming,
  }) {
    switch (status) {
      case 'declined':
        return CallEndReason.declined;
      case 'busy':
        return CallEndReason.busy;
      case 'missed':
        return isIncoming ? CallEndReason.missed : CallEndReason.noAnswer;
      case 'failed':
        return CallEndReason.connectionLost;
      case 'ended':
        return wasConnected ? CallEndReason.hangup : CallEndReason.missed;
      default:
        return CallEndReason.failed;
    }
  }

  /// Sépare les pistes vidéo d'un participant en caméra et écran
  /// partagé, selon la source de chaque publication. Une piste
  /// muette ou non souscrite ne compte pas ; la première piste
  /// valable de chaque source gagne. L'écran ne remplace jamais
  /// la caméra (et inversement) : `hasRemoteVideo`, le PiP caméra
  /// et `switchCamera` restent basés sur la caméra seule.
  static CallVideoTrackSelection<T> selectVideoTracks<T>(
    Iterable<({CallTrackSource source, bool muted, bool subscribed, T track})>
        publications,
  ) {
    T? camera;
    T? screen;
    for (final pub in publications) {
      if (pub.muted || !pub.subscribed) continue;
      switch (pub.source) {
        case CallTrackSource.camera:
          camera ??= pub.track;
        case CallTrackSource.screenShareVideo:
          screen ??= pub.track;
        case CallTrackSource.microphone:
        case CallTrackSource.screenShareAudio:
        case CallTrackSource.unknown:
          break;
      }
      if (camera != null && screen != null) break;
    }
    return CallVideoTrackSelection<T>(camera: camera, screen: screen);
  }

  /// Vrai quand l'utilisateur a annulé la demande Android de
  /// capture d'écran (MediaProjection refusée) : ce n'est pas une
  /// erreur à afficher, on revient simplement à l'appel normal.
  /// flutter_webrtc remonte ce refus en texte
  /// (« User didn't give permission to capture the screen. »,
  /// code `screenRequestPermissions`, ou `NotAllowedError`).
  static bool isScreenShareCancelledError(Object? error) {
    if (error == null) return false;
    final text = error.toString().toLowerCase();
    return text.contains("didn't give permission") ||
        text.contains('screenrequestpermissions') ||
        text.contains('notallowederror') ||
        text.contains('user cancelled') ||
        text.contains('user canceled');
  }

  static bool isStaleRing(
    DateTime createdAt, {
    DateTime? now,
    Duration maxAge = const Duration(seconds: 50),
  }) {
    final reference = now ?? DateTime.now().toUtc();
    return reference.difference(createdAt.toUtc()) > maxAge;
  }
}
