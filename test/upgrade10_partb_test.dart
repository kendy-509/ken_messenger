import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:image_picker/image_picker.dart';
import 'package:ken_messenger/admin_page.dart';
import 'package:ken_messenger/admin_service.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:ken_messenger/security_page.dart';
import 'package:ken_messenger/security_service.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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

/// Upgrade 10/10 pati B: kontrast/overlap. Non yo envante.
void main() {
  late File landscape;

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
    AppSettings.instance.language.value = 'fr';
    AudioplayersPlatformInterface.instance = _FakeAudioplayersPlatform();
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

    // Foto orizontal envante (degrade solèy kouche) pou backdrop la.
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 800, 450),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B4C9B), Color(0xFFF2994A), Color(0xFFEB5757)],
        ).createShader(const Rect.fromLTWH(0, 0, 800, 450)),
    );
    canvas.drawCircle(
        const Offset(400, 300), 70, Paint()..color = const Color(0xFFFFE29A));
    final path = Path()
      ..moveTo(0, 450)
      ..lineTo(220, 300)
      ..lineTo(430, 450)
      ..lineTo(620, 320)
      ..lineTo(800, 450)
      ..close();
    canvas.drawPath(path, Paint()..color = const Color(0xFF1D2A4A));
    final image = await recorder.endRecording().toImage(800, 450);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    landscape = File(
        '${Directory.systemTemp.path}/upgrade10_landscape.png')
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });

  Future<void> pumpPhone(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 350));
  }

  test('koulè chwazi a rete egzak sou tout fon yo (Kendy 2026-12-27)',
      () {
    expect(statusBgIsDark(0), isTrue);
    for (var i = 1; i < 6; i++) {
      expect(statusBgIsDark(i), isFalse, reason: 'bg $i klè');
    }
    // Tape ti koulè yo dwe chanje tèks la nòmal, menm sou fon
    // fonse a: okenn ranplasman otomatik an blan/nwa ankò.
    for (final c in [
      0xFF111114,
      0xFFFFFFFF,
      0xFF2F7CF6,
      0xFF8B7CF0,
      0xFFE5484D,
      0xFF0E9F6E,
    ]) {
      expect(statusTextColorFor(0, c), Color(c), reason: 'fon fonse $c');
      expect(statusTextColorFor(1, c), Color(c), reason: 'fon klè $c');
    }
  });

  testWidgets('5 statut tèks fon fonse: blan + Publier dezaktive/aktif',
      (tester) async {
    await pumpPhone(tester, const StatusTextPage(dark: false));
    // Kite imaj background lan dekode anvan foto a.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.style!.color, const Color(0xFFFFFFFF));
    expect(field.cursorColor, const Color(0xFFFFFFFF));
    expect(field.decoration!.hintStyle!.color!.a, greaterThan(0.7));
    final x = tester.widget<Icon>(find.byIcon(Icons.close_rounded));
    expect(x.color, const Color(0xFFFFFFFF));
    // Vid: Publier dezaktive, ble a 45% minimòm.
    var button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
    final disabledBg = button.style!.backgroundColor!
        .resolve(<WidgetState>{WidgetState.disabled})!;
    expect(disabledBg.a, greaterThanOrEqualTo(0.45));
    await tester.enterText(find.byType(TextField), 'Bonjou tout moun');
    await tester.pump();
    button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNotNull);
    final bg = button.style!.backgroundColor!
        .resolve(<WidgetState>{})!;
    expect(bg, const Color(0xFF0B6BFF));
    await expectLater(
      find.byType(StatusTextPage),
      matchesGoldenFile('goldens/upgrade10-5-statut-teks-fon-fonse.png'),
    );
  });

  testWidgets('5 statut vokal: ring + revèy 0:00 / 0:30', (tester) async {
    await pumpPhone(tester, const StatusVoicePage(dark: false));
    expect(find.byType(StatusVoiceRing), findsOneWidget);
    expect(find.text('0:00 / 0:30'), findsOneWidget);
    await expectLater(
      find.byType(StatusVoicePage),
      matchesGoldenFile('goldens/upgrade10-5-statut-vokal-ring.png'),
    );
  });

  testWidgets('6 statut foto orizontal: backdrop flou, yon sèl X',
      (tester) async {
    await pumpPhone(
      tester,
      StatusPhotoPage(dark: false, file: XFile(landscape.path)),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
    }
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    await expectLater(
      find.byType(StatusPhotoPage),
      matchesGoldenFile('goldens/upgrade10-6-statut-foto-orizontal.png'),
    );
  });

  testWidgets('6 Annonces: foto maxHeight 320, san fwòte, tap plen',
      (tester) async {
    final ann = Announcement(
      id: 'a1',
      authorId: 'admin',
      title: 'Nouvo vèsyon an pare',
      body: 'Mete aplikasyon an ajou pou w jwenn nouvo fonksyon yo.',
      createdAt: DateTime(2026, 12, 26, 10, 30),
      imageUrl: 'https://example.invalid/photo.jpg',
    );
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
          children: [
            AnnouncementCard(
              announcement: ann,
              dark: false,
              isAdmin: false,
              debugPhotoChild: Image.file(
                landscape,
                width: double.infinity,
                height: 600,
                fit: BoxFit.cover,
              ),
            ),
          ],
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 250)));
      await tester.pump();
    }
    final photo = tester.getSize(find.byKey(const ValueKey('announcement-photo')));
    expect(photo.height, lessThanOrEqualTo(320));
    expect(find.byIcon(Icons.fullscreen_rounded), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/upgrade10-6-annonces.png'),
    );
  });

  testWidgets('7 Sekirite: Changer PIN klè, pa gen Supprimer compte',
      (tester) async {
    SecurityService.instance.pinEnabledNotifier.value = true;
    addTearDown(
        () => SecurityService.instance.pinEnabledNotifier.value = false);
    await pumpPhone(tester, const SecurityPage(dark: false));
    expect(find.text('Changer le code PIN'), findsOneWidget);
    expect(find.text('Supprimer mon compte'), findsNothing);
    await expectLater(
      find.byType(SecurityPage),
      matchesGoldenFile('goldens/upgrade10-7-sekirite-2fa.png'),
    );
  });

  testWidgets('7 Langue: drapo Ayiti, pa doublon, sous-tit lang aktif',
      (tester) async {
    AppSettings.instance.language.value = 'ht';
    addTearDown(() => AppSettings.instance.language.value = 'fr');
    await pumpPhone(tester, const LanguagePage(dark: false));
    expect(find.text('Lang'), findsOneWidget); // tit paj la sèlman
    expect(find.text('Kreyòl'), findsOneWidget);
    expect(find.text('Chwazi lang aplikasyon an'), findsOneWidget);
    await expectLater(
      find.byType(LanguagePage),
      matchesGoldenFile('goldens/upgrade10-7-langue-drapo-ayiti.png'),
    );
  });

  testWidgets('8 trimmer 15s: timeline toujou vizib + bouton 1×',
      (tester) async {
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: Colors.black,
        body: Column(
          children: [
            const Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Center(
                    child: Icon(Icons.play_circle_fill_rounded,
                        color: Colors.white38, size: 72),
                  ),
                  ViewOnceOverlay(armed: true, onToggle: _noop),
                ],
              ),
            ),
            ChatTrimTimeline(
              durationMs: 42000,
              startMs: 8000,
              onChanged: (_) {},
            ),
            ChatTrimTimeline(
              durationMs: 9000,
              startMs: 0,
              onChanged: (_) {},
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
    expect(find.byKey(const ValueKey('chat-trim-timeline')), findsNWidgets(2));
    expect(find.text('1×'), findsOneWidget);
    expect(find.text('15s'), findsNWidgets(2));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/upgrade10-8-trimmer-15s.png'),
    );
  });
}

void _noop() {}
