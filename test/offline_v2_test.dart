import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/contact_display.dart';

void main() {
  test('aperçu a pa janm ba gri, ni online ni offline', () {
    expect(shouldMaskPreview(synced: false, refreshFailed: false), isFalse);
    expect(shouldMaskPreview(synced: false, refreshFailed: true), isFalse);
    expect(shouldMaskPreview(synced: true, refreshFailed: false), isFalse);
  });

  test('foto pwofil: kopi estab la rete lè ?v= a chanje (offline)',
      () async {
    final dir = await Directory.systemTemp.createTemp('km_img_test');
    addTearDown(() async {
      CachedImageCache.resetForTest();
      CachedImageCache.overrideDirectory = null;
      await dir.delete(recursive: true);
    });
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = dir;
    const base =
        'https://example.supabase.co/storage/v1/object/public/avatars/u1/avatar.jpg';
    // Ansyen foto a sou disk la (kopi estab la).
    final cacheDir = Directory('${dir.path}/ken_image_cache');
    await cacheDir.create(recursive: true);
    final stable = File(
      '${cacheDir.path}/${CachedImageCache.stableFileNameFor('$base?v=111')}',
    );
    await stable.writeAsBytes([1, 2, 3]);
    // Nouvo URL la (?v=222) poko telechaje, offline: ansyen
    // foto a dwe parèt, pa lèt « K » a.
    final found = await CachedImageCache.cachedFile('$base?v=222');
    expect(found, isNotNull);
    expect(found!.path, stable.path);
    expect(await found.readAsBytes(), [1, 2, 3]);
  });
}
