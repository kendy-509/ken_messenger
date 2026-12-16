import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Diskisyon Ken Messenger: tout sou sèvè Supabase la, an tan reyèl.
/// 0 local, 0 demo. Sèlman 2 patisipan yo ka li mesaj yo (RLS).
/// Tik yo onèt: ✓ voye, ✓✓ resevwa/online, ✓✓ ble li.

/// Yon mesaj nan yon diskisyon.
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.kind,
    required this.body,
    required this.mediaUrl,
    required this.mediaStartMs,
    required this.durationMs,
    required this.replyToId,
    required this.deliveredAt,
    required this.readAt,
    required this.createdAt,
    this.reactions = const [],
  });

  final String id;
  final String conversationId;
  final String senderId;

  /// 'text' | 'photo' | 'video' | 'voice'
  final String kind;
  final String body;
  final String? mediaUrl;

  /// Kote pati 15 segond videyo a kòmanse (trim).
  final int mediaStartMs;
  final int durationMs;
  final String? replyToId;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final DateTime createdAt;

  /// Reyaksyon yo: (userId, emoji).
  final List<({String userId, String emoji})> reactions;

  bool isMine(String myId) => senderId == myId;

  ChatMessage withReactions(List<({String userId, String emoji})> value) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      kind: kind,
      body: body,
      mediaUrl: mediaUrl,
      mediaStartMs: mediaStartMs,
      durationMs: durationMs,
      replyToId: replyToId,
      deliveredAt: deliveredAt,
      readAt: readAt,
      createdAt: createdAt,
      reactions: value,
    );
  }

  factory ChatMessage.fromRow(Map<String, dynamic> row) {
    DateTime? parse(Object? value) =>
        value == null ? null : DateTime.parse(value as String).toLocal();
    return ChatMessage(
      id: row['id'] as String,
      conversationId: row['conversation_id'] as String,
      senderId: row['sender_id'] as String,
      kind: (row['kind'] as String?) ?? 'text',
      body: (row['body'] as String?) ?? '',
      mediaUrl: row['media_url'] as String?,
      mediaStartMs: (row['media_start_ms'] as num?)?.toInt() ?? 0,
      durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
      replyToId: row['reply_to'] as String?,
      deliveredAt: parse(row['delivered_at']),
      readAt: parse(row['read_at']),
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
    );
  }
}

/// Eta tik yon mesaj mwen voye. Pa janm manti:
/// - sent: mesaj la sou sèvè a, lòt moun lan pa online / poko resevwa l (✓)
/// - delivered: li online oswa telefòn li resevwa l, poko li l (✓✓)
/// - read: li li l (✓✓ ble)
enum TickState { sent, delivered, read }

TickState tickState(ChatMessage message, {required bool otherOnline}) {
  if (message.readAt != null) return TickState.read;
  if (message.deliveredAt != null || otherOnline) {
    return TickState.delivered;
  }
  return TickState.sent;
}

/// Yon diskisyon nan lis Akèy la: lòt moun lan, dènye mesaj la,
/// kantite mesaj poko li yo.
class ConversationSummary {
  const ConversationSummary({
    required this.conversationId,
    required this.otherId,
    required this.otherName,
    required this.otherPhone,
    required this.otherPhotoUrl,
    required this.lastMessage,
    required this.unreadCount,
    required this.lastMessageAt,
    this.archived = false,
    this.pinned = false,
    this.deleted = false,
  });

  final String conversationId;
  final String otherId;
  final String otherName;
  final String otherPhone;
  final String? otherPhotoUrl;
  final ChatMessage? lastMessage;
  final int unreadCount;
  final DateTime lastMessageAt;

  /// Paramèt pa mwen sou sèvè a (chat_settings): achive, epingle,
  /// efase pou mwen (kache jous yon nouvo mesaj rive).
  final bool archived;
  final bool pinned;
  final bool deleted;
}

