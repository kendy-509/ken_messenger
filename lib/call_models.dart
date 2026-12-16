import 'dart:convert';

/// Modèles, états et utilitaires purs pour les appels vocaux et vidéo
/// Ken Messenger. Sans dépendance native, 100 % testable unitairement.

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
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

class CallLogic {
  CallLogic._();

  static const Duration ringTimeout = Duration(seconds: 45);
  static const Duration iceRestartDelay = Duration(seconds: 7);
  static const Duration connectingTimeout = Duration(seconds: 25);
  static const Duration reconnectGrace = Duration(seconds: 8);

  static const List<Map<String, dynamic>> defaultStunServers = [
    {'urls': 'stun:stun.l.google.com:19302'},
    {'urls': 'stun:stun1.l.google.com:19302'},
    {'urls': 'stun:stun2.l.google.com:19302'},
    {'urls': 'stun:stun3.l.google.com:19302'},
    {'urls': 'stun:stun.cloudflare.com:3478'},
  ];

  static Map<String, dynamic> buildRtcConfiguration({
    List<Map<String, dynamic>> extraIceServers = const [],
  }) {
    return {
      'iceServers': [
        ...defaultStunServers,
        ...extraIceServers,
      ],
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
      'iceCandidatePoolSize': 4,
    };
  }

  /// Extrait la liste de serveurs ICE (TURN/STUN) retournée par une Edge Function
  /// Supabase, que la réponse soit déjà un Map, une List ou une chaîne JSON.
  static List<Map<String, dynamic>> parseIceServersPayload(dynamic raw) {
    dynamic data = raw;
    if (data is String) {
      final trimmed = data.trim();
      if (trimmed.isEmpty) return const [];
      try {
        data = jsonDecode(trimmed);
      } catch (_) {
        return const [];
      }
    }
    dynamic listCandidate;
    if (data is List) {
      listCandidate = data;
    } else {
      final map = asStringMap(data);
      listCandidate = map?['iceServers'];
    }
    if (listCandidate is! List) return const [];
    final parsed = <Map<String, dynamic>>[];
    for (final item in listCandidate) {
      final entry = asStringMap(item);
      if (entry != null &&
          (entry.containsKey('urls') || entry.containsKey('url'))) {
        parsed.add(entry);
      }
    }
    return parsed;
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

  static int? parseInt(dynamic raw) {
    if (raw is int) return raw;
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw.trim());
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

  static bool isStaleRing(
    DateTime createdAt, {
    DateTime? now,
    Duration maxAge = const Duration(seconds: 50),
  }) {
    final reference = now ?? DateTime.now().toUtc();
    return reference.difference(createdAt.toUtc()) > maxAge;
  }

  static Map<String, dynamic> buildIceRow({
    required String callId,
    required String senderId,
    required String candidate,
    String? sdpMid,
    int? sdpMLineIndex,
  }) {
    return {
      'call_id': callId,
      'sender_id': senderId,
      'candidate': candidate,
      'sdp_mid': sdpMid,
      'sdp_mline_index': sdpMLineIndex,
    };
  }
}
