import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'ken_log.dart';
import 'location_message.dart';
import 'offline_cache.dart';
import 'r2_media_service.dart';
import 'voice_room_service.dart';

/// Salons (Pati B) — salon tèks 20 max + badj salon yo.
///
/// Tab sèvè yo (SQL apa: 1-SQL-Salons.txt): `salons`,
/// `salon_members`, `salon_messages`, `salon_message_reactions`,
/// RLS manm sèlman, limit 20 a sou sèvè a (RPC + FOR UPDATE).
/// Jous SQL la kouri, lis la retounen vid pwòp (kach offline la
/// parèt si genyen) epi badj yo rete 0/false — okenn crash.
///
/// Medya salon yo pase pa R2 menm jan ak diskisyon prive yo:
/// kind `chat`, kle `chat/<uid>/<message_id>.<ext>` (prefiks
/// lifecycle 30 jou a kouvri yo). Foto salon an pase pa kind
/// `avatar` pou lifecycle chat/ la pa efase l apre 30 jou.
///
/// LIMIT ONÈT: `r2-media` deplwaye a pa nan repo a. Kliyan an
/// voye `salon_id` (pa `conversation_id`: yon salon se pa yon
/// konvèsasyon) — branch salon an dwe ajoute nan r2-media
/// deplwaye a apre audit (fichye 1-R2-Media-Branch-Salon.txt)
/// anvan medya salon yo mache vre sou sèvè a.
class SalonException implements Exception {
  const SalonException(this.message, {this.detail});
  final String message;

  /// Kòd/detay erè sèvè a (egzanp « 42501: ... » oswa
  /// « r2 sign-put failed: ... ») pou UI a montre l anba
  /// « Message non envoyé » a. Pa janm yon sekrè.
  final String? detail;
  @override
  String toString() => message;
}

String _t(String key) => AppSettings.instance.t(key);

/// Yon salon tèks nan lis la (ak kontè yo).
class Salon {
  const Salon({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.createdAt,
    this.photoUrl,
    this.memberCount = 0,
    this.unreadCount = 0,
    this.muted = false,
    this.myRole = 'member',
    this.lastMessageKind,
    this.lastMessageBody = '',
    this.lastMessageAt,
    this.lastSenderId,
  });

  final String id;
  final String name;
  final String? photoUrl;
  final String createdBy;
  final DateTime createdAt;
  final int memberCount;
  final int unreadCount;
  final bool muted;
  final String myRole; // admin | member
  final String? lastMessageKind;
  final String lastMessageBody;
  final DateTime? lastMessageAt;
  final String? lastSenderId;

  bool get iAmAdmin => myRole == 'admin';

  Salon copyWith({
    String? name,
    String? photoUrl,
    int? memberCount,
    int? unreadCount,
    bool? muted,
    String? myRole,
  }) =>
      Salon(
        id: id,
        name: name ?? this.name,
        photoUrl: photoUrl ?? this.photoUrl,
        createdBy: createdBy,
        createdAt: createdAt,
        memberCount: memberCount ?? this.memberCount,
        unreadCount: unreadCount ?? this.unreadCount,
        muted: muted ?? this.muted,
        myRole: myRole ?? this.myRole,
        lastMessageKind: lastMessageKind,
        lastMessageBody: lastMessageBody,
        lastMessageAt: lastMessageAt,
        lastSenderId: lastSenderId,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'photo_url': photoUrl,
        'created_by': createdBy,
        'created_at': createdAt.toUtc().toIso8601String(),
        'member_count': memberCount,
        'unread_count': unreadCount,
        'muted': muted,
        'my_role': myRole,
        'last_message_kind': lastMessageKind,
        'last_message_body': lastMessageBody,
        'last_message_at': lastMessageAt?.toUtc().toIso8601String(),
        'last_sender_id': lastSenderId,
      };

  static Salon? fromJson(Map<String, dynamic> r) {
    final id = '${r['id'] ?? ''}';
    if (id.isEmpty) return null;
    int asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return Salon(
      id: id,
      name: '${r['name'] ?? ''}',
      photoUrl: r['photo_url']?.toString(),
      createdBy: '${r['created_by'] ?? ''}',
      createdAt: DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal() ??
          DateTime.now(),
      memberCount: asInt(r['member_count']),
      unreadCount: asInt(r['unread_count']),
      muted: r['muted'] == true,
      myRole: '${r['my_role'] ?? 'member'}',
      lastMessageKind: r['last_message_kind']?.toString(),
      lastMessageBody: '${r['last_message_body'] ?? ''}',
      lastMessageAt:
          DateTime.tryParse('${r['last_message_at'] ?? ''}')?.toLocal(),
      lastSenderId: r['last_sender_id']?.toString(),
    );
  }
}

/// Yon manm salon tèks.
class SalonMember {
  const SalonMember({
    required this.userId,
    required this.role,
    required this.phone,
    this.photoUrl,
    this.displayName,
    this.joinedAt,
    this.muted = false,
  });

