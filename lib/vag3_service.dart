import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_actions.dart';
import 'r2_media_service.dart';
import 'shared_stream.dart';

/// Vag 3 (1.0.9+12) — #16 Mwen Rive Byen, #5 Kof Chat Sekre,
/// #3 Mini Odyo Intro. San #12 (Kendy retire l).
/// SQL: sql-vag3.txt apa repo a. R2/workflow/LiveKit pa touche.

const String safeCheckinKind = 'safe_checkin';
const String safeAlertKind = 'safe_alert';

/// #16: eta pèmisyon pozisyon an, klè anvan trajè a kòmanse.
/// UI a montre mesaj ki koresponn lan (refize / GPS fèmen),
/// san crash, epi moun lan ka kòmanse san pozisyon si l vle.
enum SafeLocationStatus { ok, gpsOff, denied, deniedForever, unavailable }

class SafeCheckin {
  const SafeCheckin({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.label,
    required this.deadlineAt,
    required this.status,
    this.lastLat,
    this.lastLng,
  });
  final String id;
  final String conversationId;
  final String senderId;
  final String label;
  final DateTime deadlineAt;
  final String status; // active|arrived|alerted|cancelled
  final double? lastLat;
  final double? lastLng;
  bool get isActive => status == 'active';
  Duration remaining([DateTime? now]) {
    final d = deadlineAt.difference(now ?? DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  static SafeCheckin? fromRow(Map<String, dynamic> r) {
    final deadline = DateTime.tryParse('${r['deadline_at'] ?? ''}');
    if (deadline == null) return null;
    return SafeCheckin(
      id: '${r['id']}',
      conversationId: '${r['conversation_id']}',
      senderId: '${r['sender_id']}',
      label: '${r['label'] ?? ''}',
      deadlineAt: deadline.toLocal(),
      status: '${r['status'] ?? 'active'}',
      lastLat: (r['last_lat'] as num?)?.toDouble(),
      lastLng: (r['last_lng'] as num?)?.toDouble(),
    );
  }
}

/// Lojik pi, testab.
class Vag3Logic {
  static const int maxLabel = 60;
  static const int maxIntroMs = 5000;
  static String cleanLabel(String s) {
    final v = s.trim();
    return v.length <= maxLabel ? v : v.substring(0, maxLabel);
  }

  static bool validDeadline(DateTime d, [DateTime? now]) =>
      d.isAfter((now ?? DateTime.now()).add(const Duration(seconds: 30)));
  static int clampIntroMs(int ms) =>
      ms < 1 ? 1 : (ms > maxIntroMs ? maxIntroMs : ms);
  static String encodeSafeBody(SafeCheckin c) => jsonEncode({
        'v': 1,
        'checkinId': c.id,
        'label': c.label,
        'deadlineAt': c.deadlineAt.toUtc().toIso8601String(),
        if (c.lastLat != null) 'lat': c.lastLat,
        if (c.lastLng != null) 'lng': c.lastLng,
      });

  /// Map eta GPS + pèmisyon an sou yon sèl rezilta testab.
  static SafeLocationStatus locationStatus({
    required bool serviceEnabled,
    required LocationPermission permission,
  }) {
    if (!serviceEnabled) return SafeLocationStatus.gpsOff;
    return switch (permission) {
      LocationPermission.always ||
      LocationPermission.whileInUse =>
        SafeLocationStatus.ok,
      LocationPermission.deniedForever => SafeLocationStatus.deniedForever,
      LocationPermission.unableToDetermine => SafeLocationStatus.unavailable,
      LocationPermission.denied => SafeLocationStatus.denied,
    };
  }

  /// #5: èske diskisyon/moun sa a kache nan kof la?
  static bool isHidden({
    String? conversationId,
    String? otherId,
    required Set<String> hiddenIds,
    required Set<String> hiddenOtherIds,
  }) =>
      (conversationId != null && hiddenIds.contains(conversationId)) ||
      (otherId != null &&
          otherId.isNotEmpty &&
          hiddenOtherIds.contains(otherId));

  static Map<String, dynamic>? decodeSafeBody(String body) {
    try {
      final v = jsonDecode(body);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }
}

class SafeCheckinService {
  SafeCheckinService._();
  static final SafeCheckinService instance = SafeCheckinService._();
  SupabaseClient get _client => Supabase.instance.client;
  String? get myId {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  StreamSubscription<Position>? _gpsSub;
  String? _gpsCheckinId;
  DateTime _lastGpsSent = DateTime.fromMillisecondsSinceEpoch(0);

  // SocketJoin safe_checkins: yon sèl join pa diskisyon, menm
  // objè stream lan chak demann (rebuild banyè a, tick 20s la
  // ladan l, pa re-join). Teardown retire kle a nan cache la.
  final Map<String, Stream<List<SafeCheckin>>> _watchByConv = {};

  Stream<List<SafeCheckin>> watchConversation(String conversationId) {
    final cached = _watchByConv[conversationId];
    if (cached != null) return cached;
    late Stream<List<SafeCheckin>> stream;
    final shared = SharedStream<List<SafeCheckin>>(
      () {
        try {
          return _client
              .from('safe_checkins')
              .stream(primaryKey: ['id'])
              .eq('conversation_id', conversationId)
              .order('created_at', ascending: false)
              .map((rows) => rows
                  .map(SafeCheckin.fromRow)
                  .whereType<SafeCheckin>()
                  .where((c) => c.isActive)
                  .toList());
        } catch (_) {
          return Stream<List<SafeCheckin>>.value(const []);
        }
      },
      onTeardown: () {
        if (identical(_watchByConv[conversationId], stream)) {
          _watchByConv.remove(conversationId);
        }
      },
    );
    stream = shared.stream;
    _watchByConv[conversationId] = stream;
    return stream;
  }

  /// Verifye GPS + pèmisyon SAN mande yo (pou eksplikasyon an
  /// anvan demann sistèm lan). Pa janm voye erè.
  Future<SafeLocationStatus> checkLocation() async {
    try {
      final serviceOn = await Geolocator.isLocationServiceEnabled();
      final permission = await Geolocator.checkPermission();
      return Vag3Logic.locationStatus(
        serviceEnabled: serviceOn,
        permission: permission,
      );
    } catch (_) {
      return SafeLocationStatus.unavailable;
    }
  }

  /// Mande pèmisyon pozisyon an klèman (demann sistèm Android la).
  /// Refize / GPS fèmen = rezilta klè, san crash.
  Future<SafeLocationStatus> requestLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return SafeLocationStatus.gpsOff;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      return Vag3Logic.locationStatus(
        serviceEnabled: true,
        permission: permission,
      );
    } catch (_) {
      return SafeLocationStatus.unavailable;
    }
  }

  Future<void> openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {}
  }

  Future<void> openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {}
  }

