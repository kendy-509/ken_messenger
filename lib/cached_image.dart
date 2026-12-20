import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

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
  static final Map<String, Future<File?>> _inFlight = {};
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
    } catch (_) {}
    return null;
  }

  /// Fichye kach la, telechaje l yon sèl fwa si l poko la.
  /// Plizyè apèl an menm tan pou menm URL la pataje menm telechajman an.
  static Future<File?> fileFor(String url) {
    if (url.isEmpty) return Future.value(null);
    final known = _known[url];
    if (known != null) return Future.value(known);
    return _inFlight.putIfAbsent(url, () async {
      try {
        final onDisk = await cachedFile(url);
        if (onDisk != null) return onDisk;
        final dir = await _directory();
        final file = File('${dir.path}/${fileNameFor(url)}');
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 15);
        try {
          final request = await client.getUrl(Uri.parse(url));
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
          await tmp.rename(file.path);
        } finally {
          client.close(force: true);
        }
        _known[url] = file;
        if (++_downloadsSincePrune >= 40) {
          _downloadsSincePrune = 0;
          unawaited(_prune(dir));
        }
        return file;
      } catch (_) {
        return null;
      } finally {
        _inFlight.remove(url);
      }
    });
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
      for (final (file, _) in stats.take(files.length - maxFiles)) {
        _known.removeWhere((_, f) => f.path == file.path);
        await file.delete().catchError((_) => file);
      }
    } catch (_) {}
  }

  /// Pou tès yo sèlman.
  static void resetForTest() {
    _known.clear();
    _inFlight.clear();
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

  @override
  void initState() {
    super.initState();
    _file = CachedImageCache.knownFile(widget.url);
    _load();
  }

  @override
  void didUpdateWidget(CachedNetImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      // Gapless: ansyen foto a rete jous nouvo a pare.
      _failed = false;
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
