import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/cached_image.dart';

void main() {
  late Directory dir;
  late HttpServer server;
  late String base;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('km_profil_foto');
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = dir;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    base = 'http://127.0.0.1:${server.port}/avatars/u1/avatar.jpg';
    server.listen((req) async {
      req.response.add([9, 9, 9]);
      await req.response.close();
    });
  });
  tearDown(() async {
    await server.close(force: true);
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = null;
    await dir.delete(recursive: true);
  });

  Future<File> seedStable(List<int> bytes) async {
    final cacheDir = Directory('${dir.path}/ken_image_cache');
    await cacheDir.create(recursive: true);
    final stable = File(
      '${cacheDir.path}/${CachedImageCache.stableFileNameFor('$base?v=111')}',
    );
    await stable.writeAsBytes(bytes);
    return stable;
  }

  test('nouvo ?v= online: nouvo foto a telechaje epi ranplase ansyen an',
      () async {
    await seedStable([1, 2, 3]);
    final first = await CachedImageCache.fileFor('$base?v=222');
    // Premye repons lan ka kopi estab la (gapless), men
    // rafrechisman an dwe telechaje fichye egzak la vre.
    expect(first, isNotNull);
    for (var i = 0; i < 50; i++) {
      final known = CachedImageCache.knownFile('$base?v=222');
      if (known != null &&
          known.path.endsWith(
              CachedImageCache.fileNameFor('$base?v=222'))) {
        expect(await known.readAsBytes(), [9, 9, 9]);
        // Kopi estab la mete ajou tou (offline apre).
        final stable = await seedStablePath(dir, base);
        expect(await stable.readAsBytes(), [9, 9, 9]);
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('nouvo foto a pa janm telechaje');
  });

  test('offline: ansyen foto a rete, pa K', () async {
    final stable = await seedStable([1, 2, 3]);
    await server.close(force: true);
    final found = await CachedImageCache.fileFor('$base?v=333');
    expect(found, isNotNull);
    expect(found!.path, stable.path);
    expect(await found.readAsBytes(), [1, 2, 3]);
  });

  test('storeBytes: upload mèt kont lan parèt touswit nan kach la',
      () async {
    await seedStable([1, 2, 3]);
    final revBefore = CachedImageCache.urlRevisionFor('$base?v=444');
    final file = await CachedImageCache.storeBytes('$base?v=444', [7, 7]);
    expect(file, isNotNull);
    expect(await file!.readAsBytes(), [7, 7]);
    expect(CachedImageCache.knownFile('$base?v=444')!.path, file.path);
    expect(CachedImageCache.urlRevisionFor('$base?v=444'),
        greaterThan(revBefore));
    final stable = await seedStablePath(dir, base);
    expect(await stable.readAsBytes(), [7, 7]);
  });
}

Future<File> seedStablePath(Directory dir, String base) async => File(
      '${dir.path}/ken_image_cache/${CachedImageCache.stableFileNameFor('$base?v=111')}',
    );
