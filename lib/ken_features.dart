import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:image_picker/image_picker.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'r2_media_service.dart';
import 'chat_service.dart';
import 'ken_motion.dart';
import 'nav.dart';
import 'offline_actions.dart';
import 'offline_cache.dart';
import 'shared_stream.dart';
import 'vibe_service.dart';

/// Cache [SharedStream] pa kle (SocketJoin): menm kle a bay
/// EGZAKTEMAN menm objè stream lan, kidonk yon rebuild
/// StreamBuilder pa anile/re-abòne (pa re-join realtime),
/// epi plizyè ekran sou menm kle a (banyè + overlay + fèy
/// anbyans, chat + fèy Moments Or...) pataje YON sèl join.
/// Dènye moun ki koute a pati -> teardown retire kle a nan
/// cache la; pwochen demann lan kreye yon nouvo join pwòp.
class KenSharedStreamCache {
  final Map<String, Object> _byKey = {};

  bool contains(String key) => _byKey.containsKey(key);
  int get length => _byKey.length;

  Stream<T> stream<T>(String key, Stream<T> Function() create) {
    final existing = _byKey[key];
    if (existing is Stream<T>) return existing;
    late Stream<T> outer;
    final shared = SharedStream<T>(create, onTeardown: () {
      // Teardown retire kle a, sèlman si se toujou antre sa a
      // (yon nouvo antre menm kle a pa janm efase pa ansyen an).
      if (identical(_byKey[key], outer)) _byKey.remove(key);
    });
    final inner = shared.stream;
    outer = Stream<T>.multi((multi) {
      // Yon ansyen objè stream yo re-koute apre teardown la
      // re-anrejistre kle a anvan join lan, pou yon lòt demann
      // menm kle a pataje l olye l kreye yon dezyèm join.
      _byKey.putIfAbsent(key, () => outer);
      final sub = inner.listen(
        (value) {
          if (!multi.isClosed) multi.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!multi.isClosed) multi.addError(error, stack);
        },
      );
      multi.onCancel = () => sub.cancel();
    }, isBroadcast: true);
    _byKey[key] = outer;
    return outer;
  }
}

/// Liy badj apati kach offline la: fòm `badges` la se
/// `{userId: [badgeId, ...]}` anba owner = uid konekte a.
/// Retounen menm fòm ak liy sèvè yo (`badge_id`/`user_id`).
List<Map<String, dynamic>> kenBadgesRowsFromCache(
    Object? rawBadges, String userId) {
  if (rawBadges is! Map) return const [];
  final raw = rawBadges[userId];
  if (raw is! List) return const [];
  final seen = <String>{};
  return [
    for (final e in raw)
      if (e != null && e.toString().isNotEmpty && seen.add(e.toString()))
        {'user_id': userId, 'badge_id': e.toString()},
  ];
}

/// Fizyone yon emisyon sèvè badj nan kach la san efase badj
/// lòt itilizatè yo ki te deja nan kach la.
Map<String, List<String>> kenBadgesCacheMerged(
  Object? rawBadges,
  String userId,
  List<Map<String, dynamic>> rows,
) {
  final out = <String, List<String>>{};
  if (rawBadges is Map) {
    for (final entry in rawBadges.entries) {
      final value = entry.value;
      if (value is List) {
        out[entry.key.toString()] = [
          for (final e in value)
            if (e != null && e.toString().isNotEmpty) e.toString(),
        ];
      }
    }
  }
  final seen = <String>{};
  out[userId] = [
    for (final row in rows)
      if (row['badge_id'] != null &&
          row['badge_id'].toString().isNotEmpty &&
          seen.add(row['badge_id'].toString()))
        row['badge_id'].toString(),
  ];
  return out;
}

/// Liy apati yon antre kach `ken_cache` (lis liy sèvè yo jan
/// yo te voye yo). `hit:false` = pa gen antre pou kle sa a.
({bool hit, List<Map<String, dynamic>> value}) kenListFromCache(Object? raw) {
  if (raw is! List) return (hit: false, value: const []);
  return (
    hit: true,
    value: [
      for (final e in raw)
        if (e is Map) Map<String, dynamic>.from(e),
    ],
  );
}

/// Yon sèl liy apati kach la (pwomès/anbyans/anivèsè).
({bool hit, Map<String, dynamic>? value}) kenRowFromCache(Object? raw) {
  if (raw is! Map) return (hit: false, value: null);
  return (hit: true, value: Map<String, dynamic>.from(raw));
}

/// Antre `ken_cache[section][id]` la, oswa null.
Object? kenCacheEntry(Object? rawCache, String section, String id) {
  if (rawCache is! Map) return null;
  final rawSection = rawCache[section];
  if (rawSection is! Map) return null;
  return rawSection[id];
}

/// Mete/retire yon antre nan `ken_cache` (pi, testab): antre
/// a monte an premye (LRU pa dènye ekriti), seksyon an koupe
/// a [limit] antre, lòt seksyon yo pa manyen. `entry:null`
/// retire antre a (liy sèvè a disparèt/ekspire).
Map<String, dynamic> kenCacheWithEntry(
  Object? rawCache,
  String section,
  String id,
  Object? entry, {
  required int limit,
}) {
  final out = <String, dynamic>{};
  if (rawCache is Map) {
    for (final e in rawCache.entries) {
      out[e.key.toString()] = e.value;
    }
  }
  final rawSection = out[section];
  final sectionMap = <String, dynamic>{};
  if (rawSection is Map) {
    for (final e in rawSection.entries) {
      sectionMap[e.key.toString()] = e.value;
    }
  }
  sectionMap.remove(id);
  if (entry != null) sectionMap[id] = entry;
  while (sectionMap.length > limit) {
    sectionMap.remove(sectionMap.keys.first);
  }
  out[section] = sectionMap;
  return out;
}

Map<String, dynamic>? _lastKenAction(
    List<Map<String, dynamic>> actions, String type, String key) {
  Map<String, dynamic>? found;
  for (final a in actions) {
    if (a['type']?.toString() == type && a['key']?.toString() == key) {
      found = a;
    }
  }
  return found;
}

Map<String, dynamic> _kenPayload(Map<String, dynamic> action) {
  final payload = action['payload'];
  return payload is Map
      ? Map<String, dynamic>.from(payload)
      : <String, dynamic>{};
}

/// Overlay pwomès: aksyon status an atant lan genyen sou liy
/// sèvè/kach la (bouton yo chanje touswit offline, emisyon
/// sèvè ansyen an pa efase chanjman an). San liy, yon liy
/// minimòm fèt apati aksyon an pou kat la montre eta a.
Map<String, dynamic>? kenPromiseOverlay(
  Map<String, dynamic>? row,
  List<Map<String, dynamic>> actions,
  String promiseId,
) {
  final action = _lastKenAction(actions, 'promise_status', 'promise:$promiseId');
  if (action == null) return row;
  final p = _kenPayload(action);
  return {
    ...?row,
    'id': promiseId,
    'status': p['status'],
    if (p['accepted_by'] != null) 'accepted_by': p['accepted_by'],
    if (p['accepted_at'] != null) 'accepted_at': p['accepted_at'],
    if (p['resolved_by'] != null) 'resolved_by': p['resolved_by'],
    if (p['resolved_at'] != null) 'resolved_at': p['resolved_at'],
  };
}

/// Overlay lis: koche/dekoche an atant + atik ajoute offline
/// yo (menm UUID kliyan an, dedup pa id kont emisyon sèvè a).
List<Map<String, dynamic>> kenChecklistOverlay(
  List<Map<String, dynamic>> rows,
  List<Map<String, dynamic>> actions,
  String checklistId,
) {
  final out = [for (final r in rows) Map<String, dynamic>.from(r)];
  for (final a in actions) {
    final p = _kenPayload(a);
    if (a['type'] == 'checklist_toggle') {
      final itemId = p['item_id']?.toString();
      for (var i = 0; i < out.length; i++) {
        if (out[i]['id']?.toString() == itemId) {
          out[i] = {
            ...out[i],
            'is_done': p['is_done'] == true,
            'done_by': p['done_by'],
            'done_at': p['done_at'],
          };
        }
      }
    } else if (a['type'] == 'checklist_add' &&
        p['checklist_id']?.toString() == checklistId) {
      final id = p['id']?.toString() ?? '';
      if (id.isNotEmpty && !out.any((r) => r['id']?.toString() == id)) {
        out.add({
          'id': id,
          'checklist_id': checklistId,
          'author_id': p['author_id'],
          'label': p['label'],
          'position': p['position'],
          'is_done': false,
        });
      }
    }
  }
  final decorated = [
    for (var i = 0; i < out.length; i++) (i, out[i]),
  ]..sort((a, b) {
      final pa = (a.$2['position'] as num?)?.toInt() ?? 0;
      final pb = (b.$2['position'] as num?)?.toInt() ?? 0;
      return pa != pb ? pa.compareTo(pb) : a.$1.compareTo(b.$1);
    });
  return [for (final e in decorated) e.$2];
}

/// Overlay pin: pin ajoute offline parèt, pin efase disparèt.
List<Map<String, dynamic>> kenPinsOverlay(
  List<Map<String, dynamic>> rows,
  List<Map<String, dynamic>> actions,
  String messageId,
) {
  var out = [for (final r in rows) Map<String, dynamic>.from(r)];
  for (final a in actions) {
    final p = _kenPayload(a);
    if (a['type'] == 'pin_add' && p['message_id']?.toString() == messageId) {
      final id = p['id']?.toString() ?? '';
      if (id.isNotEmpty && !out.any((r) => r['id']?.toString() == id)) {
        out.add({
          'id': id,
          'conversation_id': p['conversation_id'],
          'message_id': messageId,
          'author_id': p['author_id'],
          'x': p['x'],
          'y': p['y'],
          'note': p['note'],
          'created_at': a['created_at'],
        });
      }
    } else if (a['type'] == 'pin_delete') {
      final id = p['pin_id']?.toString();
      out = [for (final r in out) if (r['id']?.toString() != id) r];
    }
  }
  return out;
}

/// Overlay Moments Or: zetwal la chanje touswit offline.
List<Map<String, dynamic>> kenGoldenOverlay(
  List<Map<String, dynamic>> rows,
  List<Map<String, dynamic>> actions,
  String conv,
) {
  var out = [for (final r in rows) Map<String, dynamic>.from(r)];
  for (final a in actions) {
    if (a['type'] != 'golden') continue;
    final p = _kenPayload(a);
    if (p['conversation_id']?.toString() != conv) continue;
    final messageId = p['message_id']?.toString() ?? '';
    if (p['on'] == true) {
      if (!out.any((r) => r['message_id']?.toString() == messageId)) {
        out.add({
          'message_id': messageId,
          'conversation_id': conv,
          'marked_at': a['created_at'],
        });
      }
    } else {
      out = [
        for (final r in out)
          if (r['message_id']?.toString() != messageId) r,
      ];
    }
  }
  return out;
}

/// Overlay chronologie: evènman ajoute offline parèt touswit,
/// triye dat desandan menm jan ak stream sèvè a.
List<Map<String, dynamic>> kenTimelineOverlay(
  List<Map<String, dynamic>> rows,
  List<Map<String, dynamic>> actions,
  String conv,
) {
  final out = [for (final r in rows) Map<String, dynamic>.from(r)];
  for (final a in actions) {
    if (a['type'] != 'timeline_add') continue;
    final p = _kenPayload(a);
    if (p['conversation_id']?.toString() != conv) continue;
    final id = p['id']?.toString() ?? '';
    if (id.isEmpty || out.any((r) => r['id']?.toString() == id)) continue;
    out.add({
      'id': id,
      'conversation_id': conv,
      'title': p['title'],
      'note': p['note'],
      'event_at': p['event_at'],
      'created_at': a['created_at'],
    });
  }
  out.sort((a, b) => (b['event_at']?.toString() ?? '')
      .compareTo(a['event_at']?.toString() ?? ''));
  return out;
}

/// Overlay anbyans: mete/retire offline parèt touswit
/// (patikil yo kòmanse san net); aksyon ekspire a inyore.
Map<String, dynamic>? kenAmbianceOverlay(
  Map<String, dynamic>? row,
  List<Map<String, dynamic>> actions,
  String conv, {
  DateTime? now,
}) {
  final action = _lastKenAction(actions, 'ambiance', 'ambiance:$conv');
  if (action == null) return row;
  if (offlineActionExpired(action, now ?? DateTime.now())) return row;
  final p = _kenPayload(action);
  if (p['ambiance_id'] == null) return null;
  return {
    'conversation_id': conv,
    'ambiance_id': p['ambiance_id'],
    'updated_by': p['updated_by'],
    'expires_at': p['expires_at'],
  };
}

/// Overlay anivèsè: dat mete/efase offline parèt touswit.
Map<String, dynamic>? kenAnniversaryOverlay(
  Map<String, dynamic>? row,
  List<Map<String, dynamic>> actions,
  String conv,
) {
  final action = _lastKenAction(actions, 'anniversary', 'anniversary:$conv');
  if (action == null) return row;
  final p = _kenPayload(action);
  if (p['anniversary_date'] == null) return null;
  return {
    'conversation_id': conv,
    'anniversary_date': p['anniversary_date'],
    'set_by': p['set_by'],
  };
}

