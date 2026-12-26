import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/game_fx.dart';
import 'package:ken_messenger/game_page.dart';
import 'package:ken_messenger/phone_contacts_service.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:ken_messenger/ui_polish.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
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
    AppSettings.instance.language.value = 'ht';
    GameFx.sound.value = false;
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers.global'),
      (_) async => null,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('xyz.luan/audioplayers'),
      (_) async => null,
    );
    messenger.setMockStreamHandler(
      const EventChannel('xyz.luan/audioplayers.global/events'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'test-publishable-key',
    );
  });

  tearDownAll(() {
    AppSettings.instance.language.value = 'fr';
    GameFx.sound.value = true;
  });

  Future<void> pumpPhone(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 55));
      await tester.pump(const Duration(seconds: 10));
    });
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('Jwèt Zanmi: vedèt, kategori, filtè, deskripsyon korije',
      (tester) async {
    await pumpPhone(
      tester,
      const GamePage(
        dark: false,
        conversationId: 'c1',
        otherId: 'b',
        otherName: 'Zanmi',
        myName: 'Kendy',
      ),
    );
    // Katapilt Kay parèt yon sèl fwa: kat NOUVO a sèlman,
    // pa gen doublon nan lis Aksyon an.
    expect(find.text('Katapilt Kay'), findsOneWidget);
    expect(find.text('NOUVO'), findsOneWidget);
    expect(find.text('Aksyon & Reflèks'), findsOneWidget);
    expect(find.text('Tout'), findsOneWidget);
    // Koup parèt yon sèl fwa: tab la sèlman, pa chip filtè ankò.
    expect(find.text('Koup'), findsOneWidget);
    // Jwèt koup yo pa parèt nan tab Zanmi an.
    expect(find.text('Kesyon kè'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Aliyen 3 X oswa O pou w genyen'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Aliyen 3 X oswa O pou w genyen'), findsOneWidget);
    expect(find.textContaining('Jwe ·'), findsNothing);
  });

  testWidgets('foto Jwèt Zanmi', (tester) async {
    await pumpPhone(
      tester,
      const GamePage(
        dark: false,
        conversationId: 'c1',
        otherId: 'b',
        otherName: 'Zanmi',
        myName: 'Kendy',
      ),
    );
    await expectLater(
        find.byType(GamePage), matchesGoldenFile('goldens/ui-jwet-zanmi.png'));
  });

  testWidgets('foto Jwèt Koup', (tester) async {
    GameFx.sound.value = true;
    await pumpPhone(
      tester,
      const GamePage(
        dark: false,
        conversationId: 'c1',
        otherId: 'b',
        otherName: 'Zanmi',
        myName: 'Kendy',
      ),
    );
    await tester.tap(find.text('Koup').first);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Kesyon kè'), findsWidgets);
    await expectLater(
        find.byType(GamePage), matchesGoldenFile('goldens/ui-jwet-coup.png'));
  });

  testWidgets('Pwofil: seksyon lojik, san doublon, lang Kreyòl',
      (tester) async {
    await pumpPhone(tester, const ProfilePage(dark: false));
    expect(find.text('Pwofil & Vwa'), findsOneWidget);
    expect(find.text('Entwodiksyon vokal (5 s)'), findsOneWidget);
    expect(find.text('Salon vokal'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Konsènan app la'), 300,
        scrollable: find.byType(Scrollable).first);
    expect(find.text('Konfidansyalite'), findsOneWidget);
    expect(find.text('Kòf sekrè'), findsOneWidget);
    expect(find.text('Rezo fèb'), findsOneWidget);
    expect(find.text('Zòn Danje'), findsOneWidget);
  });

  testWidgets('foto Pwofil', (tester) async {
    await pumpPhone(tester, const ProfilePage(dark: false));
    await expectLater(
        find.byType(ProfilePage), matchesGoldenFile('goldens/ui-pwofil.png'));
  });

  testWidgets('Kontak: placeholder kout, kat rasanble, A-Z', (tester) async {
    PhoneContactsService.instance.state.value = const PhoneContactsState(
      permission: PhoneContactsPermission.granted,
      loaded: true,
      entries: [
        PhoneContactEntry(name: 'Ana', phone: '+50900000001'),
        PhoneContactEntry(name: 'Bernard', phone: '+50900000002'),
        PhoneContactEntry(name: 'Clara', phone: '+50900000003'),
        PhoneContactEntry(name: 'David', phone: '+50900000004'),
        PhoneContactEntry(name: 'Elise', phone: '+50900000005'),
        PhoneContactEntry(name: 'Fritz', phone: '+50900000006'),
      ],
    );
    await pumpPhone(tester, const NewChatPage(dark: false));
    expect(find.text('Chèche non oswa nimewo...'), findsOneWidget);
    expect(find.textContaining('Envite sou Ken Messenger'), findsOneWidget);
    expect(find.text('A'), findsWidgets);
    await expectLater(
        find.byType(NewChatPage), matchesGoldenFile('goldens/ui-kontak.png'));
  });

  testWidgets('motion koupe ak disableAnimations', (tester) async {
    await tester.pumpWidget(
      const MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: MaterialApp(home: Scaffold(body: SizedBox())),
      ),
    );
    final context = tester.element(find.byType(Scaffold));
    expect(kenMotionEnabled(context), isFalse);
    expect(kenMotionDuration(context), Duration.zero);
  });
}
