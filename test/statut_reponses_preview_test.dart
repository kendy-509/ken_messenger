import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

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

  testWidgets('fey Reponses statut paret net anndan ekran', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(bottom: 144);
    addTearDown(tester.view.reset);
    const blue = Color(0xFF3B5BFF);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: const Color(0xFF14161C),
        body: Stack(children: [
          const Center(child: Text('PREVIEW • EGZANP',
              style: TextStyle(color: Colors.white54))),
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              constraints: const BoxConstraints(maxHeight: 352),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const SizedBox(height: 10),
                  Container(width: 42, height: 4.5,
                      decoration: BoxDecoration(color: const Color(0xFFD8D8DE),
                          borderRadius: BorderRadius.circular(3))),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
                    child: Row(children: [
                      Container(width: 38, height: 38,
                          decoration: BoxDecoration(
                              color: blue.withValues(alpha: 0.12),
                              shape: BoxShape.circle),
                          child: const Icon(Icons.chat_bubble_rounded,
                              size: 19, color: blue)),
                      const SizedBox(width: 12),
                      const Expanded(child: Text('Réponses',
                          style: TextStyle(fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111114)))),
                      Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                              color: blue.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(14)),
                          child: const Text('0',
                              style: TextStyle(fontSize: 13.5,
                                  fontWeight: FontWeight.w800, color: blue))),
                    ]),
                  ),
                  const Padding(
                    padding: EdgeInsets.fromLTRB(24, 18, 24, 40),
                    child: Text('Aucune réponse pour le moment.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFF5A5A63),
                            fontWeight: FontWeight.w600)),
                  ),
                ]),
              ),
            ),
          ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('Réponses'), findsOneWidget);
    expect(find.text('Aucune réponse pour le moment.'), findsOneWidget);
    final rect = tester.getRect(find.text('Aucune réponse pour le moment.'));
    expect(rect.bottom, lessThan(640 - 48)); // anwo ba navigasyon an
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/statut-reponses-preview.png'));
  });
}
