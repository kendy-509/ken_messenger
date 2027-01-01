import 'dart:async';
import 'dart:convert';
import 'app_settings.dart';
import 'dart:io';
import 'dart:math';

import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'cached_image.dart';
import 'ken_log.dart';
import 'location_message.dart';
import 'auth_service.dart';
import 'config.dart';
import 'contact_display.dart';
import 'offline_cache.dart';
import 'offline_actions.dart';
import 'offline_media_cache.dart';
import 'push_service.dart';
import 'shared_stream.dart';
import 'video_compress_service.dart';
import 'r2_media_service.dart';
import 'vag4_service.dart';

/// Diskisyon Ken Messenger: tout sou sèvè Supabase la, an tan reyèl.
/// 0 demo. Sèlman 2 patisipan yo ka li mesaj yo (RLS).
/// Tik yo onèt: ti revèy an atant, ✓ voye sou sèvè a,
/// ✓✓ sèlman lè telefòn lòt la resevwa l vre (delivered_at sèvè),
/// ✓✓ ble li, ! wouj si sèvè a refize l. Kach pèsistan an se yon kopi
/// pou lekti san net; sèvè a rete sous verite a.

/// Pwen 2: mesaj sistèm kaptire ekran (pil santre, pa yon bul).
/// Li pa konte kòm non-li ni kòm aktivite streak.
const String screenshotMessageKind = 'screenshot';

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
    this.failed = false,
    this.deletedForEveryone = false,
    this.localMediaPath,
    this.mediaExtension,
    this.editedAt,
    this.viewOnce = false,
    this.viewOnceOpenedAt,
    this.forwarded = false,
    this.expiresAt,
    this.forwardSourceRef,
    this.forwardSourceId,
  });

  final String id;
  final String conversationId;
  final String senderId;

  /// 'text' | 'photo' | 'video' | 'voice' | 'contact' | 'document' |
  /// 'missed_call' | 'location' | 'live_location' (body JSON, gade
  /// location_message.dart; okenn medya, okenn upload) |
  /// 'capsule' | 'theme' | 'safe_checkin' | 'safe_alert' |
  /// 'screenshot' (mesaj sistèm, body vid)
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

  /// Sèvè a refize mesaj an atant la (blokaj, RLS...): bul la rete
  /// ak « pa voye », moun lan ka re-eseye oswa efase l. Tèks li pa
  /// janm efase an silans.
  final bool failed;

  /// Tras mesaj siprime pou tout moun: kontni an efase nèt sou
  /// sèvè a, sèlman eta a rete pou bul/aperçu « mesaj siprime » a.
  final bool deletedForEveryone;

  /// Medya an atant: fichye a sou telefòn lan jous upload la pase.
  final String? localMediaPath;
  final String? mediaExtension;

  /// Pwen 8 Kendy: lè mesaj la modifye (null = pa janm modifye).
  final DateTime? editedAt;

  /// Pwen 9: we-yon-sel-fwa (voice/foto/videyo). Apre lot moun lan
  /// louvri l, kontni an disparèt pou tout tan.
  final bool viewOnce;
  final DateTime? viewOnceOpenedAt;

  /// Pwen 5: mesaj transfere bay yon lot moun.
  final bool forwarded;

  /// Forward medya an atant (pwen 6): ref R2 ORIJINAL la, mare
  /// ak ansyen diskisyon an. Flush la telechaje l epi re-upload
  /// yon KOPI mare ak nouvo diskisyon an — nouvo moun lan pa
  /// janm resevwa 403 sou ref ansyen an. Sèlman nan kach
  /// pending la (_forward_source), pa janm sou sèvè a.
  final String? forwardSourceRef;
  final String? forwardSourceId;
  final DateTime? expiresAt;

  bool get isViewOnceOpened => viewOnce && viewOnceOpenedAt != null;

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
      failed: failed,
      deletedForEveryone: deletedForEveryone,
      localMediaPath: localMediaPath,
      mediaExtension: mediaExtension,
      editedAt: editedAt,
      viewOnce: viewOnce,
      viewOnceOpenedAt: viewOnceOpenedAt,
      forwarded: forwarded,
      expiresAt: expiresAt,
      forwardSourceRef: forwardSourceRef,
      forwardSourceId: forwardSourceId,
    );
  }

  /// Vèsyon tras la: okenn kontni, okenn medya, okenn reyaksyon.
  ChatMessage tombstone() {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      kind: 'text',
      body: '',
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: deliveredAt,
      readAt: readAt,
      createdAt: createdAt,
      deletedForEveryone: true,
    );
  }

  ChatMessage withState({bool? pending, bool? failed, String? mediaUrl}) {
    return ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      kind: kind,
      body: body,
      mediaUrl: mediaUrl ?? this.mediaUrl,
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
      reactions: reactions,
      pending: pending ?? this.pending,
      failed: failed ?? this.failed,
      deletedForEveryone: deletedForEveryone,
      localMediaPath: localMediaPath,
      mediaExtension: mediaExtension,
      editedAt: editedAt,
      viewOnce: viewOnce,
      viewOnceOpenedAt: viewOnceOpenedAt,
      forwarded: forwarded,
      expiresAt: expiresAt,
      forwardSourceRef: forwardSourceRef,
      forwardSourceId: forwardSourceId,
    );
  }

  factory ChatMessage.fromRow(Map<String, dynamic> row) {
    DateTime? parse(Object? value) =>
        value == null ? null : DateTime.parse(value.toString()).toLocal();
    final deletedEveryone = row['deleted_for_everyone_at'] != null ||
        row['_deleted_everyone'] == true;
    final rawKind = row['kind']?.toString() ?? 'text';
    final rawBody = row['body']?.toString() ?? '';
    // Kat kontak la pa janm paret kom teks JSON brit (Kendy):
    // si kind la pedi/ansyen epi body a se JSON kontak la,
    // nou rekonet li kom kat kontak la.
    final kind = !deletedEveryone &&
            rawKind == 'text' &&
            rawBody.startsWith('{') &&
            decodeContactCard(rawBody) != null
        ? 'contact'
        : rawKind;
    return ChatMessage(
      id: row['id'].toString(),
      conversationId: row['conversation_id'].toString(),
      senderId: row['sender_id'].toString(),
      kind: deletedEveryone ? 'text' : kind,
      body: deletedEveryone ? '' : rawBody,
      mediaUrl: deletedEveryone ? null : row['media_url']?.toString(),
      mediaStartMs: (row['media_start_ms'] as num?)?.toInt() ?? 0,
      durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
      replyToId: deletedEveryone ? null : row['reply_to']?.toString(),
      statusId: deletedEveryone ? null : row['status_id']?.toString(),
      statusKind: deletedEveryone ? null : row['status_kind']?.toString(),
      statusText: deletedEveryone ? null : row['status_text']?.toString(),
      statusMediaUrl:
          deletedEveryone ? null : row['status_media_url']?.toString(),
      statusOwnerId:
          deletedEveryone ? null : row['status_owner_id']?.toString(),
      deliveredAt: parse(row['delivered_at']),
      readAt: parse(row['read_at']),
      createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
      pending: row['_pending'] == true,
      failed: row['_failed'] == true,
      deletedForEveryone: deletedEveryone,
      localMediaPath: row['_local_path']?.toString(),
      mediaExtension: row['_media_ext']?.toString(),
      editedAt: deletedEveryone ? null : parse(row['edited_at']),
      viewOnce: !deletedEveryone && row['view_once'] == true,
      viewOnceOpenedAt:
          deletedEveryone ? null : parse(row['view_once_opened_at']),
      forwarded: !deletedEveryone && row['forwarded'] == true,
      forwardSourceRef: row['_forward_source']?.toString(),
      forwardSourceId: row['_forward_source_id']?.toString(),
      expiresAt: deletedEveryone ? null : parse(row['expires_at']),
      reactions: deletedEveryone
          ? const []
          : [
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
        'kind': deletedForEveryone ? 'text' : kind,
        'body': deletedForEveryone ? '' : body,
        'media_url': deletedForEveryone ? null : mediaUrl,
        'media_start_ms': deletedForEveryone ? 0 : mediaStartMs,
        'duration_ms': deletedForEveryone ? 0 : durationMs,
        'reply_to': deletedForEveryone ? null : replyToId,
        'status_id': deletedForEveryone ? null : statusId,
        'status_kind': deletedForEveryone ? null : statusKind,
        'status_text': deletedForEveryone ? null : statusText,
        'status_media_url': deletedForEveryone ? null : statusMediaUrl,
        'status_owner_id': deletedForEveryone ? null : statusOwnerId,
        if (deletedForEveryone) '_deleted_everyone': true,
        'delivered_at': deliveredAt?.toUtc().toIso8601String(),
        'read_at': readAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
        if (pending) '_pending': true,
        if (failed) '_failed': true,
        if (editedAt != null && !deletedForEveryone)
          'edited_at': editedAt!.toUtc().toIso8601String(),
        if (viewOnce && !deletedForEveryone) 'view_once': true,
        if (viewOnceOpenedAt != null && !deletedForEveryone)
          'view_once_opened_at': viewOnceOpenedAt!.toUtc().toIso8601String(),
        if (forwarded && !deletedForEveryone) 'forwarded': true,
        if (expiresAt != null && !deletedForEveryone)
          'expires_at': expiresAt!.toUtc().toIso8601String(),
        if (localMediaPath != null) '_local_path': localMediaPath,
        if (mediaExtension != null) '_media_ext': mediaExtension,
        if (forwardSourceRef != null) '_forward_source': forwardSourceRef,
        if (forwardSourceId != null) '_forward_source_id': forwardSourceId,
        '_reactions': deletedForEveryone
            ? const []
            : [
                for (final r in reactions) [r.userId, r.emoji],
              ],
      };
}

/// Eta tik yon mesaj mwen voye. Pa janm manti:
/// - pending: poko rive sou sèvè a (ti revèy)
/// - failed: sèvè a refize l (! wouj, re-eseye posib)
/// - sent: mesaj la sou sèvè a, telefòn lòt la poko resevwa l (✓)
/// - delivered: telefòn lòt la resevwa l vre, delivered_at sèvè (✓✓)
/// - read: li li l (✓✓ ble)
/// Prezans « online » la PA janm bay ✓✓: se pa prèv resepsyon.

/// Pwen 14: pakè efasman « Effacer toute la discussion » yo.
/// 100 id pa pakè: URL verifikasyon an (inFilter) rete lwen
/// limit 414 la, epi chak pakè verifye apa — ansyen verifikasyon
/// an te konte TOUT liy efase diskisyon an san range: PostgREST
/// plafone repons lan a 1000 liy, kidonk yon diskisyon ki gen
/// plis pase 1000 mesaj te toujou echwe « deleteRefused » apre
/// yon pati te deja efase (se sa ki te fè bouton an parèt mò).
List<List<String>> kenClearChunks(List<String> ids, {int size = 100}) => [
      for (var i = 0; i < ids.length; i += size)
        ids.skip(i).take(size).toList(),
    ];

/// Yon pakè pase sèlman si sèvè a kenbe CHAK id pakè a.
bool kenClearChunkVerified(List<String> chunk, Iterable<String> keptIds) {
  final kept = keptIds.toSet();
  return chunk.every(kept.contains);
}

/// Pwen 2: id mesaj ki te la AVAN moman efasman an selman.
/// Mesaj ki rive apre cutoff la (nouvo mesaj pandan/apre
/// efasman an) pa janm efase, yo paret nomal.
List<String> kenClearIdsBefore(
        Iterable<({String id, DateTime? createdAt})> rows,
        DateTime cutoff) =>
    [
      for (final r in rows)
        if (r.createdAt == null || !r.createdAt!.isAfter(cutoff)) r.id,
    ];

/// Mesaj ki rete vizib apre efasman pou mwen yo (kach, refresh
/// ki te kòmanse anvan efasman an, aperçu): okenn resirèksyon.
List<ChatMessage> kenWithoutDeletedForMe(
        Iterable<ChatMessage> messages, Set<String> deletedIds) =>
    [
      for (final m in messages)
        if (!deletedIds.contains(m.id)) m,
    ];


/// Pwen 5+11 Aura: fizyone rezilta SELECT aura a nan rezime yo.
/// Kle absan (RLS/pwofil efase) = kenbe ansyen valè a; kle la
/// ak null = Aura retire vre, bag la disparèt (clearOtherAuraId).
List<ConversationSummary> kenMergeAura(
        List<ConversationSummary> summaries,
        Map<String, String?> auraById) =>
    [
      for (final s in summaries)
        auraById.containsKey(s.otherId)
            ? s.copyWith(
                otherAuraId: auraById[s.otherId],
                clearOtherAuraId: auraById[s.otherId] == null,
              )
            : s,
    ];

/// RPC ken_summaries la retounen other_aura_id deja? Si wi,
/// zewo SELECT anplis (menm si valè yo null lejitimman).
bool kenRpcHasAuraColumn(List<Map<String, dynamic>> rows) =>
    rows.isEmpty || rows.first.containsKey('other_aura_id');


/// Pwen 6: kind ki ka transfere vre. Kat Moments yo
/// (scratch/letter/promise/checklist/capsule/theme/safe_*/
/// screenshot) pa nan meni Forward la: yo mare ak diskisyon
/// orijinal la, transfè a te bay erè brit apre chwa kontak la.
bool kenForwardableKind(String kind) => const {
      'text',
      'contact',
      'location',
      'live_location',
      'photo',
      'video',
      'voice',
      'document',
    }.contains(kind);

enum TickState { pending, failed, sent, delivered, read }

TickState tickState(ChatMessage message, {bool otherOnline = false}) {
  if (message.failed) return TickState.failed;
  if (message.pending) return TickState.pending;
  if (message.readAt != null) return TickState.read;
  if (message.deliveredAt != null) return TickState.delivered;
  return TickState.sent;
}

/// Lòd mesaj yo: mesaj sèvè yo pa dat sèvè a; mesaj an atant /
/// pa voye yo toujou apre yo (yo pi resan pa definisyon), konsa
/// revèy telefòn lan pa fè bul la sote plas.
int compareChatMessages(ChatMessage a, ChatMessage b) {
  final aPending = a.pending || a.failed;
  final bPending = b.pending || b.failed;
  if (aPending != bPending) return aPending ? 1 : -1;
  final byDate = a.createdAt.compareTo(b.createdAt);
  return byDate != 0 ? byDate : a.id.compareTo(b.id);
}

/// Èske valè a se yon UUID valab? (RPC ki retounen null pa dwe
/// janm vin chèn « null » nan kach la.)
bool isUuid(String? value) {
  if (value == null) return false;
  return RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  ).hasMatch(value.trim());
}

/// Pwen 7: limit dokiman an, 10 Mo.
const int maxDocumentBytes = 10 * 1024 * 1024;
bool documentWithinLimit(int bytes) => bytes > 0 && bytes <= maxDocumentBytes;

String documentContentType(String extension) =>
    switch (extension.toLowerCase()) {
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' =>
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls' => 'application/vnd.ms-excel',
      'xlsx' =>
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt' => 'application/vnd.ms-powerpoint',
      'pptx' =>
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'txt' => 'text/plain',
      'zip' => 'application/zip',
      _ => 'application/octet-stream',
    };

/// Pwen 3: kat kontak la kode nan body a (JSON), foto a nan media_url.
String encodeContactCard(
        {required String name, required String phone, String? profileId}) =>
    jsonEncode({
      'name': name,
      'phone': phone,
      if (profileId != null) 'profile_id': profileId
    });

({String name, String phone, String? profileId})? decodeContactCard(
    String body) {
  try {
    final m = jsonDecode(body);
    if (m is! Map) return null;
    final name = m['name']?.toString() ?? '';
    final phone = m['phone']?.toString() ?? '';
    if (phone.isEmpty) return null;
    return (
      name: name.isEmpty ? phone : name,
      phone: phone,
      profileId: m['profile_id']?.toString()
    );
  } catch (_) {
    return null;
  }
}

/// Pwen 4: apel manke kode nan body a: 'audio' oswa 'video'.
String encodeMissedCall(bool video) => video ? 'video' : 'audio';
bool missedCallIsVideo(String body) => body.trim() == 'video';

/// Pwen 6: rechech anndan mesaj yo (teks + lejand + non kontak),
/// san sansib a majiskil; mesaj siprime yo pa paret.
List<ChatMessage> searchChatMessages(List<ChatMessage> messages, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return const [];
  return [
    for (final m in messages)
      if (!m.deletedForEveryone &&
          m.kind != screenshotMessageKind &&
          ((!isLocationKind(m.kind) && m.body.toLowerCase().contains(q)) ||
              (m.kind == 'contact' &&
                  (decodeContactCard(m.body)?.name.toLowerCase().contains(q) ??
                      false))))
        m,
  ];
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
    this.otherAuraId,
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

  /// Aura kontak la (bag 2px Discussions), si l chwazi youn.
  final String? otherAuraId;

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
      otherAuraId: otherAuraId,
    );
  }

  ConversationSummary withoutLastMessage() {
    return ConversationSummary(
      conversationId: conversationId,
      otherId: otherId,
      otherName: otherName,
      otherPhone: otherPhone,
      otherPhotoUrl: otherPhotoUrl,
      lastMessage: null,
      unreadCount: unreadCount,
      lastMessageAt: lastMessageAt,
      archived: archived,
      pinned: pinned,
      deleted: deleted,
      otherIsAdmin: otherIsAdmin,
      otherAuraId: otherAuraId,
    );
  }

  Map<String, dynamic> toJson() => {
        'conversation_id': conversationId,
        'other_id': otherId,
        'other_name': otherName,
        'other_phone': otherPhone,
        'other_photo_url': otherPhotoUrl,
        'other_aura_id': otherAuraId,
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
      otherAuraId: json['other_aura_id']?.toString(),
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

extension ConversationSummaryCopy on ConversationSummary {
  ConversationSummary copyWith({
    ChatMessage? lastMessage,
    int? unreadCount,
    bool? archived,
    bool? pinned,
    bool? deleted,
    String? otherName,
    String? otherPhotoUrl,
    String? otherAuraId,
    bool clearOtherAuraId = false,
    bool? otherIsAdmin,
  }) {
    return ConversationSummary(
      conversationId: conversationId,
      otherId: otherId,
      otherName: otherName ?? this.otherName,
      otherPhone: otherPhone,
      otherPhotoUrl: otherPhotoUrl ?? this.otherPhotoUrl,
      otherAuraId: clearOtherAuraId ? null : (otherAuraId ?? this.otherAuraId),
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      lastMessageAt: lastMessage?.createdAt ?? lastMessageAt,
      archived: archived ?? this.archived,
      pinned: pinned ?? this.pinned,
      deleted: deleted ?? this.deleted,
      otherIsAdmin: otherIsAdmin ?? this.otherIsAdmin,
    );
  }
}

/// Klase rezime yo: epingle anlè, apre pi resan an premye.
void sortSummaries(List<ConversationSummary> summaries) {
  summaries.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return b.lastMessageAt.compareTo(a.lastMessageAt);
  });
}

/// Gad offline: yon repons vid sèvè a pa efase kach konnen an
/// sou premye senkronizasyon an; dezyèm vid konsekitif la aksepte.
bool shouldAcceptEmptySummaries({
  required int cacheCount,
  required int serverCount,
  required int consecutiveEmpty,
}) =>
    serverCount > 0 || cacheCount == 0 || consecutiveEmpty >= 1;

/// Diferansyasyon lis la: de lis ki montre menm bagay la pa dwe
/// janm ranplase youn lòt devan je moun lan (refresh vizib).
bool summariesVisiblyEqual(
  List<ConversationSummary> a,
  List<ConversationSummary> b,
) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i], y = b[i];
    if (x.conversationId != y.conversationId ||
        x.otherId != y.otherId ||
        x.otherName != y.otherName ||
        x.otherPhone != y.otherPhone ||
        x.otherPhotoUrl != y.otherPhotoUrl ||
        x.otherAuraId != y.otherAuraId ||
        x.unreadCount != y.unreadCount ||
        x.archived != y.archived ||
        x.pinned != y.pinned ||
        x.deleted != y.deleted ||
        x.otherIsAdmin != y.otherIsAdmin ||
        x.lastMessageAt != y.lastMessageAt) {
      return false;
    }
    final m = x.lastMessage, n = y.lastMessage;
    if ((m == null) != (n == null)) return false;
    if (m != null && n != null) {
      if (m.id != n.id ||
          m.senderId != n.senderId ||
          m.kind != n.kind ||
          m.body != n.body ||
          m.mediaUrl != n.mediaUrl ||
          m.deletedForEveryone != n.deletedForEveryone ||
          m.deliveredAt != n.deliveredAt ||
          m.readAt != n.readAt ||
          m.createdAt != n.createdAt ||
          m.pending != n.pending ||
          m.failed != n.failed) {
        return false;
      }
    }
  }
  return true;
}

