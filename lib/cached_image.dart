import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'r2_media_service.dart';

/// Kach imaj DISK Ken Messenger, san nouvo plugin lou:
/// Foto pwofil + fond background yo PÈMANAN (2026-12-27, lòd
/// Kendy): yo rete nan sou-dosye `permanent/` a, « Libere espas »
/// ak netwayaj otomatik la pa janm touche yo, epi demaraj la
/// endekse disk la + dekode yo ANVAN premye frame lan pou yo
/// parèt enstantane, san sèk vid / flash lè app la re-louvri.
/// Senkronizasyon an fèt an background sèlman (nouvo ?v=).
/// path_provider deja la + HttpClient dart:io. Yon foto telechaje
/// yon sèl fwa, li rete sou telefòn lan, relouvri app la pa
/// re-telechaje avatar/foto yo ankò. Se yon kopi pou vitès sèlman:
/// URL la se kle a (foto pwofil chanje = nouvo URL ?v=...), sèvè a
/// rete sous verite a. Dekodaj la limite ak cacheWidth selon
/// gwosè afichaj la (avatar ~120px, bul ~720px).
class CachedImageCache {
  CachedImageCache._();

  /// Dosye a pou tès yo; null = dosye support app la.
  static Directory? overrideDirectory;

  static const int maxFiles = 400;
  static const int maxBytesPerImage = 15 * 1024 * 1024;

  /// Plafon non-permanent an bytes tou (pwen 9): 400 fichye x
  /// 15 MB te ka bay ~6 GB anvan prune la.
  static const int maxCacheBytes = 150 * 1024 * 1024;

  /// Plafon dous permanent la (pwen 9): avatar/background aktyèl
  /// yo pwoteje (known + kopi estab yo), se òfelen/vèsyon depase
  /// yo LRU a efase — règ Kendy a rete: Libere espas pa janm
  /// touche permanent la.
  static const int maxPermanentFiles = 1000;
  static const int maxPermanentBytes = 200 * 1024 * 1024;

  static final Map<String, File> _known = {};
  static final Map<String, int> _urlRevision = {};

  /// Endèks disk la (non fichye -> fichye), chaje nan demaraj la
  /// pa [preload]: premye frame lan jwenn foto a an senkron,
  /// san tann yon chèk disk async (se sa ki te bay sèk vid yo).
  static final Map<String, File> _index = {};
  static final Map<String, File> _permanentIndex = {};
  static Directory? _permanentDir;

  static String _key(String url, bool permanent) =>
      permanent ? 'p:$url' : 'n:$url';

  /// Revizyon pa URL: widget foto sa a rebati lè foto sa a
  /// menm ranplase (nouvo ?v= telechaje oswa upload mèt kont lan),
  /// san lòt foto yo pa re-dekode.
  static int urlRevisionFor(String url) => _urlRevision[url] ?? 0;

  static void _bump(String url) {
    _urlRevision[url] = urlRevisionFor(url) + 1;
    revision.value++;
  }

  static void _evictDecoded(File file) {
    try {
      PaintingBinding.instance.imageCache.evict(FileImage(file));
    } catch (_) {}
  }

  static final Map<String, Future<File?>> _inFlight = {};

