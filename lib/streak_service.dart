import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Vag 2 #9 — Streak & Kat Souvni (lekti sèlman).
///
/// Kalkil streak la fèt SOU SÈVÈ a (kowòdonatè SQL): li monte sèlman
/// lè toude patisipan yo voye mesaj menm jou a (lè Ayiti,
/// America/Port-au-Prince — PA UTC: limit UTC a tonbe 19:00 Ayiti
/// epi li te fè streak la monte a 2 menm jou lokal la), li reset si
/// plis pase 1 jou pase san toude pale. Kliyan an PA JANM ekri nan
/// `conversation_streaks`: li li l (fetch + realtime), li rele RPC
/// `conversation_memories`, epi li li foto/vokal yo nan `messages`
/// pou galri Kat Souvni an.
///
/// Tab sèvè (kowòdonatè):
///   public.conversation_streaks(conversation_id PK, streak_count,
///     best_streak, last_active_date, last_sender_a_date,
///     last_sender_b_date, updated_at) — RLS patisipan sèlman.
///   RPC public.conversation_memories(p_conversation_id uuid) →
///     first_message_at, total_messages, total_voice, total_photos
///     (san mesaj efase ni kapsil fèmen — sèvè a filtre).

/// Yon liy streak yon diskisyon.
class ConversationStreak {
  const ConversationStreak({
    required this.conversationId,
    required this.count,
    required this.best,
    this.lastActiveDate,
    this.lastSenderADate,
    this.lastSenderBDate,
    this.updatedAt,
  });

  final String conversationId;

  /// Streak aktyèl la jan sèvè a kalkile l (jou youn apre lòt).
  final int count;

  /// Pi gwo streak yo janm rive (rekò).
  final int best;

  /// Dènye jou (lè Ayiti, dat sèlman) toude te voye mesaj.
  final DateTime? lastActiveDate;
  final DateTime? lastSenderADate;
  final DateTime? lastSenderBDate;
  final DateTime? updatedAt;

  /// Streak la toujou vivan jodi a (Ayiti) oswa yè?
  bool get alive => StreakLogic.streakAlive(lastActiveDate, DateTime.now());

  /// Kantite pou montre: 0 si 1 jou pase san toude text (règ Kendy),
  /// menm si sèvè a poko reset liy lan. Korije tou ansyen liy UTC yo
  /// ki te konte « demen » anvan minwi lokal la.
  int get displayCount =>
      StreakLogic.effectiveCount(count, lastActiveDate, DateTime.now());

  /// Rekò pou montre, ak menm koreksyon ansyen liy UTC yo.
  int get displayBest =>
      StreakLogic.effectiveBest(best, count, lastActiveDate, DateTime.now());

  factory ConversationStreak.fromRow(Map<String, dynamic> row) {
    int asInt(Object? v) => (v as num?)?.toInt() ?? 0;
    return ConversationStreak(
      conversationId: row['conversation_id']?.toString() ?? '',
      count: asInt(row['streak_count']),
      best: asInt(row['best_streak']),
      lastActiveDate: StreakLogic.parseDate(row['last_active_date']),
      lastSenderADate: StreakLogic.parseDate(row['last_sender_a_date']),
      lastSenderBDate: StreakLogic.parseDate(row['last_sender_b_date']),
      updatedAt: StreakLogic.parseDate(row['updated_at']),
    );
  }
}

/// Rezilta RPC `conversation_memories`: chif Kat Souvni an.
class ConversationMemories {
  const ConversationMemories({
    this.firstMessageAt,
    this.totalMessages = 0,
    this.totalVoice = 0,
    this.totalPhotos = 0,
  });

  /// Premye jou yo te pale (null si poko gen mesaj).
  final DateTime? firstMessageAt;
  final int totalMessages;
  final int totalVoice;
  final int totalPhotos;

