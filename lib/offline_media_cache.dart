import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Kach medya offline Ken Messenger: vokal pa mwen + videyo deja
/// gade yo rete sou disk la, mare ak kont lan (user_id +
/// message_id), pou yo jwe 100% san net. Videyo yo gen limit
/// LRU 250 MB (pi ansyen yo efase an premye). Dekoneksyon /
/// chajman kont efase tout kach kont lan nèt.
///
/// SEPARASYON DI (2026-12-27, lòd Kendy): kach sa a gen SÈLMAN
/// kopi lokal medya chat/salon tèks (`voice` + `video`).
/// Foto pwofil/avatar + fond background yo nan kach pèmanan
/// `CachedImageCache` la: Libere espas ak LRU 250 MB la pa
/// janm touche yo, ni mesaj tèks yo. Gad anba a refize nenpòt
/// lòt kategori nan efasman yo.
class OfflineMediaCache {
  OfflineMediaCache._();
  static final OfflineMediaCache instance = OfflineMediaCache._();

  static const int maxVideoBytes = 250 * 1024 * 1024;
  static const String videoNeedsConnectionMessage =
      'Koneksyon nesesè pou premye telechajman videyo sa a';

  /// Dosye a pou tès yo; null = dosye dokiman app la.
  Directory? overrideDirectory;

  String _safe(String value) =>
      value.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');

  Future<Directory> _kindDir(String userId, String kind) async {
    final base = overrideDirectory ?? await getApplicationDocumentsDirectory();
    final dir =
        Directory('${base.path}/offline_media/${_safe(userId)}/${_safe(kind)}');
    await dir.create(recursive: true);
    return dir;
  }

  Future<File> fileFor(
    String userId,
    String kind,
    String messageId, {
    String extension = 'bin',
  }) async {
    final dir = await _kindDir(userId, kind);
    return File('${dir.path}/${_safe(messageId)}.${_safe(extension)}');
  }

  /// Fichye kach la si l egziste epi li pa vid; manyen l (LRU).
  Future<File?> cachedFile(
    String userId,
    String kind,
    String messageId, {
    String extension = 'bin',
  }) async {
    if (userId.isEmpty || messageId.isEmpty) return null;
    try {
      final file = await fileFor(userId, kind, messageId, extension: extension);
      if (await file.exists() && await file.length() > 0) {
        await file.setLastModified(DateTime.now());
        return file;
      }
    } catch (_) {}
    return null;
  }

  Future<File?> putBytes(
    String userId,
    String kind,
    String messageId,
    List<int> bytes, {
    String extension = 'bin',
  }) async {
    if (userId.isEmpty || messageId.isEmpty || bytes.isEmpty) return null;
    try {
      final file = await fileFor(userId, kind, messageId, extension: extension);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(file.path);
      if (kind == 'video') await pruneVideos(userId);
      return file;
    } catch (_) {
      return null;
    }
  }

  Future<File?> putFile(
    String userId,
    String kind,
    String messageId,
    File source, {
    String extension = 'bin',
  }) async {
    if (userId.isEmpty || messageId.isEmpty) return null;
    try {
      if (!await source.exists() || await source.length() == 0) return null;
      final file = await fileFor(userId, kind, messageId, extension: extension);
      if (source.path != file.path) {
        final tmp = File('${file.path}.tmp');
        await source.copy(tmp.path);
        await tmp.rename(file.path);
      }
      await file.setLastModified(DateTime.now());
      if (kind == 'video') await pruneVideos(userId);
      return file;
    } catch (_) {
      return null;
    }
  }

  /// Telechaje yon URL nan kach la (videyo gade / vokal resevwa).
  Future<File?> download(
    String userId,
    String kind,
    String messageId,
    String url, {
    String extension = 'bin',
  }) async {
    final existing =
        await cachedFile(userId, kind, messageId, extension: extension);
    if (existing != null) return existing;
    try {
      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 15);
      try {
        final req = await client.getUrl(Uri.parse(url));
        final res = await req.close().timeout(const Duration(seconds: 60));
        if (res.statusCode != 200) {
          await res.drain<void>();
          return null;
        }
        final file =
            await fileFor(userId, kind, messageId, extension: extension);
        final tmp = File('${file.path}.tmp');
        await res.pipe(tmp.openWrite());
        if (await tmp.length() == 0) {
          await tmp.delete();
          return null;
        }
        await tmp.rename(file.path);
        if (kind == 'video') await pruneVideos(userId);
        return file;
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      return null;
    }
  }

