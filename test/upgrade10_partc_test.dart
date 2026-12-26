import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/ui_polish.dart';
import 'package:ken_messenger/vag4_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Upgrade 10/10 pati C: design/motion sèlman. Non yo envante.
void main() {
  setUpAll(() async {
    final fontsDir =
        '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, String file) async {
      final loader = FontLoader(family)
        ..addFont(
            File(file).readAsBytes().then((b) => ByteData.sublistView(b)));
      await loader.load();
    }

    await load('Roboto', '$fontsDir/Roboto-Regular.ttf');
    await load('Roboto', '$fontsDir/Roboto-Bold.ttf');
    await load('MaterialIcons', '$fontsDir/MaterialIcons-Regular.otf');
    await load('serif', '/usr/share/fonts/truetype/noto/NotoSerif-Regular.ttf');
    await load('serif', '/usr/share/fonts/truetype/noto/NotoSerif-Bold.ttf');
    AppSettings.instance.language.value = 'fr';
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  tearDown(() => WeakNetworkService.instance.enabled.value = false);

  Future<void> pumpPhone(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 300));
  }

  test('token koulè yo egzak', () {
    expect(KenDesign.accent, const Color(0xFF4361EE));
    expect(KenDesign.accentEnd, const Color(0xFF6366F1));
    expect(KenDesign.callGreen, const Color(0xFF16C47F));
    expect(KenDesign.danger, const Color(0xFFEF4444));
    expect(KenDesign.title(size: 20, color: Colors.black).fontFamily, 'serif');
    expect(KenDesign.body(size: 14, color: Colors.black).fontFamily, 'Roboto');
  });

  testWidgets('Discussions: pa gen bouton Chat, apèl diskre, tape = chat',
      (tester) async {
    var opened = false;
    await pumpPhone(
      tester,
      Scaffold(
        body: PersonTile(
          dark: false,
          discussionRow: true,
          name: 'Mikael T.',
          phone: '',
          subtitle: 'On se voit demain matin',
          trailingTime: '09:41',
          badgeCount: 2,
          onTileTap: () => opened = true,
        ),
      ),
    );
    expect(find.byIcon(Icons.chat_bubble_rounded), findsNothing);
    expect(find.byKey(const ValueKey('discussion-call')), findsOneWidget);
    final callIcon = tester.widget<Icon>(find.byIcon(Icons.call_rounded));
    expect(callIcon.color, KenDesign.callGreen);
    expect(callIcon.size, 21);
    await tester.tap(find.text('Mikael T.'));
    expect(opened, isTrue);
  });

  testWidgets('lis kontak la kenbe bouton Chat la', (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: PersonTile(
          dark: false,
          name: 'Sara L.',
          phone: '',
          subtitle: 'Envoyer un message',
        ),
      ),
    );
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    expect(find.byIcon(Icons.call_rounded), findsOneWidget);
  });

  testWidgets('KenGlass: BackdropFilter blur + bòdi 1px', (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: KenGlass(
          dark: false,
          borderRadius: BorderRadius.all(Radius.circular(36)),
          child: SizedBox(height: 72, width: 300),
        ),
      ),
    );
    expect(find.byType(BackdropFilter), findsOneWidget);
    final container = tester.widget<Container>(
      find.descendant(
        of: find.byType(KenGlass),
        matching: find.byType(Container),
      ),
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.border!.top.width, 1);
  });

  testWidgets('check scale-pop 200ms; disableAnimations koupe l',
      (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(body: KenCheckPop(selected: true)),
    );
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    var switcher = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(switcher.duration, const Duration(milliseconds: 200));
    expect(switcher.switchInCurve, Curves.easeOutBack);

    await tester.pumpWidget(
      const MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Scaffold(body: KenCheckPop(selected: true)),
        ),
      ),
    );
    await tester.pump();
    switcher = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(switcher.duration, Duration.zero);
  });

  testWidgets('Rezo fèb koupe motion an', (tester) async {
    WeakNetworkService.instance.enabled.value = true;
    late bool enabled;
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) {
            enabled = kenMotionEnabled(context);
            return const KenEqualizer();
          },
        ),
      ),
    );
    expect(enabled, isFalse);
    // Equalizer a la, ba vèt yo fiks (pa gen bouk ki bloke pump).
    expect(find.byType(KenEqualizer), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  Widget homeScene() {
    Widget section(String text) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 4,
              height: 15,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [KenDesign.accent, KenDesign.accentEnd],
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              text,
              style: KenDesign.title(
                size: 16,
                color: const Color(0xFF111114),
                weight: FontWeight.w700,
              ),
            ),
          ],
        );
    return Scaffold(
      extendBody: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE8ECFF), Color(0xFFF6F1FF), Colors.white],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 8, 22, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  KenGlass(
                    dark: false,
                    blur: 14,
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: KenDesign.title(
                                  size: 26,
                                  color: const Color(0xFF111114),
                                ),
                                children: const [
                                  TextSpan(text: 'Ken '),
                                  TextSpan(
                                    text: 'Messenger',
                                    style: TextStyle(color: KenDesign.accent),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          for (final icon in [
                            Icons.search_rounded,
                            Icons.headset_mic_rounded,
                          ]) ...[
                            Container(
                              width: 42,
                              height: 42,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(icon, size: 24, color: Colors.black),
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  section('Statut'),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      for (final initial in ['M', 'S', 'J', 'A'])
                        Padding(
                          padding: const EdgeInsets.only(right: 14),
                          child: Column(
                            children: [
                              Container(
                                width: 58,
                                height: 58,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: KenDesign.accent,
                                    width: 2.4,
                                  ),
                                  color: Colors.white,
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  initial,
                                  style: const TextStyle(
                                    fontFamily: KenDesign.sans,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                switch (initial) {
                                  'M' => 'Mikael',
                                  'S' => 'Sara',
                                  'J' => 'Jonas',
                                  _ => 'Anaïs',
                                },
                                style: const TextStyle(
                                  fontFamily: KenDesign.sans,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  section('Discussions'),
                  const SizedBox(height: 8),
                  const PersonTile(
                    dark: false,
                    discussionRow: true,
                    name: 'Mikael T.',
                    phone: '',
                    subtitle: 'On se voit demain matin',
                    trailingTime: '09:41',
                    badgeCount: 2,
                  ),
                  const PersonTile(
                    dark: false,
                    discussionRow: true,
                    name: 'Sara L.',
                    phone: '',
                    subtitle: 'Merci, je regarde ça ce soir',
                    trailingTime: 'Hier',
                  ),
                  const PersonTile(
                    dark: false,
                    discussionRow: true,
                    name: 'Jonas P.',
                    phone: '',
                    subtitle: 'Le salon vocal est ouvert',
                    trailingTime: 'Lun.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
          child: KenGlass(
            dark: false,
            borderRadius: BorderRadius.circular(36),
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  const Expanded(
                    child: Icon(Icons.home_rounded, size: 28),
                  ),
                  Container(
                    width: 168,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: KenDesign.accentGradient,
                      borderRadius: BorderRadius.circular(27),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      '+  Démarrer',
                      style: TextStyle(
                        fontFamily: KenDesign.sans,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const Expanded(
                    child: Icon(
                      Icons.person_outline,
                      size: 28,
                      color: Color(0xFFB9B9C2),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget salonsScene() {
    Widget roomCard(String name, List<String> initials, String meta) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: const Color(0xFF17171B),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const KenEqualizer(size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: KenDesign.title(size: 18, color: Colors.white),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: KenDesign.callGreen.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text(
                    'Actif',
                    style: TextStyle(
                      fontFamily: KenDesign.sans,
                      color: KenDesign.callGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final initial in initials)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: const BoxDecoration(
                        color: Color(0xFF26262E),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        initial,
                        style: const TextStyle(
                          fontFamily: KenDesign.sans,
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    meta,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: KenDesign.sans,
                      color: Colors.white60,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                FilledButton.icon(
                  onPressed: () {},
                  style: FilledButton.styleFrom(
                    backgroundColor: KenDesign.callGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  icon: const Icon(Icons.mic_rounded, size: 17),
                  label: const Text(
                    'Rejoindre',
                    style: TextStyle(
                      fontFamily: KenDesign.sans,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0B0B0D),
        foregroundColor: Colors.white,
        title: Text(
          'Salons vocaux',
          style: KenDesign.title(size: 21, color: Colors.white),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KenDesign.accent,
        foregroundColor: Colors.white,
        onPressed: () {},
        icon: const Icon(Icons.add),
        label: const Text('Créer un salon'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          roomCard(
            'Salon des amis',
            ['M', 'S', 'J'],
            '3 membres · 2 dedans',
          ),
          roomCard(
            'Pause du soir',
            ['A', 'L', 'N', 'R'],
            '4 membres · 3 dedans',
          ),
          const SizedBox(height: 10),
          // Nan salon an: Quitter klè, wouj danje, bò mikwo a.
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFF17171B),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: KenDesign.callGreen.withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const KenEqualizer(size: 34),
                    const SizedBox(width: 10),
                    Text(
                      'Vous êtes dans le salon',
                      style: KenDesign.title(size: 17, color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: OutlinedButton.icon(
                          onPressed: () {},
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(Icons.mic_rounded),
                          label: const Text(
                            'Couper le micro',
                            style: TextStyle(fontFamily: KenDesign.sans),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SizedBox(
                        height: 56,
                        child: ElevatedButton.icon(
                          key: const ValueKey('room-quitter'),
                          onPressed: () {},
                          style: ElevatedButton.styleFrom(
                            backgroundColor: KenDesign.danger,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                          icon: const Icon(
                            Icons.call_end_rounded,
                            size: 22,
                          ),
                          label: const Text(
                            'Quitter',
                            style: TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  testWidgets('foto Home Discussions', (tester) async {
    await pumpPhone(tester, homeScene());
    expect(find.byIcon(Icons.chat_bubble_rounded), findsNothing);
    expect(find.byKey(const ValueKey('discussion-call')), findsNWidgets(3));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/upgrade10-3-home-discussions.png'),
    );
  });

  testWidgets('foto Salons vocaux', (tester) async {
    await pumpPhone(tester, salonsScene());
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Rejoindre'), findsNWidgets(2));
    expect(find.text('Quitter'), findsOneWidget);
    expect(find.byKey(const ValueKey('room-quitter')), findsOneWidget);
    expect(find.byType(KenEqualizer), findsNWidgets(3));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/upgrade10-3-salons-vocaux.png'),
    );
    // Koupe bouk equalizer a pou tès la fini pwòp.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