/// Konstwi rezime diskisyon yo apati liy sèvè yo, retire mesaj mwen
/// efase pou mwen yo, epi klase pi resan an premye.
List<ConversationSummary> buildSummaries({
  required List<Map<String, dynamic>> conversationRows,
  required List<Map<String, dynamic>> messageRows,
  required Set<String> deletedForMeIds,
  required Map<String, Map<String, dynamic>> profilesById,
  required String myId,
  Map<String, Map<String, dynamic>> settingsByConversation = const {},
}) {
  final byConversation = <String, List<ChatMessage>>{};
  for (final row in messageRows) {
    final message = ChatMessage.fromRow(row);
    if (deletedForMeIds.contains(message.id)) continue;
    byConversation.putIfAbsent(message.conversationId, () => []).add(message);
  }
  final summaries = <ConversationSummary>[];
  for (final row in conversationRows) {
    final id = row['id'] as String;
    final low = row['user_low'] as String;
    final high = row['user_high'] as String;
    final otherId = low == myId ? high : low;
    final profile = profilesById[otherId];
    final messages = (byConversation[id] ?? <ChatMessage>[])
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final unread =
        messages.where((m) => m.senderId != myId && m.readAt == null).length;
    final settings = settingsByConversation[id];
    final deletedAtRaw = settings?['deleted_at'] as String?;
    final deletedAt =
        deletedAtRaw == null ? null : DateTime.parse(deletedAtRaw).toLocal();
    final lastAt = messages.isEmpty
        ? DateTime.parse(row['last_message_at'] as String).toLocal()
        : messages.last.createdAt;
    summaries.add(ConversationSummary(
      conversationId: id,
      otherId: otherId,
      otherName: (profile?['display_name'] as String?) ?? '',
      otherPhone: (profile?['phone'] as String?) ?? '',
      otherPhotoUrl: profile?['photo_url'] as String?,
      lastMessage: messages.isEmpty ? null : messages.last,
      unreadCount: unread,
      lastMessageAt: lastAt,
      archived: settings?['archived'] == true,
      pinned: settings?['pinned'] == true,
      // Efase pou mwen: kache l, men yon nouvo mesaj apre efasman an
      // fè l reparèt anlè jan gwo APK yo fè l.
      deleted: deletedAt != null && !lastAt.isAfter(deletedAt),
    ));
  }
  // Epingle yo anlè, apre pi resan an premye: dènye mesaj la monte
  // diskisyon an anlè otomatikman.
  summaries.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return b.lastMessageAt.compareTo(a.lastMessageAt);
  });
  return summaries;
}

class ChatService {
  ChatService._();
  static final ChatService instance = ChatService._();

  SupabaseClient get _client => Supabase.instance.client;

