import 'dart:async';

import 'app_settings.dart';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cached_image.dart';
import 'chat_service.dart' show isUuid;
import 'ken_log.dart';
import 'offline_cache.dart';
import 'shared_stream.dart';
import 'r2_media_service.dart';

/// Admin Ken Messenger: wòl la sou sèvè a sèlman (tab admin_users,
/// okenn policy ekriti pou kliyan an: sèl dashboard/SQL ka mete admin).
/// Sèl Kendy admin. Tout bagay an tan reyèl, okenn demo, okenn local:
/// kach memwa a se yon kopi pou afichaj enstantane, sèvè a rete verite a.
/// Admin lan pa li mesaj prive moun: li wè sèlman rapò yo voye ba li
/// ak mesaj moun ekri l nan chan anvlòp la (diskisyon paralèl la).

/// Fond Akèy / Pwofil admin lan chwazi pou tout moun (sèvè).
/// null = fond defò a.
class AppBackgrounds {
  const AppBackgrounds({this.homeUrl, this.profileUrl});

  final String? homeUrl;
  final String? profileUrl;

  factory AppBackgrounds.fromRows(List<dynamic> rows) {
    String? home;
    String? profile;
    for (final r in rows) {
      if (r is! Map) continue;
      final url = r['image_url']?.toString();
      if (url == null || url.isEmpty) continue;
      if (r['key'] == 'home') home = url;
      if (r['key'] == 'profile') profile = url;
    }
    return AppBackgrounds(homeUrl: home, profileUrl: profile);
  }

  Map<String, dynamic> toCache() => {
        'home': homeUrl,
        'profile': profileUrl,
      };

  factory AppBackgrounds.fromCache(Map<dynamic, dynamic> data) {
    return AppBackgrounds(
      homeUrl: data['home']?.toString(),
      profileUrl: data['profile']?.toString(),
    );
  }

  String get signature => '${homeUrl ?? ''}|${profileUrl ?? ''}';

  /// Pwen 17: repons pasyèl siyal fèb pa efase lòt fond lan.
  AppBackgrounds keepKnown(AppBackgrounds? known) => AppBackgrounds(
        homeUrl: (homeUrl == null || homeUrl!.isEmpty)
            ? known?.homeUrl
            : homeUrl,
        profileUrl: (profileUrl == null || profileUrl!.isEmpty)
            ? known?.profileUrl
            : profileUrl,
      );
}

class Announcement {
  const Announcement({
    required this.id,
    required this.authorId,
    required this.title,
    required this.body,
    required this.createdAt,
    this.imageUrl,
    this.imageUrls = const [],
  });

  final String id;
  final String authorId;
  final String title;
  final String body;
  final DateTime createdAt;

  /// Premye foto anons la (null = anons tèks sèlman).
  /// Rete pou banyè akèy la ak ansyen vèsyon yo.
  final String? imageUrl;

  /// Tout foto anons la nan lòd yo (carousel la).
  final List<String> imageUrls;

  /// Foto yo pou afiche: lis la si l la, sinon ansyen foto sèl la.
  List<String> get photos => imageUrls.isNotEmpty
      ? imageUrls
      : (imageUrl == null ? const [] : [imageUrl!]);

  Map<String, dynamic> toRow() => {
        'id': id,
        'author_id': authorId,
        'title': title,
        'body': body,
        'image_url': imageUrl,
        'image_urls': photos,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  factory Announcement.fromRow(Map<String, dynamic> row) => Announcement(
        id: row['id'].toString(),
        authorId: (row['author_id'] ?? '').toString(),
        title: (row['title'] ?? '').toString(),
        body: (row['body'] ?? '').toString(),
        imageUrl: (row['image_url'] as String?)?.isNotEmpty == true
            ? row['image_url'].toString()
            : null,
        imageUrls: [
          for (final u in (row['image_urls'] as List? ?? const []))
            if (u.toString().isNotEmpty) u.toString(),
        ],
        createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
      );
}

class UserReport {
  const UserReport({
    required this.id,
    required this.reporterId,
    required this.reportedId,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reporterName = '',
    this.reporterPhone = '',
    this.reporterPhotoUrl,
    this.reportedName = '',
    this.reportedPhone = '',
    this.reportedPhotoUrl,
  });

  final String id;
  final String reporterId;
  final String reportedId;
  final String reason;

  /// 'open' | 'resolved'
  final String status;
  final DateTime createdAt;
  final String reporterName;
  final String reporterPhone;
  final String? reporterPhotoUrl;
  final String reportedName;
  final String reportedPhone;
  final String? reportedPhotoUrl;

  bool get isOpen => status == 'open';
}

/// Rapò salon/kont (public.reports): siyale yon kont, yon salon
/// tèks/vokal oswa yon mesaj salon. Panel admin lan li l an tan
/// reyèl, apa de user_reports (ansyen rapò kont yo rete jan yo ye).
class SalonReport {
  const SalonReport({
    required this.id,
    required this.reporterId,
    required this.reason,
    required this.status,
    required this.createdAt,
    this.reportedUserId,
    this.salonId,
    this.messageId,
    this.details,
    this.adminNote,
    this.reporterName = '',
    this.reporterPhone = '',
    this.reporterPhotoUrl,
    this.reportedName = '',
    this.reportedPhone = '',
    this.reportedPhotoUrl,
    this.salonName = '',
    this.salonKind = '',
    this.messageBody = '',
    this.messageKind = '',
  });

  final String id;
  final String reporterId;
  final String? reportedUserId;
  final String? salonId;
  final String? messageId;

  /// 'spam' | 'harassment' | 'impersonation' | 'other'
  final String reason;
  final String? details;

  /// 'pending' | 'resolved' (ansyen rapò san kolòn = pending)
  final String status;
  final String? adminNote;
  final DateTime createdAt;
  final String reporterName;
  final String reporterPhone;
  final String? reporterPhotoUrl;
  final String reportedName;
  final String reportedPhone;
  final String? reportedPhotoUrl;

