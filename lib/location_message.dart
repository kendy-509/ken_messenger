import 'dart:convert';

/// Vag 1 #15 — Localisation: payload pi mesaj pozisyon yo.
///
/// De kind mesaj: 'location' (pozisyon fiks) ak 'live_location'
/// (pozisyon an dirèk). Body a se JSON:
///   {v:1, lat, lng, accuracy, liveId?, expiresAt?}
/// - lat/lng: degre (WGS84), accuracy: mèt (0 = enkoni).
/// - liveId: id liy `live_locations` la (sèlman pou live).
/// - expiresAt: ISO8601 UTC, lè pataj dirèk la fini (sèlman live).
///
/// Fichye sa a PI: okenn Flutter, okenn Supabase, okenn rezo.
/// Tout lojik dat/countdown/expire la isit la pou tès yo kouvri l.

/// Kind mesaj pozisyon fiks la.
const String locationKind = 'location';

/// Kind mesaj pozisyon an dirèk la.
const String liveLocationKind = 'live_location';

/// Èske kind sa a se yon mesaj pozisyon (fiks oswa dirèk)?
bool isLocationKind(String kind) =>
    kind == locationKind || kind == liveLocationKind;

/// Dire pataj dirèk yo moun lan ka chwazi (15 min / 1 h / 8 h).
const List<Duration> liveLocationDurations = [
  Duration(minutes: 15),
  Duration(hours: 1),
  Duration(hours: 8),
];

/// Payload yon mesaj pozisyon, decode apati body JSON lan.
class LocationPayload {
  const LocationPayload({
    required this.lat,
    required this.lng,
    this.accuracy = 0,
    this.liveId,
    this.expiresAt,
  });

  final double lat;
  final double lng;

  /// Presizyon GPS an mèt; 0 = enkoni (pa montre sèk la).
  final double accuracy;

  /// Id liy live_locations la; null pou pozisyon fiks.
  final String? liveId;

  /// Fen pataj dirèk la; null pou pozisyon fiks.
  final DateTime? expiresAt;

  bool get isLive => liveId != null && liveId!.isNotEmpty;

  /// Èske pataj dirèk la fini deja (pa dat payload la)?
  /// Pozisyon fiks pa janm ekspire.
  bool isExpiredAt(DateTime now) =>
      expiresAt != null && !expiresAt!.isAfter(now);

  /// Tan ki rete anvan fen pataj la; Duration.zero si fini.
  Duration remainingAt(DateTime now) {
    final end = expiresAt;
    if (end == null) return Duration.zero;
    final left = end.difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Snapshot fiks la (pou transfere yon live: pozisyon an
  /// rete, men pataj dirèk la pa transfere bay lòt moun).
  LocationPayload asFixedSnapshot() =>
      LocationPayload(lat: lat, lng: lng, accuracy: accuracy);

  LocationPayload copyWith({
    double? lat,
    double? lng,
    double? accuracy,
    String? liveId,
    DateTime? expiresAt,
  }) => LocationPayload(
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    accuracy: accuracy ?? this.accuracy,
    liveId: liveId ?? this.liveId,
    expiresAt: expiresAt ?? this.expiresAt,
  );

  @override
  bool operator ==(Object other) =>
      other is LocationPayload &&
      other.lat == lat &&
      other.lng == lng &&
      other.accuracy == accuracy &&
      other.liveId == liveId &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode => Object.hash(lat, lng, accuracy, liveId, expiresAt);

  @override
  String toString() =>
      'LocationPayload($lat, $lng, ±$accuracy m, liveId: $liveId, '
      'expiresAt: $expiresAt)';
}

/// Kowòdone yo valab? lat [-90, 90], lng [-180, 180], fini.
bool validCoordinates(double lat, double lng) =>
    lat.isFinite &&
    lng.isFinite &&
    lat >= -90 &&
    lat <= 90 &&
    lng >= -180 &&
    lng <= 180;

/// Kode payload la nan body mesaj la (JSON v1).
String encodeLocationPayload(LocationPayload payload) => jsonEncode({
  'v': 1,
  'lat': payload.lat,
  'lng': payload.lng,
  'accuracy': payload.accuracy,
  if (payload.liveId != null && payload.liveId!.isNotEmpty)
    'liveId': payload.liveId,
  if (payload.expiresAt != null)
    'expiresAt': payload.expiresAt!.toUtc().toIso8601String(),
});

/// Decode body a; null si se pa yon payload pozisyon valab
/// (JSON kase, kowòdone deyò limit, elatriye). Pa janm voye erè.
LocationPayload? decodeLocationPayload(String body) {
  try {
    final raw = jsonDecode(body);
    if (raw is! Map) return null;
    final lat = (raw['lat'] as num?)?.toDouble();
    final lng = (raw['lng'] as num?)?.toDouble();
    if (lat == null || lng == null || !validCoordinates(lat, lng)) {
      return null;
    }
    var accuracy = (raw['accuracy'] as num?)?.toDouble() ?? 0;
    if (!accuracy.isFinite || accuracy < 0) accuracy = 0;
    final liveId = raw['liveId']?.toString();
    DateTime? expiresAt;
    final rawExpiry = raw['expiresAt']?.toString();
    if (rawExpiry != null && rawExpiry.isNotEmpty) {
      expiresAt = DateTime.tryParse(rawExpiry)?.toLocal();
    }
    return LocationPayload(
      lat: lat,
      lng: lng,
      accuracy: accuracy,
      liveId: (liveId == null || liveId.isEmpty) ? null : liveId,
      expiresAt: expiresAt,
    );
  } catch (_) {
    return null;
  }
}

/// Minut ki rete yo pou badge « En direct · {n} min » la:
/// toujou awondi anlè (14 min 10 s rete = 15 min parèt),
/// 0 si pataj la fini.
int liveRemainingMinutes(DateTime? expiresAt, DateTime now) {
  if (expiresAt == null) return 0;
  final left = expiresAt.difference(now);
  if (left <= Duration.zero) return 0;
  return (left.inSeconds + 59) ~/ 60;
}

/// Fòma kowòdone yo pou fallback tèks la (si kat la pa chaje):
/// « 18.54250, -72.33880 ».
String formatCoordinates(double lat, double lng) =>
    '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';

/// Lyen geo: pou « Ouvrir dans Maps » (app kat telefòn lan).
String geoUri(double lat, double lng) => 'geo:$lat,$lng?q=$lat,$lng';
