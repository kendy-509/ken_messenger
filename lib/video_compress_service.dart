import 'dart:async';
import 'dart:io';

import 'package:video_compress_next/video_compress_next.dart';

import 'ken_log.dart';

/// Konpresyon videyo sou telefòn lan anvan upload (lòd Kendy
/// 2026-12-21: pwoteje sèvè a). Videyo statut 14 s + diskisyon
/// 15 s: pati a koupe VRÈMAN sou telefòn lan, imaj la redui a
/// 720p maks, debit la limite — yon videyo 20 MB vin anviwon
/// 2-3 MB sou sèvè a, kalite a rete bèl sou telefòn.
///
/// Motè a se Media3 Transformer (AndroidX, ofisyèl Google) via
/// pake video_compress_next: okenn FFmpeg, ti gwosè anplis nan
/// APK a, enkòdaj materyèl telefòn lan menm.
class KenVideoCompressor {
  KenVideoCompressor._();

  /// Kote ki pi kout imaj la: 720p maks, pa janm agrandi.
  static const int maxShortSide = 720;

  /// Debit videyo sib la: 1,4 Mbps. 14 s ≈ 2,45 MB + son
  /// ≈ 0,2 MB = anviwon 2,7 MB. Enkòdè materyèl la ka depase
  /// sib la yon ti kras, li rete nan zòn 2-3 MB a.
  static const int videoBitrate = 1400000;

  /// Anba gwosè sa a, si videyo a deja kout epi san trim,
  /// konpresyon an pa nesesè: fichye a deja lejè, kalite a
  /// rete jan li ye a.
  static const int alreadyLightBytes = 3 * 1024 * 1024;

  /// Limit sous la: avèk konpresyon an, yon gwo videyo ka
  /// antre (li vin piti anvan upload). 100 MB maks sou
  /// telefòn lan pou kopi tanporè a pa ranpli depo a.
  static const int maxSourceBytes = 100 * 1024 * 1024;

  /// Estimasyon gwosè apre konpresyon (videyo + son AAC).
  static int estimateBytes(int durationMs) {
    const audioBitrate = 128000;
    return ((videoBitrate + audioBitrate) * durationMs) ~/ 8000;
  }

  /// Èske videyo a bezwen konpresyon/trim vrèman?
  /// - trim (startMs > 0 oswa sous la pi long pase segman an):
  ///   wi, toujou — pati a dwe koupe vrèman, fichye antye a
  ///   pa dwe monte sou sèvè a.
  /// - san trim epi deja lejè: non.
  static bool needsCompression({
    required int fileBytes,
    required int startMs,
    required int sourceDurationMs,
    required int segmentMs,
  }) {
    if (startMs > 0) return true;
    if (sourceDurationMs > segmentMs + 500) return true;
    return fileBytes > alreadyLightBytes;
  }

  /// Fonksyon konpresyon an ka ranplase nan tès yo.
  /// Retounen chemen fichye konprese a, oswa null si echèk.
  static Future<String?> Function({
    required String sourcePath,
    required String outputPath,
    required int startMs,
    required int segmentMs,
    void Function(double progress)? onProgress,
  })? overrideForTest;

  /// Konprese + koupe pati [startMs, startMs+segmentMs] la.
  ///
  /// Retounen (path, startMs): si konpresyon an reyisi, path la
  /// se nouvo fichye a epi startMs = 0 (pati a deja koupe).
  /// Si li echwe apre yon re-esè, retounen fichye orijinal la
  /// ak startMs orijinal la: ansyen konpòtman an (trim nan
  /// metadone) kontinye mache, mesaj/statut la pa pèdi.
  static Future<({String path, int startMs, bool compressed})> compressTrim({
    required String sourcePath,
    required String outputPath,
    required int startMs,
    required int segmentMs,
    int sourceDurationMs = 0,
    void Function(double progress)? onProgress,
  }) async {
    final source = File(sourcePath);
    int fileBytes = 0;
    try {
      fileBytes = await source.length();
    } catch (_) {}
    if (!needsCompression(
      fileBytes: fileBytes,
      startMs: startMs,
      sourceDurationMs: sourceDurationMs,
      segmentMs: segmentMs,
    )) {
      return (path: sourcePath, startMs: startMs, compressed: false);
    }
    // Re-esè yon fwa: enkòdè a ka okipe pa yon lòt app.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final out = await _runOnce(
          sourcePath: sourcePath,
          outputPath: outputPath,
          startMs: startMs,
          segmentMs: segmentMs,
          onProgress: onProgress,
        );
        if (out != null) {
          final outFile = File(out);
          if (await outFile.exists() && await outFile.length() > 0) {
            return (path: out, startMs: 0, compressed: true);
          }
        }
      } catch (e) {
        logError('video compress attempt', e);
      }
      if (attempt == 0) {
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
    logError('video compress fallback', 'original');
    return (path: sourcePath, startMs: startMs, compressed: false);
  }

  static Future<String?> _runOnce({
    required String sourcePath,
    required String outputPath,
    required int startMs,
    required int segmentMs,
    void Function(double progress)? onProgress,
  }) async {
    final override = overrideForTest;
    if (override != null) {
      return override(
        sourcePath: sourcePath,
        outputPath: outputPath,
        startMs: startMs,
        segmentMs: segmentMs,
        onProgress: onProgress,
      );
    }
    final task = VideoCompressor.compress(
      sourcePath,
      options: CompressOptions(
        maxShortSide: maxShortSide,
        videoBitrate: videoBitrate,
        maxFrameRate: 30,
        includeAudio: true,
        trimStart: Duration(milliseconds: startMs),
        trimEnd: Duration(milliseconds: startMs + segmentMs),
        codec: VideoCodec.h264,
        outputPath: outputPath,
      ),
    );
    final sub = task.progress.listen((p) {
      onProgress?.call(p.clamp(0.0, 1.0));
    });
    try {
      final info = await task.result.timeout(const Duration(minutes: 3));
      onProgress?.call(1.0);
      return info.path;
    } finally {
      await sub.cancel();
    }
  }
}