  /// Non salon an + 'text' | 'voice' (vid si salon an pa jwenn).
  final String salonName;
  final String salonKind;

  /// Kontni mesaj yo siyale a (si message_id la la epi lizib).
  final String messageBody;
  final String messageKind;

  bool get isPending => status != 'resolved';

  /// Kle tradiksyon rezon an nan app_settings.
  String get reasonLabelKey => switch (reason) {
        'spam' => 'reportReasonSpam',
        'harassment' => 'reportReasonHarassment',
        'impersonation' => 'reportReasonImpersonation',
        _ => 'reportReasonOther',
      };

  factory SalonReport.fromRow(Map<String, dynamic> r) => SalonReport(
        id: r['id'].toString(),
        reporterId: (r['reporter_id'] ?? '').toString(),
        reportedUserId: r['reported_user_id']?.toString(),
        salonId: r['salon_id']?.toString(),
        messageId: r['message_id']?.toString(),
        reason: (r['reason'] ?? 'other').toString(),
        details: r['details']?.toString(),
        status: (r['status'] ?? 'pending').toString(),
        adminNote: r['admin_note']?.toString(),
        createdAt: DateTime.tryParse('${r['created_at']}')?.toLocal() ??
            DateTime.now(),
      );

  SalonReport enriched({
    String reporterName = '',
    String reporterPhone = '',
    String? reporterPhotoUrl,
    String reportedName = '',
    String reportedPhone = '',
    String? reportedPhotoUrl,
    String salonName = '',
    String salonKind = '',
    String messageBody = '',
    String messageKind = '',
  }) =>
      SalonReport(
        id: id,
        reporterId: reporterId,
        reportedUserId: reportedUserId,
        salonId: salonId,
        messageId: messageId,
        reason: reason,
        details: details,
        status: status,
        adminNote: adminNote,
        createdAt: createdAt,
        reporterName: reporterName,
        reporterPhone: reporterPhone,
        reporterPhotoUrl: reporterPhotoUrl,
        reportedName: reportedName,
        reportedPhone: reportedPhone,
        reportedPhotoUrl: reportedPhotoUrl,
        salonName: salonName,
        salonKind: salonKind,
        messageBody: messageBody,
        messageKind: messageKind,
      );
}

/// Id rapò salon/kont TRETE yo sèlman ki seleksyone pou netwayaj
/// panel admin lan: yon rapò poko trete pa janm efase nan netwayaj.
List<String> salonCleanupIds(List<SalonReport> reports, Set<String> selected) =>
    [
      for (final r in reports)
        if (!r.isPending && selected.contains(r.id)) r.id,
    ];

/// Menm règ la pou rapò kontak yo (user_reports): trete sèlman.
List<String> userCleanupIds(List<UserReport> reports, Set<String> selected) => [
      for (final r in reports)
        if (!r.isOpen && selected.contains(r.id)) r.id,
    ];

/// Diskisyon Support netwaye nan panel admin lan: kache jous yon
/// nouvo mesaj apre lè netwayaj la fè l reparèt.
bool supportCleanupHidden(DateTime lastMessageAt, DateTime? hiddenAt) =>
    hiddenAt != null && !lastMessageAt.isAfter(hiddenAt);

class AdminUserRow {
  const AdminUserRow({
    required this.id,
    required this.name,
    required this.phone,
    required this.photoUrl,
    required this.createdAt,
    required this.isAdmin,
    required this.banned,
    required this.reportCount,
  });

  final String id;
  final String name;
  final String phone;
  final String? photoUrl;
  final DateTime? createdAt;
  final bool isAdmin;
  final bool banned;
  final int reportCount;
}

class AdminStats {
  const AdminStats({
    required this.users,
    required this.newToday,
    required this.newWeek,
    required this.openReports,
    required this.banned,
    required this.announcements,
    required this.supportConversations,
  });

  final int users;
  final int newToday;
  final int newWeek;
  final int openReports;
  final int banned;
  final int announcements;
  final int supportConversations;

  factory AdminStats.fromJson(Map<String, dynamic> json) {
    int value(String key) => (json[key] as num?)?.toInt() ?? 0;
    return AdminStats(
      users: value('users'),
      newToday: value('new_today'),
      newWeek: value('new_week'),
      openReports: value('open_reports'),
      banned: value('banned'),
      announcements: value('announcements'),
      supportConversations: value('support_conversations'),
    );
  }
}

/// Banyè anons lan: dènye anons lan + konbyen poko li.
typedef AnnouncementBannerData = ({Announcement? latest, int unread});

class AdminService {
  AdminService._();
  static final AdminService instance = AdminService._();

  SupabaseClient get _client => Supabase.instance.client;

  String? get myId {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Id admin yo (sèvè), pou badj la parèt toupatou enstantane.
  final ValueNotifier<Set<String>> adminIdsNotifier =
      ValueNotifier<Set<String>>(const {});

  bool _adminIdsLoaded = false;
  Future<Set<String>>? _adminIdsFuture;
  RealtimeChannel? _adminChannel;

  bool isAdminId(String? userId) =>
      userId != null && adminIdsNotifier.value.contains(userId);

  bool get iAmAdmin => isAdminId(myId);

  /// Chaje id admin yo yon fwa, apre realtime kenbe yo ajou.
  Future<Set<String>> loadAdminIds() {
    if (_adminIdsLoaded) return Future.value(adminIdsNotifier.value);
    return _adminIdsFuture ??= () async {
      // Kach senkronize a anvan: admin lan rekonèt tèt li menm san
      // net (Support la louvri panel la, pa chan an ak tèt li).
      // Sèvè a rete verite a: RLS la pwoteje tout aksyon admin yo.
      try {
        final cached = await OfflineCache.instance.load('admin-ids');
        final ids = cached?['ids'];
        if (ids is List && adminIdsNotifier.value.isEmpty) {
          adminIdsNotifier.value = ids.map((e) => e.toString()).toSet();
        }
      } catch (_) {}
      try {
        final rows = await _client
            .from('admin_users')
            .select('user_id')
            .timeout(const Duration(seconds: 15));
        final ids = rows.map((r) => r['user_id'].toString()).toSet();
        adminIdsNotifier.value = ids;
        _adminIdsLoaded = true;
        unawaited(
          OfflineCache.instance.save('admin-ids', {
            'owner': 'admin-ids',
            'ids': ids.toList(),
          }),
        );
        _listenAdminChanges();
        return ids;
      } catch (_) {
        // San net: kach la rete, app la kontinye.
        return adminIdsNotifier.value;
      } finally {
        _adminIdsFuture = null;
      }
    }();
  }

  /// Èske kont mwen an bloke sou sèvè a? (ekran kont bloke a)
  Future<bool> amIBanned() async {
    final uid = myId;
    if (uid == null) return false;
    try {
      final result =
          await _client.rpc('am_i_banned').timeout(const Duration(seconds: 10));
      return result == true;
    } catch (_) {
      try {
        final rows = await _client
            .from('user_bans')
            .select('user_id')
            .eq('user_id', uid)
            .limit(1)
            .timeout(const Duration(seconds: 10));
        return rows.isNotEmpty;
      } catch (_) {
        return false;
      }
    }
  }

  void _listenAdminChanges() {
    if (_adminChannel != null) return;
    try {
      _adminChannel = _client
          .channel('ken-admin-users')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'admin_users',
            callback: (_) {
              _adminIdsLoaded = false;
              unawaited(loadAdminIds());
            },
          )
          .subscribe();
    } catch (_) {}
  }