  /// Revizyon kach la: lè yon nouvo foto fin telechaje an
  /// background, widget yo rebati epi nouvo foto a parèt
  /// enstantaneman, san restart.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Non fichye estab la: menm foto a san paramèt ?v=... la.
  /// Foto pwofil la monte sou menm chemen an chak fwa ak yon
  /// nouvo ?v=timestamp: san kopi estab sa a, nouvo URL la pa
  /// gen fichye nan kach la epi offline foto a vin lèt « K »
  /// malgre ansyen foto a sou disk la.
  static String stableFileNameFor(String url) =>
      fileNameFor(url.split('?').first);
  /// Vèsyon ?v= yon URL (timestamp upload la), 0 si absan.
  static int urlVersion(String url) {
    try {
      return int.tryParse(Uri.parse(url).queryParameters['v'] ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  static Directory? _dir;
  static int _downloadsSincePrune = 0;
  static int _permanentDownloadsSincePrune = 0;

  /// Jenerasyon permanent yo: non estab -> non egzak aktyèl la.
  /// Sove nan yon ti fichye apa nan permanent/ pou ansyen ?v=
  /// yo efase menm apre relouvri app la (pwen 9).
  static final Map<String, String> _permanentGenerations = {};
  static final Map<String, DateTime> _lastTouch = {};

  /// Non fichye kach la apati URL la (hash FNV-1a doub + longè,
  /// ase pou separe URL yo san pakè crypto).
  static String fileNameFor(String url) {
    int fnv(String s, int seed) {
      var hash = seed;
      for (final unit in s.codeUnits) {
        hash ^= unit;
        hash = (hash * 0x01000193) & 0xFFFFFFFF;
      }
      return hash;
    }

    final a = fnv(url, 0x811c9dc5).toRadixString(16).padLeft(8, '0');
    final b = fnv(url.split('').reversed.join(), 0x811c9dc5)
        .toRadixString(16)
        .padLeft(8, '0');
    var ext = 'img';
    try {
      final path = Uri.parse(url).path.toLowerCase();
      for (final candidate in const ['jpg', 'jpeg', 'png', 'webp', 'gif']) {
        if (path.endsWith('.$candidate')) ext = candidate;
      }
    } catch (_) {}
    return 'km_${a}_$b${url.length}.$ext';
  }

  static Future<Directory> _directory() async {
    final existing = _dir;
    if (existing != null && overrideDirectory == null) return existing;
    final base = overrideDirectory ?? await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/ken_image_cache');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dir = dir;
    return dir;
  }

  /// Sou-dosye pèmanan an (foto pwofil + fond background):
  /// `clearAll`, `stats` ak `_prune` liste dosye prensipal la
  /// san rekirsyon, kidonk yo pa janm wè ni efase fichye sa yo.
  static Future<Directory> _permanentDirectory() async {
    final existing = _permanentDir;
    if (existing != null && overrideDirectory == null) return existing;
    final base = await _directory();
    final dir = Directory('${base.path}/permanent');
    if (!await dir.exists()) await dir.create(recursive: true);
    _permanentDir = dir;
    return dir;
  }

  static Future<Directory> _targetDirectory(bool permanent) =>
      permanent ? _permanentDirectory() : _directory();

  /// Demaraj: rezoud dosye yo epi endekse fichye ki deja sou
  /// disk la, pou [knownFile] reponn an senkron depi premye
  /// frame lan. Pa telechaje anyen, pa efase anyen.
  static Future<void> preload() async {
    try {
      final dir = await _directory();
      final permanent = await _permanentDirectory();
      await _scanInto(dir, _index);
      await _scanInto(permanent, _permanentIndex);
      await _loadGenerations(permanent);
      unawaited(_prunePermanent());
    } catch (_) {}
  }

  static Future<void> _scanInto(
      Directory dir, Map<String, File> index) async {
    await for (final entity in dir.list()) {
      if (entity is File && !entity.path.endsWith('.tmp')) {
        index[entity.uri.pathSegments.last] = entity;
      }
    }
  }

  static Future<void> _loadGenerations(Directory permanent) async {
    try {
      final file = File('${permanent.path}/_generations.json');
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        _permanentGenerations
          ..clear()
          ..addAll(decoded
              .map((k, v) => MapEntry(k.toString(), v.toString())));
      }
    } catch (_) {}
  }

  static Future<void> _saveGenerations() async {
    try {
      final dir = await _permanentDirectory();
      final file = File('${dir.path}/_generations.json');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(_permanentGenerations),
          flush: true);
      await tmp.rename(file.path);
    } catch (_) {}
  }

  /// Nouvo fichye egzak permanent pou yon URL: ansyen jenerasyon
  /// menm baz estab la efase (egzak aktyèl + estab sèlman).
  static Future<void> _recordPermanentGeneration(
      String url, File exact) async {
    try {
      final dir = await _permanentDirectory();
      final stable = stableFileNameFor(url);
      final exactName = exact.uri.pathSegments.last;
      final previousRaw = _permanentGenerations[stable];
      final previous = previousRaw?.split('|').first;
      final previousVersion =
          int.tryParse(previousRaw?.split('|').last ?? '') ?? 0;
      // Pwen 16/17: yon ansyen URL (?v= pi piti, siyal fèb/stale)
      // pa janm ranplase dènye foto/background konnen an.
      if (urlVersion(url) < previousVersion) return;
      _permanentGenerations[stable] = '$exactName|${urlVersion(url)}';
      if (previous != null && previous != exactName && previous != stable) {
        final old = File('${dir.path}/$previous');
        _evictDecoded(old);
        _permanentIndex.remove(previous);
        _known.removeWhere((_, f) => f.path == old.path);
        if (await old.exists()) await old.delete().catchError((_) => old);
      }
      await _saveGenerations();
      if (++_permanentDownloadsSincePrune >= 40) {
        _permanentDownloadsSincePrune = 0;
        unawaited(_prunePermanent());
      }
    } catch (_) {}
  }

  /// Prune permanent LRU: sèlman si plafon an depase, sèlman
  /// fichye ki pa pwoteje (known permanent + kopi estab yo).
  static Future<void> prunePermanentForTest({
    int maxFilesLimit = maxPermanentFiles,
    int maxBytesLimit = maxPermanentBytes,
  }) =>
      _prunePermanent(
          maxFilesLimit: maxFilesLimit, maxBytesLimit: maxBytesLimit);

  static Future<void> _prunePermanent({
    int maxFilesLimit = maxPermanentFiles,
    int maxBytesLimit = maxPermanentBytes,
  }) async {
    try {
      final dir = await _permanentDirectory();
      final files = <File>[];
      await for (final entity in dir.list()) {
        if (entity is File &&
            !entity.path.endsWith('.tmp') &&
            !entity.path.endsWith('_generations.json')) {
          files.add(entity);
        }
      }
      var total = 0;
      final stats = <(File, DateTime, int)>[];
      for (final file in files) {
        final size = await file.length();
        total += size;
        stats.add((file, (await file.stat()).modified, size));
      }
      if (files.length <= maxFilesLimit && total <= maxBytesLimit) return;
      final protected = <String>{
        for (final entry in _known.entries)
          if (entry.key.startsWith('p:')) entry.value.path,
        for (final key in _known.keys)
          if (key.startsWith('p:'))
            '${dir.path}/${stableFileNameFor(key.substring(2))}',
      };
      stats.sort((a, b) => a.$2.compareTo(b.$2));
      var count = files.length;
      for (final (file, _, size) in stats) {
        if (count <= maxFilesLimit && total <= maxBytesLimit) break;
        if (protected.contains(file.path)) continue;
        _evictDecoded(file);
        try {
          await file.delete();
        } catch (_) {
          continue;
        }
        _permanentIndex.remove(file.uri.pathSegments.last);
        _known.removeWhere((_, f) => f.path == file.path);
        _permanentGenerations
            .removeWhere((_, v) => v.split('|').first == file.uri.pathSegments.last);
        count--;
        total -= size;
      }
      await _saveGenerations();
    } catch (_) {}
  }

  static void _indexFile(File file, bool permanent) {
    (permanent ? _permanentIndex : _index)[file.uri.pathSegments.last] =
        file;
  }

  /// Fichye deja koni an memwa a, an senkron: premye frame lan
  /// montre foto a touswit, san placeholder. Si endèks disk la
  /// (oswa dosye a menm) deja gen fichye egzak la oswa kopi
  /// estab la, li retounen la menm, san tann async.
  static File? knownFile(String url, {bool permanent = false}) {
    if (url.isEmpty) return null;
    final known = _known[_key(url, permanent)];
    if (known != null) {
      // Pwen 15: fichye a ka efase anba nou (Libere espas,
      // prune, migrasyon permanent): yon _known ki lonje sou
      // yon fichye ki pa la ankò te bay avatar/bul gri pou
      // tout tan, san okenn re-telechajman. Verifye disk la,
      // purge antre stale la, kite fileFor telechaje ankò.
      if (_fileAlive(known)) return known;
      _known.remove(_key(url, permanent));
      _index.remove(known.uri.pathSegments.last);
      _permanentIndex.remove(known.uri.pathSegments.last);
    }
    final found = _probeSync(url, permanent: permanent);
    if (found != null) {
      _known[_key(url, permanent)] = found;
      if (permanent) {
        // LRU: manyen mtime la maksimòm yon fwa pa èdtan pa fichye.
        final last = _lastTouch[found.path];
        if (last == null ||
            DateTime.now().difference(last) > const Duration(hours: 1)) {
          _lastTouch[found.path] = DateTime.now();
          unawaited(found
              .setLastModified(DateTime.now())
              .catchError((_) => found));
        }
      }
      if (permanent) unawaited(_migrateToPermanent(url, found));
    }
    return found;
  }

  /// Chèk disk senkron an: endèks demaraj la an premye, sinon
  /// `existsSync` sou dosye konnen an. Foto pèmanan an chèche
  /// nan `permanent/` an premye, apre nan ansyen plas la
  /// (migrasyon dous, san pèdi foto ki deja sou telefòn lan).
  static bool _fileAlive(File file) {
    try {
      return file.existsSync() && file.lengthSync() > 0;
    } catch (_) {
      return false;
    }
  }

  static File? _probeSync(String url, {required bool permanent}) {
    // Pwen 16/17: dènye jenerasyon permanent la gen priyorite sou
    // yon ansyen URL stale — foto a pa retounen ansyen an.
    if (permanent) {
      final gen = _permanentGenerations[stableFileNameFor(url)]
          ?.split('|')
          .first;
      if (gen != null && gen.isNotEmpty) {
        final f = _permanentIndex[gen] ??
            (_permanentDir == null
                ? null
                : File('${_permanentDir!.path}/$gen'));
        if (f != null && _fileAlive(f)) return f;
      }
    }
    for (final name in [fileNameFor(url), stableFileNameFor(url)]) {
      final indexed =
          (permanent ? _permanentIndex[name] : _index[name]) ??
              (permanent ? _index[name] : null);
      if (indexed != null) {
        // Endèks stale (fichye efase): purge, pa retounen yon
        // fichye fantòm ki bay placeholder gri a (pwen 15).
        if (_fileAlive(indexed)) return indexed;
        _index.remove(name);
        _permanentIndex.remove(name);
      }
    }
    final dirs = <Directory?>[
      if (permanent) _permanentDir,
      _dir,
    ];
    for (final dir in dirs) {
      if (dir == null) continue;
      for (final name in [fileNameFor(url), stableFileNameFor(url)]) {
        try {
          final file = File('${dir.path}/$name');
          if (file.existsSync() && file.lengthSync() > 0) {
            _indexFile(file, permanent && dir == _permanentDir);
            return file;
          }
        } catch (_) {}
      }
    }
    return null;
  }

  /// Kopye yon foto pèmanan ki te nan ansyen plas la nan
  /// `permanent/` an background: depi lè sa a, « Libere espas »
  /// pa ka efase l ankò. Ansyen kopi a rete, li pa deranje.
  static Future<void> _migrateToPermanent(String url, File current) async {
    try {
      final dir = await _permanentDirectory();
      if (current.path.startsWith('${dir.path}/')) return;
      for (final name in [fileNameFor(url), stableFileNameFor(url)]) {
        final source = File('${(await _directory()).path}/$name');
        final target = File('${dir.path}/$name');
        if (await source.exists() &&
            await source.length() > 0 &&
            !await target.exists()) {
          await source.copy(target.path);
          _indexFile(target, true);
        }
      }
      final migrated = _probeSync(url, permanent: true);
      if (migrated != null &&
          migrated.path.startsWith('${dir.path}/') &&
          _known[_key(url, true)]?.path != migrated.path) {
        _known[_key(url, true)] = migrated;
        _bump(url);
      }
    } catch (_) {}
  }

  /// Fichye kach la si l deja sou disk la (san telechajman).
  /// Si URL egzak la poko la men kopi estab la la (menm foto,
  /// ansyen ?v=), kopi estab la retounen: foto a parèt offline.
  static Future<File?> cachedFile(String url,
      {bool permanent = false}) async {
    final known = knownFile(url, permanent: permanent);
    if (known != null) return known;
    try {
      await _targetDirectory(permanent);
      if (permanent) await _directory();
      return knownFile(url, permanent: permanent);
    } catch (_) {}
    return null;
  }

  static Future<void> _saveStableCopy(String url, File file,
      {bool permanent = false}) async {
    try {
      if (permanent) {
        final prevV = int.tryParse(
                _permanentGenerations[stableFileNameFor(url)]
                        ?.split('|')
                        .last ??
                    '') ??
            0;
        if (urlVersion(url) < prevV) return;
      }
      final dir = await _targetDirectory(permanent);
      final stable = File('${dir.path}/${stableFileNameFor(url)}');
      if (stable.path == file.path) return;
      await file.copy(stable.path);
      _indexFile(stable, permanent);
    } catch (_) {}
  }

  /// Fichye kach la, telechaje l yon sèl fwa si l poko la.
  /// Plizyè apèl an menm tan pou menm URL la pataje menm telechajman an.
  static Future<File?> fileFor(String url, {bool permanent = false}) {
    if (url.isEmpty) return Future.value(null);
    final known = knownFile(url, permanent: permanent);
    if (known != null) {
      // Foto konnen an parèt touswit; si se kopi estab la (nouvo
      // ?v=), nouvo foto a telechaje an background epi revizyon
      // an fè l parèt depi l pare, san flash, san « K ».
      unawaited(_refreshIfStale(url, known, permanent: permanent));
      return Future.value(known);
    }
    final flightKey = _key(url, permanent);
    return _inFlight.putIfAbsent(flightKey, () async {
      try {
        final onDisk = await cachedFile(url, permanent: permanent);
        if (onDisk != null) {
          unawaited(_refreshIfStale(url, onDisk, permanent: permanent));
          return onDisk;
        }
        final file = await _downloadExact(url, permanent: permanent);
        if (file == null) return null;
        return file;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(flightKey);
      }
    });
  }

  /// Telechaje fichye EGZAK URL la dirèkteman, san pase pa
  /// kopi estab la. Se sa ki kase bouk la: ansyen kòd la te
  /// rele fileFor() ki te remete kopi estab ansyen an, nouvo
  /// foto a pa janm te telechaje.
  static Future<File?> _downloadExact(String url,
      {bool permanent = false}) async {
    final fetchUrl = await R2MediaService.instance.resolve(url);
    if (fetchUrl == null || fetchUrl.isEmpty) return null;
    final dir = await _targetDirectory(permanent);
    final file = File('${dir.path}/${fileNameFor(url)}');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(fetchUrl));
      final response =
          await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final tmp = File('${file.path}.tmp');
      final sink = tmp.openWrite();
      var total = 0;
      await for (final chunk in response) {
        total += chunk.length;
        if (total > maxBytesPerImage) {
          await sink.close();
          await tmp.delete().catchError((_) => tmp);
          return null;
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      if (total == 0) {
        await tmp.delete().catchError((_) => tmp);
        return null;
      }
      _evictDecoded(file);
      await tmp.rename(file.path);
    } finally {
      client.close(force: true);
    }
    _known[_key(url, permanent)] = file;
    _indexFile(file, permanent);
    await _saveStableCopy(url, file, permanent: permanent);
    if (permanent) await _recordPermanentGeneration(url, file);
    _evictDecoded(File('${dir.path}/${stableFileNameFor(url)}'));
    _bump(url);
    if (!permanent && ++_downloadsSincePrune >= 40) {
      _downloadsSincePrune = 0;
      unawaited(_prune(await _directory()));
    }
    return file;
  }

  /// Ekri bytes yon foto dirèkteman nan kach la (upload mèt
  /// kont lan): depi sèvè a konfime, nouvo foto a parèt menm
  /// moman an nan akèy, pwofil, statut, san tann telechajman.
  static Future<File?> storeBytes(String url, List<int> bytes,
      {bool permanent = false}) async {
    if (url.isEmpty || bytes.isEmpty) return null;
    try {
      final dir = await _targetDirectory(permanent);
      final file = File('${dir.path}/${fileNameFor(url)}');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      _evictDecoded(file);
      await tmp.rename(file.path);
      _known[_key(url, permanent)] = file;
      _indexFile(file, permanent);
      await _saveStableCopy(url, file, permanent: permanent);
      if (permanent) await _recordPermanentGeneration(url, file);
      _evictDecoded(File('${dir.path}/${stableFileNameFor(url)}'));
      _bump(url);
      if (!permanent && ++_downloadsSincePrune >= 40) {
        _downloadsSincePrune = 0;
        unawaited(_prune(await _directory()));
      }
      return file;
    } catch (_) {
      return null;
    }
  }

  static final Set<String> _refreshing = {};

  /// Si fichye yo bay la se kopi estab la epi URL egzak la poko
  /// telechaje, telechaje l an background (online sèlman ap
  /// reyisi; offline ansyen foto a rete, okenn erè pa parèt).
  static Future<void> _refreshIfStale(String url, File current,
      {bool permanent = false}) async {
    try {
      final dir = await _targetDirectory(permanent);
      final exact = File('${dir.path}/${fileNameFor(url)}');
      if (current.path == exact.path) return;
      if (await exact.exists() && await exact.length() > 0) {
        _known[_key(url, permanent)] = exact;
        _indexFile(exact, permanent);
        _bump(url);
        return;
      }
      final refreshKey = _key(url, permanent);
      if (!_refreshing.add(refreshKey)) return;
      try {
        // Telechajman fòse fichye egzak la, san pase pa kopi
        // estab la. Offline li echwe an silans, ansyen foto a
        // rete parèt (gapless), pa « K ».
        await _downloadExact(url, permanent: permanent);
      } finally {
        _refreshing.remove(refreshKey);
      }
    } catch (_) {}
  }

  /// Re-telechaje yon foto ki echwe dekode (kach koronpi oswa
  /// ansyen URL siyati ekspire): efase kopi lokal yo, fòse nouvo
  /// rezolisyon R2, telechaje ankò. Yon sèl esè pa widget.
  static Future<File?> retryDownload(String url,
      {bool permanent = false}) async {
    if (url.isEmpty) return null;
    try {
      // Pwen 16/17: pa efase kach la anvan nouvo telechajman an
      // reyisi — siyal fèb pa dwe kite foto a gri/vid. Download
      // la ranplase fichye a atomikman (tmp+rename) si l reyisi.
      R2MediaService.instance.invalidate(url);
      final fresh = await _downloadExact(url, permanent: permanent);
      return fresh ?? knownFile(url, permanent: permanent);
    } catch (_) {
      return knownFile(url, permanent: permanent);
    }
  }

  /// Prechaje yon foto an background (pwochen statut la, elatriye).
  static void warm(String? url, {bool permanent = false}) {
    if (url == null || url.isEmpty) return;
    unawaited(fileFor(url, permanent: permanent));
  }

  /// Lajè dekodaj avatar yo (tout gwosè): yon sèl bucket pou
  /// dekodaj prechaje demaraj la koresponn egzakteman ak sa
  /// widget la mande a, sinon foto a ta re-dekode epi flache.
  static const int avatarDecodeWidth = 256;

  /// Prechaje + DEKODE yon foto pèmanan anvan premye frame lan
  /// (demaraj): lè widget la parèt, imaj la deja nan imageCache
  /// la, li parèt enstantane san sèk vid. Offline / echèk: foto
  /// disk la rete, okenn erè pa parèt.
  static Future<void> warmDecoded(String? url,
      {bool permanent = true, int decodeWidth = avatarDecodeWidth}) async {
    if (url == null || url.isEmpty) return;
    try {
      final file = await fileFor(url, permanent: permanent);
      if (file == null) return;
      final provider = ResizeImage(FileImage(file), width: decodeWidth);
      final stream = provider.resolve(ImageConfiguration.empty);
      final completer = Completer<void>();
      late final ImageStreamListener listener;
      listener = ImageStreamListener(
        (_, __) {
          if (!completer.isCompleted) completer.complete();
        },
        onError: (_, __) {
          if (!completer.isCompleted) completer.complete();
        },
      );
      stream.addListener(listener);
      await completer.future.timeout(const Duration(seconds: 2),
          onTimeout: () {});
      stream.removeListener(listener);
    } catch (_) {}
  }

  /// Prune non-permanent: plafon fichye + bytes (pwen 9),
  /// endèks la netwaye, konte sèlman efasman ki reyisi.
  static Future<void> pruneForTest(Directory dir,
          {int maxFilesLimit = maxFiles,
          int maxBytesLimit = maxCacheBytes}) =>
      _prune(dir, maxFilesLimit: maxFilesLimit, maxBytesLimit: maxBytesLimit);

  static Future<void> _prune(Directory dir,
      {int maxFilesLimit = maxFiles,
      int maxBytesLimit = maxCacheBytes}) async {
    try {
      final files = <File>[];
      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.tmp')) files.add(entity);
      }
      var total = 0;
      final stats = <(File, DateTime, int)>[];
      for (final file in files) {
        final size = await file.length();
        total += size;
        stats.add((file, (await file.stat()).modified, size));
      }
      if (files.length <= maxFilesLimit && total <= maxBytesLimit) return;
      stats.sort((a, b) => a.$2.compareTo(b.$2));
      // Pwoteje avatar aktif yo (lis diskisyon/statut/pwofil):
      // fichye koni an memwa yo ak kopi estab yo pa janm efase
      // nan netwayaj la, sinon foto a vin « K » offline.
      final protected = <String>{
        for (final f in _known.values) f.path,
        for (final key in _known.keys)
          '${dir.path}/${stableFileNameFor(key.substring(2))}',
      };
      var count = files.length;
      for (final (file, _, size) in stats) {
        if (count <= maxFilesLimit && total <= maxBytesLimit) break;
        if (protected.contains(file.path)) continue;
        _evictDecoded(file);
        try {
          await file.delete();
        } catch (_) {
          continue;
        }
        _known.removeWhere((_, f) => f.path == file.path);
        _index.remove(file.uri.pathSegments.last);
        count--;
        total -= size;
      }
    } catch (_) {}
  }