  Future<SafeCheckin> start({
    required String conversationId,
    required String label,
    required DateTime deadlineAt,
    bool shareLocation = true,
  }) async {
    final uid = myId;
    if (uid == null) throw StateError('not_signed_in');
    if (!Vag3Logic.validDeadline(deadlineAt)) {
      throw StateError('deadline_past');
    }
    final row = await _client
        .from('safe_checkins')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'label': Vag3Logic.cleanLabel(label),
          'deadline_at': deadlineAt.toUtc().toIso8601String(),
          'status': 'active',
        })
        .select()
        .single();
    final checkin = SafeCheckin.fromRow(row)!;
    // Kat vizib nan chat la pou B (kind safe_checkin).
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': safeCheckinKind,
      'body': Vag3Logic.encodeSafeBody(checkin),
    });
    // shareLocation=false: moun lan chwazi kòmanse san pozisyon
    // apre mesaj refi/GPS la — pa mande pèmisyon an ankò.
    if (shareLocation) unawaited(_startGps(checkin));
    return checkin;
  }

  Future<void> _startGps(SafeCheckin checkin) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return; // alèt la mache san kowòdone, san crash
      }
      await _gpsSub?.cancel();
      _gpsCheckinId = checkin.id;
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 25,
        ),
      ).listen((pos) {
        final now = DateTime.now();
        if (now.difference(_lastGpsSent) < const Duration(seconds: 15)) {
          return;
        }
        _lastGpsSent = now;
        unawaited(_client
            .from('safe_checkins')
            .update({
              'last_lat': pos.latitude,
              'last_lng': pos.longitude,
              'last_location_at': now.toUtc().toIso8601String(),
            })
            .eq('id', checkin.id)
            .eq('status', 'active'));
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _resolve(String id, String status) async {
    if (_gpsCheckinId == id) {
      await _gpsSub?.cancel();
      _gpsSub = null;
      _gpsCheckinId = null;
    }
    await _client
        .from('safe_checkins')
        .update({
          'status': status,
          'resolved_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('status', 'active');
  }

  Future<void> arrived(String id) => _resolve(id, 'arrived');
  Future<void> cancel(String id) => _resolve(id, 'cancelled');
  Future<void> stopGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    _gpsCheckinId = null;
  }
}

/// #5 Kof: lis chat kache yo sou sèvè (RLS user_id=auth.uid()).
class VaultService {
  VaultService._();
  static final VaultService instance = VaultService._();
  SupabaseClient get _client => Supabase.instance.client;
  final ValueNotifier<Set<String>> hiddenIds =
      ValueNotifier<Set<String>>(<String>{});

  /// Id lòt moun yo nan chat kache yo: Discussions (kontak san
  /// diskisyon) ak Rechercher filtre sou li, sinon moun kache a
  /// reparèt kòm kontak epi yon peze relouvri chat kache a.
  final ValueNotifier<Set<String>> hiddenOtherIds =
      ValueNotifier<Set<String>>(<String>{});
  RealtimeChannel? _channel;

  Future<void> load() async {
    // San crash si Supabase poko inisyalize (tès / demaraj).
    String? uid;
    try {
      uid = _client.auth.currentUser?.id;
    } catch (_) {
      return;
    }
    if (uid == null) return;
    try {
      final rows = await _client
          .from('hidden_conversations')
          .select('conversation_id')
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 6));
      final ids = {
        for (final r in rows) '${r['conversation_id']}',
      };
      // Rezoud lòt moun yo anvan pibliye id yo: yon sèl rebuild
      // wè toude lis yo ajou.
      hiddenOtherIds.value = await _resolveOtherIds(uid, ids);
      hiddenIds.value = ids;
    } catch (_) {}
    _channel ??= _client
        .channel('ken-vault-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'hidden_conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => unawaited(load()),
        )
        .subscribe();
  }

  /// Lòt patisipan chak diskisyon kache (RLS patisipan sèlman).
  /// Echèk = ansyen lis la rete, san crash.
  Future<Set<String>> _resolveOtherIds(String uid, Set<String> ids) async {
    if (ids.isEmpty) return <String>{};
    try {
      final rows = await _client
          .from('conversations')
          .select('id, user_low, user_high')
          .inFilter('id', ids.toList())
          .timeout(const Duration(seconds: 6));
      return {
        for (final r in rows)
          if ('${r['user_low']}' == uid)
            '${r['user_high']}'
          else
            '${r['user_low']}',
      };
    } catch (_) {
      return hiddenOtherIds.value;
    }
  }

  Future<void> hide(String conversationId, {String? otherId}) async {
    String? uid;
    try {
      uid = _client.auth.currentUser?.id;
    } catch (_) {
      return;
    }
    if (uid == null) return;
    await _client.from('hidden_conversations').upsert({
      'user_id': uid,
      'conversation_id': conversationId,
    });
    if (otherId != null && otherId.isNotEmpty) {
      hiddenOtherIds.value = {...hiddenOtherIds.value, otherId};
    }
    hiddenIds.value = {...hiddenIds.value, conversationId};
    if (otherId == null) unawaited(load());
  }

  Future<void> unhide(String conversationId, {String? otherId}) async {
    String? uid;
    try {
      uid = _client.auth.currentUser?.id;
    } catch (_) {
      return;
    }
    if (uid == null) return;
    await _client
        .from('hidden_conversations')
        .delete()
        .eq('user_id', uid)
        .eq('conversation_id', conversationId);
    if (otherId != null && otherId.isNotEmpty) {
      hiddenOtherIds.value = {...hiddenOtherIds.value}..remove(otherId);
    }
    hiddenIds.value = {...hiddenIds.value}..remove(conversationId);
    if (otherId == null) unawaited(load());
  }
}

