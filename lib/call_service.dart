import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'call_models.dart';
import 'call_page.dart';
import 'call_tone_player.dart';
import 'chat_service.dart';
import 'nav.dart';
import 'push_service.dart';

/// Service temps réel des appels vocaux et vidéo Ken Messenger.
/// Signalisation des états : Supabase Realtime (Postgres + Broadcast rapide)
/// + réconciliation active anti-perte.
/// Média & relais (Wi-Fi + 4G/CGNAT) : LiveKit (`livekit_client`), room = `calls.id`.
class CallService {
  CallService._() {
    // Ekran apèl videyo a pa etenn (pati sa a sèlman): pandan
    // yon apèl videyo aktif, FLAG_KEEP_SCREEN_ON; sinon retire l.
    state.addListener(_syncKeepScreenOn);
  }

  static const MethodChannel _secureChannel =
      MethodChannel('ken_messenger/secure');
  bool _keepScreenOn = false;

  void _syncKeepScreenOn() {
    final snap = state.value;
    final keep = snap.isActive && snap.callType == CallType.video;
    if (keep == _keepScreenOn) return;
    _keepScreenOn = keep;
    _secureChannel
        .invokeMethod('setKeepScreenOn', {'keep': keep})
        .catchError((_) => null);
  }
  static final CallService instance = CallService._();

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  final ValueNotifier<CallStateSnapshot> state =
      ValueNotifier<CallStateSnapshot>(const CallStateSnapshot.idle());
  final ValueNotifier<int> mediaVersion = ValueNotifier<int>(0);

  /// Pwen 2 Kendy: apèl la minimize an ti bul anndan app la;
  /// soti nan paj apèl la pa koupe apèl la ankò.
  final ValueNotifier<bool> callMinimized = ValueNotifier<bool>(false);

  void minimizeCall() {
    if (state.value.isActive &&
        state.value.phase != CallPhase.ringingIncoming) {
      callMinimized.value = true;
    }
  }

  void restoreCall() {
    callMinimized.value = false;
    if (state.value.isActive) _openCallPage();
  }

  final CallTonePlayer _tones = CallTonePlayer.instance;

  SupabaseClient get _client => Supabase.instance.client;

  RealtimeChannel? _incomingChannel;
  RealtimeChannel? _callUpdateChannel;
  RealtimeChannel? _signalChannel;
  String? _signalChannelCallId;
  int? _signalChannelSeq;
  String? _listeningUserId;

  /// Service foreground Android `mediaProjection` (natif, zéro
  /// nouveau package) : il doit TOURNER avant
  /// `setScreenShareEnabled(true)` sur Android 14+, le manifest
  /// seul ne suffit pas.
  static const MethodChannel _screenShareChannel = MethodChannel(
    'ken_messenger/screen_share',
  );

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _roomListener;
  lk.LocalVideoTrack? _localVideoTrack;
  lk.RemoteVideoTrack? _remoteVideoTrack;
  lk.LocalVideoTrack? _localScreenTrack;
  lk.RemoteVideoTrack? _remoteScreenTrack;
  bool _screenShareBusy = false;
  bool _screenShareFgsRunning = false;

  Route<void>? _callRoute;
  String? _activeCallId;
  Map<String, dynamic>? _activeCallRow;
  bool _busyStarting = false;
  bool _busyAnswering = false;
  bool _callPageOpen = false;
  int? _joiningRoomSeq;
  int _sessionSeq = 0;
  DateTime? _connectedAt;

  String? _prefetchCallId;
  int? _prefetchSeq;
  Future<LiveKitCredentials?>? _prefetchFuture;

  /// Room prechaje pandan sonri a (caller + receiver):
  /// token deja pran, `prepareConnection` deja chofe DNS/TLS
  /// (ak pi bon edge LiveKit Cloud la), konsa koneksyon an
  /// demare touswit lè yo reponn. Adopte pa
  /// [_connectLiveKitRoom] si seq/callId matche; sinon li
  /// detwi nan [_disposeLiveKitResources].
  lk.Room? _preloadedRoom;
  String? _preloadedCallId;
  int? _preloadedSeq;

  Timer? _ringTimeoutTimer;
  Timer? _connectingTimer;
  Timer? _pollTimer;
  Timer? _durationTimer;
  Timer? _reconnectGraceTimer;
  Timer? _autoCloseTimer;

  final Set<String> _handledIncomingIds = {};

  String? _cachedProfileUserId;
  Map<String, dynamic>? _cachedMyProfile;

  lk.LocalVideoTrack? get localVideoTrack => _localVideoTrack;
  lk.RemoteVideoTrack? get remoteVideoTrack => _remoteVideoTrack;

  /// Piste écran local, séparée de la caméra.
  lk.LocalVideoTrack? get localScreenTrack => _localScreenTrack;

  /// Piste écran du correspondant, séparée de sa caméra.
  lk.RemoteVideoTrack? get remoteScreenTrack => _remoteScreenTrack;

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

    // Préchauffe profil et annuaire contacts en arrière-plan.
    unawaited(_loadMyProfile(user));
    unawaited(AuthService.instance.loadContactNamesByPhone());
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