  /// Gwosè kach foto a pou paj « Espas ak done » a: non-permanent
  /// (bytes/files, libere posib) + permanent apa (pwen 9, verite
  /// a, san bouton efase pou li). Kopi lokal sèlman.
  static Future<
      ({int bytes, int files, int permanentBytes, int permanentFiles})>
      stats() async {
    try {
      final dir = await _directory();
      var bytes = 0;
      var files = 0;
      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.tmp')) {
          bytes += await entity.length();
          files++;
        }
      }
      final permanent = await _permanentDirectory();
      var permanentBytes = 0;
      var permanentFiles = 0;
      await for (final entity in permanent.list()) {
        if (entity is File &&
            !entity.path.endsWith('.tmp') &&
            !entity.path.endsWith('_generations.json')) {
          permanentBytes += await entity.length();
          permanentFiles++;
        }
      }
      return (
        bytes: bytes,
        files: files,
        permanentBytes: permanentBytes,
        permanentFiles: permanentFiles,
      );
    } catch (_) {
      return (bytes: 0, files: 0, permanentBytes: 0, permanentFiles: 0);
    }
  }

  /// Libere espas: efase kopi lokal foto yo SÈLMAN (bul foto,
  /// medya chat). Foto pwofil + fond background yo nan
  /// `permanent/` a: yo PA janm efase isit la, yo rete parèt
  /// enstantane menm apre yon netwayaj, menm san net. Mesaj
  /// tèks yo pa touche nonplis.
  static Future<void> clearAll() async {
    try {
      final dir = await _directory();
      await for (final entity in dir.list()) {
        if (entity is File) {
          _evictDecoded(entity);
          await entity.delete().catchError((_) => entity);
        }
      }
      // Avatar permanent ki te poko migre (fichye nan dosye
      // prensipal la) efase isit la tou: retire _known yo pou
      // yo re-telechaje nan permanent/ olye avatar gri (pwen 15).
      _known.removeWhere(
          (key, file) => !file.path.startsWith('${dir.path}/permanent/'));
      _index.clear();
      revision.value++;
    } catch (_) {}
  }

  /// Pou tès yo sèlman.
  static void resetForTest() {
    _known.clear();
    _urlRevision.clear();
    _inFlight.clear();
    _refreshing.clear();
    _index.clear();
    _permanentIndex.clear();
    _dir = null;
    _permanentDir = null;
    _downloadsSincePrune = 0;
    _permanentDownloadsSincePrune = 0;
    _permanentGenerations.clear();
    _lastTouch.clear();
  }
}

