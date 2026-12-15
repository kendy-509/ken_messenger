import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'call_models.dart';
import 'call_page.dart';
import 'call_tone_player.dart';

/// Service temps réel des appels vocaux et vidéo Ken Messenger.
/// Signalisation : Supabase Realtime + table `calls` / `call_ice_candidates`.
/// Média : WebRTC PeerConnection (Unified Plan, STUN public).
class CallService {
  CallService._();
  static final CallService instance = CallService._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  final ValueNotifier<CallStateSnapshot> state =
      ValueNotifier<CallStateSnapshot>(const CallStateSnapshot.idle());
  final ValueNotifier<int> mediaVersion = ValueNotifier<int>(0);

  final CallTonePlayer _tones = CallTonePlayer.instance;

  SupabaseClient get _client => Supabase.instance.client;

  RealtimeChannel? _incomingChannel;
  RealtimeChannel? _callUpdateChannel;
  RealtimeChannel? _iceChannel;
  String? _listeningUserId;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RTCVideoRenderer? _localRenderer;
  RTCVideoRenderer? _remoteRenderer;

  String? _activeCallId;
  Map<String, dynamic>? _activeCallRow;
  bool _busyStarting = false;
  bool _callPageOpen = false;
  bool _remoteDescriptionSet = false;
  int _sessionSeq = 0;
  DateTime? _connectedAt;

  Timer? _ringTimeoutTimer;
  Timer? _durationTimer;
  Timer? _disconnectGraceTimer;
  Timer? _autoCloseTimer;

  final List<RTCIceCandidate> _pendingLocalIce = [];
  final List<RTCIceCandidate> _pendingRemoteIce = [];
  final Set<int> _seenIceRowIds = {};
  final Set<String> _handledIncomingIds = {};

  RTCVideoRenderer? get localRenderer => _localRenderer;
  RTCVideoRenderer? get remoteRenderer => _remoteRenderer;

