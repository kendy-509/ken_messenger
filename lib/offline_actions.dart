import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'offline_cache.dart';

/// Vag 1 ekip Offline (Pwen 3 + 4) — yon sèl file aksyon
/// pèsistan pou tout aksyon ki pa mesaj yo (Pwomès, Lis, Pin,
/// Moments Or, Chronologie, Anbyans, Anivèsè, pwofil, Vibe,
/// Intro, epi lòt ekip yo branche reyaksyon/edit/delete/block
/// sou menm API a).
///
/// Prensip (audit ekip-c-offline.md §3):
/// - File a rete anndan [OfflineCache] anba kle `ken_actions`
///   (shard `_ken` apa), mare ak kont lan (`owner`): lòt kont
///   pa janm li l, dekoneksyon/efase kont efase l ak shard la.
/// - Payload la toujou di eta ABSOLI final la vle a
///   (`is_done: true`, `status: 'accepted'`, `on: false`...),
///   janm « toggle »: yon retry apre repons pèdi rejwe menm
///   eta a, li pa janm vire l an kontrè.
/// - Coalescing pa `key`: yon sèl aksyon an atant pa kle,
///   dènye eta a genyen (accept → kept offline = sèlman kept
///   ki pati). Add+delete menm pin offline = toude anile.
/// - Klasifikasyon erè a se menm ak mesaj pending yo
///   ([isServerRefusal] / [isRetryableSendError]): erè rezo =
///   aksyon an rete `queued` ak backoff 15/30/60 s; refi sèvè
///   pwouve = `failed`, li rete nan file a (vizib, re-eseyab,
///   efasab), pa janm pèdi an silans, pa janm retry enfini.
/// - Executor ki poko anrejistre = aksyon an sote, li rete nan
///   file a, li pa bloke lòt yo; kou executor a anrejistre,
///   flush la re-deklanche pou kont li.
///
/// API obligatwa lòt ekip yo branche sou li:
/// ```dart
/// typedef OfflineActionExecutor =
///     Future<void> Function(Map<String, dynamic> payload);
/// OfflineActions.instance.register('reaction', (payload) async { ... });
/// await OfflineActions.instance.enqueue(
///   ownerId: uid, type: 'reaction', key: 'reaction:$messageId',
///   payload: {'message_id': messageId, 'emoji': '❤️'});
/// await OfflineActions.instance.flush(uid);
/// final pending = await OfflineActions.instance.pending(uid);
/// OfflineActions.instance.revision; // ValueNotifier<int>
/// ```
typedef OfflineActionExecutor = Future<void> Function(
    Map<String, dynamic> payload);

/// Konfli eta pwouve (egz. lòt moun lan deja anile pwomès la
/// pandan w te offline): aksyon an jete, eta sèvè a genyen,
/// resync la korije afichaj la. Se pa yon echèk: pa `failed`.
class OfflineActionConflict implements Exception {
  const OfflineActionConflict([this.message = 'conflict']);
  final String message;
  @override
  String toString() => 'OfflineActionConflict: $message';
}

/// Depandans poko rezoud (liy sèvè a poko kreye paske mesaj
/// kat la poko pati, oswa se pa bon kont lan ki konekte):
/// aksyon an rete `queued`, san konte kòm echèk, li re-eseye
/// pita (flush mesaj yo / backoff la).
class OfflineActionDeferred implements Exception {
  const OfflineActionDeferred([this.message = 'deferred']);
  final String message;
  @override
  String toString() => 'OfflineActionDeferred: $message';
}

/// Refi sèvè pwouve ke executor a detekte li menm (egz. update
/// `.select()` ki retounen 0 liy alòske liy la egziste = RLS
/// refize, fichye lokal an atant la disparèt): aksyon an vin
/// `failed` epi li rete nan file a.
class OfflineActionRefusal implements Exception {
  const OfflineActionRefusal([this.message = 'refused']);
  final String message;
  @override
  String toString() => 'OfflineActionRefusal: $message';
}