  /// Pwofil admin lan (pou chan anvlòp la): non, nimewo, foto sou sèvè a.
  Future<Map<String, dynamic>?> adminProfile() async {
    final ids = await loadAdminIds();
    if (ids.isEmpty) return null;
    final rows = await _client
        .from('profiles')
        .select('id, display_name, phone, photo_url')
        .inFilter('id', ids.toList())
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  /// Diskisyon paralèl ak admin lan (chan anvlòp la): kreye oswa jwenn
  /// li sou sèvè a. Li apa de diskisyon nòmal la, pa melanje.
  /// Kalite yon diskisyon ('direct' | 'support'), pou notifikasyon
  /// chan admin lan louvri chan paralèl la, pa diskisyon nòmal la.
  Future<String?> conversationKind(String conversationId) async {
    try {
      final rows = await _client
          .from('conversations')
          .select('kind')
          .eq('id', conversationId)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      if (rows.isEmpty) return null;
      return rows.first['kind']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<String> supportConversationId() async {
    final result = await _client
        .rpc('get_or_create_support_conversation')
        .timeout(const Duration(seconds: 15));
    final id = result?.toString();
    if (!isUuid(id)) {
      throw StateError(AppSettings.instance.t('supportDiscussionNotFound'));
    }
    return id!;
  }

  // ------------------------------------------------------------------------
  // Chif mesaj poko li sou anvlòp la (rebondi lè > 0, kanpe lè li).
  // ------------------------------------------------------------------------
  String? _unreadOwnerId;
  int? _cachedSupportUnread;

  SharedStream<int>? _supportUnreadShared;

  Stream<int> supportUnreadStream() {
    if (myId == null) return Stream.value(0);
    return (_supportUnreadShared ??= SharedStream<int>(
      _supportUnreadSource,
      onTeardown: () => _supportUnreadShared = null,
    ))
        .stream;
  }

  Stream<int> _supportUnreadSource() {
    final uid = myId;
    if (uid == null) return Stream.value(0);
    if (_unreadOwnerId != uid) {
      _unreadOwnerId = uid;
      _cachedSupportUnread = null;
    }
    late StreamController<int> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;

    Future<void> refresh() async {
      try {
        final convs = await _client
            .from('conversations')
            .select('id')
            .eq('kind', 'support')
            .or('user_low.eq.$uid,user_high.eq.$uid')
            .timeout(const Duration(seconds: 15));
        final ids = convs.map((c) => c['id'].toString()).toList();
        var count = 0;
        if (ids.isNotEmpty) {
          final response = await _client
              .from('messages')
              .select('id')
              .inFilter('conversation_id', ids)
              .neq('sender_id', uid)
              .isFilter('read_at', null)
              .count(CountOption.exact)
              .timeout(const Duration(seconds: 15));
          count = response.count;
        }
        _cachedSupportUnread = count;
        if (!closed) controller.add(count);
      } catch (_) {
        // San net: dènye chif konnen an rete afiche.
        if (!closed && _cachedSupportUnread != null) {
          controller.add(_cachedSupportUnread!);
        }
      }
    }

    void schedule() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 250), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<int>(
      onListen: () {
        if (_cachedSupportUnread != null) {
          controller.add(_cachedSupportUnread!);
        }
        unawaited(refresh());
        channel = _client
            .channel(
              'ken-support-unread-$uid-${DateTime.now().microsecondsSinceEpoch}',
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'messages',
              callback: (payload) {
                final sender = payload.newRecord['sender_id']?.toString();
                if (sender == uid &&
                    payload.eventType == PostgresChangeEvent.insert) {
                  return;
                }
                schedule();
              },
            )
            .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) schedule();
        });
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        final ch = channel;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  // ------------------------------------------------------------------------
  // Anons ofisyèl: sèl admin pibliye/siprime, tout moun li.
  // Siprime = efase sou sèvè a pou tout moun, enstantane.
  // ------------------------------------------------------------------------
  SharedStream<List<Announcement>>? _announcementsShared;
  List<Announcement>? _cachedAnnouncements;
  String? _announcementsSignature;

  /// Yon sèl abònman anons pataje + kach pèsistan: banyè a
  /// parèt enstantane apre relouvri, san pouse lis la desann.
  Stream<List<Announcement>> announcementsStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    return (_announcementsShared ??= SharedStream<List<Announcement>>(
      () => _announcementsSource(uid),
      onTeardown: () => _announcementsShared = null,
    ))
        .stream;
  }

  Stream<List<Announcement>> _announcementsSource(String uid) async* {
    if (_cachedAnnouncements != null) {
      yield _cachedAnnouncements!;
    } else {
      try {
        final data = await OfflineCache.instance.load(uid);
        final rows = data?['announcements'];
        if (rows is List && rows.isNotEmpty) {
          _cachedAnnouncements = [
            for (final r in rows)
              if (r is Map) Announcement.fromRow(Map<String, dynamic>.from(r)),
          ];
          yield _cachedAnnouncements!;
        }
      } catch (_) {}
    }
    yield* _client
        .from('announcements')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(100)
        .map((rows) {
          final list = rows
              .take(100)
              .map((r) => Announcement.fromRow(Map<String, dynamic>.from(r)))
              .toList();
          _cachedAnnouncements = list;
          final signature = list.map((a) => a.id).join(',');
          if (signature != _announcementsSignature) {
            _announcementsSignature = signature;
            unawaited(
              OfflineCache.instance.saveMerged(uid, {
                'announcements': [for (final a in list) a.toRow()],
              }),
            );
          }
          return list;
        });
  }

  SharedStream<AnnouncementBannerData>? _bannerShared;

  Stream<AnnouncementBannerData> announcementBannerStream() {
    if (myId == null) {
      return Stream.value((latest: null, unread: 0));
    }
    return (_bannerShared ??= SharedStream<AnnouncementBannerData>(
      _announcementBannerSource,
      onTeardown: () => _bannerShared = null,
    ))
        .stream;
  }

  Stream<AnnouncementBannerData> _announcementBannerSource() {
    final uid = myId;
    late StreamController<AnnouncementBannerData> controller;
    StreamSubscription<List<Announcement>>? sub;
    RealtimeChannel? channel;
    var announcements = const <Announcement>[];
    var readIds = const <String>{};
    var readsLoaded = false;
    var closed = false;

    void emit() {
      // Pa janm emèt anvan readIds yo chaje: badj la pa flache fo.
      if (closed || !readsLoaded) return;
      final unread = announcements.where((a) => !readIds.contains(a.id)).length;
      controller.add((
        latest: announcements.isEmpty ? null : announcements.first,
        unread: unread,
      ));
    }

    Timer? readsDebounce;
    Future<void> refreshReads() async {
      if (uid == null) {
        readsLoaded = true;
        emit();
        return;
      }
      try {
        final rows = await _client
            .from('announcement_reads')
            .select('announcement_id')
            .eq('user_id', uid)
            .timeout(const Duration(seconds: 15));
        readIds = rows.map((r) => r['announcement_id'].toString()).toSet();
        unawaited(
          OfflineCache.instance.saveMerged(uid, {
            'announcement_reads': readIds.toList(),
          }),
        );
      } catch (_) {
        // San net: badj la rete 0 olye fo chif; pwochen evènman an
        // re-eseye chaje readIds yo. Si kach la te bay readIds deja,
        // nou kenbe yo (kopi senkronize a) olye nou efase yo.
        if (readsLoaded) return;
        if (readIds.isEmpty) {
          readIds = announcements.map((a) => a.id).toSet();
        }
      }
      readsLoaded = true;
      emit();
    }

    void scheduleReads() {
      readsDebounce?.cancel();
      readsDebounce = Timer(const Duration(milliseconds: 300), () {
        if (!closed) unawaited(refreshReads());
      });
    }

    controller = StreamController<AnnouncementBannerData>(
      onListen: () {
        sub = announcementsStream().listen((list) {
          announcements = list;
          emit();
        }, onError: (_) {});
        // Kach reads la anvan, apre senkronizasyon sèvè a.
        if (uid != null) {
          unawaited(
            OfflineCache.instance.load(uid).then((data) {
              final rows = data?['announcement_reads'];
              if (!closed && rows is List && readIds.isEmpty) {
                readIds = rows.map((e) => e.toString()).toSet();
                emit();
              }
            }),
          );
        }
        unawaited(refreshReads());
        if (uid != null) {
          channel = _client
              .channel(
                'ken-announcement-reads-$uid-${DateTime.now().microsecondsSinceEpoch}',
              )
              .onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'announcement_reads',
                filter: PostgresChangeFilter(
                  type: PostgresChangeFilterType.eq,
                  column: 'user_id',
                  value: uid,
                ),
                callback: (payload) {
                  // Payload dirèk: ajoute id a lokalman, zewo requête.
                  final row = payload.newRecord;
                  final annId = row['announcement_id']?.toString();
                  if (payload.eventType == PostgresChangeEvent.insert &&
                      annId != null) {
                    if (!readIds.contains(annId)) {
                      readIds = {...readIds, annId};
                      emit();
                    }
                    return;
                  }
                  scheduleReads();
                },
              )
              .subscribe((status, _) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              scheduleReads();
            }
          });
        }
      },
      onCancel: () {
        closed = true;
        readsDebounce?.cancel();
        unawaited(sub?.cancel() ?? Future<void>.value());
        final ch = channel;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  bool _publishing = false;

  // ------------------------------------------------------------------------
  // Fond Akèy / Pwofil: sèl admin chwazi foto a nan panel la, tout
  // moun wè l an tan reyèl. 0 local, 0 demo: foto a sou sèvè a
  // (bucket app-backgrounds), URL la nan tab app_backgrounds.
  // Kach la se kopi senkronize pou afichaj enstantane sèlman.
  // ------------------------------------------------------------------------
  static const int maxBackgroundBytes = 15 * 1024 * 1024;

  SharedStream<AppBackgrounds>? _backgroundsShared;
  AppBackgrounds? _cachedBackgrounds;
  String? _backgroundsSignature;

  /// Fond konnen yo (memwa), pou premye frame lan san fond defò.
  AppBackgrounds? get cachedBackgrounds => _cachedBackgrounds;

  /// Demaraj: fond yo soti nan kach disk la anvan premye ekran
  /// an, foto yo prechaje. Offline, fond admin lan rete parèt.
  Future<void> preloadBackgrounds() async {
    final uid = myId;
    if (uid == null || _cachedBackgrounds != null) return;
    try {
      final data = await OfflineCache.instance.load(uid);
      final cached = data?['app_backgrounds'];
      if (cached is Map) {
        _cachedBackgrounds = AppBackgrounds.fromCache(cached);
        // Dekode fond yo anvan premye frame lan (pèmanan):
        // okenn fond defò / flash lè app la re-louvri.
        await Future.wait([
          CachedImageCache.warmDecoded(_cachedBackgrounds?.homeUrl,
              decodeWidth: 1440),
          CachedImageCache.warmDecoded(_cachedBackgrounds?.profileUrl,
              decodeWidth: 1440),
        ]);
      }
    } catch (_) {}
  }

  Stream<AppBackgrounds> backgroundsStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const AppBackgrounds());
    return (_backgroundsShared ??= SharedStream<AppBackgrounds>(
      () => _backgroundsSource(uid),
      onTeardown: () => _backgroundsShared = null,
    ))
        .stream;
  }

