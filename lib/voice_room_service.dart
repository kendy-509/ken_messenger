import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart' as lk;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ken_log.dart';

/// Vag 4 — #14 Salon Vwa (LiveKit, odyo sèlman).
///
/// Kreye yon salon (non + 2 a 5 zanmi), antre, mute, soti,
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
  });
  final String userId;
  final String role; // host | member
  final String displayName;
  final String phone;
  final String? photoUrl;
  final DateTime? leftAt;
  bool get isHost => role == 'host';

  /// Non pou afiche: non anrejistre a, sinon nimewo a.
  String get label =>
      displayName.trim().isNotEmpty ? displayName.trim() : phone;
}

class VoiceRoomSummary {
  const VoiceRoomSummary({required this.room, required this.members});
  final VoiceRoom room;
  final List<VoiceRoomMember> members;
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
  static const int minFriends = 2;
  static const int maxFriends = 5;
  static const int maxName = 60;

  static String cleanName(String s) {
    final v = s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return v.length <= maxName ? v : v.substring(0, maxName).trim();
  }

  static bool validFriendCount(int n) => n >= minFriends && n <= maxFriends;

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

  String _requireMe() {
    final uid = myId;
    if (uid == null) {
      throw const VoiceRoomException('Vous n\'êtes pas connecté.');
    }
    return uid;
  }

  /// Kreye salon an + manm yo (mwen = host, 2 a 5 zanmi).
  /// Si manm yo echwe, salon an efase (pa gen salon vid òfelen).
  Future<VoiceRoomSummary> createRoom({
    required String name,
    required List<String> friendIds,
  }) async {
    final uid = _requireMe();
    final clean = VoiceRoomLogic.cleanName(name);
    if (clean.isEmpty) {
      throw const VoiceRoomException('Donnez un nom au salon.');
    }
    final friends = friendIds.where((id) => id.isNotEmpty && id != uid).toSet();
    if (!VoiceRoomLogic.validFriendCount(friends.length)) {
      throw const VoiceRoomException(
        'Choisissez entre 2 et 5 amis pour le salon.',
      );
    }
    final List<dynamic> roomRows;
    try {
      roomRows = await _client
          .from('voice_rooms')
          .insert({'name': clean, 'created_by': uid})
          .select()
          .timeout(const Duration(seconds: 15));
    } on PostgrestException catch (e) {
      logError('voice-room-create', e);
      throw VoiceRoomException(
        'Création du salon impossible (${e.code ?? 'serveur'}). '
        'Vérifiez la connexion puis réessayez.',
      );
    }
    if (roomRows.isEmpty) {
      throw const VoiceRoomException('Création du salon refusée.');
    }
    final room = VoiceRoom.fromRow(Map<String, dynamic>.from(roomRows.first));
    if (room == null) {
      throw const VoiceRoomException('Création du salon refusée.');
    }
    try {
      await _client.from('voice_room_members').insert([
        {'room_id': room.id, 'user_id': uid, 'role': 'host'},
        for (final id in friends)
          {'room_id': room.id, 'user_id': id, 'role': 'member'},
      ]).timeout(const Duration(seconds: 15));
    } on PostgrestException catch (e) {
      logError('voice-room-create-members', e);
      try {
        await _client.from('voice_rooms').delete().eq('id', room.id);
      } catch (_) {}
      throw VoiceRoomException(
        'Création du salon impossible (${e.code ?? 'serveur'}). '
        'Vérifiez la connexion puis réessayez.',
      );
    } catch (e) {
      logError('voice-room-create-members', e);
      try {
        await _client.from('voice_rooms').delete().eq('id', room.id);
      } catch (_) {}
      throw const VoiceRoomException(
        'Création du salon impossible. Vérifiez la connexion puis réessayez.',
      );
    }
    // Salon an deja kreye: yon echèk re-lekti pa dwe rapòte
    // kreyasyon an kòm echwe (retry ta kreye doublon).
    try {
      final summaries = await myRooms();
      return summaries.firstWhere(
        (s) => s.room.id == room.id,
        orElse: () => VoiceRoomSummary(room: room, members: const []),
      );
    } catch (e) {
      logError('voice-room-create-reread', e);
      return VoiceRoomSummary(room: room, members: const []);
    }
  }

  /// Salon aktif kote mwen manm, ak manm yo + pwofil yo.
  Future<List<VoiceRoomSummary>> myRooms() async {
    final uid = _requireMe();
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
    final memberRows = await _client
        .from('voice_room_members')
        .select('room_id, user_id, role, left_at')
        .inFilter('room_id', [for (final r in rooms) r.id]).timeout(
            const Duration(seconds: 15));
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
            ),
          );
    }
    return [
      for (final room in rooms)
        VoiceRoomSummary(room: room, members: byRoom[room.id] ?? const []),
    ];
  }

  /// Realtime: nenpòt chanjman salon/manm rele [onChange]
  /// (paj la re-chaje lis la). Retounen channel la pou unsubscribe.
  RealtimeChannel watchRooms(void Function() onChange) {
    final channel = _client.channel('voice-rooms-${myId ?? 'anon'}');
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
      // Prezans sou sèvè a (kat aktif la wè m anndan).
      unawaited(_markPresence(roomId, uid, inside: true));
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
        session.value = const VoiceRoomSession();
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

  /// Soti nan salon an (salon an rete aktif pou lòt manm yo).
  Future<void> leave() async {
    final roomId = session.value.roomId;
    final uid = myId;
    final room = _room;
    final listener = _listener;
    _room = null;
    _listener = null;
    session.value = const VoiceRoomSession();
    await _disposeRoom(room, listener);
    if (roomId != null && uid != null) {
      await _markPresence(roomId, uid, inside: false);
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
  }) async {
    try {
      await _client
          .from('voice_room_members')
          .update({
            'left_at': inside ? null : DateTime.now().toUtc().toIso8601String(),
            if (inside) 'joined_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('room_id', roomId)
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      // Prezans lan se afichaj sèlman; LiveKit se verite odyo a.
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
