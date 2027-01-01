import 'dart:async';
import 'dart:io';
import 'app_settings.dart';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'chat_service.dart';
import 'config.dart';
import 'contact_display.dart';
import 'offline_cache.dart';
import 'shared_stream.dart';
import 'video_compress_service.dart';
import 'r2_media_service.dart';

/// Statut Ken Messenger: tout sou sèvè Supabase la, an tan reyèl.
/// 0 local, 0 demo. Yon statut dire 24 èdtan, apre sa li disparèt.
class StatusItem {
  const StatusItem({
    required this.id,
    required this.ownerId,
    required this.ownerName,
    required this.ownerPhone,
    required this.ownerPhotoUrl,
    required this.kind,
    required this.textContent,
    required this.textColor,
    required this.bgIndex,
    required this.mediaUrl,
    required this.mediaStartMs,
    required this.durationMs,
    required this.createdAt,
    required this.expiresAt,
  });

  final String id;
  final String ownerId;
  final String ownerName;
  final String ownerPhone;
  final String? ownerPhotoUrl;

  /// 'text' | 'photo' | 'video' | 'voice'
  final String kind;
  final String textContent;
  final int textColor;
  final int bgIndex;
  final String? mediaUrl;

  /// Kote pati 14 segond videyo a kòmanse (trim).
  final int mediaStartMs;
  final int durationMs;
  final DateTime createdAt;
  final DateTime expiresAt;

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  Map<String, dynamic> toRow() => {
    'id': id,
    'owner_id': ownerId,
    'owner_name': ownerName,
    'owner_phone': ownerPhone,
    'owner_photo_url': ownerPhotoUrl,
    'kind': kind,
    'text_content': textContent,
    'text_color': textColor,
    'bg_index': bgIndex,
    'media_url': mediaUrl,
    'media_start_ms': mediaStartMs,
    'duration_ms': durationMs,
    'created_at': createdAt.toUtc().toIso8601String(),
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  factory StatusItem.fromRow(Map<String, dynamic> row) {
    return StatusItem(
      id: row['id'] as String,
      ownerId: row['owner_id'] as String,
      ownerName: (row['owner_name'] as String?) ?? '',
      ownerPhone: (row['owner_phone'] as String?) ?? '',
      ownerPhotoUrl: row['owner_photo_url'] as String?,
      kind: (row['kind'] as String?) ?? 'text',
      textContent: (row['text_content'] as String?) ?? '',
      textColor: (row['text_color'] as num?)?.toInt() ?? 0xFF111114,
      bgIndex: (row['bg_index'] as num?)?.toInt() ?? 0,
      mediaUrl: row['media_url'] as String?,
      mediaStartMs: (row['media_start_ms'] as num?)?.toInt() ?? 0,
      durationMs: (row['duration_ms'] as num?)?.toInt() ?? 5000,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      expiresAt: DateTime.parse(row['expires_at'] as String).toLocal(),
    );
  }
}

/// Tout statut yon sèl moun, ansanm.
class StatusGroup {
  const StatusGroup({
    required this.ownerId,
    required this.ownerName,
    required this.ownerPhotoUrl,
    required this.items,
    required this.hasUnseen,
    required this.isMine,
    this.ownerIsAdmin = false,
    this.firstUnseenIndex = -1,
  });

  final String ownerId;
  final String ownerName;
  final String? ownerPhotoUrl;
  final List<StatusItem> items;
  final bool hasUnseen;
  final bool isMine;

  /// Pwopriyetè a se admin vre: sèk lò, lòt moun sèk ble.
  final bool ownerIsAdmin;

  /// Endèks premye statut poko wè a nan [items] (-1 si tout
  /// wè): visualizè a rekòmanse la, jan WhatsApp. Pwòp statut
  /// pa m = 0.
  final int firstUnseenIndex;
}

/// Gwoupe statut yo pa moun, retire sa ki ekspire yo.
/// Pwòp statut moun lan toujou an premye; apre, sa ki gen nouvo
/// statut poko wè yo anvan, epi dènye poste a an premye.
List<StatusGroup> groupStatuses(
  List<StatusItem> items,
  Set<String> seenIds,
  String myId, {
  DateTime? now,
  Map<String, String>? contactNamesByPhone,
  Set<String> adminIds = const {},
  Map<String, Map<String, dynamic>> profilesById = const {},
}) {
  final at = now ?? DateTime.now();
  final byOwner = <String, List<StatusItem>>{};
  for (final item in items) {
    if (at.isAfter(item.expiresAt)) continue;
    byOwner.putIfAbsent(item.ownerId, () => []).add(item);
  }
  final groups = byOwner.entries.map((entry) {
    final list = entry.value
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final isMine = entry.key == myId;
    // Pwofil an dirèk la gen priyorite sou snapshot statut la:
    // foto/non/nimewo ajou parèt touswit.
    final liveProfile = profilesById[entry.key];
    final phone = (liveProfile?['phone']?.toString()) ?? list.first.ownerPhone;
    final ownerName = isMine
        ? list.first.ownerName
        : (contactNamesByPhone != null
              ? resolveContactDisplayName(
                  savedContactName:
                      contactNamesByPhone[phone] ??
                      contactNamesByPhone[KmConfig.normalizePhone(phone)],
                  phone: phone,
                )
              : list.first.ownerName);
    return StatusGroup(
      ownerId: entry.key,
      ownerName: isMine
          ? ((liveProfile?['display_name']?.toString()) ?? ownerName)
          : ownerName,
      ownerPhotoUrl:
          (liveProfile?['photo_url']?.toString()) ?? list.first.ownerPhotoUrl,
      items: list,
      hasUnseen: list.any((i) => !seenIds.contains(i.id)),
      firstUnseenIndex: isMine
          ? 0
          : list.indexWhere((i) => !seenIds.contains(i.id)),
      isMine: entry.key == myId,
      ownerIsAdmin: adminIds.contains(entry.key),
    );
  }).toList();
  groups.sort((a, b) {
    if (a.isMine != b.isMine) return a.isMine ? -1 : 1;
    if (a.hasUnseen != b.hasUnseen) return a.hasUnseen ? -1 : 1;
    return b.items.last.createdAt.compareTo(a.items.last.createdAt);
  });
  return groups;
}

/// Trim videyo a: pati a toujou 14 segond, kòmansman an pa janm
/// depase fen videyo a mwens 14 segond.
int clampTrimStartMs(int startMs, int videoDurationMs) {
  const segmentMs = 14000;
  if (videoDurationMs <= segmentMs) return 0;
  if (startMs < 0) return 0;
  final maxStart = videoDurationMs - segmentMs;
  return startMs > maxStart ? maxStart : startMs;
}

/// Yon moun ki gade yon statut, ak kilè li gade l (vrè done sèvè).
class StatusViewer {
  const StatusViewer({
    required this.userId,
    required this.name,
    required this.photoUrl,
    required this.viewedAt,
  });

