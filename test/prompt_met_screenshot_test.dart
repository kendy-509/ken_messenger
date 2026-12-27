import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/home_badge_logic.dart';
import 'package:ken_messenger/ken_avatar.dart';
import 'package:ken_messenger/salon_service.dart';
import 'package:ken_messenger/salon_text_page.dart';
import 'package:ken_messenger/salons_page.dart';
import 'package:ken_messenger/storage_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _shot(WidgetTester tester, Widget child, String name) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    home: child,
  ));
  await tester.pump(const Duration(milliseconds: 600));
  await expectLater(
      find.byType(MaterialApp), matchesGoldenFile('goldens/$name.png'));
}

Widget _badge(String label) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
          color: const Color(0xFFE53935),
          borderRadius: BorderRadius.circular(10)),
      child: Text(label,
          style: const TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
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
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {}
    AppSettings.instance.language.value = 'fr';
  });

  testWidgets('screenshot Espas ak done', (tester) async {
    await _shot(tester, const StoragePage(dark: false), 'prompt-met-espas');
  });

  testWidgets('screenshot Salons Vokal', (tester) async {
    await _shot(tester, const SalonsPage(), 'prompt-met-salons-vokal');
  });

  testWidgets('screenshot Salons Teks', (tester) async {
    await _shot(
        tester, const SalonsPage(initialTab: 1), 'prompt-met-salons-teks');
  });

  testWidgets('screenshot Nouveau salon teks', (tester) async {
    await _shot(
        tester, const CreateSalonTextPage(), 'prompt-met-nouveau-salon');
  });

  testWidgets('screenshot anndan Salon Teks', (tester) async {
    final salon = Salon(
      id: 'egzanp',
      name: 'Fanmi Ken',
      createdBy: 'me',
      createdAt: DateTime(2026, 12, 27),
      memberCount: 3,
      myRole: 'admin',
    );
    await _shot(tester, SalonTextPage(salon: salon), 'prompt-met-salon-teks');
  });

  testWidgets('screenshot Akey pwop + badj 10/8 EGZANP', (tester) async {
    Widget tabBar(int conv) => Container(
          margin: const EdgeInsets.all(16),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(32),
              boxShadow: const [
                BoxShadow(color: Colors.black12, blurRadius: 18)
              ]),
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Stack(clipBehavior: Clip.none, children: [
              const Icon(Icons.home_rounded, size: 30),
              Positioned(
                  right: -14, top: -8, child: _badge(badgeLabel(conv)!)),
            ]),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 34, vertical: 12),
              decoration: BoxDecoration(
                  color: const Color(0xFF4361EE),
                  borderRadius: BorderRadius.circular(24)),
              child: const Text('+ Démarrer',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            Stack(clipBehavior: Clip.none, children: [
              const Icon(Icons.person_outline_rounded, size: 30),
              Positioned(right: -10, top: -8, child: _badge('2')),
            ]),
          ]),
        );
    await _shot(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFFDCE9F7),
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Discussions',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            ),
            for (final n in ['Kolonn', 'Kouz', 'Bernard'])
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24)),
                child: Row(children: [
                  const KenAvatar(photoUrl: null, radius: 26),
                  const SizedBox(width: 12),
                  Text(n,
                      style: const TextStyle(
                          fontSize: 17, fontWeight: FontWeight.w800)),
                ]),
              ),
            const Spacer(),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                  'EGZANP: 10 konvèsasyon poko li, apre louvri 2 li vin 8. Akèy la rete pwòp, san bouton Libere espas.',
                  style: TextStyle(fontSize: 14)),
            ),
            tabBar(10),
            tabBar(8),
          ]),
        ),
      ),
      'prompt-met-ake-badj',
    );
  });

  testWidgets('screenshot Pwofil badj Salons EGZANP', (tester) async {
    await _shot(
      tester,
      Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text('Profil',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            ),
            ListTile(
              leading: const Icon(Icons.forum_rounded),
              title: const Text('Salons'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                _badge('2'),
                const SizedBox(width: 8),
                Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                        color: Color(0xFF00C853), shape: BoxShape.circle)),
                const Icon(Icons.chevron_right_rounded),
              ]),
            ),
            const ListTile(
              leading: Icon(Icons.storage_rounded),
              title: Text('Préférences → Espas ak done'),
              trailing: Icon(Icons.chevron_right_rounded),
            ),
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                  'EGZANP: 2 salon tèks poko li + pwen vèt salon vokal aktif.',
                  style: TextStyle(fontSize: 14)),
            ),
          ]),
        ),
      ),
      'prompt-met-pwofil-badj',
    );
  });
}