  final String userId;
  final String role; // admin | member
  final String phone;
  final String? photoUrl;

  /// Non pwofil piblik la (profiles.display_name), pou idantite
  /// nan salon an sèlman (gade [salonLabel]).
  final String? displayName;
  final DateTime? joinedAt;
  final bool muted;

  bool get isAdmin => role == 'admin';

  /// Non pou afiche deyò salon an (diskisyon/apèl 1-a-1): non
  /// kontak ANREJISTRE resevè a sèlman, sinon nimewo a (règ
  /// Ken Messenger, pa janm non piblik la).
  String get label => AuthService.instance
      .resolveCachedDisplayName(phone: phone, profileId: userId);

  /// Non pou afiche ANNDAN salon an (bul mesaj, lis manm,
  /// mini-fèy): non kontak anrejistre a si genyen, sinon non
  /// pwofil la, sinon nimewo a — tout manm wè ki moun k ap
  /// pale (koreksyon salon tèks, pati B).
  String get salonLabel => SalonLogic.memberDisplayName(
        savedName: AuthService.instance
            .savedContactNameFor(phone: phone, profileId: userId),
        profileName: displayName,
        phone: phone,
      );
}

/// Yon mesaj salon tèks.
class SalonMessage {
  const SalonMessage({
    required this.id,
    required this.salonId,
    required this.senderId,
    required this.kind,
    required this.body,
    required this.createdAt,
    this.mediaUrl,
    this.durationMs = 0,
    this.replyToId,
    this.reactions = const [],
    this.pending = false,
    this.failed = false,
    this.deleted = false,
    this.localMediaPath,
    this.errorDetail,
  });

  final String id;
  final String salonId;
  final String senderId;

  /// text | photo | video | voice | contact | document |
  /// location | system
  final String kind;
  final String body;
  final String? mediaUrl;
  final int durationMs;
  final String? replyToId;
  final DateTime createdAt;
  final List<({String userId, String emoji})> reactions;
  final bool pending;
  final bool failed;
  final bool deleted;
  final String? localMediaPath;

  /// Detay erè a pou yon bul lokal failed (afiche anba
  /// « Message non envoyé » a). Lokal sèlman, pa nan baz la.
  final String? errorDetail;

  bool get isSystem => kind == 'system';

  SalonMessage copyWith({
    List<({String userId, String emoji})>? reactions,
    bool? pending,
    bool? failed,
    bool? deleted,
    String? body,
    String? mediaUrl,
    String? errorDetail,
    bool clearErrorDetail = false,
  }) =>
      SalonMessage(
        id: id,
        salonId: salonId,
        senderId: senderId,
        kind: deleted == true ? 'text' : kind,
        body: deleted == true ? '' : (body ?? this.body),
        mediaUrl: deleted == true ? null : (mediaUrl ?? this.mediaUrl),
        durationMs: durationMs,
        replyToId: replyToId,
        createdAt: createdAt,
        reactions: deleted == true ? const [] : (reactions ?? this.reactions),
        pending: pending ?? this.pending,
        failed: failed ?? this.failed,
        deleted: deleted ?? this.deleted,
        localMediaPath: localMediaPath,
        errorDetail:
            clearErrorDetail ? null : (errorDetail ?? this.errorDetail),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'salon_id': salonId,
        'sender_id': senderId,
        'kind': kind,
        'body': deleted ? '' : body,
        'media_url': deleted ? null : mediaUrl,
        'duration_ms': durationMs,
        'reply_to': replyToId,
        'created_at': createdAt.toUtc().toIso8601String(),
        'deleted_at': deleted ? createdAt.toUtc().toIso8601String() : null,
        '_reactions': [
          for (final r in reactions) [r.userId, r.emoji]
        ],
      };

  static SalonMessage? fromRow(Map<String, dynamic> r) {
    final id = '${r['id'] ?? ''}';
    if (id.isEmpty) return null;
    final deleted = r['deleted_at'] != null;
    final reactions = <({String userId, String emoji})>[];
    final raw = r['_reactions'];
    if (raw is List) {
      for (final e in raw) {
        if (e is List && e.length >= 2) {
          reactions.add((userId: '${e[0]}', emoji: '${e[1]}'));
        }
      }
    }
    int asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    return SalonMessage(
      id: id,
      salonId: '${r['salon_id'] ?? ''}',
      senderId: '${r['sender_id'] ?? ''}',
      kind: deleted ? 'text' : '${r['kind'] ?? 'text'}',
      body: deleted ? '' : '${r['body'] ?? ''}',
      mediaUrl: deleted ? null : r['media_url']?.toString(),
      durationMs: asInt(r['duration_ms']),
      replyToId: r['reply_to']?.toString(),
      createdAt: DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal() ??
          DateTime.now(),
      reactions: reactions,
      deleted: deleted,
    );
  }
}