  final String userId;
  final String name;
  final String? photoUrl;
  final DateTime viewedAt;
}

/// Konstwi lis moun ki gade yo apati liy status_views yo ak
/// pwofil yo: pwopriyetè a pa ladan l, dènye ki gade a an premye.
List<StatusViewer> buildViewers(
  List<Map<String, dynamic>> viewRows,
  Map<String, Map<String, dynamic>> profilesById,
  String ownerId, {
  Map<String, String>? contactNamesByPhone,
}) {
  final viewers = <StatusViewer>[];
  for (final row in viewRows) {
    final viewerId = row['viewer_id'] as String?;
    if (viewerId == null || viewerId == ownerId) continue;
    final profile = profilesById[viewerId];
    final phone = (profile?['phone'] as String?) ?? '';
    final name = contactNamesByPhone != null
        ? resolveContactDisplayName(
            savedContactName:
                contactNamesByPhone[phone] ??
                contactNamesByPhone[KmConfig.normalizePhone(phone)],
            phone: phone,
          )
        : (profile?['display_name'] as String?) ?? '';
    viewers.add(
      StatusViewer(
        userId: viewerId,
        name: name,
        photoUrl: profile?['photo_url'] as String?,
        viewedAt: DateTime.parse(row['viewed_at'] as String).toLocal(),
      ),
    );
  }
  viewers.sort((a, b) => b.viewedAt.compareTo(a.viewedAt));
  return viewers;
}

/// Konstwi lis moun ki renmen yo apati liy status_likes yo ak
/// pwofil yo: pwopriyetè a pa ladan l, dènye ki renmen an premye.
List<StatusViewer> buildLikers(
  List<Map<String, dynamic>> likeRows,
  Map<String, Map<String, dynamic>> profilesById,
  String ownerId, {
  Map<String, String>? contactNamesByPhone,
}) {
  final likers = <StatusViewer>[];
  for (final row in likeRows) {
    final userId = row['user_id'] as String?;
    if (userId == null || userId == ownerId) continue;
    final profile = profilesById[userId];
    final phone = (profile?['phone'] as String?) ?? '';
    final name = contactNamesByPhone != null
        ? resolveContactDisplayName(
            savedContactName:
                contactNamesByPhone[phone] ??
                contactNamesByPhone[KmConfig.normalizePhone(phone)],
            phone: phone,
          )
        : (profile?['display_name'] as String?) ?? '';
    likers.add(
      StatusViewer(
        userId: userId,
        name: name,
        photoUrl: profile?['photo_url'] as String?,
        viewedAt: DateTime.parse(row['created_at'] as String).toLocal(),
      ),
    );
  }
  likers.sort((a, b) => b.viewedAt.compareTo(a.viewedAt));
  return likers;
}

/// Etap yon piblikasyon statut an background.
enum PendingStatusPhase { queued, compressing, uploading, failed }

/// Yon statut k ap pibliye an background (lòd Kendy 2026-12-21):
/// moun lan peze Pibliye, li ka soti touswit, statut la ale
/// nòmalman. Pwogrè a VIZIB sou sèk pa l la anlè Akèy la, epi
/// lè li klike sou li, li wè « en cours » anlè ekran an.
/// Travay la sove sou telefòn lan: si app la fèmen, li
/// reprann lè li relouvri. Se pa yon background kache.
class PendingStatus {
  PendingStatus({
    required this.id,
    required this.ownerId,
    required this.kind,
    required this.caption,
    this.textColor = 0xFF111114,
    this.bgIndex = 0,
    this.localPath,
    this.extension = '',
    this.startMs = 0,
    this.durationMs = 5000,
    this.sourceDurationMs = 0,
    this.phase = PendingStatusPhase.queued,
    this.progress = 0,
  });

  final String id;
  final String ownerId;

  /// 'text' | 'photo' | 'video' | 'voice'
  final String kind;
  final String caption;
  final int textColor;
  final int bgIndex;
  final String? localPath;
  final String extension;
  final int startMs;
  final int durationMs;
  final int sourceDurationMs;
  PendingStatusPhase phase;

  /// 0..1 pandan konpresyon an; upload la pa bay pousantaj.
  double progress;

  bool get isFailed => phase == PendingStatusPhase.failed;

  Map<String, dynamic> toJson() => {
        'id': id,
        'owner_id': ownerId,
        'kind': kind,
        'caption': caption,
        'text_color': textColor,
        'bg_index': bgIndex,
        'local_path': localPath,
        'extension': extension,
        'start_ms': startMs,
        'duration_ms': durationMs,
        'source_duration_ms': sourceDurationMs,
      };

