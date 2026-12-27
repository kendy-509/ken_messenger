import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'r2_media_service.dart';

/// Kach imaj DISK Ken Messenger, san nouvo plugin lou:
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

  static final Map<String, File> _known = {};
  static final Map<String, int> _urlRevision = {};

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
  static Directory? _dir;
  static int _downloadsSincePrune = 0;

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

  /// Fichye deja koni an memwa a, an senkron: premye frame lan
  /// montre foto a touswit, san placeholder.
  static File? knownFile(String url) => _known[url];

  /// Fichye kach la si l deja sou disk la (san telechajman).
  /// Si URL egzak la poko la men kopi estab la la (menm foto,
  /// ansyen ?v=), kopi estab la retounen: foto a parèt offline.
  static Future<File?> cachedFile(String url) async {
    final known = _known[url];
    if (known != null) return known;
    try {
      final dir = await _directory();
      final file = File('${dir.path}/${fileNameFor(url)}');
      if (await file.exists() && await file.length() > 0) {
        _known[url] = file;
        return file;
      }
      final stable = File('${dir.path}/${stableFileNameFor(url)}');
      if (stable.path != file.path &&
          await stable.exists() &&
          await stable.length() > 0) {
        _known[url] = stable;
        return stable;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _saveStableCopy(String url, File file) async {
    try {
      final dir = await _directory();
      final stable = File('${dir.path}/${stableFileNameFor(url)}');
      if (stable.path == file.path) return;
      await file.copy(stable.path);
    } catch (_) {}
  }

  /// Fichye kach la, telechaje l yon sèl fwa si l poko la.
  /// Plizyè apèl an menm tan pou menm URL la pataje menm telechajman an.
  static Future<File?> fileFor(String url) {
    if (url.isEmpty) return Future.value(null);
    final known = _known[url];
    if (known != null) {
      // Foto konnen an parèt touswit; si se kopi estab la (nouvo
      // ?v=), nouvo foto a telechaje an background epi revizyon
      // an fè l parèt depi l pare, san flash, san « K ».
      unawaited(_refreshIfStale(url, known));
      return Future.value(known);
    }
    return _inFlight.putIfAbsent(url, () async {
      try {
        final onDisk = await cachedFile(url);
        if (onDisk != null) {
          unawaited(_refreshIfStale(url, onDisk));
          return onDisk;
        }
        final file = await _downloadExact(url);
        if (file == null) return null;
        return file;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(url);
      }
    });
  }

  /// Telechaje fichye EGZAK URL la dirèkteman, san pase pa
  /// kopi estab la. Se sa ki kase bouk la: ansyen kòd la te
  /// rele fileFor() ki te remete kopi estab ansyen an, nouvo
  /// foto a pa janm te telechaje.
  static Future<File?> _downloadExact(String url) async {
    final fetchUrl = await R2MediaService.instance.resolve(url);
    if (fetchUrl == null || fetchUrl.isEmpty) return null;
    final dir = await _directory();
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
    _known[url] = file;
    await _saveStableCopy(url, file);
    _evictDecoded(File('${dir.path}/${stableFileNameFor(url)}'));
    _bump(url);
    if (++_downloadsSincePrune >= 40) {
      _downloadsSincePrune = 0;
      unawaited(_prune(dir));
    }
    return file;
  }

  /// Ekri bytes yon foto dirèkteman nan kach la (upload mèt
  /// kont lan): depi sèvè a konfime, nouvo foto a parèt menm
  /// moman an nan akèy, pwofil, statut, san tann telechajman.
  static Future<File?> storeBytes(String url, List<int> bytes) async {
    if (url.isEmpty || bytes.isEmpty) return null;
    try {
      final dir = await _directory();
      final file = File('${dir.path}/${fileNameFor(url)}');
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      _evictDecoded(file);
      await tmp.rename(file.path);
      _known[url] = file;
      await _saveStableCopy(url, file);
      _evictDecoded(File('${dir.path}/${stableFileNameFor(url)}'));
      _bump(url);
      return file;
    } catch (_) {
      return null;
    }
  }

  static final Set<String> _refreshing = {};

  /// Si fichye yo bay la se kopi estab la epi URL egzak la poko
  /// telechaje, telechaje l an background (online sèlman ap
  /// reyisi; offline ansyen foto a rete, okenn erè pa parèt).
  static Future<void> _refreshIfStale(String url, File current) async {
    try {
      final dir = await _directory();
      final exact = File('${dir.path}/${fileNameFor(url)}');
      if (current.path == exact.path) return;
      if (await exact.exists() && await exact.length() > 0) {
        _known[url] = exact;
        _bump(url);
        return;
      }
      if (!_refreshing.add(url)) return;
      try {
        // Telechajman fòse fichye egzak la, san pase pa kopi
        // estab la. Offline li echwe an silans, ansyen foto a
        // rete parèt (gapless), pa « K ».
        await _downloadExact(url);
      } finally {
        _refreshing.remove(url);
      }
    } catch (_) {}
  }

  /// Prechaje yon foto an background (pwochen statut la, elatriye).
  static void warm(String? url) {
    if (url == null || url.isEmpty) return;
    unawaited(fileFor(url));
  }

  static Future<void> _prune(Directory dir) async {
    try {
      final files = <File>[];
      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.tmp')) files.add(entity);
      }
      if (files.length <= maxFiles) return;
      final stats = <(File, DateTime)>[];
      for (final file in files) {
        stats.add((file, (await file.stat()).modified));
      }
      stats.sort((a, b) => a.$2.compareTo(b.$2));
      // Pwoteje avatar aktif yo (lis diskisyon/statut/pwofil):
      // fichye koni an memwa yo ak kopi estab yo pa janm efase
      // nan netwayaj la, sinon foto a vin « K » offline.
      final protected = <String>{
        for (final f in _known.values) f.path,
        for (final url in _known.keys) '${dir.path}/${stableFileNameFor(url)}',
      };
      var excess = files.length - maxFiles;
      for (final (file, _) in stats) {
        if (excess <= 0) break;
        if (protected.contains(file.path)) continue;
        _known.removeWhere((_, f) => f.path == file.path);
        await file.delete().catchError((_) => file);
        excess--;
      }
    } catch (_) {}
  }

  /// Gwosè kach foto a (bytes + kantite fichye) pou paj
  /// « Espas ak done » a. Kopi lokal sèlman.
  static Future<({int bytes, int files})> stats() async {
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
      return (bytes: bytes, files: files);
    } catch (_) {
      return (bytes: 0, files: 0);
    }
  }

  /// Libere espas: efase tout kopi lokal foto yo. Mesaj tèks yo
  /// pa touche; foto yo re-telechaje lè yo parèt ankò (avatar,
  /// bul foto) si yo poko ekspire. San net, avatar yo montre
  /// silwèt la jous koneksyon an retounen.
  static Future<void> clearAll() async {
    try {
      final dir = await _directory();
      await for (final entity in dir.list()) {
        if (entity is File) {
          _evictDecoded(entity);
          await entity.delete().catchError((_) => entity);
        }
      }
      _known.clear();
      revision.value++;
    } catch (_) {}
  }

  /// Pou tès yo sèlman.
  static void resetForTest() {
    _known.clear();
    _urlRevision.clear();
    _inFlight.clear();
    _refreshing.clear();
    _dir = null;
    _downloadsSincePrune = 0;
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
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;

  /// Lajè dekodaj la (px). Si null, yo kalkile l apati width la.
  final int? cacheWidth;
  final Widget? placeholder;
  final Widget? errorWidget;

  @override
  State<CachedNetImage> createState() => _CachedNetImageState();
}

class _CachedNetImageState extends State<CachedNetImage> {
  File? _file;
  bool _failed = false;
  int _seenRevision = 0;

  @override
  void initState() {
    super.initState();
    _file = CachedImageCache.knownFile(widget.url);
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
    final file = CachedImageCache.knownFile(widget.url);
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
    final file = await CachedImageCache.fileFor(url);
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
      errorBuilder: (context, error, stack) => SizedBox(
        width: widget.width,
        height: widget.height,
        child: widget.errorWidget ?? widget.placeholder,
      ),
    );
  }
}