/// #3 Intro odyo: chemen avatar/ ki deja otorize nan r2-media
/// (kind avatar piblik, audio/mp4 aksepte, limit 5 MB — verifye
/// nan fonksyon an, san modifye l).
///
/// Vag 1 Offline: save/delete pase nan file pèsistan
/// [OfflineActions] la ak eta absoli. Save la kopye
/// anrejistreman an depi dosye tanporè a nan
/// `pending_media/intro-<uuid>.m4a` (pèsistan) epi kle R2 a
/// fiks depi enqueue a (`avatar/<uid>/intro-<uuid>.m4a`):
/// retry a re-upload menm kle a (upsert, zewo fichye òfelen),
/// apre update pwofil la verifye ak `.select()` epi fichye
/// lokal la efase. San net, intro a rete an atant epi li pati
/// pou kont li lè net la tounen — li pa pèdi ankò.
class IntroAudioService {
  IntroAudioService._();
  static final IntroAudioService instance = IntroAudioService._();
  SupabaseClient get _client => Supabase.instance.client;

  bool _executorRegistered = false;

  String? get _uid {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Anrejistre executor intro a nan motè offline la (shell la
  /// ka rele l nan demaraj la; save/delete/fetch fè l tou).
  void ensureOfflineExecutor() {
    if (_executorRegistered) return;
    _executorRegistered = true;
    OfflineActions.instance.register('intro', _execIntro);
  }

  Future<void> _execIntro(Map<String, dynamic> p) async {
    final uid = p['user_id']?.toString() ?? '';
    if (uid.isEmpty || uid != _uid) {
      throw const OfflineActionDeferred('wrong_account');
    }
    if (p['delete'] == true) {
      final rows = await _client
          .from('profiles')
          .update({
            'intro_audio_url': null,
            'intro_audio_duration_ms': null,
          })
          .eq('id', uid)
          .select('id')
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) {
        throw const OfflineActionRefusal('intro delete refused (0 rows)');
      }
      // Medya a efase apre update la sèlman (lòd orijinal la).
      await R2MediaService.instance.deleteRef(p['old_ref']?.toString());
      return;
    }
    final localPath = p['local_path']?.toString() ?? '';
    final file = File(localPath);
    if (!await file.exists()) {
      // Fichye an atant la disparèt: failed vizib, pa silans.
      throw const OfflineActionRefusal('intro_local_file_missing');
    }
    final bytes = await file.readAsBytes();
    final ref = await R2MediaService.instance.uploadBytes(
      kind: 'avatar',
      key: p['r2_key']?.toString() ?? '',
      bytes: bytes,
      contentType: 'audio/mp4',
    );
    final rows = await _client
        .from('profiles')
        .update({
          'intro_audio_url': ref,
          'intro_audio_duration_ms':
              Vag3Logic.clampIntroMs((p['duration_ms'] as num?)?.toInt() ?? 0),
        })
        .eq('id', uid)
        .select('id')
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw const OfflineActionRefusal('intro save refused (0 rows)');
    }
    try {
      await file.delete();
    } catch (_) {}
  }

