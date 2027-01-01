import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Kach pèsistan Ken Messenger (yon fichye JSON pa kont, nan dosye
/// prive app la): konvèsasyon, mesaj ak mesaj an atant yo rete
/// disponib san net, menm apre fèmen/relouvri app la.
///
/// Se yon KOPI pou vitès/lekti san net sèlman: sèvè a rete sous
/// verite a. Chak senkronizasyon sèvè ranplase kach la nèt, konsa
/// yon mesaj siprime (pou mwen oswa pou tout moun) pa janm reparèt
/// apati kach la. Dekoneksyon efase fichye kont lan nèt.

/// Pwen 18: yon repons pasyèl/stale lè siyal fèb pa janm efase
/// chan idantite konnen yo (bio/aura/foto/anivèsè/intro...).
/// Chan ki gen valè nan nouvo repons lan ranplase; null/vid kenbe
/// ansyen an. Retire yon chan pase pa aksyon lokal la anvan.
Map<String, dynamic> kenMergeProfileKeepKnown(
    Map<String, dynamic>? known, Map<String, dynamic> incoming) {
  if (known == null) return Map<String, dynamic>.from(incoming);
  final merged = Map<String, dynamic>.from(incoming);
  bool empty(Object? v) =>
      v == null || (v is String && v.trim().isEmpty) || (v is List && v.isEmpty);
  for (final key in const [
    'photo_url','display_name','phone','bio','aura_id','triptych_urls',
    'birthday_day','birthday_month','intro_audio_url','intro_duration_ms',
    'privacy_hide_online','is_admin','role',
  ]) {
    if (empty(merged[key]) && !empty(known[key])) merged[key] = known[key];
  }
  return merged;
}

class OfflineCache {
  OfflineCache._();
  static final OfflineCache instance = OfflineCache._();

  /// Dosye a pou tès yo; null = dosye dokiman app la.
  Directory? overrideDirectory;

  Future<Directory> _directory() async =>
      overrideDirectory ?? await getApplicationDocumentsDirectory();

  /// Vag 2: kach la dekoupe an fichye pa shard (core / chat /
  /// status, epi `_ken` depi Vag 1 Offline: `ken_actions` file
  /// aksyon an + `ken_cache` done Travay C yo + `vibes`).
  /// Yon ti chanjman statut pa re-ekri tout mesaj yo ankò, epi
  /// yon aksyon (koche lis, pin...) ki dwe pèsiste TOUSWIT pa
  /// re-ekri tout shard chat la (30 diskisyon x 150 mesaj).
  /// Fichye core la kenbe ansyen non an: ansyen kach monolitik
  /// la li nòmalman (migrasyon), epi premye ekriti a separe l
  /// an shard yo otomatikman. Shard `_ken` absan (ansyen kach)
  /// li nòmalman: li kreye sou premye ekriti aksyon an.
  static const _chatKeys = {
    'summaries', 'messages', 'deleted_ids', 'deleted_everyone_ids',
    'pending', 'conv_by_other', 'wallpapers', 'locks', 'blocked',
    'banners',
  };
  static const _statusKeys = {
    'status_items', 'status_seen', 'status_profiles',
  };
  static const _kenKeys = {
    'ken_actions', 'ken_cache', 'vibes',
  };

  String _shardOf(String key) => _chatKeys.contains(key)
      ? '_chat'
      : _statusKeys.contains(key)
          ? '_status'
          : _kenKeys.contains(key)
              ? '_ken'
              : '';

  Future<File> _shardFile(String ownerId, String shard) async {
    final dir = await _directory();
    final safe = ownerId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return File('${dir.path}/ken_messenger_cache_$safe$shard.json');
  }

  Future<Map<String, dynamic>?> _readShard(
      String ownerId, String shard) async {
    try {
      final file = await _shardFile(ownerId, shard);
      if (!await file.exists()) return null;
      final raw = await file.readAsString();
      final decoded = await compute(_decodeJson, raw);
      if (decoded is! Map) return null;
      final data = Map<String, dynamic>.from(decoded);
      if (data['owner']?.toString() != ownerId) return null;
      return data;
    } catch (_) {
      return null;
    }
  }

  Future<void> _writeShard(String ownerId, String shard,
      Map<String, dynamic> data) async {
    final file = await _shardFile(ownerId, shard);
    final tmp = File('${file.path}.tmp');
    final encoded = await compute(_encodeJson, data);
    await tmp.writeAsString(encoded, flush: true);
    await tmp.rename(file.path);
  }

  // Dekodaj pataje: chat + statut + pwofil + admin li menm
  // fichye a nan demaraj la; san pataj sa a, gwo JSON lan
  // dekode 3-4 fwa epi premye ekran an tann (foto « K »,
  // aperçu an reta). Yon sèl lekti, tout moun pataje l.
  String? _loadedOwner;
  Map<String, dynamic>? _loadedData;
  Future<Map<String, dynamic>?>? _loading;
  String? _loadingOwner;
  // Monte chak clear/strip: yon load ki te kòmanse anvan
  // dekoneksyon an pa ka remete ansyen mesaj yo an memwa apre.
  int _generation = 0;

  /// Li kach kont lan. Retounen null si pa genyen, si l koronpi,
  /// oswa si se pa menm kont lan.
  Future<Map<String, dynamic>?> load(String ownerId) {
    if (_loadedOwner == ownerId && _loadedData != null) {
      // Kopi defansif: moun k ap rele a pa modifye memwa pataje a.
      return Future.value(Map<String, dynamic>.from(_loadedData!));
    }
    if (_loadingOwner == ownerId && _loading != null) return _loading!;
    _loadingOwner = ownerId;
    final generation = _generation;
    return _loading = () async {
      try {
        // Fichye shard yo an paralèl; ansyen kach monolitik la (tout
        // kle nan core la) li menm jan an: migrasyon an fèt sou
        // premye ekriti a, san pèdi anyen.
        final shards = await Future.wait([
          _readShard(ownerId, ''),
          _readShard(ownerId, '_chat'),
          _readShard(ownerId, '_status'),
          _readShard(ownerId, '_ken'),
        ]);
        if (shards.every((s) => s == null)) return null;
        final data = <String, dynamic>{'owner': ownerId};
        for (final shard in shards) {
          if (shard != null) data.addAll(shard);
        }
        data['owner'] = ownerId;
        if (generation != _generation) return null;
        _loadedOwner = ownerId;
        _loadedData = data;
        return Map<String, dynamic>.from(data);
      } catch (_) {
        return null;
      } finally {
        if (_loadingOwner == ownerId) {
          _loading = null;
          _loadingOwner = null;
        }
      }
    }();
  }

  Future<void> _saveChain = Future.value();

  /// Ekri sèlman kle yo bay yo, kenbe lòt kle yo (chat + statut
  /// pataje menm fichye a san yo pa efase youn lòt). Ekriti yo
  /// pase youn apre lòt, pa an menm tan.
  Future<void> saveMerged(String ownerId, Map<String, dynamic> partial) {
    final run = _saveChain.then((_) async {
      final existing = await load(ownerId) ?? <String, dynamic>{};
      existing.addAll(partial);
      existing['owner'] = ownerId;
      // Sèlman fichye ki manyen yo re-ekri (vag 2): yon mesaj
      // pa re-ekri statut yo, yon statut pa re-ekri mesaj yo.
      final touched = <String>{
        for (final key in partial.keys) _shardOf(key),
      };
      await _saveShards(ownerId, existing, only: touched);
    });
    _saveChain = run.catchError((_) {});
    return run;
  }

  Future<void> _saveShards(String ownerId, Map<String, dynamic> data,
      {Set<String>? only}) async {
    try {
      for (final shard in const ['', '_chat', '_status', '_ken']) {
        if (only != null && !only.contains(shard)) continue;
        final part = <String, dynamic>{'owner': ownerId};
        for (final entry in data.entries) {
          if (entry.key == 'owner') continue;
          if (_shardOf(entry.key) == shard) part[entry.key] = entry.value;
        }
        await _writeShard(ownerId, shard, part);
      }
      if (_loadedOwner == ownerId || _loadedOwner == null) {
        _loadedOwner = ownerId;
        _loadedData = Map<String, dynamic>.from(data);
      }
    } catch (_) {
      // Kach la pa janm bloke app la.
    }
  }

  /// Ekri kach la atomikman (fichye tanporè + rename) pou yon
  /// koupe kouran nan mitan ekriti a pa koronpi ansyen kach la.
  Future<void> save(String ownerId, Map<String, dynamic> data) {
    final run = _saveChain.then((_) => _saveShards(ownerId, data));
    _saveChain = run.catchError((_) {});
    return run;
  }

  /// Dekoneksyon: mesaj yo efase, men foto pwofil la ak foto
  /// Akèy yo rete (sèlman non + foto, okenn mesaj) pou menm
  /// kont lan wè foto yo enstantane lè l rekonekte, san lenteur.
  /// Fichye a rete mare ak kont lan: lòt kont pa janm li l.
  Future<void> stripToHomePhotos(
    String ownerId,
    List<Map<String, dynamic>> homeSkeleton,
  ) {
    final run = _saveChain.then((_) async {
      _generation++;
      await _stripToHomePhotos(ownerId, homeSkeleton);
    });
    _saveChain = run.catchError((_) {});
    return run;
  }

  Future<void> _stripToHomePhotos(
    String ownerId,
    List<Map<String, dynamic>> homeSkeleton,
  ) async {
    try {
      // Jenerasyon an fèk monte: li disk la dirèkteman, san
      // pase pa load() pataje a ki ta retounen null.
      final shards = await Future.wait([
        _readShard(ownerId, ''),
        _readShard(ownerId, '_chat'),
        _readShard(ownerId, '_status'),
        _readShard(ownerId, '_ken'),
      ]);
      if (shards.every((shard) => shard == null)) return;
      final existing = <String, dynamic>{'owner': ownerId};
      for (final shard in shards) {
        if (shard != null) existing.addAll(shard);
      }
      existing['owner'] = ownerId;
      // Pa efase memwa a anvan ekriti a fini: yon saveMerged
      // konkiran pa ka re-chaje ansyen fichye a epi ekraze kept.
      final kept = <String, dynamic>{'owner': ownerId};
      final profile = existing['my_profile'];
      if (profile is Map) kept['my_profile'] = profile;
      // Fond admin yo piblik: yo rete tou, sinon offline fond
      // Akèy/Pwofil la retounen defò a apre yon dekoneksyon.
      final backgrounds = existing['app_backgrounds'];
      if (backgrounds is Map) kept['app_backgrounds'] = backgrounds;
      if (homeSkeleton.isNotEmpty) kept['home_skeleton'] = homeSkeleton;
      // Deja nan chèn ekriti a: ekri dirèkteman, san re-chèn.
      _loadedOwner = null;
      _loadedData = null;
      await _saveShards(ownerId, kept);
    } catch (_) {}
  }

  /// Efase kach kont lan nèt sou telefòn lan (efase kont).
  Future<void> clear(String ownerId) {
    final run = _saveChain.then((_) async {
      _generation++;
      if (_loadedOwner == ownerId) {
        _loadedOwner = null;
        _loadedData = null;
      }
      try {
        for (final shard in const ['', '_chat', '_status', '_ken']) {
          final file = await _shardFile(ownerId, shard);
          if (await file.exists()) await file.delete();
          final tmp = File('${file.path}.tmp');
          if (await tmp.exists()) await tmp.delete();
        }
      } catch (_) {}
    });
    _saveChain = run.catchError((_) {});
    return run;
  }
}

/// Èske erè a se yon pwoblèm rezo (san net, siyal fèb, timeout)?
/// Sèlman erè sa yo mete mesaj la an atant ak ti revèy la; yon
/// refi sèvè a (blokaj, RLS...) rete yon erè nòmal, san file.
bool isNetworkError(Object error) {
  if (error is SocketException) return true;
  final raw = error.toString().toLowerCase();
  return raw.contains('socketexception') ||
      raw.contains('failed host lookup') ||
      raw.contains('connection refused') ||
      raw.contains('connection reset') ||
      raw.contains('connection closed') ||
      raw.contains('connection terminated') ||
      raw.contains('connection timed out') ||
      raw.contains('network is unreachable') ||
      raw.contains('no address associated') ||
      raw.contains('handshakeexception') ||
      raw.contains('clientexception') ||
      raw.contains('timeoutexception') ||
      raw.contains('timed out') ||
      raw.contains('502') ||
      raw.contains('503') ||
      raw.contains('504');
}

/// Refi sèvè pwouve: blokaj/RLS/validasyon. Sèlman erè sa yo rete
/// « pa voye » (! wouj). Tout lòt erè (siyal fèb, 502/503/504,
/// koneksyon koupe...) re-eseye otomatikman jous koneksyon an
/// retounen, san moun lan peze anyen (pwen 4 Kendy).
bool isServerRefusal(Object error) {
  final raw = error.toString().toLowerCase();
  return raw.contains('42501') ||
      raw.contains('row-level security') ||
      raw.contains('violates row-level') ||
      raw.contains('23514') ||
      raw.contains('check constraint') ||
      raw.contains('22p02') ||
      raw.contains('invalid input syntax');
}

bool isRetryableSendError(Object error) => !isServerRefusal(error);

Object? _decodeJson(String raw) => jsonDecode(raw);
String _encodeJson(Map<String, dynamic> data) => jsonEncode(data);
