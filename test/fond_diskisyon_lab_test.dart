import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';

/// Laboratwa koreksyon fond diskisyon an (2027-01-01).
/// Bug la: ansyen `chat_settings.wallpaper` (defò) te ekri sou
/// fond pataje a (`conversation_wallpapers`, preset chwazi a)
/// an dènye chak antre. Koreksyon an: LEKTI sèlman — fond
/// pataje a pa touche (stream/set entak), priyorite lekti a
/// pataje > pèsonèl > kach > defò, gad anti-overwrite nan paj
/// la, miwa pèsonèl la, foto galri `r2://` li nòmal.
Future<void> _loadFonts() async {
  final dir = Directory(
      '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts');
  for (final name in ['Roboto', 'MaterialIcons']) {
    final loader = FontLoader(name);
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.contains(name == 'MaterialIcons' ? 'MaterialIcons' : 'Roboto-')) {
        loader.addFont(
            Future.value(ByteData.sublistView(f.readAsBytesSync())));
      }
    }
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  group('resolveWallpaper: priyorite lekti a', () {
    test('bug la repwodui epi korije: pataje a genyen sou defò pèsonèl la',
        () {
      expect(
        ChatService.resolveWallpaper(
            shared: 'preset:blue', personal: 'default', cached: 'default'),
        'preset:blue',
      );
    });

    test('tout 20 preset yo: pataje a rete, antre-soti-antre', () {
      expect(wallpaperPresets.length, 20);
      for (final preset in wallpaperPresets) {
        final chosen = 'preset:${preset.key}';
        // Antre 1, soti, antre 2: menm lekti a chak fwa.
        for (var entry = 0; entry < 3; entry++) {
          expect(
            ChatService.resolveWallpaper(
                shared: chosen, personal: 'default', cached: 'default'),
            chosen,
            reason: 'preset ${preset.key} antre $entry',
          );
        }
      }
    });

    test('defò eksplisit pataje a genyen tou (chwa moun lan)', () {
      expect(
        ChatService.resolveWallpaper(
            shared: 'preset:default', personal: 'preset:rose'),
        'preset:default',
      );
    });

    test('siyal fèb / pa gen liy pataje: pèsonèl, apre kach, apre defò',
        () {
      expect(
          ChatService.resolveWallpaper(
              shared: null, personal: 'preset:rose', cached: 'preset:blue'),
          'preset:rose');
      expect(
          ChatService.resolveWallpaper(
              shared: null, personal: null, cached: 'preset:blue'),
          'preset:blue');
      expect(ChatService.resolveWallpaper(), 'default');
      expect(
          ChatService.resolveWallpaper(shared: '', personal: '', cached: ''),
          'default');
    });

    test('foto pataje a genyen sou ansyen preset pèsonèl la', () {
      expect(
        ChatService.resolveWallpaper(
            shared: 'r2://chat/u1/bg.jpg', personal: 'preset:blue'),
        'r2://chat/u1/bg.jpg',
      );
    });
  });

  group('isWallpaperPhoto: lekti foto a', () {
    test('http ansyen + r2 nouvo = foto; preset/defò = pa foto', () {
      expect(isWallpaperPhoto('https://example.com/bg.jpg'), isTrue);
      expect(isWallpaperPhoto('r2://chat/u1/bg.jpg'), isTrue);
      expect(isWallpaperPhoto('preset:blue'), isFalse);
      expect(isWallpaperPhoto('default'), isFalse);
      // Dekorasyon an pa kouvri foto a (CachedNetImage rann li).
      expect(wallpaperDecoration('r2://chat/u1/bg.jpg', false).gradient,
          isNull);
      expect(wallpaperDecoration('preset:blue', false).gradient, isNotNull);
    });
  });

  group('sous la: fond pataje a pa touche, lekti a korije', () {
    final svc = File('lib/chat_service.dart').readAsStringSync();
    final page = File('lib/chat_page.dart').readAsStringSync();

    test('stream pataje a entak: fetch + realtime conversation_wallpapers',
        () {
      expect(svc, contains('Stream<String> sharedWallpaperStream'));
      expect(svc, contains("table: 'conversation_wallpapers'"));
      expect(svc, contains('Future<bool> setSharedWallpaper'));
    });

    test('chatOpenSettings li pataje a an paralèl epi rezoud priyorite a',
        () {
      final start = svc.indexOf('chatOpenSettings(String conversationId');
      final body = svc.substring(start, start + 2600);
      expect(body, contains("from('conversation_wallpapers')"));
      expect(body, contains('resolveWallpaper('));
      expect(body, contains('shared: results[3]'));
    });

    test('paj la: gad anti-overwrite + miwa pèsonèl la', () {
      expect(page, contains('_sharedWallpaperReceived = true'));
      expect(page, contains('if (!_sharedWallpaperReceived)'));
      expect(page, contains("logError('wallpaperMirror', e)"));
    });

    test('picker fond la: chak preset + galri klikab, pa bouton mò', () {
      expect(page, contains("await _applyWallpaper('preset:\${preset.key}')"));
      expect(page, contains('ImageSource.gallery'));
      expect(page, contains('_showWallpaperPicker()'));
    });
  });

  testWidgets(
      'Preview fond: antre-soti-antre rete preset la, picker a mache, '
      'tab bar pa bouche composer a', (tester) async {
    tester.view.physicalSize = const Size(780, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Eta simule a: moun lan chwazi preset ble a (pataje),
    // ansyen liy pèsonèl la rete 'default' (bug la).
    var shared = 'preset:blue';
    const personal = 'default';

    Widget phone(String title) {
      // Chak antre: lekti a rezoud priyorite a (koreksyon an).
      final wallpaper = ChatService.resolveWallpaper(
          shared: shared, personal: personal, cached: 'default');
      return Expanded(
        child: Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFFD8DCE6)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                color: Colors.white,
                child: Row(children: [
                  const CircleAvatar(
                      radius: 16,
                      backgroundColor: Color(0xFF2563EB),
                      child: Icon(Icons.person,
                          color: Colors.white, size: 18)),
                  const SizedBox(width: 10),
                  Text(title,
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 15)),
                ]),
              ),
              Expanded(
                child: DecoratedBox(
                  decoration: wallpaperDecoration(wallpaper, false),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _bubble('Fond ble a chwazi', false),
                        const SizedBox(height: 8),
                        Align(
                            alignment: Alignment.centerRight,
                            child: _bubble('Li rete apre soti-antre', true)),
                        const Spacer(),
                        Text('Fond: $wallpaper',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
              // Composer an anwo tab bar flotant la, pa bouche.
              Container(
                key: ValueKey('composer-$title'),
                margin: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24)),
                child: const Row(children: [
                  Expanded(child: Text('Écrire...')),
                  Icon(Icons.mic_rounded, color: Color(0xFF2563EB)),
                ]),
              ),
              // Tab bar flotant la + SafeArea anba simule (48px).
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 2, 24, 48),
                child: Container(
                  key: ValueKey('tabbar-$title'),
                  height: 56,
                  decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(28)),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      Icon(Icons.home_rounded, color: Colors.white),
                      Icon(Icons.chat_bubble_rounded, color: Colors.white),
                      Icon(Icons.person_rounded, color: Colors.white),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFF3F4F6),
        body: SafeArea(
          child: Column(children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
              child: Text(
                  'Fond diskisyon: antre, soti, antre, preset la rete',
                  style:
                      TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            ),
            Expanded(
                child: Row(children: [
              phone('Antre 1'),
              phone('Soti, antre ankò'),
            ])),
          ]),
        ),
      ),
    ));
    await tester.pump();

    // Toude antre yo montre preset ble a, pa defò a.
    expect(find.text('Fond: preset:blue'), findsNWidgets(2));
    expect(find.text('Fond: default'), findsNothing);

    // Tab bar la pa bouche composer a: composer a nèt anwo li.
    for (final title in ['Antre 1', 'Soti, antre ankò']) {
      final composer =
          tester.getRect(find.byKey(ValueKey('composer-$title')));
      final tabbar = tester.getRect(find.byKey(ValueKey('tabbar-$title')));
      expect(composer.bottom, lessThanOrEqualTo(tabbar.top),
          reason: 'tab bar bouche composer a ($title)');
    }

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/fond-diskisyon-preview.png'),
    );

    // Picker a pa mò: chwazi yon lòt preset, lekti a swiv touswit.
    shared = 'preset:rose';
    expect(
        ChatService.resolveWallpaper(shared: shared, personal: personal),
        'preset:rose');
  });
}

Widget _bubble(String text, bool mine) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? const Color(0xFF111827) : Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Text(text,
          style: TextStyle(color: mine ? Colors.white : Colors.black87)),
    );
