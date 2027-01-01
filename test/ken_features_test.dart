import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/ken_features.dart';

void main() {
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

  test('aperçu nouvo kind yo pa janm JSON brit', () {
    expect(kenKindPreview('scratch', '{"v":1,"text":"sekre"}'),
        '✨ Gratter pour voir');
    expect(kenKindPreview('letter', '{"v":1,"text":"bonjou"}'),
        '💌 Lettre qui Respire');
    expect(kenKindPreview('promise', '{"v":1,"title":"M ap vini"}'),
        '🤝 Promesse : M ap vini');
    expect(kenKindPreview('checklist', '{"v":1,"title":"Mache"}'),
        '✅ Liste : Mache');
    expect(kenKindPreview('text', 'bonjou'), isNull);
  });

  testWidgets('foto preview: kat Moments yo + seksyon pwofil vizib',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: const Color(0xFFF3EFFF),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: const [
              Text('PREVIEW • EGZANP',
                  style: TextStyle(color: Colors.black45, fontSize: 12)),
              Text('✨ Moments & plus',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              SizedBox(height: 14),
              Align(
                  alignment: Alignment.centerLeft,
                  child: KenScratchCard(
                      body: '{"v":1,"text":"Ou se solèy mwen ☀️"}',
                      mine: false)),
              SizedBox(height: 14),
              Align(
                  alignment: Alignment.centerRight,
                  child: KenLetterCard(
                      body: '{"v":1,"text":"Mèsi pou tout bagay."}',
                      mine: true)),
              SizedBox(height: 14),
              KenUniverseSection(dark: false, profile: {
                'id': '',
                'bio': 'Fondateur Ken Messenger ✨',
                'aura_id': 'gold',
                'birthday_day': 24,
                'birthday_month': 12,
              }),
            ],
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('✨ Moments & plus'), findsOneWidget);
    expect(find.text('✨ Mon univers'), findsOneWidget);
    expect(find.text('Gérer mon univers'), findsOneWidget);
    expect(find.text('Badges'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/moments-branche-preview.png'));
  });
}