  static const Map<String, dynamic> _rtcConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
      {'urls': 'stun:stun1.l.google.com:19302'},
      {'urls': 'stun:stun2.l.google.com:19302'},
      {'urls': 'stun:stun.cloudflare.com:3478'},
    ],
    'sdpSemantics': 'unified-plan',
  };

  /// Démarre l'écoute des appels entrants pour l'utilisateur connecté.
  Future<void> startListening() async {
    User? user;
    try {
      user = AuthService.instance.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) return;
    if (_listeningUserId == user.id && _incomingChannel != null) return;

    await stopListening();
    _listeningUserId = user.id;

    final channel = _client.channel('km-incoming-calls-${user.id}');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'calls',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'callee_id',
        value: user.id,
      ),
      callback: (payload) {
        final row = Map<String, dynamic>.from(payload.newRecord);
        unawaited(_handleIncomingInsert(row));
      },
    );
    channel.subscribe();
    _incomingChannel = channel;

    // Vérifie s'il existe déjà un appel en train de sonner (ex. reprise app).
    unawaited(_checkPendingIncomingCalls(user.id));
  }

  Future<void> stopListening() async {
    _listeningUserId = null;
    final ch = _incomingChannel;
    _incomingChannel = null;
    if (ch != null) {
      try {
        await _client.removeChannel(ch);
      } catch (_) {}
    }
  }

  Future<void> _checkPendingIncomingCalls(String userId) async {
    try {
      final rows = await _client
          .from('calls')
          .select()
          .eq('callee_id', userId)
          .eq('status', 'ringing')
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isEmpty) return;
      final row = Map<String, dynamic>.from(rows.first);
      await _handleIncomingInsert(row);
    } catch (_) {}
  }

  Future<void> _handleIncomingInsert(Map<String, dynamic> row) async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final callId = row['id'] as String?;
    final status = row['status'] as String?;
    if (callId == null || status != 'ringing') return;
    if (_handledIncomingIds.contains(callId)) return;

    final createdRaw = row['created_at'] as String?;
    if (createdRaw != null) {
      final createdAt = DateTime.tryParse(createdRaw);
      if (createdAt != null && CallLogic.isStaleRing(createdAt)) {
        return;
      }
    }

    // Ligne déjà occupée : signaler immédiatement "busy" sans couper l'appel actif.
    if (_activeCallId != null || _busyStarting) {
      try {
        await _client.from('calls').update({
          'status': 'busy',
          'ended_at': DateTime.now().toUtc().toIso8601String(),
          'ended_by': user.id,
        }).eq('id', callId);
      } catch (_) {}
      return;
    }

    _handledIncomingIds.add(callId);
    final seq = ++_sessionSeq;
    _activeCallId = callId;
    _activeCallRow = row;
    _remoteDescriptionSet = false;
    _pendingLocalIce.clear();
    _pendingRemoteIce.clear();
    _seenIceRowIds.clear();

    final type =
        row['call_type'] == 'video' ? CallType.video : CallType.audio;
    final callerName = (row['caller_name'] as String?) ?? '';
    final callerPhone = (row['caller_phone'] as String?) ?? '';
    final peer = CallPeerInfo(
      id: (row['caller_id'] as String?) ?? '',
      name: callerName.isEmpty ? callerPhone : callerName,
      phone: callerPhone,
      photoUrl: row['caller_photo_url'] as String?,
    );

    state.value = CallStateSnapshot(
      callId: callId,
      phase: CallPhase.ringingIncoming,
      callType: type,
      isIncoming: true,
      peer: peer,
      speakerOn: type == CallType.video,
    );

    await _subscribeToCallUpdates(callId, seq);
    if (seq != _sessionSeq) return;

    unawaited(_tones.startRingtone());
    _startSafetyRingTimeout(seq);
    _openCallPage();
  }

  /// Lance un appel vocal ou vidéo vers un contact ou un numéro trouvé.
  Future<void> startCall({
    required BuildContext context,
    required CallType callType,
    required String phone,
    String? calleeId,
    String? displayName,
    String? photoUrl,
  }) async {
    if (_activeCallId != null || _busyStarting) return;
    final t = AppSettings.instance.t;
    final user = AuthService.instance.currentUser;
    if (user == null) return;

    _busyStarting = true;
    try {
      var targetId = calleeId;
      var targetName = displayName?.trim() ?? '';
      var targetPhone = phone.trim();
      var targetPhoto = photoUrl;

      if (targetId == null || targetId.isEmpty) {
        final profile = await AuthService.instance.findProfileByPhone(phone);
        if (!context.mounted) return;
        if (profile == null) {
          _showSnack(context, t('notFound'));
          return;
        }
        targetId = profile['id'] as String?;
        if (targetName.isEmpty) {
          targetName = (profile['display_name'] as String?) ?? '';
        }
        targetPhone = (profile['phone'] as String?) ?? targetPhone;
        targetPhoto ??= profile['photo_url'] as String?;
      }

      if (targetId == null || targetId.isEmpty) {
        if (context.mounted) _showSnack(context, t('notFound'));
        return;
      }

      if (CallLogic.isSelfCall(user.id, targetId)) {
        if (context.mounted) _showSnack(context, t('cannotCallSelf'));
        return;
      }

      final granted = await _ensurePermissions(
        context,
        requireVideo: callType == CallType.video,
      );
      if (!granted || !context.mounted) return;

      final seq = ++_sessionSeq;
      _remoteDescriptionSet = false;
      _pendingLocalIce.clear();
      _pendingRemoteIce.clear();
      _seenIceRowIds.clear();

      final peer = CallPeerInfo(
        id: targetId,
        name: targetName.isEmpty ? targetPhone : targetName,
        phone: targetPhone,
        photoUrl: targetPhoto,
      );

      state.value = CallStateSnapshot(
        phase: CallPhase.preparing,
        callType: callType,
        isIncoming: false,
        peer: peer,
        speakerOn: callType == CallType.video,
      );

      _openCallPage();

      // Vérifie côté serveur si le destinataire est déjà en appel.
      try {
        final busyResult = await _client.rpc(
          'is_user_busy',
          params: {'target_user_id': targetId},
        );
        if (seq != _sessionSeq) return;
        if (busyResult == true) {
          await _finishLocally(
            seq,
            reason: CallEndReason.busy,
            autoCloseDelay: const Duration(milliseconds: 1800),
          );
          return;
        }
      } catch (_) {
        // Si le RPC échoue ponctuellement, le téléphone cible renverra 'busy'.
      }

      state.value = state.value.copyWith(phase: CallPhase.calling);

      await _initMediaAndPeerConnection(
        seq: seq,
        isVideo: callType == CallType.video,
      );
      if (seq != _sessionSeq) return;

      final pc = _peerConnection;
      if (pc == null) {
        await _finishLocally(seq, reason: CallEndReason.failed);
        return;
      }

      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': callType == CallType.video,
      });
      await pc.setLocalDescription(offer);
      if (seq != _sessionSeq) return;

      final myProfile = await _loadMyProfile(user);
      if (seq != _sessionSeq) return;

      final inserted = await _client
          .from('calls')
          .insert({
            'caller_id': user.id,
            'callee_id': targetId,
            'caller_name': myProfile['display_name'] ?? '',
            'caller_phone': myProfile['phone'] ?? '',
            'caller_photo_url': myProfile['photo_url'],
            'callee_name': peer.name,
            'callee_phone': peer.phone,
            'callee_photo_url': peer.photoUrl,
            'call_type': callType == CallType.video ? 'video' : 'audio',
            'status': 'ringing',
            'offer': {'sdp': offer.sdp, 'type': offer.type},
          })
          .select()
          .single();

      if (seq != _sessionSeq) {
        final orphanId = inserted['id'] as String?;
        if (orphanId != null) {
          unawaited(_updateCallStatus(orphanId, 'missed', endedBy: user.id));
        }
        return;
      }

      final callId = inserted['id'] as String;
      _activeCallId = callId;
      _activeCallRow = Map<String, dynamic>.from(inserted);

      state.value = state.value.copyWith(
        callId: callId,
        phase: CallPhase.ringingOutgoing,
      );

      await _subscribeToCallUpdates(callId, seq);
      await _subscribeToIceCandidates(callId, user.id, seq);
      await _flushLocalIceCandidates(callId, user.id);

      if (seq != _sessionSeq) return;

      try {
        await Helper.setSpeakerphoneOn(callType == CallType.video);
      } catch (_) {}

      unawaited(_tones.startDialtone());
      _startOutgoingRingTimeout(seq, callId, user.id);
    } catch (_) {
      await _finishLocally(_sessionSeq, reason: CallEndReason.failed);
    } finally {
      _busyStarting = false;
    }
  }

  /// Répond à un appel entrant.
  Future<void> answerCall(BuildContext context) async {
    final callId = _activeCallId;
    final row = _activeCallRow;
    final user = AuthService.instance.currentUser;
    if (callId == null || row == null || user == null) return;
    if (state.value.phase != CallPhase.ringingIncoming) return;

    final seq = _sessionSeq;
    final isVideo = state.value.callType == CallType.video;

    // Coupe la sonnerie et la vibration dès que l'utilisateur répond.
    await _tones.stop();
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;

    if (!context.mounted) return;
    final granted = await _ensurePermissions(context, requireVideo: isVideo);
    if (!granted) {
      await declineCall(reason: CallEndReason.permissionDenied);
      return;
    }
    if (seq != _sessionSeq) return;

    state.value = state.value.copyWith(phase: CallPhase.connecting);

    try {
      await _initMediaAndPeerConnection(seq: seq, isVideo: isVideo);
      if (seq != _sessionSeq) return;

      final pc = _peerConnection;
      final offerMap = row['offer'] as Map<String, dynamic>?;
      if (pc == null || offerMap == null) {
        await _updateCallStatus(callId, 'failed', endedBy: user.id);
        await _finishLocally(seq, reason: CallEndReason.failed);
        return;
      }

      await pc.setRemoteDescription(
        RTCSessionDescription(
          offerMap['sdp'] as String,
          offerMap['type'] as String,
        ),
      );
      _remoteDescriptionSet = true;
      await _drainPendingRemoteIce();

      if (seq != _sessionSeq) return;
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);

      if (seq != _sessionSeq) return;
      await _client.from('calls').update({
        'status': 'accepted',
        'answer': {'sdp': answer.sdp, 'type': answer.type},
        'answered_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', callId);

      await _subscribeToIceCandidates(callId, user.id, seq);
      await _fetchExistingRemoteIce(callId, user.id, seq);
      await _flushLocalIceCandidates(callId, user.id);

      try {
        await Helper.setSpeakerphoneOn(isVideo);
      } catch (_) {}
    } catch (_) {
      await _updateCallStatus(callId, 'failed', endedBy: user.id);
      await _finishLocally(seq, reason: CallEndReason.failed);
    }
  }

  /// Refuse un appel entrant.
  Future<void> declineCall({
    CallEndReason reason = CallEndReason.declined,
  }) async {
    final callId = _activeCallId;
    final user = AuthService.instance.currentUser;
    final seq = _sessionSeq;

    await _tones.stop();
    if (callId != null && user != null) {
      unawaited(_updateCallStatus(callId, 'declined', endedBy: user.id));
    }
    await _finishLocally(
      seq,
      reason: reason,
      autoCloseDelay: reason == CallEndReason.permissionDenied
          ? const Duration(milliseconds: 1400)
          : Duration.zero,
    );
  }

  /// Raccroche ou annule un appel en cours.
  Future<void> hangup() async {
    final callId = _activeCallId;
    final user = AuthService.instance.currentUser;
    final seq = _sessionSeq;
    final currentPhase = state.value.phase;

    await _tones.stop();

    if (callId != null && user != null) {
      final status = (currentPhase == CallPhase.preparing ||
              currentPhase == CallPhase.calling ||
              currentPhase == CallPhase.ringingOutgoing)
          ? 'missed'
          : 'ended';
      unawaited(_updateCallStatus(callId, status, endedBy: user.id));
    }

    await _finishLocally(
      seq,
      reason: CallEndReason.hangup,
      autoCloseDelay: Duration.zero,
    );
  }

  void toggleMic() {
    final stream = _localStream;
    if (stream == null) return;
    final nextMuted = !state.value.micMuted;
    for (final track in stream.getAudioTracks()) {
      track.enabled = !nextMuted;
    }
    state.value = state.value.copyWith(micMuted: nextMuted);
  }

  Future<void> toggleSpeaker() async {
    final nextSpeaker = !state.value.speakerOn;
    try {
      await Helper.setSpeakerphoneOn(nextSpeaker);
    } catch (_) {}
    state.value = state.value.copyWith(speakerOn: nextSpeaker);
  }

  void toggleCamera() {
    final stream = _localStream;
    if (stream == null || state.value.callType != CallType.video) return;
    final nextOff = !state.value.cameraOff;
    for (final track in stream.getVideoTracks()) {
      track.enabled = !nextOff;
    }
    state.value = state.value.copyWith(cameraOff: nextOff);
  }

  Future<void> switchCamera() async {
    final stream = _localStream;
    if (stream == null || state.value.callType != CallType.video) return;
    final tracks = stream.getVideoTracks();
    if (tracks.isEmpty) return;
    try {
      await Helper.switchCamera(tracks.first);
      state.value = state.value.copyWith(frontCamera: !state.value.frontCamera);
    } catch (_) {}
  }

  Future<void> _initMediaAndPeerConnection({
    required int seq,
    required bool isVideo,
  }) async {
    final local = RTCVideoRenderer();
    final remote = RTCVideoRenderer();
    await local.initialize();
    await remote.initialize();
    if (seq != _sessionSeq) {
      await local.dispose();
      await remote.dispose();
      return;
    }
    _localRenderer = local;
    _remoteRenderer = remote;

    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': isVideo
          ? {
              'facingMode': 'user',
              'width': {'ideal': 720},
              'height': {'ideal': 1280},
            }
          : false,
    });
    if (seq != _sessionSeq) {
      await _disposeStream(stream);
      return;
    }
    _localStream = stream;
    if (isVideo) {
      local.srcObject = stream;
    }
    mediaVersion.value++;

    final pc = await createPeerConnection(_rtcConfig);
    if (seq != _sessionSeq) {
      await pc.close();
      return;
    }
    _peerConnection = pc;

    for (final track in stream.getTracks()) {
      await pc.addTrack(track, stream);
    }

    pc.onIceCandidate = (RTCIceCandidate candidate) {
      if (seq != _sessionSeq) return;
      if (candidate.candidate == null || candidate.candidate!.isEmpty) return;
      final callId = _activeCallId;
      final user = AuthService.instance.currentUser;
      if (callId == null || user == null) {
        _pendingLocalIce.add(candidate);
      } else {
        unawaited(_sendIceCandidate(callId, user.id, candidate));
      }
    };

    pc.onTrack = (RTCTrackEvent event) {
      if (seq != _sessionSeq) return;
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        _remoteRenderer?.srcObject = _remoteStream;
      }
      if (event.track.kind == 'video') {
        state.value = state.value.copyWith(hasRemoteVideo: true);
      }
      mediaVersion.value++;
    };

    pc.onConnectionState = (RTCPeerConnectionState connState) {
      if (seq != _sessionSeq) return;
      _handlePeerConnectionState(seq, connState);
    };

    pc.onIceConnectionState = (RTCIceConnectionState iceState) {
      if (seq != _sessionSeq) return;
      if (iceState == RTCIceConnectionState.RTCIceConnectionStateConnected ||
          iceState == RTCIceConnectionState.RTCIceConnectionStateCompleted) {
        _onWebRtcConnected(seq);
      } else if (iceState == RTCIceConnectionState.RTCIceConnectionStateFailed) {
        _onWebRtcFailed(seq);
      }
    };
  }

  void _handlePeerConnectionState(int seq, RTCPeerConnectionState connState) {
    if (connState == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
      _disconnectGraceTimer?.cancel();
      _disconnectGraceTimer = null;
      _onWebRtcConnected(seq);
    } else if (connState ==
        RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
      _disconnectGraceTimer?.cancel();
      _disconnectGraceTimer = Timer(CallLogic.reconnectGrace, () {
        if (seq == _sessionSeq && state.value.phase == CallPhase.connected) {
          _onWebRtcFailed(seq);
        }
      });
    } else if (connState == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
      _onWebRtcFailed(seq);
    }
  }

  void _onWebRtcConnected(int seq) {
    if (seq != _sessionSeq) return;
    if (state.value.phase == CallPhase.connected ||
        state.value.phase == CallPhase.ended) {
      return;
    }
    unawaited(_tones.stop());
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _connectedAt = DateTime.now();

    state.value = state.value.copyWith(
      phase: CallPhase.connected,
      duration: Duration.zero,
    );

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (seq != _sessionSeq || _connectedAt == null) return;
      state.value = state.value.copyWith(
        duration: DateTime.now().difference(_connectedAt!),
      );
    });
  }

  void _onWebRtcFailed(int seq) {
    if (seq != _sessionSeq || state.value.phase == CallPhase.ended) return;
    final callId = _activeCallId;
    final user = AuthService.instance.currentUser;
    if (callId != null && user != null) {
      unawaited(_updateCallStatus(callId, 'failed', endedBy: user.id));
    }
    unawaited(
      _finishLocally(
        seq,
        reason: CallEndReason.connectionLost,
        autoCloseDelay: const Duration(milliseconds: 2000),
      ),
    );
  }

  Future<void> _subscribeToCallUpdates(String callId, int seq) async {
    final prev = _callUpdateChannel;
    _callUpdateChannel = null;
    if (prev != null) {
      try {
        await _client.removeChannel(prev);
      } catch (_) {}
    }
    if (seq != _sessionSeq) return;

    final channel = _client.channel('km-call-update-$callId-$seq');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'calls',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'id',
        value: callId,
      ),
      callback: (payload) {
        if (seq != _sessionSeq) return;
        final row = Map<String, dynamic>.from(payload.newRecord);
        unawaited(_onRemoteCallUpdated(seq, row));
      },
    );
    channel.subscribe();
    _callUpdateChannel = channel;
  }

  Future<void> _onRemoteCallUpdated(int seq, Map<String, dynamic> row) async {
    if (seq != _sessionSeq) return;
    _activeCallRow = row;
    final status = row['status'] as String?;
    final myId = AuthService.instance.currentUser?.id;

    if (status == 'accepted' && !state.value.isIncoming) {
      await _tones.stop();
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;

      final answerMap = row['answer'] as Map<String, dynamic>?;
      final pc = _peerConnection;
      if (answerMap != null && pc != null && !_remoteDescriptionSet) {
        try {
          state.value = state.value.copyWith(phase: CallPhase.connecting);
          await pc.setRemoteDescription(
            RTCSessionDescription(
              answerMap['sdp'] as String,
              answerMap['type'] as String,
            ),
          );
          _remoteDescriptionSet = true;
          await _drainPendingRemoteIce();
          if (myId != null) {
            await _fetchExistingRemoteIce(row['id'] as String, myId, seq);
          }
        } catch (_) {
          await _finishLocally(seq, reason: CallEndReason.failed);
        }
      }
      return;
    }

    if (CallLogic.isTerminalStatus(status)) {
      final endedBy = row['ended_by'] as String?;
      if (endedBy == myId && state.value.phase == CallPhase.ended) return;

      final wasConnected = _connectedAt != null;
      final reason = CallLogic.endReasonFromStatus(
        status,
        wasConnected: wasConnected,
        isIncoming: state.value.isIncoming,
      );

      final closeDelay =
          (state.value.isIncoming && status == 'missed' && !wasConnected)
              ? const Duration(milliseconds: 1100)
              : const Duration(milliseconds: 1600);

      await _finishLocally(seq, reason: reason, autoCloseDelay: closeDelay);
    }
  }

  Future<void> _subscribeToIceCandidates(
    String callId,
    String myId,
    int seq,
  ) async {
    final prev = _iceChannel;
    _iceChannel = null;
    if (prev != null) {
      try {
        await _client.removeChannel(prev);
      } catch (_) {}
    }
    if (seq != _sessionSeq) return;

    final channel = _client.channel('km-call-ice-$callId-$seq');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'call_ice_candidates',
      filter: PostgresChangeFilter(
        type: PostgresChangeFilterType.eq,
        column: 'call_id',
        value: callId,
      ),
      callback: (payload) {
        if (seq != _sessionSeq) return;
        final row = Map<String, dynamic>.from(payload.newRecord);
        if (row['sender_id'] == myId) return;
        unawaited(_handleRemoteIceRow(row));
      },
    );
    channel.subscribe();
    _iceChannel = channel;
  }

  Future<void> _fetchExistingRemoteIce(
    String callId,
    String myId,
    int seq,
  ) async {
    try {
      final rows = await _client
          .from('call_ice_candidates')
          .select()
          .eq('call_id', callId)
          .neq('sender_id', myId)
          .order('created_at');
      if (seq != _sessionSeq) return;
      for (final raw in rows) {
        await _handleRemoteIceRow(Map<String, dynamic>.from(raw));
      }
    } catch (_) {}
  }

  Future<void> _handleRemoteIceRow(Map<String, dynamic> row) async {
    final rowId = row['id'];
    if (rowId is int && !_seenIceRowIds.add(rowId)) return;

    final candidateStr = row['candidate'] as String?;
    if (candidateStr == null || candidateStr.isEmpty) return;

    final candidate = RTCIceCandidate(
      candidateStr,
      row['sdp_mid'] as String?,
      row['sdp_mline_index'] as int?,
    );

    if (_remoteDescriptionSet && _peerConnection != null) {
      try {
        await _peerConnection!.addCandidate(candidate);
      } catch (_) {}
    } else {
      _pendingRemoteIce.add(candidate);
    }
  }

  Future<void> _drainPendingRemoteIce() async {
    final pc = _peerConnection;
    if (pc == null || !_remoteDescriptionSet) return;
    final list = List<RTCIceCandidate>.from(_pendingRemoteIce);
    _pendingRemoteIce.clear();
    for (final c in list) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
  }

  Future<void> _flushLocalIceCandidates(String callId, String myId) async {
    final list = List<RTCIceCandidate>.from(_pendingLocalIce);
    _pendingLocalIce.clear();
    for (final c in list) {
      await _sendIceCandidate(callId, myId, c);
    }
  }

  Future<void> _sendIceCandidate(
    String callId,
    String myId,
    RTCIceCandidate candidate,
  ) async {
    try {
      await _client.from('call_ice_candidates').insert(
            CallLogic.buildIceRow(
              callId: callId,
              senderId: myId,
              candidate: candidate.candidate ?? '',
              sdpMid: candidate.sdpMid,
              sdpMLineIndex: candidate.sdpMLineIndex,
            ),
          );
    } catch (_) {}
  }

  void _startOutgoingRingTimeout(int seq, String callId, String myId) {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(CallLogic.ringTimeout, () {
      if (seq != _sessionSeq) return;
      if (state.value.phase == CallPhase.ringingOutgoing ||
          state.value.phase == CallPhase.calling) {
        unawaited(_updateCallStatus(callId, 'missed', endedBy: myId));
        unawaited(
          _finishLocally(
            seq,
            reason: CallEndReason.noAnswer,
            autoCloseDelay: const Duration(milliseconds: 1800),
          ),
        );
      }
    });
  }

  void _startSafetyRingTimeout(int seq) {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(const Duration(seconds: 50), () {
      if (seq != _sessionSeq) return;
      if (state.value.phase == CallPhase.ringingIncoming) {
        unawaited(
          _finishLocally(
            seq,
            reason: CallEndReason.missed,
            autoCloseDelay: const Duration(milliseconds: 1100),
          ),
        );
      }
    });
  }

  Future<void> _updateCallStatus(
    String callId,
    String status, {
    required String endedBy,
  }) async {
    try {
      await _client.from('calls').update({
        'status': status,
        'ended_at': DateTime.now().toUtc().toIso8601String(),
        'ended_by': endedBy,
      }).eq('id', callId);
    } catch (_) {}
  }

  Future<void> _finishLocally(
    int seq, {
    required CallEndReason reason,
    Duration autoCloseDelay = const Duration(milliseconds: 1500),
  }) async {
    if (seq != _sessionSeq && state.value.phase == CallPhase.idle) return;
    _sessionSeq++;

    await _tones.stop();
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _disconnectGraceTimer?.cancel();
    _disconnectGraceTimer = null;
    _autoCloseTimer?.cancel();
    _autoCloseTimer = null;

    _activeCallId = null;
    _activeCallRow = null;
    _connectedAt = null;
    _remoteDescriptionSet = false;
    _pendingLocalIce.clear();
    _pendingRemoteIce.clear();
    _seenIceRowIds.clear();

    final updateCh = _callUpdateChannel;
    _callUpdateChannel = null;
    if (updateCh != null) {
      unawaited(_client.removeChannel(updateCh).catchError((_) => ''));
    }
    final iceCh = _iceChannel;
    _iceChannel = null;
    if (iceCh != null) {
      unawaited(_client.removeChannel(iceCh).catchError((_) => ''));
    }

    await _disposeWebRtcResources();

    if (autoCloseDelay <= Duration.zero) {
      _closeCallPage();
      state.value = const CallStateSnapshot.idle();
    } else {
      state.value = state.value.copyWith(
        phase: CallPhase.ended,
        endReason: reason,
      );
      _autoCloseTimer = Timer(autoCloseDelay, () {
        _closeCallPage();
        state.value = const CallStateSnapshot.idle();
      });
    }
  }

  Future<void> _disposeWebRtcResources() async {
    try {
      await Helper.setSpeakerphoneOn(false);
    } catch (_) {}

    final pc = _peerConnection;
    _peerConnection = null;
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }

    await _disposeStream(_localStream);
    _localStream = null;
    await _disposeStream(_remoteStream);
    _remoteStream = null;

    final localR = _localRenderer;
    _localRenderer = null;
    if (localR != null) {
      try {
        localR.srcObject = null;
        await localR.dispose();
      } catch (_) {}
    }

    final remoteR = _remoteRenderer;
    _remoteRenderer = null;
    if (remoteR != null) {
      try {
        remoteR.srcObject = null;
        await remoteR.dispose();
      } catch (_) {}
    }
    mediaVersion.value++;
  }

  Future<void> _disposeStream(MediaStream? stream) async {
    if (stream == null) return;
    try {
      for (final track in stream.getTracks()) {
        await track.stop();
      }
      await stream.dispose();
    } catch (_) {}
  }

  void _openCallPage() {
    if (_callPageOpen) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    _callPageOpen = true;
    unawaited(
      nav
          .push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => CallPage(dark: AppSettings.instance.dark.value),
            ),
          )
          .whenComplete(() {
        _callPageOpen = false;
      }),
    );
  }

  void _closeCallPage() {
    if (!_callPageOpen) return;
    _callPageOpen = false;
    final nav = navigatorKey.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<Map<String, dynamic>> _loadMyProfile(User user) async {
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .limit(1);
      if (rows.isNotEmpty) {
        return Map<String, dynamic>.from(rows.first);
      }
    } catch (_) {}
    final meta = AuthService.instance.settings;
    return {
      'display_name': meta['display_name'] ?? '',
      'phone': meta['phone'] ?? '',
      'photo_url': null,
    };
  }

  Future<bool> _ensurePermissions(
    BuildContext context, {
    required bool requireVideo,
  }) async {
    final permissions = <Permission>[
      Permission.microphone,
      if (requireVideo) Permission.camera,
    ];
    final statuses = await permissions.request();
    final micStatus = statuses[Permission.microphone];
    final camStatus = requireVideo ? statuses[Permission.camera] : null;

    final micOk = micStatus?.isGranted ?? false;
    final camOk = !requireVideo || (camStatus?.isGranted ?? false);
    if (micOk && camOk) return true;

    final permanentlyDenied = (micStatus?.isPermanentlyDenied ?? false) ||
        (camStatus?.isPermanentlyDenied ?? false);

    if (!context.mounted) return false;
    final t = AppSettings.instance.t;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('permissionTitle')),
        content: Text(
          requireVideo ? t('permissionBodyVideo') : t('permissionBodyAudio'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(t('cancel')),
          ),
          if (permanentlyDenied)
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                unawaited(openAppSettings());
              },
              child: Text(t('openSettings')),
            ),
        ],
      ),
    );
    return false;
  }

  void _showSnack(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }
}