  /// RPC a ka retounen yon Map, oswa yon Lis ak yon sèl Map ladan l
  /// (selon si fonksyon SQL la `returns table` oswa `returns jsonb`).
  factory ConversationMemories.fromRpc(Object? raw) {
    Map<String, dynamic>? map;
    if (raw is Map) {
      map = raw.map((k, v) => MapEntry(k.toString(), v));
    } else if (raw is List && raw.isNotEmpty && raw.first is Map) {
      map = (raw.first as Map).map((k, v) => MapEntry(k.toString(), v));
    }
    if (map == null) return const ConversationMemories();
    int asInt(Object? v) => (v as num?)?.toInt() ?? 0;
    final first = map['first_message_at'];
    return ConversationMemories(
      firstMessageAt:
          first == null ? null : DateTime.tryParse(first.toString())?.toLocal(),
      totalMessages: asInt(map['total_messages']),
      totalVoice: asInt(map['total_voice']),
      totalPhotos: asInt(map['total_photos']),
    );
  }
}

/// Yon foto oswa yon vokal nan galri souvni an.
class SouvenirMedia {
  const SouvenirMedia({
    required this.id,
    required this.senderId,
    required this.kind,
    required this.mediaUrl,
    required this.durationMs,
    required this.createdAt,
  });

  final String id;
  final String senderId;

  /// 'photo' | 'voice' sèlman (galri a pa pran lòt kind).
  final String kind;

  /// Referans medya a jan l estoke: `r2://...` (nouvo) oswa URL
  /// https Supabase (ansyen) — dual-read via CachedNetImage /
  /// R2MediaService.resolve.
  final String mediaUrl;
  final int durationMs;
  final DateTime createdAt;

  bool get isPhoto => kind == 'photo';
  bool get isVoice => kind == 'voice';

  /// Retounen null si liy lan pa dwe parèt nan souvni an:
  /// lòt kind (kapsil enkli), mesaj efase pou tout moun, vue-unique
  /// (pa janm resisite yon foto/vokal vue-unique), oswa san medya.
  static SouvenirMedia? fromRow(Map<String, dynamic> row) {
    final kind = row['kind']?.toString() ?? '';
    if (kind != 'photo' && kind != 'voice') return null;
    if (row['deleted_for_everyone_at'] != null) return null;
    if (row['view_once'] == true) return null;
    final mediaUrl = row['media_url']?.toString() ?? '';
    if (mediaUrl.isEmpty) return null;
    final created = DateTime.tryParse(row['created_at']?.toString() ?? '');
    if (created == null) return null;
    return SouvenirMedia(
      id: row['id']?.toString() ?? '',
      senderId: row['sender_id']?.toString() ?? '',
      kind: kind,
      mediaUrl: mediaUrl,
      durationMs: (row['duration_ms'] as num?)?.toInt() ?? 0,
      createdAt: created.toLocal(),
    );
  }
}

/// Galri souvni an: foto yo apa, vokal yo apa (pi resan an premye).
class SouvenirGallery {
  const SouvenirGallery({this.photos = const [], this.voices = const []});

  final List<SouvenirMedia> photos;
  final List<SouvenirMedia> voices;

  bool get isEmpty => photos.isEmpty && voices.isEmpty;

  factory SouvenirGallery.fromRows(List<Map<String, dynamic>> rows) {
    final photos = <SouvenirMedia>[];
    final voices = <SouvenirMedia>[];
    for (final row in rows) {
      final media = SouvenirMedia.fromRow(row);
      if (media == null) continue;
      (media.isPhoto ? photos : voices).add(media);
    }
    int byNewest(SouvenirMedia a, SouvenirMedia b) =>
        b.createdAt.compareTo(a.createdAt);
    photos.sort(byNewest);
    voices.sort(byNewest);
    return SouvenirGallery(photos: photos, voices: voices);
  }
}

/// Lojik pi streak la (san Supabase, testab dirèkteman).
class StreakLogic {
  StreakLogic._();

  /// Dat UTC san lè a (minwi UTC menm jou a).
  static DateTime utcDay(DateTime value) {
    final utc = value.toUtc();
    return DateTime.utc(utc.year, utc.month, utc.day);
  }

