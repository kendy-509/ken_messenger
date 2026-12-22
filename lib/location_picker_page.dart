import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'chat_service.dart';
import 'live_location_service.dart';
import 'location_message.dart';

/// Vag 1 #15 — Localisation: paj chwa a, bul mesaj la ak
/// viewer plen ekran an. Kat OpenStreetMap (flutter_map),
/// okenn kle API. Kowòdonatè a branche bouton + la sou
/// [LocationPickerPage], bul la sou [LocationBubble], epi
/// banner a sou LiveLocationService.activeShares.

const Color _blue = Color(0xFF2F7CF6);
const Color _green = Color(0xFF22C55E);

bool get _dark => AppSettings.instance.dark.value;
Color get _bg => _dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9);
Color get _fg => _dark ? Colors.white : const Color(0xFF111114);
Color get _sub => _dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
Color get _bar => _dark ? const Color(0xFF141417) : Colors.white;
Color get _field => _dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);

String _t(String key) => AppSettings.instance.t(key);

/// Louvri paj chwa pozisyon an pou diskisyon an.
/// Retounen true si yon pozisyon (fiks oswa dirèk) voye.
Future<bool> openLocationPicker(
  BuildContext context, {
  required String conversationId,
}) async {
  final sent = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => LocationPickerPage(conversationId: conversationId),
    ),
  );
  return sent ?? false;
}

// ---------------------------------------------------------------------------
// Kat OSM pataje (picker + bul + viewer)
// ---------------------------------------------------------------------------

/// Kat OpenStreetMap ak pwen k ap bat, sèk presizyon ak
/// atribisyon. Si tiles yo pa chaje (san net), yon fon
/// shimmer + kowòdone yo parèt nan plas kat vid la.
class OsmLocationMap extends StatefulWidget {
  const OsmLocationMap({
    super.key,
    required this.lat,
    required this.lng,
    this.accuracy = 0,
    this.zoom = 16,
    this.interactive = true,
    this.avatarUrl,
    this.avatarLabel,
    this.live = false,
  });

  final double lat;
  final double lng;
  final double accuracy;
  final double zoom;
  final bool interactive;

  /// Foto pwofil moun ki pataje a (marker won); null = pwen ble.
  final String? avatarUrl;

  /// Inisyal/non kout nan marker a si pa gen foto.
  final String? avatarLabel;

  /// True: pwen an bat (pataj dirèk aktif).
  final bool live;

  @override
  State<OsmLocationMap> createState() => _OsmLocationMapState();
}

