import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/camera_capture.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/gallery_save_service.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/status_service.dart';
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
    SharedPreferences.setMockInitialValues({});
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockStreamHandler(
      const EventChannel('ken_messenger/screen_capture'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    messenger.setMockStreamHandler(
      const EventChannel('com.llfbandit.app_links/events'),
      MockStreamHandler.inline(onListen: (_, __) {}),
    );
    // Foto statut egzanp la apati kach disk la (done fo).
    final cacheBase =
        await Directory.systemTemp.createTemp('ken_galeri_cache');
    CachedImageCache.overrideDirectory = cacheBase;
    const statusUrl = 'https://egzanp/foto-statut.jpg';
    await CachedImageCache.storeBytes(
      statusUrl,
      await File('assets/images/status_bg_1.jpg').readAsBytes(),
    );
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {}
  });

  tearDown(() {
    GallerySaveService.channelOverride = null;
    GallerySaveService.fileOverride = null;
    CameraCapture.permissionOverride = null;
  });

  tearDownAll(() {
    AppSettings.instance.language.value = 'fr';
  });

  group('Sove nan galeri a', () {
    test('non fichye pwòp ak dat la + mime', () {
      final name = GallerySaveService.fileNameFor(
        isVideo: false,
        source: 'r2://chat/photo.png?x=1',
        now: DateTime(2026, 12, 26, 6, 54, 5),
      );
      expect(name, 'KenMessenger_20261226_065405.png');
      expect(GallerySaveService.mimeFor(name, isVideo: false), 'image/png');
      final video = GallerySaveService.fileNameFor(
        isVideo: true,
        source: 'r2://chat/clip.mov',
        now: DateTime(2026, 12, 26, 6, 54, 5),
      );
      expect(video, 'KenMessenger_20261226_065405.mov');
      expect(
          GallerySaveService.mimeFor(video, isVideo: true), 'video/quicktime');
    });

    test('vue unique bloke: okenn apèl natif, okenn telechajman', () async {
      var channelCalls = 0;
      var fileCalls = 0;
      GallerySaveService.channelOverride = (args) async {
        channelCalls++;
        return 'ok';
      };
      GallerySaveService.fileOverride = ({
        String? mediaUrl,
        String? localPath,
        required bool isVideo,
      }) async {
        fileCalls++;
        return null;
      };
      final result = await GallerySaveService.instance.save(
        mediaUrl: 'r2://chat/secret.jpg',
        isVideo: false,
        viewOnce: true,
      );
      expect(result, GallerySaveResult.blockedViewOnce);
      expect(channelCalls, 0);
      expect(fileCalls, 0);
    });

    test('sove a rele bon chemen natif la ak bon agiman yo', () async {
      final tmp = await Directory.systemTemp.createTemp('ken_galeri_test');
      addTearDown(() => tmp.delete(recursive: true));
      final file = File('${tmp.path}/foto.jpg');
      await file.writeAsBytes([1, 2, 3, 4]);
      Map<String, Object?>? captured;
      GallerySaveService.fileOverride = ({
        String? mediaUrl,
        String? localPath,
        required bool isVideo,
      }) async =>
          file;
      GallerySaveService.channelOverride = (args) async {
        captured = args;
        return 'ok';
      };
      final result = await GallerySaveService.instance.save(
        mediaUrl: 'r2://chat/foto.jpg',
        isVideo: false,
      );
      expect(result, GallerySaveResult.saved);
      expect(captured?['path'], file.path);
      expect(captured?['mimeType'], 'image/jpeg');
      expect(captured?['isVideo'], false);
      expect(
        (captured?['fileName'] as String),
        matches(RegExp(r'^KenMessenger_\d{8}_\d{6}\.jpg$')),
      );
    });

    test('echèk rezo/fichye = failed, pa fo konfimasyon', () async {
      var channelCalls = 0;
      GallerySaveService.fileOverride = ({
        String? mediaUrl,
        String? localPath,
        required bool isVideo,
      }) async =>
          null;
      GallerySaveService.channelOverride = (args) async {
        channelCalls++;
        return 'ok';
      };
      final result = await GallerySaveService.instance.save(
        mediaUrl: 'r2://chat/videyo.mp4',
        isVideo: true,
      );
      expect(result, GallerySaveResult.failed);
      expect(channelCalls, 0);
    });

    testWidgets('bouton an parèt, peze l sove epi konfime an kreyòl',
        (tester) async {
      late File file;
      await tester.runAsync(() async {
        final tmp = await Directory.systemTemp.createTemp('ken_galeri_test');
        addTearDown(() => tmp.delete(recursive: true));
        file = File('${tmp.path}/foto.jpg');
        await file.writeAsBytes([1, 2, 3]);
      });
      GallerySaveService.fileOverride = ({
        String? mediaUrl,
        String? localPath,
        required bool isVideo,
      }) async =>
          file;
      GallerySaveService.channelOverride = (args) async => 'ok';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            backgroundColor: Colors.black,
            appBar: null,
            body: Align(
              alignment: Alignment.topRight,
              child: SaveToGalleryButton(
                mediaUrl: 'r2://chat/foto.jpg',
                isVideo: false,
              ),
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('save-to-gallery')), findsOneWidget);
      expect(find.byIcon(Icons.download_rounded), findsOneWidget);
      // Sove a li fichye a sou disk la: peze a + IO a nan
      // zòn reyèl la, apre ponpe pou snackbar la parèt.
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('save-to-gallery')));
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Li sove nan galeri a'), findsOneWidget);
    });

    testWidgets('vue unique: bouton an absan nèt', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SaveToGalleryButton(
              mediaUrl: 'r2://chat/secret.jpg',
              isVideo: false,
              viewOnce: true,
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('save-to-gallery')), findsNothing);
      expect(find.byIcon(Icons.download_rounded), findsNothing);
    });
  });

  group('Kamera', () {
    testWidgets('refi pèmisyon kamera bay mesaj klè an kreyòl',
        (tester) async {
      CameraCapture.permissionOverride = () async => false;
      late BuildContext captured;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) {
                captured = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );
      final granted = await CameraCapture.ensurePermission(captured);
      await tester.pump();
      expect(granted, isFalse);
      expect(
        find.textContaining('Pèmisyon kamera a refize'),
        findsOneWidget,
      );
    });

    test('brancheman kamera + galeri + sove yo nan kòd la', () {
      final chat = File('lib/chat_page.dart').readAsStringSync();
      final status = File('lib/status_page.dart').readAsStringSync();
      // Diskisyon: pa gen bouton kamera nan ba mesaj la
      // ([+] [Écrire... emoji] [Mikwo]); kamera foto/videyo
      // rete nan meni + la (koreksyon Kendy 2026-12-26).
      expect(chat.contains("ValueKey('camera')"), isFalse);
      expect(chat.contains('onCamera'), isFalse);
      expect(chat.contains("t('cameraPhoto')"), isTrue);
      expect(chat.contains("t('cameraVideo')"), isTrue);
      expect(chat.contains('_pickPhoto(camera: true)'), isTrue);
      expect(chat.contains('_pickVideo(camera: true)'), isTrue);
      expect(chat.contains('ImageSource.camera'), isTrue);
      // Galeri a toujou la.
      expect(chat.contains('pickMultiImage'), isTrue);
      expect(chat.contains('ImageSource.gallery'), isTrue);
      // Sove: visualiseur foto/videyo + meni kenbe-lontan.
      expect('SaveToGalleryButton('.allMatches(chat).length,
          greaterThanOrEqualTo(2));
      expect(chat.contains('saveMediaToGalleryWithFeedback'), isTrue);
      expect(chat.contains('viewOnce: true'), isTrue);
      // Statut: sove sou statut moun + kamera kreyasyon, galeri rete.
      expect(status.contains('SaveToGalleryButton('), isTrue);
      expect('ImageSource.camera'.allMatches(status).length, 2);
      expect('ImageSource.gallery'.allMatches(status).length,
          greaterThanOrEqualTo(2));
      // Manifest: CAMERA la, WRITE_EXTERNAL_STORAGE maxSdk 28,
      // INTERNET rete.
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('android.permission.CAMERA'), isTrue);
      expect(manifest.contains('android.permission.INTERNET'), isTrue);
      expect(
        manifest.contains(
            'WRITE_EXTERNAL_STORAGE" android:maxSdkVersion="28"'),
        isTrue,
      );
    });
  });

  group('Foto rezilta yo', () {
    Future<void> pumpPhone(
      WidgetTester tester,
      Widget home, {
      double statusBarTop = 0,
    }) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1;
      tester.view.padding = FakeViewPadding(top: statusBarTop);
      tester.view.viewPadding = FakeViewPadding(top: statusBarTop);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(fontFamily: 'Roboto'),
          home: statusBarTop == 0
              ? home
              : Stack(
                  children: [
                    home,
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      height: statusBarTop,
                      child: const IgnorePointer(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 18),
                          child: Row(
                            children: [
                              Text(
                                '7:23',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontFamily: 'Roboto',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                              Spacer(),
                              Icon(
                                Icons.signal_cellular_alt_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              SizedBox(width: 5),
                              Icon(
                                Icons.wifi_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              SizedBox(width: 5),
                              Icon(
                                Icons.battery_full_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
    }

    testWidgets('foto: foto diskisyon an gwo ak bouton telechaje a',
        (tester) async {
      await pumpPhone(
        tester,
        Scaffold(
          backgroundColor: Colors.black,
          appBar: KenMediaViewerAppBar(
            topInset: 48,
            onClose: () {},
            actions: const [
              SaveToGalleryButton(
                mediaUrl: 'r2://chat/foto-egzanp.jpg',
                isVideo: false,
              ),
            ],
          ),
          body: Container(
            margin: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF2F7CF6), Color(0xFF8B7CF0)],
              ),
            ),
            child: const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.image_rounded, color: Colors.white, size: 84),
                  SizedBox(height: 14),
                  Text(
                    'Foto egzanp',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        statusBarTop: 48,
      );
      expect(find.byKey(const ValueKey('save-to-gallery')), findsOneWidget);
      final closeRect =
          tester.getRect(find.byKey(const ValueKey('media-viewer-close')));
      final saveRect =
          tester.getRect(find.byKey(const ValueKey('save-to-gallery')));
      // Ba estati simule 48 + espas konfò 12: bouton yo pa kole anlè.
      expect(closeRect.top, greaterThanOrEqualTo(60));
      expect(saveRect.top, greaterThanOrEqualTo(60));
      expect(closeRect.height, greaterThanOrEqualTo(48));
      expect(saveRect.height, greaterThanOrEqualTo(48));
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sove-galeri-diskisyon.png'),
      );
    });

    testWidgets('foto: statut moun ak bouton telechaje a', (tester) async {
      // Vrè visualiseur a: bouton an la sou statut foto a.
      final now = DateTime.now();
      await pumpPhone(
        tester,
        StatusViewerPage(
          initialGroup: 0,
          groups: [
            StatusGroup(
              ownerId: 'egzanp-1',
              ownerName: 'Zanmi Egzanp',
              ownerPhotoUrl: null,
              hasUnseen: true,
              isMine: false,
              items: [
                StatusItem(
                  id: 'statut-egzanp-1',
                  ownerId: 'egzanp-1',
                  ownerName: 'Zanmi Egzanp',
                  ownerPhone: '',
                  ownerPhotoUrl: null,
                  kind: 'photo',
                  textContent: 'Bèl jounen',
                  textColor: 0xFFFFFFFF,
                  bgIndex: 0,
                  mediaUrl: 'https://egzanp/foto-statut.jpg',
                  mediaStartMs: 0,
                  durationMs: 5000,
                  createdAt: now,
                  expiresAt: now.add(const Duration(hours: 20)),
                ),
              ],
            ),
          ],
        ),
        statusBarTop: 48,
      );
      expect(find.byKey(const ValueKey('save-to-gallery')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('save-to-gallery'))).top,
        greaterThanOrEqualTo(80),
      );
      await tester.pump(const Duration(seconds: 6));

      // Foto rezilta a: menm antèt/kontwòl yo, foto egzanp vizib.
      await pumpPhone(
        tester,
        Scaffold(
          backgroundColor: Colors.black,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1B2A4A), Color(0xFF8B7CF0)],
                  ),
                ),
                child: const Center(
                  child: Icon(Icons.image_rounded,
                      color: Colors.white, size: 84),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: const LinearProgressIndicator(
                          value: 0.35,
                          minHeight: 3.4,
                          backgroundColor: Color(0x52FFFFFF),
                          valueColor:
                              AlwaysStoppedAnimation<Color>(Colors.white),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 21,
                            backgroundColor: Color(0xFF8B7CF0),
                            child: Text(
                              'Z',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 11),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Zanmi Egzanp',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  'Kounya a',
                                  style: TextStyle(
                                    color: Color(0xBFFFFFFF),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SaveToGalleryButton(
                            mediaUrl: 'https://egzanp/foto-statut.jpg',
                            isVideo: false,
                          ),
                          const IconButton(
                            onPressed: null,
                            icon: Icon(Icons.close_rounded,
                                color: Colors.white, size: 27),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 9),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Text(
                        'Bèl jounen',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              height: 52,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              alignment: Alignment.centerLeft,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.42),
                                borderRadius: BorderRadius.circular(28),
                                border: Border.all(
                                  color:
                                      Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: const Text(
                                'Reponn statut la...',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.42),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.35),
                              ),
                            ),
                            child: const Icon(Icons.favorite_border_rounded,
                                color: Colors.white, size: 27),
                          ),
                          const SizedBox(width: 10),
                          Container(
                            width: 52,
                            height: 52,
                            decoration: const BoxDecoration(
                              color: Color(0xFF2F7CF6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.send_rounded,
                                color: Colors.white, size: 24),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        statusBarTop: 48,
      );
      expect(find.byKey(const ValueKey('save-to-gallery')), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('save-to-gallery'))).top,
        greaterThanOrEqualTo(80),
      );
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/sove-galeri-statut.png'),
      );
    });

    testWidgets('foto: ba mesaj la san kamera [+][Écrire][Mikwo]',
        (tester) async {
      await pumpPhone(
        tester,
        const ChatPage(
          dark: false,
          otherId: 'egzanp-1',
          name: 'Zanmi Egzanp',
          phone: '',
        ),
      );
      // Ba mesaj la: + , chan ekriti ak emoji, mikwo. Pa kamera.
      expect(find.byKey(const ValueKey('camera')), findsNothing);
      expect(find.byIcon(Icons.photo_camera_outlined), findsNothing);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.sentiment_satisfied_alt_rounded),
          findsOneWidget);
      expect(find.byKey(const ValueKey('mic')), findsOneWidget);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('goldens/ba-mesaj-san-kamera.png'),
      );
    });
  });
}
