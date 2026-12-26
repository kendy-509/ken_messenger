import 'dart:io';

// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/auth_service.dart';
import 'package:ken_messenger/capsule_widgets.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:ken_messenger/vag4_service.dart';
import 'package:ken_messenger/vag4_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Fo platfòm audio pou tès yo: IntroPill la kreye yon AudioPlayer,
/// san sa kanal evènman pa jwè a bay MissingPluginException nan tès.
class _FakeAudioplayersPlatform extends AudioplayersPlatformInterface {
  @override
  Stream<AudioEvent> getEventStream(String playerId) =>
      const Stream<AudioEvent>.empty();

  @override
  Future<int?> getDuration(String playerId) async => null;

  @override
  Future<int?> getCurrentPosition(String playerId) async => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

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
    // Tit serif yo (Upgrade 10/10 pati C): chaje Noto Serif sistèm lan
    // si l la, sinon golden yo ta montre ba nwa olye tit la.
    for (final f in [
      '/usr/share/fonts/truetype/noto/NotoSerif-Regular.ttf',
      '/usr/share/fonts/truetype/noto/NotoSerif-Bold.ttf',
    ]) {
      if (File(f).existsSync()) {
        final loader = FontLoader('serif')
          ..addFont(
              File(f).readAsBytes().then((b) => ByteData.sublistView(b)));
        await loader.load();
      }
    }
    AppSettings.instance.language.value = 'ht';
    AudioplayersPlatformInterface.instance = _FakeAudioplayersPlatform();
    SharedPreferences.setMockInitialValues({});
    Vag4Prefs.instance.overrideDirectory =
        await Directory.systemTemp.createTemp('ken_vag4_test');
    await ContactSoundService.instance.load();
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
    messenger.setMockStreamHandler(
      const EventChannel('com.llfbandit.app_links/events'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {
      // Deja inisyalize pa yon lòt fichye tès nan menm pwosesis la.
    }
  });

  tearDownAll(() {
    AppSettings.instance.language.value = 'fr';
  });

  Future<void> pumpPhone(WidgetTester tester, Widget home,
      {bool darkTheme = false, double bottomNavPadding = 0}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    // Simule ba navigasyon telefòn nan (ba Android anba ekran an).
    tester.view.viewPadding = FakeViewPadding(bottom: bottomNavPadding);
    tester.view.padding = FakeViewPadding(bottom: bottomNavPadding);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        fontFamily: 'Roboto',
        brightness: darkTheme ? Brightness.dark : Brightness.light,
      ),
      // Lè n simule ba navigasyon an, nou desine l anlè app la
      // tankou vrè ba Android la, pou foto a montre bouton an
      // byen anlè l.
      builder: bottomNavPadding <= 0
          ? null
          : (context, child) => Stack(
                children: [
                  if (child != null) child,
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: bottomNavPadding,
                    child: const ColoredBox(
                      color: Colors.black,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(Icons.arrow_back_ios_new_rounded,
                              color: Colors.white70, size: 18),
                          Icon(Icons.circle_outlined,
                              color: Colors.white70, size: 20),
                          Icon(Icons.crop_square_rounded,
                              color: Colors.white70, size: 20),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 350));
  }

  testWidgets('Konpoze: Apèl prensipal, Videyo/Mesaj segondè', (tester) async {
    await pumpPhone(tester, const DialerPage(dark: false));
    expect(find.text('Konpoze yon nimewo'), findsOneWidget);
    expect(find.text('Apèl'), findsOneWidget);
    expect(find.text('Videyo'), findsOneWidget);
    expect(find.text('Mesaj'), findsOneWidget);
    final callWidth = tester.getSize(find.text('Apèl')).width;
    final videoWidth = tester.getSize(find.text('Videyo')).width;
    expect(callWidth, greaterThan(0));
    expect(videoWidth, greaterThan(0));
    // Bouton Apèl la pi laj pase bouton Videyo a (yerachi a).
    final callButton = find.ancestor(
        of: find.text('Apèl'), matching: find.byType(FilledButton));
    final videoButton = find.ancestor(
        of: find.text('Videyo'), matching: find.byType(FilledButton));
    expect(tester.getSize(callButton).width,
        greaterThan(tester.getSize(videoButton).width * 1.5));
    await expectLater(find.byType(DialerPage),
        matchesGoldenFile('goldens/ui-konpoze-nimewo.png'));
  });