  Stream<AppBackgrounds> _backgroundsSource(String uid) async* {
    if (_cachedBackgrounds != null) {
      yield _cachedBackgrounds!;
    } else {
      try {
        final data = await OfflineCache.instance.load(uid);
        final cached = data?['app_backgrounds'];
        if (cached is Map) {
          _cachedBackgrounds = AppBackgrounds.fromCache(cached);
          yield _cachedBackgrounds!;
        }
      } catch (_) {}
    }
    // Yon emisyon vid/erè stream lan pa janm efase fond konnen
    // an: fond admin lan pa retounen fond defò a an silans.
    // Requête dirèk an premye, stream realtime la apre.
    try {
      final rows = await _client
          .from('app_backgrounds')
          .select()
          .timeout(const Duration(seconds: 15));
      final backgrounds =
          AppBackgrounds.fromRows(rows).keepKnown(_cachedBackgrounds);
      if (backgrounds.homeUrl != null ||
          backgrounds.profileUrl != null ||
          _cachedBackgrounds == null) {
        _cachedBackgrounds = backgrounds;
        // Pèsiste depi requête dirèk la tou (pa sèlman realtime):
        // sinon kach fond la ka rete vid epi offline fond lan
        // retounen defò a malgre sèvè a te reponn anvan.
        if (backgrounds.signature != _backgroundsSignature) {
          _backgroundsSignature = backgrounds.signature;
          unawaited(
            OfflineCache.instance.saveMerged(uid, {
              'app_backgrounds': backgrounds.toCache(),
            }),
          );
        }
        CachedImageCache.warm(backgrounds.homeUrl, permanent: true);
        CachedImageCache.warm(backgrounds.profileUrl, permanent: true);
        yield backgrounds;
      }
    } catch (_) {
      if (_cachedBackgrounds != null) yield _cachedBackgrounds!;
    }
    try {
      yield* _client
          .from('app_backgrounds')
          .stream(primaryKey: ['key']).map((rows) {
        final backgrounds =
            AppBackgrounds.fromRows(rows).keepKnown(_cachedBackgrounds);
        final known = _cachedBackgrounds;
        if (rows.isEmpty &&
            known != null &&
            (known.homeUrl != null || known.profileUrl != null)) {
          return known;
        }
        _cachedBackgrounds = backgrounds;
        if (backgrounds.signature != _backgroundsSignature) {
          _backgroundsSignature = backgrounds.signature;
          unawaited(
            OfflineCache.instance.saveMerged(uid, {
              'app_backgrounds': backgrounds.toCache(),
            }),
          );
        }
        return backgrounds;
      });
    } catch (_) {
      if (_cachedBackgrounds != null) yield _cachedBackgrounds!;
    }
  }