  String? get myId {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  // --------------------------------------------------------------------------
  // Prezans: ki moun ki online kounya (an tan reyèl, vre).
  // --------------------------------------------------------------------------
  RealtimeChannel? _presenceChannel;
  final _onlineController = StreamController<Set<String>>.broadcast();
  Set<String> _onlineIds = const {};

  Set<String> get onlineIds => _onlineIds;
  Stream<Set<String>> get onlineStream async* {
    yield _onlineIds;
    yield* _onlineController.stream;
  }

  bool isOnline(String userId) => _onlineIds.contains(userId);

  /// Kòmanse prezans lan + make mesaj k ap antre yo delivered
  /// (✓✓ onèt: telefòn lan resevwa yo vre).
  void startGlobal() {
    final uid = myId;
    if (uid == null || _presenceChannel != null) return;
    final channel = _client.channel(
      'ken-presence',
      opts: RealtimeChannelConfig(key: uid),
    );
    _presenceChannel = channel;
    channel.onPresenceSync((_) {
      final ids = <String>{};
      for (final state in channel.presenceState()) {
        for (final presence in state.presences) {
          final id = presence.payload['user_id'] as String?;
          if (id != null) ids.add(id);
        }
      }
      _onlineIds = ids;
      if (!_onlineController.isClosed) _onlineController.add(ids);
    });
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'messages',
      callback: (payload) {
        final row = payload.newRecord;
        final sender = row['sender_id'] as String?;
        final conv = row['conversation_id'] as String?;
        if (sender != null && sender != uid && conv != null) {
          markDelivered(conv);
        }
      },
    );
    channel.subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await channel.track({'user_id': uid});
      }
    });
  }

  void stopGlobal() {
    final channel = _presenceChannel;
    _presenceChannel = null;
    _onlineIds = const {};
    if (channel != null) _client.removeChannel(channel);
  }

  // --------------------------------------------------------------------------
  // Diskisyon yo
  // --------------------------------------------------------------------------

  /// Kreye oswa jwenn diskisyon an ak moun sa a (yon sèl, toujou menm lan).
  Future<String> conversationWith(String otherId) async {
    final result = await _client.rpc(
      'get_or_create_conversation',
      params: {'other_id': otherId},
    );
    return result as String;
  }

  /// Lis diskisyon Akèy la an tan reyèl: dènye mesaj, badj non-li,
  /// pi resan an premye.
  Stream<List<ConversationSummary>> summariesStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    late StreamController<List<ConversationSummary>> controller;
    RealtimeChannel? channel;
    var closed = false;

    Future<void> refresh() async {
      try {
        final convRows = await _client
            .from('conversations')
            .select()
            .or('user_low.eq.$uid,user_high.eq.$uid')
            .order('last_message_at', ascending: false);
        final conversations = convRows.map(Map<String, dynamic>.from).toList();
        if (conversations.isEmpty) {
          if (!closed) controller.add(const []);
          return;
        }
        final convIds = conversations.map((c) => c['id'] as String).toList();
        final otherIds = conversations
            .map((c) => (c['user_low'] as String) == uid
                ? c['user_high'] as String
                : c['user_low'] as String)
            .toSet()
            .toList();
        final messageRows = await _client
            .from('messages')
            .select()
            .inFilter('conversation_id', convIds)
            .order('created_at', ascending: false)
            .limit(400);
        final deletionRows = await _client
            .from('message_deletions')
            .select('message_id')
            .eq('user_id', uid);
        final settingRows = await _client
            .from('chat_settings')
            .select('conversation_id, archived, pinned, deleted_at')
            .eq('user_id', uid);
        final profileRows = await _client
            .from('profiles')
            .select('id, display_name, phone, photo_url')
            .inFilter('id', otherIds);
        if (closed) return;
        controller.add(buildSummaries(
          conversationRows: conversations,
          messageRows: messageRows.map(Map<String, dynamic>.from).toList(),
          deletedForMeIds:
              deletionRows.map((r) => r['message_id'] as String).toSet(),
          profilesById: {
            for (final p in profileRows)
              p['id'] as String: Map<String, dynamic>.from(p),
          },
          myId: uid,
          settingsByConversation: {
            for (final s in settingRows)
              s['conversation_id'] as String: Map<String, dynamic>.from(s),
          },
        ));
      } catch (error) {
        if (!closed) controller.addError(error);
      }
    }

    controller = StreamController<List<ConversationSummary>>(
      onListen: () {
        refresh();
        channel = _client.channel('ken-summaries-$uid');
        for (final table in const [
          'conversations',
          'messages',
          'message_deletions',
          'chat_settings',
        ]) {
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => refresh(),
          );
        }
        channel!.subscribe();
      },
      onCancel: () {
        closed = true;
        final ch = channel;
        if (ch != null) _client.removeChannel(ch);
      },
    );
    return controller.stream;
  }

  /// Mesaj yon diskisyon an tan reyèl, ak reyaksyon yo,
  /// san mesaj mwen efase pou mwen yo.
  Stream<List<ChatMessage>> messagesStream(String conversationId) {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    late StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;
    var closed = false;

    Future<void> refresh() async {
      try {
        final messageRows = await _client
            .from('messages')
            .select()
            .eq('conversation_id', conversationId)
            .order('created_at')
            .limit(500);
        final reactionRows = await _client
            .from('message_reactions')
            .select()
            .eq('conversation_id', conversationId);
        final deletionRows = await _client
            .from('message_deletions')
            .select('message_id')
            .eq('conversation_id', conversationId)
            .eq('user_id', uid);
        if (closed) return;
        final deleted =
            deletionRows.map((r) => r['message_id'] as String).toSet();
        final reactionsByMessage =
            <String, List<({String userId, String emoji})>>{};
        for (final row in reactionRows) {
          reactionsByMessage
              .putIfAbsent(row['message_id'] as String, () => [])
              .add((
            userId: row['user_id'] as String,
            emoji: row['emoji'] as String,
          ));
        }
        final messages = messageRows
            .map((row) => ChatMessage.fromRow(Map<String, dynamic>.from(row)))
            .where((m) => !deleted.contains(m.id))
            .map((m) => m.withReactions(reactionsByMessage[m.id] ?? const []))
            .toList();
        controller.add(messages);
      } catch (error) {
        if (!closed) controller.addError(error);
      }
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        refresh();
        channel = _client.channel('ken-messages-$conversationId');
        for (final table in const [
          'messages',
          'message_reactions',
          'message_deletions',
        ]) {
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (_) => refresh(),
          );
        }
        channel!.subscribe();
      },
      onCancel: () {
        closed = true;
        final ch = channel;
        if (ch != null) _client.removeChannel(ch);
      },
    );
    return controller.stream;
  }

  // --------------------------------------------------------------------------
  // Voye mesaj
  // --------------------------------------------------------------------------
  Future<void> sendText(
    String conversationId,
    String body, {
    String? replyToId,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': 'text',
      'body': body.trim(),
      'reply_to': replyToId,
    });
  }

  Future<String> _uploadMedia(
    List<int> bytes,
    String extension,
    String contentType,
  ) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final path = '$uid/$stamp.$extension';
    await _client.storage.from('chat-media').uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: FileOptions(contentType: contentType),
        );
    return _client.storage.from('chat-media').getPublicUrl(path);
  }

  Future<void> sendPhoto(
    String conversationId, {
    required List<int> bytes,
    required String extension,
    required String caption,
    String? replyToId,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    final url = await _uploadMedia(bytes, extension, 'image/jpeg');
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': 'photo',
      'body': caption.trim(),
      'media_url': url,
      'reply_to': replyToId,
    });
  }

  Future<void> sendVideo(
    String conversationId, {
    required List<int> bytes,
    required String extension,
    required String caption,
    required int startMs,
    String? replyToId,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    final url = await _uploadMedia(bytes, extension, 'video/mp4');
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': 'video',
      'body': caption.trim(),
      'media_url': url,
      'media_start_ms': startMs,
      'duration_ms': 15000,
      'reply_to': replyToId,
    });
  }

  Future<void> sendVoice(
    String conversationId, {
    required List<int> bytes,
    required int durationMs,
    String? replyToId,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    final url = await _uploadMedia(bytes, 'm4a', 'audio/mp4');
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': 'voice',
      'media_url': url,
      'duration_ms': durationMs,
      'reply_to': replyToId,
    });
  }

  // --------------------------------------------------------------------------
  // Tik, reyaksyon, efase
  // --------------------------------------------------------------------------
  Future<void> markDelivered(String conversationId) async {
    try {
      await _client.rpc(
        'mark_messages_delivered',
        params: {'conv': conversationId},
      );
    } catch (_) {
      // Tik la pa bloke mesaj yo.
    }
  }

  Future<void> markRead(String conversationId) async {
    try {
      await _client.rpc(
        'mark_messages_read',
        params: {'conv': conversationId},
      );
    } catch (_) {
      // Tik la pa bloke mesaj yo.
    }
  }

  /// Reyaji ak yon emoji; menm emoji a ankò retire reyaksyon an.
  Future<void> toggleReaction(ChatMessage message, String emoji) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    final mine = message.reactions.where((r) => r.userId == uid).toList();
    if (mine.isNotEmpty && mine.first.emoji == emoji) {
      await _client
          .from('message_reactions')
          .delete()
          .eq('message_id', message.id)
          .eq('user_id', uid);
      return;
    }
    await _client.from('message_reactions').upsert(
      {
        'message_id': message.id,
        'conversation_id': message.conversationId,
        'user_id': uid,
        'emoji': emoji,
      },
      onConflict: 'message_id,user_id',
    );
  }

  /// Efase pou mwen sèlman: lòt moun lan kontinye wè l.
  Future<void> deleteForMe(ChatMessage message) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('message_deletions').upsert(
      {
        'message_id': message.id,
        'conversation_id': message.conversationId,
        'user_id': uid,
      },
      onConflict: 'message_id,user_id',
    );
  }

  /// Efase pou tout moun: liy la ale nèt sou sèvè a, fichye medya a tou.
  /// Sèlman moun ki voye l la ka fè sa (RLS la veye sa tou).
  Future<void> deleteForEveryone(ChatMessage message) async {
    await _client.from('messages').delete().eq('id', message.id);
    final url = message.mediaUrl;
    if (url != null && url.contains('/chat-media/')) {
      try {
        final path = url.split('/chat-media/').last.split('?').first;
        await _client.storage.from('chat-media').remove([path]);
      } catch (_) {
        // Fichye a pa bloke efasman an.
      }
    }
  }

  // --------------------------------------------------------------------------
  // Paramèt: fond d'écran, blokaj, verrouillage
  // --------------------------------------------------------------------------

  /// Fond d'écran mwen chwazi pou diskisyon sa a (sou sèvè a).
  Future<String> wallpaper(String conversationId) async {
    final uid = myId;
    if (uid == null) return 'default';
    try {
      final rows = await _client
          .from('chat_settings')
          .select('wallpaper')
          .eq('user_id', uid)
          .eq('conversation_id', conversationId)
          .limit(1);
      if (rows.isEmpty) return 'default';
      return (rows.first['wallpaper'] as String?) ?? 'default';
    } catch (_) {
      return 'default';
    }
  }

  Future<void> setWallpaper(String conversationId, String value) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('chat_settings').upsert(
      {
        'user_id': uid,
        'conversation_id': conversationId,
        'wallpaper': value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,conversation_id',
    );
  }

  Future<void> _setChatFlag(
    String conversationId,
    Map<String, dynamic> values,
  ) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('chat_settings').upsert(
      {
        'user_id': uid,
        'conversation_id': conversationId,
        ...values,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,conversation_id',
    );
  }

  /// Achive / dezachive diskisyon an pou mwen (sou sèvè a).
  Future<void> setArchived(String conversationId, bool archived) =>
      _setChatFlag(conversationId, {'archived': archived});

  /// Epingle / dezepingle diskisyon an pou mwen (sou sèvè a).
  Future<void> setPinned(String conversationId, bool pinned) =>
      _setChatFlag(conversationId, {'pinned': pinned});

  /// Efase diskisyon an pou mwen sèlman: li disparèt nan lis mwen,
  /// lòt moun lan kenbe pa l la. Yon nouvo mesaj fè l reparèt.
  Future<void> deleteConversationForMe(String conversationId) =>
      _setChatFlag(conversationId, {
        'deleted_at': DateTime.now().toUtc().toIso8601String(),
        'archived': false,
        'pinned': false,
      });

  /// Monte yon foto fond d'écran sou sèvè a, retounen URL li.
  Future<String> uploadWallpaperPhoto(List<int> bytes, String extension) {
    return _uploadMedia(bytes, extension, 'image/jpeg');
  }

  /// Èske mwen bloke moun sa a?
  Future<bool> isBlockedByMe(String otherId) async {
    final uid = myId;
    if (uid == null) return false;
    try {
      final rows = await _client
          .from('chat_blocks')
          .select('blocked_id')
          .eq('blocker_id', uid)
          .eq('blocked_id', otherId)
          .limit(1);
      return rows.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<void> block(String otherId) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('chat_blocks').upsert(
      {'blocker_id': uid, 'blocked_id': otherId},
      onConflict: 'blocker_id,blocked_id',
    );
  }

  Future<void> unblock(String otherId) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client
        .from('chat_blocks')
        .delete()
        .eq('blocker_id', uid)
        .eq('blocked_id', otherId);
  }

  /// Verrouillage: modpas + mo kle, hash sou sèvè a sèlman.
  Future<bool> hasLock(String conversationId) async {
    try {
      final result = await _client.rpc(
        'has_chat_lock',
        params: {'conv': conversationId},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }

  Future<void> setLock(
    String conversationId, {
    required String password,
    required String keyword,
  }) async {
    await _client.rpc(
      'set_chat_lock',
      params: {
        'conv': conversationId,
        'new_password': password,
        'new_keyword': keyword,
      },
    );
  }

  /// Verifye modpas la OSWA mo kle a sou sèvè a.
  Future<bool> verifyLock(String conversationId, String secret) async {
    try {
      final result = await _client.rpc(
        'verify_chat_lock',
        params: {'conv': conversationId, 'secret': secret},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> removeLock(String conversationId, String secret) async {
    try {
      final result = await _client.rpc(
        'remove_chat_lock',
        params: {'conv': conversationId, 'secret': secret},
      );
      return result == true;
    } catch (_) {
      return false;
    }
  }
}

/// « Écrit... » / vokal an tan reyèl nan yon diskisyon (prezans).
class ChatPresence {
  ChatPresence(this.conversationId);

  final String conversationId;
  RealtimeChannel? _channel;
  final _controller =
      StreamController<({bool typing, bool recording})>.broadcast();
  bool _typing = false;
  bool _recording = false;

  Stream<({bool typing, bool recording})> get stream async* {
    yield (typing: false, recording: false);
    yield* _controller.stream;
  }

  void start(String myId) {
    if (_channel != null) return;
    final channel = Supabase.instance.client.channel(
      'ken-chat-$conversationId',
      opts: RealtimeChannelConfig(key: myId),
    );
    _channel = channel;
    channel.onPresenceSync((_) {
      var typing = false;
      var recording = false;
      for (final state in channel.presenceState()) {
        for (final presence in state.presences) {
          if (presence.payload['user_id'] == myId) continue;
          if (presence.payload['typing'] == true) typing = true;
          if (presence.payload['recording'] == true) recording = true;
        }
      }
      if (!_controller.isClosed) {
        _controller.add((typing: typing, recording: recording));
      }
    });
    channel.subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        await _track(myId);
      }
    });
  }

  Future<void> _track(String myId) async {
    final channel = _channel;
    if (channel == null) return;
    try {
      await channel.track({
        'user_id': myId,
        'typing': _typing,
        'recording': _recording,
      });
    } catch (_) {
      // Prezans la pa bloke diskisyon an.
    }
  }

  void setTyping(String myId, bool value) {
    if (_typing == value) return;
    _typing = value;
    _track(myId);
  }

  void setRecording(String myId, bool value) {
    if (_recording == value) return;
    _recording = value;
    _track(myId);
  }

  void dispose() {
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    _controller.close();
  }
}
