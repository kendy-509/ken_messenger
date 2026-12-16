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
/// Signalisation double voie : Supabase Realtime (Postgres + Broadcast rapide)
/// + réconciliation active anti-perte + WebRTC Unified Plan.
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
  RealtimeChannel? _signalChannel;
  String? _listeningUserId;

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RTCVideoRenderer? _localRenderer;
  RTCVideoRenderer? _remoteRenderer;

  Route<void>? _callRoute;
  String? _activeCallId;
  Map<String, dynamic>? _activeCallRow;
  bool _busyStarting = false;
  bool _busyAnswering = false;
  bool _callPageOpen = false;
  bool _remoteDescriptionSet = false;
  int _sessionSeq = 0;
  DateTime? _connectedAt;

  Timer? _ringTimeoutTimer;
  Timer? _connectingTimer;
  Timer? _pollTimer;
  Timer? _durationTimer;
  Timer? _disconnectGraceTimer;
  Timer? _autoCloseTimer;

  final List<RTCIceCandidate> _pendingLocalIce = [];
  final List<RTCIceCandidate> _pendingRemoteIce = [];
  final Set<String> _seenIceKeys = {};
  final Set<String> _handledIncomingIds = {};

  String? _cachedProfileUserId;
  Map<String, dynamic>? _cachedMyProfile;
  List<Map<String, dynamic>> _cachedTurnServers = const [];
  DateTime? _turnCacheExpiresAt;

  RTCVideoRenderer? get localRenderer => _localRenderer;
  RTCVideoRenderer? get remoteRenderer => _remoteRenderer;

  /// Démarre l'écoute des appels entrants pour l'utilisateur connecté.
  Future<void> startListening() async {
    User? user;
    try {
      user = AuthService.instance.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) return;
    if (_listeningUserId == user.id && _incomingChannel != null) {
      unawaited(_checkPendingIncomingCalls(user.id));
      return;
    }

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
        final row = CallLogic.asStringMap(payload.newRecord);
        if (row != null) {
          unawaited(_handleIncomingInsert(row));
        }
      },
    );
    _incomingChannel = channel;
    unawaited(_subscribeAndWait(channel));

    // Préchauffe le profil + éventuels identifiants TURN éphémères en tâche de fond.
    unawaited(_loadMyProfile(user));
    unawaited(_refreshTurnCredentialsIfNeeded());
    // Vérifie s'il existe déjà un appel en train de sonner (ex. reprise app).
    unawaited(_checkPendingIncomingCalls(user.id));
  }

  /// Appelé au retour au premier plan pour récupérer instantanément un appel.
  Future<void> onAppResumed() async {
    User? user;
    try {
      user = AuthService.instance.currentUser;
    } catch (_) {
      return;
    }
    if (user == null) return;
    if (_incomingChannel == null || _listeningUserId != user.id) {
      await startListening();
      return;
    }
    final activeId = _activeCallId;
    if (activeId != null) {
      await _reconcileActiveCall(activeId, user.id, _sessionSeq);
    } else {
      await _checkPendingIncomingCalls(user.id);
    }
  }

  Future<void> stopListening() async {
    _listeningUserId = null;
    _cachedProfileUserId = null;
    _cachedMyProfile = null;
    _handledIncomingIds.clear();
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
      final row = CallLogic.asStringMap(rows.first);
      if (row != null) {
        await _handleIncomingInsert(row);
      }
    } catch (_) {}
  }

  Future<void> _handleIncomingInsert(Map<String, dynamic> row) async {
    final user = AuthService.instance.currentUser;
    if (user == null) return;
    final callId = row['id']?.toString();
    final status = row['status']?.toString();
    if (callId == null || status != 'ringing') return;
    if (_handledIncomingIds.contains(callId)) return;

    final createdRaw = row['created_at']?.toString();
    if (createdRaw != null) {
      final createdAt = DateTime.tryParse(createdRaw);
      if (createdAt != null && CallLogic.isStaleRing(createdAt)) {
        return;
      }
    }

    // Ligne déjà occupée : signaler immédiatement "busy" sans couper l'appel actif.
    if (_activeCallId != null || _busyStarting || _busyAnswering) {
      try {
        await _client.from('calls').update({
          'status': 'busy',
          'ended_at': DateTime.now().toUtc().toIso8601String(),
          'ended_by': user.id,
        }).eq('id', callId);
      } catch (_) {}
      return;
    }

    if (_handledIncomingIds.length > 100) {
      _handledIncomingIds.clear();
    }
    _handledIncomingIds.add(callId);

    final seq = ++_sessionSeq;
    _activeCallId = callId;
    _activeCallRow = row;
    _remoteDescriptionSet = false;
    _pendingLocalIce.clear();
    _pendingRemoteIce.clear();
    _seenIceKeys.clear();

    final type =
        row['call_type'] == 'video' ? CallType.video : CallType.audio;
    final callerName = row['caller_name']?.toString() ?? '';
    final callerPhone = row['caller_phone']?.toString() ?? '';
    final peer = CallPeerInfo(
      id: row['caller_id']?.toString() ?? '',
      name: callerName.isEmpty ? callerPhone : callerName,
      phone: callerPhone,
      photoUrl: row['caller_photo_url']?.toString(),
    );

    state.value = CallStateSnapshot(
      callId: callId,
      phase: CallPhase.ringingIncoming,
      callType: type,
      isIncoming: true,
      peer: peer,
      speakerOn: type == CallType.video,
    );

    unawaited(_refreshTurnCredentialsIfNeeded());
    await _subscribeToCallUpdates(callId, seq);
    await _subscribeToSignalChannel(callId, user.id, seq);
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
    if (_activeCallId != null || _busyStarting || _busyAnswering) return;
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
        targetId = profile['id']?.toString();
        if (targetName.isEmpty) {
          targetName = profile['display_name']?.toString() ?? '';
        }
        targetPhone = profile['phone']?.toString() ?? targetPhone;
        targetPhoto ??= profile['photo_url']?.toString();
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
      _seenIceKeys.clear();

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

      // Vérifie côté serveur si le destinataire est déjà en appel (en parallèle avec TURN/profil).
      final busyFuture = _checkUserBusy(targetId);
      final rtcConfigFuture = _loadRtcConfig();
      final profileFuture = _loadMyProfile(user);

      final isBusy = await busyFuture;
      if (seq != _sessionSeq) return;
      if (isBusy) {
        await _finishLocally(
          seq,
          reason: CallEndReason.busy,
          autoCloseDelay: const Duration(milliseconds: 1800),
        );
        return;
      }

      state.value = state.value.copyWith(phase: CallPhase.calling);

      final rtcConfig = await rtcConfigFuture;
      if (seq != _sessionSeq) return;

      await _initMediaAndPeerConnection(
        seq: seq,
        isVideo: callType == CallType.video,
        rtcConfig: rtcConfig,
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

      final myProfile = await profileFuture;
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
        final orphanId = inserted['id']?.toString();
        if (orphanId != null) {
          unawaited(_updateCallStatus(orphanId, 'missed', endedBy: user.id));
        }
        return;
      }

      final callId = inserted['id'].toString();
      _activeCallId = callId;
      _activeCallRow = CallLogic.asStringMap(inserted);

      state.value = state.value.copyWith(
        callId: callId,
        phase: CallPhase.ringingOutgoing,
      );

      // Abonnements attendus + voie Broadcast rapide avant de démarrer l'écoute de réponse.
      await Future.wait([
        _subscribeToCallUpdates(callId, seq),
        _subscribeToIceCandidates(callId, user.id, seq),
        _subscribeToSignalChannel(callId, user.id, seq),
      ]);
      if (seq != _sessionSeq) return;

      unawaited(_flushLocalIceCandidates(callId, user.id));
      _startActiveCallPolling(seq, callId, user.id);
      unawaited(_reconcileActiveCall(callId, user.id, seq));

      final speakerOn = callType == CallType.video;
      unawaited(_tones.startDialtone(speakerOn: speakerOn));
      try {
        await Helper.setSpeakerphoneOn(speakerOn);
      } catch (_) {}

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
    if (state.value.phase != CallPhase.ringingIncoming || _busyAnswering) return;

    _busyAnswering = true;
    final seq = _sessionSeq;
    final isVideo = state.value.callType == CallType.video;

    try {
      // Coupe sonnerie/vibration et libère l'AudioFocus avant WebRTC.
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
      _startConnectingTimeout(seq, callId, user.id);

      // Prépare les abonnements ICE + Broadcast AVANT de publier 'accepted'.
      final rtcConfigFuture = _loadRtcConfig();
      await Future.wait([
        _subscribeToIceCandidates(callId, user.id, seq),
        _subscribeToSignalChannel(callId, user.id, seq),
      ]);
      if (seq != _sessionSeq) return;

      final rtcConfig = await rtcConfigFuture;
      if (seq != _sessionSeq) return;

      await _initMediaAndPeerConnection(
        seq: seq,
        isVideo: isVideo,
        rtcConfig: rtcConfig,
      );
      if (seq != _sessionSeq) return;

      final pc = _peerConnection;
      final offerMap = CallLogic.asStringMap(row['offer']);
      final offerSdp = offerMap?['sdp']?.toString();
      final offerType = offerMap?['type']?.toString();
      if (pc == null || offerSdp == null || offerType == null) {
        await _updateCallStatus(callId, 'failed', endedBy: user.id);
        await _finishLocally(seq, reason: CallEndReason.failed);
        return;
      }

      await pc.setRemoteDescription(
        RTCSessionDescription(offerSdp, offerType),
      );
      _remoteDescriptionSet = true;
      await _drainPendingRemoteIce();

      if (seq != _sessionSeq) return;
      final answer = await pc.createAnswer();
      await pc.setLocalDescription(answer);
      if (seq != _sessionSeq) return;

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final answerPayload = {'sdp': answer.sdp, 'type': answer.type};

      // Envoi immédiat via Broadcast (<30 ms) + persistance SQL atomique si toujours 'ringing'.
      unawaited(_broadcastSignal('call-answer', {
        'sender_id': user.id,
        'answer': answerPayload,
        'answered_at': nowIso,
      }));

      final updatedRows = await _client
          .from('calls')
          .update({
            'status': 'accepted',
            'answer': answerPayload,
            'answered_at': nowIso,
          })
          .eq('id', callId)
          .eq('status', 'ringing')
          .select();

      if (seq != _sessionSeq) return;
      if (updatedRows.isEmpty) {
        await _reconcileActiveCall(callId, user.id, seq);
        if (seq != _sessionSeq) return;
      }

      _startActiveCallPolling(seq, callId, user.id);
      await _fetchExistingRemoteIce(callId, user.id, seq);
      await _flushLocalIceCandidates(callId, user.id);

      try {
        await Helper.setSpeakerphoneOn(state.value.speakerOn);
      } catch (_) {}
    } catch (_) {
      await _updateCallStatus(callId, 'failed', endedBy: user.id);
      await _finishLocally(seq, reason: CallEndReason.failed);
    } finally {
      _busyAnswering = false;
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
      unawaited(_broadcastSignal('call-end', {
        'sender_id': user.id,
        'status': 'declined',
      }));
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
      unawaited(_broadcastSignal('call-end', {
        'sender_id': user.id,
        'status': status,
      }));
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

  Future<bool> _checkUserBusy(String targetId) async {
    try {
      final busyResult = await _client.rpc(
        'is_user_busy',
        params: {'target_user_id': targetId},
      );
      return busyResult == true;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> _loadRtcConfig() async {
    await _refreshTurnCredentialsIfNeeded();
    return CallLogic.buildRtcConfiguration(
      extraIceServers: _cachedTurnServers,
    );
  }

  /// Récupère des credentials TURN éphémères depuis l'Edge Function `turn-credentials`
  /// si déployée sur Supabase (aucun secret TURN stocké dans l'APK).
  /// Repli transparent sur STUN en cas d'absence ou de délai > 1,2 s.
  Future<void> _refreshTurnCredentialsIfNeeded() async {
    final expiresAt = _turnCacheExpiresAt;
    if (expiresAt != null && DateTime.now().isBefore(expiresAt)) {
      return;
    }
    try {
      final res = await _client.functions
          .invoke('turn-credentials')
          .timeout(const Duration(milliseconds: 1200));
      final body = CallLogic.asStringMap(res.data);
      final rawList = body?['iceServers'];
      if (rawList is List) {
        final parsed = <Map<String, dynamic>>[];
        for (final item in rawList) {
          final map = CallLogic.asStringMap(item);
          if (map != null && map.containsKey('urls')) {
            parsed.add(map);
          }
        }
        if (parsed.isNotEmpty) {
          _cachedTurnServers = parsed;
        }
      }
      _turnCacheExpiresAt = DateTime.now().add(const Duration(minutes: 10));
    } catch (_) {
      // Cache court sur échec pour ne pas retarder les appels suivants.
      _turnCacheExpiresAt = DateTime.now().add(const Duration(minutes: 2));
    }
  }

  Future<void> _initMediaAndPeerConnection({
    required int seq,
    required bool isVideo,
    required Map<String, dynamic> rtcConfig,
  }) async {
    RTCVideoRenderer? local;
    RTCVideoRenderer? remote;

    if (isVideo) {
      local = RTCVideoRenderer();
      remote = RTCVideoRenderer();
      await Future.wait([local.initialize(), remote.initialize()]);
      if (seq != _sessionSeq) {
        await local.dispose();
        await remote.dispose();
        return;
      }
      _localRenderer = local;
      _remoteRenderer = remote;
    }

    final stream = await navigator.mediaDevices.getUserMedia({
      'audio': {
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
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
    if (isVideo && local != null) {
      local.srcObject = stream;
    }
    mediaVersion.value++;

    final pc = await createPeerConnection(rtcConfig);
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
      final candidateStr = candidate.candidate;
      if (candidateStr == null || candidateStr.isEmpty) return;
      final callId = _activeCallId;
      final user = AuthService.instance.currentUser;
      if (callId == null || user == null) {
        _pendingLocalIce.add(candidate);
      } else {
        unawaited(_sendIceCandidate(callId, user.id, candidate));
      }
    };

    pc.onTrack = (RTCTrackEvent event) async {
      if (seq != _sessionSeq) return;
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
      } else {
        _remoteStream ??= await createLocalMediaStream('remote-$seq');
        await _remoteStream!.addTrack(event.track);
      }
      if (seq != _sessionSeq) return;
      if (_remoteRenderer != null) {
        _remoteRenderer!.srcObject = _remoteStream;
      }
      if (event.track.kind == 'video' && !state.value.hasRemoteVideo) {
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
    _connectingTimer?.cancel();
    _connectingTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _connectedAt = DateTime.now();

    state.value = state.value.copyWith(
      phase: CallPhase.connected,
      duration: Duration.zero,
    );

    // Réapplique le routage audio souhaité une fois le mode VoIP actif.
    unawaited(() async {
      try {
        await Helper.setSpeakerphoneOn(state.value.speakerOn);
      } catch (_) {}
    }());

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
      unawaited(_broadcastSignal('call-end', {
        'sender_id': user.id,
        'status': 'failed',
      }));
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

  Future<void> _subscribeAndWait(
    RealtimeChannel channel, {
    Duration timeout = const Duration(seconds: 2),
  }) async {
    final completer = Completer<void>();
    channel.subscribe((status, [error]) {
      if (completer.isCompleted) return;
      if (status == RealtimeSubscribeStatus.subscribed ||
          status == RealtimeSubscribeStatus.channelError ||
          status == RealtimeSubscribeStatus.timedOut ||
          status == RealtimeSubscribeStatus.closed) {
        completer.complete();
      }
    });
    try {
      await completer.future.timeout(timeout);
    } catch (_) {}
  }

  Future<void> _subscribeToSignalChannel(
    String callId,
    String myId,
    int seq,
  ) async {
    final prev = _signalChannel;
    _signalChannel = null;
    if (prev != null) {
      try {
        await _client.removeChannel(prev);
      } catch (_) {}
    }
    if (seq != _sessionSeq) return;

    final channel = _client.channel('km-call-sig-$callId');
    channel.onBroadcast(
      event: 'call-answer',
      callback: (raw) {
        if (seq != _sessionSeq) return;
        final data = CallLogic.asStringMap(raw['payload']) ??
            CallLogic.asStringMap(raw);
        if (data == null || data['sender_id'] == myId) return;
        final answerMap = CallLogic.asStringMap(data['answer']);
        if (answerMap == null) return;
        unawaited(_onRemoteCallUpdated(seq, {
          ...(_activeCallRow ?? const <String, dynamic>{}),
          'id': callId,
          'status': 'accepted',
          'answer': answerMap,
          if (data['answered_at'] != null) 'answered_at': data['answered_at'],
        }));
      },
    );
    channel.onBroadcast(
      event: 'call-ice',
      callback: (raw) {
        if (seq != _sessionSeq) return;
        final data = CallLogic.asStringMap(raw['payload']) ??
            CallLogic.asStringMap(raw);
        if (data == null || data['sender_id'] == myId) return;
        unawaited(_handleRemoteIceRow(data));
      },
    );
    channel.onBroadcast(
      event: 'call-end',
      callback: (raw) {
        if (seq != _sessionSeq) return;
        final data = CallLogic.asStringMap(raw['payload']) ??
            CallLogic.asStringMap(raw);
        if (data == null || data['sender_id'] == myId) return;
        final status = data['status']?.toString();
        if (!CallLogic.isTerminalStatus(status)) return;
        unawaited(_onRemoteCallUpdated(seq, {
          ...(_activeCallRow ?? const <String, dynamic>{}),
          'id': callId,
          'status': status,
          'ended_by': data['sender_id'],
        }));
      },
    );
    _signalChannel = channel;
    await _subscribeAndWait(channel);
  }

  Future<void> _broadcastSignal(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final ch = _signalChannel;
    if (ch == null) return;
    try {
      await ch.sendBroadcastMessage(event: event, payload: payload);
    } catch (_) {}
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
        final row = CallLogic.asStringMap(payload.newRecord);
        if (row != null) {
          unawaited(_onRemoteCallUpdated(seq, row));
        }
      },
    );
    _callUpdateChannel = channel;
    await _subscribeAndWait(channel);
  }

  Future<void> _onRemoteCallUpdated(int seq, Map<String, dynamic> row) async {
    if (seq != _sessionSeq) return;
    _activeCallRow = row;
    final status = row['status']?.toString();
    final myId = AuthService.instance.currentUser?.id;
    final callId = row['id']?.toString() ?? _activeCallId;

    if (status == 'accepted' && !state.value.isIncoming) {
      await _tones.stop();
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      if (seq != _sessionSeq) return;

      if (callId != null && myId != null) {
        _startConnectingTimeout(seq, callId, myId);
      }

      final answerMap = CallLogic.asStringMap(row['answer']);
      final sdp = answerMap?['sdp']?.toString();
      final type = answerMap?['type']?.toString();
      final pc = _peerConnection;

      if (sdp != null && type != null && pc != null && !_remoteDescriptionSet) {
        try {
          if (state.value.phase != CallPhase.connected) {
            state.value = state.value.copyWith(phase: CallPhase.connecting);
          }
          await pc.setRemoteDescription(RTCSessionDescription(sdp, type));
          _remoteDescriptionSet = true;
          try {
            await Helper.setSpeakerphoneOn(state.value.speakerOn);
          } catch (_) {}
          await _drainPendingRemoteIce();
          if (myId != null && callId != null) {
            await _fetchExistingRemoteIce(callId, myId, seq);
            await _flushLocalIceCandidates(callId, myId);
          }
        } catch (_) {
          if (callId != null && myId != null) {
            unawaited(_updateCallStatus(callId, 'failed', endedBy: myId));
          }
          await _finishLocally(seq, reason: CallEndReason.failed);
        }
      }
      return;
    }

    if (CallLogic.isTerminalStatus(status)) {
      final endedBy = row['ended_by']?.toString();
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
        final row = CallLogic.asStringMap(payload.newRecord);
        if (row == null || row['sender_id'] == myId) return;
        unawaited(_handleRemoteIceRow(row));
      },
    );
    _iceChannel = channel;
    await _subscribeAndWait(channel);
  }

  void _startActiveCallPolling(int seq, String callId, String myId) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (seq != _sessionSeq || _activeCallId != callId) {
        _pollTimer?.cancel();
        _pollTimer = null;
        return;
      }
      final p = state.value.phase;
      if (p == CallPhase.connected ||
          p == CallPhase.ended ||
          p == CallPhase.idle) {
        _pollTimer?.cancel();
        _pollTimer = null;
        return;
      }
      unawaited(_reconcileActiveCall(callId, myId, seq));
    });
  }

  Future<void> _reconcileActiveCall(
    String callId,
    String myId,
    int seq,
  ) async {
    if (seq != _sessionSeq || _activeCallId != callId) return;
    try {
      final rows = await _client
          .from('calls')
          .select()
          .eq('id', callId)
          .limit(1);
      if (seq != _sessionSeq || rows.isEmpty) return;
      final row = CallLogic.asStringMap(rows.first);
      if (row == null) return;
      final status = row['status']?.toString();
      if (CallLogic.isTerminalStatus(status) ||
          (status == 'accepted' && !state.value.isIncoming)) {
        await _onRemoteCallUpdated(seq, row);
      }
      if (seq == _sessionSeq && _remoteDescriptionSet) {
        await _fetchExistingRemoteIce(callId, myId, seq);
      }
    } catch (_) {}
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
        final row = CallLogic.asStringMap(raw);
        if (row != null) {
          await _handleRemoteIceRow(row);
        }
      }
    } catch (_) {}
  }

  Future<void> _handleRemoteIceRow(Map<String, dynamic> row) async {
    final candidateStr = row['candidate']?.toString();
    if (candidateStr == null || candidateStr.isEmpty) return;

    final sdpMid = row['sdp_mid']?.toString();
    final sdpMLineIndex = CallLogic.parseInt(row['sdp_mline_index']);
    final key = '$candidateStr|${sdpMid ?? ''}|${sdpMLineIndex ?? ''}';
    if (!_seenIceKeys.add(key)) return;

    final candidate = RTCIceCandidate(
      candidateStr,
      sdpMid,
      sdpMLineIndex,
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
    final row = CallLogic.buildIceRow(
      callId: callId,
      senderId: myId,
      candidate: candidate.candidate ?? '',
      sdpMid: candidate.sdpMid,
      sdpMLineIndex: candidate.sdpMLineIndex,
    );
    unawaited(_broadcastSignal('call-ice', row));
    try {
      await _client.from('call_ice_candidates').insert(row);
    } catch (_) {}
  }

  void _startOutgoingRingTimeout(int seq, String callId, String myId) {
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = Timer(CallLogic.ringTimeout, () {
      if (seq != _sessionSeq) return;
      if (state.value.phase == CallPhase.ringingOutgoing ||
          state.value.phase == CallPhase.calling) {
        unawaited(_broadcastSignal('call-end', {
          'sender_id': myId,
          'status': 'missed',
        }));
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

  void _startConnectingTimeout(int seq, String callId, String myId) {
    _connectingTimer?.cancel();
    _connectingTimer = Timer(CallLogic.connectingTimeout, () {
      if (seq != _sessionSeq) return;
      if (state.value.phase == CallPhase.connecting) {
        unawaited(_broadcastSignal('call-end', {
          'sender_id': myId,
          'status': 'failed',
        }));
        unawaited(_updateCallStatus(callId, 'failed', endedBy: myId));
        unawaited(
          _finishLocally(
            seq,
            reason: CallEndReason.connectionLost,
            autoCloseDelay: const Duration(milliseconds: 2200),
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
    _connectingTimer?.cancel();
    _connectingTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _disconnectGraceTimer?.cancel();
    _disconnectGraceTimer = null;
    _autoCloseTimer?.cancel();
    _autoCloseTimer = null;

    _busyAnswering = false;
    _activeCallId = null;
    _activeCallRow = null;
    _connectedAt = null;
    _remoteDescriptionSet = false;
    _pendingLocalIce.clear();
    _pendingRemoteIce.clear();
    _seenIceKeys.clear();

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
    final sigCh = _signalChannel;
    _signalChannel = null;
    if (sigCh != null) {
      unawaited(_client.removeChannel(sigCh).catchError((_) => ''));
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
    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => CallPage(dark: AppSettings.instance.dark.value),
    );
    _callRoute = route;
    unawaited(
      nav.push(route).whenComplete(() {
        if (identical(_callRoute, route)) {
          _callRoute = null;
          _callPageOpen = false;
        }
      }),
    );
  }

  void _closeCallPage() {
    final route = _callRoute;
    _callRoute = null;
    _callPageOpen = false;
    final nav = navigatorKey.currentState;
    if (nav != null && route != null && route.isActive) {
      nav.removeRoute(route);
      return;
    }
    if (nav != null && nav.canPop()) {
      nav.pop();
    }
  }

  Future<Map<String, dynamic>> _loadMyProfile(User user) async {
    if (_cachedProfileUserId == user.id && _cachedMyProfile != null) {
      return _cachedMyProfile!;
    }
    try {
      final rows = await _client
          .from('profiles')
          .select()
          .eq('id', user.id)
          .limit(1);
      if (rows.isNotEmpty) {
        final map = Map<String, dynamic>.from(rows.first);
        _cachedProfileUserId = user.id;
        _cachedMyProfile = map;
        return map;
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