  /// Efase fichye lokal yon ansyen aksyon intro an atant ki
  /// pral ranplase pa nouvo a (coalescing `intro:<uid>`).
  Future<void> _discardPreviousLocalFile(String uid) async {
    try {
      final pending = await OfflineActions.instance.pending(uid);
      for (final a in pending) {
        if (a['type'] != 'intro') continue;
        final payload = a['payload'];
        if (payload is Map && payload['local_path'] != null) {
          final old = File(payload['local_path'].toString());
          if (await old.exists()) await old.delete();
        }
      }
    } catch (_) {}
  }

  Future<void> save(File file, int durationMs) async {
    final uid = _uid;
    if (uid == null) throw StateError('not_signed_in');
    if (!await file.exists()) throw StateError('intro_file_missing');
    ensureOfflineExecutor();
    final uuid = newOfflineUuid();
    final dir = await getApplicationDocumentsDirectory();
    final mediaDir = Directory('${dir.path}/pending_media');
    await mediaDir.create(recursive: true);
    final local = File('${mediaDir.path}/intro-$uuid.m4a');
    await file.copy(local.path);
    await _discardPreviousLocalFile(uid);
    await OfflineActions.instance.enqueue(
      ownerId: uid,
      type: 'intro',
      key: 'intro:$uid',
      payload: {
        'user_id': uid,
        'delete': false,
        'local_path': local.path,
        'r2_key': 'avatar/$uid/intro-$uuid.m4a',
        'duration_ms': Vag3Logic.clampIntroMs(durationMs),
      },
    );
  }

  Future<void> delete(String? oldRef) async {
    final uid = _uid;
    if (uid == null) return;
    ensureOfflineExecutor();
    await _discardPreviousLocalFile(uid);
    await OfflineActions.instance.enqueue(
      ownerId: uid,
      type: 'intro',
      key: 'intro:$uid',
      payload: {'user_id': uid, 'delete': true, 'old_ref': oldRef},
    );
  }

  Future<({String? url, int durationMs})> fetch(String userId) async {
    ensureOfflineExecutor();
    // Overlay pwòp intro an atant mwen an: delete an atant =
    // pa gen intro; save an atant = nouvo intro a (ref R2 a
    // deja fiks, upload la ap fini lè net la tounen).
    if (userId == _uid) {
      try {
        final pending = await OfflineActions.instance.pending(userId);
        for (final a in pending.reversed) {
          if (a['type'] != 'intro') continue;
          final payload = a['payload'];
          if (payload is! Map) continue;
          if (payload['delete'] == true) {
            return (url: null, durationMs: 0);
          }
          return (
            url: 'r2://${payload['r2_key']}',
            durationMs: (payload['duration_ms'] as num?)?.toInt() ?? 0,
          );
        }
      } catch (_) {}
    }
    try {
      final row = await _client
          .from('profiles')
          .select('intro_audio_url, intro_audio_duration_ms')
          .eq('id', userId)
          .maybeSingle();
      return (
        url: row?['intro_audio_url'] as String?,
        durationMs: (row?['intro_audio_duration_ms'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return (url: null, durationMs: 0);
    }
  }
}
