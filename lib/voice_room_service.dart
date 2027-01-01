import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'ken_log.dart';
import 'offline_cache.dart';

/// Vag 4 — #14 Salon Vwa (LiveKit, odyo sèlman).
///
/// Kreye yon salon (non + 1 a 9 zanmi, 10 max ak kreyatè a),
/// antre, mute, soti,
/// epi wè ki moun k ap pale (sèk lumineux nan paj la).
/// SQL: sql-vag4.txt apa repo a (voice_rooms + voice_room_members,
/// RLS manm sèlman, admin zewo aksè).
///
/// LIMIT ONÈT — TOKEN SÈVÈ A POKO PARE:
/// Edge Function `livekit-token` deplwaye a resevwa SÈLMAN
/// `{call_id}`: li verifye liy `public.calls` la (caller/callee)
/// epi li bay token pou room = calls.id. Li pa konnen salon yo.
/// Kliyan sa a rele l ak `{voice_room_id}` epi li tann menm fòm
/// repons lan `{url, token, room, identity}`. Jous yon chanjman
/// sèvè ajoute branch voice_room_id a (verifye manm nan
/// voice_room_members + salon aktif, room = 'voice-' || id),
/// antre nan salon an ap echwe pwòp ak mesaj klè nan paj la.
/// Nou pa manyen call_service.dart ni livekit-token isit la:
/// pati apèl yo jele.
class VoiceRoomException implements Exception {
  const VoiceRoomException(this.message);
  final String message;
  @override
  String toString() => message;
}