class _OsmLocationMapState extends State<OsmLocationMap>
    with SingleTickerProviderStateMixin {
  final MapController _map = MapController();
  late final AnimationController _pulse;
  bool _tilesFailed = false;
  bool _tilesLoaded = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void didUpdateWidget(OsmLocationMap old) {
    super.didUpdateWidget(old);
    if (old.lat != widget.lat || old.lng != widget.lng) {
      // Pozisyon dirèk la bouje: kat la swiv li dousman.
      try {
        _map.move(LatLng(widget.lat, widget.lng), _map.camera.zoom);
      } catch (_) {
        // Kat la poko pare: initialCenter a ap pran relè a.
      }
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _map.dispose();
    super.dispose();
  }

  Widget _marker() {
    final label = widget.avatarLabel?.trim() ?? '';
    final core = widget.avatarUrl != null && widget.avatarUrl!.isNotEmpty
        ? ClipOval(
            child: Image.network(
              widget.avatarUrl!,
              width: 40,
              height: 40,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _dot(label),
            ),
          )
        : _dot(label);
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = widget.live ? _pulse.value : 0.0;
        return Stack(
          alignment: Alignment.center,
          children: [
            if (widget.live)
              Container(
                width: 44 + 30 * t,
                height: 44 + 30 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _blue.withValues(alpha: 0.28 * (1 - t)),
                ),
              ),
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.25),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: child,
            ),
          ],
        );
      },
      child: core,
    );
  }

  Widget _dot(String label) => Container(
    width: 40,
    height: 40,
    decoration: const BoxDecoration(shape: BoxShape.circle, color: _blue),
    alignment: Alignment.center,
    child: label.isEmpty
        ? const Icon(Icons.location_on, color: Colors.white, size: 22)
        : Text(
            label.characters.first.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
  );

  @override
  Widget build(BuildContext context) {
    final point = LatLng(widget.lat, widget.lng);
    return Stack(
      fit: StackFit.expand,
      children: [
        // Fon shimmer/coords anba kat la: si tiles yo pa janm
        // chaje, moun lan wè kowòdone yo, pa yon vid gri.
        _MapFallback(lat: widget.lat, lng: widget.lng),
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: point,
            initialZoom: widget.zoom,
            minZoom: 3,
            maxZoom: 19,
            backgroundColor: Colors.transparent,
            interactionOptions: InteractionOptions(
              flags: widget.interactive
                  ? InteractiveFlag.all & ~InteractiveFlag.rotate
                  : InteractiveFlag.none,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.kendy.ken_messenger',
              tileBuilder: (context, tile, _) {
                if (!_tilesLoaded) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && !_tilesLoaded) {
                      setState(() => _tilesLoaded = true);
                    }
                  });
                }
                return tile;
              },
              errorTileCallback: (_, __, ___) {
                if (mounted && !_tilesFailed) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _tilesFailed = true);
                  });
                }
              },
            ),
            if (widget.accuracy > 0)
              CircleLayer(
                circles: [
                  CircleMarker(
                    point: point,
                    radius: widget.accuracy,
                    useRadiusInMeter: true,
                    color: _blue.withValues(alpha: 0.16),
                    borderColor: _blue.withValues(alpha: 0.45),
                    borderStrokeWidth: 1.2,
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                Marker(point: point, width: 76, height: 76, child: _marker()),
              ],
            ),
          ],
        ),
        if (_tilesFailed && !_tilesLoaded)
          Positioned(
            left: 10,
            bottom: 10,
            child: _chip(
              Icons.cloud_off_outlined,
              formatCoordinates(widget.lat, widget.lng),
            ),
          ),
        Positioned(
          right: 8,
          bottom: 6,
          child: Text(
            _t('mapAttribution'),
            style: TextStyle(
              fontSize: 10,
              color: Colors.black.withValues(alpha: 0.55),
              shadows: const [Shadow(color: Colors.white, blurRadius: 3)],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(IconData icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: Colors.white),
        const SizedBox(width: 5),
        Text(text, style: const TextStyle(color: Colors.white, fontSize: 11.5)),
      ],
    ),
  );
}

/// Fon anba kat la: gradyan + kowòdone, parèt sèlman si
/// tiles OSM yo pa chaje (san net / sèvè tiles an panne).
class _MapFallback extends StatelessWidget {
  const _MapFallback({required this.lat, required this.lng});

