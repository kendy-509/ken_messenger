import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/ken_avatar.dart';
import 'package:ken_messenger/offline_media_cache.dart';

// Kach pèmanan foto pwofil + fond background (2026-12-27):
// parèt enstantane nan demaraj la (senkron, dekode), « Libere
// espas » pa janm efase yo, ansyen plas la migre dousman.
const _bluePng =
    'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAeklEQVR4nO3PUQkAIBTAwFfGZMa3hCH8OITBAtxm7fN1wwUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWPHYBmGYxWlLxJbIAAAAASUVORK5CYII=';
const _greenPng =
    'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAeklEQVR4nO3PUQkAIBTAwBfBysaynSH8OITBAtxmnf11wwUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWPHYBSTahLbnvpkAAAAAASUVORK5CYII=';
const _orangePng =
    'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAeUlEQVR4nO3PwQkAIBDAsJvCRZ3en0P4CEKhA6Rz9vq64YIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALGtCCBrSgAS1oQAsa0IIGtKABLWhACxrQgga0oAEtaEALHrt9TCFpOuU8xQAAAABJRU5ErkJggg==';

void main() {
  late Directory dir;
  const avatarUrl = 'https://example.test/avatars/u1/avatar.png?v=111';
  const bgUrl = 'https://example.test/app-backgrounds/home.png?v=5';
  const chatUrl = 'https://example.test/chat/u1/photo.png?v=9';

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fontsDir =
        '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, String file) async {
      final loader = FontLoader(family)
        ..addFont(File('$fontsDir/$file')
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)));
      await loader.load();
    }

    await load('Roboto', 'Roboto-Regular.ttf');
    await load('Roboto', 'Roboto-Bold.ttf');
    await load('MaterialIcons', 'MaterialIcons-Regular.otf');
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('km_kach_pemanen');
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = dir;
  });
  tearDown(() async {
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = null;
    await dir.delete(recursive: true);
  });

  test('pèmanan: relouvri app la = knownFile senkron apre preload',
      () async {
    final stored = await CachedImageCache.storeBytes(
        avatarUrl, base64Decode(_bluePng),
        permanent: true);
    expect(stored, isNotNull);
    expect(stored!.path, contains('/ken_image_cache/permanent/'));

    // Simile relouvri: memwa vid, disk la rete.
    CachedImageCache.resetForTest();
    CachedImageCache.overrideDirectory = dir;
    expect(CachedImageCache.knownFile(avatarUrl, permanent: true), isNull,
        reason: 'anvan preload, endèks la poko chaje');
    await CachedImageCache.preload();
    final known = CachedImageCache.knownFile(avatarUrl, permanent: true);
    expect(known, isNotNull,
        reason: 'premye frame lan dwe jwenn foto a an senkron');
    expect(known!.path, contains('/permanent/'));
    // Nouvo ?v= (foto chanje sou sèvè a): kopi estab la parèt
    // touswit, senkronizasyon an fèt an background.
    final newer = CachedImageCache.knownFile(
        'https://example.test/avatars/u1/avatar.png?v=222',
        permanent: true);
    expect(newer, isNotNull);
  });

  test('Libere espas: foto chat efase, pwofil + fond rete', () async {
    await CachedImageCache.storeBytes(avatarUrl, base64Decode(_bluePng),
        permanent: true);
    await CachedImageCache.storeBytes(bgUrl, base64Decode(_greenPng),
        permanent: true);
    await CachedImageCache.storeBytes(chatUrl, base64Decode(_orangePng));

    final statsBefore = await CachedImageCache.stats();
    expect(statsBefore.files, 2,
        reason:
            'stats « Espas ak done » a konte sèlman sa ki ka efase (foto chat egzak + kopi estab li), pa pwofil/fond pèmanan yo');

    await CachedImageCache.clearAll();
    expect(CachedImageCache.knownFile(chatUrl), isNull);
    expect(CachedImageCache.knownFile(avatarUrl, permanent: true),
        isNotNull);
    expect(
        CachedImageCache.knownFile(bgUrl, permanent: true), isNotNull);
    final statsAfter = await CachedImageCache.stats();
    expect(statsAfter.files, 0);
  });

  test('migrasyon: foto nan ansyen plas la pase nan permanent/',
      () async {
    final legacyDir = Directory('${dir.path}/ken_image_cache');
    await legacyDir.create(recursive: true);
    final legacy = File(
        '${legacyDir.path}/${CachedImageCache.stableFileNameFor(avatarUrl)}');
    await legacy.writeAsBytes(base64Decode(_bluePng));

    await CachedImageCache.preload();
    final known = CachedImageCache.knownFile(avatarUrl, permanent: true);
    expect(known, isNotNull, reason: 'ansyen foto a parèt touswit');
    // Migrasyon an background la fini: kopi pèmanan an la.
    for (var i = 0; i < 50; i++) {
      final migrated = File(
          '${legacyDir.path}/permanent/${CachedImageCache.stableFileNameFor(avatarUrl)}');
      if (await migrated.exists()) {
        await CachedImageCache.clearAll();
        expect(await migrated.exists(), isTrue,
            reason: 'apre migrasyon, Libere espas pa touche l');
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    fail('migrasyon an pa janm fèt');
  });

  test('LRU 250MB + Libere espas: sèlman medya chat/salon efase',
      () async {
    final cache = OfflineMediaCache.instance;
    cache.overrideDirectory = dir;
    addTearDown(() => cache.overrideDirectory = null);
    // Medya chat/salon: 2 videyo + 1 vokal.
    await cache.putBytes('u1', 'video', 'v1', List.filled(100, 1),
        extension: 'mp4');
    await cache.putBytes('u1', 'video', 'v2', List.filled(100, 2),
        extension: 'mp4');
    await cache.putBytes('u1', 'voice', 'a1', List.filled(50, 3),
        extension: 'm4a');
    // Avatar/background plante nan menm pyebwa a (pa dwe janm
    // touche): menm si yon kategori konsa ta parèt, gad la refize.
    for (final kind in ['avatar', 'background']) {
      final d = Directory('${dir.path}/offline_media/u1/$kind');
      await d.create(recursive: true);
      await File('${d.path}/keep.png').writeAsBytes(base64Decode(_bluePng));
    }
    // LRU: limit 150 -> pi ansyen videyo a efase, rès la rete.
    await cache.pruneVideos('u1', maxBytes: 150);
    expect(await cache.cachedFile('u1', 'video', 'v2', extension: 'mp4'),
        isNotNull);
    // Libere espas pa kategori + esè kategori entèdi yo.
    await cache.clearKind('u1', 'video');
    await cache.clearKind('u1', 'voice');
    await cache.clearKind('u1', 'avatar');
    await cache.clearKind('u1', 'background');
    expect(await cache.cachedFile('u1', 'video', 'v2', extension: 'mp4'),
        isNull);
    expect(await cache.cachedFile('u1', 'voice', 'a1', extension: 'm4a'),
        isNull);
    for (final kind in ['avatar', 'background']) {
      expect(
          await File('${dir.path}/offline_media/u1/$kind/keep.png').exists(),
          isTrue,
          reason: '$kind pa janm afekte pa Libere espas / LRU');
    }
  });

  testWidgets('foto Akèy EGZANP: avatar + fond parèt premye frame',
      (tester) async {
    await tester.runAsync(() async {
      await CachedImageCache.storeBytes(avatarUrl, base64Decode(_bluePng),
          permanent: true);
      await CachedImageCache.storeBytes(bgUrl, base64Decode(_greenPng),
          permanent: true);
      // Relouvri: memwa vid, preload + dekodaj anvan premye frame.
      CachedImageCache.resetForTest();
      CachedImageCache.overrideDirectory = dir;
      await CachedImageCache.preload();
      await CachedImageCache.warmDecoded(avatarUrl);
      await CachedImageCache.warmDecoded(bgUrl, decodeWidth: 1440);
    });

    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            const CachedNetImage(
              url: bgUrl,
              fit: BoxFit.cover,
              cacheWidth: 1440,
              permanent: true,
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Ken Messenger',
                        style: TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    const Text('EGZANP — kach pèmanan, premye frame',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 20),
                    for (final name in ['Kolonn', 'Big Mw', 'Kouz'])
                      Card(
                        child: ListTile(
                          leading: const KenAvatar(
                              radius: 24, photoUrl: avatarUrl),
                          title: Text(name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: const Text('Vous : Photo'),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    ));
    // Premye frame lan menm: foto yo la, pa sèk vid, pa silwèt.
    expect(find.byType(Image), findsWidgets);
    expect(find.byIcon(Icons.person_rounded), findsNothing);
    await tester.pump();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/kach-pemanen-akey.png'));
  });
}