  /// Jou kalandriye Ayiti (America/Port-au-Prince) pou yon enstan:
  /// EST (UTC-5), EDT (UTC-4) dezyèm dimanch mas 07:00 UTC rive
  /// premye dimanch novanm 06:00 UTC (règ DST Ayiti a).
  /// Retounen DateTime.utc(y, m, d) kòm etikèt jou a.
  static DateTime haitiDay(DateTime instant) {
    final utc = instant.toUtc();
    DateTime nthSundayUtc(int year, int month, int n, int hourUtc) {
      final first = DateTime.utc(year, month, 1);
      final offset = (DateTime.sunday - first.weekday) % 7;
      return DateTime.utc(year, month, 1 + offset + 7 * (n - 1), hourUtc);
    }

    final dstStart = nthSundayUtc(utc.year, 3, 2, 7);
    final dstEnd = nthSundayUtc(utc.year, 11, 1, 6);
    final offsetHours =
        (!utc.isBefore(dstStart) && utc.isBefore(dstEnd)) ? -4 : -5;
    final local = utc.add(Duration(hours: offsetHours));
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// Etikèt jou yon dat sèvè (yyyy-mm-dd): pran y/m/d jan yo ye a,
  /// san konvèsyon zòn ki ta deplase jou a.
  static DateTime serverDay(DateTime date) =>
      DateTime.utc(date.year, date.month, date.day);

  /// Parse yon dat sèvè: `2026-12-22`, timestamp ISO, oswa null.
  /// Dat sèlman an retounen kòm etikèt jou UTC (y/m/d egzak).
  static DateTime? parseDate(Object? raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final dateOnly = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(text);
    if (dateOnly != null) {
      return DateTime.utc(
        int.parse(dateOnly.group(1)!),
        int.parse(dateOnly.group(2)!),
        int.parse(dateOnly.group(3)!),
      );
    }
    return DateTime.tryParse(text);
  }

  /// Règ Kendy: 1 jou san toude text = streak la desann.
  /// Li vivan sèlman si dènye jou aktif la se jodi a (Ayiti) —
  /// depi nouvo jou a kòmanse san toude poko text, afichaj la
  /// tonbe a 0; lè toude text menm jou a, sèvè a kontinye l (+1
  /// si yè te aktif, sinon li rekòmanse a 1). Yon dat « demen »
  /// (ansyen liy UTC ki te konte anvan minwi lokal la) vivan tou,
  /// ak kantite a korije nan effectiveCount.
  static bool streakAlive(DateTime? lastActiveDate, DateTime now) {
    if (lastActiveDate == null) return false;
    final diff = haitiDay(now).difference(serverDay(lastActiveDate)).inDays;
    return diff <= 0;
  }

  /// Jou anplis ansyen kalkil UTC a te konte anvan lè a: si dènye
  /// jou aktif la apre jodi a Ayiti, kantite a gonfle pa diferans la
  /// (ex: 22 desanm 19:49 Ayiti = 23 desanm UTC → streak 2 olye 1).
  static int _futureExcess(DateTime? lastActiveDate, DateTime now) {
    if (lastActiveDate == null) return 0;
    final excess =
        serverDay(lastActiveDate).difference(haitiDay(now)).inDays;
    return excess > 0 ? excess : 0;
  }

  /// Kantite pou afiche: streak mouri = 0, menm si liy sèvè a
  /// poko reset (reset la fèt nan pwochen mesaj la), epi ansyen
  /// liy UTC yo korije pou jou lokal la poko fini a pa konte.
  static int effectiveCount(
    int count,
    DateTime? lastActiveDate,
    DateTime now,
  ) {
    if (count <= 0) return 0;
    if (!streakAlive(lastActiveDate, now)) return 0;
    final adjusted = count - _futureExcess(lastActiveDate, now);
    return adjusted < 0 ? 0 : adjusted;
  }

  /// Rekò pou afiche: si rekò a se streak aktyèl gonfle UTC a menm,
  /// retire jou anplis la; yon ansyen rekò lejitim rete jan l ye a.
  static int effectiveBest(
    int best,
    int count,
    DateTime? lastActiveDate,
    DateTime now,
  ) {
    if (best <= 0) return 0;
    if (best != count) return best;
    final adjusted = best - _futureExcess(lastActiveDate, now);
    return adjusted < 0 ? 0 : adjusted;
  }

  /// Badj la parèt apati 2 jou (1 jou se pa yon streak ankò).
  /// Nan header chat la ([inHeader]) li parèt depi 1 jou, pou yo
  /// wè flanm lan kòmanse epi yo anvi kenbe l.
  static bool badgeVisible(int count, {bool inHeader = false}) =>
      inHeader ? count >= 1 : count >= 2;

  /// Fòma kout yon kantite: 999 → « 999 », 1200 → « 1,2k »,
  /// 1500000 → « 1,5M ». Vigil desimal (fr/ht/es); en menm jan an
  /// pou badj la rete kout toupatou.
  static String formatCount(int count) {
    if (count < 1000) return '$count';
    if (count < 1000000) return _compact(count / 1000, 'k');
    return _compact(count / 1000000, 'M');
  }

  static String _compact(double value, String suffix) {
    final rounded = (value * 10).round() / 10;
    if (rounded == rounded.roundToDouble()) {
      return '${rounded.round()}$suffix';
    }
    return '${rounded.toStringAsFixed(1).replaceAll('.', ',')}$suffix';
  }

  /// Etikèt badj la: « 🔥 12 ».
  static String label(int count) => '🔥 ${formatCount(count)}';

  /// Dire yon vokal: 65000 ms → « 1:05 », 5000 → « 0:05 ».
  static String formatDurationMs(int durationMs) {
    if (durationMs <= 0) return '0:00';
    final totalSeconds = (durationMs / 1000).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  /// Dat souvni an: « 22/12/2026 » (fòma kout tout lang yo konprann).
  static String formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year}';
  }

