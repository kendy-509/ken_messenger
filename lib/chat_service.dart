import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'auth_service.dart';
import 'config.dart';
import 'contact_display.dart';
import 'offline_cache.dart';
import 'push_service.dart';

/// Diskisyon Ken Messenger: tout sou sèvè Supabase la, an tan reyèl.
/// 0 demo. Sèlman 2 patisipan yo ka li mesaj yo (RLS).
/// Tik yo onèt: ti revèy an atant (san net sèlman), ✓ voye,
/// ✓✓ resevwa/online, ✓✓ ble li. Kach pèsistan an se yon kopi
/// pou lekti san net; sèvè a rete sous verite a.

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
    this.statusId,
    this.statusKind,
    this.statusText,
    this.statusMediaUrl,
    this.statusOwnerId,
    required this.deliveredAt,
    required this.readAt,
    required this.createdAt,
    this.reactions = const [],
    this.pending = false,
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

  /// Repons statut: id statut yo te komante a + aperçu li sou sèvè a
  /// (jan WhatsApp), pou chan statut la parèt nan chat la epi klikab.
  final String? statusId;
  final String? statusKind;
  final String? statusText;
  final String? statusMediaUrl;
  final String? statusOwnerId;
  final DateTime? deliveredAt;

  bool get isStatusReply => statusId != null && statusId!.isNotEmpty;
  final DateTime? readAt;
  final DateTime createdAt;

  /// An atant: mesaj la poko rive sou sèvè a (san net). Ti revèy
  /// nan plas tik yo; li pati otomatikman lè net la tounen.
  final bool pending;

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
      statusId: statusId,
      statusKind: statusKind,
      statusText: statusText,
      statusMediaUrl: statusMediaUrl,
      statusOwnerId: statusOwnerId,
      deliveredAt: deliveredAt,
      readAt: readAt,
      createdAt: createdAt,
      reactions: value,
      pending: pending,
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
      statusId: row['status_id']?.toString(),
      statusKind: row['status_kind']?.toString(),
      statusText: row['status_text']?.toString(),
      statusMediaUrl: row['status_media_url']?.toString(),
      statusOwnerId: row['status_owner_id']?.toString(),
      deliveredAt: parse(row['delivered_at']),
      readAt: parse(row['read_at']),
      createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
      pending: row['_pending'] == true,
      reactions: [
        for (final r in (row['_reactions'] as List? ?? const []))
          if (r is List && r.length == 2)
            (userId: r[0].toString(), emoji: r[1].toString()),
      ],
    );
  }

  /// Liy pou kach pèsistan an (menm fòm ak liy sèvè a).
  Map<String, dynamic> toRow() => {
        'id': id,
        'conversation_id': conversationId,
        'sender_id': senderId,
        'kind': kind,
        'body': body,
        'media_url': mediaUrl,
        'media_start_ms': mediaStartMs,
        'duration_ms': durationMs,
        'reply_to': replyToId,
        'status_id': statusId,
        'status_kind': statusKind,
        'status_text': statusText,
        'status_media_url': statusMediaUrl,
        'status_owner_id': statusOwnerId,
        'delivered_at': deliveredAt?.toUtc().toIso8601String(),
        'read_at': readAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        if (pending) '_pending': true,
        '_reactions': [
          for (final r in reactions) [r.userId, r.emoji],
        ],
      };
}

/// Eta tik yon mesaj mwen voye. Pa janm manti:
/// - sent: mesaj la sou sèvè a, lòt moun lan pa online / poko resevwa l (✓)
/// - delivered: li online oswa telefòn li resevwa l, poko li l (✓✓)
/// - read: li li l (✓✓ ble)
enum TickState { pending, sent, delivered, read }

