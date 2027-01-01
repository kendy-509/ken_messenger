import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _loadFonts() async {
  final dir = Directory(
      '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts');
  for (final name in ['Roboto', 'MaterialIcons', 'serif']) {
    final loader = FontLoader(name);
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.contains(name == 'MaterialIcons' ? 'MaterialIcons' : 'Roboto-')) {
        loader.addFont(Future.value(
            ByteData.sublistView(f.readAsBytesSync())));
      }
    }
    await loader.load();
  }
}

void main() {
  setUpAll(() async {
    await _loadFonts();
    AppSettings.instance.language.value = 'fr';
    SharedPreferences.setMockInitialValues({});
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {}
  });

  test('Conditions de service: chan klikab apre Politique, anvan À propos',
      () {
    final src = File('lib/profile_page.dart').readAsStringSync();
    final politique = src.indexOf("'Politique de confidentialité'");
    final conditions = src.indexOf("'Conditions de service'");
    final about = src.indexOf("label: t('about')");
    expect(politique, greaterThan(-1));
    expect(conditions, greaterThan(politique));
    expect(about, greaterThan(conditions));
    expect(src, contains("'Kondisyon sèvis'"));
    expect(src, contains("'Terms of service'"));
    expect(src, contains("'Condiciones de servicio'"));
    expect(
        src,
        contains(
            'https://kendy-509.github.io/ken-messenger/conditions/'));
    expect(src, contains('_openTermsSite(context)'));
  });

  testWidgets('Preview final Support + Conditions de service',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: const ProfilePage(dark: false)));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(
        find.text('Conditions de service'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Politique de confidentialité'), findsOneWidget);
    expect(find.text('Conditions de service'), findsOneWidget);
    await expectLater(find.byType(ProfilePage),
        matchesGoldenFile('goldens/support-conditions-preview.png'));
  });
  testWidgets('Centre aide: sijè fonksyonalite yo parèt, defile nòmal',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: const HelpPage(dark: false)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('Articles populaires'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    // Rechèch la filtre sijè yo.
    await tester.enterText(find.byType(TextField), 'Pin');
    await tester.pump();
    expect(find.textContaining('Pin sur Photo'), findsWidgets);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    await tester.scrollUntilVisible(find.text('Nous contacter'), 400,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Nous contacter'), findsOneWidget);
  });

  testWidgets('Pil Intro byen chita anwo ba navigasyon an, pa koupe',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: Colors.black,
        body: KenHomePhotoView(
          name: 'Kouz',
          urls: const ['a', 'b'],
          introPreview: true,
          imageBuilder: (_) => Container(
            width: 390,
            height: 420,
            color: const Color(0xFF3B0A2A),
            alignment: Alignment.center,
            child: const Text('Tout sak tròp pou ou\nlage l nan min Bondye',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Color(0xFFFF4D4D),
                    fontSize: 30,
                    fontWeight: FontWeight.w900)),
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('1/2'), findsOneWidget);
    final pill = tester.getRect(find.text('0:04 · Intro'));
    // Anba pil la dwe pi wo toujou: anwo zòn navigasyon 48px la
    // ak gwo espas pwòp (72px), pa koupe, san deranje foto a.
    expect(pill.bottom, lessThan(844 - 48 - 60));
    expect(pill.left, greaterThan(0));
  });

  testWidgets('Preview Centre aide + pil Intro', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
        MaterialApp(theme: ThemeData(fontFamily: 'Roboto'), home: const HelpPage(dark: false)));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(HelpPage),
        matchesGoldenFile('goldens/centre-aide-preview.png'));
  });

  testWidgets('Preview pil Intro byen chita', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: const Text('Kouz',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: KenHomePhotoView(
          name: 'Kouz',
          urls: const ['a', 'b'],
          introPreview: true,
          imageBuilder: (_) => Container(
            width: 390,
            height: 420,
            color: const Color(0xFF3B0A2A),
            alignment: Alignment.center,
            child: const Text('Tout sak tròp pou ou\nlage l nan min Bondye',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: Color(0xFFFF4D4D),
                    fontSize: 30,
                    fontWeight: FontWeight.w900)),
          ),
        ),
        bottomNavigationBar: Container(
          height: 48,
          color: const Color(0xFFDDDDDD),
          alignment: Alignment.center,
          child: const Text('Ba navigasyon telefòn lan',
              style: TextStyle(color: Colors.black54, fontSize: 12)),
        ),
      ),
    ));
    await tester.pump();
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/intro-pil-byen-chita-preview.png'));
  });

  testWidgets(
      'Nous contacter antye vizib anwo ba navigasyon an, pa bare, tape louvri Support',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    var contactTaps = 0;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: HelpPage(dark: false, onContact: () => contactTaps++),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(find.text('Nous contacter'), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    // Bouton an antye: anba l anwo zòn navigasyon 48px la ak espas pwòp.
    final button = tester.getRect(find.ancestor(
        of: find.text('Nous contacter'),
        matching: find.byType(FilledButton)));
    expect(button.bottom, lessThanOrEqualTo(844 - 48 - 20));
    expect(button.height, greaterThanOrEqualTo(52));
    // Tèks la santre nan bouton an, lisib nèt.
    final label = tester.getRect(find.text('Nous contacter'));
    expect((label.center.dy - button.center.dy).abs(), lessThan(2));
    // Dènye sijè a pa kache dèyè bouton an: Signaler vizib anwo l.
    expect(find.text('Signaler et bloquer'), findsOneWidget);
    expect(tester.getRect(find.text('Signaler et bloquer')).bottom,
        lessThan(button.top));
    // Tape l: Support la louvri (callback la rele).
    await tester.tap(find.text('Nous contacter'));
    await tester.pump();
    expect(contactTaps, 1);
  });

  testWidgets('Preview Nous contacter byen chita anwo ba navigasyon an',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Stack(children: [
        HelpPage(dark: false, onContact: () {}),
        // Ba navigasyon telefòn lan an overlay anba nèt, jan foto
        // Kendy a ye a: bouton an dwe rete antye anwo l.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 48,
          child: Container(
            color: const Color(0xFFDDDDDD),
            alignment: Alignment.center,
            child: const Text('Ba navigasyon telefòn lan',
                style: TextStyle(color: Colors.black54, fontSize: 12)),
          ),
        ),
      ]),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.scrollUntilVisible(find.text('Nous contacter'), 400,
        scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/nous-contacter-byen-chita-preview.png'));
  });
}