/// Yon zanmi chwazib (diskisyon + kontak anrejistre).
class SalonFriend {
  const SalonFriend({
    required this.id,
    required this.name,
    required this.phone,
    this.photoUrl,
  });
  final String id;

  /// Non anrejistre a si genyen, sinon nimewo a.
  final String name;
  final String phone;
  final String? photoUrl;
}

/// Lojik pi, testab.
class SalonLogic {
  /// Fizyon mesaj sèvè + lokal pending (pwen 13b): menm UUID a
  /// depi bul lokal la jous sèvè a, kidonk fizyon an dedouble
  /// pa id — sèvè a genyen, lokal ki deja sou sèvè a disparèt,
  /// failed lokal ki pa sou sèvè a rete.
  static List<SalonMessage> mergeMessages(
      List<SalonMessage> server, List<SalonMessage> local) {
    final serverIds = {for (final m in server) m.id};
    return [
      ...server,
      for (final m in local)
        if (!serverIds.contains(m.id)) m,
    ];
  }

  static const int maxTextMembers = 20;
  static const int maxTextFriends = maxTextMembers - 1; // + kreyatè
  static const int minTextFriends = 1;
  static const int maxName = 60;
  static const int maxVideoSeconds = 15;

  static String cleanName(String s) {
    final v = s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return v.length <= maxName ? v : v.substring(0, maxName).trim();
  }

  static bool validTextFriendCount(int n) =>
      n >= minTextFriends && n <= maxTextFriends;

  static const int maxVideoMs = 15000;
  static const int maxVoiceMs = 120000;

  /// Clamp duration anvan insert la (check sèvè a: videyo
  /// <= 15500, vokal <= 120000). Dokiman yo sèvi ak
  /// duration_ms kòm gwosè fichye: yo pa touche.
  static int clampDurationMs(String kind, int durationMs) {
    if (durationMs < 0) return 0;
    switch (kind) {
      case 'video':
        return durationMs > maxVideoMs ? maxVideoMs : durationMs;
      case 'voice':
        return durationMs > maxVoiceMs ? maxVoiceMs : durationMs;
      default:
        return durationMs;
    }
  }

  /// Badj salon tèks la = kantite MESAJ poko li total
  /// (sòm unreadCount chak salon), pa kantite salon.
  static int unreadMessagesTotal(Iterable<int> unreadCounts) =>
      unreadCounts.fold(0, (sum, n) => sum + (n > 0 ? n : 0));

  /// Detay kout erè a pou log + UI (kòd Postgrest / mesaj
  /// sign-put / HTTP), koupe a 160 karaktè.
  static String errorDetailFor(Object e) {
    String text;
    if (e is PostgrestException) {
      final code = (e.code ?? '').trim();
      text = code.isEmpty ? e.message : '$code: ${e.message}';
    } else if (e is StateError) {
      text = e.message;
    } else if (e is HttpException) {
      text = e.message;
    } else if (e is TimeoutException) {
      text = 'timeout';
    } else {
      text = '$e';
    }
    text = text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (text.isEmpty) text = e.runtimeType.toString();
    return text.length <= 160 ? text : '${text.substring(0, 160)}…';
  }

