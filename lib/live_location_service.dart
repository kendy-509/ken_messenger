import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'chat_service.dart';
import 'ken_log.dart';
import 'location_message.dart';

/// Vag 1 #15 — Pozisyon an dirèk: sèvis singleton an.
///
/// Koule a: start() kreye liy `live_locations` la sou sèvè a,
/// voye mesaj 'live_location' la (ChatService), apre GPS la
/// (distanceFilter 10 m) mete liy la ajou ak throttle 6 s.
/// stop() make is_active=false epi koupe stream/timer yo;
/// yon timer otomatik kanpe pataj la lè expires_at rive.
/// Eta aktif pa diskisyon an ekspoze pou banner/countdown
/// chat_page la (kowòdonatè a branche l).
///
/// Sekirite: se sèvè a (RLS) ki deside ki moun ki wè liy la
/// (patisipan diskisyon an sèlman). Admin pa gen aksè espesyal.

/// Rezon yon pataj dirèk kanpe.
enum LiveStopReason { manual, expired, logout, replaced }

/// Erè pozisyon ak mesaj pare pou montre moun lan (tradwi).
class LocationException implements Exception {
  const LocationException(this.message, {this.openSettings = false});

  /// Mesaj tradwi pare pou UI a.
  final String message;

  /// True si bouton « Ouvrir les réglages GPS » dwe parèt.
  final bool openSettings;

  @override
  String toString() => message;
}

/// Eta yon pataj dirèk mwen aktif nan yon diskisyon.
class LiveLocationState {
  const LiveLocationState({
    required this.conversationId,
    required this.liveId,
    required this.lat,
    required this.lng,
    required this.accuracy,
    required this.expiresAt,
  });

  final String conversationId;
  final String liveId;
  final double lat;
  final double lng;
  final double accuracy;
  final DateTime expiresAt;

  bool isExpiredAt(DateTime now) => !expiresAt.isAfter(now);
  Duration remainingAt(DateTime now) {
    final left = expiresAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  LiveLocationState copyWith({double? lat, double? lng, double? accuracy}) =>
      LiveLocationState(
        conversationId: conversationId,
        liveId: liveId,
        lat: lat ?? this.lat,
        lng: lng ?? this.lng,
        accuracy: accuracy ?? this.accuracy,
        expiresAt: expiresAt,
      );
}

class _ActiveShare {
  _ActiveShare(this.state);

  LiveLocationState state;
  StreamSubscription<Position>? gpsSub;
  Timer? expireTimer;
  DateTime? lastSentAt;
  bool stopping = false;
}

class LiveLocationService {
  LiveLocationService._();
  static final LiveLocationService instance = LiveLocationService._();

  /// Throttle mizajou sèvè yo: omwen 6 segond ant de update
  /// (GPS la deja filtre a 10 m; sa pwoteje rezo/batri a).
  static const Duration updateThrottle = Duration(seconds: 6);

  /// Distans minimòm ant de pwen GPS (mèt).
  static const int gpsDistanceFilterMeters = 10;

  SupabaseClient get _client => Supabase.instance.client;

  final Map<String, _ActiveShare> _active = {};

  /// Eta tout pataj mwen aktif yo, pa conversationId.
  /// Banner chat_page la koute sa a (ValueListenableBuilder).
  final ValueNotifier<Map<String, LiveLocationState>> activeShares =
      ValueNotifier<Map<String, LiveLocationState>>(const {});

  /// Pataj aktif mwen nan diskisyon sa a, oswa null.
  LiveLocationState? stateFor(String conversationId) =>
      _active[conversationId]?.state;

  bool isSharingIn(String conversationId) =>
      _active.containsKey(conversationId);

  void _publish() {
    activeShares.value = {
      for (final entry in _active.entries) entry.key: entry.value.state,
    };
  }

  // ------------------------------------------------------------------
  // Pèmisyon + GPS
  // ------------------------------------------------------------------

  /// Verifye GPS + pèmisyon, mande pèmisyon an si nesesè.
  /// Voye [LocationException] ak mesaj tradwi si bloke.
  Future<void> ensurePermission() async {
    final t = AppSettings.instance.t;
    final serviceOn = await Geolocator.isLocationServiceEnabled();
    if (!serviceOn) {
      throw LocationException(t('gpsOff'), openSettings: true);
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.deniedForever) {
      throw LocationException(
        t('locationPermissionDenied'),
        openSettings: true,
      );
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.unableToDetermine) {
      throw LocationException(t('locationPermissionDenied'));
    }
  }

  /// Louvri réglages GPS telefòn lan (bouton erè a).
  Future<void> openGpsSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (e) {
      logError('liveLocationOpenSettings', e);
    }
  }

