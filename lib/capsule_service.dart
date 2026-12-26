import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'r2_media_service.dart';

/// Vag 2 #6 — Kapsil Tan + Mesaj Planifye.
///
/// De mòd:
/// - `capsule`   : mesaj la vizib touswit kòm yon kat kadnase; kontni
///   sekrè a louvri sèlman lè lè a rive.
/// - `scheduled` : mesaj planifye; B pa dwe wè anyen anvan lè a.
///
/// Sekirite ( règ dirab ):
/// - Kontni sekrè a PA JANM nan `messages.body`. Body a se sèlman
///   JSON `{v:1, mode, unlockAt}` ( + `dur` pou vokal, pa sekrè ).
/// - Sekrè a rete nan `public.time_capsules` ( secret_body /
///   secret_media_url / secret_kind ), kolòn sa yo pa aksesib
///   dirèkteman pa kliyan an.
/// - Sèl wout pou li sekrè a se RPC `public.open_time_capsule(
///   p_message_id uuid)`, ki deside ak lè SÈVÈ a (`now()`), pa ak
///   lè telefòn lan. Kliyan an pa janm fè konfyans pwòp revèy li:
///   si RPC a refize, kapsil la rete kadnase.
/// - Medya sekrè a monte sou R2 ak yon kle o aza ( UUID diferan de
///   message_id a ): menm si B konnen message_id a, li pa ka devine
///   referans `r2://...` la anvan ouvèti a.
///
/// SIPozisyon SQL ( kowòdonatè a ekri SQL la, gade rapò a ):
/// 1. `time_capsules` : RLS + privilèj kolòn pou kliyan an ka
///    INSERT pwòp liy li, SELECT/DELETE sèlman kolòn meta yo
///    ( id, message_id, conversation_id, sender_id, mode,
///    unlock_at, is_opened, created_at ) lè li se sender a.
///    Kolòn sekrè yo pa gen okenn privilèj SELECT pou kliyan an.
/// 2. `messages` SELECT ( RLS ) kache mesaj `kind='capsule'` ak
///    `mode='scheduled'` pou tout moun ki pa sender a jous
///    `unlock_at` rive ( fonksyon security-definer ki li
///    time_capsules ), epi rezime/aperçu + push trigger yo
///    respekte menm règ la. San sa, B ta wè mesaj planifye a.
/// 3. `open_time_capsule` retounen sekrè a sèlman si moun lan se
///    patisipan diskisyon an EPI ( now() >= unlock_at OSWA li se
///    sender a ); sinon li retounen null OSWA li leve yon erè ak
///    mesaj `capsule_locked`. Li make `is_opened = true`.
/// 4. `time_capsules` PA nan piblikasyon realtime la ( payload
///    realtime la ta ka pote kolòn sekrè yo bay patisipan yo ).

/// Kind mesaj kapsil la nan `messages.kind`.
const String capsuleKind = 'capsule';

/// Mòd yon kapsil.
enum CapsuleMode {
  /// Kat kadnase vizib touswit, kontni an louvri pita.
  capsule,

  /// Mesaj planifye: B pa wè anyen anvan lè a.
  scheduled,
}

extension CapsuleModeWire on CapsuleMode {
  String get wire => switch (this) {
        CapsuleMode.capsule => 'capsule',
        CapsuleMode.scheduled => 'scheduled',
      };

  static CapsuleMode? fromWire(Object? value) => switch (value?.toString()) {
        'capsule' => CapsuleMode.capsule,
        'scheduled' => CapsuleMode.scheduled,
        _ => null,
      };
}

/// Kalite kontni sekrè a.
enum CapsuleSecretKind { text, photo, voice }

extension CapsuleSecretKindWire on CapsuleSecretKind {
  String get wire => switch (this) {
        CapsuleSecretKind.text => 'text',
        CapsuleSecretKind.photo => 'photo',
        CapsuleSecretKind.voice => 'voice',
      };

  static CapsuleSecretKind? fromWire(Object? value) =>
      switch (value?.toString()) {
        'text' => CapsuleSecretKind.text,
        'photo' => CapsuleSecretKind.photo,
        'voice' => CapsuleSecretKind.voice,
        _ => null,
      };
}