  /// Endèks koulè non an: menm moun = menm koulè, tout tan,
  /// sou tout telefòn (hash stab sou user_id a).
  static int colorIndexFor(String userId, int paletteLength) {
    if (paletteLength <= 0) return 0;
    var h = 0;
    for (final c in userId.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return h % paletteLength;
  }

  /// Aperçu yon mesaj nan lis salon an.
  static String previewFor(String? kind, String body) {
    switch (kind) {
      case 'photo':
        return _t('salonPreviewPhoto');
      case 'video':
        return _t('salonPreviewVideo');
      case 'voice':
        return _t('salonPreviewVoice');
      case 'contact':
        return _t('salonPreviewContact');
      case 'document':
        return body.isEmpty ? _t('salonPreviewDocument') : '📄 $body';
      case 'location':
        return _t('salonPreviewLocation');
      case 'system':
        return _t('salonPreviewSystem');
      default:
        return body;
    }
  }

  /// Non ekspeditè/manm anndan salon an: non kontak
  /// anrejistre a an premye, apre non pwofil la, apre nimewo
  /// a. Vid si tout vid (UI a mete « Membre »).
  static String memberDisplayName({
    String? savedName,
    String? profileName,
    required String phone,
  }) {
    final saved = savedName?.trim() ?? '';
    if (saved.isNotEmpty) return saved;
    final profile = profileName?.trim() ?? '';
    if (profile.isNotEmpty) return profile;
    return phone.trim();
  }

  /// Premye bul nan yon seri mesaj youn apre lòt menm
  /// ekspeditè a: se la sèlman foto + non an parèt anlè bul
  /// la. Yon mesaj sistèm oswa yon lòt ekspeditè anvan kase
  /// seri a. [messages] nan lòd kwonolojik (ansyen → nouvo).
  static bool startsSenderRun(List<SalonMessage> messages, int index) {
    if (index < 0 || index >= messages.length) return false;
    final message = messages[index];
    if (message.isSystem) return false;
    if (index == 0) return true;
    final previous = messages[index - 1];
    return previous.isSystem || previous.senderId != message.senderId;
  }

  /// Kòd mesaj sistèm yo: body JSON {event, target_id?}.
  static ({String event, String? targetId})? parseSystem(String body) {
    try {
      final m = jsonDecode(body);
      if (m is! Map) return null;
      final event = '${m['event'] ?? ''}';
      if (event.isEmpty) return null;
      final target = m['target_id']?.toString();
      return (event: event, targetId: target);
    } catch (_) {
      return null;
    }
  }
}

class SalonService {
  SalonService._();
  static final SalonService instance = SalonService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get myId {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Kantite MESAJ salon tèks poko li total (sòm unreadCount
  /// chak salon) — badj Pwofil/tab/Salons. 99+ nan UI a.
  final ValueNotifier<int> textUnreadMessages = ValueNotifier<int>(0);

  /// Dènye unreadCount pa salon (pou markRead desann badj la
  /// touswit, anvan refresh sèvè a konfime).
  final Map<String, int> _unreadBySalon = {};

  void _setUnread(List<Salon> salons) {
    _unreadBySalon
      ..clear()
      ..addEntries(salons.map((s) => MapEntry(s.id, s.unreadCount)));
    textUnreadMessages.value =
        SalonLogic.unreadMessagesTotal(salons.map((s) => s.unreadCount));
  }

  /// True si omwen 1 salon vokal gen omwen 1 moun aktif
  /// (prezans heartbeat < 45 s) kounya a.
  final ValueNotifier<bool> vocalActive = ValueNotifier<bool>(false);

  int _channelSeq = 0;
  bool _refreshing = false;
  RealtimeChannel? _globalChannel;
  Timer? _globalDebounce;

  /// Listener global badj yo: nenpòt mesaj/manm salon tèks oswa
  /// manm salon vokal ki chanje rafrechi badj yo (debounce
  /// 400 ms), menm si itilizatè a sou Akèy la. Shell la
  /// kòmanse l nan initState, kanpe l nan dispose.
  void startGlobal() {
    if (_globalChannel != null) return;
    try {
      final channel =
          _client.channel('salon-global-${_channelSeq++}-${myId ?? 'anon'}');
      void schedule(Object _) {
        _globalDebounce?.cancel();
        _globalDebounce =
            Timer(const Duration(milliseconds: 400), () => refresh());
      }

      channel
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'salon_messages',
            callback: schedule,
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'salon_members',
            callback: schedule,
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'voice_room_members',
            callback: schedule,
          )
          .subscribe();
      _globalChannel = channel;
    } catch (e) {
      logError('salon-global-start', e);
    }
    unawaited(refresh());
  }

  void stopGlobal() {
    _globalDebounce?.cancel();
    _globalDebounce = null;
    final channel = _globalChannel;
    _globalChannel = null;
    if (channel != null) unawaited(unwatch(channel));
  }

  String _requireMe() {
    final uid = myId;
    if (uid == null) throw SalonException(_t('notSignedIn'));
    return uid;
  }

  static String newId() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }

  // ------------------------------------------------------------------
  // Badj yo
  // ------------------------------------------------------------------

  /// Rafrechi badj yo (tèks poko li + vokal aktif). Pa janm
  /// voye erè: anvan SQL la, badj yo rete 0/false pwòp.
  Future<void> refresh() async {
    if (_refreshing || myId == null) return;
    _refreshing = true;
    try {
      final results = await Future.wait<Object?>([
        mySalons().then<Object?>((v) => v).catchError((_) => null),
        VoiceRoomService.instance
            .myRooms()
            .then<Object?>((v) => v)
            .catchError((_) => null),
      ]);
      final salons = results[0];
      if (salons is List<Salon>) _setUnread(salons);
      final rooms = results[1];
      if (rooms is List<VoiceRoomSummary>) {
        vocalActive.value = rooms.any((r) => r.activeCount >= 1);
      }
    } catch (_) {
      // Badj yo pa janm kraze app la.
    } finally {
      _refreshing = false;
    }
  }

  // ------------------------------------------------------------------
  // Zanmi chwazib yo (pataje vokal + tèks)
  // ------------------------------------------------------------------

