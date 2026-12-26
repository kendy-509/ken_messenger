import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/vag4_service.dart';
import 'package:ken_messenger/vag4_widgets.dart';

/// Dyagnostik Kendy 2026-12-26: peze opsyon pa defò a nan ekran
/// Son notifikasyon an pa t bay okenn son. Kòz: sheet la pa t
/// janm jwe preview, epi opsyon pa defò a te gen soundUri null.
/// Koreksyon: preview son sistèm reyèl la pou chak opsyon
/// (silansye eksepte), pa defò = son Ken an.
void main() {
  final previewCalls = <MethodCall>[];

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
    // Polis serif tankou referans orijinal Kendy a (foto v4).
    final serifRegular =
        File('/usr/share/fonts/truetype/dejavu/DejaVuSerif.ttf');
    final serifBold =
        File('/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf');
    if (serifRegular.existsSync() && serifBold.existsSync()) {
      final loader = FontLoader('serif')
        ..addFont(serifRegular
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)))
        ..addFont(
            serifBold.readAsBytes().then((b) => ByteData.sublistView(b)));
      await loader.load();
    }
    AppSettings.instance.language.value = 'ht';
    Vag4Prefs.instance.overrideDirectory =
        await Directory.systemTemp.createTemp('ken_son_notif_test');
    await ContactSoundService.instance.load();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('ken_messenger/notification_sound'),
      (call) async {
        previewCalls.add(call);
        return true;
      },
    );
  });

  tearDownAll(() => AppSettings.instance.language.value = 'fr');
  setUp(() => previewCalls.clear());

  test('previewUri: pa defò = son siyati Ken Messenger la', () {
    expect(
      ContactSoundLogic.previewUriFor(ContactSoundLogic.defaultId),
      ContactSoundLogic.kenSoundUri,
    );
    expect(
      ContactSoundLogic.optionById(ContactSoundLogic.defaultId).soundUri,
      ContactSoundLogic.kenSoundUri,
    );
    // Chanèl vèsyone a pote son Ken an.
    expect(
      ContactSoundLogic.optionById(ContactSoundLogic.defaultId).channelId,
      'ken_messages_v2',
    );
    expect(
      ContactSoundLogic.optionById(ContactSoundLogic.defaultId).playSound,
      isTrue,
    );
  });

  test('4 opsyon sèlman, ansyen chwa yo tonbe sou Pa defò', () {
    // Lòd Kendy 2026-12-26: opsyon yo twòp, yo kouvri ekran
    // an twòp, 4 sèlman.
    expect(
      ContactSoundLogic.options.map((o) => o.id).toList(),
      ['defaut', 'ken_marimba', 'ken_kristal', 'silencieux'],
    );
    expect(ContactSoundLogic.previewUriFor(ContactSoundLogic.silentId), isNull);
    // Ansyen chwa sove yo (son sistèm yo, Bass/Siflèt/Fiti)
    // tonbe sou Pa defò pwòpman, ak son Ken an.
    for (final old in [
      'cloche', 'doux', 'vif', 'double',
      'ken_bass', 'ken_siflet', 'ken_fiti', 'ken_synth', 'enkoni',
    ]) {
      expect(ContactSoundLogic.optionById(old).id,
          ContactSoundLogic.defaultId, reason: old);
      expect(ContactSoundLogic.previewUriFor(old),
          ContactSoundLogic.kenSoundUri, reason: old);
      expect(ContactSoundLogic.isKnownId(old), isFalse, reason: old);
    }
    // Netwayaj prefs yo retire ansyen chwa yo, kenbe nouvo yo.
    expect(
      ContactSoundLogic.sanitize(
          {'a': 'ken_bass', 'b': 'ken_marimba', 'c': 'cloche'}),
      {'b': 'ken_marimba'},
    );
  });

  test('2 son modèn Ken yo: opsyon, preview, chanèl, dire kout', () {
    const modern = {
      'ken_marimba': ContactSoundLogic.kenMarimbaUri,
      'ken_kristal': ContactSoundLogic.kenKristalUri,
    };
    // Pa defò + Marimba + Kristal + silansye = 4 sèlman.
    expect(ContactSoundLogic.options.length, 4);
    modern.forEach((id, uri) {
      final option = ContactSoundLogic.optionById(id);
      expect(option.id, id);
      expect(option.soundUri, uri);
      expect(ContactSoundLogic.previewUriFor(id), uri);
      expect(option.playSound, isTrue);
      expect(option.channelId, 'ken_sound_$id');
      // Fichye son an kout: 1,3 segond, anba limit 1,5 la.
      final file =
          File('android/app/src/main/res/raw/${uri.split('/').last}.wav');
      expect(file.existsSync(), isTrue, reason: file.path);
      final bytes = file.readAsBytesSync();
      final sampleRate =
          bytes[24] | (bytes[25] << 8) | (bytes[26] << 16) | (bytes[27] << 24);
      final duration = (bytes.length - 44) / (sampleRate * 2);
      expect(duration, lessThanOrEqualTo(1.5), reason: id);
      expect(duration, greaterThan(1.2), reason: id);
    });
    // Son siyati pa defò a kout tou, chanèl v2 a pa chanje.
    final defaut = File('android/app/src/main/res/raw/ken_notification.wav');
    expect(defaut.lengthSync(), lessThan(44100 * 2 * 1.5));
    expect(ContactSoundLogic.optionById(ContactSoundLogic.defaultId).channelId,
        'ken_messages_v2');
    // Preview natif la: maksimòm 1,5 segond, nouvo a kanpe ansyen an.
    final main = File(
            'android/app/src/main/kotlin/com/kendy/ken_messenger/MainActivity.kt')
        .readAsStringSync();
    expect(main, contains('previewRingtone?.stop()'));
    expect(main, contains('}, 1500)'));
    expect(main, isNot(contains('}, 2500)')));
  });

  test('non 2 son modèn yo nan 4 lang yo', () {
    const keys = [
      'soundKenMarimba',
      'soundKenKristal',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      for (final key in keys) {
        expect(AppSettings.instance.t(key), isNot(key), reason: '$lang $key');
        expect(AppSettings.instance.t('${key}Sub'), isNot('${key}Sub'),
            reason: '$lang ${key}Sub');
      }
    }
    AppSettings.instance.language.value = 'ht';
  });

  test('preview() rele kanal natif la, silansye pa rele l', () async {
    await ContactSoundService.instance.preview(ContactSoundLogic.defaultId);
    expect(previewCalls.length, 1);
    expect(previewCalls.single.method, 'play');
    expect((previewCalls.single.arguments as Map)['uri'],
        ContactSoundLogic.kenSoundUri);
    await ContactSoundService.instance.preview(ContactSoundLogic.silentId);
    expect(previewCalls.length, 1);
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto', brightness: Brightness.dark),
      home: Scaffold(
        backgroundColor: const Color(0xFF0B0B0E),
        // Fo diskisyon dèyè sheet la, tankou referans Kendy a:
        // sheet la monte depi anba, diskisyon an vizib gri
        // dèyè a. Done fo sèlman.
        body: Builder(
          builder: (context) => Stack(children: [
            const Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 54, 18, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: Color(0xFF2A2A32),
                        child: Icon(Icons.person_rounded,
                            color: Colors.white70),
                      ),
                      SizedBox(width: 12),
                      Text('Zanmi Tès',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w700)),
                    ]),
                    SizedBox(height: 36),
                    _FakeBubble(text: 'Bonjou baz, kijan w ye?', mine: false),
                    SizedBox(height: 12),
                    _FakeBubble(text: 'M la wi, tout bagay nòmal.', mine: true),
                    SizedBox(height: 12),
                    _FakeBubble(text: 'Oke, n ap pale talè.', mine: false),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 44,
              right: 16,
              // Zòn tap envizib pou tès la sèlman, foto a rete
              // tankou vrè ekran an san bouton tès.
              child: GestureDetector(
                key: const Key('louvri-son'),
                behavior: HitTestBehavior.opaque,
                onTap: () => showContactSoundSheet(
                  context,
                  contactId: 'b',
                  contactName: 'Zanmi Tès',
                ),
                child: const SizedBox(width: 90, height: 52),
              ),
            ),
          ]),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('louvri-son')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('peze Pa defò jwe preview a epi sove chwa a', (tester) async {
    await pumpSheet(tester);
    expect(find.text('Son notifikasyon'), findsOneWidget);
    expect(find.text('Pa defò'), findsOneWidget);
    // Tout 4 opsyon yo vizib san defile, ansyen yo absan.
    expect(find.text('Ken Marimba'), findsOneWidget);
    expect(find.text('Ken Kristal'), findsOneWidget);
    expect(find.text('Ken Synth'), findsNothing);
    expect(find.text('Silansye'), findsOneWidget);
    expect(find.text('Ken Bass'), findsNothing);
    expect(find.text('Ken Siflèt'), findsNothing);
    expect(find.text('Ken Fiti'), findsNothing);
    expect(find.text('Klòch'), findsNothing);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/ui-son-notif-defaut.png'));
    await tester.tap(find.text('Pa defò'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(previewCalls.length, 1);
    expect((previewCalls.single.arguments as Map)['uri'],
        ContactSoundLogic.kenSoundUri);
    // Chwa pa kontak la: pa defò = okenn chwa sove, jan l te ye a.
    expect(ContactSoundService.instance.soundIdFor('b'),
        ContactSoundLogic.defaultId);
  });

  testWidgets('son modèn yo parèt, peze Marimba jwe preview a', (tester) async {
    await pumpSheet(tester);
    expect(find.text('Ken Marimba'), findsOneWidget);
    expect(find.text('Ken Kristal'), findsOneWidget);
    await tester.tap(find.text('Ken Marimba'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(previewCalls.length, 1);
    expect((previewCalls.single.arguments as Map)['uri'],
        ContactSoundLogic.kenMarimbaUri);
    expect(ContactSoundService.instance.soundIdFor('b'), 'ken_marimba');
  });

  testWidgets('v4 franse defò: design orijinal la, diskisyon klè dèyè',
      (tester) async {
    // Referans Kendy 2026-12-26: app an franse defò, sheet nwa
    // serif ak maj, diskisyon klè gri vizib dèyè a.
    AppSettings.instance.language.value = 'fr';
    addTearDown(() => AppSettings.instance.language.value = 'ht');
    // Kontak frèch: Par défaut chwazi tankou referans lan
    // (tès anvan an te chwazi Marimba pou kontak 'b' a).
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'serif', brightness: Brightness.dark),
      home: Scaffold(
        backgroundColor: const Color(0xFFF4F4F6),
        body: Builder(
          builder: (context) => Stack(children: [
            const Positioned.fill(
              child: Padding(
                padding: EdgeInsets.fromLTRB(14, 48, 14, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      Icon(Icons.arrow_back_rounded,
                          color: Color(0xFF111114), size: 26),
                      SizedBox(width: 10),
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: Color(0xFFD9D9E0),
                        child: Icon(Icons.person_rounded,
                            color: Color(0xFF55555E)),
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Ami Test',
                                style: TextStyle(
                                    color: Color(0xFF111114),
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700)),
                            Text('En ligne',
                                style: TextStyle(
                                    color: Color(0xFF2563EB), fontSize: 13)),
                          ],
                        ),
                      ),
                      Icon(Icons.sports_esports_rounded,
                          color: Color(0xFF111114)),
                      SizedBox(width: 18),
                      Icon(Icons.call_rounded, color: Color(0xFF111114)),
                      SizedBox(width: 18),
                      Icon(Icons.videocam_rounded,
                          color: Color(0xFF111114)),
                      SizedBox(width: 14),
                      Icon(Icons.more_vert_rounded,
                          color: Color(0xFF111114)),
                    ]),
                    SizedBox(height: 22),
                    Row(children: [
                      Icon(Icons.lock_rounded,
                          size: 15, color: Color(0xFF2563EB)),
                      SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Vos messages sont protégés, personne '
                          "n'a accès à vos informations.",
                          style: TextStyle(
                              color: Color(0xFF55555E), fontSize: 13.5),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 40,
              right: 8,
              child: GestureDetector(
                key: const Key('ouvrir-son-fr'),
                behavior: HitTestBehavior.opaque,
                onTap: () => showContactSoundSheet(
                  context,
                  contactId: 'fr',
                  contactName: 'Ami Test',
                ),
                child: const SizedBox(width: 90, height: 60),
              ),
            ),
          ]),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.byKey(const Key('ouvrir-son-fr')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Son de notification'), findsOneWidget);
    expect(find.text('Choisissez le son pour Ami Test.'), findsOneWidget);
    expect(find.text('Par défaut'), findsOneWidget);
    expect(
        find.text('Son signature de Ken Messenger'), findsOneWidget);
    expect(find.text('Ken Marimba'), findsOneWidget);
    expect(find.text('Ken Cristal'), findsOneWidget);
    expect(find.text('Silencieux'), findsOneWidget);
    expect(find.text('Aucun son, aucune vibration'), findsOneWidget);
    expect(find.text('Cloche'), findsNothing);
    expect(find.text('Doux'), findsNothing);
    // Sheet la gen maj sou kote yo epi li pa kole anba ekran an.
    final titleRect = tester.getRect(find.text('Son de notification'));
    expect(titleRect.left, greaterThan(40));
    final silentRect = tester.getRect(find.text('Silencieux'));
    expect(silentRect.bottom, lessThan(915 - 40));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/ui-son-notif-fr.png'));
  });
}


/// Fo bul diskisyon pou foto sheet la sèlman.
class _FakeBubble extends StatelessWidget {
  const _FakeBubble({required this.text, required this.mine});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: mine ? const Color(0xFF14532D) : const Color(0xFF232329),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(text, style: const TextStyle(fontSize: 15)),
      ),
    );
  }
}