/// Imaj rezo ak kach disk + dekodaj limite. Pandan premye
/// telechajman an, placeholder la rete (pa gen spinner, pa gen
/// flash); apre, foto a parèt enstantane depi disk la.
class CachedNetImage extends StatefulWidget {
  const CachedNetImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.placeholder,
    this.errorWidget,
    this.permanent = false,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Lajè dekodaj la (px). Si null, yo kalkile l apati width la.
  final int? cacheWidth;
  final Widget? placeholder;
  final Widget? errorWidget;

  /// Foto pwofil / fond background: kach pèmanan, « Libere
  /// espas » pa janm efase l, parèt enstantane nan demaraj la.
  final bool permanent;

  @override
  State<CachedNetImage> createState() => _CachedNetImageState();
}

class _CachedNetImageState extends State<CachedNetImage> {
  File? _file;
  bool _failed = false;
  bool _retried = false;
  int _seenRevision = 0;

  @override
  void initState() {
    super.initState();
    _file = CachedImageCache.knownFile(widget.url,
        permanent: widget.permanent);
    _seenRevision = CachedImageCache.urlRevisionFor(widget.url);
    CachedImageCache.revision.addListener(_onRevision);
    _load();
  }

  @override
  void dispose() {
    CachedImageCache.revision.removeListener(_onRevision);
    super.dispose();
  }

