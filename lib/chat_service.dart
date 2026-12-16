import 'dart:async';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'config.dart';
import 'contact_display.dart';

/// Diskisyon Ken Messenger: tout sou sèvè Supabase la, an tan reyèl.
/// 0 local, 0 demo. Sèlman 2 patisipan yo ka li mesaj yo (RLS).
/// Tik yo onèt: ✓ voye, ✓✓ resevwa/online, ✓✓ ble li.

Map<String, dynamic>? _asStringMap(dynamic raw) {
  if (raw is Map<String, dynamic>) return raw;
  if (raw is Map) {
    return raw.map((k, v) => MapEntry(k.toString(), v));
  }
  return null;
}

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
        value == null ? null : DateTime.parse(value.toString()).toLocal();
    return ChatMessage(
      id: row['id'].toString(),
      conversationId: row['conversation_id'].toString(),
      senderId: row['sender_id'].toString(),
      kind: (row['kind']?.toString()) ?? 'text',
      body: (row['body']?.toString()) ?? '',
      mediaUrl: row['media_url']?.toString(),
      mediaStartMs: (row['media_start_ms'] as num?)?.toInt() ?? 0,
      durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
      replyToId: row['reply_to']?.toString(),
      deliveredAt: parse(row['delivered_at']),
      readAt: parse(row['read_at']),
      createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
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
  Map<String, String>? contactNamesByPhone,
}) {
  final byConversation = <String, List<ChatMessage>>{};
  for (final row in messageRows) {
    final message = ChatMessage.fromRow(row);
    if (deletedForMeIds.contains(message.id)) continue;
    byConversation.putIfAbsent(message.conversationId, () => []).add(message);
  }
  final summaries = <ConversationSummary>[];
  for (final row in conversationRows) {
    final id = row['id'].toString();
    final low = row['user_low'].toString();
    final high = row['user_high'].toString();
    final otherId = low == myId ? high : low;
    final profile = profilesById[otherId];
    final messages = (byConversation[id] ?? <ChatMessage>[])
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final unread =
        messages.where((m) => m.senderId != myId && m.readAt == null).length;
    final settings = settingsByConversation[id];
    final deletedAtRaw = settings?['deleted_at']?.toString();
    final deletedAt =
        deletedAtRaw == null ? null : DateTime.parse(deletedAtRaw).toLocal();
    final lastAt = messages.isEmpty
        ? DateTime.parse(row['last_message_at'].toString()).toLocal()
        : messages.last.createdAt;
    final otherPhone = (profile?['phone']?.toString()) ?? '';
    final resolvedOtherName = contactNamesByPhone != null
        ? resolveContactDisplayName(
            savedContactName: contactNamesByPhone[otherPhone] ??
                contactNamesByPhone[KmConfig.normalizePhone(otherPhone)],
            phone: otherPhone,
          )
        : (profile?['display_name']?.toString()) ?? '';
    summaries.add(ConversationSummary(
      conversationId: id,
      otherId: otherId,
      otherName: resolvedOtherName,
      otherPhone: otherPhone,
      otherPhotoUrl: profile?['photo_url']?.toString(),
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
  // Kach sesyon an memwa (pa itilizatè, toujou ranplase pa done sèvè reyèl).
  // --------------------------------------------------------------------------
  String? _cacheOwnerId;
  List<ConversationSummary>? _cachedSummaries;
  final Map<String, String> _cachedConvIdByOther = {};
  final Map<String, List<ChatMessage>> _cachedMessagesByConv = {};
  final Map<String, String> _cachedWallpaperByConv = {};
  final Map<String, bool> _cachedLockByConv = {};
  final Map<String, bool> _cachedBlockedByOther = {};

  final Map<String, RealtimeChannel> _chatBroadcastChannels = {};
  final Map<String, Set<void Function(Map<String, dynamic>)>>
      _localMessageReceivers = {};
  final Set<void Function()> _summaryRefreshCallbacks = {};

  void _ensureCacheOwner(String? uid) {
    if (_cacheOwnerId == uid) return;
    _cacheOwnerId = uid;
    _cachedSummaries = null;
    _cachedConvIdByOther.clear();
    _cachedMessagesByConv.clear();
    _cachedWallpaperByConv.clear();
    _cachedLockByConv.clear();
    _cachedBlockedByOther.clear();
  }

  String? cachedConversationId(String otherId) {
    final uid = myId;
    _ensureCacheOwner(uid);
    if (uid == null) return null;
    return _cachedConvIdByOther[otherId];
  }

  List<ChatMessage>? cachedMessages(String conversationId) {
    final uid = myId;
    _ensureCacheOwner(uid);
    if (uid == null) return null;
    return _cachedMessagesByConv[conversationId];
  }

  String? cachedWallpaper(String conversationId) {
    _ensureCacheOwner(myId);
    return _cachedWallpaperByConv[conversationId];
  }

  bool? cachedHasLock(String conversationId) {
    _ensureCacheOwner(myId);
    return _cachedLockByConv[conversationId];
  }

  bool? cachedBlocked(String otherId) {
    _ensureCacheOwner(myId);
    return _cachedBlockedByOther[otherId];
  }

  void _notifySummaryWatchers() {
    for (final cb in List<void Function()>.from(_summaryRefreshCallbacks)) {
      cb();
    }
  }

  void _deliverLocalMessageRow(String conversationId, Map<String, dynamic> row) {
    final receivers = _localMessageReceivers[conversationId];
    if (receivers != null) {
      for (final cb in List<void Function(Map<String, dynamic>)>.from(receivers)) {
        cb(row);
      }
    }
    final ch = _chatBroadcastChannels[conversationId];
    if (ch != null) {
      unawaited(() async {
        try {
          await ch.sendBroadcastMessage(event: 'chat-msg', payload: row);
        } catch (_) {}
      }());
    }
    _notifySummaryWatchers();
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
    _ensureCacheOwner(uid);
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
          final id = presence.payload['user_id']?.toString();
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
        final row = _asStringMap(payload.newRecord);
        if (row == null) return;
        final sender = row['sender_id']?.toString();
        final conv = row['conversation_id']?.toString();
        if (sender != null && sender != uid && conv != null) {
          unawaited(markDelivered(conv));
        }
      },
    );
    channel.subscribe((status, _) async {
      if (status == RealtimeSubscribeStatus.subscribed) {
        try {
          await channel.track({'user_id': uid});
        } catch (_) {}
      }
    });
  }

  Future<void> onAppResumed() async {
    final uid = myId;
    if (uid == null) return;
    final ch = _presenceChannel;
    if (ch == null) {
      startGlobal();
    } else {
      try {
        await ch.track({'user_id': uid});
      } catch (_) {}
    }
    _notifySummaryWatchers();
  }

  void stopGlobal() {
    final channel = _presenceChannel;
    _presenceChannel = null;
    _onlineIds = const {};
    _ensureCacheOwner(null);
    if (!_onlineController.isClosed) _onlineController.add(const {});
    if (channel != null) unawaited(_client.removeChannel(channel));
  }

  // --------------------------------------------------------------------------
  // Diskisyon yo
  // --------------------------------------------------------------------------

  /// Kreye oswa jwenn diskisyon an ak moun sa a (yon sèl, toujou menm lan).
  Future<String> conversationWith(String otherId) async {
    final uid = myId;
    _ensureCacheOwner(uid);
    final cached = _cachedConvIdByOther[otherId];
    if (cached != null) return cached;
    final result = await _client.rpc(
      'get_or_create_conversation',
      params: {'other_id': otherId},
    );
    final convId = result.toString();
    _cachedConvIdByOther[otherId] = convId;
    return convId;
  }

  /// Lis diskisyon Akèy la an tan reyèl: dènye mesaj, badj non-li,
  /// pi resan an premye.
  Stream<List<ConversationSummary>> summariesStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    late StreamController<List<ConversationSummary>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;
    var refreshing = false;
    var refreshAgain = false;

    Future<void> refresh() async {
      if (closed) return;
      if (refreshing) {
        refreshAgain = true;
        return;
      }
      refreshing = true;
      try {
        final initial = await Future.wait<List<dynamic>>([
          _client
              .from('conversations')
              .select()
              .or('user_low.eq.$uid,user_high.eq.$uid')
              .order('last_message_at', ascending: false),
          _client
              .from('message_deletions')
              .select('message_id')
              .eq('user_id', uid),
          _client
              .from('chat_settings')
              .select('conversation_id, archived, pinned, deleted_at')
              .eq('user_id', uid),
          _client
              .from('contacts')
              .select('contact_name, contact_phone')
              .eq('owner_id', uid),
        ]);
        if (closed) return;

        final conversations =
            initial[0].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (conversations.isEmpty) {
          _cachedSummaries = const [];
          if (!closed) controller.add(const []);
          return;
        }
        final deletionRows =
            initial[1].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final settingRows =
            initial[2].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final contactRows =
            initial[3].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final namesByPhone = indexContactNamesByPhone(contactRows);

        final convIds = conversations.map((c) => c['id'].toString()).toList();
        final otherIds = conversations
            .map((c) => c['user_low'].toString() == uid
                ? c['user_high'].toString()
                : c['user_low'].toString())
            .toSet()
            .toList();

        final details = await Future.wait<List<dynamic>>([
          _client
              .from('messages')
              .select()
              .inFilter('conversation_id', convIds)
              .order('created_at', ascending: false)
              .limit(400),
          _client
              .from('profiles')
              .select('id, phone, photo_url')
              .inFilter('id', otherIds),
        ]);
        if (closed) return;

        final messageRows =
            details[0].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final profileRows =
            details[1].map((e) => Map<String, dynamic>.from(e as Map)).toList();

        final summaries = buildSummaries(
          conversationRows: conversations,
          messageRows: messageRows,
          deletedForMeIds:
              deletionRows.map((r) => r['message_id'].toString()).toSet(),
          profilesById: {
            for (final p in profileRows) p['id'].toString(): p,
          },
          myId: uid,
          settingsByConversation: {
            for (final s in settingRows) s['conversation_id'].toString(): s,
          },
          contactNamesByPhone: namesByPhone,
        );

        for (final s in summaries) {
          _cachedConvIdByOther[s.otherId] = s.conversationId;
        }
        _cachedSummaries = summaries;
        if (!closed) controller.add(summaries);
      } catch (error) {
        if (!closed && _cachedSummaries == null) controller.addError(error);
      } finally {
        refreshing = false;
        if (refreshAgain && !closed) {
          refreshAgain = false;
          unawaited(refresh());
        }
      }
    }

    void scheduleRefresh() {
      if (closed) return;
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 90), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<List<ConversationSummary>>(
      onListen: () {
        if (_cachedSummaries != null) {
          controller.add(_cachedSummaries!);
        }
        _summaryRefreshCallbacks.add(scheduleRefresh);
        AuthService.instance.contactNamesNotifier.addListener(scheduleRefresh);
        unawaited(refresh());
        channel = _client.channel(
          'ken-summaries-$uid-${DateTime.now().microsecondsSinceEpoch}',
        );
        for (final table in const [
          'conversations',
          'messages',
          'message_deletions',
          'chat_settings',
          'contacts',
        ]) {
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: table,
            callback: (_) => scheduleRefresh(),
          );
        }
        channel!.subscribe();
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        _summaryRefreshCallbacks.remove(scheduleRefresh);
        AuthService.instance.contactNamesNotifier
            .removeListener(scheduleRefresh);
        final ch = channel;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  /// Mesaj yon diskisyon an tan reyèl, ak reyaksyon yo,
  /// san mesaj mwen efase pou mwen yo.
  /// Mizajou incrémental san rafrechi tout lis la lè yon mesaj/tik/reyaksyon chanje.
  Stream<List<ChatMessage>> messagesStream(String conversationId) {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    late StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;

    final byId = <String, ChatMessage>{};
    final deletedIds = <String>{};

    void emitCurrent() {
      if (closed) return;
      final list = byId.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      _cachedMessagesByConv[conversationId] = list;
      controller.add(list);
    }

    void mergeMessageRow(Map<String, dynamic> row) {
      try {
        final parsed = ChatMessage.fromRow(row);
        if (deletedIds.contains(parsed.id)) return;
        final existing = byId[parsed.id];
        byId[parsed.id] = existing == null
            ? parsed
            : parsed.withReactions(existing.reactions);
        emitCurrent();
      } catch (_) {}
    }

    Future<void> refresh() async {
      try {
        final res = await Future.wait<List<dynamic>>([
          _client
              .from('messages')
              .select()
              .eq('conversation_id', conversationId)
              .order('created_at', ascending: false)
              .limit(500),
          _client
              .from('message_reactions')
              .select()
              .eq('conversation_id', conversationId),
          _client
              .from('message_deletions')
              .select('message_id')
              .eq('conversation_id', conversationId)
              .eq('user_id', uid),
        ]);
        if (closed) return;

        final messageRows = res[0];
        final reactionRows = res[1];
        final deletionRows = res[2];

        deletedIds
          ..clear()
          ..addAll(deletionRows.map((r) => (r as Map)['message_id'].toString()));

        final reactionsByMessage =
            <String, List<({String userId, String emoji})>>{};
        for (final raw in reactionRows) {
          final row = raw as Map;
          reactionsByMessage
              .putIfAbsent(row['message_id'].toString(), () => [])
              .add((
            userId: row['user_id'].toString(),
            emoji: row['emoji'].toString(),
          ));
        }

        final nextById = <String, ChatMessage>{};
        for (final raw in messageRows.reversed) {
          final row = Map<String, dynamic>.from(raw as Map);
          final msg = ChatMessage.fromRow(row);
          if (deletedIds.contains(msg.id)) continue;
          nextById[msg.id] =
              msg.withReactions(reactionsByMessage[msg.id] ?? const []);
        }
        byId
          ..clear()
          ..addAll(nextById);
        emitCurrent();
      } catch (error) {
        if (!closed && _cachedMessagesByConv[conversationId] == null) {
          controller.addError(error);
        }
      }
    }

    void scheduleRefresh() {
      if (closed) return;
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 100), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        final cached = _cachedMessagesByConv[conversationId];
        if (cached != null) {
          for (final m in cached) {
            byId[m.id] = m;
          }
          controller.add(cached);
        }
        _localMessageReceivers
            .putIfAbsent(conversationId, () => {})
            .add(mergeMessageRow);

        unawaited(refresh());

        channel = _client.channel('ken-messages-$conversationId');
        _chatBroadcastChannels[conversationId] = channel!;

        channel!.onBroadcast(
          event: 'chat-msg',
          callback: (raw) {
            if (closed) return;
            final data =
                _asStringMap(raw['payload']) ?? _asStringMap(raw);
            if (data != null) mergeMessageRow(data);
          },
        );

        channel!.onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            final row = _asStringMap(payload.newRecord);
            if (row != null) mergeMessageRow(row);
          },
        );

        channel!.onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            final row = _asStringMap(payload.newRecord);
            if (row != null) mergeMessageRow(row);
          },
        );

        channel!.onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'messages',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            final oldId = payload.oldRecord['id']?.toString();
            if (oldId != null && byId.remove(oldId) != null) {
              emitCurrent();
            } else {
              scheduleRefresh();
            }
          },
        );

        channel!.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_reactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.insert ||
                payload.eventType == PostgresChangeEvent.update) {
              final row = _asStringMap(payload.newRecord);
              final msgId = row?['message_id']?.toString();
              final userId = row?['user_id']?.toString();
              final emoji = row?['emoji']?.toString();
              final msg = msgId == null ? null : byId[msgId];
              if (msg != null && userId != null && emoji != null) {
                final updated = msg.reactions
                    .where((r) => r.userId != userId)
                    .toList()
                  ..add((userId: userId, emoji: emoji));
                byId[msgId!] = msg.withReactions(updated);
                emitCurrent();
                return;
              }
            } else if (payload.eventType == PostgresChangeEvent.delete) {
              final old = _asStringMap(payload.oldRecord);
              final msgId = old?['message_id']?.toString();
              final userId = old?['user_id']?.toString();
              final msg = msgId == null ? null : byId[msgId];
              if (msg != null && userId != null) {
                final updated =
                    msg.reactions.where((r) => r.userId != userId).toList();
                byId[msgId!] = msg.withReactions(updated);
                emitCurrent();
                return;
              }
            }
            scheduleRefresh();
          },
        );

        channel!.onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'message_deletions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            if (payload.eventType == PostgresChangeEvent.insert) {
              final row = _asStringMap(payload.newRecord);
              final userId = row?['user_id']?.toString();
              final msgId = row?['message_id']?.toString();
              if (userId == uid && msgId != null) {
                deletedIds.add(msgId);
                byId.remove(msgId);
                emitCurrent();
                return;
              }
            }
            scheduleRefresh();
          },
        );

        channel!.subscribe();
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        _localMessageReceivers[conversationId]?.remove(mergeMessageRow);
        if (_localMessageReceivers[conversationId]?.isEmpty ?? false) {
          _localMessageReceivers.remove(conversationId);
        }
        final ch = channel;
        if (ch != null) {
          if (identical(_chatBroadcastChannels[conversationId], ch)) {
            _chatBroadcastChannels.remove(conversationId);
          }
          if (!_localMessageReceivers.containsKey(conversationId)) {
            unawaited(_client.removeChannel(ch));
          }
        }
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
    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'kind': 'text',
          'body': body.trim(),
          'reply_to': replyToId,
        })
        .select()
        .single();
    _deliverLocalMessageRow(
      conversationId,
      Map<String, dynamic>.from(inserted),
    );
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
    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'kind': 'photo',
          'body': caption.trim(),
          'media_url': url,
          'reply_to': replyToId,
        })
        .select()
        .single();
    _deliverLocalMessageRow(
      conversationId,
      Map<String, dynamic>.from(inserted),
    );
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
    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'kind': 'video',
          'body': caption.trim(),
          'media_url': url,
          'media_start_ms': startMs,
          'duration_ms': 15000,
          'reply_to': replyToId,
        })
        .select()
        .single();
    _deliverLocalMessageRow(
      conversationId,
      Map<String, dynamic>.from(inserted),
    );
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
    final inserted = await _client
        .from('messages')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'kind': 'voice',
          'media_url': url,
          'duration_ms': durationMs,
          'reply_to': replyToId,
        })
        .select()
        .single();
    _deliverLocalMessageRow(
      conversationId,
      Map<String, dynamic>.from(inserted),
    );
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
      _notifySummaryWatchers();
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
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] =
          cached.where((m) => m.id != message.id).toList();
    }
    _notifySummaryWatchers();
  }

  /// Efase pou tout moun: liy la ale nèt sou sèvè a, fichye medya a tou.
  /// Sèlman moun ki voye l la ka fè sa (RLS la veye sa tou).
  Future<void> deleteForEveryone(ChatMessage message) async {
    await _client.from('messages').delete().eq('id', message.id);
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] =
          cached.where((m) => m.id != message.id).toList();
    }
    _notifySummaryWatchers();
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
    _ensureCacheOwner(uid);
    try {
      final rows = await _client
          .from('chat_settings')
          .select('wallpaper')
          .eq('user_id', uid)
          .eq('conversation_id', conversationId)
          .limit(1);
      final value = rows.isEmpty
          ? 'default'
          : (rows.first['wallpaper']?.toString()) ?? 'default';
      _cachedWallpaperByConv[conversationId] = value;
      return value;
    } catch (_) {
      return _cachedWallpaperByConv[conversationId] ?? 'default';
    }
  }

  Future<void> setWallpaper(String conversationId, String value) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    _ensureCacheOwner(uid);
    await _client.from('chat_settings').upsert(
      {
        'user_id': uid,
        'conversation_id': conversationId,
        'wallpaper': value,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'user_id,conversation_id',
    );
    _cachedWallpaperByConv[conversationId] = value;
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
    _notifySummaryWatchers();
  }

  /// Achive / dezachive diskisyon an pou mwen (sou sèvè a).
  Future<void> setArchived(String conversationId, bool archived) =>
      _setChatFlag(conversationId, {'archived': archived});

  /// Epingle / dezepingle diskisyon an pou mwen (sou sèvè a).
  Future<void> setPinned(String conversationId, bool pinned) =>
      _setChatFlag(conversationId, {'pinned': pinned});

  /// Efase diskisyon an pou mwen sèlman: li disparèt nan lis mwen,
  /// lòt moun lan kenbe pa l la. Yon nouvo mesaj fè l reparèt.
  Future<void> deleteConversationForMe(String conversationId) async {
    _cachedMessagesByConv.remove(conversationId);
    await _setChatFlag(conversationId, {
      'deleted_at': DateTime.now().toUtc().toIso8601String(),
      'archived': false,
      'pinned': false,
    });
  }

  /// Monte yon foto fond d'écran sou sèvè a, retounen URL li.
  Future<String> uploadWallpaperPhoto(List<int> bytes, String extension) {
    return _uploadMedia(bytes, extension, 'image/jpeg');
  }

  /// Èske mwen bloke moun sa a?
  Future<bool> isBlockedByMe(String otherId) async {
    final uid = myId;
    if (uid == null) return false;
    _ensureCacheOwner(uid);
    try {
      final rows = await _client
          .from('chat_blocks')
          .select('blocked_id')
          .eq('blocker_id', uid)
          .eq('blocked_id', otherId)
          .limit(1);
      final blocked = rows.isNotEmpty;
      _cachedBlockedByOther[otherId] = blocked;
      return blocked;
    } catch (_) {
      return _cachedBlockedByOther[otherId] ?? false;
    }
  }

  Future<void> block(String otherId) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client.from('chat_blocks').upsert(
      {'blocker_id': uid, 'blocked_id': otherId},
      onConflict: 'blocker_id,blocked_id',
    );
    _cachedBlockedByOther[otherId] = true;
  }

  Future<void> unblock(String otherId) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    await _client
        .from('chat_blocks')
        .delete()
        .eq('blocker_id', uid)
        .eq('blocked_id', otherId);
    _cachedBlockedByOther[otherId] = false;
  }

  /// Verrouillage: modpas + mo kle, hash sou sèvè a sèlman.
  Future<bool> hasLock(String conversationId) async {
    _ensureCacheOwner(myId);
    try {
      final result = await _client.rpc(
        'has_chat_lock',
        params: {'conv': conversationId},
      );
      final locked = result == true;
      _cachedLockByConv[conversationId] = locked;
      return locked;
    } catch (_) {
      return _cachedLockByConv[conversationId] ?? false;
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
    _cachedLockByConv[conversationId] = true;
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
      final removed = result == true;
      if (removed) _cachedLockByConv[conversationId] = false;
      return removed;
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
    unawaited(_track(myId));
  }

  void setRecording(String myId, bool value) {
    if (_recording == value) return;
    _recording = value;
    unawaited(_track(myId));
  }

  void dispose() {
    _typing = false;
    _recording = false;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    unawaited(_controller.close());
  }
}
