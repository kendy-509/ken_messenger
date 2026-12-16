import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin Ken Messenger: wòl la sou sèvè a sèlman (tab admin_users,
/// okenn policy ekriti pou kliyan an: sèl dashboard/SQL ka mete admin).
/// Sèl Kendy admin. Tout bagay an tan reyèl, okenn demo, okenn local:
/// kach memwa a se yon kopi pou afichaj enstantane, sèvè a rete verite a.
/// Admin lan pa li mesaj prive moun: li wè sèlman rapò yo voye ba li
/// ak mesaj moun ekri l nan chan anvlòp la (diskisyon paralèl la).

class Announcement {
  const Announcement({
    required this.id,
    required this.authorId,
    required this.title,
    required this.body,
    required this.createdAt,
  });

  final String id;
  final String authorId;
  final String title;
  final String body;
  final DateTime createdAt;

  factory Announcement.fromRow(Map<String, dynamic> row) => Announcement(
        id: row['id'].toString(),
        authorId: (row['author_id'] ?? '').toString(),
        title: (row['title'] ?? '').toString(),
        body: (row['body'] ?? '').toString(),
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
      try {
        final rows = await _client.from('admin_users').select('user_id');
        final ids = rows.map((r) => r['user_id'].toString()).toSet();
        adminIdsNotifier.value = ids;
        _adminIdsLoaded = true;
        _listenAdminChanges();
        return ids;
      } catch (_) {
        // San net oswa SQL poko kouri: pa gen badj, app la kontinye.
        return adminIdsNotifier.value;
      } finally {
        _adminIdsFuture = null;
      }
    }();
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
        .limit(1);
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
          .limit(1);
      if (rows.isEmpty) return null;
      return rows.first['kind']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<String> supportConversationId() async {
    final result = await _client.rpc('get_or_create_support_conversation');
    return result.toString();
  }

  // ------------------------------------------------------------------------
  // Chif mesaj poko li sou anvlòp la (rebondi lè > 0, kanpe lè li).
  // ------------------------------------------------------------------------
  String? _unreadOwnerId;
  int? _cachedSupportUnread;

  Stream<int> supportUnreadStream() {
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
            .or('user_low.eq.$uid,user_high.eq.$uid');
        final ids = convs.map((c) => c['id'].toString()).toList();
        var count = 0;
        if (ids.isNotEmpty) {
          final rows = await _client
              .from('messages')
              .select('id')
              .inFilter('conversation_id', ids)
              .neq('sender_id', uid)
              .isFilter('read_at', null);
          count = rows.length;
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
                'ken-support-unread-$uid-${DateTime.now().microsecondsSinceEpoch}')
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'messages',
              callback: (_) => schedule(),
            )
            .onPostgresChanges(
              event: PostgresChangeEvent.all,
              schema: 'public',
              table: 'conversations',
              callback: (_) => schedule(),
            )
            .subscribe();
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
  Stream<List<Announcement>> announcementsStream() {
    if (myId == null) return Stream.value(const []);
    return _client
        .from('announcements')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map((r) => Announcement.fromRow(Map<String, dynamic>.from(r)))
            .toList());
  }

  Stream<AnnouncementBannerData> announcementBannerStream() {
    final uid = myId;
    late StreamController<AnnouncementBannerData> controller;
    StreamSubscription<List<Announcement>>? sub;
    RealtimeChannel? channel;
    var announcements = const <Announcement>[];
    var readIds = const <String>{};
    var closed = false;

    void emit() {
      if (closed) return;
      final unread = announcements.where((a) => !readIds.contains(a.id)).length;
      controller.add((
        latest: announcements.isEmpty ? null : announcements.first,
        unread: unread,
      ));
    }

    Future<void> refreshReads() async {
      if (uid == null) return;
      try {
        final rows = await _client
            .from('announcement_reads')
            .select('announcement_id')
            .eq('user_id', uid);
        readIds = rows.map((r) => r['announcement_id'].toString()).toSet();
        emit();
      } catch (_) {}
    }

    controller = StreamController<AnnouncementBannerData>(
      onListen: () {
        sub = announcementsStream().listen(
          (list) {
            announcements = list;
            emit();
          },
          onError: (_) {},
        );
        unawaited(refreshReads());
        if (uid != null) {
          channel = _client
              .channel(
                  'ken-announcement-reads-$uid-${DateTime.now().microsecondsSinceEpoch}')
              .onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'announcement_reads',
                callback: (_) => unawaited(refreshReads()),
              )
              .subscribe();
        }
      },
      onCancel: () {
        closed = true;
        unawaited(sub?.cancel() ?? Future<void>.value());
        final ch = channel;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  Future<void> publishAnnouncement({
    required String title,
    required String body,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('announcements').insert({
      'author_id': uid,
      'title': title.trim(),
      'body': body.trim(),
    });
  }

  Future<void> deleteAnnouncement(String id) async {
    await _client.from('announcements').delete().eq('id', id);
  }

  Future<void> markAnnouncementsRead(List<Announcement> list) async {
    final uid = myId;
    if (uid == null || list.isEmpty) return;
    await _client.from('announcement_reads').upsert(
      [
        for (final a in list) {'user_id': uid, 'announcement_id': a.id},
      ],
      onConflict: 'user_id,announcement_id',
    );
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
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('user_reports').insert({
      'reporter_id': uid,
      'reported_id': reportedId,
      'reason': reason.trim(),
    });
  }

  Stream<List<UserReport>> reportsStream() {
    if (myId == null) return Stream.value(const []);
    return _client
        .from('user_reports')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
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
                .inFilter('id', ids);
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

  Future<void> resolveReport(String id) async {
    await _client
        .from('user_reports')
        .update({'status': 'resolved'}).eq('id', id);
  }

  // ------------------------------------------------------------------------
  // Panel admin: itilizatè, bloke/debloke, estatistik.
  // Tout verifye sou sèvè a (RLS + RPC): kliyan an pa ka foje wòl la.
  // ------------------------------------------------------------------------
  List<AdminUserRow>? _cachedUsers;

  Future<List<AdminUserRow>> users() async {
    final results = await Future.wait<List<dynamic>>([
      _client
          .from('profiles')
          .select('id, display_name, phone, photo_url, created_at')
          .order('created_at', ascending: false)
          .limit(500),
      _client.from('user_bans').select('user_id'),
      _client.from('user_reports').select('reported_id'),
    ]);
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
    await _client.rpc('admin_set_ban', params: {
      'target_id': userId,
      'banned': banned,
      'ban_reason': reason,
    });
  }

  Future<AdminStats> stats() async {
    final result = await _client.rpc('admin_stats');
    final value =
        AdminStats.fromJson(Map<String, dynamic>.from(result as Map));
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
  Stream<T> _liveStream<T>({
    required String channelName,
    required List<String> tables,
    required Future<T> Function() fetch,
    required T? Function() cached,
  }) {
    late StreamController<T> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;

    Future<void> refresh() async {
      try {
        final value = await fetch();
        if (!closed) controller.add(value);
      } catch (_) {
        // San net: dènye done konnen yo rete afiche.
        final last = cached();
        if (!closed && last != null) controller.add(last);
      }
    }

    void schedule() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 250), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<T>(
      onListen: () {
        final last = cached();
        if (last != null) controller.add(last);
        unawaited(refresh());
        final uid = myId ?? 'admin';
        var ch = _client.channel(
            '$channelName-$uid-${DateTime.now().microsecondsSinceEpoch}');
        for (final table in tables) {
          ch = ch.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => schedule(),
          );
        }
        channel = ch.subscribe();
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
}