    final type =
        row['call_type'] == 'video' ? CallType.video : CallType.audio;
    final callerId = row['caller_id']?.toString() ?? '';
    final callerPhone = row['caller_phone']?.toString() ?? '';
    // Jamais row['caller_name'] si non enregistré : nom enregistré ou numéro uniquement.
    final resolvedCallerName = AuthService.instance.resolveCachedDisplayName(
      phone: callerPhone,
      profileId: callerId,
    );
    final peer = CallPeerInfo(
      id: callerId,
      name: resolvedCallerName.isEmpty ? callerPhone : resolvedCallerName,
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

    unawaited(_refreshIncomingCallerName(seq, callerId, callerPhone, peer));
    // Receiver prechaje: token + prepareConnection pandan
    // sonri a, an paralèl ak abònman yo — repons lan pa tann
    // rezo a ankò. Si prechaj la echwe, answerCall re-pran
    // token an jan anvan.
    _startLiveKitTokenPrefetch(callId, seq);
    await Future.wait([
      _subscribeToCallUpdates(callId, seq),
      _subscribeToSignalChannel(callId, user.id, seq),
    ]);
    if (seq != _sessionSeq) return;

    unawaited(_tones.startRingtone());
    _startSafetyRingTimeout(seq);
    _openCallPage();
  }

  Future<void> _refreshIncomingCallerName(
    int seq,
    String callerId,
    String callerPhone,
    CallPeerInfo peer,
  ) async {
    final resolved = await AuthService.instance.resolveContactNameAsync(
      phone: callerPhone,
      profileId: callerId,
    );
    if (seq != _sessionSeq) return;
    if (resolved.isNotEmpty && resolved != state.value.peer?.name) {
      state.value = state.value.copyWith(
        peer: CallPeerInfo(
          id: peer.id,
          name: resolved,
          phone: peer.phone,
          photoUrl: peer.photoUrl,
        ),
      );
    }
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

      // Caller paralèl: non afiche, verifikasyon busy ak
      // pwofil mwen demare an menm tan (pa youn apre lòt).
      // Nom affiché strictement selon les contacts enregistrés (sinon numéro uniquement).
      final nameFuture = AuthService.instance.resolveContactNameAsync(
        phone: targetPhone,
        profileId: targetId,
      );
      final busyFuture = _checkUserBusy(targetId);
      final profileFuture = _loadMyProfile(user);
      final targetName = await nameFuture;

      final seq = ++_sessionSeq;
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

      // Push FCM apèl entrant la si app lòt moun lan fèmen/background.
      PushService.notifyCall(callId);

      // Son d'appel sortant (ringback) dès que ça sonne chez l'autre,
      // audible sur le haut-parleur, jusqu'à réponse/refus/raccrochage.
      unawaited(_tones.startDialtone(speakerOn: true));

      // Précharge token + room (prepareConnection) pendant la
      // sonnerie, en parallèle des abonnements : connexion
      // immédiate au décrochage, sans attendre les canaux.
      _startLiveKitTokenPrefetch(callId, seq);

      await Future.wait([
        _subscribeToCallUpdates(callId, seq),
        _subscribeToSignalChannel(callId, user.id, seq),
      ]);
      if (seq != _sessionSeq) return;
      _startActiveCallPolling(seq, callId, user.id);
      unawaited(_reconcileActiveCall(callId, user.id, seq));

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
      // Libere sonri a an paralèl: li pa bloke repons lan;
      // stop() kouri pandan verifikasyon pèmisyon + token +
      // update yo, anvan mikwo a pibliye.
      unawaited(_tones.stop());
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

      final nowIso = DateTime.now().toUtc().toIso8601String();
      final signalFuture = _subscribeToSignalChannel(callId, user.id, seq);
      // Token prechaje pandan sonri a si li la; sinon nouvo
      // demann (menm konpòtman ak anvan si prechaj echwe).
      final tokenFuture = _resolveLiveKitCredentials(callId, seq, null);
      final updateFuture = _client
          .from('calls')
          .update({
            'status': 'accepted',
            'answered_at': nowIso,
          })
          .eq('id', callId)
          .eq('status', 'ringing')
          .select();

      final results = await Future.wait<dynamic>([
        signalFuture,
        tokenFuture,
        updateFuture,
      ]);
      if (seq != _sessionSeq) return;

      final creds = results[1] as LiveKitCredentials?;
      final updatedRows = results[2] as List<dynamic>;

      if (updatedRows.isEmpty) {
        await _reconcileActiveCall(callId, user.id, seq);
        if (seq != _sessionSeq) return;
        final currentStatus = _activeCallRow?['status']?.toString();
        if (currentStatus != 'accepted') {
          await _finishLocally(
            seq,
            reason: CallLogic.endReasonFromStatus(
              currentStatus,
              wasConnected: false,
              isIncoming: true,
            ),
          );
          return;
        }
      } else {
        final first = CallLogic.asStringMap(updatedRows.first);
        if (first != null) {
          _activeCallRow = first;
        }
      }

      unawaited(_broadcastSignal('call-accept', {
        'sender_id': user.id,
        'answered_at': nowIso,
      }));

      _startConnectingTimeout(seq, callId, user.id);
      _startActiveCallPolling(seq, callId, user.id);

      await _connectLiveKitRoom(
        seq: seq,
        callId: callId,
        myId: user.id,
        prefetched: creds,
      );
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
    final status =
        reason == CallEndReason.permissionDenied ? 'failed' : 'declined';

    if (callId != null && user != null) {
      unawaited(_broadcastSignal('call-end', {
        'sender_id': user.id,
        'status': status,
      }));
      unawaited(_updateCallStatus(callId, status, endedBy: user.id));
    }

    await _finishLocally(
      seq,
      reason: reason,
      autoCloseDelay: reason == CallEndReason.permissionDenied
          ? const Duration(milliseconds: 1600)
          : Duration.zero,
    );
  }