/// Fonksyon « Moments » Ken Messenger (gwo travay 2026-12-31):
/// Gratter pou wè, Lèt ki Respire, Kat Pwomès, Lis a Koche Live,
/// Pin sur Photo, Moments Or, Chronologie, Anbyans 24h, Anivèsè,
/// Mood Glow, Bio/Aura/Triptyque/Badges. SQL v2 a kouri deja;
/// tout done sou sèvè a, realtime, RLS patisipan sèlman.
///
/// Vag 1 Offline (Pwen 3+4): tout aksyon sou done ki egziste
/// deja yo pase nan file pèsistan [OfflineActions] la ak eta
/// absoli (yo pa pèdi san net ankò), epi tout stream yo se
/// kach-anvan-sèvè (`ken_cache`, shard `_ken`) ak overlay
/// aksyon an atant yo: apre relouvri app la san net, kat yo
/// montre dènye eta a ak bouton yo, pa eta vid/pending.
class KenFeatures {
  KenFeatures._();
  static final KenFeatures instance = KenFeatures._();
  SupabaseClient get _c => Supabase.instance.client;
  String? get _uid {
    try {
      return _c.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Id itilizatè konekte a (pou deside bouton A/B yo).
  String? get currentUserId => _uid;

  /// Tout stream KenFeatures yo pase la: yon sèl join pa kle.
  final KenSharedStreamCache _shared = KenSharedStreamCache();

  /// Ekriti kach badj yo youn apre lòt (fizyone san kous).
  Future<void> _badgesSaveChain = Future<void>.value();

  /// Ekriti `ken_cache` yo youn apre lòt (menm chèn pou tout
  /// seksyon yo: fizyone-lekti-ekriti san kous).
  Future<void> _kenCacheSaveChain = Future<void>.value();

  bool _executorsRegistered = false;

  /// Anrejistre executor aksyon Ken yo nan motè offline la.
  /// Shell/chat ekip la ka rele l nan demaraj la; sinon chak
  /// aksyon/stream anrejistre yo anvan premye itilizasyon an,
  /// epi kou yo anrejistre flush la re-deklanche pou kont li.
  void ensureOfflineExecutors() {
    if (_executorsRegistered) return;
    _executorsRegistered = true;
    final actions = OfflineActions.instance;
    actions.register('promise_status', _execPromiseStatus);
    actions.register('checklist_toggle', _execChecklistToggle);
    actions.register('checklist_add', _execChecklistAdd);
    actions.register('pin_add', _execPinAdd);
    actions.register('pin_delete', _execPinDelete);
    actions.register('golden', _execGolden);
    actions.register('timeline_add', _execTimelineAdd);
    actions.register('ambiance', _execAmbiance);
    actions.register('anniversary', _execAnniversary);
    actions.register('profile', _execProfile);
  }

  /// Menm lojik ak tout mesaj yo: file pending ChatService la.
  /// Bul la parèt touswit, si siyal la ale li rete ak ti revèy
  /// la, lè siyal la tounen li pati pou kont li. Pa disparèt.
  Future<void> _sendKind(String conv, String kind, Map<String, dynamic> body,
      {String? mediaUrl, List<int>? mediaBytes, String? mediaExtension}) {
    return ChatService.instance.sendKindMessage(
      conv,
      kind: kind,
      body: jsonEncode({'v': 1, ...body}),
      mediaUrl: mediaUrl,
      mediaBytes: mediaBytes,
      mediaExtension: mediaExtension,
    );
  }

  Future<void> sendScratch(String conv, String text) =>
      _sendKind(conv, 'scratch', {'text': text.trim()});
  Future<void> sendScratchPhoto(
      String conv, String caption, List<int> bytes, String ext) {
    // Foto a rete sou telefòn lan an atant (menm jan ak foto
    // nòmal yo): upload la fèt lè siyal la la, mesaj la pa
    // janm pèdi si siyal la ale nan moman anvoi a.
    return _sendKind(conv, 'scratch', {'text': caption.trim()},
        mediaBytes: bytes, mediaExtension: ext);
  }

  Future<void> sendLetter(String conv, String text,
          {String title = '', String template = 'secret'}) =>
      _sendKind(conv, 'letter',
          {'text': text.trim(), 'title': title.trim(), 'template': template});

  Future<void> sendPromise(String conv, String title, String detail,
      {DateTime? deadline}) {
    // UUID kat la fèt sou telefòn lan: mesaj la antre nan file
    // pending la touswit (li rete si siyal la ale), epi liy
    // promise_cards la kreye idempotent lè mesaj la pati.
    // SQL v2: kolòn nan rele due_at (pa deadline_at).
    return _sendKind(conv, 'promise', {
      'promise_id': ChatService.instance.newMessageId(),
      'title': title.trim(),
      'detail': detail.trim(),
      if (deadline != null) 'due_at': deadline.toUtc().toIso8601String(),
    });
  }

  Future<void> sendChecklist(String conv, String title, List<String> items) {
    // Menm lojik: UUID lis + atik yo fèt sou telefòn lan,
    // mesaj la rete an atant si siyal la ale, liy sèvè yo
    // kreye idempotent lè li pati.
    return _sendKind(conv, 'checklist', {
      'checklist_id': ChatService.instance.newMessageId(),
      'title': title.trim(),
      'items': [
        for (var i = 0; i < items.length; i++)
          {
            'id': ChatService.instance.newMessageId(),
            'label': items[i].trim(),
            'position': i,
          },
      ],
    });
  }

  // ---- Motè kach-anvan-sèvè + overlay (Pwen 4) ----

  /// Stream kach-anvan-sèvè jeneralize apati modèl badj yo:
  /// (1) kach `ken_cache[section][cacheId]` la emèt an premye
  /// si sèvè a poko reponn, (2) chak emisyon sèvè sove nan
  /// kach la (eta AFICHE a, overlay ladan l, pou kach la pa
  /// janm regresye dèyè yon aksyon an atant), (3) erè rezo pa
  /// efase afichaj kach la, (4) overlay aksyon an atant yo
  /// aplike anvan chak emisyon epi [OfflineActions.revision]
  /// re-emèt kou file a chanje (enqueue/flush/failed).
  Stream<T> _cachedKenStream<T>({
    required String sharedKey,
    required String section,
    required String cacheId,
    required int sectionLimit,
    required T emptyValue,
    required ({bool hit, T value}) Function(Object? cached) fromCache,
    required Object? Function(T value) toCache,
    required Stream<T> Function() server,
    required T Function(T value, List<Map<String, dynamic>> actions) overlay,
  }) {
    ensureOfflineExecutors();
    return _shared.stream(sharedKey, () {
      return Stream<T>.multi((multi) {
        var closed = false;
        var hasBase = false;
        var serverEmitted = false;
        var cacheDone = false;
        var emitted = false;
        String? lastEmittedJson;
        T? lastBase;
        Object? heldError;
        StackTrace? heldStack;
        final owner = _uid;

        void emit(T value) {
          if (closed || multi.isClosed) return;
          final encoded = jsonEncode(value);
          if (encoded == lastEmittedJson) return;
          lastEmittedJson = encoded;
          emitted = true;
          multi.add(value);
        }

        void emitOverlay() {
          if (owner == null || owner.isEmpty) {
            if (hasBase) emit(overlay(lastBase as T, const []));
            return;
          }
          final actions = OfflineActions.instance.overlaySync(owner);
          if (hasBase) {
            emit(overlay(lastBase as T, actions));
          } else {
            // Poko gen baz (kach/sèvè): si yon aksyon an atant
            // chanje eta vid la, montre l touswit kanmenm.
            final candidate = overlay(emptyValue, actions);
            if (jsonEncode(candidate) != jsonEncode(emptyValue)) {
              emit(candidate);
            }
          }
        }

        void onRevision() => emitOverlay();
        OfflineActions.instance.revision.addListener(onRevision);

        if (owner != null && owner.isNotEmpty) {
          // Chaje file a (overlay a) epi deklanche flush la:
          // aksyon ki te rete apre relouvri yo pati pou kont yo.
          unawaited(OfflineActions.instance.ensureLoaded(owner).then((_) {
            emitOverlay();
            return OfflineActions.instance.flush(owner);
          }).catchError((_) {}));
          OfflineCache.instance.load(owner).then((data) {
            cacheDone = true;
            if (closed || serverEmitted) return;
            final cached =
                fromCache(kenCacheEntry(data?['ken_cache'], section, cacheId));
            if (cached.hit) {
              lastBase = cached.value;
              hasBase = true;
              emitOverlay();
            } else {
              emitOverlay();
            }
            if (heldError != null && !hasBase && !emitted) {
              if (!multi.isClosed) multi.addError(heldError!, heldStack);
            }
          }).catchError((_) {
            cacheDone = true;
          });
        } else {
          cacheDone = true;
        }

        StreamSubscription<T>? sub;
        try {
          sub = server().listen(
            (value) {
              serverEmitted = true;
              lastBase = value;
              hasBase = true;
              emitOverlay();
              if (owner != null && owner.isNotEmpty) {
                final displayed = overlay(
                    value, OfflineActions.instance.overlaySync(owner));
                _saveKenCache(
                    owner, section, cacheId, toCache(displayed), sectionLimit);
              }
            },
            onError: (Object error, StackTrace stack) {
              // Kach/overlay deja afiche: erè rezo a pa efase l.
              if (closed || hasBase || emitted) return;
              if (!cacheDone) {
                heldError = error;
                heldStack = stack;
              } else if (!multi.isClosed) {
                multi.addError(error, stack);
              }
            },
          );
        } catch (_) {
          // Supabase poko inisyalize (tès): kach/overlay a sèlman.
          cacheDone = true;
        }
        multi.onCancel = () async {
          closed = true;
          OfflineActions.instance.revision.removeListener(onRevision);
          await sub?.cancel();
        };
      });
    });
  }

  void _saveKenCache(String owner, String section, String cacheId,
      Object? entry, int sectionLimit) {
    _kenCacheSaveChain = _kenCacheSaveChain.then((_) async {
      try {
        final data = await OfflineCache.instance.load(owner);
        await OfflineCache.instance.saveMerged(owner, {
          'ken_cache': kenCacheWithEntry(data?['ken_cache'], section, cacheId,
              entry,
              limit: sectionLimit),
        });
      } catch (_) {
        // Kach la pa janm bloke afichaj la.
      }
    });
  }

  /// Enqueue + kach optimis: eta afiche a sove nan `ken_cache`
  /// touswit, konsa apre relouvri offline (oswa apre flush la
  /// anvan realtime la) afichaj la pa regresye ansyen eta a.
  Future<void> _enqueueKen<T>({
    required String ownerId,
    required String type,
    required String key,
    required Map<String, dynamic> payload,
    required String section,
    required String cacheId,
    required int sectionLimit,
    required T emptyValue,
    required ({bool hit, T value}) Function(Object? cached) fromCache,
    required Object? Function(T value) toCache,
    required T Function(T value, List<Map<String, dynamic>> actions) overlay,
  }) async {
    ensureOfflineExecutors();
    await OfflineActions.instance.enqueue(
        ownerId: ownerId, type: type, key: key, payload: payload);
    _kenCacheSaveChain = _kenCacheSaveChain.then((_) async {
      try {
        final data = await OfflineCache.instance.load(ownerId);
        final cached =
            fromCache(kenCacheEntry(data?['ken_cache'], section, cacheId));
        final base = cached.hit ? cached.value : emptyValue;
        final displayed =
            overlay(base, OfflineActions.instance.overlaySync(ownerId));
        await OfflineCache.instance.saveMerged(ownerId, {
          'ken_cache': kenCacheWithEntry(
              data?['ken_cache'], section, cacheId, toCache(displayed),
              limit: sectionLimit),
        });
      } catch (_) {}
    });
  }

  /// Jwenn kle seksyon kach la ki gen yon liy ak [field]=[value]
  /// (egz. checklist ki gen atik sa a, mesaj ki gen pin sa a):
  /// aksyon ki resevwa sèlman id liy la ka mete kach optimis la
  /// ajou kanmenm. Null si kach la pa konnen l.
  Future<String?> _findKenCacheKey(
      String owner, String section, String field, String value) async {
    try {
      final data = await OfflineCache.instance.load(owner);
      final rawSection = (data?['ken_cache'] as Map?)?[section];
      if (rawSection is! Map) return null;
      for (final entry in rawSection.entries) {
        final rows = entry.value;
        if (rows is List &&
            rows.any((r) => r is Map && r[field]?.toString() == value)) {
          return entry.key.toString();
        }
      }
    } catch (_) {}
    return null;
  }

  // ---- Executor yo (eta absoli, .select() verifye) ----

  void _checkActor(Map<String, dynamic> payload) {
    final actor = payload['actor_id']?.toString();
    if (actor != null && actor.isNotEmpty && actor != _uid) {
      // Se pa kont mèt aksyon an ki konekte: difere, pa refize.
      throw const OfflineActionDeferred('wrong_account');
    }
  }

  // Verifye an lis, pa maybeSingle: yon PK konpoze (egz.
  // golden_moments message_id+user) ka bay plizyè liy.
  Future<void> _verifyRowExists(
      String table, String column, Object value) async {
    final rows = await _c
        .from(table)
        .select(column)
        .eq(column, value)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw OfflineActionRefusal('$table row missing after write');
    }
  }

  Future<void> _verifyRowGone(
      String table, String column, Object value) async {
    final rows = await _c
        .from(table)
        .select(column)
        .eq(column, value)
        .timeout(const Duration(seconds: 15));
    if (rows.isNotEmpty) {
      // Delete la touche 0 liy alòske liy la la: RLS refize.
      throw OfflineActionRefusal('$table delete refused (0 rows)');
    }
  }

  Future<void> _execPromiseStatus(Map<String, dynamic> p) async {
    _checkActor(p);
    final id = p['promise_id']?.toString() ?? '';
    final status = p['status']?.toString() ?? '';
    // Tranzisyon otorize yo sèlman: si lòt moun lan deja chanje
    // eta a pandan w offline, update la touche 0 liy = konfli.
    final allowedFrom = switch (status) {
      'accepted' => const ['pending', 'kept'],
      'kept' => const ['accepted'],
      'broken' => const ['pending', 'accepted'],
      'cancelled' => const ['pending', 'accepted'],
      'pending' => const ['accepted', 'cancelled'],
      _ => null,
    };
    var query = _c.from('promise_cards').update({
      'status': status,
      if (p['accepted_by'] != null) 'accepted_by': p['accepted_by'],
      if (p['accepted_at'] != null) 'accepted_at': p['accepted_at'],
      if (p['resolved_by'] != null) 'resolved_by': p['resolved_by'],
      if (p['resolved_at'] != null) 'resolved_at': p['resolved_at'],
    }).eq('id', id);
    if (allowedFrom != null) query = query.inFilter('status', allowedFrom);
    final rows = await query.select('id').timeout(const Duration(seconds: 15));
    if (rows.isNotEmpty) return;
    final existing = await _c
        .from('promise_cards')
        .select('id, status')
        .eq('id', id)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    if (existing == null) {
      // Kat la poko sou sèvè a (mesaj pwomès la poko pati).
      throw const OfflineActionDeferred('promise_not_created_yet');
    }
    if (existing['status']?.toString() == status) return; // deja fèt
    throw const OfflineActionConflict('promise_status_conflict');
  }

  Future<void> _execChecklistToggle(Map<String, dynamic> p) async {
    _checkActor(p);
    final itemId = p['item_id']?.toString() ?? '';
    final rows = await _c
        .from('checklist_items')
        .update({
          'is_done': p['is_done'] == true,
          'done_by': p['done_by'],
          'done_at': p['done_at'],
        })
        .eq('id', itemId)
        .select('id')
        .timeout(const Duration(seconds: 15));
    if (rows.isNotEmpty) return;
    final existing = await _c
        .from('checklist_items')
        .select('id')
        .eq('id', itemId)
        .maybeSingle()
        .timeout(const Duration(seconds: 15));
    if (existing == null) {
      // Atik la poko sou sèvè a (lis la poko pati).
      throw const OfflineActionDeferred('checklist_item_not_created_yet');
    }
    throw const OfflineActionRefusal('checklist toggle refused (0 rows)');
  }

  Future<void> _execChecklistAdd(Map<String, dynamic> p) async {
    _checkActor(p);
    try {
      await _c
          .from('checklist_items')
          .upsert(
            {
              'id': p['id'],
              'checklist_id': p['checklist_id'],
              'author_id': p['author_id'],
              'label': p['label'],
              'position': p['position'],
            },
            onConflict: 'id',
            ignoreDuplicates: true,
          )
          .timeout(const Duration(seconds: 15));
    } on PostgrestException catch (e) {
      if (e.code == '23503') {
        // Lis paran an poko sou sèvè a (mesaj lis la poko pati).
        throw const OfflineActionDeferred('checklist_not_created_yet');
      }
      rethrow;
    }
    await _verifyRowExists('checklist_items', 'id', p['id'] as Object);
  }

  Future<void> _execPinAdd(Map<String, dynamic> p) async {
    _checkActor(p);
    await _c
        .from('photo_pins')
        .upsert(
          {
            'id': p['id'],
            'conversation_id': p['conversation_id'],
            'message_id': p['message_id'],
            'author_id': p['author_id'],
            'x': p['x'],
            'y': p['y'],
            'note': p['note'],
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        )
        .timeout(const Duration(seconds: 15));
    await _verifyRowExists('photo_pins', 'id', p['id'] as Object);
  }

  Future<void> _execPinDelete(Map<String, dynamic> p) async {
    _checkActor(p);
    final id = p['pin_id']?.toString() ?? '';
    final rows = await _c
        .from('photo_pins')
        .delete()
        .eq('id', id)
        .select('id')
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) await _verifyRowGone('photo_pins', 'id', id);
  }

  Future<void> _execGolden(Map<String, dynamic> p) async {
    _checkActor(p);
    final messageId = p['message_id']?.toString() ?? '';
    if (p['on'] == true) {
      await _c
          .from('golden_moments')
          .upsert({
            'message_id': messageId,
            'conversation_id': p['conversation_id'],
          })
          .timeout(const Duration(seconds: 15));
      await _verifyRowExists('golden_moments', 'message_id', messageId);
    } else {
      final rows = await _c
          .from('golden_moments')
          .delete()
          .eq('message_id', messageId)
          .select('message_id')
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) {
        await _verifyRowGone('golden_moments', 'message_id', messageId);
      }
    }
  }

  Future<void> _execTimelineAdd(Map<String, dynamic> p) async {
    _checkActor(p);
    await _c
        .from('timeline_events')
        .upsert(
          {
            'id': p['id'],
            'conversation_id': p['conversation_id'],
            'title': p['title'],
            'note': p['note'],
            'event_at': p['event_at'],
          },
          onConflict: 'id',
          ignoreDuplicates: true,
        )
        .timeout(const Duration(seconds: 15));
    await _verifyRowExists('timeline_events', 'id', p['id'] as Object);
  }