  testWidgets('Nouvo kontak: kat eksplikasyon an la', (tester) async {
    await pumpPhone(tester, const NewContactPage(dark: false));
    expect(find.text('Nouvo kontak'), findsOneWidget);
    expect(find.text('Kijan li mache'), findsOneWidget);
    expect(find.textContaining('envite l sou WhatsApp'), findsOneWidget);
    await expectLater(find.byType(NewContactPage),
        matchesGoldenFile('goldens/ui-nouvo-kontak.png'));
  });

  testWidgets('Konfidansyalite: lang inifye, kat rasanble', (tester) async {
    await pumpPhone(tester, const PrivacySettingsPage(dark: false));
    expect(find.text('Konfidansyalite'), findsOneWidget);
    expect(find.text('Kache « anliy »'), findsOneWidget);
    expect(find.textContaining('en ligne'), findsNothing);
    expect(find.textContaining('sove sou kont ou'), findsOneWidget);
    await expectLater(find.byType(PrivacySettingsPage),
        matchesGoldenFile('goldens/ui-konfidansyalite.png'));
  });

  testWidgets('Pwofil kontak: eta poko anrejistre', (tester) async {
    await pumpPhone(
      tester,
      const PersonProfilePage(
        dark: false,
        name: 'Zanmi Tès',
        phone: '+50900000001',
      ),
    );
    expect(find.text('Zanmi Tès'), findsWidgets);
    expect(find.text('+50900000001'), findsOneWidget);
    expect(find.text('Anrejistre kontak sa a'), findsOneWidget);
    await expectLater(find.byType(PersonProfilePage),
        matchesGoldenFile('goldens/ui-pwofil-kontak.png'));
  });

  testWidgets('Pwofil kontak anrejistre: Modifye, Siprime, Siyale',
      (tester) async {
    // Kontak ANREJISTRE fo: menm eta Kendy wè lè l klike nan
    // konvèsasyon an sou yon moun li deja anrejistre.
    AuthService.instance.debugSeedSavedContactForTest(
      phone: '+50900000001',
      name: 'Zanmi Tès',
      profileId: 'b',
    );
    addTearDown(AuthService.instance.debugClearSavedContactsForTest);
    await pumpPhone(
      tester,
      const PersonProfilePage(
        dark: false,
        name: 'Zanmi Tès',
        phone: '+50900000001',
        calleeId: 'b',
      ),
    );
    expect(find.text('Zanmi Tès'), findsWidgets);
    expect(find.text('+50900000001'), findsOneWidget);
    expect(find.text('Mesaj'), findsOneWidget);
    expect(find.text('Apèl'), findsOneWidget);
    expect(find.text('Videyo'), findsOneWidget);
    expect(find.text('Modifye non an'), findsOneWidget);
    expect(find.text('Anrejistre kontak sa a'), findsNothing);
    expect(find.text('Zòn Danje'), findsNothing);
    expect(find.text('Opsyon'), findsOneWidget);
    expect(find.text('Siprime kontak la'), findsOneWidget);
    expect(find.text('Siyale'), findsOneWidget);
    await expectLater(find.byType(PersonProfilePage),
        matchesGoldenFile('goldens/ui-pwofil-kontak-anrejistre.png'));
  });

