import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'ken_log.dart';

/// Vag 2 #2 — Vibe/Mood 24h: yon emoji + yon ti nòt (≤40 karaktè)
/// ki rete anlè avatar moun lan pandan 24 èdtan, apre li disparèt.
///
/// Tab sèvè a: `public.user_vibes(user_id uuid PK, emoji text,
/// note text, expires_at timestamptz, updated_at timestamptz)`.
/// RLS: tout moun konekte li vibe ki poko ekspire yo
/// (`expires_at > now()`), chak moun ekri/efase pa l sèlman.
/// Realtime aktive sou tab la. Admin pa gen aksè espesyal:
/// li wè menm vibe tout moun wè yo, anyen anplis.
///
/// Fichye sa a gen 3 pati:
/// 1. [UserVibe] — modèl yon vibe.
/// 2. [VibeLogic] — lojik pi (validasyon, ekspirasyon, premye mo),
///    san Supabase, testab nan `test/vag2_vibe_test.dart`.
/// 3. [VibeService] — singleton: fetch + realtime, publish/clear.

/// Yon vibe aktif (oswa ki fèk ekspire) yon itilizatè.
class UserVibe {
  const UserVibe({
    required this.userId,
    required this.emoji,
    required this.note,
    required this.expiresAt,
    required this.updatedAt,
    this.glow,
  });

  final String userId;
  final String emoji;

  /// Ti nòt la, ≤ [VibeLogic.maxNoteLength] karaktè (ka vid).
  final String note;
  final DateTime expiresAt;
  final DateTime updatedAt;
  final String? glow; // or|rose|bleu

  /// True si vibe la deja ekspire nan moman [now] la
  /// (pa defo: kounya). Ekspirasyon an enklizif: nan egzakteman
  /// `expiresAt`, vibe la fini (menm règ ak RLS `expires_at > now()`).
  bool isExpired([DateTime? now]) =>
      !expiresAt.isAfter(now ?? DateTime.now());