class VoiceRoom {
  const VoiceRoom({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.status,
    required this.createdAt,
  });
  final String id;
  final String name;
  final String createdBy;
  final String status; // active | ended
  final DateTime createdAt;
  bool get isActive => status == 'active';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'created_by': createdBy,
        'status': status,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  static VoiceRoom? fromRow(Map<String, dynamic> r) {
    final id = '${r['id'] ?? ''}';
    if (id.isEmpty) return null;
    return VoiceRoom(
      id: id,
      name: '${r['name'] ?? ''}',
      createdBy: '${r['created_by'] ?? ''}',
      status: '${r['status'] ?? 'active'}',
      createdAt: DateTime.tryParse('${r['created_at'] ?? ''}')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class VoiceRoomMember {
  const VoiceRoomMember({
    required this.userId,
    required this.role,
    required this.displayName,
    required this.phone,
    this.photoUrl,
    this.leftAt,
    this.lastSeenAt,
    this.joinedAt,
  });
  final String userId;
  final String role; // host | member
  final String displayName;
  final String phone;
  final String? photoUrl;
  final DateTime? leftAt;

  /// Heartbeat prezans lan: moun lan anndan vre sèlman si
  /// left_at null epi last_seen_at < 45 s (fix fantòm
  /// « 1 dedans » an: ansyen liy left_at null san heartbeat
  /// pa konte ankò).
  final DateTime? lastSeenAt;
  final DateTime? joinedAt;
  bool get isHost => role == 'host';

  bool isPresentAt(DateTime now) => VoiceRoomLogic.isPresent(
      leftAt: leftAt, lastSeenAt: lastSeenAt, now: now);
  bool get isPresent => isPresentAt(DateTime.now());

  /// Non pou afiche: non kontak ANREJISTRE a sèlman, sinon
  /// nimewo a (pa janm non piblik la).
  String get label => AuthService.instance
      .resolveCachedDisplayName(phone: phone, profileId: userId);

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'role': role,
        'display_name': displayName,
        'phone': phone,
        'photo_url': photoUrl,
        'left_at': leftAt?.toUtc().toIso8601String(),
        'last_seen_at': lastSeenAt?.toUtc().toIso8601String(),
        'joined_at': joinedAt?.toUtc().toIso8601String(),
      };

  static VoiceRoomMember? fromJson(Map<String, dynamic> r) {
    final userId = '${r['user_id'] ?? ''}';
    if (userId.isEmpty) return null;
    return VoiceRoomMember(
      userId: userId,
      role: '${r['role'] ?? 'member'}',
      displayName: '${r['display_name'] ?? ''}',
      phone: '${r['phone'] ?? ''}',
      photoUrl: r['photo_url']?.toString(),
      leftAt: DateTime.tryParse('${r['left_at'] ?? ''}')?.toLocal(),
      lastSeenAt: DateTime.tryParse('${r['last_seen_at'] ?? ''}')?.toLocal(),
      joinedAt: DateTime.tryParse('${r['joined_at'] ?? ''}')?.toLocal(),
    );
  }
}

class VoiceRoomSummary {
  const VoiceRoomSummary({required this.room, required this.members});
  final VoiceRoom room;
  final List<VoiceRoomMember> members;

  /// Konbyen moun aktif anndan kounya a (heartbeat < 45 s).
  int get activeCount => VoiceRoomLogic.activeCount(members);
  int get memberCount => members.length;

  Map<String, dynamic> toJson() => {
        'room': room.toJson(),
        'members': [for (final m in members) m.toJson()],
      };

  static VoiceRoomSummary? fromJson(Map<String, dynamic> r) {
    final rawRoom = r['room'];
    if (rawRoom is! Map) return null;
    final room = VoiceRoom.fromRow(Map<String, dynamic>.from(rawRoom));
    if (room == null) return null;
    final rawMembers = r['members'];
    return VoiceRoomSummary(
      room: room,
      members: VoiceRoomLogic.dedupeMembers([
        if (rawMembers is List)
          for (final m in rawMembers)
            if (m is Map &&
                VoiceRoomMember.fromJson(Map<String, dynamic>.from(m)) !=
                    null)
              VoiceRoomMember.fromJson(Map<String, dynamic>.from(m))!,
      ]),
    );
  }
}

/// Eta sesyon LiveKit salon an (paj la koute l).
class VoiceRoomSession {
  const VoiceRoomSession({
    this.roomId,
    this.connecting = false,
    this.connected = false,
    this.micMuted = false,
    this.speakingIds = const {},
    this.presentIds = const {},
    this.mutedIds = const {},
  });
  final String? roomId;
  final bool connecting;
  final bool connected;
  final bool micMuted;

  /// Idantite LiveKit = user_id Supabase (menm konvansyon ak apèl yo).
  final Set<String> speakingIds;
  final Set<String> presentIds;
  final Set<String> mutedIds;

  VoiceRoomSession copyWith({
    String? roomId,
    bool? connecting,
    bool? connected,
    bool? micMuted,
    Set<String>? speakingIds,
    Set<String>? presentIds,
    Set<String>? mutedIds,
  }) {
    return VoiceRoomSession(
      roomId: roomId ?? this.roomId,
      connecting: connecting ?? this.connecting,
      connected: connected ?? this.connected,
      micMuted: micMuted ?? this.micMuted,
      speakingIds: speakingIds ?? this.speakingIds,
      presentIds: presentIds ?? this.presentIds,
      mutedIds: mutedIds ?? this.mutedIds,
    );
  }
}

/// Lojik pi, testab.
class VoiceRoomLogic {
  static const int minFriends = 1;
  static const int maxFriends = 9;
  static const int maxMembers = 10;

  /// Fenèt prezans lan: heartbeat chak 15 s, aktif si
  /// dènye heartbeat la gen mwens pase 45 s.
  static const Duration presenceWindow = Duration(seconds: 45);
  static const Duration heartbeatEvery = Duration(seconds: 15);

  static bool isPresent({
    required DateTime? leftAt,
    required DateTime? lastSeenAt,
    required DateTime now,
  }) {
    if (leftAt != null || lastSeenAt == null) return false;
    final age = now.difference(lastSeenAt);
    return !age.isNegative && age < presenceWindow;
  }

  static int activeCount(List<VoiceRoomMember> members, [DateTime? now]) {
    final at = now ?? DateTime.now();
    return members.where((m) => m.isPresentAt(at)).length;
  }

  static const int maxName = 60;

  /// Kite définitivement: si sesyon an nan salon sa a, kite
  /// apèl la anvan (leave), apre RPC a efase manm lan.
  static bool shouldLeaveSessionFirst({
    required String? sessionRoomId,
    required String roomId,
  }) =>
      sessionRoomId == roomId;

  /// Dènye manm ki kite définitivement = salon an fèmen
  /// (sèvè a mete status ended nan RPC a).
  static bool closesRoomAfterLeave(int remainingMembers) =>
      remainingMembers <= 0;

  static String cleanName(String s) {
    final v = s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return v.length <= maxName ? v : v.substring(0, maxName).trim();
  }

  static bool validFriendCount(int n) => n >= minFriends && n <= maxFriends;

  /// Dedouble manm pa user_id (pwen 8): liy doublon nan
  /// voice_room_members pa gonfle memberCount/activeCount.
  /// Priyorite: host anvan member, apre heartbeat ki pi fre a,
  /// apre liy ki poko kite a.
  static List<VoiceRoomMember> dedupeMembers(
      Iterable<VoiceRoomMember> members) {
    final byId = <String, VoiceRoomMember>{};
    int score(VoiceRoomMember m) =>
        (m.isHost ? 4 : 0) + (m.leftAt == null ? 2 : 0);
    for (final m in members) {
      final existing = byId[m.userId];
      if (existing == null) {
        byId[m.userId] = m;
        continue;
      }
      final a = score(existing);
      final b = score(m);
      if (b > a) {
        byId[m.userId] = m;
      } else if (b == a) {
        final ea = existing.lastSeenAt;
        final eb = m.lastSeenAt;
        if (eb != null && (ea == null || eb.isAfter(ea))) {
          byId[m.userId] = m;
        }
      }
    }
    return byId.values.toList();
  }

  /// Dedouble salon pa id (kach ki te gen doublon, pwen 8).
  static List<VoiceRoomSummary> dedupeSummaries(
      Iterable<VoiceRoomSummary> summaries) {
    final byId = <String, VoiceRoomSummary>{};
    for (final s in summaries) {
      byId.putIfAbsent(
        s.room.id,
        () => VoiceRoomSummary(
            room: s.room, members: dedupeMembers(s.members)),
      );
    }
    return byId.values.toList();
  }

  /// Menm fòm repons ak apèl yo: {url, token, room, identity}.
  static ({String url, String token})? parseTokenResponse(Object? data) {
    if (data is! Map) return null;
    final url = '${data['url'] ?? ''}'.trim();
    final token = '${data['token'] ?? ''}'.trim();
    if (url.isEmpty || token.isEmpty) return null;
    return (url: url, token: token);
  }
}

class VoiceRoomService {
  VoiceRoomService._();
  static final VoiceRoomService instance = VoiceRoomService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get myId => _client.auth.currentUser?.id;

  final ValueNotifier<VoiceRoomSession> session =
      ValueNotifier<VoiceRoomSession>(const VoiceRoomSession());

  lk.Room? _room;
  lk.EventsListener<lk.RoomEvent>? _listener;
  bool _joining = false;
  Timer? _heartbeat;

  String _requireMe() {
    final uid = myId;
    if (uid == null) {
      throw const VoiceRoomException('Vous n\'êtes pas connecté.');
    }
    return uid;
  }

  // Kreyasyon an atant (pwen 8): menm UUID kliyan an re-itilize
  // sou retry apre timeout anbigi, jous siksè oswa chanjman
  // non/manm — pa janm dezyèm salon menm non an.
  String? _pendingCreateId;
  String? _pendingCreateFingerprint;

  static String _newRoomId() {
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

  /// Kreye salon an + manm yo (mwen = host, 1 a 9 zanmi).
  /// Idempotan (pwen 8): UUID kliyan an, konfli PK = salon an
  /// te deja kreye (repons pèdi), nou re-li l olye kreye yon
  /// lòt. Manm yo antre youn pa youn, doublon inyore.
  Future<VoiceRoomSummary> createRoom({
    required String name,
    required List<String> friendIds,
    String? clientRoomId,
  }) async {
    final uid = _requireMe();
    final clean = VoiceRoomLogic.cleanName(name);
    if (clean.isEmpty) {
      throw const VoiceRoomException('Donnez un nom au salon.');
    }
    final friends = friendIds.where((id) => id.isNotEmpty && id != uid).toSet();
    if (!VoiceRoomLogic.validFriendCount(friends.length)) {
      throw const VoiceRoomException(
        'Choisissez entre 1 et 9 amis pour le salon (10 max avec vous).',
      );
    }
    final fingerprint = '$clean|${(friends.toList()..sort()).join(',')}';
    final roomId = clientRoomId ??
        (_pendingCreateFingerprint == fingerprint
            ? (_pendingCreateId ??= _newRoomId())
            : (_pendingCreateId = _newRoomId()));
    _pendingCreateFingerprint = fingerprint;
    var createdHere = false;
    VoiceRoom? room;
    try {
      final roomRows = await _client
          .from('voice_rooms')
          .insert({'id': roomId, 'name': clean, 'created_by': uid})
          .select()
          .timeout(const Duration(seconds: 15));
      if (roomRows.isNotEmpty) {
        room = VoiceRoom.fromRow(Map<String, dynamic>.from(roomRows.first));
        createdHere = true;
      }
    } on PostgrestException catch (e) {
      final duplicate = e.code == '23505' ||
          e.message.toLowerCase().contains('duplicate');
      if (!duplicate) {
        logError('voice-room-create', e);
        throw VoiceRoomException(
          'Création du salon impossible (${e.code ?? 'serveur'}). '
          'Vérifiez la connexion puis réessayez.',
        );
      }
      // Salon an te deja la (premye esè a te pase, repons lan
      // pèdi): re-li l, pa kreye yon dezyèm.
      final rows = await _client
          .from('voice_rooms')
          .select('id, name, created_by, status, created_at')
          .eq('id', roomId)
          .limit(1)
          .timeout(const Duration(seconds: 15));
      if (rows.isNotEmpty) {
        room = VoiceRoom.fromRow(Map<String, dynamic>.from(rows.first));
      }
    }
    if (room == null) {
      throw const VoiceRoomException('Création du salon refusée.');
    }
    try {
      // Youn pa youn: yon manm ki deja la (retry) pa bloke
      // rès yo, epi pa gen doublon si unique a poko sou sèvè a
      // nou dedouble nan parsing la kanmenm.
      for (final member in [
        {'room_id': room.id, 'user_id': uid, 'role': 'host'},
        for (final id in friends)
          {'room_id': room.id, 'user_id': id, 'role': 'member'},
      ]) {
        try {
          await _client
              .from('voice_room_members')
              .insert(member)
              .timeout(const Duration(seconds: 15));
        } on PostgrestException catch (e) {
          if (e.code != '23505' &&
              !e.message.toLowerCase().contains('duplicate')) {
            rethrow;
          }
        }
      }
    } catch (e) {
      logError('voice-room-create-members', e);
      // Efase salon an sèlman si se nou ki fenk kreye l nan
      // esè sa a; yon salon retry a pa dwe disparèt.
      if (createdHere) {
        try {
          await _client.from('voice_rooms').delete().eq('id', room.id);
        } catch (_) {}
      }
      throw const VoiceRoomException(
        'Création du salon impossible. Vérifiez la connexion puis réessayez.',
      );
    }
    _pendingCreateId = null;
    _pendingCreateFingerprint = null;
    // Salon an deja kreye: yon echèk re-lekti pa dwe rapòte
    // kreyasyon an kòm echwe (retry ta kreye doublon).
    try {
      final summaries = await myRooms();
      return summaries.firstWhere(
        (s) => s.room.id == room!.id,
        orElse: () => VoiceRoomSummary(room: room!, members: const []),
      );
    } catch (e) {
      logError('voice-room-create-reread', e);
      return VoiceRoomSummary(room: room, members: const []);
    }
  }

  /// Salon aktif kote mwen manm, ak manm yo + pwofil yo.
  /// Chak repons sèvè sove nan kach offline la (kle
  /// voice_rooms, mare ak kont lan); offline, dènye lis la
  /// retounen olye yon erè. Prezans kach la pa bay fantòm:
  /// heartbeat la ekspire apre 45 s pou kont li.
  Future<List<VoiceRoomSummary>> myRooms() async {
    final uid = _requireMe();
    try {
      final rooms = await _myRoomsFromServer(uid);
      unawaited(_cacheRooms(uid, rooms));
      return rooms;
    } catch (_) {
      final cached = await _cachedRooms(uid);
      if (cached != null) return cached;
      rethrow;
    }
  }

  /// Lis salon vokal nan kach offline la (null si pa gen kach
  /// pou kont sa a): paj la montre l TOUSWIT, san spinner,
  /// pandan rezo a rafrechi an background (cache-first).
  Future<List<VoiceRoomSummary>?> cachedRooms() async {
    String? uid;
    try {
      uid = myId;
    } catch (_) {
      return null;
    }
    if (uid == null) return null;
    return _cachedRooms(uid);
  }

  Future<void> _cacheRooms(String uid, List<VoiceRoomSummary> rooms) async {
    try {
      await OfflineCache.instance.saveMerged(uid, {
        'voice_rooms': [for (final r in rooms) r.toJson()],
      });
    } catch (_) {}
  }

  Future<List<VoiceRoomSummary>?> _cachedRooms(String uid) async {
    try {
      final data = await OfflineCache.instance.load(uid);
      final raw = data?['voice_rooms'];
      if (raw is! List) return null;
      return VoiceRoomLogic.dedupeSummaries([
        for (final r in raw)
          if (r is Map &&
              VoiceRoomSummary.fromJson(Map<String, dynamic>.from(r)) !=
                  null)
            VoiceRoomSummary.fromJson(Map<String, dynamic>.from(r))!,
      ]);
    } catch (_) {
      return null;
    }
  }

  Future<List<VoiceRoomSummary>> _myRoomsFromServer(String uid) async {
    final mine = await _client
        .from('voice_room_members')
        .select('room_id')
        .eq('user_id', uid)
        .timeout(const Duration(seconds: 15));
    final roomIds = <String>{
      for (final r in mine) '${(r as Map)['room_id'] ?? ''}',
    }..remove('');
    if (roomIds.isEmpty) return const [];
    final roomRows = await _client
        .from('voice_rooms')
        .select('id, name, created_by, status, created_at')
        .inFilter('id', roomIds.toList())
        .eq('status', 'active')
        .order('created_at', ascending: false)
        .timeout(const Duration(seconds: 15));
    final rooms = <VoiceRoom>[
      for (final r in roomRows)
        if (VoiceRoom.fromRow(Map<String, dynamic>.from(r as Map)) != null)
          VoiceRoom.fromRow(Map<String, dynamic>.from(r))!,
    ];
    if (rooms.isEmpty) return const [];
    // last_seen_at/joined_at: kolòn heartbeat yo (SQL Salons).
    // Anvan SQL la kouri, select la echwe: rezèv san yo pou
    // lis la pa kraze (prezans lan rete 0, pa fantòm).
    List<dynamic> memberRows;
    try {
      memberRows = await _client
          .from('voice_room_members')
          .select('room_id, user_id, role, left_at, last_seen_at, joined_at')
          .inFilter('room_id', [for (final r in rooms) r.id]).timeout(
              const Duration(seconds: 15));
    } on PostgrestException {
      memberRows = await _client
          .from('voice_room_members')
          .select('room_id, user_id, role, left_at')
          .inFilter('room_id', [for (final r in rooms) r.id]).timeout(
              const Duration(seconds: 15));
    }
    final userIds = <String>{
      for (final r in memberRows) '${(r as Map)['user_id'] ?? ''}',
    }..remove('');
    final profiles = <String, Map<String, dynamic>>{};
    if (userIds.isNotEmpty) {
      final rows = await _client
          .from('profiles')
          .select('id, display_name, phone, photo_url')
          .inFilter('id', userIds.toList())
          .timeout(const Duration(seconds: 15));
      for (final r in rows) {
        final m = Map<String, dynamic>.from(r as Map);
        profiles['${m['id']}'] = m;
      }
    }
    final byRoom = <String, List<VoiceRoomMember>>{};
    for (final r in memberRows) {
      final m = Map<String, dynamic>.from(r as Map);
      final userId = '${m['user_id'] ?? ''}';
      final p = profiles[userId];
      byRoom.putIfAbsent('${m['room_id']}', () => []).add(
            VoiceRoomMember(
              userId: userId,
              role: '${m['role'] ?? 'member'}',
              displayName: '${p?['display_name'] ?? ''}',
              phone: '${p?['phone'] ?? ''}',
              photoUrl: p?['photo_url']?.toString(),
              leftAt: DateTime.tryParse('${m['left_at'] ?? ''}')?.toLocal(),
              lastSeenAt:
                  DateTime.tryParse('${m['last_seen_at'] ?? ''}')?.toLocal(),
              joinedAt: DateTime.tryParse('${m['joined_at'] ?? ''}')?.toLocal(),
            ),
          );
    }
    return [
      for (final room in rooms)
        VoiceRoomSummary(
            room: room,
            members: VoiceRoomLogic.dedupeMembers(
                byRoom[room.id] ?? const [])),
    ];
  }

  /// Realtime: nenpòt chanjman salon/manm rele [onChange]
  /// (paj la re-chaje lis la). Retounen channel la pou unsubscribe.
  int _watchCounter = 0;

  RealtimeChannel watchRooms(void Function() onChange) {
    // Topic inik pa apèl (pwen 8): lis la ak paj salon an ka
    // koute an menm tan san youn koupe lòt la.
    final channel = _client
        .channel('voice-rooms-${myId ?? 'anon'}-${++_watchCounter}');
    channel
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'voice_rooms',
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

  /// Token salon an via Edge `livekit-token` (branch voice_room_id
  /// a poko sou sèvè a — gade limit onèt anwo fichye a).
  Future<({String url, String token})> _fetchToken(String roomId) async {
    try {
      final res = await _client.functions.invoke('livekit-token',
          body: {'voice_room_id': roomId}).timeout(const Duration(seconds: 10));
      final creds = VoiceRoomLogic.parseTokenResponse(res.data);
      if (creds == null) {
        throw const VoiceRoomException(
          'Le salon vocal n\'est pas encore activé sur le serveur.',
        );
      }
      return creds;
    } on VoiceRoomException {
      rethrow;
    } catch (_) {
      throw const VoiceRoomException(
        'Le salon vocal n\'est pas encore activé sur le serveur.',
      );
    }
  }

  /// Antre nan salon an (odyo sèlman, mikwo louvri).
  /// Pèmisyon mikwo a se paj la ki mande l anvan.
  Future<void> join(String roomId) async {
    final uid = _requireMe();
    if (_joining) return;
    if (session.value.connected && session.value.roomId == roomId) return;
    if (_room != null) await leave();
    _joining = true;
    session.value = VoiceRoomSession(roomId: roomId, connecting: true);
    lk.Room? room;
    lk.EventsListener<lk.RoomEvent>? listener;
    try {
      final creds = await _fetchToken(roomId);
      room = lk.Room(
        roomOptions: const lk.RoomOptions(
          adaptiveStream: true,
          dynacast: true,
          defaultAudioCaptureOptions: lk.AudioCaptureOptions(
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          ),
        ),
      );
      listener = room.createListener();
      _attachListeners(room, listener);
      await room
          .connect(
            creds.url,
            creds.token,
            connectOptions: const lk.ConnectOptions(autoSubscribe: true),
          )
          .timeout(const Duration(seconds: 15));
      _room = room;
      _listener = listener;
      room = null;
      listener = null;
      await _room!.localParticipant?.setMicrophoneEnabled(true);
      session.value = session.value.copyWith(
        connecting: false,
        connected: true,
        micMuted: false,
      );
      _syncPresence();
      // Prezans sou sèvè a + heartbeat chak 15 s (kat aktif la
      // wè m anndan sèlman pandan heartbeat la fre).
      unawaited(_markPresence(roomId, uid, inside: true));
      _startHeartbeat(roomId, uid);
      // Envite lòt manm yo (push salon_invite, send-push verifye
      // manm/prezans/blokaj/preferans sou sèvè a).
      unawaited(_pushInvite(roomId));
    } catch (e) {
      await _disposeRoom(room, listener);
      session.value = const VoiceRoomSession();
      if (e is VoiceRoomException) rethrow;
      throw const VoiceRoomException(
        'Impossible d\'entrer dans le salon. Réessayez.',
      );
    } finally {
      _joining = false;
    }
  }

  void _attachListeners(lk.Room room, lk.EventsListener<lk.RoomEvent> l) {
    l
      ..on<lk.ActiveSpeakersChangedEvent>((e) {
        session.value = session.value.copyWith(
          speakingIds: {for (final p in e.speakers) p.identity},
        );
        _syncPresence();
      })
      ..on<lk.ParticipantConnectedEvent>((_) => _syncPresence())
      ..on<lk.ParticipantDisconnectedEvent>((_) => _syncPresence())
      ..on<lk.TrackMutedEvent>((_) => _syncPresence())
      ..on<lk.TrackUnmutedEvent>((_) => _syncPresence())
      ..on<lk.RoomDisconnectedEvent>((_) {
        final roomId = session.value.roomId;
        final uid = myId;
        _stopHeartbeat();
        _room = null;
        _listener = null;
        session.value = const VoiceRoomSession();
        if (roomId != null && uid != null) {
          unawaited(_markPresence(roomId, uid, inside: false));
        }
      });
  }

  void _syncPresence() {
    final room = _room;
    if (room == null) return;
    final present = <String>{};
    final muted = <String>{};
    final local = room.localParticipant;
    if (local != null) {
      present.add(local.identity);
      if (local.isMuted) muted.add(local.identity);
    }
    for (final p in room.remoteParticipants.values) {
      present.add(p.identity);
      if (p.isMuted) muted.add(p.identity);
    }
    session.value = session.value.copyWith(
      presentIds: present,
      mutedIds: muted,
    );
  }

  Future<void> toggleMute() async {
    final lp = _room?.localParticipant;
    if (lp == null || !session.value.connected) return;
    final nextMuted = !session.value.micMuted;
    session.value = session.value.copyWith(micMuted: nextMuted);
    try {
      await lp.setMicrophoneEnabled(!nextMuted);
      _syncPresence();
    } catch (_) {
      session.value = session.value.copyWith(micMuted: !nextMuted);
    }
  }

  /// Soti nan salon an: heartbeat la kanpe an premye, prezans
  /// DB a retire imedyatman (left_at + last_seen_at null) an
  /// paralèl ak dekoneksyon LiveKit la. Manm lan rete manm:
  /// re-antre a mache san bug.
  Future<void> leave() async {
    _stopHeartbeat();
    final roomId = session.value.roomId;
    final uid = myId;
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    session.value = const VoiceRoomSession();
    await Future.wait([
      _disposeRoom(room, listener),
      if (roomId != null && uid != null)
        _markPresence(roomId, uid, inside: false),
    ]);
  }

  /// Kite salon vokal la DÉFINITIVEMENT: manm lan disparèt
  /// nan lis la (RPC voice_room_leave_forever, SQL apa pou
  /// audit). Si mwen anndan salon sa a, leave() anvan pou
  /// koupe odyo/prezans lan. Pa gen fallback delete dirèk:
  /// si RPC a poko sou sèvè a, erè klè ak kòd la.
  Future<void> leaveForever(String roomId) async {
    _requireMe();
    if (VoiceRoomLogic.shouldLeaveSessionFirst(
        sessionRoomId: session.value.roomId, roomId: roomId)) {
      await leave();
    }
    try {
      await _client.rpc('voice_room_leave_forever', params: {
        'p_room_id': roomId,
      }).timeout(const Duration(seconds: 15));
    } on PostgrestException catch (e) {
      logError('voice-room-leave-forever', e, detail: e.code);
      throw VoiceRoomException(
        'Impossible de quitter définitivement le salon '
        '(${e.code ?? 'serveur'}). Réessayez.',
      );
    } catch (e) {
      logError('voice-room-leave-forever', e);
      throw const VoiceRoomException(
        'Impossible de quitter définitivement le salon. Réessayez.',
      );
    }
  }

  void _startHeartbeat(String roomId, String uid) {
    _stopHeartbeat();
    _heartbeat = Timer.periodic(VoiceRoomLogic.heartbeatEvery, (_) {
      if (session.value.roomId != roomId || !session.value.connected) {
        _stopHeartbeat();
        return;
      }
      unawaited(_markPresence(roomId, uid, inside: true, heartbeat: true));
    });
  }

  void _stopHeartbeat() {
    _heartbeat?.cancel();
    _heartbeat = null;
  }

  Future<void> _pushInvite(String roomId) async {
    try {
      await _client.functions.invoke('send-push', body: {
        'type': 'salon_invite',
        'voice_room_id': roomId,
      }).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Push la se anplis: salon an deja louvri.
    }
  }

  /// Host la sèlman: fèmen salon an pou tout moun (RLS + status).
  Future<void> endRoom(String roomId) async {
    final uid = _requireMe();
    if (session.value.roomId == roomId) await leave();
    final rows = await _client
        .from('voice_rooms')
        .update({
          'status': 'ended',
          'ended_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', roomId)
        .eq('created_by', uid)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw const VoiceRoomException(
        'Seul le créateur peut fermer le salon.',
      );
    }
  }

  Future<void> _markPresence(
    String roomId,
    String uid, {
    required bool inside,
    bool heartbeat = false,
  }) async {
    final now = DateTime.now().toUtc().toIso8601String();
    try {
      await _client
          .from('voice_room_members')
          .update({
            'left_at': inside ? null : now,
            'last_seen_at': inside ? now : null,
            if (inside && !heartbeat) 'joined_at': now,
          })
          .eq('room_id', roomId)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Anvan SQL heartbeat la: rezèv left_at sèlman pou
      // Kite a toujou make deyò a.
      try {
        await _client
            .from('voice_room_members')
            .update({'left_at': inside ? null : now})
            .eq('room_id', roomId)
            .eq('user_id', uid)
            .timeout(const Duration(seconds: 10));
      } catch (_) {
        // Prezans lan se afichaj sèlman; LiveKit se verite odyo a.
      }
    }
  }

  Future<void> _disposeRoom(
    lk.Room? room,
    lk.EventsListener<lk.RoomEvent>? listener,
  ) async {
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
}