  /// Pozisyon aktyèl la (yon sèl lekti, presizyon wo).
  Future<Position> currentPosition() async {
    await ensurePermission();
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
    } on LocationException {
      rethrow;
    } catch (e) {
      logError('liveLocationCurrent', e);
      throw LocationException(AppSettings.instance.t('locationFailed'));
    }
  }

  // ------------------------------------------------------------------
  // Kòmanse / kanpe
  // ------------------------------------------------------------------

  /// Kòmanse pataj dirèk la nan diskisyon an pou [duration]
  /// (15 min / 1 h / 8 h). Kreye liy sèvè a, voye mesaj la,
  /// kòmanse stream GPS la. Si yon pataj deja aktif nan menm
  /// diskisyon an, ansyen an kanpe anvan (yon sèl pa diskisyon).
  Future<LiveLocationState> start({
    required String conversationId,
    required Duration duration,
  }) async {
    final uid = ChatService.instance.myId;
    if (uid == null) {
      throw LocationException(AppSettings.instance.t('notSignedIn'));
    }
    final position = await currentPosition();
    if (!validCoordinates(position.latitude, position.longitude)) {
      throw LocationException(AppSettings.instance.t('locationFailed'));
    }
    if (_active.containsKey(conversationId)) {
      await stop(conversationId, reason: LiveStopReason.replaced);
    }
    final expiresAt = DateTime.now().add(duration);
    Map<String, dynamic> row;
    try {
      row = await _client
          .from('live_locations')
          .insert({
            'conversation_id': conversationId,
            'sender_id': uid,
            'lat': position.latitude,
            'lng': position.longitude,
            'accuracy': position.accuracy,
            'is_active': true,
            'expires_at': expiresAt.toUtc().toIso8601String(),
          })
          .select()
          .single()
          .timeout(const Duration(seconds: 20));
    } catch (e) {
      logError('liveLocationStart', e);
      throw LocationException(AppSettings.instance.t('locationFailed'));
    }
    final liveId = row['id'].toString();
    final state = LiveLocationState(
      conversationId: conversationId,
      liveId: liveId,
      lat: position.latitude,
      lng: position.longitude,
      accuracy: position.accuracy,
      expiresAt: expiresAt,
    );
    final share = _ActiveShare(state)..lastSentAt = DateTime.now();
    _active[conversationId] = share;
    _publish();
    try {
      await ChatService.instance.sendLiveLocation(
        conversationId,
        liveId: liveId,
        lat: position.latitude,
        lng: position.longitude,
        accuracy: position.accuracy,
        expiresAt: expiresAt,
      );
    } catch (e) {
      // Mesaj la pa pati: pa kite yon pataj fantom sou sèvè a.
      logError('liveLocationMessage', e);
      await stop(conversationId, reason: LiveStopReason.manual);
      throw LocationException(AppSettings.instance.t('locationFailed'));
    }
    share.expireTimer = Timer(duration, () {
      unawaited(stop(conversationId, reason: LiveStopReason.expired));
    });
    share.gpsSub =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: gpsDistanceFilterMeters,
          ),
        ).listen(
          (pos) => unawaited(_onPosition(conversationId, pos)),
          onError: (Object e) => logError('liveLocationGpsStream', e),
        );
    return state;
  }

  Future<void> _onPosition(String conversationId, Position pos) async {
    final share = _active[conversationId];
    if (share == null || share.stopping) return;
    if (!validCoordinates(pos.latitude, pos.longitude)) return;
    if (share.state.isExpiredAt(DateTime.now())) {
      await stop(conversationId, reason: LiveStopReason.expired);
      return;
    }
    // Eta lokal la toujou ajou (banner a); sèvè a throttle 6 s.
    share.state = share.state.copyWith(
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
    );
    _publish();
    final now = DateTime.now();
    final last = share.lastSentAt;
    if (last != null && now.difference(last) < updateThrottle) return;
    share.lastSentAt = now;
    try {
      await _client
          .from('live_locations')
          .update({
            'lat': pos.latitude,
            'lng': pos.longitude,
            'accuracy': pos.accuracy,
          })
          .eq('id', share.state.liveId)
          .eq('is_active', true)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      // Rezo fèb: pwochen pwen GPS la re-eseye; pataj la rete.
      logError('liveLocationUpdate', e);
      share.lastSentAt = null;
    }
  }

  /// Kanpe pataj la nan diskisyon an: is_active=false sou
  /// sèvè a + koupe GPS/timer. San erè si pa t gen pataj.
  Future<void> stop(
    String conversationId, {
    LiveStopReason reason = LiveStopReason.manual,
  }) async {
    final share = _active.remove(conversationId);
    if (share == null) return;
    share.stopping = true;
    share.expireTimer?.cancel();
    await share.gpsSub?.cancel();
    _publish();
    try {
      await _client
          .from('live_locations')
          .update({'is_active': false})
          .eq('id', share.state.liveId)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      // Menm si update la echwe (san net), expires_at sèvè a
      // kanpe pataj la kanmenm; UI lòt la wè « Partage terminé ».
      logError('liveLocationStop', e);
    }
  }

  /// Kanpe tout pataj yo (dekoneksyon / fèmen kont).
  /// Kowòdonatè a dwe rele l anvan logout la.
  Future<void> stopAll({LiveStopReason reason = LiveStopReason.logout}) async {
    for (final conversationId in List<String>.from(_active.keys)) {
      await stop(conversationId, reason: reason);
    }
  }

  // ------------------------------------------------------------------
  // Lektire lòt moun lan (bul / viewer)
  // ------------------------------------------------------------------

  /// Stream liy live la (realtime Supabase): chak mizajou
  /// pozisyon lòt moun lan rive isit la. RLS la pwoteje l.
  Stream<Map<String, dynamic>?> watchLive(String liveId) {
    return _client
        .from('live_locations')
        .stream(primaryKey: ['id'])
        .eq('id', liveId)
        .map((rows) => rows.isEmpty ? null : rows.first);
  }

  /// Yon sèl lekti liy live la (fallback si realtime la poko la).
  Future<Map<String, dynamic>?> fetchLive(String liveId) async {
    try {
      final rows = await _client
          .from('live_locations')
          .select()
          .eq('id', liveId)
          .limit(1)
          .timeout(const Duration(seconds: 15));
      return rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
    } catch (e) {
      logError('liveLocationFetch', e);
      return null;
    }
  }
}