  String? _backgroundPathFromUrl(String? url) {
    if (url == null) return null;
    const marker = '/app-backgrounds/';
    final index = url.indexOf(marker);
    if (index < 0) return null;
    return url.substring(index + marker.length).split('?').first;
  }

  Future<void> _removeBackgroundFile(String? url) async {
    if (R2MediaService.isRef(url)) {
      await R2MediaService.instance.deleteRef(url);
      return;
    }
    final path = _backgroundPathFromUrl(url);
    if (path == null || path.isEmpty) return;
    try {
      await _client.storage.from('app-backgrounds').remove([path]);
    } catch (_) {}
  }

  /// Monte foto a jan li ye a (rezolisyon orijinal, san konpresyon)
  /// epi mete l fond pou tout moun. Sèvè a refize si se pa admin.
  Future<void> setBackground({
    required String key,
    required List<int> bytes,
    required String extension,
  }) async {
    if (key != 'home' && key != 'profile') {
      throw ArgumentError.value(key, 'key');
    }
    if (bytes.length > maxBackgroundBytes) {
      throw const FormatException('backgroundTooLarge');
    }
    final uid = myId;
    if (uid == null) {
      throw StateError(AppSettings.instance.t('notSignedIn'));
    }
    final oldUrl = key == 'home'
        ? _cachedBackgrounds?.homeUrl
        : _cachedBackgrounds?.profileUrl;
    final path = '$key/${DateTime.now().millisecondsSinceEpoch}.$extension';
    final url = await R2MediaService.instance.uploadBytes(
      kind: 'background',
      key: 'background/$path',
      bytes: bytes,
      contentType: R2MediaService.contentTypeForExtension(extension),
    );
    try {
      final rows = await _client
          .from('app_backgrounds')
          .upsert({
            'key': key,
            'image_url': url,
            'updated_by': uid,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }, onConflict: 'key')
          .select()
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) {
        throw StateError(AppSettings.instance.t('error'));
      }
    } catch (_) {
      await _removeBackgroundFile(url);
      rethrow;
    }
    // Ansyen foto a pa rete sou sèvè a.
    if (oldUrl != url) await _removeBackgroundFile(oldUrl);
  }

  /// Remete fond defò a pou tout moun.
  Future<void> resetBackground(String key) async {
    if (key != 'home' && key != 'profile') {
      throw ArgumentError.value(key, 'key');
    }
    final oldUrl = key == 'home'
        ? _cachedBackgrounds?.homeUrl
        : _cachedBackgrounds?.profileUrl;
    final rows = await _client
        .from('app_backgrounds')
        .delete()
        .eq('key', key)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw StateError(AppSettings.instance.t('error'));
    }
    await _removeBackgroundFile(oldUrl);
  }

  /// Pibliye yon anons ofisyèl pou tout moun, ak foto si admin
  /// lan chwazi youn. Foto a monte nan bucket announcement-photos
  /// (lekti pou tout moun, ekriti sèl admin sou sèvè a).
  Future<void> publishAnnouncement({
    required String title,
    required String body,
    List<List<int>> images = const [],
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final photos = images.where((b) => b.isNotEmpty).take(10).toList();
    if (title.trim().isEmpty || (body.trim().isEmpty && photos.isEmpty)) {
      throw AuthException(AppSettings.instance.t('titleTextRequired'));
    }
    if (_publishing) return;
    _publishing = true;
    final urls = <String>[];
    try {
      for (var i = 0; i < photos.length; i++) {
        final bytes = photos[i];
        if (bytes.length > maxBackgroundBytes) {
          throw const FormatException('announcementPhotoTooLarge');
        }
        final path = '$uid/${DateTime.now().millisecondsSinceEpoch}-$i.jpg';
        urls.add(await R2MediaService.instance.uploadBytes(
          kind: 'announcement',
          key: 'announcement/$path',
          bytes: bytes,
          contentType: 'image/jpeg',
        ));
      }
      final rows = await _client
          .from('announcements')
          .insert({
            'author_id': uid,
            'title': title.trim(),
            'body': body.trim(),
            'image_url': urls.isEmpty ? null : urls.first,
            'image_urls': urls,
          })
          .select()
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty)
        throw StateError(AppSettings.instance.t('publicationRefused'));
    } catch (_) {
      // Piblikasyon an echwe: okenn foto pa rete orfelen sou sèvè a.
      for (final url in urls) {
        await _removeAnnouncementPhoto(url);
      }
      rethrow;
    } finally {
      _publishing = false;
    }
  }

  Future<void> _removeAnnouncementPhoto(String? url) async {
    if (url == null) return;
    if (R2MediaService.isRef(url)) {
      await R2MediaService.instance.deleteRef(url);
      return;
    }
    const marker = '/announcement-photos/';
    final index = url.indexOf(marker);
    if (index < 0) return;
    final path = url.substring(index + marker.length).split('?').first;
    if (path.isEmpty) return;
    try {
      await _client.storage.from('announcement-photos').remove([path]);
    } catch (_) {}
  }

  /// Siprime anons la pou tout moun, foto a tou sou sèvè a.
  Future<void> deleteAnnouncement(Announcement announcement) async {
    final rows = await _client
        .from('announcements')
        .delete()
        .eq('id', announcement.id)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw StateError(AppSettings.instance.t('deleteRefused'));
    }
    for (final url in announcement.photos) {
      await _removeAnnouncementPhoto(url);
    }
  }

  Future<void> markAnnouncementsRead(List<Announcement> list) async {
    final uid = myId;
    if (uid == null || list.isEmpty) return;
    await _client.from('announcement_reads').upsert([
      for (final a in list) {'user_id': uid, 'announcement_id': a.id},
    ], onConflict: 'user_id,announcement_id').timeout(
        const Duration(seconds: 15));
  }

  // ------------------------------------------------------------------------
  // Rapò: moun rapòte yon lòt moun, admin wè rapò a sèlman
  // (pa mesaj prive yo). Play Store-safe.
  // ------------------------------------------------------------------------
  Future<void> reportUser({
    required String reportedId,
    required String reason,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    // Yon sèl rapò ouvè pa (reporter, reported): spam lan bloke
    // isit la epi ak endèks inik sèvè a.
    final existing = await _client
        .from('user_reports')
        .select('id')
        .eq('reporter_id', uid)
        .eq('reported_id', reportedId)
        .eq('status', 'open')
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (existing.isNotEmpty) return;
    final rows = await _client
        .from('user_reports')
        .insert({
          'reporter_id': uid,
          'reported_id': reportedId,
          'reason': reason.trim(),
        })
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('reportRefused'));
  }

  Stream<List<UserReport>> reportsStream() {
    if (myId == null) return Stream.value(const []);
    return _client
        .from('user_reports')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(200)
        .asyncMap((rows) async {
          final reports =
              rows.map((r) => Map<String, dynamic>.from(r)).toList();
          if (reports.isEmpty) return const <UserReport>[];
          final ids = <String>{
            for (final r in reports) r['reporter_id'].toString(),
            for (final r in reports) r['reported_id'].toString(),
          }.toList();
          var profilesById = const <String, Map<String, dynamic>>{};
          try {
            final profiles = await _client
                .from('profiles')
                .select('id, display_name, phone, photo_url')
                .inFilter('id', ids)
                .timeout(const Duration(seconds: 15));
            profilesById = {
              for (final p in profiles)
                p['id'].toString(): Map<String, dynamic>.from(p),
            };
          } catch (_) {}
          return [
            for (final r in reports)
              UserReport(
                id: r['id'].toString(),
                reporterId: r['reporter_id'].toString(),
                reportedId: r['reported_id'].toString(),
                reason: (r['reason'] ?? '').toString(),
                status: (r['status'] ?? 'open').toString(),
                createdAt: DateTime.parse(r['created_at'].toString()).toLocal(),
                reporterName: (profilesById[r['reporter_id'].toString()]
                            ?['display_name'] ??
                        '')
                    .toString(),
                reporterPhone:
                    (profilesById[r['reporter_id'].toString()]?['phone'] ?? '')
                        .toString(),
                reporterPhotoUrl: profilesById[r['reporter_id'].toString()]
                        ?['photo_url']
                    ?.toString(),
                reportedName: (profilesById[r['reported_id'].toString()]
                            ?['display_name'] ??
                        '')
                    .toString(),
                reportedPhone:
                    (profilesById[r['reported_id'].toString()]?['phone'] ?? '')
                        .toString(),
                reportedPhotoUrl: profilesById[r['reported_id'].toString()]
                        ?['photo_url']
                    ?.toString(),
              ),
          ];
        });
  }

  /// Rapò salon/kont yo (public.reports) an tan reyèl pou panel
  /// admin lan: rapòtè, kont/salon/mesaj yo siyale a, rezon,
  /// detay, dat, eta. Anrichisman an pa janm kraze lis la: si
  /// yon tab pa lizib (RLS manm sèlman), id a rete afiche.
  Stream<List<SalonReport>> salonReportsStream() {
    if (myId == null) return Stream.value(const []);
    return _client
        .from('reports')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .limit(200)
        .asyncMap((rows) async {
          final reports = [
            for (final r in rows)
              SalonReport.fromRow(Map<String, dynamic>.from(r)),
          ];
          if (reports.isEmpty) return const <SalonReport>[];
          final profileIds = <String>{
            for (final r in reports) r.reporterId,
            for (final r in reports)
              if (r.reportedUserId != null) r.reportedUserId!,
          }.toList();
          final salonIds = <String>{
            for (final r in reports)
              if (r.salonId != null) r.salonId!,
          }.toList();
          final messageIds = <String>{
            for (final r in reports)
              if (r.messageId != null) r.messageId!,
          }.toList();
          var profilesById = const <String, Map<String, dynamic>>{};
          var salonNames = const <String, (String, String)>{};
          var messagesById = const <String, Map<String, dynamic>>{};
          try {
            final profiles = await _client
                .from('profiles')
                .select('id, display_name, phone, photo_url')
                .inFilter('id', profileIds)
                .timeout(const Duration(seconds: 15));
            profilesById = {
              for (final p in profiles)
                p['id'].toString(): Map<String, dynamic>.from(p),
            };
          } catch (_) {}
          if (salonIds.isNotEmpty) {
            final names = <String, (String, String)>{};
            try {
              final salons = await _client
                  .from('salons')
                  .select('id, name')
                  .inFilter('id', salonIds)
                  .timeout(const Duration(seconds: 15));
              for (final s in salons) {
                names[s['id'].toString()] =
                    ((s['name'] ?? '').toString(), 'text');
              }
            } catch (_) {}
            try {
              final rooms = await _client
                  .from('voice_rooms')
                  .select('id, name')
                  .inFilter('id', salonIds)
                  .timeout(const Duration(seconds: 15));
              for (final s in rooms) {
                names.putIfAbsent(s['id'].toString(),
                    () => ((s['name'] ?? '').toString(), 'voice'));
              }
            } catch (_) {}
            salonNames = names;
          }
          if (messageIds.isNotEmpty) {
            try {
              final messages = await _client
                  .from('salon_messages')
                  .select('id, body, kind')
                  .inFilter('id', messageIds)
                  .timeout(const Duration(seconds: 15));
              messagesById = {
                for (final m in messages)
                  m['id'].toString(): Map<String, dynamic>.from(m),
              };
            } catch (_) {}
          }
          String profileField(String? id, String field) =>
              (profilesById[id]?[field] ?? '').toString();
          return [
            for (final r in reports)
              r.enriched(
                reporterName: profileField(r.reporterId, 'display_name'),
                reporterPhone: profileField(r.reporterId, 'phone'),
                reporterPhotoUrl:
                    profilesById[r.reporterId]?['photo_url']?.toString(),
                reportedName: profileField(r.reportedUserId, 'display_name'),
                reportedPhone: profileField(r.reportedUserId, 'phone'),
                reportedPhotoUrl:
                    profilesById[r.reportedUserId]?['photo_url']?.toString(),
                salonName: salonNames[r.salonId]?.$1 ?? '',
                salonKind: salonNames[r.salonId]?.$2 ?? '',
                messageBody:
                    (messagesById[r.messageId]?['body'] ?? '').toString(),
                messageKind:
                    (messagesById[r.messageId]?['kind'] ?? '').toString(),
              ),
          ];
        });
  }

  /// Make yon rapò salon/kont trete (RPC sèvè a: is_admin
  /// obligatwa, idempotent, mesaj otomatik bay rapòtè a nan
  /// chanèl support/admin lan).
  Future<void> resolveSalonReport(String id, {String? note}) async {
    final clean = (note ?? '').trim();
    final result = await _client.rpc('admin_resolve_report', params: {
      'p_report_id': id,
      'p_note': clean.isEmpty ? null : clean,
    }).timeout(const Duration(seconds: 15));
    if (result != true) {
      throw StateError(AppSettings.instance.t('updateRefused'));
    }
  }

  /// Make yon rapò kontak/Akèy (user_reports) trete: menm
  /// règ ak rapò salon yo — RPC sèvè a verifye is_admin,
  /// idempotent, epi voye mesaj otomatik nan Support bay
  /// rapòtè a ak non moun yo te siyale a mansyone.
  Future<void> resolveReport(String id, {String? note}) async {
    final clean = (note ?? '').trim();
    final result = await _client.rpc('admin_resolve_user_report', params: {
      'p_report_id': id,
      'p_note': clean.isEmpty ? null : clean,
    }).timeout(const Duration(seconds: 15));
    if (result != true) {
      throw StateError(AppSettings.instance.t('updateRefused'));
    }
  }

  /// Netwayaj panel admin lan: efase rapò salon/kont TRETE
  /// seleksyone yo (RPC sèvè a: is_admin obligatwa, sèlman
  /// status='resolved' efase). Se rapò a ki ale, pa kont moun lan.
  Future<int> deleteResolvedSalonReports(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final result = await _client.rpc('admin_delete_resolved_reports',
        params: {'p_ids': ids}).timeout(const Duration(seconds: 15));
    return (result as num?)?.toInt() ?? 0;
  }

  /// Menm netwayaj la pou rapò kontak yo (user_reports trete).
  Future<int> deleteResolvedUserReports(List<String> ids) async {
    if (ids.isEmpty) return 0;
    final result = await _client.rpc('admin_delete_resolved_user_reports',
        params: {'p_ids': ids}).timeout(const Duration(seconds: 15));
    return (result as num?)?.toInt() ?? 0;
  }

  // ------------------------------------------------------------------------
  // Panel admin: itilizatè, bloke/debloke, estatistik.
  // Tout verifye sou sèvè a (RLS + RPC): kliyan an pa ka foje wòl la.
  // ------------------------------------------------------------------------
  List<AdminUserRow>? _cachedUsers;

  Future<List<AdminUserRow>> users({int limit = 500, int offset = 0}) async {
    final results = await Future.wait<List<dynamic>>([
      _client
          .from('profiles')
          .select('id, display_name, phone, photo_url, created_at')
          .order('created_at', ascending: false)
          .range(offset, offset + limit - 1),
      _client.from('user_bans').select('user_id').limit(1000),
      _client.from('user_reports').select('reported_id').limit(1000),
    ]).timeout(const Duration(seconds: 20));
    final bannedIds =
        results[1].map((r) => (r as Map)['user_id'].toString()).toSet();
    final reportCounts = <String, int>{};
    for (final r in results[2]) {
      final id = (r as Map)['reported_id'].toString();
      reportCounts[id] = (reportCounts[id] ?? 0) + 1;
    }
    final adminIds = await loadAdminIds();
    final rows = [
      for (final raw in results[0])
        () {
          final p = Map<String, dynamic>.from(raw as Map);
          final id = p['id'].toString();
          return AdminUserRow(
            id: id,
            name: (p['display_name'] ?? '').toString(),
            phone: (p['phone'] ?? '').toString(),
            photoUrl: p['photo_url']?.toString(),
            createdAt: p['created_at'] == null
                ? null
                : DateTime.parse(p['created_at'].toString()).toLocal(),
            isAdmin: adminIds.contains(id),
            banned: bannedIds.contains(id),
            reportCount: reportCounts[id] ?? 0,
          );
        }(),
    ];
    _cachedUsers = rows;
    return rows;
  }

  /// Lis itilizatè yo an tan reyèl: nouvo kont, blokaj, rapò oswa
  /// chanjman wòl parèt pou kont yo, san rafrechi manyèl.
  Stream<List<AdminUserRow>> usersStream() => _liveStream(
        channelName: 'ken-admin-users-list',
        tables: const ['profiles', 'user_bans', 'user_reports', 'admin_users'],
        fetch: users,
        cached: () => _cachedUsers,
      );

  /// Bloke/debloke yon moun ki fè dezòd: RPC sèvè a verifye se admin
  /// vre, epi admin lan pa ka bloke tèt li ni yon lòt admin.
  Future<void> setBanned({
    required String userId,
    required bool banned,
    String reason = '',
  }) async {
    await _client.rpc(
      'admin_set_ban',
      params: {'target_id': userId, 'banned': banned, 'ban_reason': reason},
    ).timeout(const Duration(seconds: 15));
  }

  Future<AdminStats> stats() async {
    final result =
        await _client.rpc('admin_stats').timeout(const Duration(seconds: 15));
    final value = AdminStats.fromJson(Map<String, dynamic>.from(result as Map));
    _cachedStats = value;
    return value;
  }

  // ------------------------------------------------------------------------
  // Estatistik an tan reyèl: nenpòt chanjman sou tab ki bay chif yo
  // (nouvo itilizatè, rapò, blokaj, anons, diskisyon admin) relanse
  // kalkil sèvè a touswit, san refresh, san tann.
  // ------------------------------------------------------------------------
  AdminStats? _cachedStats;

  Stream<AdminStats> statsStream() => _liveStream(
        channelName: 'ken-admin-stats',
        tables: const [
          'profiles',
          'user_reports',
          'user_bans',
          'announcements',
          'conversations',
        ],
        fetch: stats,
        cached: () => _cachedStats,
      );

  /// Kouran an tan reyèl: nenpòt chanjman sou tab yo relanse kalkil
  /// sèvè a touswit (debounce 250 ms), san rafrechi manyèl.
  /// Stream.multi: chak koute kreye pwòp abònman pa l, kidonk
  /// chanje onglet epi retounen pa janm krache (« already listened
  /// to » te bay ekran gri a nan panel la). Erè san kach = erè
  /// vizib ak re-esè, pa ekran vid an silans.
  Stream<T> _liveStream<T>({
    required String channelName,
    required List<String> tables,
    required Future<T> Function() fetch,
    required T? Function() cached,
  }) {
    return Stream<T>.multi((multi) {
      RealtimeChannel? channel;
      Timer? debounce;
      var closed = false;

      Future<void> refresh() async {
        try {
          final value = await fetch();
          if (!closed && !multi.isClosed) multi.add(value);
        } catch (error) {
          logError(channelName, error);
          if (closed || multi.isClosed) return;
          // San net: dènye done konnen yo rete afiche; san kach,
          // erè a parèt pou ekran an montre re-esè a.
          final last = cached();
          if (last != null) {
            multi.add(last);
          } else {
            multi.addError(error);
          }
        }
      }

      void schedule() {
        debounce?.cancel();
        debounce = Timer(const Duration(milliseconds: 250), () {
          if (!closed) unawaited(refresh());
        });
      }

      final last = cached();
      if (last != null) multi.add(last);
      unawaited(refresh());
      try {
        final uid = myId ?? 'admin';
        var ch = _client.channel(
          '$channelName-$uid-${DateTime.now().microsecondsSinceEpoch}',
        );
        for (final table in tables) {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => schedule(),
          );
        }
        channel = ch.subscribe();
      } catch (error) {
        // Channel la pa dwe krache ekran an: done yo deja chaje
        // pa refresh la, tan reyèl la ap reprann pwochen ouvèti.
        logError('$channelName-channel', error);
      }
      multi.onCancel = () async {
        closed = true;
        debounce?.cancel();
        final ch = channel;
        channel = null;
        if (ch != null) {
          try {
            await _client.removeChannel(ch);
          } catch (error) {
            logError('$channelName-removeChannel', error);
          }
        }
      };
    }, isBroadcast: true);
  }
}