  /// Tan ki rete anvan ekspirasyon an; zewo si deja ekspire.
  Duration remaining([DateTime? now]) {
    final left = expiresAt.difference(now ?? DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Premye mo nòt la pou bil la anlè avatar a (gade
  /// [VibeLogic.firstWords]).
  String get firstWords => VibeLogic.firstWords(note);

  Map<String, dynamic> toRow() => {
    'user_id': userId,
    'emoji': emoji,
    'note': note,
    'expires_at': expiresAt.toUtc().toIso8601String(),
    'updated_at': updatedAt.toUtc().toIso8601String(),
    'glow': glow,
  };

  /// Li yon liy `user_vibes`. Retounen null si liy la pa valab
  /// (chan manke / dat pa lizib) olye l krache UI a — yon liy
  /// etranje oswa yon ansyen vèsyon pa dwe kase lis la.
  static UserVibe? fromRow(Map<String, dynamic> row) {
    final userId = row['user_id']?.toString() ?? '';
    final emoji = row['emoji']?.toString() ?? '';
    if (userId.isEmpty || emoji.isEmpty) return null;
    final expiresAt = DateTime.tryParse(row['expires_at']?.toString() ?? '');
    if (expiresAt == null) return null;
    final updatedAt =
        DateTime.tryParse(row['updated_at']?.toString() ?? '') ?? expiresAt;
    return UserVibe(
      userId: userId,
      emoji: emoji,
      note: row['note']?.toString() ?? '',
      expiresAt: expiresAt.toLocal(),
      updatedAt: updatedAt.toLocal(),
      glow: row['glow']?.toString(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is UserVibe &&
      other.userId == userId &&
      other.emoji == emoji &&
      other.note == note &&
      other.expiresAt == expiresAt &&
      other.updatedAt == updatedAt && other.glow == glow;

  @override
  int get hashCode =>
      Object.hash(userId, emoji, note, expiresAt, updatedAt, glow);

  @override
  String toString() => 'UserVibe($userId, $emoji, "$note", $expiresAt)';
}

/// Erè vibe ak mesaj pare pou montre moun lan (tradwi).
class VibeException implements Exception {
  const VibeException(this.message);

  /// Mesaj tradwi pare pou UI a (snackbar).
  final String message;

  @override
  String toString() => message;
}

/// Lojik pi vibe la: okenn Supabase, okenn UI — tout testab.
class VibeLogic {
  VibeLogic._();

  /// Emoji chips yo chwazi nan fèy « Mon vibe (24h) » la.
  static const List<String> emojis = [
    '🎧',
    '🔥',
    '💜',
    '😴',
    '🚗',
    '🎮',
    '💼',
    '☕',
    '😊',
    '🤫',
  ];

  /// Longè maksimòm nòt la (karaktè), menm limit ak sèvè a.
  static const int maxNoteLength = 40;

  /// Dire yon vibe: 24 èdtan apati piblikasyon an.
  static const Duration duration = Duration(hours: 24);

  /// Kantite mo maksimòm bil la montre anlè avatar a.
  static const int bubbleMaxWords = 2;

  /// Longè yon tèks an karaktè (runes): yon emoji nan nòt la
  /// konte pou 1, pa 2 tankou `String.length` (UTF-16).
  static int charLength(String text) => text.runes.length;

  /// Nòt la netwaye: espas devan/dèyè retire, espas doub
  /// (tab, nouvo liy) vin yon sèl espas.
  static String normalizeNote(String note) =>
      note.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// True si nòt la (apre netwayaj) pa depase limit la.
  /// Yon nòt vid valab: emoji a pou kont li sifi.
  static bool isValidNote(String note) =>
      charLength(normalizeNote(note)) <= maxNoteLength;

  /// True si emoji a nan lis chips yo. Sèlman emoji sa yo ka
  /// pibliye; yon vibe sèvè ak yon lòt emoji (vèsyon pi nouvo)
  /// rete afichab kanmenm — validasyon an se pou piblikasyon.
  static bool isValidEmoji(String emoji) => emojis.contains(emoji);

  /// Dat ekspirasyon yon vibe ki pibliye nan [now].
  static DateTime expiresAtFrom(DateTime now) => now.add(duration);

  /// Premye mo nòt la pou bil la: jous [bubbleMaxWords] mo,
  /// san « … » (UI a koupe ak ellipsis si l twò long).
  /// Nòt vid → chèn vid (bil la montre emoji a sèlman).
  static String firstWords(String note, {int maxWords = bubbleMaxWords}) {
    final clean = normalizeNote(note);
    if (clean.isEmpty || maxWords <= 0) return '';
    final words = clean.split(' ');
    if (words.length <= maxWords) return clean;
    return words.take(maxWords).join(' ');
  }

  /// Tan ki rete a an èdtan/minit antye pou tèks « Encore X h ».
  /// `hours` = èdtan konplè ki rete yo (0 si mwens pase 1 h),
  /// `minutes` = minit ki rete yo lè mwens pase 1 h (1–59,
  /// awondi anlè pou « Encore 0 min » pa janm parèt pandan
  /// vibe la vivan). Toude zewo = ekspire.
  static ({int hours, int minutes}) remainingParts(Duration remaining) {
    if (remaining <= Duration.zero) return (hours: 0, minutes: 0);
    if (remaining >= const Duration(hours: 1)) {
      return (hours: remaining.inHours, minutes: 0);
    }
    final minutes = (remaining.inSeconds + 59) ~/ 60;
    return (hours: 0, minutes: minutes < 1 ? 1 : minutes);
  }

  /// Retire vibe ki ekspire yo nan [vibes] nan moman [now] la.
  /// Retounen menm map la si anyen pa chanje (pa gen rebuild
  /// initil), sinon yon nouvo map san modifikasyon.
  static Map<String, UserVibe> pruneExpired(
    Map<String, UserVibe> vibes,
    DateTime now,
  ) {
    if (!vibes.values.any((vibe) => vibe.isExpired(now))) return vibes;
    return Map<String, UserVibe>.unmodifiable({
      for (final entry in vibes.entries)
        if (!entry.value.isExpired(now)) entry.key: entry.value,
    });
  }

  /// Aplike yon liy sèvè (fetch oswa realtime insert/update)
  /// sou [vibes]: ajoute/ranplase vibe moun lan, oswa retire l
  /// si liy la deja ekspire / pa valab. Pi: retounen yon nouvo
  /// map san modifikasyon, oswa menm map la si anyen pa chanje.
  static Map<String, UserVibe> applyRow(
    Map<String, UserVibe> vibes,
    Map<String, dynamic> row,
    DateTime now,
  ) {
    final vibe = UserVibe.fromRow(row);
    if (vibe == null) return vibes;
    if (vibe.isExpired(now)) return removeUser(vibes, vibe.userId);
    if (vibes[vibe.userId] == vibe) return vibes;
    return Map<String, UserVibe>.unmodifiable({...vibes, vibe.userId: vibe});
  }

  /// Retire vibe [userId] a (realtime delete / clear lokal).
  /// Retounen menm map la si moun lan pa t gen vibe.
  static Map<String, UserVibe> removeUser(
    Map<String, UserVibe> vibes,
    String userId,
  ) {
    if (!vibes.containsKey(userId)) return vibes;
    return Map<String, UserVibe>.unmodifiable({...vibes}..remove(userId));
  }
}

/// Sèvis vibe la: singleton, sèvè a se sèl sous verite a.
///
/// Sik lavi (kowòdonatè a branche l):
/// - [start] apre koneksyon an (shell la monte) — fetch tout
///   vibe aktif yo + abònman realtime. Idanpotan: rele l plizyè
///   fwa ak menm kont lan pa kreye dezyèm kanal.
/// - [stop] anvan dekoneksyon an — koupe kanal la, vide eta a.
/// - Si kont lan chanje san [stop], [start] detekte nouvo uid la
///   epi li ranplase kanal la pou kont li.
class VibeService {
  VibeService._();
  static final VibeService instance = VibeService._();

  SupabaseClient get _client => Supabase.instance.client;

  /// Tout vibe aktif yo, pa user_id. Map san modifikasyon;
  /// chak chanjman bay yon nouvo map (ValueListenableBuilder).
  final ValueNotifier<Map<String, UserVibe>> vibesNotifier =
      ValueNotifier<Map<String, UserVibe>>(const {});

  /// Vibe pa mwen an (null si m pa genyen / li ekspire).
  final ValueNotifier<UserVibe?> myVibeNotifier =
      ValueNotifier<UserVibe?>(null);

  final StreamController<Map<String, UserVibe>> _vibesController =
      StreamController<Map<String, UserVibe>>.broadcast();

  /// Menm done ak [vibesNotifier], kòm stream (chak chanjman
  /// voye nouvo map la; pa gen replay pou nouvo abòne yo —
  /// li [vibes] an premye si w bezwen eta aktyèl la).
  Stream<Map<String, UserVibe>> get vibesStream => _vibesController.stream;

  /// Tout vibe aktif yo kounya a, pa user_id.
  Map<String, UserVibe> get vibes => vibesNotifier.value;

  /// Vibe pa mwen an kounya a, oswa null.
  UserVibe? get myVibe => myVibeNotifier.value;

  /// Vibe aktif [userId] a, oswa null (pa genyen / ekspire).
  UserVibe? vibeFor(String userId) {
    final vibe = vibes[userId];
    if (vibe == null || vibe.isExpired()) return null;
    return vibe;
  }

  RealtimeChannel? _channel;
  String? _channelUid;
  Timer? _pruneTimer;
  bool _fetching = false;

  String? get _uid {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      // Supabase poko inisyalize (tès): pa gen kont.
      return null;
    }
  }

  /// Kòmanse (oswa re-kòmanse si kont lan chanje): fetch vibe
  /// aktif yo + kanal realtime la. San kont konekte, li vide
  /// eta a epi li pa fè anyen.
  Future<void> start() async {
    final uid = _uid;
    if (uid == null) {
      await stop();
      return;
    }
    if (_channel != null && _channelUid == uid) {
      // Deja ap mache pou kont sa a: senpleman rafrechi.
      await refresh();
      return;
    }
    await _closeChannel();
    _setVibes(const {});
    _channelUid = uid;
    final channel = _client.channel('ken-user-vibes-$uid');
    _channel = channel;
    channel.onPostgresChanges(
      event: PostgresChangeEvent.all,
      schema: 'public',
      table: 'user_vibes',
      callback: _onRealtime,
    );
    channel.subscribe();
    await refresh();
  }

  /// Kanpe tout bagay: kanal realtime la koupe, eta a vide.
  /// Kowòdonatè a rele l anvan logout la (menm jan ak
  /// LiveLocationService.stopAll).
  Future<void> stop() async {
    await _closeChannel();
    _pruneTimer?.cancel();
    _pruneTimer = null;
    _setVibes(const {});
  }

  Future<void> _closeChannel() async {
    final channel = _channel;
    _channel = null;
    _channelUid = null;
    if (channel != null) {
      try {
        await _client.removeChannel(channel);
      } catch (e) {
        logError('vibeRemoveChannel', e);
      }
    }
  }

  /// Re-chaje tout vibe aktif yo apati sèvè a. Si rezo a echwe,
  /// ansyen eta a rete (pa gen flash vid) epi erè a anrejistre.
  Future<void> refresh() async {
    if (_uid == null || _fetching) return;
    _fetching = true;
    try {
      final rows = await _client
          .from('user_vibes')
          .select()
          .gt('expires_at', DateTime.now().toUtc().toIso8601String())
          .timeout(const Duration(seconds: 15));
      final now = DateTime.now();
      var next = <String, UserVibe>{};
      for (final row in rows) {
        final vibe = UserVibe.fromRow(Map<String, dynamic>.from(row));
        if (vibe != null && !vibe.isExpired(now)) {
          next[vibe.userId] = vibe;
        }
      }
      _setVibes(Map<String, UserVibe>.unmodifiable(next));
    } catch (e) {
      logError('vibeRefresh', e);
    } finally {
      _fetching = false;
    }
  }

  void _onRealtime(PostgresChangePayload payload) {
    final now = DateTime.now();
    if (payload.eventType == PostgresChangeEvent.delete) {
      // user_id se PK a: li prezan nan oldRecord menm san
      // replica identity full.
      final userId = payload.oldRecord['user_id']?.toString();
      if (userId == null || userId.isEmpty) return;
      _setVibes(VibeLogic.removeUser(vibes, userId));
      return;
    }
    final row = Map<String, dynamic>.from(payload.newRecord);
    if (row.isEmpty) return;
    _setVibes(VibeLogic.applyRow(vibes, row, now));
  }

  /// Pibliye (oswa ranplase) vibe pa mwen an pou 24 èdtan.
  /// Voye [VibeException] ak mesaj tradwi si validasyon an oswa
  /// sèvè a echwe; eta lokal la chanje sèlman apre sèvè a
  /// konfime (realtime la ap konfime l tou, san doublon).
  Future<UserVibe> publish(String emoji, String note, {String? glow}) async {
    final t = AppSettings.instance.t;
    final uid = _uid;
    if (uid == null) throw VibeException(t('notSignedIn'));
    if (!VibeLogic.isValidEmoji(emoji)) {
      throw VibeException(t('vibeInvalidEmoji'));
    }
    final cleanNote = VibeLogic.normalizeNote(note);
    if (!VibeLogic.isValidNote(cleanNote)) {
      throw VibeException(t('vibeNoteTooLong'));
    }
    final now = DateTime.now();
    final vibe = UserVibe(
      userId: uid,
      emoji: emoji,
      note: cleanNote,
      expiresAt: VibeLogic.expiresAtFrom(now),
      updatedAt: now,
      glow: glow,
    );
    try {
      final row = await _client
          .from('user_vibes')
          .upsert(vibe.toRow())
          .select()
          .single()
          .timeout(const Duration(seconds: 15));
      final saved =
          UserVibe.fromRow(Map<String, dynamic>.from(row)) ?? vibe;
      _setVibes(VibeLogic.applyRow(vibes, saved.toRow(), DateTime.now()));
      return saved;
    } on VibeException {
      rethrow;
    } catch (e) {
      logError('vibePublish', e);
      throw VibeException(t('vibePublishFailed'));
    }
  }

  /// Efase vibe pa mwen an touswit (sèvè + lokal).
  /// San erè si m pa t gen vibe. Voye [VibeException] si
  /// sèvè a echwe (vibe la rete parèt, jan sèvè a di l).
  Future<void> clear() async {
    final uid = _uid;
    if (uid == null) {
      throw VibeException(AppSettings.instance.t('notSignedIn'));
    }
    try {
      await _client
          .from('user_vibes')
          .delete()
          .eq('user_id', uid)
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('vibeClear', e);
      throw VibeException(AppSettings.instance.t('vibeClearFailed'));
    }
    _setVibes(VibeLogic.removeUser(vibes, uid));
  }

  /// Mete nouvo eta a: notifier yo, stream lan, epi timer
  /// netwayaj la pwograme sou pwochen ekspirasyon an pou bil
  /// yo disparèt pou kont yo menm san evènman realtime.
  void _setVibes(Map<String, UserVibe> next) {
    final pruned = VibeLogic.pruneExpired(next, DateTime.now());
    if (!identical(pruned, vibesNotifier.value)) {
      vibesNotifier.value = pruned;
      if (!_vibesController.isClosed) _vibesController.add(pruned);
    }
    final uid = _uid;
    final mine = uid == null ? null : pruned[uid];
    if (myVibeNotifier.value != mine) {
      myVibeNotifier.value = mine;
    }
    _schedulePrune(pruned);
  }

  void _schedulePrune(Map<String, UserVibe> current) {
    _pruneTimer?.cancel();
    _pruneTimer = null;
    if (current.isEmpty) return;
    final now = DateTime.now();
    DateTime? nearest;
    for (final vibe in current.values) {
      if (nearest == null || vibe.expiresAt.isBefore(nearest)) {
        nearest = vibe.expiresAt;
      }
    }
    if (nearest == null) return;
    var delay = nearest.difference(now) + const Duration(seconds: 1);
    if (delay.isNegative) delay = const Duration(seconds: 1);
    _pruneTimer = Timer(delay, () {
      _setVibes(vibesNotifier.value);
    });
  }
}
