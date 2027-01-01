import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contacts_page.dart';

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
    await load('serif', 'Roboto-Bold.ttf');
  });
  testWidgets('preview redesign kat profil', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        backgroundColor: const Color(0xFFF3EFFF),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: const [
              Text('PREVIEW • EGZANP',
                  style: TextStyle(color: Colors.black45, fontSize: 12)),
              SizedBox(height: 10),
              KenIdentityCard(
                dark: false,
                name: 'Kendy',
                subtitle: '+509 0000 0000',
                userId: 'user-a',
                profile: {
                  'bio': 'Trader - Investor - Adm ken messenger',
                  'aura_id': 'emeraude',
                  'triptych_urls': [
                    'r2://avatar/a/1.jpg',
                    'r2://avatar/a/2.jpg'
                  ],
                  'birthday_day': 24,
                  'birthday_month': 12,
                },
              ),
              SizedBox(height: 14),
              PersonTile(
                dark: false,
                name: 'Kouz',
                phone: '+509 0000 0000',
                discussionRow: true,
                auraId: 'violet',
                subtitle: 'Bon bagay',
                trailingTime: '6h44',
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/redesign-profil-preview.png'));
  });
}