  void _onRevision() {
    final rev = CachedImageCache.urlRevisionFor(widget.url);
    if (rev == _seenRevision) return;
    final file = CachedImageCache.knownFile(widget.url,
        permanent: widget.permanent);
    if (file != null && mounted) {
      setState(() {
        _seenRevision = rev;
        _file = file;
        _failed = false;
      });
    }
  }

  @override
  void didUpdateWidget(CachedNetImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      // Gapless: ansyen foto a rete jous nouvo a pare.
      _failed = false;
      _retried = false;
      _seenRevision = CachedImageCache.urlRevisionFor(widget.url);
      _load();
    }
  }

  Future<void> _load() async {
    final url = widget.url;
    if (url.isEmpty) {
      if (mounted) setState(() => _failed = true);
      return;
    }
    final file =
        await CachedImageCache.fileFor(url, permanent: widget.permanent);
    if (!mounted || widget.url != url) return;
    setState(() {
      // Offline / echèk telechajman: ansyen foto a rete parèt,
      // li pa janm ranplase pa placeholder la.
      if (file != null) _file = file;
      _failed = file == null && _file == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final file = _file;
    if (file == null || _failed) {
      return SizedBox(
        width: widget.width,
        height: widget.height,
        child: _failed
            ? (widget.errorWidget ?? widget.placeholder)
            : widget.placeholder,
      );
    }
    final decodeWidth = widget.cacheWidth ??
        (widget.width == null || !widget.width!.isFinite
            ? null
            : (widget.width! * 2.5).round().clamp(48, 1440));
    return Image.file(
      file,
      key: ValueKey('${file.path}#$_seenRevision'),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: decodeWidth,
      gaplessPlayback: true,
      // Pandan dekodaj la (premye telechajman / demaraj frèt):
      // placeholder la rete parèt, pa janm yon sèk vid transparan.
      frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
        if (wasSynchronouslyLoaded || frame != null) return child;
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: widget.placeholder,
        );
      },
      errorBuilder: (context, error, stack) {
        // Dekodaj echwe (kach koronpi / fòma): yon sèl re-telechajman
        // fòse, apre placeholder pwòp si l toujou echwe.
        if (!_retried) {
          _retried = true;
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            final f = await CachedImageCache.retryDownload(widget.url,
                permanent: widget.permanent);
            if (mounted && f != null) {
              setState(() {
                _file = f;
                _failed = false;
                _seenRevision =
                    CachedImageCache.urlRevisionFor(widget.url);
              });
            }
          });
        }
        return SizedBox(
          width: widget.width,
          height: widget.height,
          child: widget.errorWidget ?? widget.placeholder,
        );
      },
    );
  }
}