  Future<void> _execAmbiance(Map<String, dynamic> p) async {
    _checkActor(p);
    final conv = p['conversation_id']?.toString() ?? '';
    if (p['ambiance_id'] == null) {
      final rows = await _c
          .from('conversation_ambiance')
          .delete()
          .eq('conversation_id', conv)
          .select('conversation_id')
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) {
        await _verifyRowGone('conversation_ambiance', 'conversation_id', conv);
      }
      return;
    }
    await _c
        .from('conversation_ambiance')
        .upsert({
          'conversation_id': conv,
          'ambiance_id': p['ambiance_id'],
          'updated_by': p['updated_by'],
          // Ekspirasyon an kalkile nan enqueue a (desizyon an),
          // pa nan flush la: 24h la kòmanse lè moun lan chwazi.
          'expires_at': p['expires_at'],
        })
        .timeout(const Duration(seconds: 15));
    await _verifyRowExists('conversation_ambiance', 'conversation_id', conv);
  }

  Future<void> _execAnniversary(Map<String, dynamic> p) async {
    _checkActor(p);
    final conv = p['conversation_id']?.toString() ?? '';
    if (p['anniversary_date'] == null) {
      final rows = await _c
          .from('conversation_anniversaries')
          .delete()
          .eq('conversation_id', conv)
          .select('conversation_id')
          .timeout(const Duration(seconds: 15));
      if (rows.isEmpty) {
        await _verifyRowGone(
            'conversation_anniversaries', 'conversation_id', conv);
      }
      return;
    }
    await _c
        .from('conversation_anniversaries')
        .upsert({
          'conversation_id': conv,
          'anniversary_date': p['anniversary_date'],
          'set_by': p['set_by'],
        })
        .timeout(const Duration(seconds: 15));
    await _verifyRowExists(
        'conversation_anniversaries', 'conversation_id', conv);
  }

  Future<void> _execProfile(Map<String, dynamic> p) async {
    _checkActor(p);
    // Ansyen payload plat yo pa t gen user_id: mèt file a se
    // kont konekte a, se li ki resevwa update la.
    final uid = p['user_id']?.toString() ?? _uid ?? '';
    var values = p['values'] is Map
        ? Map<String, dynamic>.from(p['values'] as Map)
        : <String, dynamic>{};
    if (values.isEmpty) {
      // Fallback plat eksplisit: ansyen aksyon ki te antre nan
      // file a ak chan yo plat (bug Aura Gérer le profil la)
      // sove vre olye yo disparèt an silans kòm siksè.
      const known = {
        'display_name',
        'bio',
        'aura_id',
        'birthday_day',
        'birthday_month',
        'triptych_urls',
      };
      values = {
        for (final e in p.entries)
          if (known.contains(e.key)) e.key: e.value,
      };
    }
    if (uid.isEmpty || values.isEmpty) {
      // Pa janm siksè an silans sou fòm vid: refi pwouve,
      // aksyon an vin failed, snack la di erè a klè.
      throw const OfflineActionRefusal('profile update empty values');
    }
    final rows = await _c
        .from('profiles')
        .update(values)
        .eq('id', uid)
        .select('id')
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      throw const OfflineActionRefusal('profile update refused (0 rows)');
    }
  }

  // ---- Pwomès ----

  Stream<Map<String, dynamic>?> promiseStream(String id) =>
      _cachedKenStream<Map<String, dynamic>?>(
        sharedKey: 'promise:${_uid ?? ''}:$id',
        section: 'promises',
        cacheId: id,
        sectionLimit: 200,
        emptyValue: null,
        fromCache: kenRowFromCache,
        toCache: (row) => row,
        server: () {
          try {
            return _c
                .from('promise_cards')
                .stream(primaryKey: ['id'])
                .eq('id', id)
                .map((r) => r.isEmpty ? null : r.first);
          } catch (_) {
            return const Stream<Map<String, dynamic>?>.empty();
          }
        },
        overlay: (row, actions) => kenPromiseOverlay(row, actions, id),
      );

  /// Accept/kept/cancel/dekoche: antre nan file a ak eta absoli
  /// + lè desizyon an, optimis touswit, pati lè net la la.
  Future<void> setPromiseStatus(String id, String status) async {
    final uid = _uid;
    if (uid == null || id.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _enqueueKen<Map<String, dynamic>?>(
      ownerId: uid,
      type: 'promise_status',
      key: 'promise:$id',
      payload: {
        'promise_id': id,
        'status': status,
        'actor_id': uid,
        if (status == 'accepted') 'accepted_by': uid,
        if (status == 'accepted') 'accepted_at': now,
        if (status == 'kept' || status == 'broken' || status == 'cancelled')
          'resolved_by': uid,
        if (status == 'kept' || status == 'broken' || status == 'cancelled')
          'resolved_at': now,
      },
      section: 'promises',
      cacheId: id,
      sectionLimit: 200,
      emptyValue: null,
      fromCache: kenRowFromCache,
      toCache: (row) => row,
      overlay: (row, actions) => kenPromiseOverlay(row, actions, id),
    );
  }

  // ---- Lis a koche ----

  Stream<List<Map<String, dynamic>>> checklistItemsStream(String id) =>
      _cachedKenStream<List<Map<String, dynamic>>>(
        sharedKey: 'checklist:${_uid ?? ''}:$id',
        section: 'checklists',
        cacheId: id,
        sectionLimit: 200,
        emptyValue: const [],
        fromCache: kenListFromCache,
        toCache: (rows) => rows,
        server: () {
          try {
            return _c
                .from('checklist_items')
                .stream(primaryKey: ['id'])
                .eq('checklist_id', id)
                .order('position');
          } catch (_) {
            return const Stream<List<Map<String, dynamic>>>.empty();
          }
        },
        overlay: (rows, actions) => kenChecklistOverlay(rows, actions, id),
      );

  Future<void> toggleChecklistItem(String itemId, bool done) async {
    final uid = _uid;
    if (uid == null || itemId.isEmpty) return;
    final payload = <String, dynamic>{
      'item_id': itemId,
      'is_done': done,
      'done_by': done ? uid : null,
      'done_at': done ? DateTime.now().toUtc().toIso8601String() : null,
      'actor_id': uid,
    };
    final checklistId =
        await _findKenCacheKey(uid, 'checklists', 'id', itemId);
    if (checklistId == null) {
      // Lis la poko nan kach la (egz. mesaj lis la pending):
      // overlay kat la aplike sou atik body yo kanmenm.
      ensureOfflineExecutors();
      await OfflineActions.instance.enqueue(
          ownerId: uid,
          type: 'checklist_toggle',
          key: 'check_item:$itemId',
          payload: payload);
      return;
    }
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'checklist_toggle',
      key: 'check_item:$itemId',
      payload: payload,
      section: 'checklists',
      cacheId: checklistId,
      sectionLimit: 200,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows,
      overlay: (rows, actions) =>
          kenChecklistOverlay(rows, actions, checklistId),
    );
  }

  /// Ajoute atik: UUID kliyan + author_id depi enqueue a
  /// (menm resèt ak atik konpayon mesaj lis la), upsert
  /// idempotent nan executor a — retry a pa kreye doublon.
  Future<void> addChecklistItem(
      String checklistId, String label, int pos) async {
    final uid = _uid;
    if (uid == null || checklistId.isEmpty) return;
    final itemId = ChatService.instance.newMessageId();
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'checklist_add',
      key: 'check_item_add:$itemId',
      payload: {
        'id': itemId,
        'checklist_id': checklistId,
        'author_id': uid,
        'label': label.trim(),
        'position': pos,
        'actor_id': uid,
      },
      section: 'checklists',
      cacheId: checklistId,
      sectionLimit: 200,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows,
      overlay: (rows, actions) =>
          kenChecklistOverlay(rows, actions, checklistId),
    );
  }

  // ---- Pin sou foto ----

  Stream<List<Map<String, dynamic>>> pinsStream(String messageId) =>
      _cachedKenStream<List<Map<String, dynamic>>>(
        sharedKey: 'pins:${_uid ?? ''}:$messageId',
        section: 'pins',
        cacheId: messageId,
        sectionLimit: 200,
        emptyValue: const [],
        fromCache: kenListFromCache,
        toCache: (rows) => rows.take(50).toList(),
        server: () {
          try {
            return _c
                .from('photo_pins')
                .stream(primaryKey: ['id']).eq('message_id', messageId);
          } catch (_) {
            return const Stream<List<Map<String, dynamic>>>.empty();
          }
        },
        overlay: (rows, actions) => kenPinsOverlay(rows, actions, messageId),
      );

  Future<void> addPin(
      String conv, String messageId, double x, double y, String note) async {
    final uid = _uid;
    if (uid == null || messageId.isEmpty) return;
    final pinId = ChatService.instance.newMessageId();
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'pin_add',
      key: 'pin:$pinId',
      payload: {
        'id': pinId,
        'conversation_id': conv,
        'message_id': messageId,
        'author_id': uid,
        'x': x.clamp(0, 1),
        'y': y.clamp(0, 1),
        'note': note.trim(),
        'actor_id': uid,
      },
      section: 'pins',
      cacheId: messageId,
      sectionLimit: 200,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows.take(50).toList(),
      overlay: (rows, actions) => kenPinsOverlay(rows, actions, messageId),
    );
  }

  Future<void> deletePin(String id) async {
    final uid = _uid;
    if (uid == null || id.isEmpty) return;
    final payload = <String, dynamic>{'pin_id': id, 'actor_id': uid};
    final messageId = await _findKenCacheKey(uid, 'pins', 'id', id);
    if (messageId == null) {
      ensureOfflineExecutors();
      await OfflineActions.instance.enqueue(
          ownerId: uid, type: 'pin_delete', key: 'pin:$id', payload: payload);
      return;
    }
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'pin_delete',
      key: 'pin:$id',
      payload: payload,
      section: 'pins',
      cacheId: messageId,
      sectionLimit: 200,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows.take(50).toList(),
      overlay: (rows, actions) => kenPinsOverlay(rows, actions, messageId),
    );
  }

  // ---- Moments Or ----

  /// Derive apati [goldenRowsStream]: chat la (id yo) ak fèy
  /// Moments Or la (liy yo) pataje YON sèl join golden_moments.
  Stream<Set<String>> goldenStream(String conv) =>
      _shared.stream('golden:${_uid ?? ''}:$conv', () => goldenRowsStream(conv)
          .map((rows) => rows.map((r) => r['message_id'].toString()).toSet()));

  Future<void> toggleGolden(String conv, String messageId, bool on) async {
    final uid = _uid;
    if (uid == null || messageId.isEmpty) return;
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'golden',
      key: 'golden:$messageId',
      payload: {
        'conversation_id': conv,
        'message_id': messageId,
        'on': on,
        'actor_id': uid,
      },
      section: 'golden',
      cacheId: conv,
      sectionLimit: 30,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows,
      overlay: (rows, actions) => kenGoldenOverlay(rows, actions, conv),
    );
  }

  /// Liy Moments Or yo nèt (pou fèy lis la: dat + ki moun).
  Stream<List<Map<String, dynamic>>> goldenRowsStream(String conv) =>
      _cachedKenStream<List<Map<String, dynamic>>>(
        sharedKey: 'goldenRows:${_uid ?? ''}:$conv',
        section: 'golden',
        cacheId: conv,
        sectionLimit: 30,
        emptyValue: const [],
        fromCache: kenListFromCache,
        toCache: (rows) => rows,
        server: () {
          try {
            return _c
                .from('golden_moments')
                .stream(primaryKey: ['message_id'])
                .eq('conversation_id', conv)
                .order('marked_at', ascending: false);
          } catch (_) {
            return const Stream<List<Map<String, dynamic>>>.empty();
          }
        },
        overlay: (rows, actions) => kenGoldenOverlay(rows, actions, conv),
      );

  // ---- Chronologie ----

  Stream<List<Map<String, dynamic>>> timelineStream(String conv) =>
      _cachedKenStream<List<Map<String, dynamic>>>(
        sharedKey: 'timeline:${_uid ?? ''}:$conv',
        section: 'timeline',
        cacheId: conv,
        sectionLimit: 30,
        emptyValue: const [],
        fromCache: kenListFromCache,
        toCache: (rows) => rows.take(100).toList(),
        server: () {
          try {
            return _c
                .from('timeline_events')
                .stream(primaryKey: ['id'])
                .eq('conversation_id', conv)
                .order('event_at', ascending: false);
          } catch (_) {
            return const Stream<List<Map<String, dynamic>>>.empty();
          }
        },
        overlay: (rows, actions) => kenTimelineOverlay(rows, actions, conv),
      );

  Future<void> addTimelineEvent(String conv, String title, String note,
      {DateTime? at}) async {
    final uid = _uid;
    if (uid == null) return;
    final eventId = ChatService.instance.newMessageId();
    await _enqueueKen<List<Map<String, dynamic>>>(
      ownerId: uid,
      type: 'timeline_add',
      key: 'timeline:$eventId',
      payload: {
        'id': eventId,
        'conversation_id': conv,
        'title': title.trim(),
        'note': note.trim(),
        // Dat evènman an chwazi a, pa lè flush la.
        'event_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
        'actor_id': uid,
      },
      section: 'timeline',
      cacheId: conv,
      sectionLimit: 30,
      emptyValue: const [],
      fromCache: kenListFromCache,
      toCache: (rows) => rows.take(100).toList(),
      overlay: (rows, actions) => kenTimelineOverlay(rows, actions, conv),
    );
  }

  // ---- Anbyans 24h ----

  /// Banyè + overlay + fèy anbyans: menm kle a, YON sèl join.
  Stream<Map<String, dynamic>?> ambianceStream(String conv) =>
      _cachedKenStream<Map<String, dynamic>?>(
        sharedKey: 'ambiance:${_uid ?? ''}:$conv',
        section: 'ambiance',
        cacheId: conv,
        sectionLimit: 30,
        emptyValue: null,
        fromCache: (raw) {
          final cached = kenRowFromCache(raw);
          if (!cached.hit) return cached;
          final exp =
              DateTime.tryParse(cached.value?['expires_at']?.toString() ?? '');
          if (exp != null && exp.isBefore(DateTime.now().toUtc())) {
            return (hit: true, value: null);
          }
          return cached;
        },
        toCache: (row) => row,
        server: () {
          try {
            return _c
                .from('conversation_ambiance')
                .stream(primaryKey: ['conversation_id'])
                .eq('conversation_id', conv)
                .map((r) {
              if (r.isEmpty) return null;
              final exp =
                  DateTime.tryParse(r.first['expires_at']?.toString() ?? '');
              if (exp != null && exp.isBefore(DateTime.now().toUtc())) {
                return null;
              }
              return r.first;
            });
          } catch (_) {
            return const Stream<Map<String, dynamic>?>.empty();
          }
        },
        overlay: (row, actions) => kenAmbianceOverlay(row, actions, conv),
      );

  Future<void> setAmbiance(String conv, String? ambianceId) async {
    final uid = _uid;
    if (uid == null) return;
    await _enqueueKen<Map<String, dynamic>?>(
      ownerId: uid,
      type: 'ambiance',
      key: 'ambiance:$conv',
      payload: {
        'conversation_id': conv,
        'ambiance_id': ambianceId,
        'updated_by': uid,
        'actor_id': uid,
        // 24h la kòmanse nan desizyon an (enqueue), pa flush la:
        // si net la tounen apre ekspirasyon an, aksyon an jete.
        if (ambianceId != null)
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 24))
              .toIso8601String(),
      },
      section: 'ambiance',
      cacheId: conv,
      sectionLimit: 30,
      emptyValue: null,
      fromCache: kenRowFromCache,
      toCache: (row) => row,
      overlay: (row, actions) => kenAmbianceOverlay(row, actions, conv),
    );
  }

  // ---- Anivèsè ----

  Stream<Map<String, dynamic>?> anniversaryStream(String conv) =>
      _cachedKenStream<Map<String, dynamic>?>(
        sharedKey: 'anniversary:${_uid ?? ''}:$conv',
        section: 'anniversary',
        cacheId: conv,
        sectionLimit: 30,
        emptyValue: null,
        fromCache: kenRowFromCache,
        toCache: (row) => row,
        server: () {
          try {
            return _c
                .from('conversation_anniversaries')
                .stream(primaryKey: ['conversation_id'])
                .eq('conversation_id', conv)
                .map((r) => r.isEmpty ? null : r.first);
          } catch (_) {
            return const Stream<Map<String, dynamic>?>.empty();
          }
        },
        overlay: (row, actions) => kenAnniversaryOverlay(row, actions, conv),
      );

  Future<void> setAnniversary(String conv, DateTime date) async {
    final uid = _uid;
    if (uid == null) return;
    await _enqueueKen<Map<String, dynamic>?>(
      ownerId: uid,
      type: 'anniversary',
      key: 'anniversary:$conv',
      payload: {
        'conversation_id': conv,
        'anniversary_date':
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'set_by': uid,
        'actor_id': uid,
      },
      section: 'anniversary',
      cacheId: conv,
      sectionLimit: 30,
      emptyValue: null,
      fromCache: kenRowFromCache,
      toCache: (row) => row,
      overlay: (row, actions) => kenAnniversaryOverlay(row, actions, conv),
    );
  }

  /// Efase anivèsè diskisyon an (RLS delete patisipan nan SQL v2).
  Future<void> deleteAnniversary(String conv) async {
    final uid = _uid;
    if (uid == null) return;
    await _enqueueKen<Map<String, dynamic>?>(
      ownerId: uid,
      type: 'anniversary',
      key: 'anniversary:$conv',
      payload: {
        'conversation_id': conv,
        'anniversary_date': null,
        'set_by': uid,
        'actor_id': uid,
      },
      section: 'anniversary',
      cacheId: conv,
      sectionLimit: 30,
      emptyValue: null,
      fromCache: kenRowFromCache,
      toCache: (row) => row,
      overlay: (row, actions) => kenAnniversaryOverlay(row, actions, conv),
    );
  }

  // ---- Mood Glow + pwofil ----

  /// Glow la pase nan file vibe a (eta absoli konplè, menm
  /// ekspirasyon an): ansyen update dirèk la sou yon liy ki
  /// ka pa egziste te yon 0-liy silans.
  Future<void> setGlow(String glow) => VibeService.instance.setGlow(glow);

  /// Yon sèl chemen save pwofil la (Aura/non/bio/anivèsè/
  /// triptych): anvlòp `{user_id, actor_id, values}` nan file
  /// a, optimis konplè A (stream + notifier + kach), epi
  /// rezilta onèt la retounen: saved sèlman apre verifikasyon
  /// sèvè a, queued si siyal la poko, failed si refi pwouve.
  /// Règ Kendy: anrejistre = 100%, konfimasyon pa janm manti,
  /// modifikasyon an swiv menm realtime la A/B.
  Future<OfflineSaveOutcome> updateProfile(
      Map<String, dynamic> values) async {
    final uid = _uid;
    if (uid == null || values.isEmpty) return OfflineSaveOutcome.failed;
    ensureOfflineExecutors();
    final previous = AuthService.instance.cachedMyProfile == null
        ? null
        : Map<String, dynamic>.from(AuthService.instance.cachedMyProfile!);
    await OfflineActions.instance.enqueue(
      ownerId: uid,
      type: 'profile',
      key: 'profile:$uid',
      payload: {
        'user_id': uid,
        'actor_id': uid,
        'values': Map<String, dynamic>.from(values),
      },
    );
    AuthService.instance.applyOptimisticProfile(values);
    _kenCacheSaveChain = _kenCacheSaveChain.then((_) async {
      try {
        final data = await OfflineCache.instance.load(uid);
        final profile = data?['my_profile'];
        if (profile is Map && profile['id']?.toString() == uid) {
          await OfflineCache.instance.saveMerged(uid, {
            'my_profile': {...Map<String, dynamic>.from(profile), ...values},
          });
        }
      } catch (_) {}
    });
    final outcome =
        await OfflineActions.instance.awaitOutcome(uid, 'profile:$uid');
    if (outcome == OfflineSaveOutcome.failed) {
      AuthService.instance.revertOptimisticProfile(previous);
    }
    return outcome;
  }

  /// Badj yo, kach anvan sèvè: offline, dènye badj sèvè a te
  /// voye yo parèt apati [OfflineCache] (kle `badges`,
  /// `{userId: [ids]}`, owner = uid konekte a) olye 0/5.
  /// Chak emisyon sèvè sove nan kach la.
  Stream<List<Map<String, dynamic>>> badgesStream(String userId) =>
      // Kle a gen owner a ladan l: chanjman kont pa janm sèvi
      // ak kach/join ansyen kont lan.
      _shared.stream(
          'badges:${_uid ?? ''}:$userId', () => _badgesSource(userId));

  Stream<List<Map<String, dynamic>>> _badgesSource(String userId) {
    return Stream<List<Map<String, dynamic>>>.multi((multi) {
      var closed = false;
      var emitted = false;
      void emit(List<Map<String, dynamic>> rows) {
        if (closed || multi.isClosed) return;
        emitted = true;
        multi.add(rows);
      }

      final owner = _uid;
      if (owner != null && owner.isNotEmpty) {
        // Kach la an premye si sèvè a poko reponn (offline:
        // sèvè a pa janm emèt, kach la rete afiche).
        OfflineCache.instance.load(owner).then((data) {
          if (closed || emitted) return;
          final cached = kenBadgesRowsFromCache(data?['badges'], userId);
          if (cached.isNotEmpty) emit(cached);
        }).catchError((_) {});
      }
      StreamSubscription<List<Map<String, dynamic>>>? sub;
      try {
        sub = _c
            .from('user_badges')
            .stream(primaryKey: ['user_id', 'badge_id'])
            .eq('user_id', userId)
            .listen(
              (rows) {
                emit(rows);
                if (owner != null && owner.isNotEmpty) {
                  _saveBadges(owner, userId, rows);
                }
              },
              onError: (Object error, StackTrace stack) {
                // Kach la deja afiche: erè rezo a pa efase l
                // (offline pa janm retounen 0/5).
                if (!closed && !emitted && !multi.isClosed) {
                  multi.addError(error, stack);
                }
              },
            );
      } catch (_) {
        // Supabase poko inisyalize (tès): kach la si l genyen,
        // sinon eta vid, pa krash.
        if (owner == null || owner.isEmpty) {
          scheduleMicrotask(() => emit(const []));
        } else {
          OfflineCache.instance.load(owner).then((data) {
            if (!emitted) {
              emit(kenBadgesRowsFromCache(data?['badges'], userId));
            }
          }).catchError((_) => emit(const []));
        }
      }
      multi.onCancel = () async {
        closed = true;
        await sub?.cancel();
      };
    });
  }

  void _saveBadges(
      String owner, String userId, List<Map<String, dynamic>> rows) {
    // Chèn nan: fizyone-lekti-ekriti yo youn apre lòt, yon
    // emisyon pou yon itilizatè pa efase badj yon lòt nan kach la.
    _badgesSaveChain = _badgesSaveChain.then((_) async {
      try {
        final data = await OfflineCache.instance.load(owner);
        await OfflineCache.instance.saveMerged(owner, {
          'badges': kenBadgesCacheMerged(data?['badges'], userId, rows),
        });
      } catch (_) {
        // Kach la pa janm bloke badj yo.
      }
    });
  }
}


Map<String, dynamic> kenDecodeBody(String body) {
  try {
    final m = jsonDecode(body);
    if (m is Map) return m.cast<String, dynamic>();
  } catch (_) {}
  return {'text': body};
}

/// Aperçu lis Discussions pou nouvo kind yo (pa janm JSON brit).
String? kenKindPreview(String kind, String body) {
  final m = kenDecodeBody(body);
  switch (kind) {
    case 'scratch':
      return '✨ ${kenScratchName()}';
    case 'letter':
      return '💌 ${kenLetterName()}';
    case 'promise':
      return '🤝 ${_tr('Promesse', 'Pwomès', 'Promise', 'Promesa')} : ${m['title'] ?? ''}';
    case 'checklist':
      return '✅ ${_tr('Liste', 'Lis', 'List', 'Lista')} : ${m['title'] ?? ''}';
  }
  return null;
}

/// Dat + lè échéance pwomès la, an lè lokal: « 12/01/2027 • 18h30 ».
String kenFormatDue(DateTime due) {
  final d = due.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} • ${d.hour}h${two(d.minute)}';
}

/// Tan rete anbyans lan: « 23h40 », « 45 min », « 0 min » si ekspire.
String kenAmbianceRemaining(DateTime expiresAt, DateTime now) {
  final left = expiresAt.difference(now);
  if (left.isNegative || left.inMinutes < 1) return '0 min';
  if (left.inHours >= 1) {
    return '${left.inHours}h${(left.inMinutes % 60).toString().padLeft(2, '0')}';
  }
  return '${left.inMinutes} min';
}

/// Jou ki rete anvan pwochen anivèsè a (0 = jodi a).
int kenDaysUntilAnniversary(int day, int month, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  var next = DateTime(now.year, month, day);
  if (next.isBefore(today)) next = DateTime(now.year + 1, month, day);
  return next.difference(today).inDays;
}

/// Wotè kat lèt la selon longè tèks la: tèks la pa janm koupe
/// anndan kat la (min 170 jan anvan, li grandi jous 430; pi long
/// pase sa, bouton « Lire en entier » louvri fèy scroll la).
double kenLetterHeight(String text, String title) {
  final full = title.isEmpty ? text : '$title\n\n$text';
  var lines = 1; // liy 💌 a
  for (final part in full.split('\n')) {
    lines += math.max(1, (part.length / 27).ceil());
  }
  return (44 + lines * 23.2).clamp(170.0, 430.0);
}

bool kenLetterIsLong(String text, String title) =>
    kenLetterHeight(text, title) >= 430.0;

/// Pwomès ekspire: due_at pase epi eta a poko rezoud
/// (pending/accepted). Eta derive kliyan, pa yon status SQL:
/// status SQL yo rete pending/accepted/kept/broken/cancelled.
bool kenPromiseExpired(String status, DateTime? due, DateTime now) =>
    due != null &&
    (status == 'pending' || status == 'accepted') &&
    due.isBefore(now);

/// Mesaj erè klè pou itilizatè a (pa silans, pa kòd brit sèlman).
String kenFeatureError(Object e) {
  if (e is PostgrestException) {
    final m = e.message.trim();
    final err = _tr('Erreur', 'Erè', 'Error', 'Error');
    return m.isEmpty
        ? '${_tr('Erreur serveur', 'Erè sèvè', 'Server error', 'Error del servidor')} (${e.code ?? '?'})'
        : '$err : $m';
  }
  return '${_tr('Erreur', 'Erè', 'Error', 'Error')} : $e';
}

const _cardW = 250.0;

/// Ti vibrasyon pandan grate a (chak ~140 ms mouvman), san
/// bloke jès ScratchReveal la: Listener pa antre nan aren an.
class KenScratchHaptics extends StatelessWidget {
  const KenScratchHaptics({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    var last = DateTime.fromMillisecondsSinceEpoch(0);
    return Listener(
      onPointerMove: (_) {
        final now = DateTime.now();
        if (now.difference(last).inMilliseconds >= 140) {
          last = now;
          HapticFeedback.selectionClick();
        }
      },
      child: RepaintBoundary(child: child),
    );
  }
}

class KenScratchCard extends StatelessWidget {
  const KenScratchCard({super.key, required this.body, required this.mine, this.messageId, this.ownerId});
  final String body;
  final bool mine;
  final String? messageId;
  final String? ownerId;
  @override
  Widget build(BuildContext context) {
    final text = kenDecodeBody(body)['text']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: KenScratchHaptics(
          child: ScratchReveal(
        initialRevealed: mine,
        messageId: messageId,
        ownerId: ownerId,
        hint: '${kenScratchName()} ✨',
        // Revele a 55% grate (lòd Kendy), pa 70% defò a.
        threshold: 0.55,
        child: Container(
          width: _cardW,
          constraints: const BoxConstraints(minHeight: 110),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFFDB2777)]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w600)),
          ),
        ),
      )),
    );
  }
}

class KenLetterCard extends StatelessWidget {
  const KenLetterCard(
      {super.key, required this.body, required this.mine, this.dark = false});
  final String body;
  final bool mine;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body);
    final text = m['text']?.toString() ?? '';
    final title = m['title']?.toString() ?? '';
    final template = m['template']?.toString() ?? 'secret';
    // Kat la rete klè ak tèks fonse nan Clair, Sombre ak OLED:
    // lizib toupatou, zewo tèks nwa sou nwa.
    final (bg, accent, emoji) = switch (template) {
      'anniversaire' => (
          const Color(0xFFFFF1F2),
          const Color(0xFFDB2777),
          '🎂'
        ),
      'desole' => (const Color(0xFFEFF6FF), const Color(0xFF2563EB), '🙏'),
      'felicitations' => (
          const Color(0xFFECFDF5),
          const Color(0xFF059669),
          '🎉'
        ),
      _ => (const Color(0xFFFFFBEB), const Color(0xFFB45309), '🤫'),
    };
    final long = kenLetterIsLong(text, title);
    return SizedBox(
      width: _cardW,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        BreathingLetter(
          width: _cardW,
          height: kenLetterHeight(text, title),
          child: Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(14),
              border:
                  Border.all(color: accent.withValues(alpha: .45), width: 1.2),
            ),
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: Text(
                  title.isEmpty ? '$emoji\n$text' : '$emoji $title\n\n$text',
                  style: const TextStyle(
                      color: Color(0xFF292524), fontSize: 16, height: 1.45)),
            ),
          ),
        ),
        if (long)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: FilledButton.tonalIcon(
              onPressed: () =>
                  _showLetterSheet(context, dark, title, text, emoji),
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: Text(_tr('Lire en entier', 'Li l nèt', 'Read in full',
                  'Leer completa')),
            ),
          ),
      ]),
    );
  }
}

/// Fèy lekti lèt long la: scroll anime, fèy radius 28 tèm lan.
Future<void> _showLetterSheet(BuildContext context, bool dark, String title,
    String text, String emoji) async {
  await _sheet<void>(
      context,
      dark,
      (ctx) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _handle(dark),
                    _cascade(
                        0,
                        _sheetTitle(
                            title.isEmpty
                                ? '$emoji ${_tr('Lettre', 'Lèt', 'Letter', 'Carta')}'
                                : '$emoji $title',
                            dark)),
                    Flexible(
                      child: SingleChildScrollView(
                        child: _cascade(
                            1,
                            Text(text,
                                style: TextStyle(
                                    color: _fg(dark),
                                    fontSize: 16.5,
                                    height: 1.55))),
                      ),
                    ),
                  ]),
            ),
          ));
}

/// Eta aksyon an atant pou yon kat: 'failed' si yon aksyon
/// ki matche a refize sou sèvè a, 'queued' si l ap tann net
/// la, null si anyen pa an atant. Endikatè 🕓/⚠️ kat yo.
String? kenPendingState(List<Map<String, dynamic>> actions,
    bool Function(Map<String, dynamic>) matches) {
  String? state;
  for (final a in actions) {
    if (!matches(a)) continue;
    if (a['state']?.toString() == 'failed') return 'failed';
    state = 'queued';
  }
  return state;
}