  /// Kantite jou depi premye mesaj la (jou premye a = 1), an jou
  /// kalandriye LOKAL telefòn nan — pa UTC: a 19:49 Ayiti menm jou
  /// premye mesaj la, se toujou 1 jou, pa 2.
  static int daysTogether(DateTime firstMessageAt, DateTime today) {
    DateTime localDay(DateTime v) {
      final local = v.toLocal();
      return DateTime.utc(local.year, local.month, local.day);
    }

    final diff = localDay(today).difference(localDay(firstMessageAt)).inDays;
    return diff < 0 ? 1 : diff + 1;
  }
}

/// Sèvis streak/souvni an: lekti sèlman, tout sou sèvè a.
class StreakService {
  StreakService._();
  static final StreakService instance = StreakService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get _uid => _client.auth.currentUser?.id;

  /// Streak yon diskisyon, yon sèl lekti. Null si poko gen liy
  /// (yo poko janm toude pale menm jou) oswa si lekti a echwe:
  /// badj la jis pa parèt, okenn erè pa bloke chat la.
  Future<ConversationStreak?> fetch(String conversationId) async {
    if (_uid == null || conversationId.isEmpty) return null;
    try {
      final row = await _client
          .from('conversation_streaks')
          .select(
            'conversation_id, streak_count, best_streak, '
            'last_active_date, last_sender_a_date, last_sender_b_date, '
            'updated_at',
          )
          .eq('conversation_id', conversationId)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));
      if (row == null) return null;
      return ConversationStreak.fromRow(row);
    } catch (_) {
      return null;
    }
  }

  /// Streak plizyè diskisyon an yon sèl query (lis Discussions la):
  /// kle = conversation_id. Diskisyon san streak pa nan map la.
  Future<Map<String, ConversationStreak>> fetchMany(
    List<String> conversationIds,
  ) async {
    final ids = conversationIds.where((id) => id.isNotEmpty).toSet().toList();
    if (_uid == null || ids.isEmpty) return const {};
    try {
      final rows = await _client
          .from('conversation_streaks')
          .select(
            'conversation_id, streak_count, best_streak, '
            'last_active_date, last_sender_a_date, last_sender_b_date, '
            'updated_at',
          )
          .inFilter('conversation_id', ids)
          .timeout(const Duration(seconds: 10));
      return {
        for (final row in rows)
          if ((row['conversation_id']?.toString() ?? '').isNotEmpty)
            row['conversation_id'].toString():
                ConversationStreak.fromRow(row),
      };
    } catch (_) {
      return const {};
    }
  }

  /// Stream streak yon diskisyon: fetch touswit, apre realtime
  /// (insert/update/delete sou liy lan). Emèt null lè poko gen
  /// streak. Rekoneksyon realtime la re-fetch pou pa rate anyen.
  Stream<ConversationStreak?> stream(String conversationId) {
    late StreamController<ConversationStreak?> controller;
    RealtimeChannel? channel;
    var closed = false;
    var hasValue = false;
    ConversationStreak? last;

    void emit(ConversationStreak? value) {
      if (closed) return;
      final same = hasValue &&
          value?.count == last?.count &&
          value?.best == last?.best &&
          value?.lastActiveDate == last?.lastActiveDate;
      if (same) return;
      hasValue = true;
      last = value;
      controller.add(value);
    }

    Future<void> refresh() async {
      final value = await fetch(conversationId);
      // Yon fetch ki echwe retounen null: nou pa efase yon streak
      // nou deja konnen pou yon koupe rezo pasajè.
      if (value == null && hasValue && last != null) return;
      emit(value);
    }

    controller = StreamController<ConversationStreak?>.broadcast(
      onListen: () {
        unawaited(refresh());
        try {
          channel = _client.channel(
            'ken-streak-$conversationId-'
            '${DateTime.now().microsecondsSinceEpoch}',
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversation_streaks',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                emit(null);
                return;
              }
              final row = payload.newRecord;
              if (row.isEmpty) {
                unawaited(refresh());
                return;
              }
              emit(ConversationStreak.fromRow(row));
            },
          );
          var firstSubscribe = true;
          channel!.subscribe((status, _) {
            if (status != RealtimeSubscribeStatus.subscribed) return;
            if (firstSubscribe) {
              firstSubscribe = false;
            } else {
              unawaited(refresh());
            }
          });
        } catch (_) {
          // Realtime pa disponib: fetch la deja bay valè a.
        }
      },
      onCancel: () {
        closed = true;
        final ch = channel;
        channel = null;
        if (ch != null) unawaited(_client.removeChannel(ch));
      },
    );
    return controller.stream;
  }

  /// Chif Kat Souvni an via RPC sèvè a. Null si RPC a poko la oswa
  /// li echwe: paj la montre galri a kanmenm, san chif yo.
  Future<ConversationMemories?> memories(String conversationId) async {
    if (_uid == null || conversationId.isEmpty) return null;
    try {
      final raw = await _client
          .rpc(
            'conversation_memories',
            params: {'p_conversation_id': conversationId},
          )
          .timeout(const Duration(seconds: 12));
      return ConversationMemories.fromRpc(raw);
    } catch (_) {
      return null;
    }
  }

  /// Galri foto/vokal diskisyon an (pi resan an premye, [limit]
  /// medya maksimòm). Mesaj efase, vue-unique ak kapsil yo pa
  /// janm ladan l (filtre query + filtre kliyan nan fromRow).
  Future<SouvenirGallery> gallery(
    String conversationId, {
    int limit = 120,
  }) async {
    if (_uid == null || conversationId.isEmpty) {
      return const SouvenirGallery();
    }
    try {
      final rows = await _client
          .from('messages')
          .select(
            'id, sender_id, kind, media_url, duration_ms, '
            'view_once, deleted_for_everyone_at, created_at',
          )
          .eq('conversation_id', conversationId)
          .inFilter('kind', const ['photo', 'voice'])
          .isFilter('deleted_for_everyone_at', null)
          .order('created_at', ascending: false)
          .limit(limit)
          .timeout(const Duration(seconds: 12));
      return SouvenirGallery.fromRows(rows);
    } catch (_) {
      return const SouvenirGallery();
    }
  }
}