  final double lat;
  final double lng;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFDCE9F7), Color(0xFFEFF5EC)],
        ),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.map_outlined, size: 34, color: _blue),
          const SizedBox(height: 6),
          Text(
            formatCoordinates(lat, lng),
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Color(0xFF33506E),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Paj chwa a (bouton + nan chat la)
// ---------------------------------------------------------------------------

/// Paj « Localisation »: kat la anlè, 2 chwa anba —
/// Position actuelle / Position en direct (15 min/1 h/8 h).
class LocationPickerPage extends StatefulWidget {
  const LocationPickerPage({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<LocationPickerPage> createState() => _LocationPickerPageState();
}

class _LocationPickerPageState extends State<LocationPickerPage> {
  Position? _position;
  String? _error;
  bool _errorOpensSettings = false;
  bool _loading = true;
  bool _sending = false;
  bool _liveChoice = false;
  Duration _duration = liveLocationDurations.first;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _errorOpensSettings = false;
    });
    try {
      final pos = await LiveLocationService.instance.currentPosition();
      if (!mounted) return;
      setState(() {
        _position = pos;
        _loading = false;
      });
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _errorOpensSettings = e.openSettings;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = _t('locationFailed');
        _loading = false;
      });
    }
  }

  Future<void> _send() async {
    final pos = _position;
    if (pos == null || _sending) return;
    setState(() => _sending = true);
    try {
      if (_liveChoice) {
        await LiveLocationService.instance.start(
          conversationId: widget.conversationId,
          duration: _duration,
        );
      } else {
        await ChatService.instance.sendLocation(
          widget.conversationId,
          lat: pos.latitude,
          lng: pos.longitude,
          accuracy: pos.accuracy,
        );
      }
      if (mounted) Navigator.of(context).pop(true);
    } on LocationException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _errorOpensSettings = e.openSettings;
        _sending = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = _t('locationFailed');
        _sending = false;
      });
    }
  }

  String _durationLabel(Duration d) => switch (d) {
    const Duration(minutes: 15) => _t('minutes15'),
    const Duration(hours: 1) => _t('hour1'),
    _ => _t('hours8'),
  };

  @override
  Widget build(BuildContext context) {
    final pos = _position;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bar,
        foregroundColor: _fg,
        elevation: 0,
        title: Text(
          _t('location'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(color: _blue),
                        const SizedBox(height: 14),
                        Text(
                          _t('locationLoading'),
                          style: TextStyle(color: _sub, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                : pos != null
                ? OsmLocationMap(
                    lat: pos.latitude,
                    lng: pos.longitude,
                    accuracy: pos.accuracy,
                    live: _liveChoice,
                  )
                : Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.location_off_outlined,
                            size: 46,
                            color: _blue,
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _error ?? _t('locationFailed'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _fg, fontSize: 15),
                          ),
                          const SizedBox(height: 18),
                          if (_errorOpensSettings)
                            OutlinedButton.icon(
                              onPressed: () => unawaited(
                                LiveLocationService.instance.openGpsSettings(),
                              ),
                              icon: const Icon(Icons.settings_outlined),
                              label: Text(_t('openLocationSettings')),
                            ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: () => unawaited(_load()),
                            style: FilledButton.styleFrom(
                              backgroundColor: _blue,
                            ),
                            child: Text(_t('retry')),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          if (pos != null) _choices(pos),
        ],
      ),
    );
  }

  Widget _choices(Position pos) {
    return Container(
      color: _bar,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(
                  color: Color(0xFFEF4444),
                  fontSize: 13.5,
                ),
              ),
              const SizedBox(height: 10),
            ],
            _choiceCard(
              selected: !_liveChoice,
              icon: Icons.my_location,
              title: _t('currentPosition'),
              subtitle:
                  '${formatCoordinates(pos.latitude, pos.longitude)} · '
                  '${_t('accuracyMeters').replaceAll('{n}', pos.accuracy.round().toString())}',
              onTap: () => setState(() => _liveChoice = false),
            ),
            const SizedBox(height: 10),
            _choiceCard(
              selected: _liveChoice,
              icon: Icons.sensors,
              title: _t('livePosition'),
              subtitle: _t('livePositionHint'),
              onTap: () => setState(() => _liveChoice = true),
            ),
            if (_liveChoice) ...[
              const SizedBox(height: 12),
              Text(
                _t('chooseDuration'),
                style: TextStyle(
                  color: _sub,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  for (final d in liveLocationDurations) ...[
                    Expanded(
                      child: _durationChip(
                        label: _durationLabel(d),
                        selected: _duration == d,
                        onTap: () => setState(() => _duration = d),
                      ),
                    ),
                    if (d != liveLocationDurations.last)
                      const SizedBox(width: 8),
                  ],
                ],
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _sending ? null : () => unawaited(_send()),
              style: FilledButton.styleFrom(
                backgroundColor: _liveChoice ? _green : _blue,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Icon(_liveChoice ? Icons.sensors : Icons.send, size: 20),
              label: Text(
                _liveChoice ? _t('startLiveLocation') : _t('sendLocation'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _choiceCard({
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? _blue.withValues(alpha: 0.10) : _field,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? _blue : Colors.transparent,
              width: 1.6,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? _blue : _sub.withValues(alpha: 0.18),
                ),
                child: Icon(
                  icon,
                  color: selected ? Colors.white : _sub,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: _fg,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: _sub, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? _blue : _sub,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _durationChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Material(
      color: selected ? _green : _field,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 46,
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : _fg,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bul mesaj la + viewer plen ekran
// ---------------------------------------------------------------------------

/// Bul yon mesaj pozisyon (fiks oswa dirèk) nan diskisyon an.
/// Pou live la, li koute liy live_locations la an realtime:
/// pozisyon an bouje, badge « En direct · X min » la konte,
/// epi « Partage terminé » parèt lè pataj la fini/kanpe.
/// Tap = viewer plen ekran.
class LocationBubble extends StatefulWidget {
  const LocationBubble({
    super.key,
    required this.payload,
    required this.isLiveKind,
    this.isMine = false,
    this.senderName,
    this.senderPhotoUrl,
    this.onStopLive,
    this.width = 248,
  });

  final LocationPayload payload;

  /// True si mesaj la se kind 'live_location'.
  final bool isLiveKind;
  final bool isMine;
  final String? senderName;
  final String? senderPhotoUrl;

  /// Bouton Arrêter (sèlman si se mwen k ap pataje a epi
  /// kowòdonatè a pase l; sinon null = pa gen bouton).
  final VoidCallback? onStopLive;
  final double width;

  @override
  State<LocationBubble> createState() => _LocationBubbleState();
}

class _LocationBubbleState extends State<LocationBubble> {
  StreamSubscription<Map<String, dynamic>?>? _liveSub;
  Timer? _ticker;
  LocationPayload? _livePayload;
  bool _liveActive = false;
  bool _liveKnown = false;

  bool get _isLive => widget.isLiveKind && widget.payload.isLive;

  LocationPayload get _shown => _livePayload ?? widget.payload;

  bool get _ended =>
      _isLive &&
      ((_liveKnown && !_liveActive) || _shown.isExpiredAt(DateTime.now()));

  @override
  void initState() {
    super.initState();
    if (_isLive) {
      _liveSub = LiveLocationService.instance
          .watchLive(widget.payload.liveId!)
          .listen(_onLiveRow, onError: (_) {});
      // Countdown la rafrechi chak 20 s (badge minit la).
      _ticker = Timer.periodic(const Duration(seconds: 20), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _onLiveRow(Map<String, dynamic>? row) {
    if (!mounted || row == null) return;
    final lat = (row['lat'] as num?)?.toDouble();
    final lng = (row['lng'] as num?)?.toDouble();
    setState(() {
      _liveKnown = true;
      _liveActive = row['is_active'] == true;
      if (lat != null && lng != null && validCoordinates(lat, lng)) {
        _livePayload = widget.payload.copyWith(
          lat: lat,
          lng: lng,
          accuracy: (row['accuracy'] as num?)?.toDouble(),
          expiresAt: DateTime.tryParse(row['expires_at']?.toString() ?? '')
              ?.toLocal(),
        );
      }
    });
  }

  @override
  void dispose() {
    unawaited(_liveSub?.cancel() ?? Future.value());
    _ticker?.cancel();
    super.dispose();
  }

  void _openViewer() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LocationViewerPage(
          payload: _shown,
          isLiveKind: widget.isLiveKind,
          isMine: widget.isMine,
          senderName: widget.senderName,
          senderPhotoUrl: widget.senderPhotoUrl,
          onStopLive: widget.onStopLive,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final remaining = liveRemainingMinutes(shown.expiresAt, DateTime.now());
    return GestureDetector(
      onTap: _openViewer,
      child: Container(
        width: widget.width,
        decoration: BoxDecoration(
          color: _bar,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 150,
              child: IgnorePointer(
                child: OsmLocationMap(
                  lat: shown.lat,
                  lng: shown.lng,
                  accuracy: shown.accuracy,
                  zoom: 15,
                  interactive: false,
                  avatarUrl: widget.senderPhotoUrl,
                  avatarLabel: widget.senderName,
                  live: _isLive && !_ended,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
              child: Row(
                children: [
                  Icon(
                    _isLive ? Icons.sensors : Icons.location_on,
                    size: 18,
                    color: _isLive && !_ended ? _green : _blue,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _isLive
                          ? (_ended
                                ? _t('sharingEnded')
                                : _t('liveBadge')
                                      .replaceAll('{n}', '$remaining'))
                          : _t('location'),
                      style: TextStyle(
                        color: _fg,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_isLive &&
                      !_ended &&
                      widget.isMine &&
                      widget.onStopLive != null)
                    TextButton(
                      onPressed: widget.onStopLive,
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(_t('stopLocation')),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Viewer plen ekran: gwo kat, badge/countdown, bouton
/// « Ouvrir dans Maps » (geo:) ak Arrêter si se mwen.
class LocationViewerPage extends StatefulWidget {
  const LocationViewerPage({
    super.key,
    required this.payload,
    required this.isLiveKind,
    this.isMine = false,
    this.senderName,
    this.senderPhotoUrl,
    this.onStopLive,
  });

  final LocationPayload payload;
  final bool isLiveKind;
  final bool isMine;
  final String? senderName;
  final String? senderPhotoUrl;
  final VoidCallback? onStopLive;

  @override
  State<LocationViewerPage> createState() => _LocationViewerPageState();
}

class _LocationViewerPageState extends State<LocationViewerPage> {
  StreamSubscription<Map<String, dynamic>?>? _liveSub;
  Timer? _ticker;
  LocationPayload? _livePayload;
  bool _liveActive = false;
  bool _liveKnown = false;

  bool get _isLive => widget.isLiveKind && widget.payload.isLive;
  LocationPayload get _shown => _livePayload ?? widget.payload;
  bool get _ended =>
      _isLive &&
      ((_liveKnown && !_liveActive) || _shown.isExpiredAt(DateTime.now()));

  @override
  void initState() {
    super.initState();
    if (_isLive) {
      _liveSub = LiveLocationService.instance
          .watchLive(widget.payload.liveId!)
          .listen(_onLiveRow, onError: (_) {});
      _ticker = Timer.periodic(const Duration(seconds: 10), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  void _onLiveRow(Map<String, dynamic>? row) {
    if (!mounted || row == null) return;
    final lat = (row['lat'] as num?)?.toDouble();
    final lng = (row['lng'] as num?)?.toDouble();
    setState(() {
      _liveKnown = true;
      _liveActive = row['is_active'] == true;
      if (lat != null && lng != null && validCoordinates(lat, lng)) {
        _livePayload = widget.payload.copyWith(
          lat: lat,
          lng: lng,
          accuracy: (row['accuracy'] as num?)?.toDouble(),
          expiresAt: DateTime.tryParse(row['expires_at']?.toString() ?? '')
              ?.toLocal(),
        );
      }
    });
  }

  @override
  void dispose() {
    unawaited(_liveSub?.cancel() ?? Future.value());
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _openInMaps() async {
    final uri = Uri.parse(geoUri(_shown.lat, _shown.lng));
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    final remaining = liveRemainingMinutes(shown.expiresAt, DateTime.now());
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bar,
        foregroundColor: _fg,
        elevation: 0,
        title: Text(
          widget.senderName?.trim().isNotEmpty == true
              ? widget.senderName!.trim()
              : _t('location'),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: OsmLocationMap(
                    lat: shown.lat,
                    lng: shown.lng,
                    accuracy: shown.accuracy,
                    zoom: 16,
                    avatarUrl: widget.senderPhotoUrl,
                    avatarLabel: widget.senderName,
                    live: _isLive && !_ended,
                  ),
                ),
                if (_isLive)
                  Positioned(
                    top: 14,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: (_ended ? _sub : _green).withValues(
                            alpha: 0.95,
                          ),
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              _ended ? Icons.sensors_off : Icons.sensors,
                              size: 16,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              _ended
                                  ? _t('sharingEnded')
                                  : _t('liveRemaining')
                                        .replaceAll('{n}', '$remaining'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Container(
            color: _bar,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    formatCoordinates(shown.lat, shown.lng),
                    style: TextStyle(
                      color: _fg,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (shown.accuracy > 0) ...[
                    const SizedBox(height: 3),
                    Text(
                      _t('accuracyMeters')
                          .replaceAll('{n}', shown.accuracy.round().toString()),
                      style: TextStyle(color: _sub, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => unawaited(_openInMaps()),
                          style: FilledButton.styleFrom(
                            backgroundColor: _blue,
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.directions, size: 20),
                          label: Text(
                            _t('openInMaps'),
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      if (_isLive &&
                          !_ended &&
                          widget.isMine &&
                          widget.onStopLive != null) ...[
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              widget.onStopLive!.call();
                              Navigator.of(context).maybePop();
                            },
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFFEF4444),
                              side: const BorderSide(color: Color(0xFFEF4444)),
                              minimumSize: const Size.fromHeight(50),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            icon: const Icon(
                              Icons.stop_circle_outlined,
                              size: 20,
                            ),
                            label: Text(
                              _t('stopLocation'),
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