class KenPromiseCard extends StatelessWidget {
  const KenPromiseCard({super.key, required this.body, required this.mine});
  final String body;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body);
    final id = m['promise_id']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: ValueListenableBuilder<int>(
        // File aksyon an chanje (enqueue/flush/failed): kat la
        // re-bati menm si stream sèvè a poko emèt (offline).
        valueListenable: OfflineActions.instance.revision,
        builder: (context, _, __) => StreamBuilder<Map<String, dynamic>?>(
        stream: id.isEmpty ? null : KenFeatures.instance.promiseStream(id),
        builder: (context, snap) {
          final uid0 = KenFeatures.instance.currentUserId ?? '';
          final row = kenPromiseOverlay(
              snap.data, OfflineActions.instance.overlaySync(uid0), id);
          final pendingState = kenPendingState(
              OfflineActions.instance.pendingSync(uid0),
              (a) => a['key']?.toString() == 'promise:$id');
          final title =
              row?['title']?.toString() ??
              m['title']?.toString() ??
              _tr('Promesse', 'Pwomès', 'Promise', 'Promesa');
          final detail =
              row?['detail']?.toString() ?? m['detail']?.toString() ?? '';
          final status = row?['status']?.toString() ?? 'pending';
          // SQL v2: due_at (pa deadline_at).
          final due = DateTime.tryParse(
              row?['due_at']?.toString() ?? m['due_at']?.toString() ?? '');
          final creatorId = row?['creator_id']?.toString();
          final uid = KenFeatures.instance.currentUserId;
          final isCreator = creatorId != null && creatorId == uid;
          final kept = status == 'kept';
          final labels = {
            'pending': _tr('En attente', 'N ap tann', 'Pending', 'En espera'),
            'accepted':
                _tr('Acceptée 🤝', 'Aksepte 🤝', 'Accepted 🤝', 'Aceptada 🤝'),
            'kept': _tr('Tenue ✅', 'Kenbe ✅', 'Kept ✅', 'Cumplida ✅'),
            'broken': _tr('Brisée 💔', 'Kraze 💔', 'Broken 💔', 'Rota 💔'),
            'cancelled': _tr('Annulée', 'Anile', 'Cancelled', 'Cancelada'),
          };
          final expired = kenPromiseExpired(status, due, DateTime.now());
          final fg = mine ? Colors.white : const Color(0xFF111114);
          final sub = mine ? Colors.white70 : const Color(0xFF44444C);
          Future<void> act(String s) async {
            try {
              await KenFeatures.instance.setPromiseStatus(id, s);
            } catch (e) {
              if (context.mounted) _snack(context, kenFeatureError(e));
            }
          }

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFF14532D) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF22C55E), width: 1.4),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('🤝 ${kenPromiseName()}',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: sub)),
                  PromiseCardCheck(
                    title: title,
                    checked: kept,
                    // Koche a: A ak B toude ka make Tenue (RLS
                    // patisipan), sèlman apre Acceptée.
                    onChanged: (id.isEmpty || status != 'accepted')
                        ? null
                        : (v) => act(v ? 'kept' : 'accepted'),
                  ),
                  if (detail.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(detail,
                          style: TextStyle(color: sub, fontSize: 13.5)),
                    ),
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Wrap(spacing: 10, runSpacing: 2, children: [
                      Text(
                          expired
                              ? _tr('Expirée ⏰', 'Ekspire ⏰', 'Expired ⏰',
                                  'Vencida ⏰')
                              : (labels[status] ?? status),
                          style: TextStyle(
                              color: expired ? const Color(0xFFF59E0B) : fg,
                              fontSize: 13,
                              fontWeight: FontWeight.w700)),
                      if (pendingState != null)
                        Text(pendingState == 'failed' ? '⚠️' : '🕓',
                            style: const TextStyle(fontSize: 13)),
                      if (status == 'accepted' && due != null && !expired)
                        Text(
                            '⏳ ${_tr('reste', 'rete', 'left', 'quedan')} '
                            '${kenAmbianceRemaining(due, DateTime.now())}',
                            style: TextStyle(
                                color: fg,
                                fontSize: 13,
                                fontWeight: FontWeight.w700)),
                      if (due != null)
                        Text('📅 ${kenFormatDue(due)}',
                            style: TextStyle(
                                color: expired ? const Color(0xFFF59E0B) : sub,
                                fontSize: 13)),
                    ]),
                  ),
                  // Bouton yo sèlman lè liy sèvè a chaje: anvan sa
                  // nou pa konnen si se A oswa B.
                  if (id.isNotEmpty &&
                      row != null &&
                      status != 'kept' &&
                      status != 'cancelled' &&
                      status != 'broken')
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(spacing: 6, runSpacing: 4, children: [
                        // Accepter: se B (pa kreyatè a) ki aksepte,
                        // an tan reyèl sou kat A a tou.
                        if (status == 'pending' && !isCreator)
                          FilledButton(
                              onPressed: () => act('accepted'),
                              style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white),
                              child: Text(_tr('Accepter 🤝', 'Aksepte 🤝', 'Accept 🤝',
                                  'Aceptar 🤝'))),
                        if (status == 'pending' && isCreator)
                          Text(
                              _tr('En attente de l’autre…',
                                  'N ap tann lòt la…',
                                  'Waiting for the other person…',
                                  'Esperando a la otra persona…'),
                              style: TextStyle(color: sub, fontSize: 12.5)),
                        if (status == 'pending' && !isCreator)
                          TextButton(
                              onPressed: () => act('cancelled'),
                              style: TextButton.styleFrom(
                                  foregroundColor: sub),
                              child: Text(_tr('Décliner', 'Refize', 'Decline',
                                  'Rechazar'))),
                        if (status == 'accepted')
                          FilledButton(
                              onPressed: () => act('kept'),
                              style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF16A34A),
                                  foregroundColor: Colors.white),
                              child: Text(_tr('Tenue ✅', 'Kenbe ✅', 'Kept ✅',
                                  'Cumplida ✅'))),
                        if (!(status == 'pending' && !isCreator))
                          TextButton(
                              onPressed: () => act('cancelled'),
                              style: TextButton.styleFrom(foregroundColor: sub),
                              child: Text(
                                  _tr('Annuler', 'Anile', 'Cancel', 'Cancelar'))),
                      ]),
                    ),
                ],
              ),
            ),
          );
        },
        ),
      ),
    );
  }
}

class KenChecklistCard extends StatelessWidget {
  const KenChecklistCard(
      {super.key, required this.body, required this.mine, this.dark = false});
  final String body;
  final bool mine;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body);
    final id = m['checklist_id']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: ValueListenableBuilder<int>(
        valueListenable: OfflineActions.instance.revision,
        builder: (context, _, __) =>
            StreamBuilder<List<Map<String, dynamic>>>(
        stream:
            id.isEmpty ? null : KenFeatures.instance.checklistItemsStream(id),
        builder: (context, snap) {
          var rows = snap.data ?? const <Map<String, dynamic>>[];
          if (m['items'] is List) {
            // Mesaj la an atant / san net: atik body yo fizyone
            // ak liy stream/kach yo (dedup pa id), lis la pa
            // parèt vid ni atik ajoute offline yo pa kache yo.
            final known = {for (final r in rows) r['id']?.toString()};
            rows = [
              ...rows,
              for (final raw in m['items'] as List)
                if (raw is Map && !known.contains(raw['id']?.toString()))
                  {
                    'id': raw['id']?.toString() ?? '',
                    'label': raw['label']?.toString() ?? '',
                    'position': (raw['position'] as num?)?.toInt() ?? 0,
                    'is_done': false,
                  },
            ];
          }
          final uid0 = KenFeatures.instance.currentUserId ?? '';
          rows = kenChecklistOverlay(
              rows, OfflineActions.instance.overlaySync(uid0), id);
          final rowIds = {for (final r in rows) r['id']?.toString()};
          final pendingState = kenPendingState(
              OfflineActions.instance.pendingSync(uid0), (a) {
            final payload = a['payload'];
            if (payload is! Map) return false;
            if (a['type'] == 'checklist_add') {
              return payload['checklist_id']?.toString() == id;
            }
            if (a['type'] == 'checklist_toggle') {
              return rowIds.contains(payload['item_id']?.toString());
            }
            return false;
          });
          final doneCount = rows.where((r) => r['is_done'] == true).length;
          // Fon ble fonse pou A ak B toude: tèks atik BLAN,
          // koche white70, chèk vèt, bare lè fini.
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFF1E3A8A),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(children: [
                  Expanded(
                    child: Text('✅ ${m['title'] ?? 'Lis a Koche'}',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                            color: Colors.white)),
                  ),
                  if (pendingState != null)
                    Text(pendingState == 'failed' ? '⚠️' : '🕓',
                        style: const TextStyle(fontSize: 14)),
                ]),
                if (rows.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('$doneCount/${rows.length}',
                        style: const TextStyle(
                            color: Colors.white70, fontSize: 12.5)),
                  ),
                const SizedBox(height: 6),
                if (rows.isEmpty)
                  Text(
                      snap.hasError
                          ? kenFeatureError(snap.error!)
                          : snap.connectionState == ConnectionState.waiting
                              ? _tr('Chargement…', 'Chajman…', 'Loading…',
                                  'Cargando…')
                              : _tr(
                                  'Aucun élément — ajoute le premier ✨',
                                  'Poko gen eleman — ajoute premye a ✨',
                                  'No items yet — add the first one ✨',
                                  'Aún no hay elementos — añade el primero ✨'),
                      style: const TextStyle(color: Colors.white70))
                else
                  for (final r in rows)
                    _KenCheckRow(
                      label: r['label'].toString(),
                      done: r['is_done'] == true,
                      onTap: () async {
                        try {
                          await KenFeatures.instance.toggleChecklistItem(
                              r['id'].toString(), r['is_done'] != true);
                        } catch (e) {
                          if (context.mounted) {
                            _snack(context, kenFeatureError(e));
                          }
                        }
                      },
                    ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: id.isEmpty
                        ? null
                        : () async {
                            final label = await _askText(
                                context,
                                _tr('Ajouter', 'Ajoute', 'Add', 'Añadir'),
                                _tr('Nouvel élément', 'Nouvo eleman',
                                    'New item', 'Nuevo elemento'),
                                dark: dark);
                            if (label != null && label.trim().isNotEmpty) {
                              try {
                                await KenFeatures.instance
                                    .addChecklistItem(id, label, rows.length);
                              } catch (e) {
                                if (context.mounted) {
                                  _snack(context, kenFeatureError(e));
                                }
                              }
                            }
                          },
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.add, size: 18),
                    label: Text(_tr('Ajouter', 'Ajoute', 'Add', 'Añadir')),
                  ),
                ),
              ],
            ),
          );
        },
            ),
      ),
    );
  }
}

/// Liy lis la: sèk white70, chèk vèt anime, tèks blan bare.
class _KenCheckRow extends StatelessWidget {
  const _KenCheckRow(
      {required this.label, required this.done, required this.onTap});
  final String label;
  final bool done;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: done ? 1 : 0),
            duration:
                disabled ? Duration.zero : const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
            builder: (context, t, _) => Row(children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF22C55E).withValues(alpha: 0.25 * t),
                  border: Border.all(
                    color:
                        Color.lerp(Colors.white70, const Color(0xFF22C55E), t)!,
                    width: 1.8,
                  ),
                ),
                child: t > 0.05
                    ? Opacity(
                        opacity: t,
                        child: const Icon(Icons.check_rounded,
                            size: 16, color: Color(0xFF4ADE80)))
                    : null,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Stack(alignment: Alignment.centerLeft, children: [
                  Text(label,
                      style: TextStyle(
                        fontSize: 15,
                        color: Color.lerp(Colors.white, Colors.white70, t),
                      )),
                  FractionallySizedBox(
                    widthFactor: t,
                    child: Container(
                        height: 2,
                        color: const Color(0xFF4ADE80).withValues(alpha: 0.9)),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

// ---------- Refonte UI/UX Travay C (2026-12-31) ----------
// Fèy blan awondi radius 28 an Clair, fonse pwòp an Sombre/OLED,
// tit serif, ikòn won pastel, zewo dyalòg nwa fòse an Clair.
Color _bg(bool dark) => dark ? const Color(0xFF17171B) : Colors.white;
Color _fg(bool dark) => dark ? Colors.white : const Color(0xFF111114);
Color _sub(bool dark) => dark ? Colors.white70 : const Color(0xFF5A5A63);
const _blue = Color(0xFF2563EB);
String get _lang => AppSettings.instance.language.value;
String _tr(String fr, String ht, String en, String es) =>
    switch (_lang) { 'ht' => ht, 'en' => en, 'es' => es, _ => fr };

/// Menm _tr 4 lang la pou lòt fichye Travay C yo (chat, profil):
/// fr/ht/en/es obligatwa, okenn tonbe fransè an silans.
String kenTr4(String fr, String ht, String en, String es) =>
    _tr(fr, ht, en, es);

Future<T?> _sheet<T>(BuildContext context, bool dark, WidgetBuilder builder) =>
    safeShowModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: _bg(dark),
        shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
        builder: builder);

Widget _handle(bool dark) => Center(
    child: Container(
        width: 42,
        height: 4.5,
        margin: const EdgeInsets.only(top: 10, bottom: 14),
        decoration: BoxDecoration(
            color: _sub(dark).withValues(alpha: .35),
            borderRadius: BorderRadius.circular(99))));
Widget _sheetTitle(String t, bool dark, [String? sub]) =>
    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t,
          style: TextStyle(
              fontFamily: 'serif',
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: _fg(dark))),
      if (sub != null)
        Padding(
            padding: const EdgeInsets.only(top: 4),
            child:
                Text(sub, style: TextStyle(color: _sub(dark), fontSize: 13.5))),
      const SizedBox(height: 14)
    ]);

InputDecoration _dec(String hint, bool dark) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: _sub(dark)),
    filled: true,
    fillColor: dark ? const Color(0xFF232329) : const Color(0xFFF2F2F5),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _blue, width: 1.5)));

Widget _field(TextEditingController c, String hint, bool dark,
        {int maxLines = 1, int? maxLength, bool autofocus = false}) =>
    Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
            controller: c,
            maxLines: maxLines,
            maxLength: maxLength,
            autofocus: autofocus,
            style: TextStyle(color: _fg(dark), fontSize: 15.5),
            decoration: _dec(hint, dark)));

/// Bouton contour: koulè eksplisit (tèm app la toujou sombre,
/// san sa tèks la ta blan sou fèy blan Clair la).
ButtonStyle _outlineStyle(bool dark) => OutlinedButton.styleFrom(
    foregroundColor: _fg(dark),
    side: BorderSide(color: _sub(dark).withValues(alpha: .55)),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    padding: const EdgeInsets.symmetric(vertical: 14));

Widget _primary(String label, VoidCallback? onTap) => SizedBox(
    height: 52,
    child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
            backgroundColor: _blue,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16))),
        child: Text(label,
            style:
                const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))));

Widget _cascade(int i, Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 260 + i * 45),
    curve: Curves.easeOutCubic,
    builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
    child: child);

void _snack(BuildContext context, String msg) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }
}

Future<String?> _askText(BuildContext context, String title, String hint,
    {int maxLines = 3, bool dark = false}) async {
  final ctrl = TextEditingController();
  final r = await _sheet<String>(
      context,
      dark,
      (ctx) => SafeArea(
          top: false,
          child: Padding(
              padding: EdgeInsets.fromLTRB(
                  20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _handle(dark),
                    _sheetTitle(title, dark),
                    _field(ctrl, hint, dark,
                        maxLines: maxLines, autofocus: true),
                    _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'),
                        () => Navigator.pop(ctx, ctrl.text)),
                  ]))));
  ctrl.dispose();
  return r;
}

/// Wheels jou + mwa (san ane), validation 30 jou / 29 fevriye.
Future<({int day, int month})?> _pickDayMonth(BuildContext context, bool dark,
    {int? day, int? month, bool allowClear = false}) {
  var d = day ?? 1, m = month ?? 1;
  const monthsFr = [
    'Janvier',
    'Février',
    'Mars',
    'Avril',
    'Mai',
    'Juin',
    'Juillet',
    'Août',
    'Septembre',
    'Octobre',
    'Novembre',
    'Décembre'
  ];
  const monthsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  const monthsEs = [
    'Enero',
    'Febrero',
    'Marzo',
    'Abril',
    'Mayo',
    'Junio',
    'Julio',
    'Agosto',
    'Septiembre',
    'Octubre',
    'Noviembre',
    'Diciembre'
  ];
  const monthsHt = [
    'Janvye',
    'Fevriye',
    'Mas',
    'Avril',
    'Me',
    'Jen',
    'Jiyè',
    'Out',
    'Septanm',
    'Oktòb',
    'Novanm',
    'Desanm'
  ];
  int maxDay(int mm) => mm == 2 ? 29 : ([4, 6, 9, 11].contains(mm) ? 30 : 31);
  return _sheet<({int day, int month})>(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _handle(dark),
                        _sheetTitle(
                            '🎂 ${_tr('Anniversaire', 'Anivèsè', 'Birthday', 'Cumpleaños')}',
                            dark,
                            _tr('Jour et mois seulement, sans année',
                                'Jou ak mwa sèlman, san ane',
                                'Day and month only, no year',
                                'Solo día y mes, sin año')),
                        Row(children: [
                          Expanded(
                              child: DropdownButtonFormField<int>(
                                  initialValue: d,
                                  dropdownColor: _bg(dark),
                                  style: TextStyle(color: _fg(dark)),
                                  decoration: _dec(
                                      _tr('Jour', 'Jou', 'Day', 'Día'), dark),
                                  items: [
                                    for (var i = 1; i <= maxDay(m); i++)
                                      DropdownMenuItem(
                                          value: i, child: Text('$i'))
                                  ],
                                  onChanged: (v) =>
                                      setLocal(() => d = v ?? d))),
                          const SizedBox(width: 12),
                          Expanded(
                              child: DropdownButtonFormField<int>(
                                  initialValue: m,
                                  dropdownColor: _bg(dark),
                                  style: TextStyle(color: _fg(dark)),
                                  decoration: _dec(
                                      _tr('Mois', 'Mwa', 'Month', 'Mes'), dark),
                                  items: [
                                    for (var i = 1; i <= 12; i++)
                                      DropdownMenuItem(
                                          value: i,
                                          child: Text(switch (_lang) {
                                            'ht' => monthsHt[i - 1],
                                            'en' => monthsEn[i - 1],
                                            'es' => monthsEs[i - 1],
                                            _ => monthsFr[i - 1],
                                          }))
                                  ],
                                  onChanged: (v) => setLocal(() {
                                        m = v ?? m;
                                        if (d > maxDay(m)) d = maxDay(m);
                                      }))),
                        ]),
                        const SizedBox(height: 16),
                        _primary(
                            _tr('Enregistrer', 'Anrejistre', 'Save', 'Guardar'),
                            () => Navigator.pop(ctx, (day: d, month: m))),
                        if (allowClear)
                          TextButton(
                              onPressed: () =>
                                  Navigator.pop(ctx, (day: 0, month: 0)),
                              child: Text(
                                  _tr('Effacer', 'Efase', 'Clear', 'Borrar'))),
                      ])))));
}

/// Dat konplè wheels (échéance / souvenir), ane kounya..+5.
Future<DateTime?> _pickDateWheels(BuildContext context, bool dark, String title,
    {bool withTime = false}) {
  final now = DateTime.now();
  var d = now.day, m = now.month, y = now.year;
  var hh = now.hour, mm = (now.minute ~/ 5) * 5;
  int maxDay(int mm, int yy) => DateTime(yy, mm + 1, 0).day;
  return _sheet<DateTime>(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _handle(dark),
                        _sheetTitle(title, dark),
                        Row(children: [
                          for (final (vals, cur, set)
                              in <(List<int>, int, void Function(int))>[
                            (
                              [for (var i = 1; i <= maxDay(m, y); i++) i],
                              d,
                              (v) => d = v
                            ),
                            (
                              [for (var i = 1; i <= 12; i++) i],
                              m,
                              (v) => m = v
                            ),
                            (
                              [
                                for (var i = now.year - 5;
                                    i <= now.year + 5;
                                    i++)
                                  i
                              ],
                              y,
                              (v) => y = v
                            ),
                          ]) ...[
                            Expanded(
                                child: DropdownButtonFormField<int>(
                                    initialValue: cur,
                                    dropdownColor: _bg(dark),
                                    style: TextStyle(color: _fg(dark)),
                                    decoration: _dec('', dark),
                                    items: [
                                      for (final v in vals)
                                        DropdownMenuItem(
                                            value: v, child: Text('$v'))
                                    ],
                                    onChanged: (v) => setLocal(() {
                                          set(v ?? cur);
                                          if (d > maxDay(m, y))
                                            d = maxDay(m, y);
                                        }))),
                            const SizedBox(width: 8),
                          ],
                        ]),
                        if (withTime) ...[
                          const SizedBox(height: 12),
                          Row(children: [
                            Expanded(
                                child: DropdownButtonFormField<int>(
                                    initialValue: hh,
                                    dropdownColor: _bg(dark),
                                    style: TextStyle(color: _fg(dark)),
                                    decoration: _dec(
                                        _tr('Heure', 'Lè', 'Hour', 'Hora'),
                                        dark),
                                    items: [
                                      for (var i = 0; i < 24; i++)
                                        DropdownMenuItem(
                                            value: i, child: Text('${i}h'))
                                    ],
                                    onChanged: (v) =>
                                        setLocal(() => hh = v ?? hh))),
                            const SizedBox(width: 8),
                            Expanded(
                                child: DropdownButtonFormField<int>(
                                    initialValue: mm,
                                    dropdownColor: _bg(dark),
                                    style: TextStyle(color: _fg(dark)),
                                    decoration: _dec(
                                        _tr('Minutes', 'Minit', 'Minutes',
                                            'Minutos'),
                                        dark),
                                    items: [
                                      for (var i = 0; i < 60; i += 5)
                                        DropdownMenuItem(
                                            value: i,
                                            child: Text(
                                                i.toString().padLeft(2, '0')))
                                    ],
                                    onChanged: (v) =>
                                        setLocal(() => mm = v ?? mm))),
                          ]),
                        ],
                        const SizedBox(height: 16),
                        _primary(
                            _tr('Enregistrer', 'Anrejistre', 'Save', 'Guardar'),
                            () => Navigator.pop(
                                ctx,
                                DateTime(y, m, d, withTime ? hh : 0,
                                    withTime ? mm : 0))),
                      ])))));
}