TickState tickState(ChatMessage message, {required bool otherOnline}) {
  if (message.pending) return TickState.pending;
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
    this.otherIsAdmin = false,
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

  /// Lòt moun lan se admin vre sou sèvè a (badj + tit Admin).
  final bool otherIsAdmin;

  ConversationSummary withLastMessage(ChatMessage message) {
    return ConversationSummary(
      conversationId: conversationId,
      otherId: otherId,
      otherName: otherName,
      otherPhone: otherPhone,
      otherPhotoUrl: otherPhotoUrl,
      lastMessage: message,
      unreadCount: unreadCount,
      lastMessageAt: message.createdAt,
      archived: archived,
      pinned: pinned,
      deleted: false,
      otherIsAdmin: otherIsAdmin,
    );
  }

  Map<String, dynamic> toJson() => {
        'conversation_id': conversationId,
        'other_id': otherId,
        'other_name': otherName,
        'other_phone': otherPhone,
        'other_photo_url': otherPhotoUrl,
        'last_message': lastMessage?.toRow(),
        'unread_count': unreadCount,
        'last_message_at': lastMessageAt.toUtc().toIso8601String(),
        'archived': archived,
        'pinned': pinned,
        'deleted': deleted,
        'other_is_admin': otherIsAdmin,
      };

  factory ConversationSummary.fromJson(Map<String, dynamic> json) {
    final last = json['last_message'];
    return ConversationSummary(
      conversationId: json['conversation_id'].toString(),
      otherId: json['other_id'].toString(),
      otherName: json['other_name']?.toString() ?? '',
      otherPhone: json['other_phone']?.toString() ?? '',
      otherPhotoUrl: json['other_photo_url']?.toString(),
      lastMessage: last is Map
          ? ChatMessage.fromRow(Map<String, dynamic>.from(last))
          : null,
      unreadCount: (json['unread_count'] as num?)?.toInt() ?? 0,
      lastMessageAt:
          DateTime.parse(json['last_message_at'].toString()).toLocal(),
      archived: json['archived'] == true,
      pinned: json['pinned'] == true,
      deleted: json['deleted'] == true,
      otherIsAdmin: json['other_is_admin'] == true,
    );
  }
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
  Set<String> adminIds = const {},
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
      otherIsAdmin: adminIds.contains(otherId),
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
    _pendingMessages.clear();
    _persistedLoadedFor = null;
    _persistedLoading = null;
  }

  // --------------------------------------------------------------------------
  // Kach pèsistan + mesaj an atant (san net).
  // --------------------------------------------------------------------------

  /// Mesaj tèks an atant yo (ti revèy), nan lòd yo te ekri a.
  /// Yo rete sou telefòn lan jous yo rive sou sèvè a vre.
  final List<ChatMessage> _pendingMessages = [];
  String? _persistedLoadedFor;
  Future<void>? _persistedLoading;
  Timer? _persistDebounce;
  Timer? _pendingRetryTimer;
  bool _flushingPending = false;

  List<ChatMessage> pendingFor(String conversationId) => _pendingMessages
      .where((m) => m.conversationId == conversationId)
      .toList();

  /// Chaje kach pèsistan kont lan yon sèl fwa pa sesyon: lis
  /// konvèsasyon yo, mesaj yo ak mesaj an atant yo parèt touswit,
  /// menm san net apre relouvri app la. Sèvè a ranplase yo apre.
  Future<void> _ensurePersistedLoaded(String uid) {
    if (_persistedLoadedFor == uid) return Future.value();
    return _persistedLoading ??= () async {
      try {
        final data = await OfflineCache.instance.load(uid);
        if (data == null || _cacheOwnerId != uid) return;
        final summaries = data['summaries'];
        if (summaries is List && _cachedSummaries == null) {
          _cachedSummaries = [
            for (final s in summaries)
              if (s is Map)
                ConversationSummary.fromJson(Map<String, dynamic>.from(s)),
          ];
          for (final s in _cachedSummaries!) {
            _cachedConvIdByOther[s.otherId] = s.conversationId;
          }
        }
        final messages = data['messages'];
        if (messages is Map) {
          for (final entry in messages.entries) {
            final convId = entry.key.toString();
            if (_cachedMessagesByConv.containsKey(convId)) continue;
            final rows = entry.value;
            if (rows is! List) continue;
            _cachedMessagesByConv[convId] = [
              for (final r in rows)
                if (r is Map) ChatMessage.fromRow(Map<String, dynamic>.from(r)),
            ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));
          }
        }
        final convByOther = data['conv_by_other'];
        if (convByOther is Map) {
          for (final entry in convByOther.entries) {
            _cachedConvIdByOther.putIfAbsent(
                entry.key.toString(), () => entry.value.toString());
          }
        }
        final wallpapers = data['wallpapers'];
        if (wallpapers is Map) {
          for (final e in wallpapers.entries) {
            _cachedWallpaperByConv.putIfAbsent(
                e.key.toString(), () => e.value.toString());
          }
        }
        final locks = data['locks'];
        if (locks is Map) {
          for (final e in locks.entries) {
            _cachedLockByConv.putIfAbsent(
                e.key.toString(), () => e.value == true);
          }
        }
        final blocked = data['blocked'];
        if (blocked is Map) {
          for (final e in blocked.entries) {
            _cachedBlockedByOther.putIfAbsent(
                e.key.toString(), () => e.value == true);
          }
        }
        final pending = data['pending'];
        if (pending is List && _pendingMessages.isEmpty) {
          _pendingMessages.addAll([
            for (final r in pending)
              if (r is Map) ChatMessage.fromRow(Map<String, dynamic>.from(r)),
          ]);
        }
      } catch (_) {
        // Kach koronpi: app la kontinye ak sèvè a sèlman.
      } finally {
        if (_cacheOwnerId == uid) _persistedLoadedFor = uid;
        _persistedLoading = null;
      }
    }();
  }

  /// Sove kach la sou telefòn lan (debounce, atomik).
  void _persistSoon() {
    final uid = _cacheOwnerId;
    if (uid == null) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(milliseconds: 400), () {
      if (_cacheOwnerId != uid) return;
      unawaited(OfflineCache.instance.save(uid, {
        'owner': uid,
        'summaries': [
          for (final s in _cachedSummaries ?? const <ConversationSummary>[])
            s.toJson(),
        ],
        'messages': {
          for (final entry in _cachedMessagesByConv.entries)
            entry.key: [
              for (final m in entry.value)
                if (!m.pending) m.toRow(),
            ],
        },
        'pending': [for (final m in _pendingMessages) m.toRow()],
        'conv_by_other': Map<String, String>.from(_cachedConvIdByOther),
        'wallpapers': Map<String, String>.from(_cachedWallpaperByConv),
        'locks': Map<String, bool>.from(_cachedLockByConv),
        'blocked': Map<String, bool>.from(_cachedBlockedByOther),
      }));
    });
  }

  /// Pre-chaje kach pèsistan an depi demaraj app la: Akèy la ak
  /// diskisyon yo parèt enstantane, san spinner ni flash.
  /// Senkronizasyon sèvè a fèt an background apre.
  Future<void> preloadCache() async {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
  }

  /// Dekoneksyon: efase kach kont lan nèt (memwa + fichye telefòn lan),
  /// mesaj an atant yo tou. Pwochen kont lan pa wè anyen nan ansyen an.
  Future<void> clearAccountCache() async {
    final uid = _cacheOwnerId ?? myId;
    _persistDebounce?.cancel();
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    _ensureCacheOwner(null);
    if (uid != null) await OfflineCache.instance.clear(uid);
  }

  /// UUID v4 pou id mesaj la: menm id a depi an atant jous sou
  /// sèvè a, konsa yon re-esè apre repons pèdi pa janm kreye doublon
  /// (konfli kle primè = mesaj la deja la, nou pran liy sèvè a).
  String _newMessageId() {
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

  Map<String, dynamic> _textRow(ChatMessage message) => {
        'id': message.id,
        'conversation_id': message.conversationId,
        'sender_id': message.senderId,
        'kind': 'text',
        'body': message.body,
        'reply_to': message.replyToId,
        if (message.statusId != null) 'status_id': message.statusId,
        if (message.statusKind != null) 'status_kind': message.statusKind,
        if (message.statusText != null) 'status_text': message.statusText,
        if (message.statusMediaUrl != null)
          'status_media_url': message.statusMediaUrl,
        if (message.statusOwnerId != null)
          'status_owner_id': message.statusOwnerId,
      };

  /// Voye yon mesaj an atant sou sèvè a. Retounen liy sèvè a, oswa
  /// null si rezo a poko tounen (li rete an atant, ti revèy la rete).
  Future<Map<String, dynamic>?> _trySendPending(ChatMessage message) async {
    try {
      final inserted = await _client
          .from('messages')
          .insert(_textRow(message))
          .select()
          .single()
          .timeout(const Duration(seconds: 20));
      return Map<String, dynamic>.from(inserted);
    } catch (error) {
      final raw = error.toString().toLowerCase();
      final duplicate = raw.contains('23505') ||
          raw.contains('duplicate key') ||
          raw.contains('already exists');
      if (duplicate) {
        // Mesaj la te deja rive sou sèvè a (repons lan te pèdi):
        // pran liy sèvè a, pa gen doublon.
        try {
          final rows = await _client
              .from('messages')
              .select()
              .eq('id', message.id)
              .limit(1);
          if (rows.isNotEmpty) {
            return Map<String, dynamic>.from(rows.first);
          }
        } catch (_) {}
        return null;
      }
      if (isNetworkError(error)) return null;
      rethrow;
    }
  }

  /// File a: voye mesaj an atant yo nan lòd, otomatikman, depi
  /// net la tounen. Chak siksè retire ti revèy la epi mete tik yo.
  Future<void> flushPending() async {
    final uid = myId;
    if (uid == null || _flushingPending || _pendingMessages.isEmpty) return;
    _flushingPending = true;
    try {
      for (final message in List<ChatMessage>.from(_pendingMessages)) {
        if (message.senderId != uid) continue;
        Map<String, dynamic>? row;
        try {
          row = await _trySendPending(message);
        } catch (_) {
          // Refi sèvè a (blokaj...): retire l nan file a pou l pa
          // bloke lòt yo; bul an atant la disparèt.
          _pendingMessages.removeWhere((m) => m.id == message.id);
          _removePendingFromCache(message);
          _persistSoon();
          _notifySummaryWatchers();
          continue;
        }
        if (row == null) break; // Toujou san net: n ap re-eseye.
        _pendingMessages.removeWhere((m) => m.id == message.id);
        _persistSoon();
        _deliverLocalMessageRow(message.conversationId, row);
      }
    } finally {
      _flushingPending = false;
      _schedulePendingRetry();
    }
  }

  void _schedulePendingRetry() {
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    if (_pendingMessages.isEmpty) return;
    _pendingRetryTimer = Timer(const Duration(seconds: 15), () {
      unawaited(flushPending());
    });
  }

  void _removePendingFromCache(ChatMessage message) {
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] =
          cached.where((m) => m.id != message.id).toList();
    }
    // Reyaji diskisyon an si l louvri: menm chemen ak yon mesaj sèvè.
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb
          in List<void Function(Map<String, dynamic>)>.from(receivers)) {
        cb({'id': message.id, '_pending_removed': true});
      }
    }
  }

  /// Mete yon mesaj an atant nan kach la + diskisyon louvri a +
  /// lis Akèy la, epi sove l sou telefòn lan touswit.
  void _queuePending(ChatMessage message) {
    _pendingMessages.add(message);
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null && !cached.any((m) => m.id == message.id)) {
      _cachedMessagesByConv[message.conversationId] = [...cached, message]
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    }
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb
          in List<void Function(Map<String, dynamic>)>.from(receivers)) {
        cb(message.toRow());
      }
    }
    _persistSoon();
    _notifySummaryWatchers();
    _schedulePendingRetry();
  }

  /// Rezime yo ak mesaj an atant yo anlè si se yo ki pi resan yo.
  List<ConversationSummary> _withPendingSummaries(
      List<ConversationSummary> summaries) {
    if (_pendingMessages.isEmpty) return summaries;
    final result = summaries.map((s) {
      final pending = pendingFor(s.conversationId);
      if (pending.isEmpty) return s;
      final newest = pending.last;
      if (s.lastMessage != null &&
          !newest.createdAt.isAfter(s.lastMessage!.createdAt)) {
        return s;
      }
      return s.withLastMessage(newest);
    }).toList()
      ..sort((a, b) {
        if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
        return b.lastMessageAt.compareTo(a.lastMessageAt);
      });
    return result;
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

  void _deliverLocalMessageRow(
      String conversationId, Map<String, dynamic> row) {
    final receivers = _localMessageReceivers[conversationId];
    if (receivers != null) {
      for (final cb
          in List<void Function(Map<String, dynamic>)>.from(receivers)) {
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
    // Push FCM bay lòt moun lan si app li fèmen/background.
    final messageId = row['id']?.toString() ?? '';
    if (messageId.isNotEmpty && row['sender_id']?.toString() == myId) {
      PushService.notifyMessage(messageId);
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
    _ensureCacheOwner(uid);
    if (uid == null) return;
    // Kach pèsistan an + file mesaj an atant yo depi demaraj la.
    unawaited(_ensurePersistedLoaded(uid).then((_) => flushPending()));
    if (_presenceChannel != null) return;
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
    unawaited(flushPending());
  }

  void stopGlobal() {
    final channel = _presenceChannel;
    _presenceChannel = null;
    _onlineIds = const {};
    // Dekoneksyon: kach kont lan efase nèt sou telefòn lan.
    unawaited(clearAccountCache());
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
    _persistSoon();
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
              .eq('kind', 'direct')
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
          _persistSoon();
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
          adminIds: await AdminService.instance.loadAdminIds(),
        );

        for (final s in summaries) {
          _cachedConvIdByOther[s.otherId] = s.conversationId;
        }
        _cachedSummaries = summaries;
        _persistSoon();
        if (!closed) controller.add(_withPendingSummaries(summaries));
      } catch (error) {
        // San net: kach pèsistan an rete afiche, san erè.
        if (!closed && _cachedSummaries == null) {
          await _ensurePersistedLoaded(uid);
          if (!closed && _cachedSummaries != null) {
            controller.add(_withPendingSummaries(_cachedSummaries!));
          } else if (!closed) {
            controller.addError(error);
          }
        }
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
      debounce = Timer(const Duration(milliseconds: 250), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<List<ConversationSummary>>(
      onListen: () {
        if (_cachedSummaries != null) {
          controller.add(_withPendingSummaries(_cachedSummaries!));
        } else {
          // Relouvri san net: kach pèsistan an parèt touswit.
          unawaited(_ensurePersistedLoaded(uid).then((_) {
            if (!closed && _cachedSummaries != null) {
              controller.add(_withPendingSummaries(_cachedSummaries!));
            }
            unawaited(flushPending());
          }));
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

  /// Diskisyon paralèl admin lan (chan anvlòp la): mesaj moun ekri
  /// admin lan rive isit la, apa de diskisyon nòmal yo. Admin sèlman
  /// wè lis la (RLS patisipan); non moun lan klikab nan panel la.
  Stream<List<ConversationSummary>> supportSummariesStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    late StreamController<List<ConversationSummary>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;

    Future<void> refresh() async {
      try {
        final convs = await _client
            .from('conversations')
            .select()
            .eq('kind', 'support')
            .or('user_low.eq.$uid,user_high.eq.$uid')
            .order('last_message_at', ascending: false);
        final conversations =
            convs.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (conversations.isEmpty) {
          if (!closed) controller.add(const []);
          return;
        }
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
              .select('id, display_name, phone, photo_url')
              .inFilter('id', otherIds),
          _client
              .from('contacts')
              .select('contact_name, contact_phone')
              .eq('owner_id', uid),
        ]);
        if (closed) return;
        final messageRows =
            details[0].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final profileRows =
            details[1].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final contactRows =
            details[2].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final summaries = buildSummaries(
          conversationRows: conversations,
          messageRows: messageRows,
          deletedForMeIds: const {},
          profilesById: {
            for (final p in profileRows) p['id'].toString(): p,
          },
          myId: uid,
          contactNamesByPhone: indexContactNamesByPhone(contactRows),
          adminIds: await AdminService.instance.loadAdminIds(),
        );
        if (!closed) controller.add(summaries);
      } catch (_) {
        if (!closed) controller.add(const []);
      }
    }

    void schedule() {
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 250), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<List<ConversationSummary>>(
      onListen: () {
        unawaited(refresh());
        channel = _client
            .channel(
                'ken-support-list-$uid-${DateTime.now().microsecondsSinceEpoch}')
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
      final merged = <String, ChatMessage>{
        for (final m in byId.values) m.id: m,
      };
      // Mesaj an atant yo rete nan bul la ak ti revèy la jous
      // sèvè a konfime yo (menm id a, pa gen doublon).
      for (final m in pendingFor(conversationId)) {
        merged.putIfAbsent(m.id, () => m);
      }
      final list = merged.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      _cachedMessagesByConv[conversationId] = list;
      _persistSoon();
      controller.add(list);
    }

    void mergeMessageRow(Map<String, dynamic> row) {
      try {
        if (row['_pending_removed'] == true) {
          byId.remove(row['id']?.toString());
          emitCurrent();
          return;
        }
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
          ..addAll(
              deletionRows.map((r) => (r as Map)['message_id'].toString()));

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
          await _ensurePersistedLoaded(uid);
          if (!closed && _cachedMessagesByConv[conversationId] != null) {
            emitCurrent();
          } else if (!closed) {
            controller.addError(error);
          }
        }
      }
    }

    void scheduleRefresh() {
      if (closed) return;
      debounce?.cancel();
      debounce = Timer(const Duration(milliseconds: 250), () {
        if (!closed) unawaited(refresh());
      });
    }

    controller = StreamController<List<ChatMessage>>(
      onListen: () {
        final cached = _cachedMessagesByConv[conversationId];
        if (cached != null) {
          for (final m in cached) {
            if (!m.pending) byId[m.id] = m;
          }
          controller.add(cached);
        } else {
          // Relouvri san net: mesaj kach pèsistan yo parèt touswit.
          unawaited(_ensurePersistedLoaded(uid).then((_) {
            if (closed) return;
            final persisted = _cachedMessagesByConv[conversationId];
            if (persisted != null && byId.isEmpty) {
              for (final m in persisted) {
                if (!m.pending) byId[m.id] = m;
              }
              emitCurrent();
            }
            unawaited(flushPending());
          }));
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
            final data = _asStringMap(raw['payload']) ?? _asStringMap(raw);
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
    String? statusId,
    String? statusKind,
    String? statusText,
    String? statusMediaUrl,
    String? statusOwnerId,
  }) async {
    final uid = myId;
    if (uid == null) throw const AuthException('Non connecté.');
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final message = ChatMessage(
      id: _newMessageId(),
      conversationId: conversationId,
      senderId: uid,
      kind: 'text',
      body: body.trim(),
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: replyToId,
      statusId: statusId,
      statusKind: statusKind,
      statusText: statusText,
      statusMediaUrl: statusMediaUrl,
      statusOwnerId: statusOwnerId,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
    );
    // Bon siyal: mesaj la ale sou sèvè a touswit, tik yo parèt
    // dirèkteman, ti revèy la pa janm parèt. San net sèlman li
    // antre an atant ak ti revèy la epi li pati otomatikman apre.
    final row = await _trySendPending(message);
    if (row != null) {
      _deliverLocalMessageRow(conversationId, row);
      unawaited(flushPending());
      return;
    }
    _queuePending(message);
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
    if (message.pending) {
      _pendingMessages.removeWhere((m) => m.id == message.id);
      _removePendingFromCache(message);
      _persistSoon();
      _notifySummaryWatchers();
      return;
    }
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
    _persistSoon();
    _notifySummaryWatchers();
  }

  /// Efase pou tout moun: liy la ale nèt sou sèvè a, fichye medya a tou.
  /// Sèlman moun ki voye l la ka fè sa (RLS la veye sa tou).
  Future<void> deleteForEveryone(ChatMessage message) async {
    if (message.pending) {
      _pendingMessages.removeWhere((m) => m.id == message.id);
      _removePendingFromCache(message);
      _persistSoon();
      _notifySummaryWatchers();
      return;
    }
    await _client.from('messages').delete().eq('id', message.id);
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] =
          cached.where((m) => m.id != message.id).toList();
    }
    _persistSoon();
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
      _persistSoon();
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
    _persistSoon();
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
    _persistSoon();
    await _setChatFlag(conversationId, {
      'deleted_at': DateTime.now().toUtc().toIso8601String(),
      'archived': false,
      'pinned': false,
    });
  }

  /// Èske moun lan deja di « Ne pas enregistrer » pou diskisyon sa a?
  /// Eta a sou sèvè a (chat_settings), pa lokal: li swiv kont lan.
  Future<bool> contactBannerDismissed(String conversationId) async {
    final uid = myId;
    if (uid == null) return false;
    try {
      final rows = await _client
          .from('chat_settings')
          .select('contact_banner_dismissed')
          .eq('user_id', uid)
          .eq('conversation_id', conversationId)
          .limit(1);
      if (rows.isEmpty) return false;
      return rows.first['contact_banner_dismissed'] == true;
    } catch (_) {
      return false;
    }
  }

  /// « Ne pas enregistrer »: kache ti chan an pou diskisyon sa a, sou sèvè a.
  Future<void> dismissContactBanner(String conversationId) =>
      _setChatFlag(conversationId, {'contact_banner_dismissed': true});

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
      _persistSoon();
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
    _persistSoon();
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
    _persistSoon();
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
      _persistSoon();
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
    _persistSoon();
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
      if (removed) {
        _cachedLockByConv[conversationId] = false;
        _persistSoon();
      }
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