  factory PendingStatus.fromJson(Map<String, dynamic> json) {
    return PendingStatus(
      id: json['id'].toString(),
      ownerId: json['owner_id'].toString(),
      kind: json['kind'].toString(),
      caption: (json['caption'] as String?) ?? '',
      textColor: (json['text_color'] as num?)?.toInt() ?? 0xFF111114,
      bgIndex: (json['bg_index'] as num?)?.toInt() ?? 0,
      localPath: json['local_path'] as String?,
      extension: (json['extension'] as String?) ?? '',
      startMs: (json['start_ms'] as num?)?.toInt() ?? 0,
      durationMs: (json['duration_ms'] as num?)?.toInt() ?? 5000,
      sourceDurationMs: (json['source_duration_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

class StatusService {
  StatusService._();
  static final StatusService instance = StatusService._();

  SupabaseClient get _client => Supabase.instance.client;

  String? get myId {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? _cacheOwnerId;
  List<StatusItem>? _cachedItems;
  Set<String> _cachedSeenIds = {};
  Map<String, Map<String, dynamic>> _cachedProfilesById = const {};
  final Set<void Function()> _seenUpdatedCallbacks = {};
  SharedStream<List<StatusGroup>>? _groupsShared;
  final Map<String, SharedStream<List<StatusViewer>>> _viewersShared = {};
  final Map<String, SharedStream<List<StatusViewer>>> _likersShared = {};
  void Function()? _resyncCallback;
  Timer? _persistDebounce;
  bool _persistedLoaded = false;
  final Set<String> _likeInFlight = {};
  // URL foto statut deja warm (prefetch) pou kont sa a: yon
  // menm foto pa re-telechaje chak emisyon stream lan.
  final Set<String> _warmedPhotoUrls = {};
  final Map<String, ({String statusId, String messageId})> _replyAttempts = {};

  /// Piblikasyon statut an background, vizib sou sèk pa moun lan.
  final ValueNotifier<List<PendingStatus>> pendingNotifier =
      ValueNotifier<List<PendingStatus>>(const []);
  bool _processingPending = false;
  bool _pendingLoaded = false;

  void _ensureCacheOwner(String? uid) {
    if (_cacheOwnerId == uid) return;
    _cacheOwnerId = uid;
    _cachedItems = null;
    _cachedSeenIds = {};
    _persistedLoaded = false;
    _cachedProfilesById = const {};
    _replyAttempts.clear();
    _likeInFlight.clear();
    _warmedPhotoUrls.clear();
    _pendingLoaded = false;
    if (pendingNotifier.value.any((j) => j.ownerId != uid)) {
      pendingNotifier.value = [
        for (final j in pendingNotifier.value)
          if (j.ownerId == uid) j,
      ];
    }
    _groupsShared?.reset();
    _groupsShared = null;
    for (final shared in List.of(_viewersShared.values)) {
      shared.reset();
    }
    _viewersShared.clear();
    for (final shared in List.of(_likersShared.values)) {
      shared.reset();
    }
    _likersShared.clear();
  }

  /// Pre-chaje kach statut la depi demaraj la.
  Future<void> preloadCache() async {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    await _loadPersisted(uid);
    await _loadPending(uid);
  }

  /// Prefetch foto statut yo kou yo rive (sèvè oswa kach
  /// pèsistan): foto a antre nan kach disk la an background,
  /// konsa viewer a louvri l enstantane epi li rete disponib
  /// offline. Limit rezonab: 24 foto pi resan yo pa vag, epi
  /// chak URL warm yon sèl fwa pa kont (set la). Videyo/vokal
  /// yo PA prefetch isit la: yo telechaje lè yo gade yo
  /// (OfflineMediaCache, nan viewer a).
  static const int _warmPhotoLimit = 24;

  void _warmStatusPhotos(List<StatusItem> items) {
    var warmed = 0;
    for (final item in items) {
      if (warmed >= _warmPhotoLimit) break;
      if (item.kind != 'photo' || item.isExpired) continue;
      final url = item.mediaUrl;
      if (url == null || url.isEmpty) continue;
      if (!_warmedPhotoUrls.add(url)) continue;
      CachedImageCache.warm(url);
      warmed++;
    }
  }

  /// Resinkronize statut yo (rekoneksyon / retou devan app la).
  void resync() {
    _resyncCallback?.call();
    unawaited(_processPending());
  }

  /// Kach pèsistan ranje statut la (kopi senkronize, sèvè a rete
  /// verite a): ranje a parèt enstantane apre relouvri, san flash.
  /// Sèlman statut ki poko ekspire yo sove/chaje.
  void _persistSoon() {
    final uid = _cacheOwnerId;
    if (uid == null) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(seconds: 2), () {
      if (_cacheOwnerId != uid) return;
      unawaited(
        OfflineCache.instance.saveMerged(uid, {
          'status_items': [
            for (final item in _cachedItems ?? const <StatusItem>[])
              if (!item.isExpired) item.toRow(),
          ],
          'status_seen': _cachedSeenIds.toList(),
          'status_profiles': _cachedProfilesById,
        }),
      );
    });
  }

  Future<void> _loadPersisted(String uid) async {
    if (_persistedLoaded) return;
    _persistedLoaded = true;
    try {
      final data = await OfflineCache.instance.load(uid);
      if (data == null || _cacheOwnerId != uid) return;
      final items = data['status_items'];
      if (items is List && _cachedItems == null) {
        _cachedItems = [
          for (final r in items)
            if (r is Map) StatusItem.fromRow(Map<String, dynamic>.from(r)),
        ].where((i) => !i.isExpired).toList();
        _warmStatusPhotos(_cachedItems!);
      }
      final profiles = data['status_profiles'];
      if (profiles is Map && _cachedProfilesById.isEmpty) {
        _cachedProfilesById = {
          for (final e in profiles.entries)
            e.key.toString(): Map<String, dynamic>.from(e.value as Map),
        };
      }
      final seen = data['status_seen'];
      if (seen is List && _cachedSeenIds.isEmpty) {
        _cachedSeenIds = seen.map((e) => e.toString()).toSet();
      }
    } catch (_) {}
  }

  /// Statut yo an tan reyèl, gwoupe pa moun, ak bag ble pou nouvo yo.
  /// Yon sèl abònman pataje (ranje Akèy + viewer): zewo doublon.
  Stream<List<StatusGroup>> groupsStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    unawaited(_loadPending(uid));
    return (_groupsShared ??= SharedStream<List<StatusGroup>>(
      () => _groupsSource(uid),
      onTeardown: () => _groupsShared = null,
    )).stream;
  }

  Stream<List<StatusGroup>> _groupsSource(String uid) {
    late StreamController<List<StatusGroup>> controller;
    StreamSubscription<List<Map<String, dynamic>>>? statusSub;
    RealtimeChannel? viewsChannel;
    Timer? expiryTimer;
    var closed = false;
    var viewsSeq = 0;

    void emitCurrent() {
      if (closed || _cachedItems == null) return;
      // Seen yo pa grandi san fen: kenbe sèlman statut vivan yo.
      final liveIds = _cachedItems!.map((i) => i.id).toSet();
      _cachedSeenIds.retainWhere(liveIds.contains);
      controller.add(
        groupStatuses(
          _cachedItems!,
          _cachedSeenIds,
          uid,
          contactNamesByPhone: AuthService.instance.contactNamesNotifier.value,
          adminIds: AdminService.instance.adminIdsNotifier.value,
          profilesById: _cachedProfilesById,
        ),
      );
    }

    /// Views yo an paralèl, san bloke afichaj la: lis la parèt
    /// touswit, bag ble a korije lè views yo rive. Sekans lan
    /// anpeche yon ansyen repons ekraze yon nouvo.
    Future<void> refreshSeen() async {
      final seq = ++viewsSeq;
      try {
        // Sèlman views statut ki poko ekspire yo (24 èdtan): tab
        // la pa grandi san fen nan requête a.
        final since = DateTime.now()
            .toUtc()
            .subtract(const Duration(hours: 24))
            .toIso8601String();
        final views = await _client
            .from('status_views')
            .select('status_id')
            .eq('viewer_id', uid)
            .gte('viewed_at', since);
        if (closed || seq != viewsSeq) return;
        final next = views.map((v) => v['status_id'].toString()).toSet();
        if (next.length != _cachedSeenIds.length ||
            !next.containsAll(_cachedSeenIds)) {
          _cachedSeenIds = {..._cachedSeenIds, ...next};
          _persistSoon();
          emitCurrent();
        }
      } catch (_) {
        // Bag la pa bloke lis la.
      }
    }

    var profilesSeq = 0;

    /// Pwofil an dirèk pwopriyetè statut yo (foto/non/nimewo ajou
    /// gen priyorite sou snapshot statut la, C47), an paralèl.
    Future<void> refreshProfiles() async {
      final seq = ++profilesSeq;
      final items = _cachedItems;
      if (items == null || items.isEmpty) return;
      final ownerIds = items.map((i) => i.ownerId).toSet().toList();
      try {
        final rows = await _client
            .from('profiles')
            .select('id, display_name, phone, photo_url')
            .inFilter('id', ownerIds)
            .timeout(const Duration(seconds: 15));
        if (closed || seq != profilesSeq) return;
        _cachedProfilesById = {
          ..._cachedProfilesById,
          for (final r in rows)
            r['id'].toString(): Map<String, dynamic>.from(r),
        };
        _persistSoon();
        emitCurrent();
      } catch (_) {
        // Snapshot statut la rete afiche.
      }
    }

    void onProfileUpdated() {
      final row = AuthService.instance.profileUpdateNotifier.value;
      final id = row?['id']?.toString();
      if (row == null || id == null) return;
      _cachedProfilesById = {..._cachedProfilesById, id: row};
      _persistSoon();
      emitCurrent();
    }

    /// Revalide aksè statut yo sou sèvè a (RLS can_see_statuses):
    /// si pwopriyetè a siprime moun lan nan kontak li, statut la
    /// dwe disparèt sou telefòn moun lan san tann ekspire a, epi
    /// li reparèt sèlman si yo re-anrejistre l. Stream lan pa
    /// voye evènman lè se kontak la ki chanje, kidonk nou
    /// re-mande lis la chak minit + sou resync. Offline: kach la
    /// rete, okenn lis vid fo.
    Future<void> refreshStatuses() async {
      try {
        final rows = await _client
            .from('statuses')
            .select()
            .gt('expires_at', DateTime.now().toUtc().toIso8601String())
            .order('created_at', ascending: false)
            .limit(300)
            .timeout(const Duration(seconds: 15));
        if (closed) return;
        final next = rows
            .map((r) => StatusItem.fromRow(Map<String, dynamic>.from(r)))
            .where((i) => !i.isExpired)
            .toList();
        final currentIds = (_cachedItems ?? const <StatusItem>[])
            .map((i) => i.id)
            .toSet();
        final nextIds = next.map((i) => i.id).toSet();
        if (currentIds.length != nextIds.length ||
            !currentIds.containsAll(nextIds)) {
          _cachedItems = next;
          _warmStatusPhotos(next);
          _persistSoon();
          unawaited(refreshProfiles());
          emitCurrent();
        }
      } catch (_) {
        // Offline: kach la rete sous afichaj la.
      }
    }

    void resync() {
      // Stream statuses la resinkronize pou kont li sou rekoneksyon;
      // views yo + non yo rafrechi isit la.
      unawaited(refreshSeen());
      unawaited(refreshProfiles());
      unawaited(refreshStatuses());
      emitCurrent();
    }

    controller = StreamController<List<StatusGroup>>(
      onListen: () {
        // Vag 2: statut ki ekspire pandan app la louvri disparèt
        // pou kont li (filtre expires_at la te fije nan kreyasyon
        // stream lan). Chak minit: retire ekspire yo, emèt si chanje.
        expiryTimer = Timer.periodic(const Duration(minutes: 1), (_) {
          final items = _cachedItems;
          if (closed || items == null) return;
          final live = items.where((i) => !i.isExpired).toList();
          if (live.length != items.length) {
            _cachedItems = live;
            _persistSoon();
            emitCurrent();
          }
          // Aksè revoke (kontak siprime) disparèt nan 1 minit.
          unawaited(refreshStatuses());
        });
        _resyncCallback = resync;
        if (_cachedItems != null) {
          emitCurrent();
        } else {
          unawaited(
            _loadPersisted(uid).then((_) {
              if (!closed && _cachedItems != null) emitCurrent();
            }),
          );
        }
        _seenUpdatedCallbacks.add(emitCurrent);
        AuthService.instance.contactNamesNotifier.addListener(emitCurrent);
        AuthService.instance.profileUpdateNotifier
            .addListener(onProfileUpdated);
        AdminService.instance.adminIdsNotifier.addListener(emitCurrent);
        unawaited(AdminService.instance.loadAdminIds());
        unawaited(AuthService.instance.loadContactNamesByPhone());
        unawaited(refreshSeen());

        statusSub = _client
            .from('statuses')
            .stream(primaryKey: ['id'])
            .gt('expires_at', DateTime.now().toUtc().toIso8601String())
            .order('created_at', ascending: false)
            .limit(300)
            .listen(
              (rows) {
                if (closed) return;
                // Filtre ekspirasyon anvan tout bagay: tab la ka
                // gen ansyen liy, yo pa janm parèt ni rete nan kach.
                // Afichaj la enstantane; pwofil an dirèk yo (C47)
                // rafrechi an paralèl, san bloke lis la.
                _cachedItems = rows
                    .map(StatusItem.fromRow)
                    .where((i) => !i.isExpired)
                    .toList();
                _warmStatusPhotos(_cachedItems!);
                _persistSoon();
                unawaited(refreshProfiles());
                emitCurrent();
              },
              onError: (Object error) {
                if (!closed && _cachedItems == null) {
                  controller.addError(error);
                }
              },
            );

        viewsChannel = _client.channel(
          'ken-status-views-$uid-${DateTime.now().microsecondsSinceEpoch}',
        );
        viewsChannel!.onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'status_views',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'viewer_id',
            value: uid,
          ),
          callback: (payload) {
            final statusId = payload.newRecord['status_id']?.toString();
            if (statusId != null && _cachedSeenIds.add(statusId)) {
              _persistSoon();
              emitCurrent();
            }
          },
        );
        viewsChannel!.onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'profiles',
          callback: (payload) {
            // Foto/non piblik chanje: statut la mete ajou
            // enstantaneman pou tout moun.
            final row = Map<String, dynamic>.from(payload.newRecord);
            final id = row['id']?.toString();
            if (id == null) return;
            _cachedProfilesById = {..._cachedProfilesById, id: row};
            _persistSoon();
            emitCurrent();
          },
        );
        var firstSubscribe = true;
        viewsChannel!.subscribe((status, _) {
          if (status != RealtimeSubscribeStatus.subscribed) return;
          if (firstSubscribe) {
            firstSubscribe = false;
          } else {
            resync();
          }
        });
      },
      onCancel: () {
        closed = true;
        expiryTimer?.cancel();
        if (_resyncCallback == resync) _resyncCallback = null;
        _seenUpdatedCallbacks.remove(emitCurrent);
        AuthService.instance.contactNamesNotifier.removeListener(emitCurrent);
        AuthService.instance.profileUpdateNotifier
            .removeListener(onProfileUpdated);
        AdminService.instance.adminIdsNotifier.removeListener(emitCurrent);
        unawaited(statusSub?.cancel() ?? Future<void>.value());
        final ch = viewsChannel;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  Future<Map<String, dynamic>> _myProfile() async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final cached = AuthService.instance.cachedMyProfile;
    if (cached != null && cached['id']?.toString() == uid) {
      return Map<String, dynamic>.from(cached);
    }
    final rows = await _client
        .from('profiles')
        .select()
        .eq('id', uid)
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw AuthException(AppSettings.instance.t('profileNotFound'));
    return Map<String, dynamic>.from(rows.first);
  }

  Future<void> _insertStatus(Map<String, dynamic> values) async {
    final profile = await _myProfile();
    // expires_at = now() + 24h sou sèvè a (default + trigger SQL):
    // revèy telefòn lan pa deside lavi statut la ankò.
    final rows = await _client
        .from('statuses')
        .insert({
          'owner_id': profile['id'],
          'owner_name': profile['display_name'] ?? '',
          'owner_phone': profile['phone'] ?? '',
          'owner_photo_url': profile['photo_url'],
          ...values,
        })
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('publicationRefused'));
  }

  // ---------------------------------------------------------------
  // Piblikasyon an background VIZIB (2026-12-21)
  // ---------------------------------------------------------------

  void _notifyPending() {
    pendingNotifier.value = List<PendingStatus>.of(pendingNotifier.value);
  }

  Future<void> _persistPending() async {
    final uid = _cacheOwnerId ?? myId;
    if (uid == null) return;
    try {
      await OfflineCache.instance.saveMerged(uid, {
        'status_pending': [
          for (final j in pendingNotifier.value)
            if (j.ownerId == uid) j.toJson(),
        ],
      });
    } catch (_) {}
  }

  /// Reprann travay ki te sove yo (app la te fèmen pandan
  /// piblikasyon an): yo reparèt sou sèk la epi yo kontinye.
  Future<void> _loadPending(String uid) async {
    if (_pendingLoaded) return;
    _pendingLoaded = true;
    try {
      final data = await OfflineCache.instance.load(uid);
      final raw = data?['status_pending'];
      if (raw is List && raw.isNotEmpty) {
        final jobs = [
          for (final r in raw)
            if (r is Map) PendingStatus.fromJson(Map<String, dynamic>.from(r)),
        ].where((j) => j.ownerId == uid).toList();
        // Medya ki disparèt sou disk la: travay la pa ka ale,
        // li make echwe (vizib), li pa disparèt an silans.
        for (final job in jobs) {
          final path = job.localPath;
          if (job.kind != 'text' &&
              (path == null || !await File(path).exists())) {
            job.phase = PendingStatusPhase.failed;
          }
        }
        final known = pendingNotifier.value.map((j) => j.id).toSet();
        pendingNotifier.value = [
          ...pendingNotifier.value,
          for (final j in jobs)
            if (!known.contains(j.id)) j,
        ];
        unawaited(_processPending());
      }
    } catch (_) {}
  }

  Future<Directory> _pendingDir() async {
    final dir = await getApplicationDocumentsDirectory();
    final pending = Directory('${dir.path}/pending_status');
    await pending.create(recursive: true);
    return pending;
  }

  String _newJobId() =>
      '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';

  Future<PendingStatus> _enqueue(PendingStatus job) async {
    pendingNotifier.value = [...pendingNotifier.value, job];
    await _persistPending();
    unawaited(_processPending());
    return job;
  }

  /// Anfile yon statut tèks: paj la ka fèmen touswit apre.
  Future<PendingStatus> enqueueText({
    required String text,
    required int textColor,
    required int bgIndex,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    return _enqueue(PendingStatus(
      id: _newJobId(),
      ownerId: uid,
      kind: 'text',
      caption: text.trim(),
      textColor: textColor,
      bgIndex: bgIndex,
      durationMs: 5000,
    ));
  }

  /// Anfile yon statut foto: bytes yo sove sou telefòn lan
  /// anvan paj la fèmen, upload la fèt an background.
  Future<PendingStatus> enqueuePhoto({
    required List<int> bytes,
    required String extension,
    required String caption,
  }) async {
    if (bytes.length > ChatService.maxPhotoBytes) {
      throw const FormatException('photoTooLarge');
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    final id = _newJobId();
    final ext = extension.isEmpty ? 'jpg' : extension;
    final file = File('${(await _pendingDir()).path}/$id.$ext');
    await file.writeAsBytes(bytes, flush: true);
    return _enqueue(PendingStatus(
      id: id,
      ownerId: uid,
      kind: 'photo',
      caption: caption.trim(),
      localPath: file.path,
      extension: ext,
      durationMs: 5000,
    ));
  }

  /// Anfile yon statut videyo: fichye a kopye sou telefòn lan,
  /// konpresyon + trim 14 s + upload fèt an background vizib.
  Future<PendingStatus> enqueueVideo({
    required String filePath,
    required String extension,
    required String caption,
    required int startMs,
    int sourceDurationMs = 0,
  }) async {
    final source = File(filePath);
    if (await source.length() > KenVideoCompressor.maxSourceBytes) {
      throw const FormatException('videoTooLarge');
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    final id = _newJobId();
    final ext = extension.isEmpty ? 'mp4' : extension;
    final copy = File('${(await _pendingDir()).path}/$id.$ext');
    await source.copy(copy.path);
    return _enqueue(PendingStatus(
      id: id,
      ownerId: uid,
      kind: 'video',
      caption: caption.trim(),
      localPath: copy.path,
      extension: ext,
      startMs: startMs,
      durationMs: 14000,
      sourceDurationMs: sourceDurationMs,
    ));
  }

  /// Anfile yon statut vokal.
  Future<PendingStatus> enqueueVoice({
    required List<int> bytes,
    required int durationMs,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    final id = _newJobId();
    final file = File('${(await _pendingDir()).path}/$id.m4a');
    await file.writeAsBytes(bytes, flush: true);
    return _enqueue(PendingStatus(
      id: id,
      ownerId: uid,
      kind: 'voice',
      caption: '',
      localPath: file.path,
      extension: 'm4a',
      durationMs: durationMs,
    ));
  }

  /// Re-eseye yon piblikasyon ki echwe (bouton sou ekran an).
  void retryPending(String id) {
    for (final job in pendingNotifier.value) {
      if (job.id == id && job.isFailed) {
        job.phase = PendingStatusPhase.queued;
        job.progress = 0;
      }
    }
    _notifyPending();
    unawaited(_processPending());
  }

  /// Efase yon piblikasyon an atant, sou desizyon moun lan.
  Future<void> discardPending(String id) async {
    final jobs = pendingNotifier.value.where((j) => j.id == id).toList();
    pendingNotifier.value = [
      for (final j in pendingNotifier.value)
        if (j.id != id) j,
    ];
    await _persistPending();
    for (final job in jobs) {
      await _deleteJobFiles(job);
    }
  }

  Future<void> _deleteJobFiles(PendingStatus job) async {
    final path = job.localPath;
    if (path == null) return;
    for (final candidate in [path, '$path.cmp.mp4']) {
      try {
        await File(candidate).delete();
      } catch (_) {}
    }
  }

  /// Trete file a youn apre lòt: konprese (videyo), monte,
  /// pibliye. Echèk = travay la rete vizib ak bouton re-esè,
  /// li pa janm disparèt an silans.
  Future<void> _processPending() async {
    if (_processingPending) return;
    _processingPending = true;
    try {
      while (true) {
        final uid = myId;
        if (uid == null) return;
        final next = pendingNotifier.value
            .where(
                (j) => j.ownerId == uid && j.phase == PendingStatusPhase.queued)
            .firstOrNull;
        if (next == null) return;
        try {
          await _runJob(next);
          pendingNotifier.value = [
            for (final j in pendingNotifier.value)
              if (j.id != next.id) j,
          ];
          await _persistPending();
          await _deleteJobFiles(next);
          _resyncCallback?.call();
        } catch (_) {
          next.phase = PendingStatusPhase.failed;
          next.progress = 0;
          _notifyPending();
          await _persistPending();
        }
      }
    } finally {
      _processingPending = false;
    }
  }

  Future<void> _runJob(PendingStatus job) async {
    switch (job.kind) {
      case 'text':
        job.phase = PendingStatusPhase.uploading;
        _notifyPending();
        await _insertStatus({
          'kind': 'text',
          'text_content': job.caption,
          'text_color': job.textColor,
          'bg_index': job.bgIndex,
          'duration_ms': 5000,
        });
      case 'photo':
        job.phase = PendingStatusPhase.uploading;
        _notifyPending();
        final bytes = await File(job.localPath!).readAsBytes();
        final url = await _uploadMedia(bytes, job.extension, 'image/jpeg');
        await _insertStatus({
          'kind': 'photo',
          'text_content': job.caption,
          'media_url': url,
          'duration_ms': 5000,
        });
      case 'voice':
        job.phase = PendingStatusPhase.uploading;
        _notifyPending();
        final bytes = await File(job.localPath!).readAsBytes();
        final url = await _uploadMedia(bytes, 'm4a', 'audio/mp4');
        await _insertStatus({
          'kind': 'voice',
          'media_url': url,
          'duration_ms': job.durationMs,
        });
      case 'video':
        // Konpresyon + trim vrèman sou telefòn lan anvan
        // upload: sèvè a resevwa anviwon 2-3 MB sèlman.
        job.phase = PendingStatusPhase.compressing;
        job.progress = 0;
        _notifyPending();
        final compressed = await KenVideoCompressor.compressTrim(
          sourcePath: job.localPath!,
          outputPath: '${job.localPath}.cmp.mp4',
          startMs: job.startMs,
          segmentMs: 14000,
          sourceDurationMs: job.sourceDurationMs,
          onProgress: (p) {
            job.progress = p;
            _notifyPending();
          },
        );
        job.phase = PendingStatusPhase.uploading;
        job.progress = 1;
        _notifyPending();
        final file = File(compressed.path);
        if (await file.length() > ChatService.maxVideoBytes) {
          throw const FormatException('videoTooLarge');
        }
        final uid = myId;
        if (uid == null) {
          throw AuthException(AppSettings.instance.t('notSignedIn'));
        }
        final unique =
            '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
        final path = '$uid/$unique.mp4';
        final url = await R2MediaService.instance.uploadFile(
          kind: 'status',
          key: 'status/$path',
          file: file,
          contentType: 'video/mp4',
        );
        await _insertStatus({
          'kind': 'video',
          'text_content': job.caption,
          'media_url': url,
          'media_start_ms': compressed.startMs,
          'duration_ms': 14000,
        });
      default:
        throw StateError('unknown status kind ${job.kind}');
    }
  }

  Future<void> publishText({
    required String text,
    required int textColor,
    required int bgIndex,
  }) {
    return _insertStatus({
      'kind': 'text',
      'text_content': text.trim(),
      'text_color': textColor,
      'bg_index': bgIndex,
      'duration_ms': 5000,
    });
  }

  Future<String> _uploadMedia(
    List<int> bytes,
    String extension,
    String contentType,
  ) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final unique =
        '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
    final path = '$uid/$unique.$extension';
    return R2MediaService.instance.uploadBytes(
      kind: 'status',
      key: 'status/$path',
      bytes: bytes,
      contentType: contentType,
    );
  }

  Future<void> publishPhoto({
    required List<int> bytes,
    required String extension,
    required String caption,
  }) async {
    if (bytes.length > ChatService.maxPhotoBytes) {
      throw const FormatException('photoTooLarge');
    }
    final url = await _uploadMedia(bytes, extension, 'image/jpeg');
    await _insertStatus({
      'kind': 'photo',
      'text_content': caption.trim(),
      'media_url': url,
      'duration_ms': 5000,
    });
  }

  Future<void> publishVideo({
    required List<int> bytes,
    required String extension,
    required String caption,
    required int startMs,
  }) async {
    if (bytes.length > ChatService.maxVideoBytes) {
      throw const FormatException('videoTooLarge');
    }
    final url = await _uploadMedia(bytes, extension, 'video/mp4');
    await _insertStatus({
      'kind': 'video',
      'text_content': caption.trim(),
      'media_url': url,
      'media_start_ms': startMs,
      'duration_ms': 14000,
    });
  }

  /// Videyo statut apati fichye a (vag 2): okenn chajman RAM.
  Future<void> publishVideoFile({
    required String filePath,
    required String extension,
    required String caption,
    required int startMs,
  }) async {
    final file = File(filePath);
    if (await file.length() > ChatService.maxVideoBytes) {
      throw const FormatException('videoTooLarge');
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final unique =
        '${DateTime.now().millisecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
    final path = '$uid/$unique.$extension';
    final url = await R2MediaService.instance.uploadFile(
      kind: 'status',
      key: 'status/$path',
      file: file,
      contentType: 'video/mp4',
    );
    await _insertStatus({
      'kind': 'video',
      'text_content': caption.trim(),
      'media_url': url,
      'media_start_ms': startMs,
      'duration_ms': 14000,
    });
  }

  Future<void> publishVoice({
    required List<int> bytes,
    required int durationMs,
  }) async {
    final url = await _uploadMedia(bytes, 'm4a', 'audio/mp4');
    await _insertStatus({
      'kind': 'voice',
      'media_url': url,
      'duration_ms': durationMs,
    });
  }

  Future<void> deleteStatus(StatusItem item) async {
    final rows = await _client
        .from('statuses')
        .delete()
        .eq('id', item.id)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw StateError(AppSettings.instance.t('deleteRefused'));
    }
    _cachedItems = _cachedItems?.where((i) => i.id != item.id).toList();
    for (final cb in List<void Function()>.from(_seenUpdatedCallbacks)) {
      cb();
    }
    final url = item.mediaUrl;
    if (url != null && R2MediaService.isRef(url)) {
      await R2MediaService.instance.deleteRef(url);
    } else if (url != null && url.contains('/statuses/')) {
      try {
        final path = url.split('/statuses/').last.split('?').first;
        await _client.storage.from('statuses').remove([path]);
      } catch (_) {
        // Fichye a pa bloke efasman an.
      }
    }
  }

  // Vag 2: file « wè » dedublike ak re-esè limite. Anvan: chak
  // echèk te kreye yon Timer 5s san fen, yo anpile offline.
  // Kounya: yon sèl timer, backoff 5s/15s/45s, apre sa li rete
  // an atant jous pwochen resync/rekoneksyon an relanse l.
  final Set<String> _pendingSeenIds = {};
  Timer? _seenRetryTimer;
  int _seenAttempts = 0;

  Future<void> markSeen(String statusId) async {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    if (_cachedSeenIds.contains(statusId)) return;
    _pendingSeenIds.add(statusId);
    await _flushPendingSeen(uid);
  }

  Future<void> _flushPendingSeen(String uid) async {
    if (_pendingSeenIds.isEmpty || _cacheOwnerId != uid) return;
    final batch = _pendingSeenIds.toList();
    try {
      await _client
          .from('status_views')
          .upsert([
            for (final id in batch)
              {'status_id': id, 'viewer_id': uid},
          ], onConflict: 'status_id,viewer_id')
          .timeout(const Duration(seconds: 15));
      if (_cacheOwnerId != uid) return;
      _pendingSeenIds.removeAll(batch);
      _seenAttempts = 0;
      var changed = false;
      for (final id in batch) {
        if (_cachedSeenIds.add(id)) changed = true;
      }
      if (changed) {
        _persistSoon();
        for (final cb in List<void Function()>.from(_seenUpdatedCallbacks)) {
          cb();
        }
      }
    } catch (_) {
      if (_seenAttempts >= 3) return; // rete an atant, resync relanse
      _seenAttempts++;
      _seenRetryTimer?.cancel();
      _seenRetryTimer = Timer(
        Duration(seconds: 5 * _seenAttempts * _seenAttempts),
        () {
          if (_cacheOwnerId == uid) unawaited(_flushPendingSeen(uid));
        },
      );
    }
  }

  /// Kantite moun ki wè + ki renmen yon statut (pou pwopriyetè a).
  Future<({int views, int likes})> counts(String statusId) async {
    final results = await Future.wait([
      _client
          .from('status_views')
          .select('viewer_id')
          .eq('status_id', statusId)
          .count(CountOption.exact)
          .timeout(const Duration(seconds: 15)),
      _client
          .from('status_likes')
          .select('user_id')
          .eq('status_id', statusId)
          .count(CountOption.exact)
          .timeout(const Duration(seconds: 15)),
    ]);
    return (views: results[0].count, likes: results[1].count);
  }

  /// Lis moun ki gade statut la an tan reyèl (pou pwopriyetè a):
  /// foto, non, kilè yo gade l, apati vrè done sèvè a.
  Stream<List<StatusViewer>> viewersStream(StatusItem item) {
    return (_viewersShared.putIfAbsent(
      item.id,
      () => SharedStream<List<StatusViewer>>(
        () => _viewersSource(item),
        onTeardown: () => _viewersShared.remove(item.id),
      ),
    )).stream;
  }

  Stream<List<StatusViewer>> _viewersSource(StatusItem item) {
    return _client
        .from('status_views')
        .stream(primaryKey: ['status_id', 'viewer_id'])
        .eq('status_id', item.id)
        .asyncMap((rows) async {
          final ids = rows
              .map((r) => r['viewer_id'] as String)
              .where((id) => id != item.ownerId)
              .toSet()
              .toList();
          var profilesById = <String, Map<String, dynamic>>{};
          if (ids.isNotEmpty) {
            try {
              final profiles = await _client
                  .from('profiles')
                  .select('id, phone, photo_url')
                  .inFilter('id', ids)
                  .timeout(const Duration(seconds: 15));
              profilesById = {
                for (final p in profiles)
                  p['id'] as String: Map<String, dynamic>.from(p),
              };
            } catch (_) {
              // Non yo pa bloke lis la.
            }
          }
          return buildViewers(
            rows.map(Map<String, dynamic>.from).toList(),
            profilesById,
            item.ownerId,
            contactNamesByPhone:
                AuthService.instance.contactNamesNotifier.value,
          );
        });
  }

  /// Lis moun ki renmen statut la an tan reyèl (pou pwopriyetè a):
  /// foto, non, kilè yo renmen l, apati vrè done sèvè a.
  Stream<List<StatusViewer>> likersStream(StatusItem item) {
    return (_likersShared.putIfAbsent(
      item.id,
      () => SharedStream<List<StatusViewer>>(
        () => _likersSource(item),
        onTeardown: () => _likersShared.remove(item.id),
      ),
    )).stream;
  }

  Stream<List<StatusViewer>> _likersSource(StatusItem item) {
    return _client
        .from('status_likes')
        .stream(primaryKey: ['status_id', 'user_id'])
        .eq('status_id', item.id)
        .asyncMap((rows) async {
          final ids = rows
              .map((r) => r['user_id'] as String)
              .where((id) => id != item.ownerId)
              .toSet()
              .toList();
          var profilesById = <String, Map<String, dynamic>>{};
          if (ids.isNotEmpty) {
            try {
              final profiles = await _client
                  .from('profiles')
                  .select('id, phone, photo_url')
                  .inFilter('id', ids)
                  .timeout(const Duration(seconds: 15));
              profilesById = {
                for (final p in profiles)
                  p['id'] as String: Map<String, dynamic>.from(p),
              };
            } catch (_) {
              // Non yo pa bloke lis la.
            }
          }
          return buildLikers(
            rows.map(Map<String, dynamic>.from).toList(),
            profilesById,
            item.ownerId,
            contactNamesByPhone:
                AuthService.instance.contactNamesNotifier.value,
          );
        });
  }

  Future<bool> hasLiked(String statusId) async {
    final uid = myId;
    if (uid == null) return false;
    final rows = await _client
        .from('status_likes')
        .select('user_id')
        .eq('status_id', statusId)
        .eq('user_id', uid)
        .limit(1)
        .timeout(const Duration(seconds: 15));
    return rows.isNotEmpty;
  }

  /// J'aime: peze pou renmen, peze ankò pou retire l.
  Future<bool> toggleLike(String statusId) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    if (!_likeInFlight.add(statusId)) {
      return hasLiked(statusId);
    }
    try {
      if (await hasLiked(statusId)) {
        await _client
            .from('status_likes')
            .delete()
            .eq('status_id', statusId)
            .eq('user_id', uid)
            .timeout(const Duration(seconds: 15));
        return false;
      }
      await _client
          .from('status_likes')
          .upsert(
            {'status_id': statusId, 'user_id': uid},
            onConflict: 'status_id,user_id',
            ignoreDuplicates: true,
          )
          .timeout(const Duration(seconds: 15));
      return true;
    } finally {
      _likeInFlight.remove(statusId);
    }
  }

  /// Komante statut yon moun: repons lan ale bay li ENSTANTANEMAN nan
  /// chat la (jan WhatsApp), ak aperçu statut la klikab nan bul la.
  /// Lis Réponses statut la rete tou, sou sèvè a.
  Future<void> reply(StatusItem item, String body) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    // Profil nan kach + diskisyon an an paralèl: 2 ale-retou.
    // Menm esè a (menm statut + menm tèks) kenbe menm id yo:
    // re-esè apre erè pa kreye doublon ni nan chat ni nan repons.
    final key = '${item.id}|${body.trim()}';
    final attempt = _replyAttempts.putIfAbsent(
      key,
      () => (
        statusId: ChatService.instance.newMessageId(),
        messageId: ChatService.instance.newMessageId(),
      ),
    );
    final profileFuture = _myProfile();
    final conversationFuture = ChatService.instance.conversationWith(
      item.ownerId,
    );
    final profile = await profileFuture;
    final conversationId = await conversationFuture;
    await ChatService.instance.sendText(
      conversationId,
      body,
      messageId: attempt.messageId,
      statusId: item.id,
      statusKind: item.kind,
      statusText: item.textContent,
      statusMediaUrl: item.mediaUrl,
      statusOwnerId: item.ownerId,
    );
    await _client
        .from('status_replies')
        .upsert(
          {
            'id': attempt.statusId,
            'status_id': item.id,
            'owner_id': item.ownerId,
            'sender_id': uid,
            'sender_name': profile['display_name'] ?? '',
            'body': body.trim(),
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        )
        .timeout(const Duration(seconds: 15));
    _replyAttempts.remove(key);
  }

  /// Yon statut pa id li, apati sèvè a (pou louvri l depi chat la).
  /// Null si li ekspire, efase, oswa ou pa ka wè l ankò.
  Future<StatusItem?> statusById(String statusId) async {
    final rows = await _client
        .from('statuses')
        .select()
        .eq('id', statusId)
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) return null;
    final item = StatusItem.fromRow(Map<String, dynamic>.from(rows.first));
    return item.isExpired ? null : item;
  }

  Future<List<Map<String, dynamic>>> repliesFor(String statusId) async {
    final rows = await _client
        .from('status_replies')
        .select()
        .eq('status_id', statusId)
        .order('created_at')
        .limit(200)
        .timeout(const Duration(seconds: 15));
    final replies = rows.map(Map<String, dynamic>.from).toList();
    if (replies.isEmpty) return replies;
    final senderIds = replies
        .map((r) => r['sender_id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    final phoneById = <String, String>{};
    final photoById = <String, String?>{};
    if (senderIds.isNotEmpty) {
      try {
        final profiles = await _client
            .from('profiles')
            .select('id, phone, photo_url')
            .inFilter('id', senderIds)
            .timeout(const Duration(seconds: 15));
        for (final p in profiles) {
          final id = p['id']?.toString() ?? '';
          final phone = p['phone']?.toString() ?? '';
          if (id.isNotEmpty && phone.isNotEmpty) {
            phoneById[id] = phone;
          }
          if (id.isNotEmpty) {
            photoById[id] = p['photo_url']?.toString();
          }
        }
      } catch (_) {}
    }
    final namesMap = await AuthService.instance.loadContactNamesByPhone();
    for (final reply in replies) {
      final senderId = reply['sender_id']?.toString() ?? '';
      final phone = phoneById[senderId] ?? '';
      reply['sender_photo_url'] = photoById[senderId];
      if (phone.isNotEmpty) {
        reply['sender_name'] = resolveContactDisplayName(
          savedContactName:
              namesMap[phone] ?? namesMap[KmConfig.normalizePhone(phone)],
          phone: phone,
        );
      }
    }
    return replies;
  }

  /// Moun mwen maske yo: yo pa wè statut mwen.
  Future<Set<String>> hiddenUserIds() async {
    final uid = myId;
    if (uid == null) return {};
    final rows = await _client
        .from('status_hidden_from')
        .select('hidden_user_id')
        .eq('owner_id', uid)
        .timeout(const Duration(seconds: 15));
    return rows.map((r) => r['hidden_user_id'] as String).toSet();
  }

  /// Maske/demaske yon moun. Pa definitif: ou ka chanje l nenpòt lè.
  Future<void> setHidden(String userId, bool hidden) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    if (hidden) {
      final rows = await _client
          .from('status_hidden_from')
          .upsert({
            'owner_id': uid,
            'hidden_user_id': userId,
          }, onConflict: 'owner_id,hidden_user_id')
          .select()
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) throw StateError(AppSettings.instance.t('saveRefused'));
    } else {
      await _client
          .from('status_hidden_from')
          .delete()
          .eq('owner_id', uid)
          .eq('hidden_user_id', userId)
          .timeout(const Duration(seconds: 15));
    }
  }
}