Widget _tile(bool dark, int i, IconData icon, Color color, String title,
        String sub, VoidCallback onTap) =>
    _cascade(
        i,
        ListTile(
            leading: CircleAvatar(
                backgroundColor: color.withValues(alpha: .16),
                child: Icon(icon, color: color)),
            title: Text(title,
                style:
                    TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
            subtitle: Text(sub, style: TextStyle(color: _sub(dark))),
            trailing: Icon(Icons.chevron_right, color: _sub(dark)),
            onTap: onTap));

/// Fèy « Moments & plus » lisib + vrais formulaires A↔B.
Future<bool> showKenFeaturesSheet(BuildContext context,
    {required String conversationId,
    required bool dark,
    void Function(String messageId)? onJumpToMessage,
    void Function(DateTime? date)? onJumpToDate,
    Map<String, String> messagePreviews = const {}}) async {
  var sent = false;
  Future<void> run(BuildContext ctx, Future<void> Function() f) async {
    try {
      await f();
      sent = true;
      if (ctx.mounted) Navigator.pop(ctx);
    } catch (e) {
      if (ctx.mounted) _snack(ctx, kenFeatureError(e));
    }
  }

  await _sheet<void>(
      context,
      dark,
      (sheetCtx) => SafeArea(
          top: false,
          child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
            _handle(dark),
            Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Align(
                    alignment: Alignment.centerLeft,
                    child: _sheetTitle(
                        _tr('✨ Moments & plus', '✨ Moman & plis',
                            '✨ Moments & more', '✨ Momentos y más'),
                        dark,
                        _tr('Des moments à vivre à deux',
                            'Moman pou viv a de',
                            'Moments to share together',
                            'Momentos para vivir en pareja')))),
            _tile(
                dark,
                0,
                Icons.auto_awesome,
                const Color(0xFFDB2777),
                kenScratchName(),
                _tr('Texte ou photo secrète à gratter',
                    'Tèks oswa foto sekrè pou grate',
                    'Secret text or photo to scratch',
                    'Texto o foto secreta para raspar'), () async {
              final r = await _scratchForm(sheetCtx, dark);
              if (r != null && sheetCtx.mounted) {
                await run(sheetCtx, () async {
                  if (r.bytes != null) {
                    await KenFeatures.instance.sendScratchPhoto(
                        conversationId, r.text, r.bytes!, r.ext);
                  } else {
                    await KenFeatures.instance
                        .sendScratch(conversationId, r.text);
                  }
                });
              }
            }),
            _tile(
                dark,
                1,
                Icons.mail_rounded,
                const Color(0xFF2563EB),
                kenLetterName(),
                _tr('Lettre dans une enveloppe animée',
                    'Lèt nan anvlòp anime',
                    'Letter in an animated envelope',
                    'Carta en un sobre animado'),
                () async {
              final r = await _letterForm(sheetCtx, dark);
              if (r != null && sheetCtx.mounted) {
                await run(
                    sheetCtx,
                    () => KenFeatures.instance.sendLetter(
                        conversationId, r.text,
                        title: r.title, template: r.template));
              }
            }),
            _tile(
                dark,
                2,
                Icons.handshake_rounded,
                const Color(0xFF22C55E),
                kenPromiseName(),
                _tr('Promesse partagée à tenir', 'Pwomès pataje pou kenbe',
                    'Shared promise to keep', 'Promesa compartida que cumplir'),
                () async {
              final r = await _promiseForm(sheetCtx, dark);
              if (r != null && sheetCtx.mounted) {
                await run(
                    sheetCtx,
                    () => KenFeatures.instance.sendPromise(
                        conversationId, r.title, r.detail,
                        deadline: r.deadline));
              }
            }),
            _tile(
                dark,
                3,
                Icons.checklist_rounded,
                const Color(0xFF0EA5E9),
                kenChecklistName(),
                _tr('Liste partagée en temps réel', 'Lis pataje an tan reyèl',
                    'Shared list in real time',
                    'Lista compartida en tiempo real'),
                () async {
              final r = await _checklistForm(sheetCtx, dark);
              if (r != null && sheetCtx.mounted) {
                await run(
                    sheetCtx,
                    () => KenFeatures.instance
                        .sendChecklist(conversationId, r.title, r.items));
              }
            }),
            _tile(
                dark,
                4,
                Icons.timeline_rounded,
                const Color(0xFFF59E0B),
                kenTimelineName(),
                _tr('Vos souvenirs, événement par événement',
                    'Souvenir nou yo', 'Your memories, event by event',
                    'Vuestros recuerdos, evento a evento'),
                () => showKenTimelineSheet(sheetCtx,
                    conversationId: conversationId,
                    dark: dark,
                    onJumpToMessage: onJumpToMessage == null
                        ? null
                        : (id) {
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            onJumpToMessage(id);
                          },
                    onJumpToDate: onJumpToDate == null
                        ? null
                        : (d) {
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            onJumpToDate(d);
                          })),
            _tile(
                dark,
                5,
                Icons.cloud_rounded,
                const Color(0xFF8B7CF0),
                kenAmbianceName(),
                _tr('Pluie, étoiles ou confettis pendant 24h',
                    'Lapli, zetwal oswa konfeti 24h',
                    'Rain, stars or confetti for 24h',
                    'Lluvia, estrellas o confeti durante 24h'),
                () => showKenAmbianceSheet(sheetCtx,
                    conversationId: conversationId, dark: dark)),
            StreamBuilder<Map<String, dynamic>?>(
              stream: KenFeatures.instance.anniversaryStream(conversationId),
              builder: (context, snap) {
                final date = DateTime.tryParse(
                    snap.data?['anniversary_date']?.toString() ?? '');
                return _tile(
                    dark,
                    6,
                    Icons.cake_rounded,
                    const Color(0xFFF472B6),
                    _tr('Anniversaire', 'Anivèsè', 'Birthday', 'Cumpleaños'),
                    date == null
                        ? _tr('Date anniversaire de la discussion',
                            'Dat anivèsè diskisyon an',
                            'Conversation anniversary date',
                            'Fecha de aniversario de la conversación')
                        : '🎂 ${kenAnniversaryLabel(date.day, date.month)} • '
                            '${_tr('Modifier', 'Modifye', 'Edit', 'Editar')}',
                    () async {
                  // Dat la deja la: Modifier oswa Supprimer (RLS
                  // delete patisipan konfime nan SQL v2, pa nouvo SQL).
                  var action = 'edit';
                  if (date != null) {
                    final picked = await _sheet<String>(
                        sheetCtx,
                        dark,
                        (ctx) => SafeArea(
                            top: false,
                            child: Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(20, 0, 20, 20),
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _handle(dark),
                                      _sheetTitle(
                                          '🎂 ${kenAnniversaryLabel(date.day, date.month)}',
                                          dark),
                                      _primary(
                                          _tr('Modifier', 'Modifye', 'Edit',
                                              'Editar'),
                                          () => Navigator.pop(ctx, 'edit')),
                                      const SizedBox(height: 10),
                                      OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                            foregroundColor:
                                                const Color(0xFFEF4444),
                                            side: const BorderSide(
                                                color: Color(0xFFEF4444)),
                                            shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(16)),
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 14)),
                                        icon: const Icon(
                                            Icons.delete_outline_rounded),
                                        label: Text(_tr('Supprimer', 'Efase',
                                            'Delete', 'Eliminar')),
                                        onPressed: () =>
                                            Navigator.pop(ctx, 'delete'),
                                      ),
                                    ]))));
                    if (picked == null || !sheetCtx.mounted) return;
                    action = picked;
                  }
                  try {
                    if (action == 'delete') {
                      await KenFeatures.instance
                          .deleteAnniversary(conversationId);
                      if (sheetCtx.mounted) {
                        _snack(
                            sheetCtx,
                            _tr('🎂 Anniversaire supprimé',
                                '🎂 Anivèsè efase', '🎂 Anniversary deleted',
                                '🎂 Aniversario eliminado'));
                      }
                      return;
                    }
                    final r = await _pickDayMonth(sheetCtx, dark,
                        day: date?.day, month: date?.month);
                    if (r == null || !sheetCtx.mounted) return;
                    await KenFeatures.instance.setAnniversary(
                        conversationId, DateTime(2000, r.month, r.day));
                    if (sheetCtx.mounted) {
                      _snack(
                          sheetCtx,
                          _tr(
                              '🎂 Anniversaire enregistré !',
                              '🎂 Anivèsè anrejistre !',
                              '🎂 Birthday saved!',
                              '🎂 ¡Cumpleaños guardado!'));
                    }
                  } catch (e) {
                    if (sheetCtx.mounted) {
                      _snack(sheetCtx, kenFeatureError(e));
                    }
                  }
                });
              },
            ),
            _tile(
                dark,
                7,
                Icons.star_rounded,
                const Color(0xFFF5B841),
                kenGoldenName(),
                _tr('Tes messages en or, appui long pour marquer',
                    'Mesaj lò w yo, peze lontan pou make',
                    'Your golden messages, long-press to mark one',
                    'Tus mensajes de oro, mantén pulsado para marcar'),
                () => showKenGoldenSheet(sheetCtx,
                    conversationId: conversationId,
                    dark: dark,
                    messagePreviews: messagePreviews,
                    onJumpToMessage: onJumpToMessage == null
                        ? null
                        : (id) {
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                            onJumpToMessage(id);
                          })),
            _tile(
                dark,
                8,
                Icons.pin_drop_rounded,
                const Color(0xFFEF4444),
                _tr('Pin sur Photo', 'Pin sou Foto', 'Photo Pin',
                    'Pin en la foto'),
                _tr('Appui long sur une photo → Pin',
                    'Peze lontan sou foto → Pin',
                    'Long-press a photo → Pin',
                    'Mantén pulsada una foto → Pin'),
                () => _snack(
                    sheetCtx,
                    _tr(
                        '📍 Appui long sur une photo, puis « Pin »',
                        '📍 Peze lontan sou yon foto, apre « Pin »',
                        '📍 Long-press a photo, then « Pin »',
                        '📍 Mantén pulsada una foto y luego « Pin »'))),
            const SizedBox(height: 16),
          ]))));
  return sent;
}

Future<({String text, List<int>? bytes, String ext})?> _scratchForm(
    BuildContext context, bool dark) {
  final ctrl = TextEditingController();
  List<int>? bytes;
  var ext = 'jpg';
  var photo = false;
  return _sheet(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _handle(dark),
                        _sheetTitle(
                            '✨ Gratter pou wè',
                            dark,
                            _tr('Aperçu avant envoi, voile à gratter chez l’autre',
                                'Aperçu anvan voye, lòt la grate l',
                                'Preview before sending, the other person scratches it',
                                'Vista previa antes de enviar, la otra persona lo raspa')),
                        SegmentedButton<bool>(
                            segments: [
                              ButtonSegment(
                                  value: false,
                                  icon: const Icon(Icons.text_fields),
                                  label:
                                      Text(_tr('Texte secret', 'Tèks sekrè', 'Secret text',
                                          'Texto secreto'))),
                              ButtonSegment(
                                  value: true,
                                  icon: const Icon(Icons.photo_rounded),
                                  label:
                                      Text(_tr('Photo secrète', 'Foto sekrè', 'Secret photo',
                                          'Foto secreta'))),
                            ],
                            selected: {
                              photo
                            },
                            style: SegmentedButton.styleFrom(
                              backgroundColor: dark
                                  ? const Color(0xFF232329)
                                  : const Color(0xFFF2F2F5),
                              foregroundColor: _fg(dark),
                              selectedBackgroundColor: _blue,
                              selectedForegroundColor: Colors.white,
                              side: BorderSide(
                                  color: _sub(dark).withValues(alpha: .45)),
                            ),
                            onSelectionChanged: (s) =>
                                setLocal(() => photo = s.first)),
                        const SizedBox(height: 14),
                        if (photo) ...[
                          OutlinedButton.icon(
                              style: _outlineStyle(dark),
                              onPressed: () async {
                                final picked = await ImagePicker().pickImage(
                                    source: ImageSource.gallery,
                                    maxWidth: 1200,
                                    imageQuality: 85);
                                if (picked == null) return;
                                bytes = await picked.readAsBytes();
                                ext =
                                    picked.path.split('.').last.toLowerCase() ==
                                            'png'
                                        ? 'png'
                                        : 'jpg';
                                setLocal(() {});
                              },
                              icon: const Icon(Icons.photo_library_rounded),
                              label: Text(bytes == null
                                  ? _tr('Choisir la photo', 'Chwazi foto a',
                                      'Choose the photo', 'Elegir la foto')
                                  : _tr('Photo choisie ✓ — changer',
                                      'Foto chwazi ✓ — chanje',
                                      'Photo chosen ✓ — change',
                                      'Foto elegida ✓ — cambiar'))),
                          const SizedBox(height: 12),
                        ],
                        _field(
                            ctrl,
                            photo
                                ? _tr('Légende (optionnel)',
                                    'Lejand (opsyonèl)', 'Caption (optional)',
                                    'Leyenda (opcional)')
                                : _tr('Ton message secret…',
                                    'Mesaj sekrè w la…', 'Your secret message…',
                                    'Tu mensaje secreto…'),
                            dark,
                            maxLines: 3),
                        // Aperçu A
                        KenScratchHaptics(
                            child: ScratchReveal(
                                hint: '${kenScratchName()} ✨',
                                // Revele a 55% grate (lòd Kendy), pa 70% defò a.
                                threshold: 0.55,
                                child: Container(
                                    width: double.infinity,
                                    height: 90,
                                    decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: const LinearGradient(colors: [
                                          Color(0xFF7C3AED),
                                          Color(0xFFDB2777)
                                        ])),
                                    child: Center(
                                        child: Text(photo ? '🖼️' : '✨',
                                            style: const TextStyle(
                                                fontSize: 28)))))),
                        const SizedBox(height: 14),
                        _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
                          if (photo && bytes == null) {
                            _snack(
                                ctx,
                                _tr('Choisis une photo', 'Chwazi yon foto',
                                    'Choose a photo', 'Elige una foto'));
                            return;
                          }
                          if (!photo && ctrl.text.trim().isEmpty) return;
                          Navigator.pop(ctx, (
                            text: ctrl.text,
                            bytes: photo ? bytes : null,
                            ext: ext
                          ));
                        }),
                      ])))));
}

Future<({String title, String text, String template})?> _letterForm(
    BuildContext context, bool dark) {
  final title = TextEditingController(), text = TextEditingController();
  var template = 'secret';
  final models = [
    (
      'anniversaire',
      _tr('🎂 Anniversaire', '🎂 Anivèsè', '🎂 Birthday', '🎂 Cumpleaños')
    ),
    ('desole', _tr('🙏 Désolé', '🙏 Padon', '🙏 Sorry', '🙏 Perdón')),
    (
      'felicitations',
      _tr('🎉 Félicitations', '🎉 Felisitasyon', '🎉 Congratulations',
          '🎉 Felicidades')
    ),
    ('secret', _tr('🤫 Secret', '🤫 Sekrè', '🤫 Secret', '🤫 Secreto'))
  ];
  return _sheet(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        _handle(dark),
                        _sheetTitle('💌 ${kenLetterName()}', dark),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final (id, label) in models)
                            ChoiceChip(
                                label: Text(label),
                                selected: template == id,
                                backgroundColor: dark
                                    ? const Color(0xFF232329)
                                    : const Color(0xFFF2F2F5),
                                selectedColor: _blue,
                                checkmarkColor: Colors.white,
                                side: BorderSide(
                                    color: template == id
                                        ? _blue
                                        : _sub(dark).withValues(alpha: .45)),
                                labelStyle: TextStyle(
                                    color: template == id
                                        ? Colors.white
                                        : _fg(dark),
                                    fontWeight: FontWeight.w600),
                                onSelected: (_) =>
                                    setLocal(() => template = id)),
                        ]),
                        const SizedBox(height: 14),
                        _field(title, _tr('Titre', 'Tit', 'Title', 'Título'),
                            dark),
                        _field(
                            text,
                            _tr('Écris ta lettre…', 'Ekri lèt ou a…',
                                'Write your letter…', 'Escribe tu carta…'),
                            dark,
                            maxLines: 6),
                        _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
                          if (text.text.trim().isEmpty) return;
                          Navigator.pop(ctx, (
                            title: title.text,
                            text: text.text,
                            template: template
                          ));
                        }),
                      ]))))));
}

Future<({String title, String detail, DateTime? deadline})?> _promiseForm(
    BuildContext context, bool dark) {
  final title = TextEditingController(), detail = TextEditingController();
  DateTime? deadline;
  return _sheet(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _handle(dark),
                        _sheetTitle('🤝 ${kenPromiseName()}', dark),
                        _field(
                            title,
                            _tr('Titre / Promesse', 'Tit / Pwomès',
                                'Title / Promise', 'Título / Promesa'),
                            dark,
                            autofocus: true),
                        _field(
                            detail,
                            _tr('Détails (optionnel)', 'Detay (opsyonèl)',
                                'Details (optional)', 'Detalles (opcional)'),
                            dark,
                            maxLines: 3),
                        OutlinedButton.icon(
                            style: _outlineStyle(dark),
                            onPressed: () async {
                              final d = await _pickDateWheels(
                                  ctx,
                                  dark,
                                  _tr('📅 Échéance', '📅 Dat limit',
                                      '📅 Deadline', '📅 Fecha límite'),
                                  withTime: true);
                              if (d != null) setLocal(() => deadline = d);
                            },
                            icon: const Icon(Icons.calendar_month_rounded),
                            label: Text(deadline == null
                                ? _tr('Échéance (optionnel)',
                                    'Dat limit (opsyonèl)',
                                    'Deadline (optional)',
                                    'Fecha límite (opcional)')
                                : kenFormatDue(deadline!))),
                        const SizedBox(height: 14),
                        _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
                          if (title.text.trim().isEmpty) return;
                          Navigator.pop(ctx, (
                            title: title.text,
                            detail: detail.text,
                            deadline: deadline
                          ));
                        }),
                      ])))));
}

Future<({String title, List<String> items})?> _checklistForm(
    BuildContext context, bool dark) {
  final title = TextEditingController();
  final items = [TextEditingController(), TextEditingController()];
  return _sheet(
      context,
      dark,
      (ctx) => StatefulBuilder(
          builder: (ctx, setLocal) => SafeArea(
              top: false,
              child: Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, 0, 20, MediaQuery.viewInsetsOf(ctx).bottom + 20),
                  child: SingleChildScrollView(
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                        _handle(dark),
                        _sheetTitle('✅ ${kenChecklistName()}', dark),
                        _field(
                            title, _tr('Titre', 'Tit', 'Title', 'Título'), dark,
                            autofocus: true),
                        for (var i = 0; i < items.length; i++)
                          Row(children: [
                            Expanded(
                                child: _field(
                                    items[i],
                                    '${_tr('Élément', 'Eleman', 'Item', 'Elemento')} ${i + 1}',
                                    dark)),
                            IconButton(
                                icon: Icon(Icons.remove_circle_outline,
                                    color: _sub(dark)),
                                onPressed: items.length <= 1
                                    ? null
                                    : () => setLocal(
                                        () => items.removeAt(i).dispose())),
                          ]),
                        TextButton.icon(
                            onPressed: () => setLocal(
                                () => items.add(TextEditingController())),
                            style: TextButton.styleFrom(foregroundColor: _blue),
                            icon: const Icon(Icons.add),
                            label: Text(_tr(
                                'Ajouter un élément',
                                'Ajoute yon eleman',
                                'Add an item',
                                'Añadir un elemento'))),
                        const SizedBox(height: 8),
                        _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
                          final list = items
                              .map((c) => c.text.trim())
                              .where((t) => t.isNotEmpty)
                              .toList();
                          if (title.text.trim().isEmpty || list.isEmpty) return;
                          Navigator.pop(ctx, (title: title.text, items: list));
                        }),
                      ]))))));
}

/// « 24 décembre » selon lang app la.
String kenAnniversaryLabel(int day, int month) {
  const fr = [
    'janvier',
    'février',
    'mars',
    'avril',
    'mai',
    'juin',
    'juillet',
    'août',
    'septembre',
    'octobre',
    'novembre',
    'décembre'
  ];
  const ht = [
    'janvye',
    'fevriye',
    'mas',
    'avril',
    'me',
    'jen',
    'jiyè',
    'out',
    'septanm',
    'oktòb',
    'novanm',
    'desanm'
  ];
  const en = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  const es = [
    'enero',
    'febrero',
    'marzo',
    'abril',
    'mayo',
    'junio',
    'julio',
    'agosto',
    'septiembre',
    'octubre',
    'noviembre',
    'diciembre'
  ];
  final months = switch (_lang) { 'ht' => ht, 'en' => en, 'es' => es, _ => fr };
  final m = months[(month - 1).clamp(0, 11)];
  return _lang == 'en' ? '$m $day' : '$day $m';
}