/// Mizajou siblé lis Akèy la apati payload realtime la, san okenn
/// requête: nouvo mesaj la monte diskisyon an anlè, non-li +1 si
/// se lòt moun lan epi diskisyon an pa louvri. Retounen null si
/// diskisyon an enkoni (nouvo diskisyon: refresh konplè nesesè)
/// oswa si mesaj la pi ansyen pase sa lis la deja montre a.
List<ConversationSummary>? applyMessageToSummaries(
  List<ConversationSummary> summaries,
  ChatMessage message,
  String myId, {
  bool countUnread = true,
}) {
  final index =
      summaries.indexWhere((s) => s.conversationId == message.conversationId);
  if (index < 0) return null;
  final current = summaries[index];
  final last = current.lastMessage;
  if (last != null && last.id == message.id) {
    // Menm mesaj la: tik yo sèlman (delivered/read) mete ajou.
    var unread = current.unreadCount;
    if (message.senderId != myId &&
        message.kind != screenshotMessageKind &&
        last.readAt == null &&
        (message.readAt != null || message.deletedForEveryone) &&
        unread > 0) {
      unread -= 1;
    }
    final next = List<ConversationSummary>.from(summaries);
    next[index] = current.copyWith(lastMessage: message, unreadCount: unread);
    return next;
  }
  if (last != null && message.createdAt.isBefore(last.createdAt)) {
    return summaries;
  }
  final next = List<ConversationSummary>.from(summaries);
  next[index] = current.copyWith(
    lastMessage: message,
    unreadCount: current.unreadCount +
        (countUnread &&
                message.senderId != myId &&
                message.kind != screenshotMessageKind &&
                message.readAt == null &&
                !message.deletedForEveryone
            ? 1
            : 0),
    deleted: false,
  );
  sortSummaries(next);
  return next;
}

/// Fizyone mesaj pi ansyen yo (pajinasyon) san doublon, klase.
List<ChatMessage> mergeOlderMessages(
  List<ChatMessage> existing,
  List<ChatMessage> older,
) {
  final byId = <String, ChatMessage>{
    for (final m in existing) m.id: m,
  };
  for (final m in older) {
    byId.putIfAbsent(m.id, () => m);
  }
  return byId.values.toList()..sort(compareChatMessages);
}