  /// Raccroche ou annule l'appel en cours.
  Future<void> hangup() async {
    final callId = _activeCallId;
    final user = AuthService.instance.currentUser;
    final seq = _sessionSeq;
    final currentPhase = state.value.phase;
    final wasOutgoingUnanswered = !state.value.isIncoming &&
        (currentPhase == CallPhase.preparing ||
            currentPhase == CallPhase.calling ||
            currentPhase == CallPhase.ringingOutgoing);

    if (wasOutgoingUnanswered && user != null) {
      // Pwen 4: mesaj apel manke nan diskisyon an (yon sel, id apel la).
      final peer = state.value.peer;
      if (peer != null) {
        unawaited(ChatService.instance.sendMissedCall(
          otherId: peer.id,
          video: state.value.callType == CallType.video,
          callId: callId,
        ).catchError((_) {}));
      }
    }
    if (callId != null && user != null) {
      final status = wasOutgoingUnanswered ? 'missed' : 'ended';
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

  Future<void> toggleMic() async {
    final lp = _room?.localParticipant;
    if (lp == null) return;
    final nextMuted = !state.value.micMuted;
    state.value = state.value.copyWith(micMuted: nextMuted);
    try {
      await lp.setMicrophoneEnabled(!nextMuted);
    } catch (_) {
      state.value = state.value.copyWith(micMuted: !nextMuted);
    }
  }

  Future<void> toggleSpeaker() async {
    final nextSpeaker = !state.value.speakerOn;
    state.value = state.value.copyWith(speakerOn: nextSpeaker);
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(nextSpeaker);
    } catch (_) {}
    // Pendant la sonnerie sortante, le ringback suit le haut-parleur choisi.
    if (!state.value.isIncoming &&
        state.value.phase == CallPhase.ringingOutgoing) {
      unawaited(_tones.startDialtone(speakerOn: nextSpeaker));
    }
  }

  Future<void> toggleCamera() async {
    final lp = _room?.localParticipant;
    if (lp == null || state.value.callType != CallType.video) return;
    final nextOff = !state.value.cameraOff;
    state.value = state.value.copyWith(cameraOff: nextOff);
    try {
      await lp.setCameraEnabled(
        !nextOff,
        cameraCaptureOptions: lk.CameraCaptureOptions(
          cameraPosition: state.value.frontCamera
              ? lk.CameraPosition.front
              : lk.CameraPosition.back,
          params: lk.VideoParametersPresets.h720_169,
        ),
      );
      _syncRoomMediaTracks(_sessionSeq);
    } catch (_) {
      state.value = state.value.copyWith(cameraOff: !nextOff);
    }
  }

  Future<void> switchCamera() async {
    if (state.value.callType != CallType.video) return;
    lk.LocalVideoTrack? track = _localVideoTrack;
    if (track == null) {
      final pubs = _room?.localParticipant?.videoTrackPublications;
      if (pubs != null) {
        for (final pub in pubs) {
          // Caméra uniquement : ne jamais basculer la piste écran.
          if (pub.source == lk.TrackSource.camera &&
              pub.track is lk.LocalVideoTrack) {
            track = pub.track as lk.LocalVideoTrack;
            break;
          }
        }
      }
    }
    if (track == null) return;

    final nextFront = !state.value.frontCamera;
    try {
      await lk.LocalVideoTrackExt(track).setCameraPosition(
        nextFront ? lk.CameraPosition.front : lk.CameraPosition.back,
      );
      state.value = state.value.copyWith(frontCamera: nextFront);
    } catch (_) {}
  }

  /// Partage d'écran (#11) : confirmation d'abord, puis service
  /// foreground `mediaProjection`, puis seulement la piste LiveKit.
  /// Disponible aussi en appel audio connecté. Si l'utilisateur
  /// annule la demande Android, retour silencieux à l'appel
  /// normal ; un vrai échec affiche `screenShareFailed`.
  Future<void> toggleScreenShare(BuildContext context) async {
    if (state.value.localScreenSharing) {
      await stopScreenShare();
      return;
    }
    if (state.value.phase != CallPhase.connected ||
        _room?.localParticipant == null ||
        _screenShareBusy) {
      return;
    }
    final t = AppSettings.instance.t;
    final confirmed = await safeShowDialog<bool>(
      context: context,
      guardKey: 'screen-share-confirm',
      builder: (ctx) => AlertDialog(
        title: Text(t('shareScreenConfirmTitle')),
        content: Text(t('shareScreenConfirmBody')),
        actions: [
          TextButton(
            onPressed: () => safePop(ctx, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(ctx, true),
            child: Text(t('startSharing')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await _startScreenShare(context);
  }

  Future<void> _startScreenShare(BuildContext context) async {
    final seq = _sessionSeq;
    final lp = _room?.localParticipant;
    if (lp == null ||
        state.value.phase != CallPhase.connected ||
        _screenShareBusy) {
      return;
    }
    _screenShareBusy = true;
    try {
      // 1) Consentement MediaProjection Android D'ABORD. Sur
      //    Android 14+ (targetSdk 36), démarrer le service
      //    foreground mediaProjection avant ce consentement
      //    lève SecurityException (appop project_media absent)
      //    et tue l'app — crash vu sur téléphone, Build #100.
      //    requestCapturePermission stocke le jeton côté
      //    flutter_webrtc : setScreenShareEnabled le réutilise
      //    sans redemander. Refus = retour silencieux.
      // ignore: experimental_member_use
      final granted = await lk.Hardware.instance.requestCapturePermission();
      if (!granted) return;
      if (seq != _sessionSeq) return;
      // 2) Service foreground mediaProjection, maintenant que le
      //    consentement est accordé (obligatoire avant capture).
      final started =
          await _screenShareChannel.invokeMethod<bool>('start') ?? false;
      if (!started) {
        throw StateError('screen share foreground service refused');
      }
      _screenShareFgsRunning = true;
      // Laisse le service passer réellement au premier plan avant
      // la capture (démarrage Android asynchrone).
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (seq != _sessionSeq) {
        await _stopScreenShareFgs();
        return;
      }
      // 3) Piste écran LiveKit avec le jeton déjà accordé.
      await lp.setScreenShareEnabled(
        true,
        screenShareCaptureOptions: const lk.ScreenShareCaptureOptions(
          params: lk.VideoParametersPresets.screenShareH1080FPS15,
        ),
      );
      if (seq != _sessionSeq) {
        try {
          await lp.setScreenShareEnabled(false);
        } catch (_) {}
        await _stopScreenShareFgs();
        return;
      }
      state.value = state.value.copyWith(localScreenSharing: true);
      _syncRoomMediaTracks(seq);
    } catch (e) {
      await _stopScreenShareFgs();
      if (seq == _sessionSeq && state.value.localScreenSharing) {
        state.value = state.value.copyWith(localScreenSharing: false);
      }
      // Annulation Android par l'utilisateur : aucune erreur rouge.
      if (CallLogic.isScreenShareCancelledError(e)) return;
      if (seq == _sessionSeq && context.mounted) {
        _showSnack(context, AppSettings.instance.t('screenShareFailed'));
      }
    } finally {
      _screenShareBusy = false;
    }
  }

  /// Arrête le partage local : piste LiveKit d'abord, service
  /// foreground ensuite. Sûr à appeler même sans partage actif.
  Future<void> stopScreenShare() async {
    final lp = _room?.localParticipant;
    if (lp != null && state.value.localScreenSharing) {
      try {
        await lp.setScreenShareEnabled(false);
      } catch (_) {}
    }
    if (state.value.localScreenSharing) {
      state.value = state.value.copyWith(localScreenSharing: false);
    }
    await _stopScreenShareFgs();
    _syncRoomMediaTracks(_sessionSeq);
  }

  Future<void> _stopScreenShareFgs() async {
    if (!_screenShareFgsRunning) return;
    _screenShareFgsRunning = false;
    try {
      await _screenShareChannel.invokeMethod<bool>('stop');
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

  void _startLiveKitTokenPrefetch(String callId, int seq) {
    if (_prefetchCallId == callId && _prefetchSeq == seq) return;
    _prefetchCallId = callId;
    _prefetchSeq = seq;
    _prefetchFuture = _fetchLiveKitCredentials(callId, seq);
    unawaited(_preloadRoom(callId, seq));
  }

  /// Kreye room lan davans epi chofe koneksyon an
  /// (`prepareConnection`: DNS + TLS + pi bon edge) pandan
  /// sonri a, pou caller kou receiver. Echèk an silans:
  /// [_connectLiveKitRoom] kreye yon room fre si sa a pa la.
  Future<void> _preloadRoom(String callId, int seq) async {
    final creds = await _prefetchFuture;
    if (creds == null || seq != _sessionSeq) return;
    if (_room != null ||
        (_preloadedRoom != null &&
            _preloadedCallId == callId &&
            _preloadedSeq == seq)) {
      return;
    }
    // Ansyen room prechaje yon lòt sesyon: detwi l anvan
    // ranplase l, pou pa kite anyen pandye.
    final stale = _preloadedRoom;
    if (stale != null) {
      _preloadedRoom = null;
      _preloadedCallId = null;
      _preloadedSeq = null;
      unawaited(() async {
        try {
          await stale.disconnect();
        } catch (_) {}
        try {
          await stale.dispose();
        } catch (_) {}
      }());
    }
    final room = _buildRoom();
    _preloadedRoom = room;
    _preloadedCallId = callId;
    _preloadedSeq = seq;
    try {
      await room.prepareConnection(creds.url, creds.token);
    } catch (_) {}
  }

  /// Room apèl la ak konfig son pwen 5 la. Mòd odyo Android
  /// la se MODE_IN_COMMUNICATION pa defo SDK a
  /// (AudioSessionOptions.communication, jesyon otomatik
  /// LiveKit) — nou pa rele setAudioSessionOptions, sa ta
  /// pase an mòd manyèl epi kase jesyon otomatik la.
  lk.Room _buildRoom() {
    return lk.Room(
      roomOptions: lk.RoomOptions(
        adaptiveStream: CallAudioConfig.adaptiveStream,
        dynacast: CallAudioConfig.dynacast,
        defaultCameraCaptureOptions: lk.CameraCaptureOptions(
          cameraPosition: state.value.frontCamera
              ? lk.CameraPosition.front
              : lk.CameraPosition.back,
          params: lk.VideoParametersPresets.h720_169,
        ),
        defaultAudioCaptureOptions: const lk.AudioCaptureOptions(
          echoCancellation: CallAudioConfig.echoCancellation,
          noiseSuppression: CallAudioConfig.noiseSuppression,
          autoGainControl: CallAudioConfig.autoGainControl,
        ),
        defaultAudioPublishOptions: const lk.AudioPublishOptions(
          encoding: lk.AudioEncoding(
            maxBitrate: CallAudioConfig.speechBitrate,
          ),
          dtx: CallAudioConfig.dtx,
          red: CallAudioConfig.red,
        ),
      ),
    );
  }

  Future<LiveKitCredentials?> _fetchLiveKitCredentials(
    String callId,
    int seq,
  ) async {
    try {
      final res = await _client.functions
          .invoke('livekit-token', body: {'call_id': callId})
          .timeout(const Duration(seconds: 8));
      if (seq != _sessionSeq) return null;
      return CallLogic.parseLiveKitTokenResponse(res.data);
    } catch (_) {
      return null;
    }
  }

  Future<LiveKitCredentials?> _resolveLiveKitCredentials(
    String callId,
    int seq,
    LiveKitCredentials? prefetched,
  ) async {
    if (prefetched != null) return prefetched;
    if (_prefetchCallId == callId &&
        _prefetchSeq == seq &&
        _prefetchFuture != null) {
      final cached = await _prefetchFuture;
      if (seq != _sessionSeq) return null;
      if (cached != null) return cached;
    }
    return _fetchLiveKitCredentials(callId, seq);
  }

  Future<void> _connectLiveKitRoom({
    required int seq,
    required String callId,
    required String myId,
    LiveKitCredentials? prefetched,
  }) async {
    if (seq != _sessionSeq || _room != null || _joiningRoomSeq == seq) return;
    _joiningRoomSeq = seq;

    lk.Room? room;
    lk.EventsListener<lk.RoomEvent>? listener;
    try {
      final creds = await _resolveLiveKitCredentials(callId, seq, prefetched);
      if (seq != _sessionSeq) return;
      if (creds == null) {
        await _updateCallStatus(callId, 'failed', endedBy: myId);
        await _finishLocally(
          seq,
          reason: CallEndReason.connectionLost,
          autoCloseDelay: const Duration(milliseconds: 2000),
        );
        return;
      }

      // Libere sonri a an paralèl, san bloke koneksyon an:
      // li fini pandan room.connect la, anvan mikwo a.
      unawaited(_tones.stop());
      if (seq != _sessionSeq) return;

      final isVideo = state.value.callType == CallType.video;
      // Adopte room prechaje a (prepareConnection deja fèt
      // pandan sonri a) si li se pou apèl sa a; sinon fre.
      final adopted = _preloadedRoom;
      if (adopted != null &&
          _preloadedCallId == callId &&
          _preloadedSeq == seq) {
        room = adopted;
        _preloadedRoom = null;
        _preloadedCallId = null;
        _preloadedSeq = null;
      } else {
        room = _buildRoom();
      }

      listener = room.createListener();
      _attachRoomListeners(listener, seq, callId);

      await room
          .connect(
            creds.url,
            creds.token,
            connectOptions: const lk.ConnectOptions(autoSubscribe: true),
          )
          .timeout(const Duration(seconds: 15));

      if (seq != _sessionSeq) {
        await _disposeDetachedRoom(room, listener);
        return;
      }

      _room = room;
      _roomListener = listener;

      final lp = room.localParticipant;
      if (lp != null) {
        // Odyo anvan videyo: mikwo a pibliye an premye, epi
        // eta konekte a pa tann kamera a.
        await lp.setMicrophoneEnabled(!state.value.micMuted);
        if (seq != _sessionSeq) return;
      }

      unawaited(_applySpeakerRouting(seq));
      _syncRoomMediaTracks(seq);
      _evaluateLiveKitConnection(seq);

      // Videyo a apre odyo a, an background: LocalTrackPublished
      // senkronize tras yo lè li pare.
      if (lp != null && isVideo && !state.value.cameraOff) {
        unawaited(() async {
          // Itilizatè a ka koupe kamera a pandan n ap tann:
          // respekte chwa li a.
          if (seq != _sessionSeq || state.value.cameraOff) return;
          try {
            await lp.setCameraEnabled(
              true,
              cameraCaptureOptions: lk.CameraCaptureOptions(
                cameraPosition: state.value.frontCamera
                    ? lk.CameraPosition.front
                    : lk.CameraPosition.back,
                params: lk.VideoParametersPresets.h720_169,
              ),
            );
            if (seq == _sessionSeq) _syncRoomMediaTracks(seq);
          } catch (_) {
            if (seq == _sessionSeq) {
              state.value = state.value.copyWith(cameraOff: true);
            }
          }
        }());
      }
    } catch (_) {
      await _disposeDetachedRoom(room, listener);
      if (seq == _sessionSeq &&
          state.value.phase != CallPhase.ended &&
          state.value.phase != CallPhase.idle) {
        unawaited(_broadcastSignal('call-end', {
          'sender_id': myId,
          'status': 'failed',
        }));
        unawaited(_updateCallStatus(callId, 'failed', endedBy: myId));
        await _finishLocally(
          seq,
          reason: CallEndReason.connectionLost,
          autoCloseDelay: const Duration(milliseconds: 2000),
        );
      }
    } finally {
      if (_joiningRoomSeq == seq) {
        _joiningRoomSeq = null;
      }
    }
  }

  void _attachRoomListeners(
    lk.EventsListener<lk.RoomEvent> listener,
    int seq,
    String callId,
  ) {
    listener
      ..on<lk.ParticipantConnectedEvent>((_) {
        if (seq != _sessionSeq) return;
        _reconnectGraceTimer?.cancel();
        _reconnectGraceTimer = null;
        _syncRoomMediaTracks(seq);
        _evaluateLiveKitConnection(seq);
      })
      ..on<lk.TrackSubscribedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
        unawaited(_applySpeakerRouting(seq));
        _evaluateLiveKitConnection(seq);
      })
      ..on<lk.TrackUnsubscribedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
      })
      ..on<lk.TrackMutedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
      })
      ..on<lk.TrackUnmutedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
      })
      ..on<lk.LocalTrackPublishedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
      })
      ..on<lk.LocalTrackUnpublishedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
      })
      ..on<lk.ParticipantDisconnectedEvent>((_) {
        if (seq != _sessionSeq) return;
        _syncRoomMediaTracks(seq);
        final room = _room;
        if (room != null && room.remoteParticipants.isEmpty) {
          unawaited(_handleRemoteParticipantLeft(seq, callId));
        }
      })
      ..on<lk.RoomReconnectingEvent>((_) {
        if (seq != _sessionSeq) return;
        _scheduleReconnectGrace(seq);
      })
      ..on<lk.RoomReconnectedEvent>((_) {
        if (seq != _sessionSeq) return;
        _reconnectGraceTimer?.cancel();
        _reconnectGraceTimer = null;
        _syncRoomMediaTracks(seq);
        unawaited(_applySpeakerRouting(seq));
        _evaluateLiveKitConnection(seq);
      })
      ..on<lk.RoomDisconnectedEvent>((event) {
        if (seq != _sessionSeq) return;
        if (event.reason == lk.DisconnectReason.clientInitiated) return;
        if (state.value.phase == CallPhase.ended ||
            state.value.phase == CallPhase.idle) {
          return;
        }
        _onLiveKitFailed(seq);
      });
  }

  /// Wout odyo a aplike touswit; re-aplikasyon an apre
  /// 350 ms (WebRTC ka reset wout la nan demaraj) kouri an
  /// background — li pa bloke koneksyon an ankò.
  Future<void> _applySpeakerRouting(int seq) async {
    if (seq != _sessionSeq) return;
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(
        state.value.speakerOn,
      );
    } catch (_) {}
    unawaited(
        Future<void>.delayed(const Duration(milliseconds: 350)).then((_) async {
      if (seq != _sessionSeq) return;
      try {
        await lk.AudioManager.instance.setSpeakerOutputPreferred(
          state.value.speakerOn,
        );
      } catch (_) {}
    }));
  }

  static CallTrackSource _trackSourceOf(lk.TrackSource source) {
    switch (source) {
      case lk.TrackSource.camera:
        return CallTrackSource.camera;
      case lk.TrackSource.microphone:
        return CallTrackSource.microphone;
      case lk.TrackSource.screenShareVideo:
        return CallTrackSource.screenShareVideo;
      case lk.TrackSource.screenShareAudio:
        return CallTrackSource.screenShareAudio;
      case lk.TrackSource.unknown:
        return CallTrackSource.unknown;
    }
  }

  void _syncRoomMediaTracks(int seq) {
    final room = _room;
    if (room == null || seq != _sessionSeq) return;

    // Caméra et écran séparés par la source de chaque publication :
    // l'écran partagé ne remplace ni le PiP caméra ni
    // `hasRemoteVideo`, et la caméra coupée n'arrête pas l'écran.
    final lp = room.localParticipant;
    final localSelection = CallLogic.selectVideoTracks<lk.LocalVideoTrack>(
      lp == null
          ? const []
          : [
              for (final pub in lp.videoTrackPublications)
                if (pub.track is lk.LocalVideoTrack)
                  (
                    source: _trackSourceOf(pub.source),
                    muted: pub.muted ||
                        (pub.source == lk.TrackSource.camera &&
                            state.value.cameraOff),
                    subscribed: true,
                    track: pub.track as lk.LocalVideoTrack,
                  ),
            ],
    );

    var remoteSelection = const CallVideoTrackSelection<lk.RemoteVideoTrack>();
    for (final participant in room.remoteParticipants.values) {
      final selection = CallLogic.selectVideoTracks<lk.RemoteVideoTrack>([
        for (final pub in participant.videoTrackPublications)
          if (pub.track is lk.RemoteVideoTrack)
            (
              source: _trackSourceOf(pub.source),
              muted: pub.muted,
              subscribed: pub.subscribed,
              track: pub.track as lk.RemoteVideoTrack,
            ),
      ]);
      remoteSelection = CallVideoTrackSelection<lk.RemoteVideoTrack>(
        camera: remoteSelection.camera ?? selection.camera,
        screen: remoteSelection.screen ?? selection.screen,
      );
      if (remoteSelection.camera != null && remoteSelection.screen != null) {
        break;
      }
    }

    final nextLocal = localSelection.camera;
    final nextLocalScreen = localSelection.screen;
    final nextRemote = remoteSelection.camera;
    final nextRemoteScreen = remoteSelection.screen;

    final hasRemoteVideo = nextRemote != null;
    final remoteScreenSharing = nextRemoteScreen != null;
    // Pendant le démarrage, l'état posé par _startScreenShare fait
    // foi ; ensuite, la piste publiée est la vérité (arrêt depuis
    // l'interface système Android = piste retirée = partage fini).
    final localScreenSharing = _screenShareBusy
        ? state.value.localScreenSharing
        : nextLocalScreen != null;
    final localShareEnded =
        state.value.localScreenSharing && !localScreenSharing;

    final changed = !identical(_localVideoTrack, nextLocal) ||
        !identical(_remoteVideoTrack, nextRemote) ||
        !identical(_localScreenTrack, nextLocalScreen) ||
        !identical(_remoteScreenTrack, nextRemoteScreen) ||
        state.value.hasRemoteVideo != hasRemoteVideo ||
        state.value.localScreenSharing != localScreenSharing ||
        state.value.remoteScreenSharing != remoteScreenSharing;

    _localVideoTrack = nextLocal;
    _remoteVideoTrack = nextRemote;
    _localScreenTrack = nextLocalScreen;
    _remoteScreenTrack = nextRemoteScreen;
    if (state.value.hasRemoteVideo != hasRemoteVideo ||
        state.value.localScreenSharing != localScreenSharing ||
        state.value.remoteScreenSharing != remoteScreenSharing) {
      state.value = state.value.copyWith(
        hasRemoteVideo: hasRemoteVideo,
        localScreenSharing: localScreenSharing,
        remoteScreenSharing: remoteScreenSharing,
      );
    }
    if (localShareEnded) {
      unawaited(_stopScreenShareFgs());
    }
    if (changed) {
      mediaVersion.value++;
    }
  }

  void _evaluateLiveKitConnection(int seq) {
    final room = _room;
    if (room == null || seq != _sessionSeq) return;
    final ready = CallLogic.isLiveKitCallConnected(
      roomConnected: room.connectionState == lk.ConnectionState.connected,
      hasRemoteParticipant: room.remoteParticipants.isNotEmpty,
    );
    if (ready) {
      _onLiveKitConnected(seq);
    }
  }

  Future<void> _handleRemoteParticipantLeft(int seq, String callId) async {
    if (seq != _sessionSeq ||
        state.value.phase == CallPhase.ended ||
        state.value.phase == CallPhase.idle) {
      return;
    }

    final myId = AuthService.instance.currentUser?.id;
    final wasConnected = _connectedAt != null;

    // Laisse une courte fenêtre aux signaux Broadcast/DB déjà en transit pour conserver la raison exacte.
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (seq != _sessionSeq ||
        state.value.phase == CallPhase.ended ||
        state.value.phase == CallPhase.idle) {
      return;
    }

    try {
      final rows = await _client
          .from('calls')
          .select()
          .eq('id', callId)
          .limit(1);
      if (seq != _sessionSeq) return;
      if (rows.isNotEmpty) {
        final row = CallLogic.asStringMap(rows.first);
        final status = row?['status']?.toString();
        if (CallLogic.isTerminalStatus(status)) {
          await _onRemoteCallUpdated(seq, row!);
          return;
        }
      }
    } catch (_) {}

    if (seq != _sessionSeq) return;
    if (myId != null) {
      unawaited(_updateCallStatus(callId, 'ended', endedBy: myId));
    }
    await _finishLocally(
      seq,
      reason: wasConnected ? CallEndReason.hangup : CallEndReason.connectionLost,
      autoCloseDelay: const Duration(milliseconds: 1600),
    );
  }

  void _scheduleReconnectGrace(int seq) {
    _reconnectGraceTimer?.cancel();
    _reconnectGraceTimer = Timer(CallLogic.reconnectGrace, () {
      if (seq == _sessionSeq &&
          (state.value.phase == CallPhase.connected ||
              state.value.phase == CallPhase.connecting)) {
        _onLiveKitFailed(seq);
      }
    });
  }

  void _onLiveKitConnected(int seq) {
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
    _reconnectGraceTimer?.cancel();
    _reconnectGraceTimer = null;
    _connectedAt = DateTime.now();

    state.value = state.value.copyWith(
      phase: CallPhase.connected,
      duration: Duration.zero,
    );

    unawaited(_applySpeakerRouting(seq));

    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (seq != _sessionSeq || _connectedAt == null) return;
      state.value = state.value.copyWith(
        duration: DateTime.now().difference(_connectedAt!),
      );
    });
  }

  void _onLiveKitFailed(int seq) {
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
    // Évite de fermer/recréer un canal Broadcast déjà vivant sur la même session.
    if (_signalChannel != null &&
        _signalChannelCallId == callId &&
        _signalChannelSeq == seq) {
      return;
    }

    final prev = _signalChannel;
    _signalChannel = null;
    _signalChannelCallId = null;
    _signalChannelSeq = null;
    if (prev != null) {
      try {
        await _client.removeChannel(prev);
      } catch (_) {}
    }
    if (seq != _sessionSeq) return;

    final channel = _client.channel('km-call-sig-$callId');
    channel.onBroadcast(
      event: 'call-accept',
      callback: (raw) {
        if (seq != _sessionSeq) return;
        final data = CallLogic.asStringMap(raw['payload']) ??
            CallLogic.asStringMap(raw);
        if (data == null || data['sender_id'] == myId) return;
        unawaited(_onRemoteCallUpdated(seq, {
          ...(_activeCallRow ?? const <String, dynamic>{}),
          'id': callId,
          'status': 'accepted',
          if (data['answered_at'] != null) 'answered_at': data['answered_at'],
        }));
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
    _signalChannelCallId = callId;
    _signalChannelSeq = seq;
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
      // Libere ringback la an paralèl: koneksyon an demare
      // touswit, stop() fini pandan room.connect la.
      unawaited(_tones.stop());
      _ringTimeoutTimer?.cancel();
      _ringTimeoutTimer = null;
      if (seq != _sessionSeq) return;

      if (state.value.phase != CallPhase.connected &&
          state.value.phase != CallPhase.ended) {
        state.value = state.value.copyWith(phase: CallPhase.connecting);
      }

      if (callId != null && myId != null) {
        _connectingTimer ??= _buildConnectingTimer(seq, callId, myId);
        unawaited(_connectLiveKitRoom(seq: seq, callId: callId, myId: myId));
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
      if (CallLogic.isTerminalStatus(status) || status == 'accepted') {
        await _onRemoteCallUpdated(seq, row);
      }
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
        final peer = state.value.peer;
        if (peer != null) {
          unawaited(ChatService.instance.sendMissedCall(
            otherId: peer.id,
            video: state.value.callType == CallType.video,
            callId: callId,
          ).catchError((_) {}));
        }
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

  Timer _buildConnectingTimer(int seq, String callId, String myId) {
    return Timer(CallLogic.connectingTimeout, () {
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

  void _startConnectingTimeout(int seq, String callId, String myId) {
    _connectingTimer?.cancel();
    _connectingTimer = _buildConnectingTimer(seq, callId, myId);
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

    // Fin d'appel = fin du partage d'écran et de son service
    // foreground, quelle que soit la raison de la fin.
    _screenShareBusy = false;
    await _stopScreenShareFgs();
    await _tones.stop();
    _ringTimeoutTimer?.cancel();
    _ringTimeoutTimer = null;
    _connectingTimer?.cancel();
    _connectingTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _reconnectGraceTimer?.cancel();
    _reconnectGraceTimer = null;
    _autoCloseTimer?.cancel();
    _autoCloseTimer = null;

    _busyAnswering = false;
    _joiningRoomSeq = null;
    _activeCallId = null;
    _activeCallRow = null;
    _connectedAt = null;
    _prefetchCallId = null;
    _prefetchSeq = null;
    _prefetchFuture = null;

    final updateCh = _callUpdateChannel;
    _callUpdateChannel = null;
    if (updateCh != null) {
      unawaited(_client.removeChannel(updateCh).catchError((_) => ''));
    }
    final sigCh = _signalChannel;
    _signalChannel = null;
    _signalChannelCallId = null;
    _signalChannelSeq = null;
    if (sigCh != null) {
      unawaited(_client.removeChannel(sigCh).catchError((_) => ''));
    }

    await _disposeLiveKitResources();

    if (autoCloseDelay <= Duration.zero) {
      _closeCallPage();
      state.value = const CallStateSnapshot.idle();
    } else {
      state.value = state.value.copyWith(
        phase: CallPhase.ended,
        endReason: reason,
        localScreenSharing: false,
        remoteScreenSharing: false,
      );
      _autoCloseTimer = Timer(autoCloseDelay, () {
        _closeCallPage();
        state.value = const CallStateSnapshot.idle();
      });
    }
  }

  Future<void> _disposeDetachedRoom(
    lk.Room? room,
    lk.EventsListener<lk.RoomEvent>? listener,
  ) async {
    // Room jamais devenue active : aucun partage ne doit survivre.
    await _stopScreenShareFgs();
    if (listener != null) {
      try {
        await listener.dispose();
      } catch (_) {}
    }
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }
  }

  Future<void> _disposeLiveKitResources() async {
    _localVideoTrack = null;
    _remoteVideoTrack = null;
    _localScreenTrack = null;
    _remoteScreenTrack = null;
    await _stopScreenShareFgs();
    mediaVersion.value++;

    final listener = _roomListener;
    _roomListener = null;
    final room = _room;
    _room = null;
    // Room prechaje ki pa janm adopte (refi, timeout, busy):
    // detwi l pou prepareConnection pa kite anyen pandye.
    final preloaded = _preloadedRoom;
    _preloadedRoom = null;
    _preloadedCallId = null;
    _preloadedSeq = null;
    if (preloaded != null && !identical(preloaded, room)) {
      try {
        await preloaded.disconnect();
      } catch (_) {}
      try {
        await preloaded.dispose();
      } catch (_) {}
    }

    if (listener != null) {
      try {
        await listener.dispose();
      } catch (_) {}
    }
    if (room != null) {
      try {
        await room.disconnect();
      } catch (_) {}
      try {
        await room.dispose();
      } catch (_) {}
    }
    try {
      await lk.AudioManager.instance.setSpeakerOutputPreferred(false);
    } catch (_) {}
  }

  void _openCallPage() {
    callMinimized.value = false;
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
    callMinimized.value = false;
    final route = _callRoute;
    _callRoute = null;
    _callPageOpen = false;
    final nav = navigatorKey.currentState;
    if (nav != null && route != null && route.isActive) {
      nav.removeRoute(route);
    }
    // Pa gen fallback pop: si wout apèl la pa aktif ankò, nou pa
    // fèmen paj ki anlè a (li ka yon dialog, yon chat, oswa rasin
    // lan) — se te yon kòz ekran nwa (rapò B9).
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
    await safeShowDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(t('permissionTitle')),
        content: Text(
          requireVideo ? t('permissionBodyVideo') : t('permissionBodyAudio'),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(ctx),
            child: Text(t('cancel')),
          ),
          if (permanentlyDenied)
            FilledButton(
              onPressed: () {
                if (!safePop(ctx)) return;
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