/// Bannèt anivèsè diskisyon an: dat pataje A+B an tan reyèl,
/// dekont jou yo, bouton Modifier (picker tèm Clair/Sombre/OLED).
class KenAnniversaryBanner extends StatelessWidget {
  const KenAnniversaryBanner(
      {super.key, required this.conversationId, required this.dark});
  final String conversationId;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: KenFeatures.instance.anniversaryStream(conversationId),
      builder: (context, snap) {
        final date =
            DateTime.tryParse(snap.data?['anniversary_date']?.toString() ?? '');
        if (date == null) return const SizedBox.shrink();
        final days =
            kenDaysUntilAnniversary(date.day, date.month, DateTime.now());
        // Pa bannèt pèmanan: selebrasyon sèlman jou a / ≤3 jou anvan.
        if (days > 3) return const SizedBox.shrink();
        final when = days == 0
            ? _tr('Aujourd’hui 🎉', 'Jodi a 🎉', 'Today 🎉', 'Hoy 🎉')
            : _tr('dans $days jour${days > 1 ? 's' : ''}', 'nan $days jou',
                'in $days days', 'en $days días');
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          decoration: BoxDecoration(
            color: const Color(0xFFF472B6).withValues(alpha: dark ? .18 : .14),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: const Color(0xFFF472B6).withValues(alpha: .45)),
          ),
          child: Row(children: [
            const Text('🎂', style: TextStyle(fontSize: 18)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${kenAnniversaryLabel(date.day, date.month)} • $when',
                style: TextStyle(
                    color: _fg(dark),
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5),
              ),
            ),
            TextButton(
              onPressed: () async {
                final r = await _pickDayMonth(context, dark,
                    day: date.day, month: date.month);
                if (r == null || !context.mounted) return;
                try {
                  await KenFeatures.instance.setAnniversary(
                      conversationId, DateTime(2000, r.month, r.day));
                } catch (e) {
                  if (context.mounted) _snack(context, kenFeatureError(e));
                }
              },
              style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFDB2777)),
              child: Text(_tr('Modifier', 'Modifye', 'Edit', 'Editar')),
            ),
          ]),
        );
      },
    );
  }
}

/// Fèy Moments Or: lis mesaj lò yo, tap sote sou mesaj la.
Future<void> showKenGoldenSheet(BuildContext context,
    {required String conversationId,
    required bool dark,
    Map<String, String> messagePreviews = const {},
    void Function(String messageId)? onJumpToMessage}) async {
  await _sheet<void>(
      context,
      dark,
      (sheetCtx) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _handle(dark),
                    _sheetTitle(
                        '⭐ ${kenGoldenName()}',
                        dark,
                        _tr('Appui long sur un message pour le marquer en or',
                            'Peze lontan sou yon mesaj pou make l an lò',
                            'Long-press a message to mark it golden',
                            'Mantén pulsado un mensaje para marcarlo en oro')),
                    Flexible(
                      child: StreamBuilder<List<Map<String, dynamic>>>(
                        stream: KenFeatures.instance
                            .goldenRowsStream(conversationId),
                        builder: (context, snap) {
                          final rows = snap.data ?? const [];
                          if (rows.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                  _tr(
                                      'Aucun Moment Or pour le moment.\nAppui long sur un message → « Moment Or » ⭐',
                                      'Poko gen Moment Or.\nPeze lontan sou yon mesaj → « Moment Or » ⭐',
                                      'No Moment Or yet.\nLong-press a message → « Moment Or » ⭐',
                                      'Aún no hay Moment Or.\nMantén pulsado un mensaje → « Moment Or » ⭐'),
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: _sub(dark))),
                            );
                          }
                          return ListView.builder(
                            shrinkWrap: true,
                            itemCount: rows.length,
                            itemBuilder: (context, i) {
                              final r = rows[i];
                              final id = r['message_id'].toString();
                              final marked = DateTime.tryParse(
                                  r['marked_at']?.toString() ?? '');
                              return _cascade(
                                  i,
                                  ListTile(
                                    leading: Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: const Color(0xFFF5B841)
                                            .withValues(alpha: .18),
                                        border: Border.all(
                                            color: const Color(0xFFF5B841),
                                            width: 1.4),
                                      ),
                                      child: const Icon(Icons.star_rounded,
                                          color: Color(0xFFF5B841)),
                                    ),
                                    title: Text(
                                        messagePreviews[id] ??
                                            _tr(
                                                'Message en or',
                                                'Mesaj lò',
                                                'Golden message',
                                                'Mensaje de oro'),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: _fg(dark),
                                            fontWeight: FontWeight.w600)),
                                    subtitle: marked == null
                                        ? null
                                        : Text(
                                            '${marked.day}/${marked.month}/${marked.year}',
                                            style:
                                                TextStyle(color: _sub(dark))),
                                    trailing: Icon(Icons.north_east_rounded,
                                        color: _sub(dark), size: 18),
                                    onTap: onJumpToMessage == null
                                        ? null
                                        : () {
                                            Navigator.pop(sheetCtx);
                                            onJumpToMessage(id);
                                          },
                                  ));
                            },
                          );
                        },
                      ),
                    ),
                  ]),
            ),
          ));
}

Future<void> showKenTimelineSheet(BuildContext context,
    {required String conversationId,
    required bool dark,
    void Function(String messageId)? onJumpToMessage,
    void Function(DateTime? date)? onJumpToDate}) async {
  void jumpDate(DateTime? d, BuildContext sheetCtx) {
    if (onJumpToDate == null) {
      _snack(
          sheetCtx,
          _tr('Ouvre la discussion pour sauter',
              'Louvri diskisyon an pou sote', 'Open the conversation to jump',
              'Abre la conversación para saltar'));
      return;
    }
    Navigator.pop(sheetCtx);
    onJumpToDate(d);
  }

  await _sheet<void>(
      context,
      dark,
      (sheetCtx) => SafeArea(
          top: false,
          child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _handle(dark),
                    Row(children: [
                      Expanded(child: _sheetTitle('🕰️ ${kenTimelineName()}', dark)),
                      TextButton.icon(
                          icon: const Icon(Icons.add_circle,
                              size: 24, color: _blue),
                          label: Text(
                              _tr('Ajouter', 'Ajoute', 'Add', 'Añadir'),
                              style: const TextStyle(
                                  color: _blue, fontWeight: FontWeight.w800)),
                          onPressed: () async {
                            final title = TextEditingController(),
                                note = TextEditingController();
                            DateTime? at;
                            final ok = await _sheet<bool>(
                                sheetCtx,
                                dark,
                                (ctx) => StatefulBuilder(
                                    builder: (ctx, setLocal) => SafeArea(
                                        top: false,
                                        child: Padding(
                                            padding: EdgeInsets.fromLTRB(
                                                20,
                                                0,
                                                20,
                                                MediaQuery.viewInsetsOf(ctx)
                                                        .bottom +
                                                    20),
                                            child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.stretch,
                                                children: [
                                                  _handle(dark),
                                                  _sheetTitle(
                                                      _tr(
                                                          '✨ Nouveau souvenir',
                                                          '✨ Nouvo souvenir',
                                                          '✨ New memory',
                                                          '✨ Nuevo recuerdo'),
                                                      dark),
                                                  _field(
                                                      title,
                                                      _tr(
                                                          'Titre du souvenir',
                                                          'Tit souvenir la',
                                                          'Memory title',
                                                          'Título del recuerdo'),
                                                      dark,
                                                      autofocus: true),
                                                  _field(
                                                      note,
                                                      _tr(
                                                          'Note (optionnel)',
                                                          'Nòt (opsyonèl)',
                                                          'Note (optional)',
                                                          'Nota (opcional)'),
                                                      dark,
                                                      maxLines: 2),
                                                  OutlinedButton.icon(
                                                      style:
                                                          _outlineStyle(dark),
                                                      onPressed: () async {
                                                        final d =
                                                            await _pickDateWheels(
                                                                ctx,
                                                                dark,
                                                                _tr(
                                                                    '📅 Date',
                                                                    '📅 Dat',
                                                                    '📅 Date',
                                                                    '📅 Fecha'));
                                                        if (d != null)
                                                          setLocal(
                                                              () => at = d);
                                                      },
                                                      icon: const Icon(Icons
                                                          .calendar_month_rounded),
                                                      label: Text(at == null
                                                          ? _tr(
                                                              'Date (aujourd’hui)',
                                                              'Dat (jodi a)',
                                                              'Date (today)',
                                                              'Fecha (hoy)')
                                                          : '${at!.day}/${at!.month}/${at!.year}')),
                                                  const SizedBox(height: 14),
                                                  _primary(_tr('Ajouter', 'Ajoute', 'Add', 'Añadir'), () {
                                                    if (title.text
                                                        .trim()
                                                        .isEmpty) return;
                                                    Navigator.pop(ctx, true);
                                                  }),
                                                ])))));
                            if (ok == true) {
                              try {
                                await KenFeatures.instance.addTimelineEvent(
                                    conversationId, title.text, note.text,
                                    at: at);
                              } catch (e) {
                                if (sheetCtx.mounted) {
                                  _snack(sheetCtx, kenFeatureError(e));
                                }
                              }
                            }
                            title.dispose();
                            note.dispose();
                          }),
                    ]),
                    // Bouton sote: 1er message / 1 mois / 6 mois / 1 an.
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final (label, date) in <(String, DateTime?)>[
                        (
                          _tr('1er message', '1ye mesaj', '1st message',
                              '1er mensaje'),
                          null
                        ),
                        (
                          _tr('1 mois', '1 mwa', '1 month', '1 mes'),
                          DateTime.now().subtract(const Duration(days: 30))
                        ),
                        (
                          _tr('6 mois', '6 mwa', '6 months', '6 meses'),
                          DateTime.now().subtract(const Duration(days: 182))
                        ),
                        (
                          _tr('1 an', '1 an', '1 year', '1 año'),
                          DateTime.now().subtract(const Duration(days: 365))
                        ),
                      ])
                        ActionChip(
                          label: Text(label),
                          backgroundColor: dark
                              ? const Color(0xFF232329)
                              : const Color(0xFFF2F2F5),
                          side: BorderSide(
                              color: _sub(dark).withValues(alpha: .45)),
                          labelStyle: TextStyle(
                              color: _fg(dark), fontWeight: FontWeight.w600),
                          avatar: Icon(Icons.history_rounded,
                              size: 16, color: _fg(dark)),
                          onPressed: () => jumpDate(date, sheetCtx),
                        ),
                    ]),
                    const SizedBox(height: 10),
                    Flexible(
                        child: StreamBuilder<List<Map<String, dynamic>>>(
                            stream: KenFeatures.instance
                                .timelineStream(conversationId),
                            builder: (context, snap) {
                              final rows = snap.data ?? const [];
                              if (rows.isEmpty) {
                                return Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                        _tr(
                                            'Aucun souvenir pour le moment.\nAppuie sur + pour ajouter le premier ✨',
                                            'Poko gen souvenir.\nPeze + pou ajoute premye a ✨',
                                            'No memories yet.\nTap + to add the first one ✨',
                                            'Aún no hay recuerdos.\nToca + para añadir el primero ✨'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(color: _sub(dark))));
                              }
                              return ListView.builder(
                                  shrinkWrap: true,
                                  itemCount: rows.length,
                                  itemBuilder: (context, i) {
                                    final r = rows[i];
                                    final d = DateTime.tryParse(
                                        r['event_at']?.toString() ?? '');
                                    final photoId =
                                        r['photo_message_id']?.toString();
                                    return ChronologyGlow(
                                        glowOnMount: i == 0,
                                        child: ListTile(
                                          leading: const Icon(
                                              Icons.star_rounded,
                                              color: Color(0xFFF5B841)),
                                          title: Text(r['title'].toString(),
                                              style: TextStyle(
                                                  color: _fg(dark),
                                                  fontWeight: FontWeight.w600)),
                                          subtitle: Text(
                                              [
                                                if (d != null)
                                                  '${d.day}/${d.month}/${d.year}',
                                                if ((r['note']?.toString() ??
                                                        '')
                                                    .isNotEmpty)
                                                  r['note'].toString(),
                                              ].join(' • '),
                                              style:
                                                  TextStyle(color: _sub(dark))),
                                          trailing: Icon(
                                              Icons.north_east_rounded,
                                              color: _sub(dark),
                                              size: 18),
                                          // Tap: fèmen fèy la, scroll sou mesaj/dat la,
                                          // mesaj la briye (flash nan chat_page).
                                          onTap: () {
                                            if (photoId != null &&
                                                photoId.isNotEmpty &&
                                                onJumpToMessage != null) {
                                              Navigator.pop(sheetCtx);
                                              onJumpToMessage(photoId);
                                            } else {
                                              jumpDate(d, sheetCtx);
                                            }
                                          },
                                        ));
                                  });
                            })),
                  ]))));
}

Future<void> showKenAmbianceSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  await _sheet<void>(
      context,
      dark,
      (sheetCtx) =>
          _KenAmbianceSheetBody(conversationId: conversationId, dark: dark));
}

/// Kò fèy anbyans lan: badj « Actif » + koche + dekont tan rete,
/// mete ajou chak 30 segond; tap aplike san fèmen fèy la.
class _KenAmbianceSheetBody extends StatefulWidget {
  const _KenAmbianceSheetBody(
      {required this.conversationId, required this.dark});
  final String conversationId;
  final bool dark;
  @override
  State<_KenAmbianceSheetBody> createState() => _KenAmbianceSheetBodyState();
}

class _KenAmbianceSheetBodyState extends State<_KenAmbianceSheetBody> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final options = <(String?, String, String, List<Color>)>[
      (
        'pluie',
        _tr('🌧️ Pluie', '🌧️ Lapli', '🌧️ Rain', '🌧️ Lluvia'),
        _tr('Pluie douce', 'Lapli dous', 'Gentle rain', 'Lluvia suave'),
        const [Color(0xFF3B82F6), Color(0xFF1E3A8A)]
      ),
      (
        'nuit_etoilee',
        _tr('✨ Étoiles', '✨ Zetwal', '✨ Stars', '✨ Estrellas'),
        _tr('Nuit étoilée', 'Nwit zetwal', 'Starry night', 'Noche estrellada'),
        const [Color(0xFF312E81), Color(0xFF0F172A)]
      ),
      (
        'fete',
        _tr('🎉 Confettis', '🎉 Konfeti', '🎉 Confetti', '🎉 Confeti'),
        _tr('Fête', 'Fèt', 'Party', 'Fiesta'),
        const [Color(0xFFDB2777), Color(0xFFF59E0B)]
      ),
      (
        'golden_hour',
        _tr('🌅 Heure dorée', '🌅 Lè lò', '🌅 Golden Hour', '🌅 Hora dorada'),
        _tr('Lumière dorée', 'Limyè lò', 'Golden light', 'Luz dorada'),
        const [Color(0xFFF59E0B), Color(0xFFDB2777)]
      ),
      (
        'rose',
        _tr('🌸 Rose', '🌸 Woz', '🌸 Pink', '🌸 Rosa'),
        _tr('Pétales roses', 'Petèl woz', 'Pink petals', 'Pétalos rosas'),
        const [Color(0xFFF9A8D4), Color(0xFFDB2777)]
      ),
      (
        'neige',
        _tr('❄️ Neige', '❄️ Nèj', '❄️ Snow', '❄️ Nieve'),
        _tr('Neige douce', 'Nèj dous', 'Gentle snow', 'Nieve suave'),
        const [Color(0xFFBAE6FD), Color(0xFF60A5FA)]
      ),
      (
        'ocean',
        _tr('🌊 Océan', '🌊 Oseyan', '🌊 Ocean', '🌊 Océano'),
        _tr('Vagues', 'Vag', 'Waves', 'Olas'),
        const [Color(0xFF06B6D4), Color(0xFF1D4ED8)]
      ),
      (
        'foret',
        _tr('🌿 Forêt', '🌿 Forè', '🌿 Forest', '🌿 Bosque'),
        _tr('Feuilles', 'Fèy', 'Leaves', 'Hojas'),
        const [Color(0xFF34D399), Color(0xFF065F46)]
      ),
      (
        null,
        _tr('🚫 Retirer', '🚫 Retire', '🚫 Remove', '🚫 Quitar'),
        _tr('Retirer l’ambiance', 'Retire anbyans lan', 'Remove the ambiance',
            'Quitar el ambiente'),
        const [Color(0xFF9CA3AF), Color(0xFF4B5563)]
      ),
    ];
    return SafeArea(
      top: false,
      child: StreamBuilder<Map<String, dynamic>?>(
        stream: KenFeatures.instance.ambianceStream(widget.conversationId),
        builder: (context, snap) {
          final activeId = snap.data?['ambiance_id']?.toString();
          final expires =
              DateTime.tryParse(snap.data?['expires_at']?.toString() ?? '');
          return SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _handle(dark),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: _sheetTitle(
                          '🌦️ ${kenAmbianceName()}',
                          dark,
                          activeId == null || expires == null
                              ? _tr('Partagée avec l’autre pendant 24h',
                                  'Pataje ak lòt la pandan 24h',
                                  'Shared with the other person for 24h',
                                  'Compartido con la otra persona durante 24h')
                              : '${_tr('Active', 'Aktif', 'Active', 'Activa')} • '
                                  '${_tr('reste', 'rete', 'left', 'quedan')} '
                                  '${kenAmbianceRemaining(expires, DateTime.now())}'))),
              for (var i = 0; i < options.length; i++)
                _cascade(
                    i,
                    ListTile(
                      leading: Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              gradient: LinearGradient(colors: options[i].$4)),
                          child: Center(
                              child: Text(options[i].$2.split(' ').first,
                                  style: const TextStyle(fontSize: 20)))),
                      title: Row(children: [
                        Flexible(
                          child: Text(options[i].$2,
                              style: TextStyle(
                                  color: _fg(dark),
                                  fontWeight: FontWeight.w700)),
                        ),
                        if (options[i].$1 != null &&
                            options[i].$1 == activeId) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF22C55E),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                                _tr('Actif', 'Aktif', 'Active', 'Activa'),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800)),
                          ),
                        ],
                      ]),
                      subtitle: Text(
                          options[i].$1 != null && options[i].$1 == activeId
                              ? '${options[i].$3} • '
                                  '${expires == null ? '' : kenAmbianceRemaining(expires, DateTime.now())}'
                              : options[i].$3,
                          style: TextStyle(color: _sub(dark))),
                      trailing:
                          options[i].$1 != null && options[i].$1 == activeId
                              ? const Icon(Icons.check_circle_rounded,
                                  color: Color(0xFF22C55E))
                              : null,
                      onTap: () async {
                        try {
                          await KenFeatures.instance.setAmbiance(
                              widget.conversationId, options[i].$1);
                          if (mounted) setState(() {});
                        } catch (e) {
                          if (context.mounted) {
                            _snack(context, kenFeatureError(e));
                          }
                        }
                      },
                    )),
              if (activeId != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFEF4444),
                        side: const BorderSide(color: Color(0xFFEF4444)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        padding: const EdgeInsets.symmetric(vertical: 14)),
                    icon: const Icon(Icons.power_settings_new_rounded),
                    label: Text(_tr(
                        'Désactiver', 'Dezaktive', 'Disable', 'Desactivar')),
                    onPressed: () async {
                      try {
                        await KenFeatures.instance
                            .setAmbiance(widget.conversationId, null);
                        if (mounted) setState(() {});
                      } catch (e) {
                        if (context.mounted) {
                          _snack(context, kenFeatureError(e));
                        }
                      }
                    },
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: _primary(_tr('Fermer', 'Fèmen', 'Close', 'Cerrar'),
                    () => Navigator.pop(context)),
              ),
            ]),
          );
        },
      ),
    );
  }
}

/// Ti bannèt diskrè anlè chat la lè anbyans aktif (A+B):
/// 🌧️ Pluie · 23h40 + × pou koupe l.
class KenAmbianceBanner extends StatelessWidget {
  const KenAmbianceBanner(
      {super.key, required this.conversationId, required this.dark});
  final String conversationId;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: KenFeatures.instance.ambianceStream(conversationId),
      builder: (context, snap) {
        final id = snap.data?['ambiance_id']?.toString();
        final exp =
            DateTime.tryParse(snap.data?['expires_at']?.toString() ?? '');
        if (id == null || exp == null) return const SizedBox.shrink();
        final label = switch (id) {
          'pluie' => _tr('🌧️ Pluie', '🌧️ Lapli', '🌧️ Rain', '🌧️ Lluvia'),
          'nuit_etoilee' =>
            _tr('✨ Étoiles', '✨ Zetwal', '✨ Stars', '✨ Estrellas'),
          'fete' =>
            _tr('🎉 Confettis', '🎉 Konfeti', '🎉 Confetti', '🎉 Confeti'),
          'golden_hour' => _tr('🌅 Heure dorée', '🌅 Lè lò',
              '🌅 Golden Hour', '🌅 Hora dorada'),
          'rose' => _tr('🌸 Rose', '🌸 Woz', '🌸 Pink', '🌸 Rosa'),
          'neige' => _tr('❄️ Neige', '❄️ Nèj', '❄️ Snow', '❄️ Nieve'),
          'ocean' => _tr('🌊 Océan', '🌊 Oseyan', '🌊 Ocean', '🌊 Océano'),
          'foret' => _tr('🌿 Forêt', '🌿 Forè', '🌿 Forest', '🌿 Bosque'),
          _ => kenAmbianceName(),
        };
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
          decoration: BoxDecoration(
            color: const Color(0xFF3B82F6).withValues(alpha: dark ? .18 : .12),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: const Color(0xFF3B82F6).withValues(alpha: .4)),
          ),
          child: Row(children: [
            Expanded(
              child: Text(
                '$label · ${kenAmbianceRemaining(exp, DateTime.now())}',
                style: TextStyle(
                    color: _fg(dark),
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 19),
              color: _fg(dark),
              tooltip: _tr('Désactiver', 'Dezaktive', 'Disable', 'Desactivar'),
              onPressed: () async {
                try {
                  await KenFeatures.instance.setAmbiance(conversationId, null);
                } catch (e) {
                  if (context.mounted) _snack(context, kenFeatureError(e));
                }
              },
            ),
          ]),
        );
      },
    );
  }
}