/// Payload piblik mesaj kapsil la ( `messages.body`, JSON ).
/// Okenn sekrè ladan l: sèlman mòd la ak lè ouvèti a.
class CapsulePayload {
  const CapsulePayload({
    required this.mode,
    required this.unlockAt,
    this.durationMs = 0,
  });

  final CapsuleMode mode;

  /// Lè ouvèti a ( lokal, decode apati ISO8601 UTC la ).
  final DateTime unlockAt;

  /// Dire vokal sekrè a an ms ( 0 si se pa vokal ). Pa sekrè:
  /// li sèvi player a pou pwogrè a apre ouvèti a.
  final int durationMs;

  String encode() => jsonEncode({
        'v': 1,
        'mode': mode.wire,
        'unlockAt': unlockAt.toUtc().toIso8601String(),
        if (durationMs > 0) 'dur': durationMs,
      });

  /// Decode body a; null si se pa yon payload kapsil valab.
  static CapsulePayload? decode(String body) {
    try {
      final raw = jsonDecode(body);
      if (raw is! Map) return null;
      if (raw['v'] != 1) return null;
      final mode = CapsuleModeWire.fromWire(raw['mode']);
      final unlockAt = DateTime.tryParse(raw['unlockAt']?.toString() ?? '');
      if (mode == null || unlockAt == null) return null;
      return CapsulePayload(
        mode: mode,
        unlockAt: unlockAt.toLocal(),
        durationMs: (raw['dur'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Meta yon kapsil ( kolòn ki pa sekrè yo sèlman ).
class CapsuleMeta {
  const CapsuleMeta({
    required this.id,
    required this.messageId,
    required this.conversationId,
    required this.senderId,
    required this.mode,
    required this.unlockAt,
    required this.isOpened,
    required this.createdAt,
  });

  final String id;
  final String messageId;
  final String conversationId;
  final String senderId;
  final CapsuleMode mode;
  final DateTime unlockAt;
  final bool isOpened;
  final DateTime createdAt;

  factory CapsuleMeta.fromRow(Map<String, dynamic> row) => CapsuleMeta(
        id: row['id'].toString(),
        messageId: row['message_id'].toString(),
        conversationId: row['conversation_id'].toString(),
        senderId: row['sender_id'].toString(),
        mode: CapsuleModeWire.fromWire(row['mode']) ?? CapsuleMode.capsule,
        unlockAt: DateTime.parse(row['unlock_at'].toString()).toLocal(),
        isOpened: row['is_opened'] == true,
        createdAt: DateTime.parse(row['created_at'].toString()).toLocal(),
      );
}

/// Kontni sekrè a, jan RPC `open_time_capsule` la retounen l.
class CapsuleSecret {
  const CapsuleSecret({
    required this.kind,
    this.body,
    this.mediaUrl,
  });

  final CapsuleSecretKind kind;

  /// Tèks la ( kind text ) oswa lejand foto/vokal la.
  final String? body;

  /// Referans medya a ( `r2://...` oswa ansyen URL https ).
  final String? mediaUrl;

  /// Tout foto yo: secret_media_url ka yon lis JSON (plizyè foto,
  /// Kendy 2026-12-26) oswa yon sèl referans (ansyen kapsil yo).
  List<String> get mediaUrls =>
      mediaItems.map((e) => e.url).toList(growable: false);

  /// Foto + videyo yo (Kendy 2026-12-26): videyo yo make ak
  /// prefiks `v:` nan lis JSON la, konsa secret_kind rete
  /// 'photo' sou sèvè a epi okenn SQL pa nesesè. Ansyen kapsil
  /// foto yo rete lizib jan yo ye a.
  List<({String url, bool isVideo})> get mediaItems {
    final raw = mediaUrl?.trim();
    if (raw == null || raw.isEmpty) return const [];
    List<String> entries;
    if (raw.startsWith('[')) {
      try {
        final decoded = jsonDecode(raw);
        entries = decoded is List
            ? decoded.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
            : [raw];
      } catch (_) {
        entries = [raw];
      }
    } else {
      entries = [raw];
    }
    return entries
        .map((e) => e.startsWith('v:')
            ? (url: e.substring(2), isVideo: true)
            : (url: e, isVideo: false))
        .toList(growable: false);
  }
}

/// RPC a refize ouvèti a: lè sèvè a poko rive, oswa moun lan pa
/// patisipan. Kapsil la rete kadnase.
class CapsuleLockedException implements Exception {
  const CapsuleLockedException();

  @override
  String toString() => 'CapsuleLockedException';
}

// ---------------------------------------------------------------------------
// Lojik pi ( san Flutter, san rezo ): tès yo kouvri l dirèkteman.
// ---------------------------------------------------------------------------

/// Èske kapsil la ka louvri nan lè SÈVÈ [serverNow] la?
/// ( Desizyon final la rete RPC a; fonksyon sa a se pou tès/UI. )
bool canOpenAt({required DateTime serverNow, required DateTime unlockAt}) =>
    !serverNow.isBefore(unlockAt);

/// Tan ki rete anvan ouvèti a; [Duration.zero] si lè a pase deja.
Duration capsuleRemainingAt({
  required DateTime now,
  required DateTime unlockAt,
}) {
  final left = unlockAt.difference(now);
  return left.isNegative ? Duration.zero : left;
}

/// Èske mesaj planifye sa a dwe envizib pou moun sa a?
/// ( Se règ RLS `messages` la dwe aplike sou sèvè a; isit la se
/// menm règ la an Dart pou tès + defans kliyan an. )
bool isScheduledHiddenFor({
  required CapsuleMode mode,
  required DateTime unlockAt,
  required DateTime serverNow,
  required bool isSender,
}) =>
    mode == CapsuleMode.scheduled && !isSender && serverNow.isBefore(unlockAt);

/// Fòma dekont la: `04:05` anba 1 è, `03:04:05` anba 1 jou,
/// `2j 03:04:05` apre sa. Zewo/negatif = `00:00`.
String formatCapsuleCountdown(Duration remaining) {
  if (remaining <= Duration.zero) return '00:00';
  String two(int n) => n.toString().padLeft(2, '0');
  final days = remaining.inDays;
  final hours = remaining.inHours % 24;
  final minutes = remaining.inMinutes % 60;
  final seconds = remaining.inSeconds % 60;
  if (days > 0) return '${days}j ${two(hours)}:${two(minutes)}:${two(seconds)}';
  if (remaining.inHours > 0) {
    return '${two(remaining.inHours)}:${two(minutes)}:${two(seconds)}';
  }
  return '${two(minutes)}:${two(seconds)}';
}

/// Chip lè rapid yo nan fèy kreyasyon an.
enum CapsuleTimeChip {
  in1Minute,
  in5Minutes,
  in15Minutes,
  in30Minutes,
  in1Hour,
  tonightMidnight,
  tomorrowMorning,
  in24Hours,
}

/// Lè ouvèti yon chip bay, apati [now] ( lè lokal telefòn lan;
/// sèvè a rete mèt desizyon ouvèti a ).
DateTime capsuleChipTime(CapsuleTimeChip chip, DateTime now) {
  final local = now.toLocal();
  return switch (chip) {
    CapsuleTimeChip.in1Minute => local.add(const Duration(minutes: 1)),
    CapsuleTimeChip.in5Minutes => local.add(const Duration(minutes: 5)),
    CapsuleTimeChip.in15Minutes => local.add(const Duration(minutes: 15)),
    CapsuleTimeChip.in30Minutes => local.add(const Duration(minutes: 30)),
    CapsuleTimeChip.in1Hour => local.add(const Duration(hours: 1)),
    // « Ce soir 00h00 »: minwi k ap vini an ( demen 00:00 lokal ).
    CapsuleTimeChip.tonightMidnight =>
      DateTime(local.year, local.month, local.day + 1),
    // « Demain matin »: demen 08:00 lokal.
    CapsuleTimeChip.tomorrowMorning =>
      DateTime(local.year, local.month, local.day + 1, 8),
    CapsuleTimeChip.in24Hours => local.add(const Duration(hours: 24)),
  };
}

/// Kantite lib itilizatè a tape a (minit oswa è): null si pa
/// valab (0, negatif, twò gwo). Maks 365 jou.
Duration? capsuleCustomDuration(int amount, {required bool hours}) {
  if (amount <= 0) return null;
  final minutes = hours ? amount * 60 : amount;
  if (minutes > 365 * 24 * 60) return null;
  return Duration(minutes: minutes);
}

/// Lè chwazi a valab sèlman si li omwen 1 minit nan fiti a.
bool capsuleUnlockValid(DateTime unlockAt, DateTime now) =>
    !unlockAt.isBefore(now.add(const Duration(minutes: 1)));

/// Fòma 12h klè AM/PM: 15:45 → « 3:45 PM », 0:00 → « 12:00 AM ».
String formatCapsuleTimeAmPm(DateTime value) {
  final local = value.toLocal();
  final suffix = local.hour < 12 ? 'AM' : 'PM';
  var hour = local.hour % 12;
  if (hour == 0) hour = 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute $suffix';
}

/// Parse repons RPC `open_time_capsule` la. Aksepte yon Map
/// `{secret_kind, secret_body, secret_media_url}` oswa yon lis
/// ki gen yon sèl Map konsa ( jan PostgREST retounen yon
/// fonksyon `returns table` ). Null/vid = kadnase.
CapsuleSecret? parseCapsuleSecret(Object? raw) {
  Object? value = raw;
  if (value is List) {
    if (value.isEmpty) return null;
    value = value.first;
  }
  if (value is! Map) return null;
  final kind = CapsuleSecretKindWire.fromWire(
    value['secret_kind'] ?? value['kind'],
  );
  if (kind == null) return null;
  final body = (value['secret_body'] ?? value['body'])?.toString();
  final mediaUrl =
      (value['secret_media_url'] ?? value['media_url'])?.toString();
  final hasBody = body != null && body.trim().isNotEmpty;
  final hasMedia = mediaUrl != null && mediaUrl.trim().isNotEmpty;
  if (!hasBody && !hasMedia) return null;
  return CapsuleSecret(
    kind: kind,
    body: hasBody ? body : null,
    mediaUrl: hasMedia ? mediaUrl : null,
  );
}

// ---------------------------------------------------------------------------
// Sèvis la
// ---------------------------------------------------------------------------

class CapsuleService {
  CapsuleService._();
  static final CapsuleService instance = CapsuleService._();

  /// Kolòn meta yo sèlman: kliyan an pa janm mande kolòn sekrè yo.
  static const String _metaColumns =
      'id, message_id, conversation_id, sender_id, mode, unlock_at, '
      'is_opened, created_at';

  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Siyal lokal apre kreye/anile/louvri sou aparèy sa a:
  /// banner planifye a rafrechi lis li a. ( Pa realtime sèvè:
  /// `time_capsules` pa dwe nan piblikasyon realtime la. )
  Stream<void> get changes => _changes.stream;

  SupabaseClient get _client => Supabase.instance.client;

  String? get _uid => _client.auth.currentUser?.id;

  String _requireUid() {
    final uid = _uid;
    if (uid == null) {
      throw AuthException(AppSettings.instance.t('notSignedIn'));
    }
    return uid;
  }

  static String _newUuid() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-'
        '${hex(10, 16)}';
  }

  /// Kreye yon kapsil oswa yon mesaj planifye.
  ///
  /// - [secretKind] text: [text] obligatwa.
  /// - photo/voice: [mediaBytes] obligatwa, [text] = lejand
  ///   opsyonèl ( li rete sekrè tou, nan secret_body ).
  /// - [unlockAt] dwe nan fiti a ( chèk kliyan pou UX; sèvè a
  ///   dwe gen menm règ la an kontrent/RLS ).
  ///
  /// Lòd la: upload R2 ( kle o aza ) → insert mesaj la
  /// ( kind='capsule', body san sekrè ) → insert time_capsules.
  /// Si yon etap echwe, nou netwaye sa ki te fèt deja a.
  Future<CapsuleMeta> createCapsule({
    required String conversationId,
    required CapsuleMode mode,
    required DateTime unlockAt,
    String? text,
    List<int>? mediaBytes,
    List<List<int>>? mediaBytesList,
    List<({List<int> bytes, String ext, String contentType, bool isVideo})>?
        mediaItems,
    CapsuleSecretKind secretKind = CapsuleSecretKind.text,
    String? mediaExtension,
    String? mediaContentType,
    int durationMs = 0,
  }) async {
    final uid = _requireUid();
    final trimmed = text?.trim();
    if (secretKind == CapsuleSecretKind.text &&
        (trimmed == null || trimmed.isEmpty)) {
      throw ArgumentError('capsule text is empty');
    }
    final allMedia = <List<int>>[
      if (mediaBytes != null && mediaBytes.isNotEmpty) mediaBytes,
      ...?mediaBytesList?.where((b) => b.isNotEmpty),
      ...?mediaItems?.where((e) => e.bytes.isNotEmpty).map((e) => e.bytes),
    ];
    if (secretKind != CapsuleSecretKind.text && allMedia.isEmpty) {
      throw ArgumentError('capsule media is empty');
    }
    if (!unlockAt.isAfter(DateTime.now())) {
      throw ArgumentError('capsule unlockAt must be in the future');
    }

    final messageId = _newUuid();
    String? mediaRef;
    final uploadedRefs = <String>[];
    var messageInserted = false;
    try {
      if (allMedia.isNotEmpty) {
        final ext = (mediaExtension ??
                (secretKind == CapsuleSecretKind.voice ? 'm4a' : 'jpg'))
            .replaceAll('.', '')
            .toLowerCase();
        final contentType = mediaContentType ??
            (secretKind == CapsuleSecretKind.voice
                ? 'audio/mp4'
                : 'image/jpeg');
        final items = mediaItems
            ?.where((e) => e.bytes.isNotEmpty)
            .toList(growable: false);
        if (items != null && items.isNotEmpty) {
          for (final item in items) {
            final ref = await R2MediaService.instance.uploadBytes(
              kind: 'chat',
              key: 'chat/$uid/capsule-${_newUuid()}.${item.ext}',
              bytes: item.bytes,
              contentType: item.contentType,
              conversationId: conversationId,
            );
            uploadedRefs.add(item.isVideo ? 'v:$ref' : ref);
          }
        } else {
          for (final bytes in allMedia) {
            uploadedRefs.add(await R2MediaService.instance.uploadBytes(
              kind: 'chat',
              key: 'chat/$uid/capsule-${_newUuid()}.$ext',
              bytes: bytes,
              contentType: contentType,
              conversationId: conversationId,
            ));
          }
        }
        mediaRef = uploadedRefs.length == 1
            ? uploadedRefs.single
            : jsonEncode(uploadedRefs);
      }

      final payload = CapsulePayload(
        mode: mode,
        unlockAt: unlockAt,
        durationMs: secretKind == CapsuleSecretKind.voice ? durationMs : 0,
      );
      // Mode scheduled: PA GEN mesaj ditou anvan lè a (envizib
      // pou B nèt, aperçu/push tou); cron sèvè a kreye mesaj la
      // lè unlock_at rive (process_due_capsules nan sql-vag2).
      // Mode capsule: menm chan ak chat_service `_messageRow` yo.
      if (mode == CapsuleMode.capsule) {
        await _client.from('messages').insert({
          'id': messageId,
          'conversation_id': conversationId,
          'sender_id': uid,
          'kind': capsuleKind,
          'body': payload.encode(),
          'reply_to': null,
        }).timeout(const Duration(seconds: 20));
        messageInserted = true;
      }

      final row = await _client
          .from('time_capsules')
          .insert({
            'message_id': messageId,
            'conversation_id': conversationId,
            'sender_id': uid,
            'mode': mode.wire,
            'unlock_at': unlockAt.toUtc().toIso8601String(),
            'secret_body': trimmed ?? '',
            'secret_media_url': mediaRef,
            'secret_kind': secretKind.wire,
          })
          .select(_metaColumns)
          .single()
          .timeout(const Duration(seconds: 20));
      _changes.add(null);
      return CapsuleMeta.fromRow(Map<String, dynamic>.from(row));
    } catch (_) {
      // Netwayaj: pa kite mesaj kadnase san sekrè, ni medya òfelen.
      if (messageInserted) {
        try {
          await _client
              .from('messages')
              .delete()
              .eq('id', messageId)
              .eq('sender_id', uid);
        } catch (_) {}
      }
      for (final ref in uploadedRefs) {
        await R2MediaService.instance.deleteRef(ref);
      }
      rethrow;
    }
  }

  /// Anile pwòp kapsil/planifye w anvan lè ouvèti a.
  /// Efase liy time_capsules la epi mesaj la. RLS la dwe pèmèt
  /// sender a efase toude anvan unlock_at ( gade rapò a: yon RPC
  /// atomik `cancel_time_capsule` ta pi pwòp; medya R2 a rete
  /// òfelen paske kliyan an pa ka li secret_media_url la pou
  /// efase l — netwayaj sèvè a dwe pran l ).
  Future<void> cancelCapsule(String messageId) async {
    final uid = _requireUid();
    final row = await _client
        .from('time_capsules')
        .select(_metaColumns)
        .eq('message_id', messageId)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    if (row == null) {
      throw StateError('capsule not found');
    }
    final meta = CapsuleMeta.fromRow(Map<String, dynamic>.from(row));
    if (meta.senderId != uid) {
      throw StateError('capsule is not yours');
    }
    if (!meta.unlockAt.isAfter(DateTime.now())) {
      throw StateError('capsule already unlocked');
    }
    final deletedCapsule = await _client
        .from('time_capsules')
        .delete()
        .eq('message_id', messageId)
        .eq('sender_id', uid)
        .select(_metaColumns)
        .timeout(const Duration(seconds: 15));
    if (deletedCapsule.isEmpty) {
      throw StateError('capsule cancel refused');
    }
    final deletedMessage = await _client
        .from('messages')
        .delete()
        .eq('id', messageId)
        .eq('sender_id', uid)
        .select('id')
        .timeout(const Duration(seconds: 15));
    if (deletedMessage.isEmpty) {
      throw StateError('capsule message cancel refused');
    }
    _changes.add(null);
  }

  /// Mesaj planifye mwen yo ki poko rive, nan diskisyon sa a,
  /// pi pre a an premye. Sèlman kolòn meta yo.
  Future<List<CapsuleMeta>> myScheduled(String conversationId) async {
    final uid = _requireUid();
    final rows = await _client
        .from('time_capsules')
        .select(_metaColumns)
        .eq('conversation_id', conversationId)
        .eq('sender_id', uid)
        .eq('mode', CapsuleMode.scheduled.wire)
        .eq('is_opened', false)
        .gt('unlock_at', DateTime.now().toUtc().toIso8601String())
        .order('unlock_at', ascending: true)
        .timeout(const Duration(seconds: 15));
    return rows
        .map((row) => CapsuleMeta.fromRow(Map<String, dynamic>.from(row)))
        .toList();
  }

  /// Menm lis la kòm stream: li emèt touswit, epi chak fwa yon
  /// aksyon kapsil fèt sou aparèy sa a ( kreye/anile/louvri ).
  Stream<List<CapsuleMeta>> myScheduledStream(String conversationId) async* {
    yield await myScheduled(conversationId);
    await for (final _ in changes) {
      yield await myScheduled(conversationId);
    }
  }

  /// Louvri yon kapsil via RPC a. Sèvè a deside ak pwòp lè l:
  /// si li refize ( null oswa erè `capsule_locked` ), nou leve
  /// [CapsuleLockedException] epi kat la rete kadnase — menm si
  /// revèy telefòn lan di lè a rive deja.
  Future<CapsuleSecret> openCapsule(String messageId) async {
    _requireUid();
    Object? raw;
    try {
      raw = await _client.rpc('open_time_capsule', params: {
        'p_message_id': messageId
      }).timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      if (error.message.contains('capsule_locked')) {
        throw const CapsuleLockedException();
      }
      rethrow;
    }
    final secret = parseCapsuleSecret(raw);
    if (secret == null) {
      throw const CapsuleLockedException();
    }
    _changes.add(null);
    return secret;
  }
}