/// Rezilta onèt yon save ki pase nan file a (règ Kendy:
/// anrejistre = 100% san erè, konfimasyon an pa janm manti).
/// [saved] = sèvè a verifye liy la, aksyon an soti nan file a.
/// [queued] = poko rive sou sèvè a (siyal fèb/offline), li ap
/// pati lè siyal la tounen. [failed] = refi pwouve.
enum OfflineSaveOutcome { saved, queued, failed }

/// UUID v4 kliyan (menm resèt ak `ChatService.newMessageId`,
/// san enpòte chat_service la pou evite sik enpò): id nouvo liy
/// yo (pin, timeline, atik lis, fichye intro) fèt sou telefòn
/// lan depi enqueue a, upsert `ignoreDuplicates` sou sèvè a =
/// retry a pa janm kreye doublon.
String newOfflineUuid() {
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

Map<String, dynamic> _deepCopyMap(Map<dynamic, dynamic> raw) => {
      for (final entry in raw.entries)
        entry.key.toString(): _deepCopyValue(entry.value),
    };

Object? _deepCopyValue(Object? value) {
  if (value is Map) return _deepCopyMap(value);
  if (value is List) return [for (final e in value) _deepCopyValue(e)];
  return value;
}

/// Èske aksyon an ekspire anvan flush la? Sèlman aksyon ki
/// pote `expires_at` nan payload la (Anbyans/Vibe 24h, kalkile
/// nan moman desizyon an = enqueue a): si lè a pase, aksyon
/// an jete olye l resisite yon anbyans 2 jou apre.
bool offlineActionExpired(Map<String, dynamic> action, DateTime now) {
  final payload = action['payload'];
  if (payload is! Map) return false;
  final raw = payload['expires_at']?.toString();
  if (raw == null || raw.isEmpty) return false;
  final expires = DateTime.tryParse(raw);
  return expires != null && !expires.isAfter(now.toUtc());
}

/// Coalescing pi (testab san Supabase): mete [incoming] nan
/// [existing] epi retounen nouvo lis la.
///
/// - Menm `key` (pa vid) = yon sèl aksyon: dènye eta a ranplase
///   ansyen an, nan menm pozisyon FIFO a, ak `created_at`
///   orijinal la konsève men yon NOUVO `id` (si ansyen an te
///   an kou d-egzekisyon, rezilta li pa ka efase/make nouvo
///   eta a: merge flush la fèt pa id).
/// - `profile`: chan yo fizyone (`values`) — bio + aura +
///   birthday + triptych offline = yon sèl update.
/// - `promise_status`: `accepted_at` orijinal la konsève si
///   nouvo eta a pa pote pa l (accept → kept offline).
/// - `pin_delete` sou yon `pin_add` ki poko pati (menm key
///   `pin:<id>`) = toude anile, anyen pa pati sou sèvè a.
/// - Kle vid = pa coalesce (chak aksyon apa, FIFO konsève).
List<Map<String, dynamic>> coalesceOfflineActions(
  List<Map<String, dynamic>> existing,
  Map<String, dynamic> incoming,
) {
  final out = [for (final a in existing) _deepCopyMap(a)];
  final next = _deepCopyMap(incoming);
  final key = next['key']?.toString() ?? '';
  if (key.isEmpty) {
    out.add(next);
    return out;
  }
  final index = out.indexWhere((a) => a['key']?.toString() == key);
  if (index < 0) {
    out.add(next);
    return out;
  }
  final old = out[index];
  // Pin ajoute epi efase offline anvan l pati: toude anile.
  if (old['type'] == 'pin_add' && next['type'] == 'pin_delete') {
    out.removeAt(index);
    return out;
  }
  final oldPayload = old['payload'] is Map
      ? _deepCopyMap(old['payload'] as Map)
      : <String, dynamic>{};
  final newPayload = next['payload'] is Map
      ? _deepCopyMap(next['payload'] as Map)
      : <String, dynamic>{};
  if (next['type'] == 'profile') {
    final oldValues = oldPayload['values'] is Map
        ? _deepCopyMap(oldPayload['values'] as Map)
        : <String, dynamic>{};
    final newValues = newPayload['values'] is Map
        ? _deepCopyMap(newPayload['values'] as Map)
        : <String, dynamic>{};
    newPayload['values'] = {...oldValues, ...newValues};
  }
  if (next['type'] == 'promise_status' &&
      newPayload['accepted_at'] == null &&
      oldPayload['accepted_at'] != null) {
    newPayload['accepted_at'] = oldPayload['accepted_at'];
    if (newPayload['accepted_by'] == null) {
      newPayload['accepted_by'] = oldPayload['accepted_by'];
    }
  }
  out[index] = {
    ...next,
    'payload': newPayload,
    // Lè premye desizyon an konsève; id a nouvo (gade anwo a).
    'created_at': old['created_at'] ?? next['created_at'],
    'state': 'queued',
    'attempts': 0,
  };
  return out;
}

/// Motè file aksyon an. Yon sèl enstans pataje; chak sèvis
/// anrejistre executor kalite pa l yo (ken_features, vibe,
/// vag3, epi chat_service lòt ekip la).
class OfflineActions {
  OfflineActions._([OfflineCache? cache])
      : _cache = cache ?? OfflineCache.instance;

  static final OfflineActions instance = OfflineActions._();

  /// Enstans apa pou tès yo (kach ak dosye tanporè).
  factory OfflineActions.forTest(OfflineCache cache) => OfflineActions._(cache);

  final OfflineCache _cache;

  /// Monte chak fwa file a chanje (enqueue, flush, failed,
  /// chajman): stream yo re-emèt overlay a, UI a re-bati
  /// endikatè « ap pati / failed » yo.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Delè backoff retry a (menm ak mesaj pending yo: 15/30/60).
  /// Tès yo ka mete delè kout.
  List<Duration> backoffDelays = const [
    Duration(seconds: 15),
    Duration(seconds: 30),
    Duration(seconds: 60),
  ];

  /// Plafon rezonab: coalescing la anpeche eksplozyon an
  /// pratik. Si l rive, nou log li — nou pa janm jete yon
  /// aksyon an silans pou limit la.
  static const int maxActions = 200;

  final Map<String, OfflineActionExecutor> _executors = {};
  final Map<String, List<Map<String, dynamic>>> _memory = {};
  // Aksyon ki fèk pase sou sèvè a: overlay a kenbe yo yon ti
  // moman (15 s) jous emisyon realtime la konfime nouvo eta a,
  // sinon afichaj la ta flache tounen ansyen eta a ant flush
  // la ak realtime la. Pa nan pending(): yo deja pati.
  final Map<String, List<({Map<String, dynamic> action, DateTime at})>>
      _recentDone = {};
  final Map<String, Future<void>> _flushFutures = {};
  final Set<String> _flushAgain = {};
  final Set<String> _inFlightIds = {};
  final Map<String, Timer> _retryTimers = {};
  final Map<String, int> _backoffStep = {};
  Future<void> _mutationChain = Future<void>.value();
  String? _lastOwner;

  void _bump() => revision.value++;

  /// Anrejistre executor yon kalite aksyon. Kou li anrejistre,
  /// yon flush deklanche pou dènye kont yo te wè a: aksyon ki
  /// te sote paske executor a pa t la ankò yo pati pou kont yo.
  void register(String type, OfflineActionExecutor executor) {
    _executors[type] = executor;
    final owner = _lastOwner;
    if (owner != null && owner.isNotEmpty) {
      scheduleMicrotask(() => unawaited(flush(owner)));
    }
  }

  bool hasExecutor(String type) => _executors.containsKey(type);

  List<Map<String, dynamic>> _parseActions(Object? raw) {
    if (raw is! List) return [];
    return [
      for (final e in raw)
        if (e is Map && (e['type']?.toString() ?? '').isNotEmpty)
          _deepCopyMap(e),
    ];
  }

  Future<List<Map<String, dynamic>>> _load(String ownerId) async {
    _lastOwner = ownerId;
    final data = await _cache.load(ownerId);
    final actions = _parseActions(data?['ken_actions']);
    final before = _memory[ownerId];
    _memory[ownerId] = actions;
    if (before == null && actions.isNotEmpty) _bump();
    return [for (final a in actions) _deepCopyMap(a)];
  }

  /// Chaje file a an memwa (overlay senkron an bezwen l) epi
  /// retounen aksyon yo. Pa voye erè.
  Future<List<Map<String, dynamic>>> ensureLoaded(String ownerId) async {
    if (ownerId.isEmpty) return const [];
    try {
      return await _load(ownerId);
    } catch (_) {
      return pendingSync(ownerId);
    }
  }

  /// Aksyon an atant yo, senkron apati memwa a (pou overlay
  /// stream yo). Vid si file a poko chaje: [ensureLoaded] oswa
  /// [pending] chaje l, epi [revision] avèti lè l pare.
  List<Map<String, dynamic>> pendingSync(String ownerId) {
    final actions = _memory[ownerId];
    if (actions == null) return const [];
    return [for (final a in actions) _deepCopyMap(a)];
  }

  /// Aksyon pou overlay afichaj la: an atant yo + sa ki fèk
  /// pase yo (gras 15 s, gade [_recentDone]).
  List<Map<String, dynamic>> overlaySync(String ownerId) {
    final now = DateTime.now();
    final recent = _recentDone[ownerId];
    if (recent != null) {
      recent.removeWhere(
          (e) => now.difference(e.at) > const Duration(seconds: 15));
    }
    // Gras la anvan, pending yo apre: overlay yo aplike nan
    // lòd epi dènye a genyen — yon nouvo aksyon an atant
    // (egz. golden off) dwe genyen sou gras ansyen an (on).
    return [
      if (recent != null)
        for (final e in recent) _deepCopyMap(e.action),
      // Aksyon `failed` yo pa nan overlay a: yon refi pwouve pa
      // dwe montre fo eta a kòm si l sove (règ anrejistre 100%).
      // Endikatè failed yo li pendingSync() dirèkteman.
      for (final a in pendingSync(ownerId))
        if (a['state']?.toString() != 'failed') a,
    ];
  }

  /// Aksyon an atant kont lan (queued + failed), lòd FIFO.
  Future<List<Map<String, dynamic>>> pending(String ownerId) =>
      ensureLoaded(ownerId);

  Future<void> _persist(String ownerId, List<Map<String, dynamic>> actions) {
    _memory[ownerId] = [for (final a in actions) _deepCopyMap(a)];
    return _cache.saveMerged(ownerId, {
      'ken_actions': [for (final a in actions) _deepCopyMap(a)],
    });
  }

  /// Mete yon aksyon nan file a epi pèsiste l TOUSWIT (menm
  /// règ ak `_queuePending` mesaj yo: si app la mouri nan
  /// 2 segond yo, aksyon an pa pèdi). Retounen kou l pèsiste;
  /// flush la deklanche an background (online: li pati touswit,
  /// offline: li rete ak backoff la).
  Future<void> enqueue({
    required String ownerId,
    required String type,
    required String key,
    required Map<String, dynamic> payload,
  }) async {
    if (ownerId.isEmpty || type.isEmpty) return;
    _lastOwner = ownerId;
    final action = <String, dynamic>{
      'id': newOfflineUuid(),
      'type': type,
      'key': key,
      'payload': _deepCopyMap(payload),
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'state': 'queued',
      'attempts': 0,
    };
    final run = _mutationChain.then((_) async {
      final current = await _load(ownerId);
      // Pin an kou d-egzekisyon: delete la pa ka anile add la
      // (li ka deja rive sou sèvè a), li rete nan file a apre l.
      final inFlightPinAdd = type == 'pin_delete' &&
          current.any((a) =>
              a['key']?.toString() == key &&
              a['type'] == 'pin_add' &&
              _inFlightIds.contains(a['id']?.toString()));
      final next = inFlightPinAdd
          ? [...current, action]
          : coalesceOfflineActions(current, action);
      if (next.length > maxActions) {
        debugPrint(
            'OfflineActions: ${next.length} aksyon an atant pou $ownerId '
            '(plafon $maxActions depase, anyen pa jete)');
      }
      await _persist(ownerId, next);
      _bump();
    });
    _mutationChain = run.catchError((_) {});
    await run;
    unawaited(flush(ownerId));
  }

  /// Aplike rezilta yon aksyon sou lis AKTYÈL la (pa snapshot
  /// flush la): yon enqueue ki rive pandan egzekisyon an
  /// (nouvo id, nouvo eta) pa janm efase/make pa ansyen an.
  Future<void> _applyOutcome(
    String ownerId,
    String actionId, {
    bool drop = false,
    bool failed = false,
    String? error,
  }) {
    final run = _mutationChain.then((_) async {
      final current = await _load(ownerId);
      var changed = false;
      final next = <Map<String, dynamic>>[];
      for (final a in current) {
        if (a['id']?.toString() != actionId) {
          next.add(a);
          continue;
        }
        changed = true;
        if (drop) continue;
        next.add({
          ...a,
          if (failed) 'state': 'failed',
          'attempts': ((a['attempts'] as num?)?.toInt() ?? 0) + 1,
          if (error != null) 'last_error': error,
        });
      }
      if (!changed) return;
      await _persist(ownerId, next);
      _bump();
    });
    _mutationChain = run.catchError((_) {});
    return run;
  }

  /// Voye aksyon queued yo, FIFO. Chak aksyon endepandan: yon
  /// pin bloke pa bloke yon block (coalescing la garanti yon
  /// sèl aksyon pa key, lòd anndan menm key a pa an kesyon).
  /// `failed` yo sote (re-esè se desizyon moun lan: [retryFailed]).
  Future<void> flush(String ownerId) {
    if (ownerId.isEmpty) return Future<void>.value();
    _lastOwner = ownerId;
    final running = _flushFutures[ownerId];
    if (running != null) {
      _flushAgain.add(ownerId);
      return running;
    }
    late final Future<void> future;
    future = _flush(ownerId).whenComplete(() {
      if (identical(_flushFutures[ownerId], future)) {
        _flushFutures.remove(ownerId);
      }
      if (_flushAgain.remove(ownerId)) unawaited(flush(ownerId));
    });
    _flushFutures[ownerId] = future;
    return future;
  }

  /// Tann yon esè flush epi di vre eta aksyon [key] a:
  /// absan nan file a = [OfflineSaveOutcome.saved] (sèvè a
  /// verifye l), `failed` = refi pwouve, sinon [queued].
  /// Timeout la pwoteje UI a: siyal fèb ki pandye = queued,
  /// aksyon an rete nan file a epi li ap pati pou kont li.
  Future<OfflineSaveOutcome> awaitOutcome(String ownerId, String key,
      {Duration timeout = const Duration(seconds: 16)}) async {
    try {
      await flush(ownerId).timeout(timeout);
    } catch (_) {
      // Timeout: aksyon an ka toujou an kou, eta a anba a deside.
    }
    final actions = await pending(ownerId);
    for (final a in actions) {
      if (a['key']?.toString() == key) {
        return a['state']?.toString() == 'failed'
            ? OfflineSaveOutcome.failed
            : OfflineSaveOutcome.queued;
      }
    }
    return OfflineSaveOutcome.saved;
  }

  Future<void> _flush(String ownerId) async {
    List<Map<String, dynamic>> snapshot;
    try {
      snapshot = await _load(ownerId);
    } catch (_) {
      return;
    }
    var needsRetry = false;
    for (final action in snapshot) {
      if (action['state']?.toString() == 'failed') continue;
      final id = action['id']?.toString() ?? '';
      final type = action['type']?.toString() ?? '';
      if (offlineActionExpired(action, DateTime.now())) {
        await _applyOutcome(ownerId, id, drop: true);
        continue;
      }
      final executor = _executors[type];
      if (executor == null) {
        // Sote l, kenbe l, pa bloke lòt yo. Register la ap
        // re-deklanche flush la kou executor a parèt.
        continue;
      }
      final payload = action['payload'] is Map
          ? _deepCopyMap(action['payload'] as Map)
          : <String, dynamic>{};
      _inFlightIds.add(id);
      try {
        await executor(payload);
        (_recentDone[ownerId] ??= []).add((action: action, at: DateTime.now()));
        await _applyOutcome(ownerId, id, drop: true);
      } on OfflineActionConflict {
        // Konfli eta: jete, eta sèvè a genyen (resync).
        await _applyOutcome(ownerId, id, drop: true);
      } on OfflineActionDeferred {
        // Depandans poko rezoud: rete queued, re-eseye pita.
        needsRetry = true;
      } on OfflineActionRefusal catch (e) {
        await _applyOutcome(ownerId, id, failed: true, error: e.message);
      } catch (e) {
        // Anplis klasifikasyon mesaj yo: FK/kle double/relasyon
        // ki pa egziste se refi pwouve pou yon aksyon (pa retry
        // enfini). Executor ki konnen depandans li poko pare
        // (egz. atik lis sou lis pending) konvèti 23503 an
        // OfflineActionDeferred anvan l rive isit la.
        final raw = e.toString().toLowerCase();
        if (isServerRefusal(e) ||
            raw.contains('23503') ||
            raw.contains('23505') ||
            raw.contains('42p01')) {
          await _applyOutcome(ownerId, id, failed: true, error: e.toString());
        } else {
          // Rezo / siyal fèb / timeout: rete queued, backoff.
          needsRetry = true;
          await _applyOutcome(ownerId, id, error: e.toString());
        }
      } finally {
        _inFlightIds.remove(id);
      }
    }
    if (needsRetry) {
      _scheduleRetry(ownerId);
    } else {
      _backoffStep[ownerId] = 0;
      _retryTimers.remove(ownerId)?.cancel();
    }
  }

  void _scheduleRetry(String ownerId) {
    if (_retryTimers.containsKey(ownerId)) return;
    final step = _backoffStep[ownerId] ?? 0;
    final delay = backoffDelays.isEmpty
        ? const Duration(seconds: 30)
        : backoffDelays[step.clamp(0, backoffDelays.length - 1)];
    _backoffStep[ownerId] = step + 1;
    _retryTimers[ownerId] = Timer(delay, () {
      _retryTimers.remove(ownerId);
      unawaited(flush(ownerId));
    });
  }

  /// Re-eseye aksyon `failed` yo (desizyon moun lan, menm jan
  /// ak `retryFailed` mesaj yo). San [key]: tout failed yo.
  Future<void> retryFailed(String ownerId, {String? key}) async {
    final run = _mutationChain.then((_) async {
      final current = await _load(ownerId);
      var changed = false;
      final next = [
        for (final a in current)
          if (a['state']?.toString() == 'failed' &&
              (key == null || a['key']?.toString() == key))
            () {
              changed = true;
              return {...a, 'state': 'queued'};
            }()
          else
            a,
      ];
      if (!changed) return;
      await _persist(ownerId, next);
      _bump();
    });
    _mutationChain = run.catchError((_) {});
    await run;
    unawaited(flush(ownerId));
  }

  /// Efase aksyon an atant (desizyon moun lan sèlman, menm jan
  /// ak `discardPending` mesaj yo). Pa [key] oswa pa [id];
  /// san toude: tout file kont lan.
  Future<void> discard(String ownerId, {String? key, String? id}) async {
    final run = _mutationChain.then((_) async {
      final current = await _load(ownerId);
      final next = [
        for (final a in current)
          if ((key != null && a['key']?.toString() == key) ||
              (id != null && a['id']?.toString() == id) ||
              (key == null && id == null))
            ...const <Map<String, dynamic>>[]
          else
            a,
      ];
      if (next.length == current.length) return;
      await _persist(ownerId, next);
      _bump();
    });
    _mutationChain = run.catchError((_) {});
    await run;
  }

  /// Bliye eta memwa/timer kont lan (dekoneksyon): kach la
  /// efase pa `stripToHomePhotos`/`clear` OfflineCache la,
  /// memwa a pa dwe resisite aksyon yo apre.
  void forgetOwner(String ownerId) {
    _memory.remove(ownerId);
    _recentDone.remove(ownerId);
    _retryTimers.remove(ownerId)?.cancel();
    _backoffStep.remove(ownerId);
    if (_lastOwner == ownerId) _lastOwner = null;
    _bump();
  }
}