/// Overlay anbyans 24h ANDAN diskisyon an (IgnorePointer, patikil
/// CustomPainter, disparèt egzakteman lè 24h yo fini oswa lè yo
/// koupe l — realtime A+B).
class KenAmbianceOverlay extends StatefulWidget {
  const KenAmbianceOverlay({super.key, required this.conversationId});
  final String conversationId;
  @override
  State<KenAmbianceOverlay> createState() => _KenAmbianceOverlayState();
}

class _KenAmbianceOverlayState extends State<KenAmbianceOverlay> {
  StreamSubscription<Map<String, dynamic>?>? _sub;
  Timer? _expiry;
  Map<String, dynamic>? _row;

  void _listen() {
    _sub?.cancel();
    _sub = KenFeatures.instance.ambianceStream(widget.conversationId).listen(
        (row) {
      if (!mounted) return;
      _expiry?.cancel();
      setState(() => _row = row);
      final exp = DateTime.tryParse(row?['expires_at']?.toString() ?? '');
      if (exp != null) {
        final left = exp.difference(DateTime.now().toUtc());
        if (!left.isNegative) {
          _expiry = Timer(left, () {
            if (mounted) setState(() => _row = null);
          });
        }
      }
    }, onError: (_) {});
  }

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(KenAmbianceOverlay old) {
    super.didUpdateWidget(old);
    if (old.conversationId != widget.conversationId) {
      _row = null;
      _listen();
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _expiry?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = _row?['ambiance_id']?.toString();
    if (id == null) return const SizedBox.shrink();
    return IgnorePointer(child: KenAmbianceParticles(ambianceId: id));
  }
}

/// Patikil anbyans yo: 26 patikil, CustomPainter, lejè arm32,
/// disableAnimations = imaj fiks.
class KenAmbianceParticles extends StatefulWidget {
  const KenAmbianceParticles({super.key, required this.ambianceId});
  final String ambianceId;
  @override
  State<KenAmbianceParticles> createState() => _KenAmbianceParticlesState();
}

class _KenAmbianceParticlesState extends State<KenAmbianceParticles>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  Duration get _duration => switch (widget.ambianceId) {
        'pluie' => const Duration(milliseconds: 2400),
        'fete' => const Duration(milliseconds: 4200),
        'neige' || 'rose' || 'foret' => const Duration(milliseconds: 7000),
        _ => const Duration(milliseconds: 6000),
      };

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: _duration);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (kenAnimationsDisabled(context)) {
      _ctrl.stop();
    } else if (!_ctrl.isAnimating) {
      _ctrl.repeat();
    }
  }

  @override
  void didUpdateWidget(KenAmbianceParticles old) {
    super.didUpdateWidget(old);
    if (old.ambianceId != widget.ambianceId) {
      _ctrl.duration = _duration;
      if (!kenAnimationsDisabled(context)) _ctrl.repeat();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final disabled = kenAnimationsDisabled(context);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) => CustomPaint(
          size: Size.infinite,
          painter: _KenAmbiancePainter(
            ambianceId: widget.ambianceId,
            t: disabled ? 0.35 : _ctrl.value,
          ),
        ),
      ),
    );
  }
}

class _KenAmbiancePainter extends CustomPainter {
  _KenAmbiancePainter({required this.ambianceId, required this.t});
  final String ambianceId;
  final double t;

  // Patikil detèminist (menm desen A ak B, pa gen Random chak frame).
  static final _seeds = () {
    final r = math.Random(509);
    return [
      for (var i = 0; i < 28; i++)
        (r.nextDouble(), r.nextDouble(), 0.5 + r.nextDouble())
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    const confetti = [
      Color(0xFFDB2777),
      Color(0xFFF59E0B),
      Color(0xFF2563EB),
      Color(0xFF22C55E),
      Color(0xFF8B7CF0),
    ];
    for (var i = 0; i < _seeds.length; i++) {
      final (sx, sy, sp) = _seeds[i];
      final fall = (sy + t * sp) % 1.0;
      final sway = math.sin((t * 2 + sx) * math.pi * 2) * 14;
      switch (ambianceId) {
        case 'pluie':
          final x = sx * size.width;
          final y = fall * (size.height + 30) - 15;
          canvas.drawLine(
              Offset(x, y),
              Offset(x - 3, y + 14),
              Paint()
                ..color = const Color(0xFF3B82F6).withValues(alpha: .8)
                ..strokeWidth = 2.0
                ..strokeCap = StrokeCap.round);
        case 'neige':
          canvas.drawCircle(Offset(sx * size.width + sway, fall * size.height),
              2.2 * sp, Paint()..color = Colors.white.withValues(alpha: .8));
        case 'fete':
          canvas.save();
          canvas.translate(sx * size.width + sway, fall * size.height);
          canvas.rotate((t * 4 + sx) * math.pi);
          canvas.drawRect(
              Rect.fromCenter(center: Offset.zero, width: 7, height: 4),
              Paint()
                ..color = confetti[i % confetti.length].withValues(alpha: .85));
          canvas.restore();
        case 'rose':
          canvas.save();
          canvas.translate(sx * size.width + sway, fall * size.height);
          canvas.rotate(math.sin((t + sx) * math.pi * 2) * .8);
          canvas.drawOval(
              Rect.fromCenter(center: Offset.zero, width: 10, height: 6),
              Paint()..color = const Color(0xFFEC4899).withValues(alpha: .85));
          canvas.restore();
        case 'foret':
          canvas.save();
          canvas.translate(sx * size.width + sway, fall * size.height);
          canvas.rotate(math.sin((t + sx) * math.pi * 2) * .9);
          canvas.drawOval(
              Rect.fromCenter(center: Offset.zero, width: 11, height: 5),
              Paint()..color = const Color(0xFF34D399).withValues(alpha: .65));
          canvas.restore();
        case 'ocean':
          final rise = 1 - fall;
          canvas.drawCircle(
              Offset(sx * size.width + sway * .5, rise * size.height),
              2.6 * sp,
              Paint()
                ..color = const Color(0xFF06B6D4).withValues(alpha: .75)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2);
        case 'golden_hour':
          final tw = .35 +
              .65 * (0.5 + 0.5 * math.sin((t * 3 + sx * 7) * math.pi * 2));
          canvas.drawCircle(
              Offset(sx * size.width + sway * .4, fall * size.height),
              3 * sp,
              Paint()
                ..color = const Color(0xFFF5B841).withValues(alpha: .85 * tw));
        default: // nuit_etoilee
          final tw =
              .3 + .7 * (0.5 + 0.5 * math.sin((t * 2 + sx * 9) * math.pi * 2));
          final c = Offset(sx * size.width, sy * size.height);
          final paint = Paint()
            ..color = const Color(0xFFFDE68A).withValues(alpha: .85 * tw)
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round;
          final r = 3.2 * sp;
          canvas.drawLine(c - Offset(r, 0), c + Offset(r, 0), paint);
          canvas.drawLine(c - Offset(0, r), c + Offset(0, r), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_KenAmbiancePainter old) =>
      old.t != t || old.ambianceId != ambianceId;
}

/// Pin sou foto: long-press foto → « Pin » → tape kote a → bwat
/// nòt ANVAN anrejistre; tap yon pin → kat otè + nòt + efase
/// pwòp pin ou; erè Supabase = mesaj klè, pa silans.
Future<void> showKenPhotoPins(BuildContext context,
    {required ChatMessage message,
    required bool dark,
    String? myId,
    String otherName = ''}) async {
  final uid = myId ?? KenFeatures.instance.currentUserId;
  await _sheet<void>(
      context,
      dark,
      (sheetCtx) => SafeArea(
          top: false,
          child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _handle(dark),
                _sheetTitle(
                    _tr('📍 Pin sur Photo', '📍 Pin sou Foto', '📍 Photo Pin',
                        '📍 Pin en la foto'),
                    dark,
                    _tr('Touche la photo pour poser un pin, touche un pin pour le lire',
                        'Tape foto a pou mete pin, tape yon pin pou li l',
                        'Tap the photo to drop a pin, tap a pin to read it',
                        'Toca la foto para poner un pin, toca un pin para leerlo')),
                StreamBuilder<List<Map<String, dynamic>>>(
                    stream: KenFeatures.instance.pinsStream(message.id),
                    builder: (context, snap) {
                      if (snap.hasError) {
                        return Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(kenFeatureError(snap.error!),
                              style: TextStyle(color: _sub(dark))),
                        );
                      }
                      final pins = snap.data ?? const [];
                      return Column(mainAxisSize: MainAxisSize.min, children: [
                        LayoutBuilder(builder: (context, cons) {
                          final w = cons.maxWidth;
                          const h = 320.0;
                          return GestureDetector(
                              onTapDown: (details) async {
                                final dx = details.localPosition.dx / w;
                                final dy = details.localPosition.dy / h;
                                final note = await _askText(
                                    sheetCtx,
                                    '📍 Pin',
                                    _tr('Ton commentaire…', 'Kòmantè w la…',
                                        'Your comment…', 'Tu comentario…'),
                                    maxLines: 2,
                                    dark: dark);
                                if (note == null) return;
                                try {
                                  await KenFeatures.instance.addPin(
                                      message.conversationId,
                                      message.id,
                                      dx,
                                      dy,
                                      note);
                                } catch (e) {
                                  if (sheetCtx.mounted) {
                                    _snack(sheetCtx, kenFeatureError(e));
                                  }
                                }
                              },
                              child: SizedBox(
                                  width: w,
                                  height: h,
                                  child: Stack(children: [
                                    Positioned.fill(
                                        child: ClipRRect(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: message.mediaUrl == null
                                                ? const ColoredBox(
                                                    color: Colors.black12)
                                                : CachedNetImage(
                                                    url: message.mediaUrl!,
                                                    fit: BoxFit.cover))),
                                    for (final p in pins)
                                      Positioned(
                                        left: (((p['x'] as num?)?.toDouble() ??
                                                        0) *
                                                    w -
                                                22)
                                            .clamp(0.0, w - 44),
                                        top: (((p['y'] as num?)?.toDouble() ??
                                                        0) *
                                                    h -
                                                22)
                                            .clamp(0.0, h - 44),
                                        child: PhotoPin(
                                          child: const Icon(Icons.place_rounded,
                                              color: Colors.white, size: 20),
                                          onToggled: (open) {
                                            if (open) {
                                              _showPinDetail(sheetCtx, dark, p,
                                                  mine: p['author_id']
                                                          ?.toString() ==
                                                      uid,
                                                  otherName: otherName);
                                            }
                                          },
                                        ),
                                      ),
                                  ])));
                        }),
                        if (pins.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Text(
                                _tr(
                                    'Aucun pin pour le moment — touche la photo pour poser le premier 📍',
                                    'Poko gen pin — tape foto a pou mete premye a 📍',
                                    'No pins yet — tap the photo to drop the first one 📍',
                                    'Aún no hay pins — toca la foto para poner el primero 📍'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _sub(dark))),
                          ),
                      ]);
                    }),
              ]))));
}

/// Kat yon pin: non otè a + nòt la + efase si se pwòp pin ou.
Future<void> _showPinDetail(
    BuildContext context, bool dark, Map<String, dynamic> pin,
    {required bool mine, required String otherName}) async {
  final note = pin['note']?.toString().trim() ?? '';
  final created = DateTime.tryParse(pin['created_at']?.toString() ?? '');
  await _sheet<void>(
      context,
      dark,
      (ctx) => SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
              child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _handle(dark),
                    Row(children: [
                      CircleAvatar(
                        backgroundColor:
                            const Color(0xFFEF4444).withValues(alpha: .16),
                        child: const Icon(Icons.place_rounded,
                            color: Color(0xFFEF4444)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                  mine
                                      ? _tr('Vous', 'Ou menm', 'You', 'Tú')
                                      : (otherName.isEmpty ? '—' : otherName),
                                  style: TextStyle(
                                      color: _fg(dark),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 16)),
                              if (created != null)
                                Text(
                                    '${created.day}/${created.month}/${created.year} • ${created.hour}h${created.minute.toString().padLeft(2, '0')}',
                                    style: TextStyle(
                                        color: _sub(dark), fontSize: 12.5)),
                            ]),
                      ),
                    ]),
                    const SizedBox(height: 14),
                    Text(
                        note.isEmpty
                            ? _tr('Sans note', 'San nòt', 'No note', 'Sin nota')
                            : note,
                        style: TextStyle(
                            color: _fg(dark), fontSize: 16, height: 1.45)),
                    if (mine) ...[
                      const SizedBox(height: 18),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFEF4444),
                            side: const BorderSide(color: Color(0xFFEF4444)),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                            padding: const EdgeInsets.symmetric(vertical: 14)),
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: Text(_tr(
                            'Supprimer mon pin',
                            'Efase pin mwen an',
                            'Delete my pin',
                            'Eliminar mi pin')),
                        onPressed: () async {
                          try {
                            await KenFeatures.instance
                                .deletePin(pin['id'].toString());
                            if (ctx.mounted) Navigator.pop(ctx);
                          } catch (e) {
                            if (ctx.mounted) _snack(ctx, kenFeatureError(e));
                          }
                        },
                      ),
                    ],
                  ]),
            ),
          ));
}

// ---------- Profil: carrousel, bio, aura, badges ----------
const kenAuraColors = <String, List<Color>>{
  'gold': [Color(0xFFF5B841), Color(0xFFF59E0B)],
  'rose': [Color(0xFFF472B6), Color(0xFFDB2777)],
  'violet': [Color(0xFF8B7CF0), Color(0xFF7C3AED)],
  'bleu': [Color(0xFF60A5FA), Color(0xFF2563EB)],
  'emeraude': [Color(0xFF34D399), Color(0xFF059669)],
  'corail': [Color(0xFFFB7185), Color(0xFFF97316)],
  'arc_en_ciel': [Color(0xFFF5B841), Color(0xFF34D399)],
};
String kenAuraLabel(String? id) => switch (id) {
      'gold' => _tr('Or', 'Lò', 'Gold', 'Oro'),
      'rose' => _tr('Rose', 'Woz', 'Pink', 'Rosa'),
      'violet' => _tr('Violet', 'Vyolè', 'Purple', 'Violeta'),
      'bleu' => _tr('Bleu', 'Ble', 'Blue', 'Azul'),
      'emeraude' => _tr('Émeraude', 'Emwòd', 'Emerald', 'Esmeralda'),
      'corail' => _tr('Corail', 'Koray', 'Coral', 'Coral'),
      'arc_en_ciel' => _tr('Arc-en-ciel', 'Lakansyèl', 'Rainbow', 'Arcoíris'),
      _ => _tr('Aucune', 'Okenn', 'None', 'Ninguno'),
    };

/// Non fonksyon Travay C yo nan lang aktif la (zero melanj):
/// fransè = 100% fransè, kreyòl = 100% kreyòl.
String kenScratchName() => _tr('Gratter pour voir', 'Gratter pou wè',
    'Scratch to reveal', 'Raspa para ver');
String kenLetterName() => _tr('Lettre qui Respire', 'Lèt ki Respire',
    'Breathing Letter', 'Carta que Respira');
String kenPromiseName() => _tr('Carte Promesse', 'Kat Pwomès',
    'Promise Card', 'Tarjeta Promesa');
String kenChecklistName() => _tr('Liste à Cocher Live', 'Lis a Koche Live',
    'Live Checklist', 'Lista en Vivo');
String kenAmbianceName() =>
    _tr('Ambiance 24h', 'Anbyans 24h', '24h Ambiance', 'Ambiente 24h');
String kenTimelineName() => _tr('Chronologie', 'Kwonoloji', 'Timeline',
    'Cronología');
String kenGoldenName() =>
    _tr('Moments Or', 'Moman Lò', 'Golden Moments', 'Momentos de Oro');

/// Badj fèmen klikab: mennen itilizatè a sou Akèy/Discussions.
final kenGoHomeNotifier = ValueNotifier<int>(0);

/// Bag Aura lumineux 2.5-3px ki respire dousman toutotou yon sèk.
class KenAuraRing extends StatefulWidget {
  const KenAuraRing(
      {super.key, required this.colors, required this.child, this.width = 2.8});
  final List<Color>? colors;
  final Widget child;
  final double width;
  @override
  State<KenAuraRing> createState() => _KenAuraRingState();
}

class _KenAuraRingState extends State<KenAuraRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2800));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.colors == null || kenAnimationsDisabled(context)) {
      _c.stop();
      _c.value = .5;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    if (colors == null) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        final v = Curves.easeInOut.transform(_c.value);
        return Container(
          padding: EdgeInsets.all(widget.width),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
                colors: colors,
                begin: Alignment.topLeft,
                end: Alignment.bottomRight),
            boxShadow: [
              BoxShadow(
                  color: colors.first.withValues(alpha: .28 + .30 * v),
                  blurRadius: 10 + 8 * v,
                  spreadRadius: .5),
            ],
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// Ti pil kontè foto a (1/3, 2/3...): sou kat la ak plen ekran.
Widget _kenPhotoCounter(int page, int total) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text('${page + 1}/$total',
          style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800)),
    );

/// Plen ekran foto yo: PageView slide (pa yon sèl foto fiks),
/// kontè a swiv paj aktif la, Hero apati kat la.
class _KenPhotoFullScreen extends StatefulWidget {
  const _KenPhotoFullScreen(
      {required this.urls, required this.initial, required this.name});
  final List<String> urls;
  final int initial;
  final String name;
  @override
  State<_KenPhotoFullScreen> createState() => _KenPhotoFullScreenState();
}

class _KenPhotoFullScreenState extends State<_KenPhotoFullScreen> {
  late final PageController _ctrl =
      PageController(initialPage: widget.initial);
  late int _page = widget.initial;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.name),
        actions: [
          if (urls.length > 1)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: _kenPhotoCounter(_page, urls.length),
              ),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _ctrl,
        itemCount: urls.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => Center(
          child: Hero(
            tag: 'ken-photo-${urls[i]}',
            child: CachedNetImage(
              url: urls[i],
              fit: BoxFit.contain,
              permanent: true,
            ),
          ),
        ),
      ),
    );
  }
}

/// Carousel foto 1-3 ANNDAN sèk won an (110px): slide, kontè
/// 1/3 sou kat la + pwen fen 5px (aktif 14px pill koulè Aura),
/// tape = plen ekran PageView slide, kontè a swiv. Yon sèl
/// foto triptych = avatar won senp (pa PageView, pa kontè).
/// Placeholder opak: pa janm bwat koulè vid pandan chajman/echèk.
class KenRoundPhotoCarousel extends StatefulWidget {
  const KenRoundPhotoCarousel(
      {super.key,
      required this.urls,
      required this.dark,
      required this.name,
      this.auraColors,
      this.size = 110});
  final List<String> urls;
  final bool dark;
  final String name;
  final List<Color>? auraColors;
  final double size;
  @override
  State<KenRoundPhotoCarousel> createState() => _KenRoundPhotoCarouselState();
}

class _KenRoundPhotoCarouselState extends State<KenRoundPhotoCarousel> {
  final _ctrl = PageController();
  int _page = 0;
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Widget _placeholder() => Container(
        width: widget.size,
        height: widget.size,
        color: widget.dark ? const Color(0xFF2A343E) : const Color(0xFFDFE5E9),
        alignment: Alignment.center,
        child: Icon(Icons.person_rounded,
            size: widget.size * .48,
            color: widget.dark
                ? const Color(0xFF9AA8B5)
                : const Color(0xFF8A9BA5)),
      );

  void _openFullScreen(List<String> urls, int initial) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => _KenPhotoFullScreen(
            urls: urls, initial: initial, name: widget.name)));
  }

  Widget _photo(List<String> urls, int i) => GestureDetector(
        onTap: () => _openFullScreen(urls, i),
        child: Hero(
            tag: 'ken-photo-${urls[i]}',
            child: CachedNetImage(
                url: urls[i],
                fit: BoxFit.cover,
                width: widget.size,
                height: widget.size,
                permanent: true,
                placeholder: _placeholder(),
                errorWidget: _placeholder())),
      );

  @override
  Widget build(BuildContext context) {
    final urls =
        widget.urls.where((u) => u.isNotEmpty).toSet().take(3).toList();
    if (urls.isEmpty) return _placeholder();
    final dot = widget.auraColors?.first ?? _blue;
    final page = _page.clamp(0, urls.length - 1);
    return Column(mainAxisSize: MainAxisSize.min, children: [
      KenAuraRing(
        colors: widget.auraColors,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(children: [
            ClipOval(
              // 1 foto triptych sèvi kòm avatar: imaj won senp,
              // tape louvri plen ekran, okenn slide/kontè/pwen.
              child: urls.length == 1
                  ? _photo(urls, 0)
                  : PageView.builder(
                      controller: _ctrl,
                      itemCount: urls.length,
                      onPageChanged: (i) => setState(() => _page = i),
                      itemBuilder: (context, i) => _photo(urls, i),
                    ),
            ),
            if (urls.length > 1)
              Positioned(
                left: 0,
                right: 0,
                bottom: 7,
                child: Center(child: _kenPhotoCounter(page, urls.length)),
              ),
          ]),
        ),
      ),
      if (urls.length > 1)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < urls.length; i++)
                AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    width: i == page ? 14 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: i == page
                            ? dot
                            : _sub(widget.dark).withValues(alpha: .4))),
            ])),
    ]);
  }
}

