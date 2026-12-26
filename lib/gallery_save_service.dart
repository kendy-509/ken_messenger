import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'r2_media_service.dart';

/// Sove foto/videyo nan galeri telefòn lan (Kendy 2026-12-26):
/// diskisyon + statut moun yo. Android MediaStore bò natif la
/// (chanal ken_messenger/gallery): API 29+ san pèmisyon laj,
/// ansyen API yo ak WRITE_EXTERNAL_STORAGE maxSdk 28 sèlman.
/// Vue unique yo PA janm sove: pwoteksyon moun ki voye a rete.
enum GallerySaveResult { saved, blockedViewOnce, failed }

class GallerySaveService {
  GallerySaveService._();
  static final GallerySaveService instance = GallerySaveService._();

  static const MethodChannel _channel =
      MethodChannel('ken_messenger/gallery');

  /// Pou tès yo sèlman: ranplase apèl natif la.
  @visibleForTesting
  static Future<String?> Function(Map<String, Object?> args)? channelOverride;

  /// Pou tès yo sèlman: ranplase rechèch fichye a (kach/rezo).
  @visibleForTesting
  static Future<File?> Function({
    String? mediaUrl,
    String? localPath,
    required bool isVideo,
  })? fileOverride;

  /// Non fichye pwòp ak dat la: KenMessenger_20261226_065400.jpg
  static String fileNameFor({
    required bool isVideo,
    String? source,
    DateTime? now,
  }) {
    final d = now ?? DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp = '${d.year}${two(d.month)}${two(d.day)}_'
        '${two(d.hour)}${two(d.minute)}${two(d.second)}';
    var ext = isVideo ? 'mp4' : 'jpg';
    final raw = (source ?? '').split('?').first.toLowerCase();
    for (final candidate in const [
      'jpg',
      'jpeg',
      'png',
      'webp',
      'gif',
      'mp4',
      'mov',
      'webm',
      'mkv',
    ]) {
      if (raw.endsWith('.$candidate')) ext = candidate;
    }
    return 'KenMessenger_$stamp.$ext';
  }

  static String mimeFor(String fileName, {required bool isVideo}) {
    final ext = fileName.split('.').last.toLowerCase();
    return switch (ext) {
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      'mkv' => 'video/x-matroska',
      'mp4' => 'video/mp4',
      _ => isVideo ? 'video/mp4' : 'image/jpeg',
    };
  }

  /// Sove medya a nan galeri a. Vue unique = bloke touswit, san
  /// telechajman. Echèk rezo/fichye = failed, pa fo konfimasyon.
  Future<GallerySaveResult> save({
    String? mediaUrl,
    String? localPath,
    required bool isVideo,
    bool viewOnce = false,
  }) async {
    if (viewOnce) return GallerySaveResult.blockedViewOnce;
    File? tempFile;
    try {
      File? file;
      if (fileOverride != null) {
        file = await fileOverride!(
          mediaUrl: mediaUrl,
          localPath: localPath,
          isVideo: isVideo,
        );
      } else {
        final obtained = await _obtainFile(
          mediaUrl: mediaUrl,
          localPath: localPath,
          isVideo: isVideo,
        );
        file = obtained?.$1;
        if (obtained?.$2 == true) tempFile = file;
      }
      if (file == null || !await file.exists() || await file.length() == 0) {
        return GallerySaveResult.failed;
      }
      final fileName = fileNameFor(
        isVideo: isVideo,
        source: localPath ?? mediaUrl,
      );
      final args = <String, Object?>{
        'path': file.path,
        'fileName': fileName,
        'mimeType': mimeFor(fileName, isVideo: isVideo),
        'isVideo': isVideo,
      };
      var result = await _invokeNative(args);
      if (result == 'permission_needed') {
        // Ansyen Android (API 28-) sèlman: mande pèmisyon an
        // kounya, lè moun lan peze bouton an, epi re-eseye.
        final status = await Permission.storage.request();
        if (status.isGranted) {
          result = await _invokeNative(args);
        }
      }
      return result == 'ok'
          ? GallerySaveResult.saved
          : GallerySaveResult.failed;
    } catch (_) {
      return GallerySaveResult.failed;
    } finally {
      if (tempFile != null) {
        try {
          await tempFile.delete();
        } catch (_) {}
      }
    }
  }

  Future<String?> _invokeNative(Map<String, Object?> args) async {
    if (channelOverride != null) return channelOverride!(args);
    try {
      return await _channel.invokeMethod<String>('save', args);
    } catch (_) {
      return null;
    }
  }