  /// Zanmi yo: diskisyon yo + kontak anrejistre yo, dedouble,
  /// triye pa non. Yon sous ki echwe pa efase lòt la.
  Future<List<SalonFriend>> loadFriends() async {
    final uid = myId;
    final byId = <String, SalonFriend>{};
    try {
      final summaries = await ChatService.instance
          .summariesStream()
          .first
          .timeout(const Duration(seconds: 15));
      for (final s in summaries) {
        if (s.otherId.isEmpty || s.otherId == uid || s.deleted) continue;
        byId[s.otherId] = SalonFriend(
          id: s.otherId,
          name: s.otherName.trim().isNotEmpty ? s.otherName : s.otherPhone,
          phone: s.otherPhone,
          photoUrl: s.otherPhotoUrl,
        );
      }
    } catch (_) {}
    try {
      final rows = await AuthService.instance
          .contactsStream()
          .first
          .timeout(const Duration(seconds: 15));
      for (final c in rows) {
        final id = '${c['profile_id'] ?? ''}';
        if (id.isEmpty || id == uid || byId.containsKey(id)) continue;
        final phone = '${c['contact_phone'] ?? ''}';
        final name = '${c['contact_name'] ?? ''}'.trim();
        byId[id] = SalonFriend(
          id: id,
          name: name.isNotEmpty ? name : phone,
          phone: phone,
          photoUrl: c['photo_url']?.toString(),
        );
      }
    } catch (_) {}
    final friends = byId.values.toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return friends;
  }

  // ------------------------------------------------------------------
  // Lis salon tèks yo + kach offline (pa user_id)
  // ------------------------------------------------------------------

  Future<List<Salon>> mySalons() async {
    final uid = _requireMe();
    try {
      final result = await _client
          .rpc('salon_my_summaries')
          .timeout(const Duration(seconds: 15));
      final salons = <Salon>[];
      if (result is List) {
        for (final r in result) {
          if (r is Map) {
            final s = Salon.fromJson(Map<String, dynamic>.from(r));
            if (s != null) salons.add(s);
          }
        }
      }
      salons.sort((a, b) => (b.lastMessageAt ?? b.createdAt)
          .compareTo(a.lastMessageAt ?? a.createdAt));
      unawaited(_cacheSalonList(uid, salons));
      _setUnread(salons);
      return salons;
    } catch (e) {
      logError('salon-list', e);
      final cached = await _cachedSalonList(uid);
      if (cached != null) {
        _setUnread(cached);
        return cached;
      }
      rethrow;
    }
  }

  Future<void> _cacheSalonList(String uid, List<Salon> salons) async {
    try {
      await OfflineCache.instance.saveMerged(uid, {
        'salon_list': [for (final s in salons) s.toJson()],
      });
    } catch (_) {}
  }

  /// Lis salon tèks nan kach offline la (null si pa gen kach
  /// pou kont sa a): paj la montre l TOUSWIT, san spinner,
  /// pandan rezo a rafrechi an background (cache-first).
  Future<List<Salon>?> cachedSalons() async {
    final uid = myId;
    if (uid == null) return null;
    return _cachedSalonList(uid);
  }