/// Limite kach mesaj yo: N dènye yo + tout mesaj an atant yo.
List<ChatMessage> limitCachedMessages(List<ChatMessage> messages,
    {int max = 150}) {
  final pending = messages.where((m) => m.pending).toList();
  final sent = messages.where((m) => !m.pending).toList();
  final kept = sent.length <= max ? sent : sent.sublist(sent.length - max);
  return [...kept, ...pending]..sort(compareChatMessages);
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
  Map<String, int> unreadByConversation = const {},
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
    // RPC sèvè a konte non-li yo vre; san li, konte sou lis chaje a.
    final unread = unreadByConversation[id] ??
        messages
            .where((m) =>
                m.senderId != myId &&
                m.kind != screenshotMessageKind &&
                m.readAt == null &&
                !m.deletedForEveryone)
            .length;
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
    summaries.add(
      ConversationSummary(
        conversationId: id,
        otherId: otherId,
        otherName: resolvedOtherName,
        otherPhone: otherPhone,
        otherPhotoUrl: profile?['photo_url']?.toString(),
        otherAuraId: profile?['aura_id']?.toString(),
        lastMessage: messages.isEmpty ? null : messages.last,
        unreadCount: unread,
        lastMessageAt: lastAt,
        archived: settings?['archived'] == true,
        pinned: settings?['pinned'] == true,
        // Efase pou mwen: kache l, men yon nouvo mesaj apre efasman an
        // fè l reparèt anlè jan gwo APK yo fè l.
        deleted: deletedAt != null && !lastAt.isAfter(deletedAt),
        otherIsAdmin: adminIds.contains(otherId),
      ),
    );
  }
  // Epingle yo anlè, apre pi resan an premye: dènye mesaj la monte
  // diskisyon an anlè otomatikman.
  sortSummaries(summaries);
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

  /// Brouillon yo (mesaj kòmanse ekri, poko voye), pa diskisyon:
  /// moun lan soti nan diskisyon an, ale Akèy oswa kite APK a,
  /// lè l retounen tèks la toujou nan chan an pou l fini l.
  /// Sove sou telefòn lan sèlman (kach kont lan), pa janm sou
  /// sèvè a; dekoneksyon efase yo ak rès kach la.
  final Map<String, String> _drafts = {};
  Timer? _draftPersistTimer;

  /// Brouillon sove pou kle diskisyon sa a, oswa null.
  String? draftFor(String draftKey) {
    final uid = myId;
    if (uid == null) return null;
    _ensureCacheOwner(uid);
    final draft = _drafts[draftKey];
    return (draft == null || draft.isEmpty) ? null : draft;
  }

  /// Sove brouillon an (chak frape klavye): memwa touswit, fichye
  /// a apre yon ti delè kout pou pa re-ekri kach la chak lèt.
  /// Tèks vid = brouillon an efase (mesaj voye oswa efase alamen).
  void saveDraft(String draftKey, String text) {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    if (text.isEmpty) {
      if (_drafts.remove(draftKey) == null) return;
    } else {
      if (_drafts[draftKey] == text) return;
      _drafts[draftKey] = text;
    }
    _draftPersistTimer?.cancel();
    _draftPersistTimer = Timer(const Duration(milliseconds: 500), () {
      if (_cacheOwnerId != uid) return;
      _persistDrafts(uid);
    });
  }

  /// Ekri brouillon yo touswit (soti nan diskisyon an): sèlman ti
  /// fichye core la manyen, pa tout kach mesaj yo.
  void flushDrafts() {
    _draftPersistTimer?.cancel();
    _draftPersistTimer = null;
    final uid = _cacheOwnerId;
    if (uid == null) return;
    _persistDrafts(uid);
  }

  /// Ekri brouillon yo san efraze sa ki sou disk la: si kach la
  /// poko chaje, chaje l anvan (brouillon an memwa a genyen,
  /// lòt yo rete), sinon kle 'drafts' la ta ranplase tout
  /// brouillon sere yo ak sèlman sa ki an memwa a.
  void _persistDrafts(String uid) {
    if (_persistedLoadedFor != uid) {
      unawaited(_ensurePersistedLoaded(uid).then((_) {
        if (_cacheOwnerId == uid) _persistDrafts(uid);
      }));
      return;
    }
    // Kle 'drafts' la nan fichye core la (ti fichye): ekriti a
    // pa re-ekri tout mesaj yo.
    unawaited(OfflineCache.instance.saveMerged(uid, {
      'drafts': Map<String, String>.from(_drafts),
    }));
  }

  /// Mesaj mwen efase pou mwen yo (sèvè + kach pèsistan): kach la
  /// filtre avè l anvan premye afichaj la, mesaj efase pa flache.
  final Set<String> _deletedForMeIds = {};

  /// Mesaj siprime pou tout moun mwen deja konnen: kach la transfòme
  /// yo an tras san kontni anvan premye afichaj la, okenn flash.
  final Set<String> _deletedEveryoneIds = {};
  final Map<String, String> _markReadDoneFor = {};
  final Map<String, DateTime> _markReadFailedAt = {};
  final Set<String> _reactionInFlight = {};
  final Map<String, List<int>> _pendingMediaBytes = {};

  final Map<String, RealtimeChannel> _chatBroadcastChannels = {};
  final Map<String, Set<void Function(Map<String, dynamic>)>>
      _localMessageReceivers = {};
  final Set<void Function()> _summaryRefreshCallbacks = {};

  /// Kanal rezime dirèk la + mwayen pou re-kreye l si l mouri an
  /// silans (background, rezo koupe): verifye nan retou devan
  /// ak lè yon push rive, sinon aperçu a rete ansyen (Build #68).
  RealtimeChannel? _summariesChannel;
  void Function()? _summariesChannelReviver;

  /// Sante kanal yo apati callback subscribe la (eta kanal la se
  /// API entèn SDK a): channelError/closed/timedOut = mouri,
  /// subscribed = vivan. Phoenix re-jwenn pou kont li souvan;
  /// drapo a efase lè subscribed la retounen.
  bool _presenceChannelDead = false;
  bool _summariesChannelDead = false;

  // Hub lis Akèy / lis support la: payload dirèk olye refresh 6 requête.
  void Function(ChatMessage message)? _summariesOnMessage;
  void Function()? _summariesOnLocalChange;
  void Function(ChatMessage message)? _supportOnMessage;
  void Function()? _supportOnLocalChange;
  SharedStream<List<ConversationSummary>>? _summariesShared;
  SharedStream<List<ConversationSummary>>? _supportShared;
  final Map<String, SharedStream<List<ChatMessage>>> _messagesShared = {};
  final Map<String, Future<bool> Function()> _olderLoaders = {};
  final Map<String, bool> _hasMoreOlderByConv = {};
  final Map<String, void Function()> _chatResyncCallbacks = {};
  final Set<String> _openConversationIds = {};
  final Set<String> _supportConvIds = {};
  bool _summariesSynced = false;
  // Cache Aura kontak yo (TTL 5 min): SELECT background la pa
  // kouri chak refresh; realtime pwofil la invalidel (pwen 11).
  final Map<String, String?> _auraCache = {};
  DateTime? _auraFetchedAt;
  bool _summariesRefreshFailed = false;

  /// True apre premye refresh sèvè lis la: ekran vid la pa dwe
  /// parèt anvan sa (flash « Aucune discussion » ak kach vid).
  bool get summariesSynced => _summariesSynced;

  /// Aperçu a maske sèlman jous premye refresh la rezoud:
  /// offline (echèk rezo) aperçu kach la parèt, pa ba gri.
  bool get summariesPreviewMasked => shouldMaskPreview(
        synced: _summariesSynced,
        refreshFailed: _summariesRefreshFailed,
      );
  final Map<String, bool> _cachedBannerByConv = {};

  // Bul optimiste a SE mesaj an atant la (yon sèl ke): li parèt
  // touswit ak ti revèy la, li rete si sèvè a refize l.
  final Map<String, Timer> _deliveredTimers = {};
  final Set<String> _markingReadConvs = {};

  void _ensureCacheOwner(String? uid, {bool force = false}) {
    if (_cacheOwnerId == uid) return;
    // Pwen 15: sesyon an ka tanporèman null (refresh token,
    // demaraj) pandan build yo rele cachedWallpaper/cachedHasLock
    // ak myId: sa pa dwe WIPE kach mesaj/avatar an memwa a —
    // diskisyon an te vin bul gri skeleton, avatar gri, malgre
    // kach disk la te bon. Sèl dekoneksyon eksplisit la (force)
    // oswa yon lòt kont vre ki netwaye.
    if (uid == null && !force) return;
    _cacheOwnerId = uid;
    _cachedSummaries = null;
    _cachedConvIdByOther.clear();
    _cachedMessagesByConv.clear();
    _cachedWallpaperByConv.clear();
    _cachedLockByConv.clear();
    _cachedBlockedByOther.clear();
    _drafts.clear();
    _draftPersistTimer?.cancel();
    _draftPersistTimer = null;
    _cachedBannerByConv.clear();
    _hasMoreOlderByConv.clear();
    _deletedForMeIds.clear();
    _deletedEveryoneIds.clear();
    _markReadDoneFor.clear();
    _markReadFailedAt.clear();
    _pendingMediaBytes.clear();
    _reactionInFlight.clear();
    _summariesSynced = false;
    _auraCache.clear();
    _auraFetchedAt = null;
    _summariesRefreshFailed = false;
    _summariesShared?.reset();
    _summariesShared = null;
    _supportShared?.reset();
    _supportShared = null;
    for (final shared in List.of(_messagesShared.values)) {
      shared.reset();
    }
    _messagesShared.clear();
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
  int _pendingRetryDelaySeconds = 15;

  List<ChatMessage> pendingFor(String conversationId) => _pendingMessages
      .where((m) => m.conversationId == conversationId)
      .toList();

  /// Kantite mesaj ki poko rive sou sèvè a (avètisman dekoneksyon).
  int get pendingCount => _pendingMessages.length;

  /// Chaje kach pèsistan kont lan yon sèl fwa pa sesyon: lis
  /// konvèsasyon yo, mesaj yo ak mesaj an atant yo parèt touswit,
  /// menm san net apre relouvri app la. Sèvè a ranplase yo apre.
  /// Chaje kach pèsistan an kounya (ouvèti diskisyon): mesaj yo
  /// parèt apati kach la touswit, menm san net, san tann sèvè a.
  Future<void> ensureCacheLoaded() async {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
  }

  /// Kach pèsistan kont aktyèl la deja an memwa (pre-chaje):
  /// paj diskisyon an ka afiche mesaj kach yo depi initState,
  /// anvan nenpòt apèl rezo, san bul gri.
  bool get cacheLoaded {
    final uid = myId;
    return uid != null && _persistedLoadedFor == uid;
  }

  Future<void> _ensurePersistedLoaded(String uid) {
    if (_persistedLoadedFor == uid) return Future.value();
    return _persistedLoading ??= () async {
      try {
        final data = await OfflineCache.instance.load(uid);
        if (data == null || _cacheOwnerId != uid) return;
        final deletedIds = data['deleted_ids'];
        if (deletedIds is List) {
          _deletedForMeIds.addAll(deletedIds.map((e) => e.toString()));
        }
        final deletedEveryoneIds = data['deleted_everyone_ids'];
        if (deletedEveryoneIds is List) {
          _deletedEveryoneIds
              .addAll(deletedEveryoneIds.map((e) => e.toString()));
        }
        final summaries = data['summaries'] ?? data['home_skeleton'];
        if (summaries is List && _cachedSummaries == null) {
          _cachedSummaries = [
            for (final s in summaries)
              if (s is Map)
                () {
                  final summary = ConversationSummary.fromJson(
                    Map<String, dynamic>.from(s),
                  );
                  final last = summary.lastMessage;
                  if (last != null && _deletedForMeIds.contains(last.id)) {
                    return summary.withoutLastMessage();
                  }
                  if (last != null &&
                      _deletedEveryoneIds.contains(last.id) &&
                      !last.deletedForEveryone) {
                    return summary.withLastMessage(last.tombstone());
                  }
                  return summary;
                }(),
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
                if (r is Map)
                  () {
                    final m = ChatMessage.fromRow(Map<String, dynamic>.from(r));
                    return _deletedEveryoneIds.contains(m.id) &&
                            !m.deletedForEveryone
                        ? m.tombstone()
                        : m;
                  }(),
            ]
              ..removeWhere((m) => _deletedForMeIds.contains(m.id))
              ..sort(compareChatMessages);
          }
        }
        final convByOther = data['conv_by_other'];
        if (convByOther is Map) {
          for (final entry in convByOther.entries) {
            _cachedConvIdByOther.putIfAbsent(
              entry.key.toString(),
              () => entry.value.toString(),
            );
          }
        }
        final wallpapers = data['wallpapers'];
        if (wallpapers is Map) {
          for (final e in wallpapers.entries) {
            _cachedWallpaperByConv.putIfAbsent(
              e.key.toString(),
              () => e.value.toString(),
            );
          }
        }
        final locks = data['locks'];
        if (locks is Map) {
          for (final e in locks.entries) {
            _cachedLockByConv.putIfAbsent(
              e.key.toString(),
              () => e.value == true,
            );
          }
        }
        final blocked = data['blocked'];
        if (blocked is Map) {
          for (final e in blocked.entries) {
            _cachedBlockedByOther.putIfAbsent(
              e.key.toString(),
              () => e.value == true,
            );
          }
        }
        final banners = data['banners'];
        if (banners is Map) {
          for (final e in banners.entries) {
            _cachedBannerByConv.putIfAbsent(
                e.key.toString(), () => e.value == true);
          }
        }
        final drafts = data['drafts'];
        if (drafts is Map) {
          for (final e in drafts.entries) {
            final text = e.value.toString();
            if (text.isNotEmpty) {
              _drafts.putIfAbsent(e.key.toString(), () => text);
            }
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

  /// Snapshot kach la: limit yo (60 rezime, 30 diskisyon ki pi
  /// resan yo, 150 mesaj/diskisyon + tout an atant yo) anpeche
  /// fichye a grandi san fen. saveMerged pa efase kle statut/
  /// anons yo ki pataje menm fichye a.
  Map<String, dynamic> _cacheSnapshot() {
    final convEntries = _cachedMessagesByConv.entries.toList()
      ..sort((a, b) {
        DateTime lastOf(List<ChatMessage> ms) =>
            ms.isEmpty ? DateTime(2000) : ms.last.createdAt;
        return lastOf(b.value).compareTo(lastOf(a.value));
      });
    return {
      'owner': _cacheOwnerId,
      'summaries': [
        for (final s
            in (_cachedSummaries ?? const <ConversationSummary>[]).take(60))
          s.toJson(),
      ],
      'messages': {
        for (final entry in convEntries.take(30))
          entry.key: [
            for (final m in limitCachedMessages(entry.value))
              if (!m.pending) m.toRow(),
          ],
      },
      'deleted_ids': _deletedForMeIds.toList(),
      'deleted_everyone_ids': _deletedEveryoneIds.toList(),
      'pending': [for (final m in _pendingMessages) m.toRow()],
      'conv_by_other': Map<String, String>.from(_cachedConvIdByOther),
      'wallpapers': Map<String, String>.from(_cachedWallpaperByConv),
      'locks': Map<String, bool>.from(_cachedLockByConv),
      'blocked': Map<String, bool>.from(_cachedBlockedByOther),
      'banners': Map<String, bool>.from(_cachedBannerByConv),
      'drafts': Map<String, String>.from(_drafts),
    };
  }

  /// Sove kach la sou telefòn lan (debounce, atomik).
  void _persistSoon() {
    final uid = _cacheOwnerId;
    if (uid == null) return;
    _persistDebounce?.cancel();
    _persistDebounce = Timer(const Duration(seconds: 2), () {
      if (_cacheOwnerId != uid) return;
      // Pa ekri snapshot la anvan kach disk la fin chaje: sinon
      // mesaj/pending disk yo ka ekraze pa yon snapshot vid.
      if (_persistedLoadedFor != uid) {
        unawaited(_ensurePersistedLoaded(uid).then((_) => _persistSoon()));
        return;
      }
      unawaited(OfflineCache.instance.saveMerged(uid, _cacheSnapshot()));
    });
  }

  /// Ekri kach la touswit (app la pase background): dènye eta a
  /// sove anvan sistèm lan ka touye pwosesis la.
  void persistNow() {
    _persistDebounce?.cancel();
    _persistDebounce = null;
    _draftPersistTimer?.cancel();
    _draftPersistTimer = null;
    final uid = _cacheOwnerId;
    if (uid == null) return;
    // Menm gad ak _persistSoon: si kach disk la poko chaje
    // (pre-chajman demaraj la depase timeout li, app la pase
    // background touswit), snapshot an memwa a prèske vid epi
    // li ta EFRAZE mesaj/rezime/kadna ki sere sou disk la —
    // pwochen ouvèti a ta montre bul gri olye mesaj kach yo.
    // Chaje disk la anvan, apre ekri snapshot konplè a.
    if (_persistedLoadedFor != uid) {
      unawaited(_ensurePersistedLoaded(uid).then((_) {
        if (_cacheOwnerId == uid) persistNow();
      }));
      return;
    }
    unawaited(OfflineCache.instance.saveMerged(uid, _cacheSnapshot()));
  }

  /// Pre-chaje kach pèsistan an depi demaraj app la: Akèy la ak
  /// diskisyon yo parèt enstantane, san spinner ni flash.
  /// Senkronizasyon sèvè a fèt an background apre.
  Future<void> preloadCache() async {
    final uid = myId;
    if (uid == null) return;
    _registerOfflineChatActions();
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    // Avatar lis la an background: premye afichaj la enstantane
    // depi kach disk la (sèlman sa ki poko telechaje yo ale sou rezo).
    await Future.wait([
      for (final summary
          in (_cachedSummaries ?? const <ConversationSummary>[]).take(60))
        if (summary.otherPhotoUrl != null && summary.otherPhotoUrl!.isNotEmpty)
          // Avatar diskisyon yo dekode anvan premye frame lan:
          // kat yo parèt ak foto yo, pa sèk vid.
          CachedImageCache.warmDecoded(summary.otherPhotoUrl!),
    ]);
  }

  /// Dekoneksyon: mesaj yo efase nèt (memwa + fichye telefòn lan),
  /// mesaj an atant yo tou. Sèlman foto pwofil la ak foto Akèy yo
  /// rete, mare ak kont lan, pou rekoneksyon an enstantane.
  /// Pwochen kont lan pa wè anyen nan ansyen an.
  Future<void> clearAccountCache() async {
    for (final m in _pendingMessages) {
      final path = m.localMediaPath;
      if (path != null) {
        try {
          await File(path).delete();
        } catch (_) {}
      }
    }
    final uid = _cacheOwnerId ?? myId;
    _persistDebounce?.cancel();
    _draftPersistTimer?.cancel();
    _draftPersistTimer = null;
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    final skeleton = <Map<String, dynamic>>[
      for (final s
          in (_cachedSummaries ?? const <ConversationSummary>[]).take(60))
        {
          'conversation_id': s.conversationId,
          'other_id': s.otherId,
          'other_name': s.otherName,
          'other_phone': s.otherPhone,
          'other_photo_url': s.otherPhotoUrl,
          'last_message': null,
          'unread_count': 0,
          'last_message_at': s.lastMessageAt.toUtc().toIso8601String(),
          'archived': s.archived,
          'pinned': s.pinned,
          'deleted': s.deleted,
          'other_is_admin': s.otherIsAdmin,
        },
    ];
    _ensureCacheOwner(null, force: true);
    if (uid != null) {
      await OfflineMediaCache.instance.clearUser(uid);
      await OfflineCache.instance.stripToHomePhotos(uid, skeleton);
    }
  }

  /// UUID v4 pou id mesaj la: menm id a depi an atant jous sou
  /// sèvè a, konsa yon re-esè apre repons pèdi pa janm kreye doublon
  /// (konfli kle primè = mesaj la deja la, nou pran liy sèvè a).
  /// UUID nouvo pou yon mesaj (repons statut idempotent elatriye).
  String newMessageId() => _newMessageId();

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

  Map<String, dynamic> _messageRow(ChatMessage message,
          {String? mediaUrl, int? mediaStartMs}) =>
      {
        'id': message.id,
        'conversation_id': message.conversationId,
        'sender_id': message.senderId,
        'kind': message.kind,
        'body': message.body,
        if (mediaUrl != null || message.mediaUrl != null)
          'media_url': mediaUrl ?? message.mediaUrl,
        if (message.kind == 'video')
          'media_start_ms': mediaStartMs ?? message.mediaStartMs,
        if (message.kind == 'video' ||
            message.kind == 'voice' ||
            message.kind == 'document')
          'duration_ms': message.durationMs,
        'reply_to': message.replyToId,
        if (message.statusId != null) 'status_id': message.statusId,
        if (message.statusKind != null) 'status_kind': message.statusKind,
        if (message.statusText != null) 'status_text': message.statusText,
        if (message.statusMediaUrl != null)
          'status_media_url': message.statusMediaUrl,
        if (message.statusOwnerId != null)
          'status_owner_id': message.statusOwnerId,
        if (message.viewOnce) 'view_once': true,
        if (message.forwarded) 'forwarded': true,
        if (message.expiresAt != null)
          'expires_at': message.expiresAt!.toUtc().toIso8601String(),
      };

  /// Voye yon mesaj an atant sou sèvè a. Retounen liy sèvè a, oswa
  /// null si rezo a poko tounen (li rete an atant, ti revèy la rete).
  /// Kat konpayon Pwomès/Lis yo: kreye liy sèvè a (idempotent,
  /// menm UUID kliyan an) ANVAN mesaj la, pou mesaj la pa janm
  /// rive san kat li. San net: erè a remonte, mesaj la rete an
  /// atant ak ti revèy la, li re-eseye lè siyal la tounen.
  Future<void> _ensureKindCompanionRows(ChatMessage message) async {
    if (message.kind != 'promise' && message.kind != 'checklist') return;
    Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(message.body);
      if (decoded is! Map) return;
      body = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return;
    }
    if (message.kind == 'promise') {
      final id = body['promise_id']?.toString() ?? '';
      if (!isUuid(id)) return;
      await _client.from('promise_cards').upsert(
        {
          'id': id,
          'conversation_id': message.conversationId,
          'creator_id': message.senderId,
          'title': (body['title']?.toString() ?? '').trim(),
          'detail': body['detail']?.toString() ?? '',
          if (body['due_at'] != null) 'due_at': body['due_at'].toString(),
        },
        onConflict: 'id',
        ignoreDuplicates: true,
      ).timeout(const Duration(seconds: 15));
    } else {
      final id = body['checklist_id']?.toString() ?? '';
      if (!isUuid(id)) return;
      await _client.from('checklists').upsert(
        {
          'id': id,
          'conversation_id': message.conversationId,
          'creator_id': message.senderId,
          'title': (body['title']?.toString() ?? '').trim(),
        },
        onConflict: 'id',
        ignoreDuplicates: true,
      ).timeout(const Duration(seconds: 15));
      final items = body['items'];
      if (items is List && items.isNotEmpty) {
        await _client.from('checklist_items').upsert(
          [
            for (final raw in items)
              if (raw is Map && isUuid(raw['id']?.toString()))
                {
                  'id': raw['id'].toString(),
                  'checklist_id': id,
                  'author_id': message.senderId,
                  'label': (raw['label']?.toString() ?? '').trim(),
                  'position': (raw['position'] as num?)?.toInt() ?? 0,
                },
          ],
          onConflict: 'id',
          ignoreDuplicates: true,
        ).timeout(const Duration(seconds: 15));
      }
    }
  }

  /// Telechaje medya orijinal forward la epi monte kopi a nan
  /// nouvo diskisyon an. Retounen nouvo ref R2 a.
  Future<String> _reuploadForwardedMedia(ChatMessage message) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final ext = message.mediaExtension ?? 'bin';
    final contentType = switch (message.kind) {
      'photo' => 'image/jpeg',
      'video' => 'video/mp4',
      'document' => documentContentType(ext),
      _ => 'audio/mp4',
    };
    // 1) Kach lokal la an premye (zewo done anplis si l la).
    File? local;
    if ((message.kind == 'voice' || message.kind == 'video') &&
        message.forwardSourceId != null) {
      local = await OfflineMediaCache.instance.cachedFile(
          uid, message.kind, message.forwardSourceId!,
          extension: ext);
    }
    if (local == null && message.kind == 'photo') {
      local = await CachedImageCache.cachedFile(message.forwardSourceRef!);
    }
    if (local != null && await local.exists() && await local.length() > 0) {
      return _uploadMediaFile(local, ext, contentType,
          conversationId: message.conversationId, messageId: message.id);
    }
    // 2) Resolve + telechaje orijinal la, monte kopi a.
    final resolved =
        await R2MediaService.instance.resolve(message.forwardSourceRef);
    if (resolved == null || resolved.isEmpty) {
      throw StateError(AppSettings.instance.t('mediaNotFound'));
    }
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(resolved));
      final response =
          await request.close().timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        await response.drain<void>();
        throw StateError(AppSettings.instance.t('mediaNotFound'));
      }
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > maxVideoBytes) {
          throw const FormatException('videoTooLarge');
        }
      }
      if (bytes.isEmpty) {
        throw StateError(AppSettings.instance.t('mediaNotFound'));
      }
      return await _uploadMedia(bytes, ext, contentType,
          conversationId: message.conversationId, messageId: message.id);
    } finally {
      client.close(force: true);
    }
  }

  Future<Map<String, dynamic>?> _trySendPending(ChatMessage message) async {
    try {
      await _ensureKindCompanionRows(message);
      String? mediaUrl = message.mediaUrl;
      if (message.kind == 'scratch' &&
          mediaUrl == null &&
          (message.localMediaPath != null ||
              _pendingMediaBytes.containsKey(message.id))) {
        // Foto grate an atant: monte l anvan mesaj la, menm
        // lojik ak foto nòmal yo. San net: li rete an atant.
        final ext = message.mediaExtension ?? 'jpg';
        final localPath = message.localMediaPath;
        final localFile = localPath == null ? null : File(localPath);
        final bytes = (localFile != null && await localFile.exists())
            ? await localFile.readAsBytes()
            : _pendingMediaBytes[message.id];
        if (bytes == null) {
          throw StateError(AppSettings.instance.t('mediaNotFound'));
        }
        mediaUrl = await _uploadMedia(
          bytes,
          ext,
          R2MediaService.contentTypeForExtension(ext),
          messageId: message.id,
          conversationId: message.conversationId,
        );
      }
      int? effectiveStartMs;
      if (message.forwardSourceRef != null &&
          (message.kind == 'photo' ||
              message.kind == 'video' ||
              message.kind == 'voice' ||
              message.kind == 'document')) {
        // Forward medya (pwen 6): telechaje orijinal la (kach
        // lokal an premye, sinon resolve R2), re-upload KOPI a
        // mare ak nouvo diskisyon an. Echèk rezo = rete an
        // atant (isRetryableSendError anba a), pa bul kraze.
        mediaUrl = await _reuploadForwardedMedia(message);
        effectiveStartMs = message.mediaStartMs;
      }
      if ((message.kind == 'photo' ||
              message.kind == 'video' ||
              message.kind == 'voice' ||
              message.kind == 'document') &&
          mediaUrl == null) {
        // Medya an atant: monte fichye a anvan, chemen ak UUID
        // mesaj la (upsert: re-esè a pa kreye 2yèm fichye).
        final contentType = switch (message.kind) {
          'photo' => 'image/jpeg',
          'video' => 'video/mp4',
          'document' => documentContentType(message.mediaExtension ?? ''),
          _ => 'audio/mp4',
        };
        final localPath = message.localMediaPath;
        var localFile = localPath == null ? null : File(localPath);
        if (message.kind == 'video' &&
            localFile != null &&
            await localFile.exists()) {
          // Konpresyon + trim 15 s vrèman sou telefòn lan
          // anvan upload (pwoteje sèvè a): bul la deja parèt
          // ak ti revèy la, moun lan pa bloke. Fichye
          // konprese a rete bò kote orijinal la: yon re-esè
          // pa re-konprese. Echèk konpresyon = orijinal la
          // ale ak trim metadone a, mesaj la pa pèdi.
          final cmpPath = '${localFile.path}.cmp.mp4';
          if (await File(cmpPath).exists()) {
            localFile = File(cmpPath);
            effectiveStartMs = 0;
          } else {
            final compressed = await KenVideoCompressor.compressTrim(
              sourcePath: localFile.path,
              outputPath: cmpPath,
              startMs: message.mediaStartMs,
              segmentMs: 15000,
            );
            localFile = File(compressed.path);
            effectiveStartMs = compressed.startMs;
          }
          if (await localFile.length() > maxVideoBytes) {
            throw const FormatException('videoTooLarge');
          }
        }
        if (localFile != null && await localFile.exists()) {
          // Vag 2: upload apati fichye a dirèkteman, videyo a pa
          // janm chaje an RAM (25 Mo an memwa anvan = crash sou
          // ti telefòn). Menm chemen UUID, upsert, zewo doublon.
          mediaUrl = await _uploadMediaFile(
            localFile,
            message.mediaExtension ?? 'bin',
            contentType,
            conversationId: message.conversationId,
            messageId: message.id,
          );
        } else {
          final bytes = _pendingMediaBytes[message.id];
          if (bytes == null) {
            throw StateError(AppSettings.instance.t('mediaNotFound'));
          }
          mediaUrl = await _uploadMedia(
            bytes,
            message.mediaExtension ?? 'bin',
            contentType,
            conversationId: message.conversationId,
            messageId: message.id,
          );
        }
      }
      final inserted = await _client
          .from('messages')
          .insert(_messageRow(message,
              mediaUrl: mediaUrl, mediaStartMs: effectiveStartMs))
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
      // Pwen 4: siyal fèb pa janm vin failed; sèlman refi sèvè
      // pwouve (blokaj/RLS) ki remonte kòm erè.
      if (isRetryableSendError(error)) return null;
      rethrow;
    }
  }

  /// File a: voye mesaj an atant yo nan lòd, otomatikman, depi
  /// net la tounen. Chak siksè retire ti revèy la epi mete tik yo.
  Future<void> flushPending() async {
    final uid = myId;
    if (uid == null || _flushingPending) return;
    if (_pendingMessages.isEmpty) {
      // Aksyon offline yo (reyaksyon/edit/delete/block) pati
      // menm san mesaj an atant (Vag 1 ekip Offline).
      _registerOfflineChatActions();
      unawaited(OfflineActions.instance.flush(uid));
      return;
    }
    _flushingPending = true;
    try {
      for (final message in List<ChatMessage>.from(_pendingMessages)) {
        if (message.senderId != uid || message.failed) continue;
        Map<String, dynamic>? row;
        try {
          row = await _trySendPending(message);
        } catch (_) {
          // Refi sèvè a (blokaj, RLS...): bul la RETE ak eta
          // « pa voye » (! wouj), moun lan ka re-eseye oswa efase
          // l li menm. Tèks/medya li pa janm efase an silans.
          _markPendingFailed(message);
          continue;
        }
        if (row == null) break; // Toujou san net: n ap re-eseye.
        _pendingMessages.removeWhere((m) => m.id == message.id);
        _pendingMediaBytes.remove(message.id);
        _pendingRetryDelaySeconds = 15;
        final localPath = message.localMediaPath;
        if (localPath != null) {
          unawaited(
            File(localPath).delete().catchError((_) => File(localPath)),
          );
          final cmp = File('$localPath.cmp.mp4');
          unawaited(cmp.delete().catchError((_) => cmp));
        }
        // persistNow: si app la mouri touswit apre konfimasyon
        // sèvè a, pending la pa reparèt ak ti revèy la.
        persistNow();
        _deliverLocalMessageRow(message.conversationId, row);
      }
    } finally {
      _flushingPending = false;
      _schedulePendingRetry();
      // Mesaj yo anvan aksyon yo (depandans), apre aksyon yo.
      _registerOfflineChatActions();
      unawaited(OfflineActions.instance.flush(uid));
    }
  }

  void _markPendingFailed(ChatMessage message) {
    final failed = message.withState(failed: true);
    final index = _pendingMessages.indexWhere((m) => m.id == message.id);
    if (index >= 0) _pendingMessages[index] = failed;
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] = [
        for (final m in cached) m.id == message.id ? failed : m,
      ];
    }
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb in List<void Function(Map<String, dynamic>)>.from(
        receivers,
      )) {
        cb(failed.toRow());
      }
    }
    _persistSoon();
    _notifySummaryWatchers();
  }

  /// Re-eseye yon mesaj « pa voye » (peze bul la).
  Future<void> retryFailed(String messageId) async {
    final index = _pendingMessages.indexWhere((m) => m.id == messageId);
    if (index < 0) return;
    final message = _pendingMessages[index].withState(failed: false);
    _pendingMessages[index] = message;
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] = [
        for (final m in cached) m.id == messageId ? message : m,
      ];
    }
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb in List<void Function(Map<String, dynamic>)>.from(
        receivers,
      )) {
        cb(message.toRow());
      }
    }
    _persistSoon();
    _notifySummaryWatchers();
    await flushPending();
  }

  /// Efase yon mesaj an atant / pa voye, sou desizyon moun lan sèlman.
  Future<void> discardPending(String messageId) async {
    final matches = _pendingMessages.where((m) => m.id == messageId).toList();
    if (matches.isEmpty) return;
    _pendingMessages.removeWhere((m) => m.id == messageId);
    _pendingMediaBytes.remove(messageId);
    _removePendingFromCache(matches.first);
    final localPath = matches.first.localMediaPath;
    if (localPath != null) {
      try {
        await File(localPath).delete();
      } catch (_) {}
    }
    _persistSoon();
    _notifySummaryWatchers();
  }

  void _schedulePendingRetry() {
    _pendingRetryTimer?.cancel();
    _pendingRetryTimer = null;
    if (!_pendingMessages.any((m) => !m.failed)) {
      _pendingRetryDelaySeconds = 15;
      return;
    }
    // Backoff dous 15 -> 30 -> 60 s maksimòm; flush touswit lè
    // koneksyon an retounen (realtime/push/relouvri deja la).
    final delay = _pendingRetryDelaySeconds;
    _pendingRetryDelaySeconds =
        delay >= 60 ? 60 : (delay * 2 > 60 ? 60 : delay * 2);
    _pendingRetryTimer = Timer(Duration(seconds: delay), () {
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
      for (final cb in List<void Function(Map<String, dynamic>)>.from(
        receivers,
      )) {
        cb({'id': message.id, '_pending_removed': true});
      }
    }
  }

  /// Mete yon mesaj an atant nan kach la + diskisyon louvri a +
  /// lis Akèy la, epi sove l sou telefòn lan touswit.
  void _queuePending(ChatMessage message) {
    if (!_pendingMessages.any((m) => m.id == message.id)) {
      _pendingMessages.add(message);
    }
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null && !cached.any((m) => m.id == message.id)) {
      _cachedMessagesByConv[message.conversationId] = [...cached, message]
        ..sort(compareChatMessages);
    }
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb in List<void Function(Map<String, dynamic>)>.from(
        receivers,
      )) {
        cb(message.toRow());
      }
    }
    // Sove TOUSWIT: si app la fèmen/toue nan 2 segond debounce
    // la, mesaj offline la pa pèdi, li rete an atant epi li
    // pati lè net la retounen.
    persistNow();
    _summariesOnMessage?.call(message);
    _supportOnMessage?.call(message);
    _schedulePendingRetry();
  }

  /// Pajinasyon: chaje 60 mesaj pi ansyen yo. Retounen true si
  /// gen plis toujou apre sa.
  Future<bool> loadOlderMessages(String conversationId) {
    final loader = _olderLoaders[conversationId];
    if (loader == null) return Future.value(false);
    return loader();
  }

  bool hasMoreOlder(String conversationId) =>
      _hasMoreOlderByConv[conversationId] ?? false;

  /// Resinkronize yon sèl diskisyon (bouton re-esè ekran erè a).
  void resyncConversation(String conversationId) {
    _chatResyncCallbacks[conversationId]?.call();
  }

  /// Resinkronize diskisyon louvri yo (rekoneksyon / retou devan).
  void resyncOpenChats() {
    for (final cb in List<void Function()>.from(_chatResyncCallbacks.values)) {
      cb();
    }
  }

  /// Rezime yo ak mesaj an atant yo anlè si se yo ki pi resan yo.
  List<ConversationSummary> _withPendingSummaries(
    List<ConversationSummary> summaries,
  ) {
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
    String conversationId,
    Map<String, dynamic> row,
  ) {
    final receivers = _localMessageReceivers[conversationId];
    if (receivers != null) {
      for (final cb in List<void Function(Map<String, dynamic>)>.from(
        receivers,
      )) {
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
    try {
      final message = ChatMessage.fromRow(row);
      _summariesOnMessage?.call(message);
      _supportOnMessage?.call(message);
    } catch (_) {
      _notifySummaryWatchers();
    }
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

  /// Kreye l nan build() san danje: chak nouvo moun k ap koute
  /// resevwa eta aktyèl la touswit (pa gen flash « Écrit... » /
  /// online ki disparèt), san nouvo channel.
  Stream<Set<String>> get onlineStream {
    return Stream<Set<String>>.multi((multi) {
      if (!multi.isClosed) multi.add(_onlineIds);
      final sub = _onlineController.stream.listen((ids) {
        if (!multi.isClosed) multi.add(ids);
      });
      multi.onCancel = () => sub.cancel();
    });
  }

  bool isOnline(String userId) => _onlineIds.contains(userId);

  /// Kòmanse prezans lan + make mesaj k ap antre yo delivered
  /// (✓✓ onèt: telefòn lan resevwa yo vre).
  bool _profileListenerOn = false;

  void startGlobal() {
    final uid = myId;
    _ensureCacheOwner(uid);
    if (uid == null) return;
    _registerOfflineChatActions();
    AuthService.instance.startProfilesRealtime();
    PushService.onPushReceived = onPushReceived;
    if (!_profileListenerOn) {
      _profileListenerOn = true;
      AuthService.instance.profileUpdateNotifier.addListener(_onProfileUpdated);
    }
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
          _scheduleMarkDelivered(conv);
        }
      },
    );
    var firstSubscribe = true;
    channel.subscribe((status, _) async {
      if (status != RealtimeSubscribeStatus.subscribed) {
        _presenceChannelDead = true;
        return;
      }
      _presenceChannelDead = false;
      {
        try {
          if (AuthService.instance.settings['privacy_hide_online'] != true) {
            await channel.track({'user_id': uid});
          }
        } catch (_) {}
        if (firstSubscribe) {
          firstSubscribe = false;
        } else {
          // Rekoneksyon: evènman ki pase pandan koupe a pèdi,
          // resinkronize lis la + diskisyon louvri yo.
          _notifySummaryWatchers();
          resyncOpenChats();
          markDeliveredUnread();
          unawaited(flushPending());
        }
      }
    });
  }

  /// Push mesaj/envitasyon resevwa: rafrechi rezime yo touswit,
  /// resinkronize diskisyon an, verifye kanal yo. Se filè
  /// sekirite a lè kanal realtime la mouri an silans: aperçu a
  /// pa janm rete ansyen dèyè notifikasyon an (Build #68).
  void onPushReceived(Map<String, String> data) {
    final type = data['type'];
    if (type != 'message' && type != 'game_invite') return;
    if (myId == null) return;
    _reviveChannelsIfDead();
    _notifySummaryWatchers();
    final conv = data['conversation_id'];
    if (conv != null && conv.isNotEmpty) {
      resyncConversation(conv);
    } else {
      resyncOpenChats();
    }
    markDeliveredUnread();
  }

  /// Kanal ki mouri an silans (closed/errored/leaving) yo
  /// re-kreye: prezans la pase pa startGlobal, rezime yo pa
  /// reviver sous la. Kanal k ap joining yo rete: socket la
  /// ap re-jwenn yo pou kont li.
  void _reviveChannelsIfDead() {
    final presence = _presenceChannel;
    if (presence != null && _presenceChannelDead) {
      _presenceChannelDead = false;
      _presenceChannel = null;
      unawaited(_client.removeChannel(presence));
      startGlobal();
    }
    if (_summariesChannel != null && _summariesChannelDead) {
      _summariesChannelDead = false;
      _summariesChannelReviver?.call();
    }
  }

  Future<void> onAppResumed() async {
    final uid = myId;
    if (uid == null) return;
    _reviveChannelsIfDead();
    final ch = _presenceChannel;
    if (ch == null) {
      startGlobal();
    } else {
      try {
        if (AuthService.instance.settings['privacy_hide_online'] != true) {
          await ch.track({'user_id': uid});
        }
      } catch (_) {}
    }
    _notifySummaryWatchers();
    resyncOpenChats();
    markDeliveredUnread();
    unawaited(flushPending());
  }

  /// Fèmen sèlman kanal rezo yo. Kach offline la ak mesaj an
  /// atant yo PA efase isit la: detwi paj rasin lan (transition,
  /// hot restart) pa dwe janm pèdi done yo. Efase kach kont lan
  /// se clearAccountCache(), rele sèlman nan dekoneksyon eksplisit.
  void stopGlobal() {
    if (PushService.onPushReceived == onPushReceived) {
      PushService.onPushReceived = null;
    }
    final channel = _presenceChannel;
    _presenceChannel = null;
    _onlineIds = const {};
    if (!_onlineController.isClosed) _onlineController.add(const {});
    if (channel != null) unawaited(_client.removeChannel(channel));
  }

  /// Apre rekoneksyon/retou devan: make delivered tout
  /// diskisyon ki gen mesaj non-li yo, san moun lan pa bezwen
  /// louvri chak diskisyon (✓✓ emetè a parèt touswit).
  void markDeliveredUnread() {
    final summaries = _cachedSummaries;
    if (summaries == null) return;
    for (final s in summaries) {
      if (s.unreadCount > 0) _scheduleMarkDelivered(s.conversationId);
    }
  }

  /// Pwofil piblik chanje an dirèk: foto/non nan lis
  /// diskisyon an mete ajou enstantaneman, san refresh.
  void _onProfileUpdated() {
    final row = AuthService.instance.profileUpdateNotifier.value;
    final id = row?['id']?.toString();
    final summaries = _cachedSummaries;
    if (row == null || id == null || summaries == null) return;
    var changed = false;
    final next = [
      for (final s in summaries)
        if (s.otherId == id)
          () {
            final photo = row['photo_url']?.toString();
            final name = row['display_name']?.toString();
            // Sèlman si kle a la: yon update foto/non san
            // aura_id pa dwe efase bag la (pwen 5).
            final hasAura = row.containsKey('aura_id');
            final aura = row['aura_id']?.toString();
            if (hasAura) _auraCache[id] = aura;
            if ((photo != null && photo != s.otherPhotoUrl) ||
                (hasAura && aura != s.otherAuraId) ||
                (name != null && name.isNotEmpty && name != s.otherName)) {
              changed = true;
              return s.copyWith(
                otherPhotoUrl: photo ?? s.otherPhotoUrl,
                otherAuraId: hasAura ? aura : s.otherAuraId,
                clearOtherAuraId: hasAura && aura == null,
                otherName:
                    (name != null && name.isNotEmpty) ? name : s.otherName,
              );
            }
            return s;
          }()
        else
          s,
    ];
    if (!changed) return;
    _cachedSummaries = next;
    _summariesOnLocalChange?.call();
    _persistSoon();
  }

  // --------------------------------------------------------------------------
  // Diskisyon yo
  // --------------------------------------------------------------------------

  /// Kreye oswa jwenn diskisyon an ak moun sa a (yon sèl, toujou menm lan).
  Future<String> conversationWith(String otherId) async {
    final uid = myId;
    _ensureCacheOwner(uid);
    final cached = _cachedConvIdByOther[otherId];
    if (cached != null && isUuid(cached)) return cached;
    if (cached != null) _cachedConvIdByOther.remove(otherId);
    final result = await _client.rpc('get_or_create_conversation',
        params: {'other_id': otherId}).timeout(const Duration(seconds: 15));
    final convId = result?.toString();
    if (!isUuid(convId)) {
      throw StateError(AppSettings.instance.t('discussionNotFound'));
    }
    _cachedConvIdByOther[otherId] = convId!;
    _persistSoon();
    return convId;
  }

  /// Lòt patisipan yon diskisyon, apati sèvè a (tap notifikasyon
  /// san sender_id/sender_phone nan payload la).
  Future<Map<String, dynamic>?> conversationOther(String conversationId) async {
    final uid = myId;
    if (uid == null) return null;
    try {
      final rows = await _client
          .from('conversations')
          .select('user_low, user_high')
          .eq('id', conversationId)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      if (rows.isEmpty) return null;
      final low = rows.first['user_low'].toString();
      final high = rows.first['user_high'].toString();
      final otherId = low == uid ? high : low;
      final profiles = await _client
          .from('profiles')
          .select('id, phone, photo_url')
          .eq('id', otherId)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      if (profiles.isEmpty) return {'id': otherId};
      return Map<String, dynamic>.from(profiles.first);
    } catch (_) {
      return null;
    }
  }

  /// Lis diskisyon Akèy la an tan reyèl: dènye mesaj, badj non-li,
  /// pi resan an premye. Yon sèl abònman pataje (Akèy + Achive).
  Stream<List<ConversationSummary>> summariesStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    return (_summariesShared ??= SharedStream<List<ConversationSummary>>(
      () => _summariesSource(uid, kind: 'direct'),
      onTeardown: () => _summariesShared = null,
    ))
        .stream;
  }

  /// Diskisyon paralèl admin lan (chan anvlòp la): mesaj moun ekri
  /// admin lan rive isit la, apa de diskisyon nòmal yo. Admin sèlman
  /// wè lis la (RLS patisipan); non moun lan klikab nan panel la.
  /// Yon sèl abònman pataje, payload dirèk menm jan ak Akèy la.
  Stream<List<ConversationSummary>> supportSummariesStream() {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    return (_supportShared ??= SharedStream<List<ConversationSummary>>(
      () => _summariesSource(uid, kind: 'support'),
      onTeardown: () => _supportShared = null,
    ))
        .stream;
  }

  /// Sous lis la: refresh konplè SÈLMAN premye chajman +
  /// resinkronizasyon (rekoneksyon, retou devan, nouvo diskisyon).
  /// Tout lòt chanjman yo pase pa payload realtime la dirèkteman:
  /// mesaj, paramèt (achive/epingle/efase), kontak, efasman —
  /// zewo requête anplis, lis la bouje enstantane.
  Stream<List<ConversationSummary>> _summariesSource(
    String uid, {
    required String kind,
  }) {
    final isDirect = kind == 'direct';
    late StreamController<List<ConversationSummary>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;
    var refreshing = false;
    var refreshAgain = false;
    List<ConversationSummary>? current = isDirect ? _cachedSummaries : null;
    List<ConversationSummary>? lastEmitted;
    var consecutiveEmpty = 0;

    void emit(List<ConversationSummary> summaries,
        {bool persist = true, bool force = false}) {
      // Diferansyasyon: repons sèvè a ki montre menm bagay ak kach
      // la pa ranplase lis la devan je moun lan.
      final visible = _withPendingSummaries(summaries);
      if (!force &&
          lastEmitted != null &&
          summariesVisiblyEqual(lastEmitted!, visible)) {
        current = summaries;
        if (isDirect) _cachedSummaries = summaries;
        return;
      }
      current = summaries;
      if (!isDirect) {
        _supportConvIds
          ..clear()
          ..addAll(summaries.map((s) => s.conversationId));
      }
      if (isDirect) {
        _cachedSummaries = summaries;
        for (final s in summaries) {
          _cachedConvIdByOther[s.otherId] = s.conversationId;
        }
        if (persist) _persistSoon();
      }
      if (!closed) {
        lastEmitted = visible;
        controller.add(visible);
      }
    }

    // Aura an background (pwen 11): lis la emèt AN PREMYE, SELECT
    // la apre; si yon bag chanje, dezyèm emisyon an sèlman manyen
    // bag la (diferansyasyon an anpeche flash/reòganizasyon).
    void fetchAuraInBackground(List<ConversationSummary> base) {
      if (!isDirect || base.isEmpty) return;
      final fresh = _auraFetchedAt != null &&
          DateTime.now().difference(_auraFetchedAt!) <
              const Duration(minutes: 5);
      if (fresh) {
        final merged = kenMergeAura(current ?? base, _auraCache);
        if (!closed) emit(merged);
        return;
      }
      unawaited(() async {
        try {
          final ids = base.map((s) => s.otherId).toSet().toList();
          final auraById = <String, String?>{};
          for (final chunk in kenClearChunks(ids)) {
            final auraRows = await _client
                .from('profiles')
                .select('id, aura_id')
                .inFilter('id', chunk)
                .timeout(const Duration(seconds: 6));
            for (final r in auraRows as List) {
              auraById[(r as Map)['id'].toString()] =
                  r['aura_id']?.toString();
            }
          }
          if (closed) return;
          _auraCache.addAll(auraById);
          _auraFetchedAt = DateTime.now();
          emit(kenMergeAura(current ?? base, auraById));
        } catch (_) {
          // Kolòn aura_id poko la / offline: lis la rete nòmal.
        }
      }());
    }

    Future<void> refresh() async {
      if (closed) return;
      if (refreshing) {
        refreshAgain = true;
        return;
      }
      refreshing = true;
      try {
        if (isDirect) await _ensurePersistedLoaded(uid);
        if (closed) return;
        // Yon sèl RPC sèvè si SQL vag B a kouri: 1 requête, dènye
        // mesaj pa diskisyon (pa gen bug limit 400 la ankò).
        try {
          final rows = await _client.rpc('ken_summaries',
              params: {'p_kind': kind}).timeout(const Duration(seconds: 8));
          if (closed) return;
          final list = (rows as List)
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          final names = AuthService.instance.contactNamesNotifier.value;
          var summaries = [
            for (final row in list) _summaryFromRpcRow(row, names),
          ];
          // Aura (pwen 11): si RPC a retounen other_aura_id,
          // zewo SELECT. Sinon lis la emèt an premye epi SELECT
          // la kouri an background (pa janm bloke emisyon an).
          final needAura = isDirect && !kenRpcHasAuraColumn(list);
          if (needAura && _auraCache.isNotEmpty) {
            summaries = kenMergeAura(summaries, _auraCache);
          }
          sortSummaries(summaries);
          if (isDirect &&
              !shouldAcceptEmptySummaries(
                cacheCount: (current ?? _cachedSummaries)?.length ?? 0,
                serverCount: summaries.length,
                consecutiveEmpty: consecutiveEmpty,
              )) {
            consecutiveEmpty++;
            emit(current ?? _cachedSummaries!, persist: false, force: true);
            debounce?.cancel();
            debounce = Timer(const Duration(seconds: 3), () {
              if (!closed) unawaited(refresh());
            });
            return;
          }
          consecutiveEmpty = summaries.isEmpty ? consecutiveEmpty + 1 : 0;
          final firstSync = isDirect && !_summariesSynced;
          if (isDirect) _summariesSynced = true;
          emit(summaries, force: firstSync);
          if (needAura) fetchAuraInBackground(summaries);
          return;
        } catch (e) {
          // Offline/rezo fèb: kach la rete afiche, pa lanse 4 lòt
          // requête ki pral timeout youn apre lòt (lentè 30-45s).
          // Fallback la se sèlman si RPC a pa egziste sou sèvè a.
          if (isNetworkError(e)) rethrow;
        }
        final initial = await Future.wait<List<dynamic>>([
          _client
              .from('conversations')
              .select()
              .eq('kind', kind)
              .or('user_low.eq.$uid,user_high.eq.$uid')
              .order('last_message_at', ascending: false),
          // Paginé: san range, PostgREST plafone a 1000 liy epi
          // efasman ki depase yo te resisite nan aperçu a (pwen 14).
          () async {
            final all = <dynamic>[];
            const pageSize = 1000;
            for (var from = 0;; from += pageSize) {
              final rows = await _client
                  .from('message_deletions')
                  .select('message_id')
                  .eq('user_id', uid)
                  .order('message_id', ascending: true)
                  .range(from, from + pageSize - 1);
              all.addAll(rows);
              if (rows.length < pageSize) break;
            }
            return all;
          }(),
          _client
              .from('chat_settings')
              .select('conversation_id, archived, pinned, deleted_at')
              .eq('user_id', uid),
          _client
              .from('contacts')
              .select('contact_name, contact_phone')
              .eq('owner_id', uid),
        ]).timeout(const Duration(seconds: 15));
        if (closed) return;
        final conversations =
            initial[0].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        if (conversations.isEmpty) {
          if (isDirect &&
              !shouldAcceptEmptySummaries(
                cacheCount: (current ?? _cachedSummaries)?.length ?? 0,
                serverCount: 0,
                consecutiveEmpty: consecutiveEmpty,
              )) {
            consecutiveEmpty++;
            emit(current ?? _cachedSummaries!, persist: false, force: true);
            debounce?.cancel();
            debounce = Timer(const Duration(seconds: 3), () {
              if (!closed) unawaited(refresh());
            });
            return;
          }
          consecutiveEmpty++;
          final firstSync = isDirect && !_summariesSynced;
          if (isDirect) _summariesSynced = true;
          emit(const [], force: firstSync);
          return;
        }
        final deletionRows =
            initial[1].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final settingRows =
            initial[2].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final contactRows =
            initial[3].map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final convIds = conversations.map((c) => c['id'].toString()).toList();
        final otherIds = conversations
            .map(
              (c) => c['user_low'].toString() == uid
                  ? c['user_high'].toString()
                  : c['user_low'].toString(),
            )
            .toSet()
            .toList();
        // Pa clear(): yon repons pasyèl pa dwe efase efasman
        // lokal ki poko konfime yo (resirèksyon aperçu, pwen 14).
        _deletedForMeIds
            .addAll(deletionRows.map((r) => r['message_id'].toString()));
        final details = await Future.wait<List<dynamic>>([
          _client
              .from('messages')
              .select()
              .inFilter('conversation_id', convIds)
              .order('created_at', ascending: false)
              .limit(convIds.length * 30 < 400 ? 400 : convIds.length * 30),
          _client
              .from('profiles')
              .select('id, phone, photo_url')
              .inFilter('id', otherIds),
        ]).timeout(const Duration(seconds: 15));
        if (closed) return;
        // Aura fallback la an background apre emisyon an (pwen 11):
        // ansyen SELECT sekansyèl la te ajoute latans sou chak
        // refresh san RPC a.
        unawaited(AdminService.instance.loadAdminIds());
        final summaries = buildSummaries(
          conversationRows: conversations,
          messageRows: details[0]
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList(),
          deletedForMeIds: Set<String>.from(_deletedForMeIds),
          profilesById: {
            for (final p
                in details[1].map((e) => Map<String, dynamic>.from(e as Map)))
              p['id'].toString(): p,
          },
          myId: uid,
          settingsByConversation: {
            for (final s in settingRows) s['conversation_id'].toString(): s,
          },
          contactNamesByPhone: indexContactNamesByPhone(contactRows),
          adminIds: AdminService.instance.adminIdsNotifier.value,
        );
        final firstSync = isDirect && !_summariesSynced;
        if (isDirect) _summariesSynced = true;
        emit(summaries, force: firstSync);
        fetchAuraInBackground(summaries);
      } catch (error) {
        if (isDirect && !_summariesSynced) {
          _summariesRefreshFailed = true;
          final list = current ?? _cachedSummaries;
          if (!closed && list != null) emit(list, persist: false, force: true);
        }
        if (!closed && current == null) {
          await _ensurePersistedLoaded(uid);
          if (!closed && isDirect && _cachedSummaries != null) {
            emit(_cachedSummaries!, persist: false);
          } else if (!closed && current == null) {
            controller.addError(error);
          }
        }
      } finally {
        refreshing = false;
        if (refreshAgain && !closed) {
          refreshAgain = false;
          // Tann yon ti moman: rafale evènman yo kole nan yon sèl
          // refresh anplis, pa yon chèn refresh san fen.
          debounce?.cancel();
          debounce = Timer(const Duration(milliseconds: 600), () {
            if (!closed) unawaited(refresh());
          });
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

    void applyMessage(ChatMessage message) {
      if (_deletedForMeIds.contains(message.id)) return;
      if (message.deletedForEveryone && _deletedEveryoneIds.add(message.id)) {
        _persistSoon();
      }
      final list = current;
      if (list == null) {
        scheduleRefresh();
        return;
      }
      final next = applyMessageToSummaries(
        list,
        message,
        uid,
        countUnread: !_openConversationIds.contains(message.conversationId),
      );
      if (next == null) {
        // Nouvo diskisyon enkoni: yon refresh pou non/foto a.
        // Lis support la inyore diskisyon dirèk yo (evènman
        // conversations insert la rafrechi l pou nouvo support).
        if (isDirect && !_supportConvIds.contains(message.conversationId)) {
          scheduleRefresh();
        }
        return;
      }
      if (!identical(next, list)) emit(next);
    }

    void applyLocalChange() {
      // Aksyon lokal yo (markRead, achive...) mete _cachedSummaries
      // ajou anvan yo rele isit la: senkronize current la avè l.
      if (isDirect && _cachedSummaries != null) {
        current = _cachedSummaries;
      }
      final list = current;
      if (list != null && !closed) {
        final visible = _withPendingSummaries(list);
        if (lastEmitted == null ||
            !summariesVisiblyEqual(lastEmitted!, visible)) {
          lastEmitted = visible;
          controller.add(visible);
        }
      }
    }

    void onContactNames() {
      final list = current;
      if (list == null) return;
      final names = AuthService.instance.contactNamesNotifier.value;
      var changed = false;
      final next = [
        for (final s in list)
          () {
            final resolved = resolveContactDisplayName(
              savedContactName: names[s.otherPhone] ??
                  names[KmConfig.normalizePhone(s.otherPhone)],
              phone: s.otherPhone,
            );
            if (resolved != s.otherName) changed = true;
            return resolved == s.otherName
                ? s
                : s.copyWith(otherName: resolved);
          }(),
      ];
      if (changed) emit(next);
    }

    void onAdminIds() {
      final list = current;
      if (list == null) return;
      final admins = AdminService.instance.adminIdsNotifier.value;
      var changed = false;
      final next = [
        for (final s in list)
          () {
            final isAdmin = admins.contains(s.otherId);
            if (isAdmin != s.otherIsAdmin) changed = true;
            return isAdmin == s.otherIsAdmin
                ? s
                : s.copyWith(otherIsAdmin: isAdmin);
          }(),
      ];
      if (changed) emit(next);
    }

    controller = StreamController<List<ConversationSummary>>(
      onListen: () {
        if (current != null) {
          lastEmitted = _withPendingSummaries(current!);
          controller.add(lastEmitted!);
        } else if (isDirect) {
          unawaited(_ensurePersistedLoaded(uid).then((_) {
            if (!closed && current == null && _cachedSummaries != null) {
              emit(_cachedSummaries!, persist: false);
            }
            unawaited(flushPending());
          }));
        }
        if (isDirect) {
          _summaryRefreshCallbacks.add(scheduleRefresh);
          _summariesOnMessage = applyMessage;
          _summariesOnLocalChange = applyLocalChange;
        } else {
          _supportOnMessage = applyMessage;
          _supportOnLocalChange = applyLocalChange;
        }
        AuthService.instance.contactNamesNotifier.addListener(onContactNames);
        AdminService.instance.adminIdsNotifier.addListener(onAdminIds);
        unawaited(refresh());
        void attachChannel({required bool revive}) {
          channel = _client.channel(
            'ken-summaries-$kind-$uid-${DateTime.now().microsecondsSinceEpoch}',
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'messages',
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                final oldId = payload.oldRecord['id']?.toString();
                final list = current;
                if (list != null &&
                    oldId != null &&
                    list.any((s) => s.lastMessage?.id == oldId)) {
                  scheduleRefresh();
                }
                return;
              }
              final row = _asStringMap(payload.newRecord);
              if (row == null) return;
              try {
                applyMessage(ChatMessage.fromRow(row));
              } catch (_) {
                scheduleRefresh();
              }
            },
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversations',
            callback: (payload) {
              // Mizajou last_message_at la deja kouvri pa payload
              // mesaj la; sèlman nouvo/efase diskisyon mande refresh.
              if (payload.eventType != PostgresChangeEvent.update) {
                scheduleRefresh();
              }
            },
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'chat_settings',
            callback: (payload) {
              final row = _asStringMap(payload.newRecord);
              final list = current;
              if (row == null || list == null) return;
              if (row['user_id']?.toString() != uid) return;
              final convId = row['conversation_id']?.toString();
              final index = list.indexWhere((s) => s.conversationId == convId);
              if (index < 0) return;
              final deletedRaw = row['deleted_at']?.toString();
              final deletedAt = deletedRaw == null
                  ? null
                  : DateTime.tryParse(deletedRaw)?.toLocal();
              final next = List<ConversationSummary>.from(list);
              next[index] = list[index].copyWith(
                archived: row['archived'] == true,
                pinned: row['pinned'] == true,
                deleted: deletedAt != null &&
                    !list[index].lastMessageAt.isAfter(deletedAt),
              );
              sortSummaries(next);
              emit(next);
            },
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'message_deletions',
            callback: (payload) {
              final row = _asStringMap(payload.newRecord);
              final list = current;
              if (row == null || list == null) return;
              if (row['user_id']?.toString() != uid) return;
              final msgId = row['message_id']?.toString();
              if (msgId != null) {
                _deletedForMeIds.add(msgId);
                // Mizajou lokal imedya aperçu a; refresh la se
                // konfimasyon an silans sèlman.
                _applyDeletionToCachedSummaries(msgId, forEveryone: false);
                applyLocalChange();
                if (list.any((s) => s.lastMessage?.id == msgId)) {
                  scheduleRefresh();
                }
              }
            },
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'profiles',
            callback: (payload) {
              // Pwofil piblik chanje: foto a mete ajou
              // enstantaneman nan lis la, san refresh konplè.
              final row = _asStringMap(payload.newRecord);
              final list = current;
              if (row == null || list == null) return;
              final pid = row['id']?.toString();
              if (pid == null || !list.any((s) => s.otherId == pid)) return;
              emit([
                for (final s in list)
                  s.otherId == pid
                      ? s.copyWith(otherPhotoUrl: row['photo_url']?.toString())
                      : s,
              ]);
            },
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'contacts',
            callback: (_) {
              // Non yo mete ajou lokalman apati notifier a; si kontak
              // la chanje sou yon lòt aparèy, rafrechi non yo sèlman.
              unawaited(AuthService.instance
                  .loadContactNamesByPhone(force: true)
                  .then((_) => onContactNames()));
            },
          );
          var firstSubscribe = !revive;
          channel!.subscribe((status, _) {
            if (status != RealtimeSubscribeStatus.subscribed) {
              if (isDirect) _summariesChannelDead = true;
              return;
            }
            if (isDirect) _summariesChannelDead = false;
            if (firstSubscribe) {
              firstSubscribe = false;
            } else {
              // Rekoneksyon oswa re-kreyasyon apre lanmò silansye:
              // evènman ki pase yo pèdi, rafrechi lis la.
              scheduleRefresh();
            }
          });
        }

        attachChannel(revive: false);
        if (isDirect) {
          _summariesChannel = channel;
          _summariesChannelReviver = () {
            if (closed) return;
            final old = channel;
            if (old != null) unawaited(_client.removeChannel(old));
            attachChannel(revive: true);
            _summariesChannel = channel;
          };
        }
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        if (isDirect) {
          _summaryRefreshCallbacks.remove(scheduleRefresh);
          if (_summariesOnMessage == applyMessage) _summariesOnMessage = null;
          if (_summariesOnLocalChange == applyLocalChange) {
            _summariesOnLocalChange = null;
          }
        } else {
          if (_supportOnMessage == applyMessage) _supportOnMessage = null;
          if (_supportOnLocalChange == applyLocalChange) {
            _supportOnLocalChange = null;
          }
        }
        AuthService.instance.contactNamesNotifier
            .removeListener(onContactNames);
        AdminService.instance.adminIdsNotifier.removeListener(onAdminIds);
        final ch = channel;
        if (isDirect && _summariesChannel == ch) {
          _summariesChannel = null;
          _summariesChannelReviver = null;
          _summariesChannelDead = false;
        }
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  ConversationSummary _summaryFromRpcRow(
    Map<String, dynamic> row,
    Map<String, String> namesByPhone,
  ) {
    final phone = row['other_phone']?.toString() ?? '';
    final contactName = row['contact_name']?.toString();
    final lastRaw = row['last_message'];
    final last = lastRaw is Map
        ? ChatMessage.fromRow(Map<String, dynamic>.from(lastRaw))
        : null;
    final lastAtRaw = row['last_message_at']?.toString();
    final lastAt = last?.createdAt ??
        (lastAtRaw == null
            ? DateTime.now()
            : DateTime.parse(lastAtRaw).toLocal());
    final deletedRaw = row['deleted_at']?.toString();
    final deletedAt =
        deletedRaw == null ? null : DateTime.tryParse(deletedRaw)?.toLocal();
    final visibleLast =
        last != null && _deletedForMeIds.contains(last.id) ? null : last;
    return ConversationSummary(
      conversationId: row['conversation_id'].toString(),
      otherId: row['other_id'].toString(),
      otherName: resolveContactDisplayName(
        savedContactName: (contactName != null && contactName.isNotEmpty)
            ? contactName
            : namesByPhone[phone] ??
                namesByPhone[KmConfig.normalizePhone(phone)],
        phone: phone,
      ),
      otherPhone: phone,
      otherPhotoUrl: row['other_photo_url']?.toString(),
      otherAuraId: row['other_aura_id']?.toString(),
      lastMessage: visibleLast,
      unreadCount: visibleLast == null ? 0 : (row['unread_count'] as num?)?.toInt() ?? 0,
      lastMessageAt: lastAt,
      archived: row['archived'] == true,
      pinned: row['pinned'] == true,
      deleted: deletedAt != null && !lastAt.isAfter(deletedAt),
      otherIsAdmin: row['other_is_admin'] == true,
    );
  }

  /// Mesaj yon diskisyon an tan reyèl, ak reyaksyon yo,
  /// san mesaj mwen efase pou mwen yo. Yon sèl abònman pataje
  /// pa diskisyon; 60 dènye yo an premye, pi ansyen yo pa
  /// pajinasyon lè yo defile monte (loadOlderMessages).
  Stream<List<ChatMessage>> messagesStream(String conversationId) {
    final uid = myId;
    if (uid == null) return Stream.value(const []);
    _ensureCacheOwner(uid);
    return (_messagesShared.putIfAbsent(
      conversationId,
      () => SharedStream<List<ChatMessage>>(
        () => _messagesSource(uid, conversationId),
        onTeardown: () => _messagesShared.remove(conversationId),
      ),
    )).stream;
  }

  Stream<List<ChatMessage>> _messagesSource(
    String uid,
    String conversationId,
  ) {
    const pageSize = 60;
    late StreamController<List<ChatMessage>> controller;
    RealtimeChannel? channel;
    Timer? debounce;
    var closed = false;
    var loadingOlder = false;
    var refreshDone = false;

    final byId = <String, ChatMessage>{};
    final deletedIds = Set<String>.from(_deletedForMeIds);
    // Kilè chak mesaj vin konnen lokalman: yon refresh ki te
    // kòmanse ANVAN yon mesaj rive (realtime/broadcast pandan
    // siyal la ap ale/vini) pa dwe efase mesaj sa a paske
    // repons sèvè a pi vye pase li. Mesaj yo rete.
    final knownSince = <String, DateTime>{};

    void emitCurrent() {
      if (closed) return;
      // Senkronize ak ansanm global la: efasman ki fèt deyò
      // stream lan (clearConversation) pa janm resisite.
      deletedIds.addAll(_deletedForMeIds);
      byId.removeWhere((id, _) => deletedIds.contains(id));
      final merged = <String, ChatMessage>{
        for (final m in byId.values) m.id: m,
      };
      // Mesaj an atant + bul optimiste yo rete ak ti revèy la
      // jous sèvè a konfime yo (menm id a, pa gen doublon).
      for (final m in pendingFor(conversationId)) {
        merged.putIfAbsent(m.id, () => m);
      }
      final list = merged.values
          .where((m) => !deletedIds.contains(m.id))
          .toList()
        ..sort(compareChatMessages);
      _cachedMessagesByConv[conversationId] = limitCachedMessages(list);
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
        if (row['_reactions_update'] is List) {
          final msgId = row['id']?.toString();
          final msg = msgId == null ? null : byId[msgId];
          if (msg != null) {
            byId[msgId!] = msg.withReactions([
              for (final r in row['_reactions_update'] as List)
                if (r is List && r.length == 2)
                  (userId: r[0].toString(), emoji: r[1].toString()),
            ]);
            emitCurrent();
          }
          return;
        }
        final parsed = ChatMessage.fromRow(row);
        if (deletedIds.contains(parsed.id)) return;
        if (parsed.deletedForEveryone) {
          if (_deletedEveryoneIds.add(parsed.id)) _persistSoon();
          byId[parsed.id] = parsed;
          emitCurrent();
          return;
        }
        final existing = byId[parsed.id];
        if (existing == null) knownSince[parsed.id] = DateTime.now();
        byId[parsed.id] = existing == null
            ? parsed
            : parsed.withReactions(existing.reactions);
        emitCurrent();
      } catch (_) {}
    }

    /// Reyaksyon + efasman pou mesaj chaje yo sèlman (pa tout tab la).
    Future<
        ({
          Map<String, List<({String userId, String emoji})>> reactions,
          Set<String> deleted
        })> detailsFor(List<String> messageIds) async {
      if (messageIds.isEmpty) {
        return (
          reactions: <String, List<({String userId, String emoji})>>{},
          deleted: <String>{},
        );
      }
      // Timeout 10 segond: detay yo pa janm pandye mesaj yo
      // pou tout tan si rezo a koupe nan moman sa a.
      final res = await Future.wait<List<dynamic>>([
        _client
            .from('message_reactions')
            .select()
            .inFilter('message_id', messageIds),
        _client
            .from('message_deletions')
            .select('message_id')
            .eq('user_id', uid)
            .inFilter('message_id', messageIds),
      ]).timeout(const Duration(seconds: 10));
      final reactionsByMessage =
          <String, List<({String userId, String emoji})>>{};
      for (final raw in res[0]) {
        final row = raw as Map;
        reactionsByMessage
            .putIfAbsent(row['message_id'].toString(), () => [])
            .add((
          userId: row['user_id'].toString(),
          emoji: row['emoji'].toString(),
        ));
      }
      return (
        reactions: reactionsByMessage,
        deleted: res[1].map((r) => (r as Map)['message_id'].toString()).toSet(),
      );
    }

    Future<void> refresh() async {
      final refreshStartedAt = DateTime.now();
      try {
        final messageRows = await _client
            .from('messages')
            .select()
            .eq('conversation_id', conversationId)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .limit(pageSize)
            .timeout(const Duration(seconds: 15));
        if (closed) return;
        final rows = messageRows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        refreshDone = true;
        _hasMoreOlderByConv[conversationId] = rows.length >= pageSize;
        if (rows.isEmpty && byId.values.any((m) => !m.pending)) {
          // Sèvè a reponn vid alòske kach la gen mesaj afiche
          // (efasman di, glitch sesyon/RLS): mesaj yo rete, yo
          // pa ranplase pa vid/bul gri. Yon efasman pou tout
          // moun nòmal kite tras (tombstone), li pa bay lis vid.
          emitCurrent();
          return;
        }
        final fetchedIds = <String>{};
        DateTime? oldestFetched;
        // Mesaj yo emèt AN PREMYE, san tann reyaksyon/efasman yo:
        // bul yo parèt touswit, detay yo rantre apre an background.
        for (final row in rows.reversed) {
          final msg = ChatMessage.fromRow(row);
          if (msg.deletedForEveryone) _deletedEveryoneIds.add(msg.id);
          fetchedIds.add(msg.id);
          if (oldestFetched == null || msg.createdAt.isBefore(oldestFetched)) {
            oldestFetched = msg.createdAt;
          }
          if (deletedIds.contains(msg.id)) {
            byId.remove(msg.id);
            continue;
          }
          final existing = byId[msg.id];
          byId[msg.id] =
              existing == null ? msg : msg.withReactions(existing.reactions);
        }
        // Rekonsilye fenèt la: mesaj kach nan fenèt 60 yo ki pa
        // sou sèvè a ankò (efase pou tout moun) disparèt; sa ki
        // pi ansyen pase fenèt la rete (pajinasyon/kach).
        if (oldestFetched != null) {
          byId.removeWhere((id, m) {
            if (fetchedIds.contains(id) || m.pending) return false;
            if (m.createdAt.isBefore(oldestFetched!)) return false;
            // Mesaj ki rive pandan refresh sa a t ap kouri a
            // (siyal ale/vini): repons lan pa t ka wè l, li RETE.
            final known = knownSince[id];
            if (known != null && !known.isBefore(refreshStartedAt)) {
              return false;
            }
            return true;
          });
        }
        emitCurrent();
        // Detay yo apre: timeout 10 segond, echèk la pa retire
        // mesaj ki deja parèt yo.
        try {
          final details =
              await detailsFor(rows.map((r) => r['id'].toString()).toList());
          if (closed) return;
          deletedIds.addAll(details.deleted);
          _deletedForMeIds.addAll(details.deleted);
          for (final id in details.deleted) {
            byId.remove(id);
          }
          details.reactions.forEach((id, reactions) {
            final msg = byId[id];
            if (msg != null) byId[id] = msg.withReactions(reactions);
          });
          emitCurrent();
        } catch (error) {
          logError('messageDetails', error);
        }
      } catch (error) {
        logError('messagesRefresh', error);
        if (closed) return;
        // San net: mesaj kach yo rete afiche, erè a pa efase
        // ekran an ni li pa bay ekran erè a si kach la gen mesaj.
        await _ensurePersistedLoaded(uid);
        if (closed) return;
        final cached = _cachedMessagesByConv[conversationId];
        if (cached != null) {
          for (final m in cached) {
            if (!m.pending && !deletedIds.contains(m.id)) {
              byId.putIfAbsent(m.id, () => m);
            }
          }
        }
        if (byId.isNotEmpty || cached != null) {
          emitCurrent();
        } else {
          controller.addError(error);
        }
      }
    }

    Future<bool> loadOlder() async {
      if (closed || loadingOlder) {
        return _hasMoreOlderByConv[conversationId] ?? false;
      }
      final sorted = byId.values.toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (sorted.isEmpty) return false;
      loadingOlder = true;
      try {
        final oldest = sorted.first;
        final iso = oldest.createdAt.toUtc().toIso8601String();
        final messageRows = await _client
            .from('messages')
            .select()
            .eq('conversation_id', conversationId)
            .or('created_at.lt.$iso,and(created_at.eq.$iso,id.lt.${oldest.id})')
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .limit(pageSize)
            .timeout(const Duration(seconds: 15));
        if (closed) return false;
        final rows = messageRows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _hasMoreOlderByConv[conversationId] = rows.length >= pageSize;
        // Detay yo ak timeout; si yo echwe, mesaj yo antre kanmenm.
        var reactions = const <String, List<({String userId, String emoji})>>{};
        try {
          final details =
              await detailsFor(rows.map((r) => r['id'].toString()).toList());
          if (closed) return false;
          deletedIds.addAll(details.deleted);
          reactions = details.reactions;
        } catch (error) {
          logError('messageDetailsOlder', error);
        }
        for (final row in rows) {
          final msg = ChatMessage.fromRow(row);
          if (deletedIds.contains(msg.id)) continue;
          byId.putIfAbsent(
            msg.id,
            () => msg.withReactions(reactions[msg.id] ?? const []),
          );
        }
        emitCurrent();
        return _hasMoreOlderByConv[conversationId] ?? false;
      } catch (_) {
        return _hasMoreOlderByConv[conversationId] ?? false;
      } finally {
        loadingOlder = false;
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
        _openConversationIds.add(conversationId);
        _olderLoaders[conversationId] = loadOlder;
        _chatResyncCallbacks[conversationId] = scheduleRefresh;
        final cached = _cachedMessagesByConv[conversationId];
        if (cached != null && cached.isNotEmpty) {
          for (final m in cached) {
            if (!m.pending && !deletedIds.contains(m.id)) byId[m.id] = m;
          }
          _hasMoreOlderByConv[conversationId] = cached.length >= pageSize;
          controller.add(
            cached.where((m) => !deletedIds.contains(m.id)).toList()
              ..sort(compareChatMessages),
          );
        }
        // Kach disk la (pa user_id + conversation_id) chaje anvan
        // rezo a reponn: si memwa a te vid (pre-chajman demaraj la
        // poko fini), mesaj sere yo fizyone pa id epi yo parèt
        // touswit, san tann refresh la ni bul gri. Apre premye
        // refresh sèvè a, kach la pa re-emèt (lis la pa sote).
        unawaited(
          _ensurePersistedLoaded(uid).then((_) {
            if (closed) return;
            if (!refreshDone) {
              final persisted = _cachedMessagesByConv[conversationId];
              if (persisted != null) {
                var changed = false;
                for (final m in persisted) {
                  if (!m.pending &&
                      !deletedIds.contains(m.id) &&
                      !byId.containsKey(m.id)) {
                    byId[m.id] = m;
                    changed = true;
                  }
                }
                if (changed || (byId.isEmpty && persisted.isEmpty)) {
                  emitCurrent();
                }
              }
            }
            unawaited(flushPending());
          }),
        );
        _localMessageReceivers
            .putIfAbsent(conversationId, () => {})
            .add(mergeMessageRow);

        unawaited(refresh());

        channel = _client.channel(
          'ken-messages-$conversationId-${DateTime.now().microsecondsSinceEpoch}',
        );
        _chatBroadcastChannels[conversationId] = channel!;

        channel!.onBroadcast(
          event: 'chat-msg',
          callback: (raw) {
            if (closed) return;
            final data = _asStringMap(raw['payload']) ?? _asStringMap(raw);
            if (data != null) mergeMessageRow(data);
          },
        );

        for (final event in const [
          PostgresChangeEvent.insert,
          PostgresChangeEvent.update,
        ]) {
          channel!.onPostgresChanges(
            event: event,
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
        }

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
              return;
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
              return;
            }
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
                _deletedForMeIds.add(msgId);
                _persistSoon();
                byId.remove(msgId);
                emitCurrent();
              }
            }
          },
        );

        var firstSubscribe = true;
        channel!.subscribe((status, _) {
          if (status != RealtimeSubscribeStatus.subscribed) return;
          if (firstSubscribe) {
            firstSubscribe = false;
          } else {
            // Rekoneksyon: mesaj ki pase pandan koupe a resinkronize.
            scheduleRefresh();
          }
        });
      },
      onCancel: () {
        closed = true;
        debounce?.cancel();
        _openConversationIds.remove(conversationId);
        _olderLoaders.remove(conversationId);
        _chatResyncCallbacks.remove(conversationId);
        _localMessageReceivers[conversationId]?.remove(mergeMessageRow);
        if (_localMessageReceivers[conversationId]?.isEmpty ?? false) {
          _localMessageReceivers.remove(conversationId);
        }
        final ch = channel;
        if (ch != null) {
          if (identical(_chatBroadcastChannels[conversationId], ch)) {
            _chatBroadcastChannels.remove(conversationId);
          }
          unawaited(_client.removeChannel(ch));
        }
      },
    );
    return controller.stream;
  }

  // --------------------------------------------------------------------------
  // Voye mesaj
  // --------------------------------------------------------------------------
  /// Limit gwosè upload yo: san plugin transkodaj lou, yon videyo
  /// 200 MB pa dwe monte antye pou 15 segond. Pi gwo pase limit
  /// la = erè klè anvan upload la kòmanse (pa apre minit tann).
  static const int maxVideoBytes = 25 * 1024 * 1024;
  static const int maxPhotoBytes = 10 * 1024 * 1024;

  /// Voye tèks: bul la parèt TOUSWIT (ti revèy), sèvè a konfime
  /// an background ak menm UUID a. San net / rezo fèb: li rete an
  /// atant epi li pati otomatikman; refi sèvè a = bul « pa voye ».
  Future<void> sendText(
    String conversationId,
    String body, {
    String? replyToId,
    String? statusId,
    String? statusKind,
    String? statusText,
    String? statusMediaUrl,
    String? statusOwnerId,
    String? messageId,
    bool forwarded = false,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final id = messageId ?? _newMessageId();
    if (_pendingMessages.any((m) => m.id == id)) {
      unawaited(flushPending());
      return;
    }
    final message = ChatMessage(
      id: id,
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
      forwarded: forwarded,
      expiresAt:
          EphemeralService.instance.expiresAtForNewMessage(conversationId),
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Mesaj kat Moments yo (grate, lèt, pwomès, lis): MENM lojik
  /// ak tout mesaj yo — bul la parèt touswit ak ti revèy la,
  /// li rete nan kach la si siyal la ale, epi li pati
  /// otomatikman lè siyal la tounen. Pa janm disparèt.
  Future<void> sendKindMessage(
    String conversationId, {
    required String kind,
    required String body,
    String? mediaUrl,
    List<int>? mediaBytes,
    String? mediaExtension,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final id = _newMessageId();
    String? localPath;
    if (mediaBytes != null && mediaBytes.isNotEmpty) {
      localPath = await _savePendingMediaFile(
          id, mediaExtension ?? 'jpg', mediaBytes);
    }
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: uid,
      kind: kind,
      body: body,
      mediaUrl: mediaUrl,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
      localMediaPath: localPath,
      mediaExtension: mediaExtension,
      expiresAt:
          EphemeralService.instance.expiresAtForNewMessage(conversationId),
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Sove medya an atant la sou telefòn lan (dosye prive app la)
  /// pou l pa pèdi si app la fèmen / san net. Retounen chemen an,
  /// oswa null si ekriti a echwe (bytes yo rete an memwa).
  Future<String?> _savePendingMediaFile(
    String messageId,
    String extension,
    List<int> bytes,
  ) async {
    try {
      final dir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${dir.path}/pending_media');
      await mediaDir.create(recursive: true);
      final file = File('${mediaDir.path}/$messageId.$extension');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      _pendingMediaBytes[messageId] = bytes;
      return null;
    }
  }

  Future<void> _sendMedia(
    String conversationId, {
    required String kind,
    required List<int> bytes,
    required String extension,
    required String body,
    required int mediaStartMs,
    required int durationMs,
    String? replyToId,
    String? localMediaPath,
    bool viewOnce = false,
    bool forwarded = false,
    String? mediaUrl,
    String? forwardSourceRef,
    String? forwardSourceId,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final id = _newMessageId();
    // Kopi prive a se sous la (fichye picker a ka disparèt); si
    // kopi a echwe, chemen picker a rete kòm rezèv afichaj.
    final localPath = bytes.isEmpty
        ? localMediaPath
        : await _savePendingMediaFile(id, extension, bytes) ?? localMediaPath;
    // Offline Media: vokal/videyo pa mwen kopye nan kach lokal
    // la (user_id + message_id) kou l voye, pou l jwe san net
    // menm apre pending la fin pati epi fichye tanporè a efase.
    if ((kind == 'voice' || kind == 'video') && bytes.isNotEmpty) {
      await OfflineMediaCache.instance
          .putBytes(uid, kind, id, bytes, extension: extension);
    }
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: uid,
      kind: kind,
      body: body.trim(),
      mediaUrl: mediaUrl,
      mediaStartMs: mediaStartMs,
      durationMs: durationMs,
      replyToId: replyToId,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
      localMediaPath: localPath,
      mediaExtension: extension,
      viewOnce: viewOnce,
      forwarded: forwarded,
      forwardSourceRef: forwardSourceRef,
      forwardSourceId: forwardSourceId,
      expiresAt:
          EphemeralService.instance.expiresAtForNewMessage(conversationId),
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  Future<String> _uploadMedia(
    List<int> bytes,
    String extension,
    String contentType, {
    String? messageId,
    String? conversationId,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final path = '$uid/${messageId ?? _newMessageId()}.$extension';
    return R2MediaService.instance.uploadBytes(
      kind: 'chat',
      key: 'chat/$path',
      bytes: bytes,
      contentType: contentType,
      conversationId: conversationId,
    );
  }

  Future<void> sendPhoto(
    String conversationId, {
    required List<int> bytes,
    required String extension,
    required String caption,
    String? replyToId,
    String? localMediaPath,
    bool viewOnce = false,
  }) async {
    if (bytes.length > maxPhotoBytes) {
      throw const FormatException('photoTooLarge');
    }
    await _sendMedia(
      conversationId,
      kind: 'photo',
      bytes: bytes,
      extension: extension,
      body: caption,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: replyToId,
      localMediaPath: localMediaPath,
      viewOnce: viewOnce,
    );
  }

  Future<void> sendVideo(
    String conversationId, {
    required List<int> bytes,
    required String extension,
    required String caption,
    required int startMs,
    String? replyToId,
    String? localMediaPath,
    bool viewOnce = false,
  }) async {
    if (bytes.length > maxVideoBytes) {
      throw const FormatException('videoTooLarge');
    }
    await _sendMedia(
      conversationId,
      kind: 'video',
      bytes: bytes,
      extension: extension,
      body: caption,
      mediaStartMs: startMs,
      durationMs: 15000,
      replyToId: replyToId,
      localMediaPath: localMediaPath,
      viewOnce: viewOnce,
    );
  }

  /// Videyo apati fichye a (vag 2): kopi prive a fèt fichye-a-
  /// fichye san RAM, gwosè a li sou disk la, bul la parèt
  /// touswit ak localMediaPath la.
  Future<void> sendVideoFile(
    String conversationId, {
    required String filePath,
    required String extension,
    required String caption,
    required int startMs,
    String? replyToId,
    bool viewOnce = false,
  }) async {
    final source = File(filePath);
    final length = await source.length();
    // Sous la ka gwo: li konprese sou telefòn lan anvan
    // upload (anviwon 2-3 MB sou sèvè a). Limit sous la
    // pwoteje depo telefòn lan sèlman.
    if (length > KenVideoCompressor.maxSourceBytes) {
      throw const FormatException('videoTooLarge');
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final id = _newMessageId();
    String? localPath;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final mediaDir = Directory('${dir.path}/pending_media');
      await mediaDir.create(recursive: true);
      final copy = File('${mediaDir.path}/$id.$extension');
      await source.copy(copy.path);
      localPath = copy.path;
    } catch (_) {
      localPath = filePath;
    }
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: uid,
      kind: 'video',
      body: caption.trim(),
      mediaUrl: null,
      mediaStartMs: startMs,
      durationMs: 15000,
      replyToId: replyToId,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
      localMediaPath: localPath,
      mediaExtension: extension,
      viewOnce: viewOnce,
    );
    await OfflineMediaCache.instance
        .putFile(uid, 'video', id, File(localPath), extension: extension);
    _queuePending(message);
    unawaited(flushPending());
  }

  Future<String> _uploadMediaFile(
    File file,
    String extension,
    String contentType, {
    String? messageId,
    String? conversationId,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final path = '$uid/${messageId ?? _newMessageId()}.$extension';
    return R2MediaService.instance.uploadFile(
      kind: 'chat',
      key: 'chat/$path',
      file: file,
      contentType: contentType,
      conversationId: conversationId,
    );
  }

  Future<void> sendVoice(
    String conversationId, {
    required List<int> bytes,
    required int durationMs,
    String? replyToId,
    bool viewOnce = false,
  }) =>
      _sendMedia(
        conversationId,
        kind: 'voice',
        bytes: bytes,
        extension: 'm4a',
        body: '',
        mediaStartMs: 0,
        durationMs: durationMs,
        replyToId: replyToId,
        viewOnce: viewOnce,
      );

  /// Pwen 3: voye yon kat kontak (non + nimewo + foto pwofil).
  Future<void> sendContact(
    String conversationId, {
    required String name,
    required String phone,
    String? photoUrl,
    String? profileId,
    bool forwarded = false,
  }) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final message = ChatMessage(
      id: _newMessageId(),
      conversationId: conversationId,
      senderId: uid,
      kind: 'contact',
      forwarded: forwarded,
      body: encodeContactCard(name: name, phone: phone, profileId: profileId),
      mediaUrl: photoUrl,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Vag 1 #15: voye yon pozisyon fiks. Body JSON selman
  /// (location_message.dart), okenn medya/upload: menm chemen
  /// an atant ak teks la (ti revey, pati otomatikman san net).
  Future<void> sendLocation(
    String conversationId, {
    required double lat,
    required double lng,
    double accuracy = 0,
    String? replyToId,
    bool forwarded = false,
  }) async {
    if (!validCoordinates(lat, lng)) {
      throw StateError(AppSettings.instance.t('locationFailed'));
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final message = ChatMessage(
      id: _newMessageId(),
      conversationId: conversationId,
      senderId: uid,
      kind: locationKind,
      body: encodeLocationPayload(
        LocationPayload(lat: lat, lng: lng, accuracy: accuracy),
      ),
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: replyToId,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
      forwarded: forwarded,
      expiresAt:
          EphemeralService.instance.expiresAtForNewMessage(conversationId),
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Vag 1 #15: voye mesaj pozisyon an direk la. Liy
  /// live_locations la deja kreye pa LiveLocationService;
  /// isit la se mesaj la selman (liveId + expiresAt nan body a).
  Future<void> sendLiveLocation(
    String conversationId, {
    required String liveId,
    required double lat,
    required double lng,
    double accuracy = 0,
    required DateTime expiresAt,
  }) async {
    if (!validCoordinates(lat, lng) || liveId.isEmpty) {
      throw StateError(AppSettings.instance.t('locationFailed'));
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final message = ChatMessage(
      id: _newMessageId(),
      conversationId: conversationId,
      senderId: uid,
      kind: liveLocationKind,
      body: encodeLocationPayload(
        LocationPayload(
          lat: lat,
          lng: lng,
          accuracy: accuracy,
          liveId: liveId,
          expiresAt: expiresAt,
        ),
      ),
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Pwen 7: voye yon dokiman, limit 10 Mo (body = non fichye a).
  Future<void> sendDocument(
    String conversationId, {
    required List<int> bytes,
    required String fileName,
    required String extension,
    String? localMediaPath,
  }) async {
    if (!documentWithinLimit(bytes.length)) {
      throw const FormatException('documentTooLarge');
    }
    await _sendMedia(
      conversationId,
      kind: 'document',
      bytes: bytes,
      extension: extension.toLowerCase(),
      body: fileName,
      mediaStartMs: 0,
      durationMs: bytes.length,
      localMediaPath: localMediaPath,
    );
  }

  /// Pwen 5+6: transfere yon mesaj bay yon lot diskisyon.
  /// Medya a RE-UPLOAD kòm kopi mare ak nouvo diskisyon an
  /// (flush pending la telechaje orijinal la epi monte kopi a):
  /// ansyen ref R2 a mare ak ansyen diskisyon an, nouvo moun
  /// lan te resevwa 403 epi medya a te kraze bò kote l.
  /// Limit onèt: kopi a bezwen net (oswa kach lokal la) nan
  /// moman flush la; san net li rete an atant ak ti revèy la,
  /// li pati lè net la tounen — pa janm bul kraze an silans.
  /// We-yon-sel-fwa pa transfere: kontni an dwe disparèt.
  Future<void> forwardMessage(
      ChatMessage message, String conversationId) async {
    if (message.deletedForEveryone || message.viewOnce || message.pending) {
      throw StateError(AppSettings.instance.t('error'));
    }
    switch (message.kind) {
      case 'text':
        await sendText(conversationId, message.body, forwarded: true);
      case 'contact':
        final card = decodeContactCard(message.body);
        if (card == null) throw StateError(AppSettings.instance.t('error'));
        await sendContact(conversationId,
            name: card.name,
            phone: card.phone,
            photoUrl: message.mediaUrl,
            profileId: card.profileId,
            forwarded: true);
      case 'location':
      case 'live_location':
        // Pozisyon fiks la transfere jan l ye a. Yon live pa
        // transfere an direk bay yon lot moun: se snapshot fiks
        // denye pozisyon konnen an ki pati (liveId/expiresAt retire).
        final payload = decodeLocationPayload(message.body);
        if (payload == null) {
          throw StateError(AppSettings.instance.t('error'));
        }
        final snapshot = payload.asFixedSnapshot();
        await sendLocation(
          conversationId,
          lat: snapshot.lat,
          lng: snapshot.lng,
          accuracy: snapshot.accuracy,
          forwarded: true,
        );
      case 'photo':
      case 'video':
      case 'voice':
      case 'document':
        // Medya san ref (ekspire/lokal sèlman): erè klè ANVAN
        // bul pending la kreye, pa bul « pa voye » apre.
        if (message.mediaUrl == null || message.mediaUrl!.isEmpty) {
          throw StateError(AppSettings.instance.t('mediaNotFound'));
        }
        await _sendMedia(
          conversationId,
          kind: message.kind,
          bytes: const [],
          extension: message.mediaExtension ??
              (message.kind == 'photo'
                  ? 'jpg'
                  : message.kind == 'video'
                      ? 'mp4'
                      : message.kind == 'voice'
                          ? 'm4a'
                          : 'bin'),
          body: message.body,
          mediaStartMs: message.mediaStartMs,
          durationMs: message.durationMs,
          forwarded: true,
          // Afichaj lokal moun k ap transfere a; flush la
          // ranplase l ak kopi nouvo diskisyon an (pwen 6).
          mediaUrl: message.mediaUrl,
          forwardSourceRef: message.mediaUrl,
          forwardSourceId: message.id,
        );
      default:
        throw StateError(AppSettings.instance.t('error'));
    }
  }

  /// Efase fichye we-yon-sel-fwa a apre lekti a (pa gen orfelen).
  Future<void> deleteViewOnceMedia(String url) async {
    if (R2MediaService.isRef(url)) {
      await R2MediaService.instance.deleteRef(url);
      return;
    }
    if (!url.contains('/chat-media/')) return;
    try {
      final path = url.split('/chat-media/').last.split('?').first;
      await _client.storage.from('chat-media').remove([path]);
    } catch (e) {
      logError('viewOnceDeleteMedia', e);
    }
  }

  /// Pwen 4: mesaj apel manke nan diskisyon an. Id a se id apel
  /// la menm: yon sel mesaj, zewo doublon menm si de chemen rele l.
  Future<void> sendMissedCall({
    required String otherId,
    required bool video,
    String? callId,
  }) async {
    final uid = myId;
    if (uid == null) return;
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    final id = isUuid(callId) ? callId! : _newMessageId();
    if (_pendingMessages.any((m) => m.id == id)) return;
    final conversationId = await conversationWith(otherId);
    final cached = _cachedMessagesByConv[conversationId] ?? const [];
    if (cached.any((m) => m.id == id)) return;
    final message = ChatMessage(
      id: id,
      conversationId: conversationId,
      senderId: uid,
      kind: 'missed_call',
      body: encodeMissedCall(video),
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime.now(),
      pending: true,
    );
    _queuePending(message);
    unawaited(flushPending());
  }

  /// Pwen 9: louvri yon we-yon-sel-fwa. RPC sèvè a make l louvri
  /// epi retounen URL la yon sèl fwa; apre sa kontni an disparèt
  /// (sèvè a efase medya a). Retounen URL la oswa null si deja louvri.
  Future<String?> openViewOnce(ChatMessage message) async {
    if (!message.viewOnce || message.isViewOnceOpened) return null;
    final result = await _client.rpc(
      'open_view_once',
      params: {'p_message_id': message.id},
    ).timeout(const Duration(seconds: 15));
    final url = result?.toString();
    _chatResyncCallbacks[message.conversationId]?.call();
    if (url == null || url.isEmpty || url == 'null') return null;
    return url;
  }

  // --------------------------------------------------------------------------
  // Tik, reyaksyon, efase
  // --------------------------------------------------------------------------

  /// Delivered an pakè: yon rafale mesaj = yon sèl RPC apre
  /// 700 ms silans, pa yon RPC pa mesaj. Tik la rete onèt.
  void _scheduleMarkDelivered(String conversationId) {
    _deliveredTimers[conversationId]?.cancel();
    _deliveredTimers[conversationId] =
        Timer(const Duration(milliseconds: 700), () {
      _deliveredTimers.remove(conversationId);
      unawaited(markDelivered(conversationId));
    });
  }

  Future<void> markDelivered(String conversationId) async {
    try {
      await _client.rpc('mark_messages_delivered', params: {
        'conv': conversationId
      }).timeout(const Duration(seconds: 10));
    } catch (_) {
      // Tik la pa bloke mesaj yo.
    }
  }

  /// Make li yon sèl fwa pa dènye mesaj non-li a; sou echèk, tann
  /// 10 segond anvan re-esè a (pa gen bouk RPC nan build la).
  /// Badj non-li a disparèt lokalman touswit, san refresh lis la;
  /// sou echèk sèvè, refresh la remete verite a.
  Future<void> markRead(String conversationId, {String? upToMessageId}) async {
    // Pwen 8: konfimasyon lekti koupe = okenn tik ble voye.
    if (AuthService.instance.settings['privacy_read_receipts'] == false) {
      return;
    }
    if (upToMessageId != null &&
        _markReadDoneFor[conversationId] == upToMessageId) {
      return;
    }
    final failedAt = _markReadFailedAt[conversationId];
    if (failedAt != null &&
        DateTime.now().difference(failedAt) < const Duration(seconds: 10)) {
      return;
    }
    if (_markingReadConvs.contains(conversationId)) return;
    _markingReadConvs.add(conversationId);
    if (upToMessageId != null) {
      _markReadDoneFor[conversationId] = upToMessageId;
    }
    final summaries = _cachedSummaries;
    if (summaries != null) {
      final index =
          summaries.indexWhere((s) => s.conversationId == conversationId);
      if (index >= 0 && summaries[index].unreadCount != 0) {
        final next = List<ConversationSummary>.from(summaries);
        next[index] = summaries[index].copyWith(unreadCount: 0);
        _cachedSummaries = next;
        _summariesOnLocalChange?.call();
        _persistSoon();
      }
    }
    try {
      await _client.rpc('mark_messages_read', params: {
        'conv': conversationId
      }).timeout(const Duration(seconds: 10));
      _markReadFailedAt.remove(conversationId);
    } catch (_) {
      _markReadFailedAt[conversationId] = DateTime.now();
      if (upToMessageId != null &&
          _markReadDoneFor[conversationId] == upToMessageId) {
        _markReadDoneFor.remove(conversationId);
      }
      _notifySummaryWatchers();
    } finally {
      _markingReadConvs.remove(conversationId);
    }
  }

  // ------------------------------------------------------------------
  // Aksyon chat offline (Vag 1): reyaksyon/edit/delete/block
  // pase pa OfflineActions ak eta ABSOLI (janm toggle), optimis
  // lokal touswit, flush lè net la la. San net yo rete nan file
  // pèsistan an epi yo pati otomatikman lè siyal la tounen.
  // ------------------------------------------------------------------
  bool _offlineChatActionsRegistered = false;

  void _registerOfflineChatActions() {
    if (_offlineChatActionsRegistered) return;
    _offlineChatActionsRegistered = true;
    final actions = OfflineActions.instance;
    actions.register('reaction', (payload) async {
      final uid = _actionOwner(payload);
      final messageId = payload['message_id'].toString();
      final emoji = payload['emoji']?.toString();
      if (emoji == null || emoji.isEmpty) {
        await _client
            .from('message_reactions')
            .delete()
            .eq('message_id', messageId)
            .eq('user_id', uid)
            .timeout(const Duration(seconds: 15));
      } else {
        await _client.from('message_reactions').upsert({
          'message_id': messageId,
          'conversation_id': payload['conversation_id'].toString(),
          'user_id': uid,
          'emoji': emoji,
        }, onConflict: 'message_id,user_id').timeout(
            const Duration(seconds: 15));
      }
    });
    actions.register('edit', (payload) async {
      _actionOwner(payload);
      final messageId = payload['message_id'].toString();
      final body = payload['body'].toString();
      final result = await _client.rpc(
        'edit_message',
        params: {'p_message_id': messageId, 'p_body': body},
      ).timeout(const Duration(seconds: 15));
      Map<String, dynamic>? row;
      if (result is Map) {
        row = Map<String, dynamic>.from(result);
      } else if (result is List && result.isNotEmpty && result.first is Map) {
        row = Map<String, dynamic>.from(result.first as Map);
      }
      final convId = payload['conversation_id'].toString();
      if (row != null) {
        final parsed = ChatMessage.fromRow(row);
        final cached = _cachedMessagesByConv[convId];
        if (cached != null) {
          _cachedMessagesByConv[convId] = [
            for (final m in cached)
              m.id == messageId ? parsed.withReactions(m.reactions) : m,
          ];
        }
        _deliverLocalMessageRow(convId, row);
        persistNow();
        _notifySummaryWatchers();
      }
    });
    actions.register('delete_me', (payload) async {
      final uid = _actionOwner(payload);
      final messageId = payload['message_id'].toString();
      final rows = await _client
          .from('message_deletions')
          .upsert({
            'message_id': messageId,
            'conversation_id': payload['conversation_id'].toString(),
            'user_id': uid,
          }, onConflict: 'message_id,user_id', ignoreDuplicates: true)
          .select()
          .timeout(const Duration(seconds: 15));
      // ignoreDuplicates: 0 liy retounen ka vle di liy la te
      // deja la (retry) — verifye prezans lan apa.
      if (rows.isEmpty) {
        final kept = await _client
            .from('message_deletions')
            .select('message_id')
            .eq('user_id', uid)
            .eq('message_id', messageId)
            .limit(1)
            .timeout(const Duration(seconds: 15));
        if (kept.isEmpty) {
          throw const OfflineActionRefusal('delete_me 0 rows');
        }
      }
      _deletedForMeIds.add(messageId);
      persistNow();
    });
    actions.register('delete_everyone', (payload) async {
      _actionOwner(payload);
      final messageId = payload['message_id'].toString();
      final result = await _client.rpc(
        'delete_message_for_everyone',
        params: {'p_message_id': messageId},
      ).timeout(const Duration(seconds: 15));
      final mediaUrl = result?.toString();
      final url = (mediaUrl != null &&
              mediaUrl.isNotEmpty &&
              mediaUrl != 'null')
          ? mediaUrl
          : payload['media_url']?.toString();
      if (url != null && R2MediaService.isRef(url)) {
        await R2MediaService.instance.deleteRef(url);
      } else if (url != null && url.contains('/chat-media/')) {
        try {
          final path = url.split('/chat-media/').last.split('?').first;
          await _client.storage.from('chat-media').remove([path]);
        } catch (e) {
          logError('deleteForEveryoneMedia', e);
        }
      }
    });
    actions.register('block', (payload) async {
      final uid = _actionOwner(payload);
      final otherId = payload['other_id'].toString();
      final blocked = payload['blocked'] == true;
      if (blocked) {
        final rows = await _client
            .from('chat_blocks')
            .upsert({
              'blocker_id': uid,
              'blocked_id': otherId,
            }, onConflict: 'blocker_id,blocked_id')
            .select()
            .timeout(const Duration(seconds: 15));
        if (rows.isEmpty) {
          throw const OfflineActionRefusal('block 0 rows');
        }
      } else {
        await _client
            .from('chat_blocks')
            .delete()
            .eq('blocker_id', uid)
            .eq('blocked_id', otherId)
            .timeout(const Duration(seconds: 15));
        // 0 liy = deja debloke (eta absoli a rive): siksè.
      }
      _cachedBlockedByOther[otherId] = blocked;
      _persistSoon();
    });
  }

  String _actionOwner(Map<String, dynamic> payload) {
    final uid = myId;
    if (uid == null || payload['owner_id']?.toString() != uid) {
      throw const OfflineActionDeferred('owner mismatch');
    }
    return uid;
  }

  Future<void> _enqueueChatAction(
    String uid,
    String type,
    String key,
    Map<String, dynamic> payload,
  ) async {
    _registerOfflineChatActions();
    await OfflineActions.instance.enqueue(
      ownerId: uid,
      type: type,
      key: key,
      payload: {'owner_id': uid, ...payload},
    );
    unawaited(OfflineActions.instance.flush(uid));
  }

  /// Reyaji ak yon emoji; menm emoji a ankò retire reyaksyon an.
  /// Bul la mete ajou optimisteman; eta ABSOLI a (emoji oswa
  /// null) pase pa OfflineActions: san net li rete nan file a,
  /// retry a pa janm toggle an kontrè (Vag 1).
  Future<void> toggleReaction(ChatMessage message, String emoji) async {
    if (message.deletedForEveryone) return;
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final mine = message.reactions.where((r) => r.userId == uid).toList();
    final removing = mine.isNotEmpty && mine.first.emoji == emoji;
    final nextReactions = [
      for (final r in message.reactions)
        if (r.userId != uid) r,
      if (!removing) (userId: uid, emoji: emoji),
    ];
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb
          in List<void Function(Map<String, dynamic>)>.from(receivers)) {
        cb({
          'id': message.id,
          '_reactions_update': [
            for (final r in nextReactions) [r.userId, r.emoji],
          ],
        });
      }
    }
    await _enqueueChatAction(uid, 'reaction', 'reaction:${message.id}', {
      'message_id': message.id,
      'conversation_id': message.conversationId,
      'emoji': removing ? null : emoji,
    });
  }

  /// Mizajou aperçu lis la touswit lè yon mesaj efase, anvan
  /// kach la sove: pou tout moun = tras la; pou mwen = mesaj
  /// anvan an apati kach mesaj yo, oswa anyen si pa genyen.
  void _applyDeletionToCachedSummaries(
    String messageId, {
    required bool forEveryone,
    ChatMessage? tombstone,
  }) {
    final summaries = _cachedSummaries;
    if (summaries == null) return;
    final index = summaries.indexWhere((s) => s.lastMessage?.id == messageId);
    if (index < 0) return;
    final summary = summaries[index];
    final next = List<ConversationSummary>.from(summaries);
    if (forEveryone) {
      final last = summary.lastMessage!;
      var unread = summary.unreadCount;
      if (last.senderId != myId && last.readAt == null && unread > 0) {
        unread -= 1;
      }
      next[index] = summary.copyWith(
        lastMessage: tombstone ?? last.tombstone(),
        unreadCount: unread,
      );
    } else {
      final cached = _cachedMessagesByConv[summary.conversationId] ??
          const <ChatMessage>[];
      final previous = cached
          .where((m) => m.id != messageId && !_deletedForMeIds.contains(m.id))
          .toList()
        ..sort(compareChatMessages);
      next[index] = previous.isEmpty
          ? summary.withoutLastMessage()
          : summary.withLastMessage(previous.last);
    }
    sortSummaries(next);
    _cachedSummaries = next;
  }

  void _removeMessageLocally(
    ChatMessage message, {
    bool forEveryone = false,
  }) {
    if (forEveryone) {
      _deletedEveryoneIds.add(message.id);
      final tombstone = message.tombstone();
      final cached = _cachedMessagesByConv[message.conversationId];
      if (cached != null) {
        _cachedMessagesByConv[message.conversationId] = [
          for (final m in cached) m.id == message.id ? tombstone : m,
        ];
      }
      _applyDeletionToCachedSummaries(
        message.id,
        forEveryone: true,
        tombstone: tombstone,
      );
      final receivers = _localMessageReceivers[message.conversationId];
      if (receivers != null) {
        for (final cb
            in List<void Function(Map<String, dynamic>)>.from(receivers)) {
          cb(tombstone.toRow());
        }
      }
      _summariesOnLocalChange?.call();
      _supportOnLocalChange?.call();
      persistNow();
      return;
    }
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] =
          cached.where((m) => m.id != message.id).toList();
    }
    _applyDeletionToCachedSummaries(message.id, forEveryone: false);
    final receivers = _localMessageReceivers[message.conversationId];
    if (receivers != null) {
      for (final cb
          in List<void Function(Map<String, dynamic>)>.from(receivers)) {
        cb({'id': message.id, '_pending_removed': true});
      }
    }
    _summariesOnLocalChange?.call();
    _supportOnLocalChange?.call();
    persistNow();
    // Refresh la se konfimasyon an silans sèlman kounya: aperçu a
    // deja kòrèk lokalman, diferansyasyon an anpeche lis la sote.
    _notifySummaryWatchers();
  }

  /// Efase pou mwen sèlman: lòt moun lan kontinye wè l.
  /// Optimis lokal + aksyon offline eta absoli: san net mesaj
  /// la disparèt touswit epi efasman an pati lè net la tounen;
  /// refi sèvè pwouve rete `failed` nan file a (pa an silans).
  Future<void> deleteForMe(ChatMessage message) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    if (message.pending) {
      await discardPending(message.id);
      return;
    }
    _deletedForMeIds.add(message.id);
    _removeMessageLocally(message);
    await _enqueueChatAction(uid, 'delete_me', 'delete:${message.id}', {
      'message_id': message.id,
      'conversation_id': message.conversationId,
    });
  }

  /// Pwen 8 Kendy: modifye pwòp mesaj mwen si erè. Optimis
  /// lokal touswit; dènye tèks la pase pa OfflineActions
  /// (coalescing edit:<id>), executor a rele RPC edit_message
  /// la ki verifye mèt mesaj la sou sèvè a.
  Future<void> editMessage(ChatMessage message, String newBody) async {
    final body = newBody.trim();
    if (body.isEmpty || body == message.body.trim()) return;
    if (message.pending || message.failed || message.deletedForEveryone) {
      throw StateError(AppSettings.instance.t('error'));
    }
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final row = message.toRow()
      ..['body'] = body
      ..['edited_at'] = DateTime.now().toUtc().toIso8601String();
    final parsed = ChatMessage.fromRow(row);
    final cached = _cachedMessagesByConv[message.conversationId];
    if (cached != null) {
      _cachedMessagesByConv[message.conversationId] = [
        for (final m in cached)
          m.id == message.id ? parsed.withReactions(m.reactions) : m,
      ];
    }
    _deliverLocalMessageRow(message.conversationId, row);
    persistNow();
    _notifySummaryWatchers();
    await _enqueueChatAction(uid, 'edit', 'edit:${message.id}', {
      'message_id': message.id,
      'conversation_id': message.conversationId,
      'body': body,
    });
  }

  /// Pwen 7 Kendy: siprime plizyè mesaj seleksyone pou mwen.
  /// Chak mesaj pase menm chemen sèvè a; yon erè pa kanpe rès yo,
  /// li remonte apre pou entèfas la di l.
  Future<void> deleteManyForMe(List<ChatMessage> messages) async {
    Object? firstError;
    for (final message in messages) {
      try {
        await deleteForMe(message);
      } catch (e) {
        firstError ??= e;
      }
    }
    if (firstError != null) throw firstError;
  }

  /// Pwen 7: siprime plizyè pwòp mesaj pou tout moun.
  Future<void> deleteManyForEveryone(List<ChatMessage> messages) async {
    Object? firstError;
    for (final message in messages) {
      try {
        await deleteForEveryone(message);
      } catch (e) {
        firstError ??= e;
      }
    }
    if (firstError != null) throw firstError;
  }

  /// Efase tout diskisyon an yon sèl kou, sou sèvè a tou: tout
  /// mesaj ki la yo make efase pou mwen nan message_deletions
  /// (lòt moun lan kontinye wè pa l, tankou WhatsApp). Nouvo mesaj
  /// ki vini apre yo parèt nòmal.
  Future<void> clearConversation(String conversationId) async {
    final uid = myId;
    if (uid == null) {
      throw AuthException(AppSettings.instance.t('notSignedIn'));
    }
    _ensureCacheOwner(uid);
    await _ensurePersistedLoaded(uid);
    // Pwen 2 enstantane: ekran an vide TOUSWIT pou mwen selman,
    // anvan pakè sèvè yo. Id kach yo antre nan _deletedForMeIds
    // (pèsiste nan kach la) kidonk okenn mesaj efase pa reparèt:
    // ni re-louvri app, ni resync/realtime, ni apati kach la.
    final cutoff = DateTime.now().toUtc();
    final cachedNow = _cachedMessagesByConv[conversationId];
    if (cachedNow != null && cachedNow.isNotEmpty) {
      _deletedForMeIds.addAll(cachedNow.map((m) => m.id));
      _applyClearedLocalState(conversationId);
      persistNow();
      _notifySummaryWatchers();
    }
    // Mesaj an atant/pa voye diskisyon an fè pati « toute la
    // discussion » an: si yo rete, flush la voye yo apre
    // efasman an epi yo resisite nan diskisyon vid la.
    for (final pending in pendingFor(conversationId)) {
      await discardPending(pending.id);
    }
    // Tout id mesaj diskisyon an sou sèvè a, paj pa paj, lòd
    // stab (created_at + id) pou paj yo pa sote/doublon id.
    final ids = <String>[];
    const pageSize = 1000;
    for (var from = 0;; from += pageSize) {
      final rows = await _client
          .from('messages')
          .select('id, created_at')
          .eq('conversation_id', conversationId)
          .order('created_at', ascending: true)
          .order('id', ascending: true)
          .range(from, from + pageSize - 1)
          .timeout(const Duration(seconds: 15));
      ids.addAll(kenClearIdsBefore(
        rows.map((r) => (
              id: r['id'].toString(),
              createdAt: DateTime.tryParse(r['created_at']?.toString() ?? ''),
            )),
        cutoff,
      ));
      if (rows.length < pageSize) break;
    }
    final uniqueIds = ids.toSet().toList();
    var removedLocally = 0;
    try {
      // Make yo efase pou mwen sou sèvè a, pakè pa pakè.
      // ignoreDuplicates obligatwa: diskisyon an ka deja gen
      // mesaj ki te efase pou mwen anvan (liy yo deja nan
      // message_deletions). San li, upsert la eseye UPDATE liy
      // ki egziste yo, men tab la pa gen policy UPDATE (SELECT
      // + INSERT sèlman) — sèvè a refize tout pakè a epi anyen
      // pa efase. Avèk ignoreDuplicates, liy ki deja la yo
      // rete jan yo ye (se sa nou vle a), nouvo yo antre.
      for (final chunk in kenClearChunks(uniqueIds)) {
        await _client.from('message_deletions').upsert(
          [
            for (final id in chunk)
              {
                'message_id': id,
                'conversation_id': conversationId,
                'user_id': uid,
              },
          ],
          onConflict: 'message_id,user_id',
          ignoreDuplicates: true,
        ).timeout(const Duration(seconds: 15));
        // Verifye PAKÈ A menm (100 UUID nan URL la, lwen limit
        // longè URL/414 la; ansyen pakè 500 UUID yo te fè URL
        // verifikasyon an ~18 Ko): chak id dwe nan
        // message_deletions pou mwen nan diskisyon sa a.
        final kept = await _client
            .from('message_deletions')
            .select('message_id')
            .eq('user_id', uid)
            .eq('conversation_id', conversationId)
            .inFilter('message_id', chunk)
            .timeout(const Duration(seconds: 15));
        if (!kenClearChunkVerified(
            chunk, kept.map((r) => r['message_id'].toString()))) {
          throw StateError(
              '${AppSettings.instance.t('deleteRefused')} '
              '(${kept.length}/${chunk.length})');
        }
        // Retire lokalman pakè pa pakè: yon echèk nan mitan pa
        // kite ekran an entak pandan sèvè a deja efase yon pati.
        removedLocally += chunk.length;
        _deletedForMeIds.addAll(chunk);
        final receiversNow = _localMessageReceivers[conversationId];
        if (receiversNow != null) {
          for (final id in chunk) {
            for (final cb
                in List<void Function(Map<String, dynamic>)>.from(
                    receiversNow)) {
              cb({'id': id, '_pending_removed': true});
            }
          }
        }
      }
    } catch (e) {
      // Echas pasyèl: sa sèvè a deja konfime a rete efase
      // lokalman + nan kach la, aperçu a mete ajou, epi erè a
      // remonte klè (pa an silans, pa resirèksyon).
      if (removedLocally > 0) {
        _applyClearedLocalState(conversationId);
        persistNow();
        _notifySummaryWatchers();
      }
      logError('clearConversation', e,
          detail: 'removed=$removedLocally/${uniqueIds.length}');
      rethrow;
    }
    // cleared_at: Kat Souvni an li l pou medya efase yo pa
    // reparèt. Best-effort dokimante: si kolòn/policy a manke,
    // efasman mesaj yo deja konfime sou sèvè a, nou log li
    // (pwopozisyon SQL IA Studio) olye nou di tout bagay echwe.
    try {
      await _setChatFlag(conversationId,
          {'cleared_at': cutoff.toIso8601String()});
    } catch (e) {
      logError('clearConversationClearedAt', e);
    }
    _deletedForMeIds.addAll(uniqueIds);
    _applyClearedLocalState(conversationId);
    persistNow();
    _chatResyncCallbacks[conversationId]?.call();
    _notifySummaryWatchers();
  }

  /// Eta lokal apre efasman konplè/pasyèl: kach mesaj la vide
  /// (sèlman sa ki pa efase a rete, pa egzanp mesaj ki fenk
  /// rive pandan efasman an), aperçu a vid, kontè a 0.
  void _applyClearedLocalState(String conversationId) {
    final cached = _cachedMessagesByConv[conversationId];
    if (cached != null) {
      final remaining = kenWithoutDeletedForMe(cached, _deletedForMeIds);
      final receivers = _localMessageReceivers[conversationId];
      if (receivers != null) {
        for (final message in cached) {
          if (_deletedForMeIds.contains(message.id)) {
            for (final cb
                in List<void Function(Map<String, dynamic>)>.from(
                    receivers)) {
              cb({'id': message.id, '_pending_removed': true});
            }
          }
        }
      }
      _cachedMessagesByConv[conversationId] = remaining;
    }
    final summaries = _cachedSummaries;
    if (summaries != null) {
      final index =
          summaries.indexWhere((s) => s.conversationId == conversationId);
      if (index >= 0 &&
          (summaries[index].lastMessage == null ||
              _deletedForMeIds.contains(summaries[index].lastMessage!.id))) {
        final next = List<ConversationSummary>.from(summaries);
        next[index] =
            summaries[index].withoutLastMessage().copyWith(unreadCount: 0);
        _cachedSummaries = next;
      }
    }
    _summariesOnLocalChange?.call();
    _supportOnLocalChange?.call();
  }

  /// Efase pou tout moun: tras la parèt optimisteman touswit;
  /// executor offline la rele RPC a (sèlman moun ki voye l la)
  /// epi efase fichye medya a. San net li pati lè net la tounen.
  Future<void> deleteForEveryone(ChatMessage message) async {
    if (message.pending) {
      await discardPending(message.id);
      return;
    }
    if (message.deletedForEveryone) return;
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _removeMessageLocally(message, forEveryone: true);
    await _enqueueChatAction(
        uid, 'delete_everyone', 'delete:${message.id}', {
      'message_id': message.id,
      'conversation_id': message.conversationId,
      'media_url': message.mediaUrl,
    });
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
          .limit(1)
          .timeout(const Duration(seconds: 15));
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

  /// Chemen fichye chat-media pa m nan yon URL fond, oswa null si
  /// valè a se preset/defò oswa fichye yon lòt moun (pa janm efase l).
  static String? ownChatMediaPath(String? value, String uid) {
    if (value == null || !value.contains('/chat-media/')) return null;
    final path = value.split('/chat-media/').last.split('?').first;
    return path.startsWith('$uid/') ? path : null;
  }

  /// Efase yon fichye fond pa m sou sèvè a, san bloke anyen si l echwe.
  Future<void> deleteOwnWallpaperFile(String? value) async {
    final uid = myId;
    if (uid == null) return;
    if (R2MediaService.isRef(value)) {
      final key = R2MediaService.keyFromRef(value);
      if (key != null && key.startsWith('chat/$uid/')) {
        await R2MediaService.instance.deleteRef(value);
      }
      return;
    }
    final path = ownChatMediaPath(value, uid);
    if (path == null) return;
    try {
      await _client.storage
          .from('chat-media')
          .remove([path]).timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('wallpaperDeleteOld', e);
    }
  }

  /// Yon sèl sous verite pou fond diskisyon an: fond pataje a
  /// (`conversation_wallpapers`) gen priyorite absoli si liy la
  /// egziste; fond pèsonèl ansyen an (`chat_settings`) se
  /// fallback sèlman; apre kach la; apre defò a. San abitraj
  /// sa a, ansyen valè pèsonèl la te ekri sou nouvo chwa
  /// pataje a chak antre (bug 2027-01-01, tout diskisyon).
  static String resolveWallpaper({
    String? shared,
    String? personal,
    String? cached,
  }) {
    if (shared != null && shared.isNotEmpty) return shared;
    if (personal != null && personal.isNotEmpty) return personal;
    if (cached != null && cached.isNotEmpty) return cached;
    return 'default';
  }

  Future<void> setWallpaper(String conversationId, String value) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _ensureCacheOwner(uid);
    // Ansyen valè a sou sèvè a anvan chanjman an: si se te yon foto
    // pa m, fichye a dwe efase apre nouvo a reyisi, sinon chak
    // chanjman akimile yon fichye òfelen sou Supabase.
    String? previous = _cachedWallpaperByConv[conversationId];
    try {
      final oldRows = await _client
          .from('chat_settings')
          .select('wallpaper')
          .eq('user_id', uid)
          .eq('conversation_id', conversationId)
          .limit(1)
          .timeout(const Duration(seconds: 15));
      if (oldRows.isNotEmpty) {
        previous = oldRows.first['wallpaper']?.toString();
      }
    } catch (e) {
      logError('wallpaperPrevious', e);
    }
    final rows = await _client
        .from('chat_settings')
        .upsert({
          'user_id': uid,
          'conversation_id': conversationId,
          'wallpaper': value,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'user_id,conversation_id')
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('saveRefused'));
    _cachedWallpaperByConv[conversationId] = value;
    _persistSoon();
    // Nouvo a konfime sou sèvè a (foto, preset oswa defò): ansyen
    // fichye foto a pa sèvi ankò, efase l pou espas la pa monte.
    if (previous != value) {
      await deleteOwnWallpaperFile(previous);
    }
  }

  /// Fond pataje ant toude moun yo (tankou tèm nan): tab
  /// `conversation_wallpapers` (conversation_id PK, wallpaper,
  /// updated_by, updated_at). SQL la prepare apa, poko kouri:
  /// si tab la pa la ankò, stream lan pa bay anyen epi fond
  /// pèsonèl `chat_settings` la kontinye mache jan l ye a.
  Stream<String> sharedWallpaperStream(String conversationId) {
    late StreamController<String> controller;
    RealtimeChannel? channel;
    var closed = false;
    String? last;
    void emit(Object? value) {
      if (closed || value == null) return;
      final v = value.toString();
      if (v.isEmpty || v == last) return;
      last = v;
      _cachedWallpaperByConv[conversationId] = v;
      controller.add(v);
    }

    controller = StreamController<String>(
      onListen: () async {
        try {
          final row = await _client
              .from('conversation_wallpapers')
              .select('wallpaper')
              .eq('conversation_id', conversationId)
              .maybeSingle()
              .timeout(const Duration(seconds: 15));
          emit(row?['wallpaper']);
        } catch (error) {
          logError('sharedWallpaperFetch', error);
        }
        if (closed) return;
        try {
          channel = _client.channel(
            'ken-wallpaper-$conversationId-'
            '${DateTime.now().microsecondsSinceEpoch}',
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversation_wallpapers',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (payload) {
              if (payload.eventType != PostgresChangeEvent.delete) {
                emit(payload.newRecord['wallpaper']);
              }
            },
          );
          channel!.subscribe();
        } catch (error) {
          logError('sharedWallpaperRealtime', error);
        }
      },
      onCancel: () async {
        closed = true;
        final ch = channel;
        channel = null;
        if (ch != null) {
          try {
            await _client.removeChannel(ch);
          } catch (error) {
            logError('sharedWallpaperClose', error);
          }
        }
      },
    );
    return controller.stream;
  }

  /// Mete fond pataje a pou toude moun yo. Retounen false si
  /// tab la poko kreye sou sèvè a (SQL annatant apwobasyon):
  /// moun k ap rele a tonbe sou fond pèsonèl la.
  Future<bool> setSharedWallpaper(
    String conversationId,
    String value,
  ) async {
    final uid = myId;
    if (uid == null) return false;
    try {
      await _client.from('conversation_wallpapers').upsert(
        {
          'conversation_id': conversationId,
          'wallpaper': value,
          'updated_by': uid,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'conversation_id',
      ).timeout(const Duration(seconds: 15));
      _cachedWallpaperByConv[conversationId] = value;
      _persistSoon();
      return true;
    } catch (error) {
      logError('sharedWallpaperSet', error);
      return false;
    }
  }

  Future<void> _setChatFlag(
    String conversationId,
    Map<String, dynamic> values,
  ) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final rows = await _client
        .from('chat_settings')
        .upsert({
          'user_id': uid,
          'conversation_id': conversationId,
          ...values,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        }, onConflict: 'user_id,conversation_id')
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('saveRefused'));
    // Aplike l lokalman touswit (payload la ap konfime l): zewo
    // reta vizib, zewo refresh lis la.
    final summaries = _cachedSummaries;
    if (summaries != null) {
      final index =
          summaries.indexWhere((s) => s.conversationId == conversationId);
      if (index >= 0) {
        final next = List<ConversationSummary>.from(summaries);
        next[index] = summaries[index].copyWith(
          archived: values['archived'] as bool?,
          pinned: values['pinned'] as bool?,
          deleted: values.containsKey('deleted_at') ? true : null,
        );
        sortSummaries(next);
        _cachedSummaries = next;
        _summariesOnLocalChange?.call();
        _supportOnLocalChange?.call();
        _persistSoon();
      }
    }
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
    // Sèvè a konfime anvan: si l refize, kach la rete antye.
    await _setChatFlag(conversationId, {
      'deleted_at': DateTime.now().toUtc().toIso8601String(),
      'archived': false,
      'pinned': false,
    });
    _cachedMessagesByConv.remove(conversationId);
    _persistSoon();
  }

  /// Èske moun lan deja di « Ne pas enregistrer » pou diskisyon sa a?
  /// Eta a sou sèvè a (chat_settings), pa lokal: li swiv kont lan.
  Future<bool> contactBannerDismissed(String conversationId) async {
    final uid = myId;
    if (uid == null) return false;
    _ensureCacheOwner(uid);
    try {
      final rows = await _client
          .from('chat_settings')
          .select('contact_banner_dismissed')
          .eq('user_id', uid)
          .eq('conversation_id', conversationId)
          .limit(1)
          .timeout(const Duration(seconds: 15));
      final dismissed =
          rows.isNotEmpty && rows.first['contact_banner_dismissed'] == true;
      _cachedBannerByConv[conversationId] = dismissed;
      _persistSoon();
      return dismissed;
    } catch (_) {
      return _cachedBannerByConv[conversationId] ?? false;
    }
  }

  bool? cachedBannerDismissed(String conversationId) {
    _ensureCacheOwner(myId);
    return _cachedBannerByConv[conversationId];
  }

  /// Paramèt ouvèti diskisyon an an 3 requête paralèl olye 5:
  /// wallpaper + banyè nan menm liy chat_settings la, blokaj,
  /// verrouillage. Pwofil lòt moun lan soti nan kach Auth la.
  Future<({String wallpaper, bool blocked, bool hasLock, bool bannerDismissed})>
      chatOpenSettings(String conversationId, String otherId,
          {Future<bool>? hasLockFuture}) async {
    final uid = myId;
    if (uid == null) {
      return (
        wallpaper: 'default',
        blocked: false,
        hasLock: false,
        bannerDismissed: false,
      );
    }
    _ensureCacheOwner(uid);
    final results = await Future.wait<dynamic>([
      () async {
        try {
          final rows = await _client
              .from('chat_settings')
              .select('wallpaper, contact_banner_dismissed')
              .eq('user_id', uid)
              .eq('conversation_id', conversationId)
              .limit(1)
              .timeout(const Duration(seconds: 15));
          if (rows.isEmpty) return null;
          return Map<String, dynamic>.from(rows.first);
        } catch (_) {
          return null;
        }
      }(),
      isBlockedByMe(otherId),
      hasLockFuture ?? hasLock(conversationId),
      () async {
        // Fond pataje a li an paralèl: se li sous verite a.
        // Erè/tab poko kreye = null, fond pèsonèl la fallback.
        try {
          final row = await _client
              .from('conversation_wallpapers')
              .select('wallpaper')
              .eq('conversation_id', conversationId)
              .maybeSingle()
              .timeout(const Duration(seconds: 15));
          return row?['wallpaper']?.toString();
        } catch (_) {
          return null;
        }
      }(),
    ]);
    final settings = results[0] as Map<String, dynamic>?;
    final wallpaper = resolveWallpaper(
      shared: results[3] as String?,
      personal: settings?['wallpaper']?.toString(),
      cached: _cachedWallpaperByConv[conversationId],
    );
    final banner = settings == null
        ? (_cachedBannerByConv[conversationId] ?? false)
        : settings['contact_banner_dismissed'] == true;
    _cachedWallpaperByConv[conversationId] = wallpaper;
    _cachedBannerByConv[conversationId] = banner;
    _persistSoon();
    return (
      wallpaper: wallpaper,
      blocked: results[1] as bool,
      hasLock: results[2] as bool,
      bannerDismissed: banner,
    );
  }

  /// « Ne pas enregistrer »: kache ti chan an pou diskisyon sa a, sou sèvè a.
  Future<void> dismissContactBanner(String conversationId) async {
    _cachedBannerByConv[conversationId] = true;
    _persistSoon();
    await _setChatFlag(conversationId, {'contact_banner_dismissed': true});
  }

  /// Monte yon foto fond d'écran sou sèvè a, retounen URL li.
  Future<String> uploadWallpaperPhoto(
    List<int> bytes,
    String extension, {
    required String conversationId,
  }) {
    return _uploadMedia(
      bytes,
      extension,
      R2MediaService.contentTypeForExtension(extension),
      conversationId: conversationId,
    );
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
          .limit(1)
          .timeout(const Duration(seconds: 15));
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
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _cachedBlockedByOther[otherId] = true;
    _persistSoon();
    await _enqueueChatAction(uid, 'block', 'block:$otherId', {
      'other_id': otherId,
      'blocked': true,
    });
  }

  Future<void> unblock(String otherId) async {
    final uid = myId;
    if (uid == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    _cachedBlockedByOther[otherId] = false;
    _persistSoon();
    await _enqueueChatAction(uid, 'block', 'block:$otherId', {
      'other_id': otherId,
      'blocked': false,
    });
  }

  /// Verrouillage: modpas + mo kle, hash sou sèvè a sèlman.
  /// Kadna a apati sèvè a sèlman. Sou erè (san net), erè a monte:
  /// eta enkoni pa janm trete kòm « pa gen kadna ».
  Future<bool> hasLock(String conversationId) async {
    _ensureCacheOwner(myId);
    final result = await _client.rpc('has_chat_lock',
        params: {'conv': conversationId}).timeout(const Duration(seconds: 15));
    final locked = result == true;
    _cachedLockByConv[conversationId] = locked;
    _persistSoon();
    return locked;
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
    ).timeout(const Duration(seconds: 15));
    _cachedLockByConv[conversationId] = true;
    _persistSoon();
  }

  /// Verifye modpas la OSWA mo kle a sou sèvè a.
  Future<bool> verifyLock(String conversationId, String secret) async {
    try {
      final result = await _client.rpc(
        'verify_chat_lock',
        params: {'conv': conversationId, 'secret': secret},
      ).timeout(const Duration(seconds: 15));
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
      ).timeout(const Duration(seconds: 15));
      final removed = result == true;
      if (removed) {
        _cachedLockByConv[conversationId] = false;
        _persistSoon();
      }
      return removed;
    } catch (e) {
      // Erè rezo/sèvè: apèlè a montre 'error', pa 'move sekrè'.
      logError('removeLock', e);
      rethrow;
    }
  }
}

/// « Écrit... » / vokal an tan reyèl nan yon diskisyon (prezans).
/// Payload la gen timestamp; reseptè a ekspire l apre 4 segond san
/// mizajou, epi emetè a re-track chak 2 segond pandan l aktif:
/// « Écrit... » pa janm rete kole, li pa janm disparèt an silans.
class ChatPresence {
  ChatPresence(this.conversationId);

  final String conversationId;
  RealtimeChannel? _channel;
  final _controller =
      StreamController<({bool typing, bool recording})>.broadcast();

  /// Rebondisman emoji an tan reyèl (klik sou gwo emoji a):
  /// broadcast sou menm chanèl diskisyon an, san nouvo SQL.
  final _bounceController =
      StreamController<({String messageId, String emoji})>.broadcast();
  Stream<({String messageId, String emoji})> get emojiBounceStream =>
      _bounceController.stream;

  Future<void> sendEmojiBounce(String messageId, String emoji) async {
    final channel = _channel;
    if (channel == null) return;
    try {
      await channel.sendBroadcastMessage(
        event: 'emoji-bounce',
        payload: {'message_id': messageId, 'emoji': emoji, 'from': _myId},
      );
    } catch (_) {
      // Rebondisman an pa bloke diskisyon an.
    }
  }
  bool _typing = false;
  bool _recording = false;
  String? _myId;
  Timer? _retrackTimer;
  Timer? _expiryTimer;
  DateTime? _otherTypingAt;
  DateTime? _otherRecordingAt;

  bool get _otherTyping =>
      _otherTypingAt != null &&
      DateTime.now().difference(_otherTypingAt!) < const Duration(seconds: 4);
  bool get _otherRecording =>
      _otherRecordingAt != null &&
      DateTime.now().difference(_otherRecordingAt!) <
          const Duration(seconds: 4);

  /// Eta aktyèl la touswit pou chak nouvo moun k ap koute:
  /// « Écrit... » pa flache disparèt sou rebuild antèt la.
  Stream<({bool typing, bool recording})> get stream {
    return Stream<({bool typing, bool recording})>.multi((multi) {
      if (!multi.isClosed) {
        multi.add((typing: _otherTyping, recording: _otherRecording));
      }
      final sub = _controller.stream.listen((value) {
        if (!multi.isClosed) multi.add(value);
      });
      multi.onCancel = () => sub.cancel();
    });
  }

  void _emit() {
    if (_controller.isClosed) return;
    final now = DateTime.now();
    bool fresh(DateTime? at) =>
        at != null && now.difference(at) < const Duration(seconds: 4);
    _controller.add((
      typing: fresh(_otherTypingAt),
      recording: fresh(_otherRecordingAt),
    ));
  }

  void start(String myId) {
    if (_channel != null) return;
    _myId = myId;
    final channel = Supabase.instance.client.channel(
      'ken-chat-$conversationId',
      opts: RealtimeChannelConfig(key: myId),
    );
    _channel = channel;
    channel.onBroadcast(
      event: 'emoji-bounce',
      callback: (payload) {
        if (payload['from'] == myId) return;
        final messageId = payload['message_id']?.toString() ?? '';
        final emoji = payload['emoji']?.toString() ?? '';
        if (messageId.isEmpty || emoji.isEmpty) return;
        if (!_bounceController.isClosed) {
          _bounceController.add((messageId: messageId, emoji: emoji));
        }
      },
    );
    channel.onPresenceSync((_) {
      DateTime? typingAt;
      DateTime? recordingAt;
      for (final state in channel.presenceState()) {
        for (final presence in state.presences) {
          if (presence.payload['user_id'] == myId) continue;
          // Vag 2: frechè a mezire lè NOU resevwa l, pa revèy
          // telefòn emetè a: yon decalaj revèy ant 2 telefòn pa
          // fè « Écrit... » disparèt oswa rete bloke ankò.
          final at = DateTime.now();
          if (presence.payload['typing'] == true) typingAt = at;
          if (presence.payload['recording'] == true) recordingAt = at;
        }
      }
      _otherTypingAt = typingAt;
      _otherRecordingAt = recordingAt;
      _emit();
    });
    _expiryTimer = Timer.periodic(const Duration(seconds: 1), (_) => _emit());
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
      // Pwen 8 presizyon: dekoche = aktivite a pa voye an tan reyèl.
      final settings = AuthService.instance.settings;
      await channel.track({
        'user_id': myId,
        'typing': _typing && settings['privacy_show_typing'] != false,
        'recording': _recording && settings['privacy_show_recording'] != false,
        'ts': DateTime.now().millisecondsSinceEpoch,
      });
    } catch (_) {
      // Prezans la pa bloke diskisyon an; re-track la ap re-eseye.
    }
  }

  void _scheduleRetrack() {
    _retrackTimer?.cancel();
    _retrackTimer = null;
    if (!_typing && !_recording) return;
    _retrackTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      final id = _myId;
      if (id != null) unawaited(_track(id));
    });
  }

  void setTyping(String myId, bool value) {
    _myId = myId;
    if (_typing == value) return;
    _typing = value;
    unawaited(_track(myId));
    _scheduleRetrack();
  }

  void setRecording(String myId, bool value) {
    _myId = myId;
    if (_recording == value) return;
    _recording = value;
    unawaited(_track(myId));
    _scheduleRetrack();
  }

  void dispose() {
    _typing = false;
    _recording = false;
    _retrackTimer?.cancel();
    _expiryTimer?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(Supabase.instance.client.removeChannel(channel));
    }
    unawaited(_controller.close());
    unawaited(_bounceController.close());
  }
}