  /// Fichye a: lokal si l la, kach foto a si l la, sinon
  /// telechaje l (R2 resolve) nan yon fichye tanporè.
  Future<(File, bool)?> _obtainFile({
    String? mediaUrl,
    String? localPath,
    required bool isVideo,
  }) async {
    if (localPath != null && localPath.isNotEmpty) {
      final local = File(localPath);
      if (await local.exists() && await local.length() > 0) {
        return (local, false);
      }
    }
    final url = mediaUrl ?? '';
    if (url.isEmpty) return null;
    if (!isVideo) {
      final cached = await CachedImageCache.cachedFile(url);
      if (cached != null) return (cached, false);
      final downloaded = await CachedImageCache.fileFor(url);
      if (downloaded != null) return (downloaded, false);
      return null;
    }
    // Videyo: pa gen kach videyo disk, telechaje l anvan sove.
    final resolved = await R2MediaService.instance.resolve(url) ??
        await R2MediaService.instance.resolve(url, forceRefresh: true);
    if (resolved == null || resolved.isEmpty) return null;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/ken_gallery_tmp');
    if (!await dir.exists()) await dir.create(recursive: true);
    final file = File(
      '${dir.path}/${fileNameFor(isVideo: true, source: url)}',
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(resolved));
      final response =
          await request.close().timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) {
        await response.drain<void>();
        return null;
      }
      final sink = file.openWrite();
      var total = 0;
      await for (final chunk in response) {
        total += chunk.length;
        if (total > 300 * 1024 * 1024) {
          await sink.close();
          await file.delete().catchError((_) => file);
          return null;
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      if (total == 0) {
        await file.delete().catchError((_) => file);
        return null;
      }
      return (file, true);
    } finally {
      client.close(force: true);
    }
  }
}

/// Bouton telechaje a: visualiseur diskisyon + statut. Vue unique
/// = bouton an absan nèt. Konfimasyon nan lang aktif la.
class SaveToGalleryButton extends StatefulWidget {
  const SaveToGalleryButton({
    super.key,
    this.mediaUrl,
    this.localPath,
    required this.isVideo,
    this.viewOnce = false,
    this.color = Colors.white,
    this.onSaveStart,
    this.onSaveEnd,
  });

  final String? mediaUrl;
  final String? localPath;
  final bool isVideo;
  final bool viewOnce;
  final Color color;

  /// Statut: poz pwogrè a pandan sove a, reprann apre.
  final VoidCallback? onSaveStart;
  final VoidCallback? onSaveEnd;

  @override
  State<SaveToGalleryButton> createState() => _SaveToGalleryButtonState();
}

class _SaveToGalleryButtonState extends State<SaveToGalleryButton> {
  bool _busy = false;

  Future<void> _save() async {
    if (_busy) return;
    setState(() => _busy = true);
    widget.onSaveStart?.call();
    final t = AppSettings.instance.t;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final result = await GallerySaveService.instance.save(
        mediaUrl: widget.mediaUrl,
        localPath: widget.localPath,
        isVideo: widget.isVideo,
        viewOnce: widget.viewOnce,
      );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result == GallerySaveResult.saved
                ? t('savedToGallery')
                : t('saveToGalleryFailed'),
          ),
        ),
      );
    } finally {
      widget.onSaveEnd?.call();
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Vue unique: okenn bouton, okenn chemen sove.
    if (widget.viewOnce) return const SizedBox.shrink();
    final t = AppSettings.instance.t;
    return IconButton(
      key: const ValueKey('save-to-gallery'),
      tooltip: t('saveToGallery'),
      onPressed: _busy ? null : _save,
      icon: _busy
          ? SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: widget.color,
              ),
            )
          : Icon(Icons.download_rounded, color: widget.color, size: 26),
    );
  }
}

/// Sove apati meni kenbe-lontan an, ak menm konfimasyon an.
Future<void> saveMediaToGalleryWithFeedback(
  BuildContext context, {
  String? mediaUrl,
  String? localPath,
  required bool isVideo,
  bool viewOnce = false,
}) async {
  final t = AppSettings.instance.t;
  final messenger = ScaffoldMessenger.of(context);
  final result = await GallerySaveService.instance.save(
    mediaUrl: mediaUrl,
    localPath: localPath,
    isVideo: isVideo,
    viewOnce: viewOnce,
  );
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        result == GallerySaveResult.saved
            ? t('savedToGallery')
            : t('saveToGalleryFailed'),
      ),
    ),
  );
}