  Future<List<Salon>?> _cachedSalonList(String uid) async {
    try {
      final data = await OfflineCache.instance.load(uid);
      final raw = data?['salon_list'];
      if (raw is! List) return null;
      return [
        for (final r in raw)
          if (r is Map && Salon.fromJson(Map<String, dynamic>.from(r)) != null)
            Salon.fromJson(Map<String, dynamic>.from(r))!,
      ];
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------------
  // Kreyasyon / manm / admin
  // ------------------------------------------------------------------

  Future<Salon> createSalon({
    required String name,
    required List<String> friendIds,
  }) async {
    final uid = _requireMe();
    final clean = SalonLogic.cleanName(name);
    if (clean.isEmpty) throw SalonException(_t('salonNameRequired'));
    final friends = friendIds.where((id) => id.isNotEmpty && id != uid).toSet();
    if (!SalonLogic.validTextFriendCount(friends.length)) {
      throw SalonException(_t('salonChooseFriendsText'));
    }
    try {
      final result = await _client.rpc('salon_create', params: {
        'p_name': clean,
        'p_member_ids': friends.toList(),
      }).timeout(const Duration(seconds: 20));
      final salonId = result?.toString() ?? '';
      if (salonId.isEmpty) throw SalonException(_t('salonCreateFailed'));
      final salons = await mySalons();
      return salons.firstWhere(
        (s) => s.id == salonId,
        orElse: () => Salon(
          id: salonId,
          name: clean,
          createdBy: uid,
          createdAt: DateTime.now(),
          memberCount: friends.length + 1,
          myRole: 'admin',
        ),
      );
    } on SalonException {
      rethrow;
    } catch (e) {
      logError('salon-create', e);
      throw SalonException(_t('salonCreateFailed'));
    }
  }

  Future<List<SalonMember>> members(String salonId) async {
    _requireMe();
    final rows = await _client
        .from('salon_members')
        .select('user_id, role, joined_at, muted')
        .eq('salon_id', salonId)
        .order('joined_at', ascending: true)
        .timeout(const Duration(seconds: 15));
    final ids = <String>[for (final r in rows) '${(r as Map)['user_id'] ?? ''}']
      ..remove('');
    final profiles = await _profiles(ids);
    return [
      for (final r in rows)
        SalonMember(
          userId: '${(r as Map)['user_id'] ?? ''}',
          role: '${r['role'] ?? 'member'}',
          phone: '${profiles['${r['user_id']}']?['phone'] ?? ''}',
          photoUrl: profiles['${r['user_id']}']?['photo_url']?.toString(),
          displayName: profiles['${r['user_id']}']?['display_name']?.toString(),
          joinedAt: DateTime.tryParse('${r['joined_at'] ?? ''}')?.toLocal(),
          muted: r['muted'] == true,
        ),
    ];
  }

  Future<Map<String, Map<String, dynamic>>> _profiles(List<String> ids) async {
    final out = <String, Map<String, dynamic>>{};
    final clean = ids.where((id) => id.isNotEmpty).toSet().toList();
    if (clean.isEmpty) return out;
    try {
      final rows = await _client
          .from('profiles')
          .select('id, phone, photo_url, display_name')
          .inFilter('id', clean)
          .timeout(const Duration(seconds: 15));
      for (final r in rows) {
        final m = Map<String, dynamic>.from(r as Map);
        out['${m['id']}'] = m;
      }
    } catch (_) {}
    return out;
  }

  /// Pwofil piblik (telefòn + foto + non) pou yon
  /// manm/expéditè, menm si l pa manm salon an ankò.
  Future<({String phone, String? photoUrl, String? displayName})> profileOf(
      String userId) async {
    final profiles = await _profiles([userId]);
    final p = profiles[userId];
    return (
      phone: '${p?['phone'] ?? ''}',
      photoUrl: p?['photo_url']?.toString(),
      displayName: p?['display_name']?.toString(),
    );
  }

  Future<void> addMember(String salonId, String userId) async {
    _requireMe();
    try {
      await _client.rpc('salon_add_member', params: {
        'p_salon_id': salonId,
        'p_user_id': userId,
      }).timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('salon-add-member', e);
      throw SalonException(_t('salonAddFailed'));
    }
  }

  Future<void> removeMember(String salonId, String userId) async {
    _requireMe();
    try {
      await _client.rpc('salon_remove_member', params: {
        'p_salon_id': salonId,
        'p_user_id': userId,
      }).timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('salon-remove-member', e);
      throw SalonException(_t('salonRemoveFailed'));
    }
  }

  /// Kite salon an: retire salon_members, transfere admin bay
  /// pi ansyen manm ki rete a, salon vid la fèmen (sèvè a).
  Future<void> leaveSalon(String salonId) async {
    _requireMe();
    try {
      await _client.rpc('salon_leave', params: {
        'p_salon_id': salonId,
      }).timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('salon-leave', e);
      throw SalonException(_t('salonLeaveFailed'));
    }
    unawaited(refresh());
  }

  Future<void> setMuted(String salonId, bool muted) async {
    final uid = _requireMe();
    await _client
        .from('salon_members')
        .update({'muted': muted})
        .eq('salon_id', salonId)
        .eq('user_id', uid)
        .timeout(const Duration(seconds: 15));
  }

  Future<void> markRead(String salonId) async {
    final uid = myId;
    if (uid == null) return;
    // Badj la desann touswit (optimis), refresh la konfime.
    final known = _unreadBySalon[salonId] ?? 0;
    if (known > 0) {
      _unreadBySalon[salonId] = 0;
      final next = textUnreadMessages.value - known;
      textUnreadMessages.value = next < 0 ? 0 : next;
    }
    try {
      await _client
          .from('salon_members')
          .update({'last_read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('salon_id', salonId)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
    unawaited(refresh());
  }

  /// Admin sèlman (sèvè a verifye): non + foto salon an.
  Future<void> updateSalon(
    String salonId, {
    String? name,
    List<int>? photoBytes,
    String photoExtension = 'jpg',
  }) async {
    final uid = _requireMe();
    String? photoRef;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      final ext = photoExtension.toLowerCase() == 'png' ? 'png' : 'jpg';
      photoRef = await R2MediaService.instance.uploadBytes(
        kind: 'avatar',
        key: 'avatar/$uid/salon-$salonId.$ext',
        bytes: photoBytes,
        contentType: R2MediaService.contentTypeForExtension(ext),
      );
      // ?v= pou nouvo foto a parèt touswit (menm règ avatar).
      photoRef = '$photoRef?v=${DateTime.now().millisecondsSinceEpoch}';
    }
    try {
      await _client.rpc('salon_update', params: {
        'p_salon_id': salonId,
        'p_name': name == null ? null : SalonLogic.cleanName(name),
        'p_photo_url': photoRef,
      }).timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('salon-update', e);
      throw SalonException(_t('salonUpdateFailed'));
    }
  }

  // ------------------------------------------------------------------
  // Mesaj yo
  // ------------------------------------------------------------------

  Future<List<SalonMessage>> messages(String salonId, {int limit = 120}) async {
    final uid = _requireMe();
    try {
      final rows = await _client
          .from('salon_messages')
          .select(
              'id, salon_id, sender_id, kind, body, media_url, duration_ms, reply_to, created_at, deleted_at')
          .eq('salon_id', salonId)
          .order('created_at', ascending: false)
          .limit(limit)
          .timeout(const Duration(seconds: 15));
      var list = <SalonMessage>[
        for (final r in rows)
          if (SalonMessage.fromRow(Map<String, dynamic>.from(r as Map)) != null)
            SalonMessage.fromRow(Map<String, dynamic>.from(r))!,
      ].reversed.toList();
      list = await _withReactions(list);
      unawaited(_cacheMessages(uid, salonId, list));
      return list;
    } catch (e) {
      logError('salon-messages', e);
      final cached = await _cachedMessages(uid, salonId);
      if (cached != null) return cached;
      rethrow;
    }
  }

  Future<List<SalonMessage>> _withReactions(List<SalonMessage> list) async {
    if (list.isEmpty) return list;
    try {
      final rows = await _client
          .from('salon_message_reactions')
          .select('message_id, user_id, emoji')
          .inFilter('message_id', [for (final m in list) m.id]).timeout(
              const Duration(seconds: 15));
      final byMessage = <String, List<({String userId, String emoji})>>{};
      for (final r in rows) {
        final m = Map<String, dynamic>.from(r as Map);
        byMessage
            .putIfAbsent('${m['message_id']}', () => [])
            .add((userId: '${m['user_id']}', emoji: '${m['emoji']}'));
      }
      return [
        for (final m in list)
          m.copyWith(reactions: byMessage[m.id] ?? const []),
      ];
    } catch (_) {
      return list;
    }
  }

  final Map<String, List<SalonMessage>> _messagesMemory = {};

  Future<void> _cacheMessages(
      String uid, String salonId, List<SalonMessage> list) async {
    _messagesMemory[salonId] = list;
    try {
      final data = await OfflineCache.instance.load(uid);
      final existing = <String, dynamic>{};
      final raw = data?['salon_messages'];
      if (raw is Map) {
        raw.forEach((k, v) => existing['$k'] = v);
      }
      existing[salonId] = [
        for (final m in list.where((m) => !m.pending)) m.toJson()
      ];
      await OfflineCache.instance.saveMerged(uid, {'salon_messages': existing});
    } catch (_) {}
  }

  Future<List<SalonMessage>?> _cachedMessages(
      String uid, String salonId) async {
    final memory = _messagesMemory[salonId];
    if (memory != null) return memory;
    try {
      final data = await OfflineCache.instance.load(uid);
      final raw = data?['salon_messages'];
      if (raw is! Map) return null;
      final rows = raw[salonId];
      if (rows is! List) return null;
      return [
        for (final r in rows)
          if (r is Map &&
              SalonMessage.fromRow(Map<String, dynamic>.from(r)) != null)
            SalonMessage.fromRow(Map<String, dynamic>.from(r))!,
      ];
    } catch (_) {
      return null;
    }
  }

  /// Voye yon mesaj. Medya a monte R2 anvan insert la; push
  /// salon_message la pati apre insert la (send-push verifye
  /// manm / blokaj / Muet / preferans sou sèvè a).
  Future<SalonMessage> sendMessage(
    String salonId, {
    required String kind,
    String body = '',
    List<int>? mediaBytes,
    File? mediaFile,
    String mediaExtension = 'jpg',
    int durationMs = 0,
    String? replyToId,
    String? existingMediaUrl,
    String? messageId,
  }) async {
    final uid = _requireMe();
    // Menm UUID bul lokal la (pwen 13b): retry a re-itilize l,
    // kle medya a menm, konfli PK = mesaj la deja sou sèvè a.
    final id = messageId ?? newId();
    final safeDurationMs = SalonLogic.clampDurationMs(kind, durationMs);
    String? mediaUrl = existingMediaUrl;
    if (mediaUrl == null && (mediaBytes != null || mediaFile != null)) {
      final ext = mediaExtension.toLowerCase().replaceAll('.', '');
      final key = 'chat/$uid/$id.$ext';
      final contentType = kind == 'document'
          ? documentContentType(ext)
          : R2MediaService.contentTypeForExtension(ext);
      try {
        mediaUrl = mediaFile != null
            ? await R2MediaService.instance.uploadFile(
                kind: 'chat',
                key: key,
                file: mediaFile,
                contentType: contentType,
                salonId: salonId,
              )
            : await R2MediaService.instance.uploadBytes(
                kind: 'chat',
                key: key,
                bytes: mediaBytes!,
                contentType: contentType,
                salonId: salonId,
              );
      } catch (e) {
        final detail = SalonLogic.errorDetailFor(e);
        logError('salon-media-upload', e, detail: 'kind=$kind $detail');
        throw SalonException(_t('salonSendFailed'), detail: detail);
      }
    }
    final row = {
      'id': id,
      'salon_id': salonId,
      'sender_id': uid,
      'kind': kind,
      'body': body,
      'media_url': mediaUrl,
      'duration_ms': safeDurationMs,
      'reply_to': replyToId,
    };
    try {
      final inserted = await _client
          .from('salon_messages')
          .insert(row)
          .select(
              'id, salon_id, sender_id, kind, body, media_url, duration_ms, reply_to, created_at, deleted_at')
          .single()
          .timeout(const Duration(seconds: 20));
      final message =
          SalonMessage.fromRow(Map<String, dynamic>.from(inserted))!;
      unawaited(_pushSalonMessage(message.id));
      return message;
    } catch (e) {
      final raw = e.toString().toLowerCase();
      final duplicate = raw.contains('23505') ||
          raw.contains('duplicate key') ||
          raw.contains('already exists');
      if (duplicate) {
        // Mesaj la te deja rive (repons pèdi/timeout): re-li
        // liy sèvè a, siksè san doublon, san dezyèm push.
        try {
          final rows = await _client
              .from('salon_messages')
              .select(
                  'id, salon_id, sender_id, kind, body, media_url, duration_ms, reply_to, created_at, deleted_at')
              .eq('id', id)
              .limit(1)
              .timeout(const Duration(seconds: 15));
          if (rows.isNotEmpty) {
            return SalonMessage.fromRow(
                Map<String, dynamic>.from(rows.first))!;
          }
        } catch (_) {}
      }
      final detail = SalonLogic.errorDetailFor(e);
      logError('salon-send-insert', e, detail: 'kind=$kind $detail');
      throw SalonException(_t('salonSendFailed'), detail: detail);
    }
  }

  Future<void> _pushSalonMessage(String messageId) async {
    try {
      await _client.functions.invoke('send-push', body: {
        'type': 'salon_message',
        'message_id': messageId,
      }).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Push la se anplis: mesaj la deja sou sèvè a.
    }
  }

  Future<void> sendText(String salonId, String body, {String? replyToId}) =>
      sendMessage(salonId, kind: 'text', body: body, replyToId: replyToId);

  Future<void> sendLocation(String salonId,
          {required double lat,
          required double lng,
          double accuracy = 0,
          String? replyToId}) =>
      sendMessage(
        salonId,
        kind: locationKind,
        body: encodeLocationPayload(
            LocationPayload(lat: lat, lng: lng, accuracy: accuracy)),
        replyToId: replyToId,
      );

  /// Reyaksyon: menm emoji a ankò = retire l; lòt emoji = ranplase.
  Future<void> toggleReaction(SalonMessage message, String emoji) async {
    final uid = _requireMe();
    final mine = message.reactions.where((r) => r.userId == uid).toList();
    try {
      if (mine.isNotEmpty && mine.first.emoji == emoji) {
        await _client
            .from('salon_message_reactions')
            .delete()
            .eq('message_id', message.id)
            .eq('user_id', uid)
            .timeout(const Duration(seconds: 15));
      } else {
        await _client.from('salon_message_reactions').upsert({
          'message_id': message.id,
          'user_id': uid,
          'emoji': emoji,
        }).timeout(const Duration(seconds: 15));
      }
    } catch (e) {
      logError('salon-reaction', e);
      throw SalonException(_t('error'));
    }
  }

  /// Efase pwòp mesaj mwen pou tout moun (tras la rete).
  Future<void> deleteMessage(String messageId) async {
    final uid = _requireMe();
    await _client
        .from('salon_messages')
        .update({
          'deleted_at': DateTime.now().toUtc().toIso8601String(),
          'body': '',
          'media_url': null,
        })
        .eq('id', messageId)
        .eq('sender_id', uid)
        .timeout(const Duration(seconds: 15));
  }

  // ------------------------------------------------------------------
  // Realtime
  // ------------------------------------------------------------------

  RealtimeChannel watchSalon(String salonId, void Function() onChange) {
    final channel =
        _client.channel('salon-$salonId-${_channelSeq++}-${myId ?? 'anon'}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salon_messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'salon_id',
            value: salonId,
          ),
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salon_members',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'salon_id',
            value: salonId,
          ),
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salon_message_reactions',
          callback: (_) => onChange(),
        )
        .subscribe();
    return channel;
  }

  RealtimeChannel watchMySalons(void Function() onChange) {
    final channel =
        _client.channel('salons-${_channelSeq++}-${myId ?? 'anon'}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salon_messages',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salon_members',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'salons',
          callback: (_) => onChange(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'voice_room_members',
          callback: (_) => onChange(),
        )
        .subscribe();
    return channel;
  }

  Future<void> unwatch(RealtimeChannel? channel) async {
    if (channel == null) return;
    try {
      await _client.removeChannel(channel);
    } catch (_) {}
  }
}