class KenBioText extends StatelessWidget {
  const KenBioText({super.key, required this.bio, required this.dark});
  final String bio;
  final bool dark;
  @override
  Widget build(BuildContext context) {
    if (bio.trim().isEmpty) return const SizedBox.shrink();
    return BioFadeSlide(
        child: Text(bio,
            textAlign: TextAlign.center,
            style: TextStyle(color: _fg(dark), fontSize: 15.5, height: 1.35)));
  }
}

class KenPhotoCarousel extends StatefulWidget {
  const KenPhotoCarousel(
      {super.key, required this.urls, required this.dark, this.name = ''});
  final List<String> urls;
  final bool dark;
  final String name;
  @override
  State<KenPhotoCarousel> createState() => _KenPhotoCarouselState();
}

class _KenPhotoCarouselState extends State<KenPhotoCarousel> {
  final _ctrl = PageController();
  int _page = 0;
  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urls =
        widget.urls.where((u) => u.isNotEmpty).toSet().take(3).toList();
    if (urls.isEmpty) return const SizedBox.shrink();
    final page = _page.clamp(0, urls.length - 1);
    return Column(children: [
      SizedBox(
          height: 210,
          child: Stack(children: [
            PageView.builder(
              controller: _ctrl,
              itemCount: urls.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: GestureDetector(
                      onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => _KenPhotoFullScreen(
                                  urls: urls,
                                  initial: i,
                                  name: widget.name))),
                      child: Hero(
                          tag: 'ken-photo-${urls[i]}',
                          child: ClipRRect(
                              borderRadius: BorderRadius.circular(20),
                              child: CachedNetImage(
                                  url: urls[i],
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: 210))))),
            ),
            if (urls.length > 1)
              Positioned(
                right: 12,
                bottom: 10,
                child: _kenPhotoCounter(page, urls.length),
              ),
          ])),
      if (urls.length > 1)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < urls.length; i++)
                AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == page ? 18 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(99),
                        color: i == page
                            ? _blue
                            : _sub(widget.dark).withValues(alpha: .4))),
            ])),
    ]);
  }
}

/// Seksyon « ✨ Mon univers » compacte (max 4 liy) + jesyon nan fèy.
/// Fèy Badges piblik (Profil A): menm fèy ak ansyen Mon univers.
Future<void> showKenBadgesSheet(
  BuildContext context, {
  required bool dark,
  required Map<String, dynamic>? profile,
}) =>
    KenUniverseSection(dark: dark, profile: profile)._badgesSheet(context);

class KenUniverseSection extends StatelessWidget {
  const KenUniverseSection(
      {super.key, required this.dark, required this.profile});
  final bool dark;
  final Map<String, dynamic>? profile;

  @override
  Widget build(BuildContext context) {
    final bio = profile?['bio']?.toString() ?? '';
    final triptych = ((profile?['triptych_urls'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    final bDay = (profile?['birthday_day'] as num?)?.toInt();
    final bMonth = (profile?['birthday_month'] as num?)?.toInt();
    final soon = _birthdaySoon(bDay, bMonth);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
          padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          child: Text(
              _tr('✨ Mon univers', '✨ Inivè mwen', '✨ My universe',
                  '✨ Mi universo'),
              style: TextStyle(
                  fontFamily: 'serif',
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: _fg(dark)))),
      if (triptych.isNotEmpty) ...[
        KenPhotoCarousel(urls: triptych, dark: dark),
        const SizedBox(height: 12),
      ],
      Container(
          decoration: BoxDecoration(
              color: dark ? const Color(0xFF17171B) : Colors.white,
              borderRadius: BorderRadius.circular(24)),
          child: Material(
              type: MaterialType.transparency,
              child: Column(children: [
                if (bio.isNotEmpty)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                      child: KenBioText(bio: bio, dark: dark)),
                ListTile(
                    leading: CircleAvatar(
                        backgroundColor: _blue.withValues(alpha: .16),
                        child: const Icon(Icons.auto_awesome_rounded,
                            color: _blue)),
                    title: Text(
                        _tr('Gérer mon univers', 'Jere inivè m',
                            'Manage my universe', 'Gestionar mi universo'),
                        style: TextStyle(
                            color: _fg(dark), fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        _tr(
                            'Bio • Aura • Photos • Anniversaire',
                            'Bio • Aura • Foto • Anivèsè',
                            'Bio • Aura • Photos • Birthday',
                            'Biografía • Aura • Fotos • Cumpleaños'),
                        style: TextStyle(color: _sub(dark))),
                    trailing: Icon(Icons.chevron_right, color: _sub(dark)),
                    onTap: () => _manageUniverse(context)),
                ListTile(
                    leading: CircleAvatar(
                        backgroundColor:
                            const Color(0xFFF59E0B).withValues(alpha: .16),
                        child: const Icon(Icons.emoji_events_rounded,
                            color: Color(0xFFF59E0B))),
                    title: Text(
                        _tr('Badges', 'Badj', 'Badges', 'Insignias'),
                        style: TextStyle(
                            color: _fg(dark), fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        _tr('Ta collection', 'Koleksyon w', 'Your collection',
                            'Tu colección'),
                        style: TextStyle(color: _sub(dark))),
                    trailing: Icon(Icons.chevron_right, color: _sub(dark)),
                    onTap: () => _badgesSheet(context)),
                if (soon)
                  ListTile(
                      leading: const BirthdaySparkle(
                          child: Text('🎂', style: TextStyle(fontSize: 22))),
                      title: Text(
                          _tr('Anniversaire bientôt !', 'Anivèsè prèt !',
                              'Birthday coming soon!',
                              '¡Cumpleaños pronto!'),
                          style: TextStyle(
                              color: _fg(dark), fontWeight: FontWeight.w700)),
                      subtitle: Text('$bDay/$bMonth',
                          style: TextStyle(color: _sub(dark)))),
              ]))),
    ]);
  }

  bool _birthdaySoon(int? d, int? m) {
    if (d == null || m == null) return false;
    final now = DateTime.now();
    var next = DateTime(now.year, m, d);
    if (next.isBefore(DateTime(now.year, now.month, now.day))) {
      next = DateTime(now.year + 1, m, d);
    }
    return next.difference(DateTime(now.year, now.month, now.day)).inDays <= 3;
  }

  Future<void> _manageUniverse(BuildContext context) async {
    final bio = profile?['bio']?.toString() ?? '';
    final aura = profile?['aura_id']?.toString();
    final triptych = ((profile?['triptych_urls'] as List?) ?? const [])
        .map((e) => e.toString())
        .toList();
    await _sheet<void>(
        context,
        dark,
        (ctx) => SafeArea(
            top: false,
            child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
              _handle(dark),
              Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Align(
                      alignment: Alignment.centerLeft,
                      child: _sheetTitle(
                          _tr('✨ Mon univers', '✨ Inivè mwen',
                              '✨ My universe', '✨ Mi universo'),
                          dark))),
              _tile(
                  dark,
                  0,
                  Icons.edit_note_rounded,
                  _blue,
                  _tr('Bio', 'Bio', 'Bio', 'Biografía'),
                  bio.isEmpty
                      ? _tr('Ajouter une bio', 'Ajoute yon bio', 'Add a bio',
                          'Añadir una biografía')
                      : bio,
                  () async {
                final ctrl = TextEditingController(text: bio);
                final ok = await _sheet<bool>(
                    ctx,
                    dark,
                    (c2) => SafeArea(
                        top: false,
                        child: Padding(
                            padding: EdgeInsets.fromLTRB(20, 0, 20,
                                MediaQuery.viewInsetsOf(c2).bottom + 20),
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _handle(dark),
                                  _sheetTitle(
                                      _tr('Bio', 'Bio', 'Bio', 'Biografía'),
                                      dark,
                                      _tr(
                                          '160 caractères max',
                                          '160 karaktè maksimòm',
                                          '160 characters max',
                                          '160 caracteres máx.')),
                                  _field(
                                      ctrl,
                                      _tr('Dis quelque chose de toi…',
                                          'Di yon bagay sou ou…',
                                          'Say something about yourself…',
                                          'Di algo sobre ti…'),
                                      dark,
                                      maxLines: 3,
                                      maxLength: 160,
                                      autofocus: true),
                                  _primary(
                                      _tr('Enregistrer', 'Anrejistre', 'Save',
                                          'Guardar'),
                                      () => Navigator.pop(c2, true)),
                                ]))));
                if (ok == true) {
                  await KenFeatures.instance.updateProfile({
                    'bio': ctrl.text.trim().isEmpty ? null : ctrl.text.trim()
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                }
              }),
              _tile(
                  dark,
                  1,
                  Icons.circle_outlined,
                  const Color(0xFFF5B841),
                  _tr('Anneau Aura', 'Bag Aura', 'Aura Ring', 'Anillo Aura'),
                  kenAuraLabel(aura), () async {
                final choice = await _sheet<String>(
                    ctx,
                    dark,
                    (c2) => SafeArea(
                        top: false,
                        child: SingleChildScrollView(
                            child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                              _handle(dark),
                              Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(20, 0, 20, 4),
                                  child: Align(
                                      alignment: Alignment.centerLeft,
                                      child: _sheetTitle(
                                  _tr('✨ Anneau Aura', '✨ Bag Aura',
                                      '✨ Aura Ring', '✨ Anillo Aura'),
                                  dark))),
                              ListTile(
                                  leading: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                              color: _fg(dark).withValues(alpha: .35))),
                                      child: (aura == null || aura == 'none')
                                          ? Icon(Icons.check, color: _fg(dark))
                                          : Icon(Icons.block, color: _fg(dark))),
                                  title: Text(
                                      _tr('Aucune', 'Okenn', 'None', 'Ninguna'),
                                      style: TextStyle(
                                          color: _fg(dark),
                                          fontWeight: FontWeight.w700)),
                                  onTap: () => Navigator.pop(c2, 'none')),
                              for (final e in kenAuraColors.entries)
                                ListTile(
                                    leading: Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(
                                                colors: e.value)),
                                        child: aura == e.key
                                            ? const Icon(Icons.check,
                                                color: Colors.white)
                                            : null),
                                    title: Text(kenAuraLabel(e.key),
                                        style: TextStyle(
                                            color: _fg(dark),
                                            fontWeight: FontWeight.w700)),
                                    onTap: () => Navigator.pop(c2, e.key)),
                              const SizedBox(height: 16),
                            ]))));
                if (choice != null) {
                  // 7 pwen #3: « Aucune » = null eksplisit (pa
                  // 'none'), epi konfimasyon klè ki koulè ki
                  // chwazi a + kote l parèt, pou opsyon an pa mò.
                  final auraId = choice == 'none' ? null : choice;
                  await KenFeatures.instance
                      .updateProfile({'aura_id': auraId});
                  if (ctx.mounted) {
                    _snack(
                        ctx,
                        auraId == null
                            ? _tr(
                                'Anneau Aura retiré.',
                                'Bag Aura a retire.',
                                'Aura Ring removed.',
                                'Anillo Aura eliminado.')
                            : '${_tr('Anneau Aura', 'Bag Aura', 'Aura Ring', 'Anillo Aura')} : ${kenAuraLabel(auraId)} — ${_tr('visible sur ton avatar (Discussions, Statut, Profil)', 'vizib sou avatar ou a (Diskisyon, Estati, Pwofil)', 'visible on your avatar (Chats, Status, Profile)', 'visible en tu avatar (Chats, Estado, Perfil)')}');
                    Navigator.pop(ctx);
                  }
                }
              }),
              _tile(
                  dark,
                  2,
                  Icons.photo_library_rounded,
                  const Color(0xFFDB2777),
                  _tr('Photos de profil', 'Foto pwofil', 'Profile photos',
                      'Fotos de perfil'),
                  '${triptych.length}/3', () async {
                if (triptych.length >= 3) {
                  // Retire dènye a pou ranplase
                  await KenFeatures.instance
                      .updateProfile({'triptych_urls': triptych.sublist(0, 2)});
                  if (ctx.mounted)
                    _snack(
                        ctx,
                        _tr(
                            'Photo retirée — ajoute-en une nouvelle',
                            'Foto retire — ajoute yon nouvo',
                            'Photo removed — add a new one',
                            'Foto eliminada — añade una nueva'));
                  return;
                }
                final picked = await ImagePicker().pickImage(
                    source: ImageSource.gallery,
                    maxWidth: 1000,
                    imageQuality: 85);
                if (picked == null) return;
                final bytes = await picked.readAsBytes();
                final ext = picked.path.split('.').last.toLowerCase() == 'png'
                    ? 'png'
                    : 'jpg';
                final uid = profile?['id']?.toString() ?? 'me';
                final ref = await R2MediaService.instance.uploadBytes(
                    kind: 'avatar',
                    key:
                        'avatar/$uid/triptych-${DateTime.now().millisecondsSinceEpoch}.$ext',
                    bytes: bytes,
                    contentType: R2MediaService.contentTypeForExtension(ext));
                await CachedImageCache.storeBytes(ref, bytes,
                    permanent: true);
                await KenFeatures.instance.updateProfile({
                  'triptych_urls': [...triptych, ref]
                });
                if (ctx.mounted) Navigator.pop(ctx);
              }),
              _tile(
                  dark,
                  3,
                  Icons.cake_rounded,
                  const Color(0xFFF472B6),
                  _tr('Anniversaire', 'Anivèsè', 'Birthday', 'Cumpleaños'),
                  profile?['birthday_day'] == null
                      ? _tr('Jour et mois de naissance', 'Jou ak mwa nesans',
                          'Day and month of birth', 'Día y mes de nacimiento')
                      : '${profile?['birthday_day']}/${profile?['birthday_month']}',
                  () async {
                final r = await _pickDayMonth(ctx, dark,
                    day: (profile?['birthday_day'] as num?)?.toInt(),
                    month: (profile?['birthday_month'] as num?)?.toInt(),
                    allowClear: true);
                if (r != null) {
                  await KenFeatures.instance.updateProfile(r.day == 0
                      ? {'birthday_day': null, 'birthday_month': null}
                      : {'birthday_day': r.day, 'birthday_month': r.month});
                  if (ctx.mounted) Navigator.pop(ctx);
                }
              }),
              const SizedBox(height: 16),
            ]))));
  }

  Future<void> _badgesSheet(BuildContext context) async {
    final uid = profile?['id']?.toString() ?? '';
    final catalog = <String, (String, String)>{
      'premier_moment': (
        _tr('✨ Premier moment', '✨ Premye moman', '✨ First moment',
            '✨ Primer momento'),
        _tr('Envoyer ton premier Moment', 'Voye premye Moment ou a',
            'Send your first Moment', 'Envía tu primer Moment')
      ),
      'lettre': (
        _tr('💌 Lettre', '💌 Lèt', '💌 Letter', '💌 Carta'),
        _tr('Envoyer une ${kenLetterName()}', 'Voye yon ${kenLetterName()}',
            'Send a ${kenLetterName()}', 'Enviar una ${kenLetterName()}')
      ),
      'promesse_tenue': (
        _tr('🤝 Promesse tenue', '🤝 Pwomès kenbe', '🤝 Promise kept',
            '🤝 Promesa cumplida'),
        _tr('Tenir une ${kenPromiseName()}', 'Kenbe yon ${kenPromiseName()}',
            'Keep a ${kenPromiseName()}', 'Cumplir una ${kenPromiseName()}')
      ),
      'streak_7': (
        _tr('🔥 7 jours', '🔥 7 jou', '🔥 7 days', '🔥 7 días'),
        _tr('7 jours de suite avec un ami', '7 jou youn apre lòt ak yon zanmi',
            '7 days in a row with a friend',
            '7 días seguidos con un amigo')
      ),
      'moment_or': (
        '⭐ ${kenGoldenName()}',
        _tr('Marquer un ${kenGoldenName()}', 'Make yon ${kenGoldenName()}', 'Mark a ${kenGoldenName()}',
            'Marcar un ${kenGoldenName()}')
      ),
    };
    await _sheet<void>(
        context,
        dark,
        (ctx) => SafeArea(
            top: false,
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _handle(dark),
                      _sheetTitle(
                          _tr('🏆 Badges', '🏆 Badj', '🏆 Badges',
                              '🏆 Insignias'),
                          dark),
                      StreamBuilder<List<Map<String, dynamic>>>(
                          stream: uid.isEmpty
                              ? null
                              : KenFeatures.instance.badgesStream(uid),
                          builder: (context, snap) {
                            final owned = (snap.data ?? const [])
                                .map((r) => r['badge_id'].toString())
                                .toSet();
                            final done =
                                catalog.keys.where(owned.contains).length;
                            final actions = <String, String>{
                              'premier_moment': _tr(
                                  'Choisis une discussion → + → ${kenScratchName()}',
                                  'Chwazi yon diskisyon → + → ${kenScratchName()}',
                                  'Pick a chat → + → ${kenScratchName()}',
                                  'Elige un chat → + → ${kenScratchName()}'),
                              'lettre': _tr(
                                  'Choisis une discussion → + → ${kenLetterName()}',
                                  'Chwazi yon diskisyon → + → ${kenLetterName()}',
                                  'Pick a chat → + → ${kenLetterName()}',
                                  'Elige un chat → + → ${kenLetterName()}'),
                              'promesse_tenue': _tr(
                                  'Choisis une discussion → + → ${kenPromiseName()}',
                                  'Chwazi yon diskisyon → + → ${kenPromiseName()}',
                                  'Pick a chat → + → ${kenPromiseName()}',
                                  'Elige un chat → + → ${kenPromiseName()}'),
                              'streak_7': _tr(
                                  'Écris à un ami 7 jours de suite',
                                  'Ekri yon zanmi 7 jou youn apre lòt',
                                  'Message a friend 7 days in a row',
                                  'Escribe a un amigo 7 días seguidos'),
                              'moment_or': _tr(
                                  'Appui long sur un message → ${kenGoldenName()}',
                                  'Peze lontan sou yon mesaj → ${kenGoldenName()}',
                                  'Long-press a message → ${kenGoldenName()}',
                                  'Mantén pulsado un mensaje → ${kenGoldenName()}'),
                            };
                            return Column(children: [
                              Row(children: [
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(99),
                                    child: LinearProgressIndicator(
                                      value: done / catalog.length,
                                      minHeight: 8,
                                      backgroundColor:
                                          _sub(dark).withValues(alpha: .25),
                                      color: const Color(0xFFF59E0B),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text('$done / ${catalog.length}',
                                    style: TextStyle(
                                        color: _fg(dark),
                                        fontWeight: FontWeight.w800)),
                              ]),
                              const SizedBox(height: 8),
                              if (done == catalog.length)
                                Container(
                                  width: double.infinity,
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(colors: [
                                      Color(0xFFF5B841),
                                      Color(0xFFF59E0B)
                                    ]),
                                    borderRadius: BorderRadius.circular(16),
                                    // Ekla dò Légende Ken an: limyè
                                    // dò toutotou bannèt la.
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFFF59E0B)
                                            .withValues(alpha: .55),
                                        blurRadius: 22,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                  child: Column(children: [
                                    Text(
                                      _tr(
                                          '⭐ Légende Ken — 5/5',
                                          '⭐ Lejand Ken — 5/5',
                                          '⭐ Ken Legend — 5/5',
                                          '⭐ Leyenda Ken — 5/5'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      // Tèks onèt: sa ki aplike
                                      // vre a se pil ⭐ 5/5 la sou
                                      // kat pwofil la, pa yon Aura
                                      // Prestige apa.
                                      _tr(
                                          'Collection complète ! Ton badge ⭐ 5/5 brille sur ta carte.',
                                          'Koleksyon konplè ! Badj ⭐ 5/5 ou a klere sou kat ou a.',
                                          'Complete collection! Your ⭐ 5/5 badge shines on your card.',
                                          '¡Colección completa! Tu insignia ⭐ 5/5 brilla en tu tarjeta.'),
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700),
                                    ),
                                  ]),
                                ),
                              for (final e in catalog.entries)
                                ListTile(
                                    onTap: owned.contains(e.key)
                                        ? null
                                        : () {
                                            // Aksyon dirèk: Akèy/Discussions
                                            // + endis klè pou fè badj la.
                                            Navigator.pop(ctx);
                                            kenGoHomeNotifier.value++;
                                            _snack(
                                                context,
                                                actions[e.key] ??
                                                    e.value.$2);
                                          },
                                    leading: CircleAvatar(
                                        backgroundColor: (owned.contains(e.key)
                                                ? const Color(0xFFF59E0B)
                                                : _sub(dark))
                                            .withValues(alpha: .18),
                                        child:
                                            Text(e.value.$1.split(' ').first)),
                                    title: Text(e.value.$1,
                                        style: TextStyle(
                                            color: _fg(dark),
                                            fontWeight: FontWeight.w700)),
                                    subtitle: Text(e.value.$2,
                                        style: TextStyle(color: _sub(dark))),
                                    trailing: owned.contains(e.key)
                                        ? const Icon(Icons.check_circle,
                                            color: Color(0xFF22C55E))
                                        : Icon(Icons.lock_outline,
                                            color: _sub(dark))),
                            ]);
                          }),
                    ]))));
  }
}