  testWidgets('Son notifikasyon: tout an kreyòl', (tester) async {
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showContactSoundSheet(
                context,
                contactId: 'b',
                contactName: 'Zanmi Tès',
              ),
              child: const Text('Louvri'),
            ),
          ),
        ),
      ),
      darkTheme: true,
    );
    await tester.tap(find.text('Louvri'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Son notifikasyon'), findsOneWidget);
    expect(find.text('Chwazi son pou Zanmi Tès.'), findsOneWidget);
    expect(find.text('Pa defò'), findsOneWidget);
    expect(find.text('Klòch'), findsOneWidget);
    expect(find.text('Silansye'), findsOneWidget);
    expect(find.textContaining('Son de notification'), findsNothing);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/ui-son-notifikasyon.png'));
  });

  testWidgets('Kapsil Tan: bouton an vizib nèt, lè a an kreyòl',
      (tester) async {
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showCapsuleSheet(
                context,
                conversationId: 'c1',
                onSend: (_) async {},
              ),
              child: const Text('Louvri'),
            ),
          ),
        ),
      ),
      darkTheme: true,
      // Ba navigasyon telefòn nan simule: 48 anba ekran an.
      bottomNavPadding: 48,
    );
    await tester.tap(find.text('Louvri'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Kapsil Tan'), findsOneWidget);
    final send = find.text('Voye kapsil la');
    expect(send, findsOneWidget);
    // Bouton an pa koupe epi li respekte ba navigasyon telefòn
    // nan: li nèt anlè ba a (915 - 48) ak omwen 20 espas klè.
    final sendButton =
        find.ancestor(of: send, matching: find.byType(ElevatedButton));
    final rect = tester.getRect(sendButton);
    expect(rect.bottom, lessThanOrEqualTo(915 - 48 - 20 + 0.5));
    expect(915 - 48 - rect.bottom, greaterThanOrEqualTo(19.5));
    expect(rect.top, greaterThan(0));
    // 3 etap klè + enfòmasyon anba chak chwa + rezime an fraz.
    expect(find.text('Ekri mesaj la'), findsOneWidget);
    expect(find.text('Chwazi ki lè li louvri'), findsOneWidget);
    expect(find.text('Verifye epi voye'), findsOneWidget);
    expect(find.textContaining('wè l kadnase'), findsOneWidget);
    expect(find.textContaining('pa parèt ditou'), findsOneWidget);
    // Okenn chip rapid ankò (lòd Kendy 2026-12-26): yon sèl
    // bouton « Chwazi dat & lè » pou pèsonalize dat/lè/minit.
    expect(find.text('Chwazi dat & lè'), findsOneWidget);
    expect(find.text('Nan 1 è'), findsNothing);
    expect(find.text('Aswè a 00h00'), findsNothing);
    expect(find.text('Demen maten'), findsNothing);
    expect(find.text('Lòt lè'), findsNothing);
    expect(find.text('+1 min'), findsNothing);
    expect(find.text('Nan 24 è'), findsNothing);
    // Etap 3 a monte pran plas chip yo, rezime a mande chwa a.
    expect(find.text('Chwazi dat ak lè egzak la anvan.'), findsOneWidget);
    final step3 = tester.getRect(find.text('Verifye epi voye'));
    expect(step3.top, lessThan(915 - 120));
    expect(find.textContaining('PM'), findsNothing);
    expect(find.textContaining('AM'), findsNothing);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/ui-kapsil-tan.png'));
  });

  testWidgets('Son notifikasyon an franse rete franse', (tester) async {
    AppSettings.instance.language.value = 'fr';
    addTearDown(() => AppSettings.instance.language.value = 'ht');
    await pumpPhone(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showContactSoundSheet(
                context,
                contactId: 'b',
                contactName: 'Ami Test',
              ),
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
      darkTheme: true,
    );
    await tester.tap(find.text('Ouvrir'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Son de notification'), findsOneWidget);
    expect(find.text('Par défaut'), findsOneWidget);
    expect(find.text('Silencieux'), findsOneWidget);
  });
}
