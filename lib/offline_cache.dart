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
class OfflineCache {
  OfflineCache._();
  static final OfflineCache instance = OfflineCache._();

  /// Dosye a pou tès yo; null = dosye dokiman app la.
  Directory? overrideDirectory;

  Future<Directory> _directory() async =>
      overrideDirectory ?? await getApplicationDocumentsDirectory();

  Future<File> _fileFor(String ownerId) async {
    final dir = await _directory();
    final safe = ownerId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return File('${dir.path}/ken_messenger_cache_$safe.json');
  }

  // Dekodaj pataje: chat + statut + pwofil + admin li menm
  // fichye a nan demaraj la; san pataj sa a, gwo JSON lan
  // dekode 3-4 fwa epi premye ekran an tann (foto « K »,
  // aperçu an reta). Yon sèl lekti, tout moun pataje l.
  String? _loadedOwner;
  Map<String, dynamic>? _loadedData;
  Future<Map<String, dynamic>?>? _loading;
  String? _loadingOwner;

  /// Li kach kont lan. Retounen null si pa genyen, si l koronpi,
  /// oswa si se pa menm kont lan.
  Future<Map<String, dynamic>?> load(String ownerId) {
    if (_loadedOwner == ownerId && _loadedData != null) {
      return Future.value(_loadedData);
    }
    if (_loadingOwner == ownerId && _loading != null) return _loading!;
    _loadingOwner = ownerId;
    return _loading = () async {
      try {
        final file = await _fileFor(ownerId);
        if (!await file.exists()) return null;
        // Dekodaj la nan yon isolate: gwo kach la pa bloke premye ekran an.
        final raw = await file.readAsString();
        final decoded = await compute(_decodeJson, raw);
        if (decoded is! Map) return null;
        final data = Map<String, dynamic>.from(decoded);
        if (data['owner']?.toString() != ownerId) return null;
        _loadedOwner = ownerId;
        _loadedData = data;
        return data;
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
      await save(ownerId, existing);
    });
    _saveChain = run.catchError((_) {});
    return run;
  }

  /// Ekri kach la atomikman (fichye tanporè + rename) pou yon
  /// koupe kouran nan mitan ekriti a pa koronpi ansyen kach la.
  Future<void> save(String ownerId, Map<String, dynamic> data) async {
    try {
      final file = await _fileFor(ownerId);
      final tmp = File('${file.path}.tmp');
      // Ankòdaj la nan yon isolate: ekriti kach la pa fè jank sou UI a.
      final encoded = await compute(_encodeJson, data);
      await tmp.writeAsString(encoded, flush: true);
      await tmp.rename(file.path);
      // Memwa a rete senkronize ak disk la: pwochen load la pa
      // re-dekode fichye a, epi li pa janm bay ansyen valè.
      if (_loadedOwner == ownerId || _loadedOwner == null) {
        _loadedOwner = ownerId;
        _loadedData = data;
      }
    } catch (_) {
      // Kach la pa janm bloke app la.
    }
  }

  /// Dekoneksyon: mesaj yo efase, men foto pwofil la ak foto
  /// Akèy yo rete (sèlman non + foto, okenn mesaj) pou menm
  /// kont lan wè foto yo enstantane lè l rekonekte, san lenteur.
  /// Fichye a rete mare ak kont lan: lòt kont pa janm li l.
  Future<void> stripToHomePhotos(
    String ownerId,
    List<Map<String, dynamic>> homeSkeleton,
  ) async {
    try {
      final existing = await load(ownerId);
      if (existing == null) return;
      _loadedOwner = null;
      _loadedData = null;
      final kept = <String, dynamic>{'owner': ownerId};
      final profile = existing['my_profile'];
      if (profile is Map) kept['my_profile'] = profile;
      // Fond admin yo piblik: yo rete tou, sinon offline fond
      // Akèy/Pwofil la retounen defò a apre yon dekoneksyon.
      final backgrounds = existing['app_backgrounds'];
      if (backgrounds is Map) kept['app_backgrounds'] = backgrounds;
      if (homeSkeleton.isNotEmpty) kept['home_skeleton'] = homeSkeleton;
      await save(ownerId, kept);
    } catch (_) {}
  }

  /// Efase kach kont lan nèt sou telefòn lan (efase kont).
  Future<void> clear(String ownerId) async {
    if (_loadedOwner == ownerId) {
      _loadedOwner = null;
      _loadedData = null;
    }
    try {
      final file = await _fileFor(ownerId);
      if (await file.exists()) await file.delete();
      final tmp = File('${file.path}.tmp');
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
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
      raw.contains('connection timed out') ||
      raw.contains('network is unreachable') ||
      raw.contains('no address associated') ||
      raw.contains('handshakeexception') ||
      raw.contains('clientexception') ||
      raw.contains('timeoutexception') ||
      raw.contains('timed out');
}

Object? _decodeJson(String raw) => jsonDecode(raw);
String _encodeJson(Map<String, dynamic> data) => jsonEncode(data);