  /// LRU videyo: depase 250 MB, pi ansyen (mtime) yo efase an
  /// premye jous total la retounen anba limit la.
  Future<void> pruneVideos(String userId,
      {int maxBytes = maxVideoBytes}) async {
    try {
      final dir = await _kindDir(userId, 'video');
      final files = <File>[];
      var total = 0;
      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.tmp')) {
          files.add(entity);
          total += await entity.length();
        }
      }
      if (total <= maxBytes) return;
      final stats = <(File, DateTime, int)>[];
      for (final file in files) {
        stats.add((file, await file.lastModified(), await file.length()));
      }
      stats.sort((a, b) => a.$2.compareTo(b.$2));
      for (final (file, _, size) in stats) {
        if (total <= maxBytes) break;
        try {
          await file.delete();
          total -= size;
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// Gwosè kach la pa kategori ('voice', 'video') pou paj
  /// « Espas ak done » a: bytes + kantite fichye, kopi lokal
  /// sèlman. Dosye ki poko egziste = 0, san kreye anyen.
  Future<Map<String, CacheKindStats>> stats(String userId) async {
    final result = <String, CacheKindStats>{};
    for (final kind in const ['voice', 'video']) {
      result[kind] = await _kindStats(userId, kind);
    }
    return result;
  }

  Future<CacheKindStats> _kindStats(String userId, String kind) async {
    if (userId.isEmpty) return const CacheKindStats(bytes: 0, files: 0);
    try {
      final base =
          overrideDirectory ?? await getApplicationDocumentsDirectory();
      final dir = Directory(
          '${base.path}/offline_media/${_safe(userId)}/${_safe(kind)}');
      if (!await dir.exists()) return const CacheKindStats(bytes: 0, files: 0);
      var bytes = 0;
      var files = 0;
      await for (final entity in dir.list()) {
        if (entity is File && !entity.path.endsWith('.tmp')) {
          bytes += await entity.length();
          files++;
        }
      }
      return CacheKindStats(bytes: bytes, files: files);
    } catch (_) {
      return const CacheKindStats(bytes: 0, files: 0);
    }
  }

  /// Libere espas: efase kopi lokal yon sèl kategori ('voice'
  /// oswa 'video') pou kont sa a. Mesaj tèks yo pa janm touche;
  /// medya a re-telechaje lè yo gade l ankò si l poko ekspire.
  Future<void> clearKind(String userId, String kind) async {
    // Gad di: sèlman medya chat/salon (voice/video) ka efase.
    // Avatar/background/tèks pa janm pase isit la.
    if (userId.isEmpty || (kind != 'voice' && kind != 'video')) return;
    try {
      final base =
          overrideDirectory ?? await getApplicationDocumentsDirectory();
      final dir = Directory(
          '${base.path}/offline_media/${_safe(userId)}/${_safe(kind)}');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }

  /// Medya chat ki gen plis pase 30 jou: si kopi lokal la pa la
  /// epi telechajman an echwe, se mesaj ekspire a ki parèt olye
  /// yon erè brit. Kopi ki deja nan kach la rete jwe apre 30
  /// jou — anyen pa efase otomatikman.
  static bool isExpiredMedia(DateTime createdAt, {DateTime? now}) =>
      (now ?? DateTime.now()).difference(createdAt) > const Duration(days: 30);

  /// Dekoneksyon / chajman kont: tout medya kach kont lan efase.
  Future<void> clearUser(String userId) async {
    if (userId.isEmpty) return;
    try {
      final base =
          overrideDirectory ?? await getApplicationDocumentsDirectory();
      final dir = Directory('${base.path}/offline_media/${_safe(userId)}');
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}

/// Gwosè yon kategori kach lokal: bytes + kantite fichye.
class CacheKindStats {
  const CacheKindStats({required this.bytes, required this.files});

  final int bytes;
  final int files;
}

/// Fòma gwosè kach la pou moun lan: « 0 Mo », « 12,4 Mo »,
/// « 1,2 Go ». Anba 0,1 Mo li montre « 0 Mo » (pa gen espas
/// ki vo lapenn libere).
String formatCacheSize(int bytes) {
  if (bytes < 100 * 1024) return '0 Mo';
  final mb = bytes / (1024 * 1024);
  if (mb < 1024) {
    return '${mb.toStringAsFixed(1).replaceAll('.', ',')} Mo';
  }
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(2).replaceAll('.', ',')} Go';
}
