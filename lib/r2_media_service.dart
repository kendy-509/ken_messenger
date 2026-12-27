import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Sèvis medya Cloudflare R2 pou Ken Messenger (dual-read).
/// - Nouvo medya yo estoke nan baz la kòm `r2://<kind>/<owner>/<file>`
///   (ak `?v=<timestamp>` pou avatar pou chanjman pwofil la instantané).
/// - Ansyen URL `https://` Supabase yo retounen san chanje (dual-read).
class R2MediaService {
  R2MediaService._();
  static final R2MediaService instance = R2MediaService._();

  static const Duration _cacheTtl = Duration(minutes: 8);

  final Map<String, ({String url, DateTime expiresAt})> _cache = {};
  final Map<String, Future<String?>> _inFlight = {};

  SupabaseClient get _client => Supabase.instance.client;

  static bool isRef(String? value) =>
      value != null && value.startsWith('r2://');

  /// Retire `?v=...` ak `#...` nan yon referans `r2://` pou jwenn kle R2 a.
  static String? keyFromRef(String? ref) {
    if (!isRef(ref)) return null;
    final clean = ref!.substring(5).split('?').first.split('#').first.trim();
    if (clean.isEmpty ||
        clean.startsWith('/') ||
        clean.contains('..') ||
        clean.contains('\\')) {
      return null;
    }
    return clean;
  }

  /// Detèmine MIME type ki nan lis otorize `r2-media` la.
  static String contentTypeForExtension(String ext) {
    switch (ext.toLowerCase().replaceAll('.', '').trim()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'webp':
        return 'image/webp';
      case 'gif':
        return 'image/gif';
      case 'heic':
        return 'image/heic';
      case 'mp4':
        return 'video/mp4';
      case 'mov':
        return 'video/quicktime';
      case 'webm':
        return 'video/webm';
      case 'm4a':
        return 'audio/mp4';
      case 'aac':
        return 'audio/aac';
      case 'mp3':
        return 'audio/mpeg';
      case 'ogg':
        return 'audio/ogg';
      case 'wav':
        return 'audio/wav';
      case 'pdf':
        return 'application/pdf';
      default:
        return 'application/octet-stream';
    }
  }

  void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  void invalidate(String? ref) {
    if (ref == null) return;
    _cache.remove(ref);
  }

  /// Rezoud yon referans medya an URL HTTP pou afichaj/lekti.
  /// Kle kach la kenbe `?v=...` la pou nouvo foto pwofil la parèt touswit.
  Future<String?> resolve(String? ref, {bool forceRefresh = false}) {
    if (ref == null || ref.isEmpty) return Future.value(null);
    if (!isRef(ref)) return Future.value(ref);

    if (!forceRefresh) {
      final hit = _cache[ref];
      if (hit != null && hit.expiresAt.isAfter(DateTime.now())) {
        return Future.value(hit.url);
      }
      final existing = _inFlight[ref];
      if (existing != null) return existing;
    } else {
      _cache.remove(ref);
    }

    final future = _fetchSignedGet(ref).whenComplete(() {
      _inFlight.remove(ref);
    });
    _inFlight[ref] = future;
    return future;
  }

  Future<String?> _fetchSignedGet(String ref) async {
    try {
      final res = await _client.functions
          .invoke('r2-media', body: {'action': 'sign-get', 'ref': ref})
          .timeout(const Duration(seconds: 15));
      if (res.status != 200) return null;
      final data = res.data;
      if (data is Map && data['url'] is String) {
        final url = (data['url'] as String).trim();
        if (url.isNotEmpty) {
          _cache[ref] = (url: url, expiresAt: DateTime.now().add(_cacheTtl));
          return url;
        }
      }
    } catch (_) {}
    return null;
  }

  Future<({String url, String ref})> _signPut({
    required String kind,
    required String key,
    required String contentType,
    required int sizeBytes,
    String? conversationId,
    String? salonId,
  }) async {
    final res = await _client.functions
        .invoke(
          'r2-media',
          body: {
            'action': 'sign-put',
            'kind': kind,
            'key': key,
            'content_type': contentType,
            'size_bytes': sizeBytes,
            if (conversationId != null && conversationId.isNotEmpty)
              'conversation_id': conversationId,
            if (salonId != null && salonId.isNotEmpty) 'salon_id': salonId,
          },
        )
        .timeout(const Duration(seconds: 20));
    final data = res.data;
    if (res.status != 200 || data is! Map || data['url'] is! String) {
      final msg = data is Map ? (data['error'] ?? res.status) : res.status;
      throw StateError('r2 sign-put failed: $msg');
    }
    return (
      url: data['url'] as String,
      ref: (data['ref'] as String?) ?? 'r2://$key',
    );
  }

  Future<String> uploadBytes({
    required String kind,
    required String key,
    required List<int> bytes,
    required String contentType,
    String? conversationId,
    String? salonId,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final ct = contentType.toLowerCase().trim();
    final signed = await _signPut(
      kind: kind,
      key: key,
      contentType: ct,
      sizeBytes: bytes.length,
      conversationId: conversationId,
      salonId: salonId,
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.putUrl(Uri.parse(signed.url));
      req.contentLength = bytes.length;
      req.headers.set('content-type', ct);
      req.headers.set('content-length', bytes.length.toString());
      req.add(bytes);
      final resp = await req.close().timeout(timeout);
      await resp.drain<void>();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('R2 PUT failed (${resp.statusCode})');
      }
    } finally {
      client.close(force: true);
    }
    return signed.ref;
  }

  Future<String> uploadFile({
    required String kind,
    required String key,
    required File file,
    required String contentType,
    String? conversationId,
    String? salonId,
    Duration timeout = const Duration(seconds: 120),
  }) async {
    final ct = contentType.toLowerCase().trim();
    final size = await file.length();
    final signed = await _signPut(
      kind: kind,
      key: key,
      contentType: ct,
      sizeBytes: size,
      conversationId: conversationId,
      salonId: salonId,
    );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await client.putUrl(Uri.parse(signed.url));
      req.contentLength = size;
      req.headers.set('content-type', ct);
      req.headers.set('content-length', size.toString());
      await req.addStream(file.openRead());
      final resp = await req.close().timeout(timeout);
      await resp.drain<void>();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('R2 PUT failed (${resp.statusCode})');
      }
    } finally {
      client.close(force: true);
    }
    return signed.ref;
  }

  Future<void> deleteRef(String? ref) async {
    if (!isRef(ref)) return;
    invalidate(ref);
    try {
      await _client.functions
          .invoke('r2-media', body: {'action': 'delete', 'ref': ref})
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }
}
