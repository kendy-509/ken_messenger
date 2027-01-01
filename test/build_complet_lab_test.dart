import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/offline_actions.dart';
import 'package:ken_messenger/offline_cache.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Build konplè 2027-01-01: fond diskisyon defò, Aura/save
/// Gérer le profil, Mood Glow onèt, realtime pwofil, Nous
/// contacter/tab bar. Règ Kendy: anrejistre = 100% san erè,
/// konfimasyon an pa janm manti, modifikasyon an parèt
/// touswit toupatou A/B.
Future<void> _loadFonts() async {
  final dir = Directory(
      '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts');
  for (final name in ['Roboto', 'MaterialIcons', 'serif']) {
    final loader = FontLoader(name);
    for (final f in dir.listSync().whereType<File>()) {
      if (f.path.contains(name == 'MaterialIcons' ? 'MaterialIcons' : 'Roboto-')) {
        loader.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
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
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {}
  });
  late Directory dir;
  var seq = 0;
  String owner() => 'complet-owner-${seq++}';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('build_complet_test');
    OfflineCache.instance.overrideDirectory = dir;
  });
  tearDown(() async {
    OfflineCache.instance.overrideDirectory = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  group('rezilta save onèt (saved/queued/failed)', () {
    test('executor verifye: saved, aksyon an soti nan file a', () async {
      final o = owner();
      final engine = OfflineActions.forTest(OfflineCache.instance);
      Map<String, dynamic>? seen;
      engine.register('profile', (p) async => seen = p);
      await engine.enqueue(
          ownerId: o,
          type: 'profile',
          key: 'profile:$o',
          payload: {
            'user_id': o,
            'actor_id': o,
            'values': {'aura_id': 'bleu'}
          });
      final outcome = await engine.awaitOutcome(o, 'profile:$o');
      expect(outcome, OfflineSaveOutcome.saved);
      expect(seen?['values'], {'aura_id': 'bleu'});
      expect(await engine.pending(o), isEmpty);
    });

    test('san executor/siyal: queued, pa fo saved', () async {
      final o = owner();
      final engine = OfflineActions.forTest(OfflineCache.instance);
      await engine.enqueue(
          ownerId: o,
          type: 'vibe',
          key: 'vibe:$o',
          payload: {'user_id': o, 'glow': 'bleu'});
      final outcome = await engine.awaitOutcome(o, 'vibe:$o');
      expect(outcome, OfflineSaveOutcome.queued);
      expect(await engine.pending(o), hasLength(1));
    });

    test('refi pwouve: failed, overlay a pa montre fo eta a',
        () async {
      final o = owner();
      final engine = OfflineActions.forTest(OfflineCache.instance);
      engine.register('vibe',
          (p) async => throw const OfflineActionRefusal('0 rows'));
      await engine.enqueue(
          ownerId: o,
          type: 'vibe',
          key: 'vibe:$o',
          payload: {'user_id': o, 'glow': 'bleu'});
      final outcome = await engine.awaitOutcome(o, 'vibe:$o');
      expect(outcome, OfflineSaveOutcome.failed);
      // Failed rete nan pending (endikatè a), men overlay
      // afichaj la pa montre l kòm sove.
      expect(await engine.pending(o), hasLength(1));
      expect(engine.overlaySync(o), isEmpty);
    });
  });

  group('chèn yo branche nan kòd la (sous)', () {
    String src(String path) => File(path).readAsStringSync();

    test('Aura/save: yon sèl chemen anvlòp values, pa payload plat',
        () {
      final profile = src('lib/profile_page.dart');
      expect(profile, contains('KenFeatures.instance.updateProfile(payload)'));
      expect(profile, isNot(contains("type: 'profile',\n        key: 'profile:\$ownerId',\n        payload: payload,")));
      final ken = src('lib/ken_features.dart');
      expect(ken, contains("'values': Map<String, dynamic>.from(values)"));
      expect(ken, contains('ensureOfflineExecutors();'));
      // Executor a pa janm siksè an silans sou values vid.
      expect(ken, contains("OfflineActionRefusal('profile update empty values')"));
      // Fallback plat ansyen aksyon yo sove vre.
      expect(ken, contains("'aura_id',"));
      // Snack onèt + dirty reset + sticky + avètisman soti.
      expect(profile, contains("t('saveQueued')"));
      expect(profile, contains('bottomBar: _saveButton(t)'));
      expect(profile, contains('onBack: _confirmLeave'));
      expect(profile, contains('canPop: !_hasUnsaved'));
    });

    test('Mood Glow: snack onèt, separasyon Aura/Mood Glow', () {
      final widgets = src('lib/vibe_widgets.dart');
      expect(widgets, contains('OfflineSaveOutcome.failed'));
      expect(widgets, contains("t('vibeQueued')"));
      expect(widgets, contains("t('vibePublished')"));
      final vibe = src('lib/vibe_service.dart');
      expect(vibe, contains("awaitOutcome(uid, 'vibe:\$uid')"));
      // Separasyon: Aura = profiles.aura_id, Mood = user_vibes.glow.
      expect(vibe, contains(".from('user_vibes')"));
      expect(vibe, isNot(contains('aura_id')));
      final ken = src('lib/ken_features.dart');
      expect(ken, contains(".from('profiles')"));
    });

    test('Realtime pwofil: optimis A + B fizyone nan kach la', () {
      final auth = src('lib/auth_service.dart');
      expect(auth, contains('void applyOptimisticProfile'));
      expect(auth, contains('void revertOptimisticProfile'));
      expect(auth, contains('_profileShared?.push(_cachedProfile)'));
      final contacts = src('lib/contacts_page.dart');
      expect(contacts, contains('_onRealtimeProfileRow'));
      expect(contacts, contains('_persistContactProfile(merged)'));
      final ken = src('lib/ken_features.dart');
      expect(ken, contains('applyOptimisticProfile(values)'));
      expect(ken, contains('revertOptimisticProfile(previous)'));
    });

    test('Fond + Nous contacter: priyorite pataje, SafeArea anba', () {
      final chat = src('lib/chat_service.dart');
      // Fond pataje a pa touche: tab la toujou la, lekti a
      // rezoud priyorite a (detay nan fond_diskisyon_lab_test).
      expect(chat, contains('conversation_wallpapers'));
      final profile = src('lib/profile_page.dart');
      expect(profile, contains('SafeArea(top: false, child: body)'));
      expect(profile, contains('bottomNavigationBar: bottomBar == null'));
    });
  });

  testWidgets(
      'Gérer le profil: chip Bleu, Enregistrer sticky antye vizib anwo ba navigasyon an',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = const FakeViewPadding(bottom: 48);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: ManageProfilePage(dark: false, profile: const {
        'id': 'u1',
        'display_name': 'Kendy',
        'phone': '',
        'bio': 'Trader',
        'aura_id': 'gold',
      }),
    ));
    await tester.pump(const Duration(milliseconds: 600));
    // Bouton Enregistrer sticky a vizib san defile, antye
    // anwo zòn navigasyon 48px la, tab bar pa bare l.
    final save = find.text('Enregistrer');
    expect(save, findsOneWidget);
    final saveRect = tester.getRect(save);
    expect(saveRect.bottom, lessThanOrEqualTo(844 - 48));
    // Defile jous chip Bleu a, tape l: chip la vin coche,
    // bouton sticky a rete vizib (pa bouton mò).
    await tester.scrollUntilVisible(find.text('Bleu'), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Bleu'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Enregistrer'), findsOneWidget);
    expect(tester.getRect(find.text('Enregistrer')).bottom,
        lessThanOrEqualTo(844 - 48));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/build-complet-preview.png'));
  });

  testWidgets(
      'Support: kat demaraj la, endis klikab, fèy san Localisation',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: const ChatPage(
        dark: false,
        otherId: 'support',
        name: 'Support Ken Messenger',
        phone: '',
        support: true,
      ),
    ));
    await tester.pump(const Duration(milliseconds: 800));
    // Kat la ranplase ansyen banyè tèks la.
    expect(find.byKey(const ValueKey('support-start-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('support-welcome-banner')), findsNothing);
    expect(find.text('Bienvenue au Support Ken Messenger'), findsOneWidget);
    expect(find.text('Démarrer la discussion'), findsOneWidget);
    expect(find.text('Poser une question'), findsOneWidget);
    expect(find.text('Problème technique'), findsOneWidget);
    // Endis la prepare mesaj la nan composer a.
    await tester.tap(find.text('Problème technique'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('problème technique'), findsWidgets);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/support-kat-demaraj-preview.png'));
    // Fèy atachman Support la: opsyon yo rete, Localisation ale.
    await tester.tap(find.byIcon(Icons.add_rounded).last);
    await tester.pumpAndSettle();
    expect(find.text('Photo avec la caméra'), findsOneWidget);
    expect(find.text('Localisation'), findsNothing);
    expect(find.byIcon(Icons.location_on_rounded), findsNothing);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/support-fey-san-localisation-preview.png'));
  });
}
