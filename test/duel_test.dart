import 'dart:io';
import 'dart:math' as math;

// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/duel_page.dart';
import 'package:ken_messenger/duel_service.dart';
import 'package:ken_messenger/game_fx.dart';
import 'package:ken_messenger/game_page.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

GameSession duelSession() => const GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'duel_twati',
      status: 'active',
      inviterId: 'a',
      inviteeId: 'b',
      xPlayerId: 'a',
      oPlayerId: 'b',
      turnId: 'a',
      board: '.........',
      winnerId: null,
      winningLine: null,
      rematchRequestedBy: null,
      round: 1,
      scoreX: 0,
      scoreO: 0,
      draws: 0,
    );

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
    AppSettings.instance.language.value = 'ht';
    GameFx.sound.value = false;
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
  });

  tearDownAll(() {
    AppSettings.instance.language.value = 'fr';
    GameFx.sound.value = true;
  });

  group('Ken Duel Twati règ yo', () {
    test('pozisyon an rete sou twati a, miwa toude bò', () {
      expect(DuelRules.clampPos(-50), 0);
      expect(DuelRules.clampPos(999), DuelRules.maxPos);
      expect(DuelRules.playerCx(true, 60), 180);
      expect(DuelRules.playerCx(false, 60), 1100);
    });

    test('tir dwat devan frape advèsè a, domaj 34', () {
      final hit = DuelRules.raycast(
        byX: true,
        angleDeg: 0,
        posX: 320,
        posO: 320,
        barrelX: true,
        barrelO: true,
      );
      expect(hit.kind, 'player');
      expect(hit.damageO, DuelRules.bulletDamage);
      expect(hit.damageX, 0);
    });

    test('pwoteksyon an bloke bal la', () {
      final hit = DuelRules.raycast(
        byX: true,
        angleDeg: 6,
        posX: 60,
        posO: 60,
        barrelX: true,
        barrelO: true,
      );
      expect(hit.kind, 'crate');
      expect(hit.damageO, 0);
    });

    test('barik gaz la eksploze epi blese moun ki pre a', () {
      final hit = DuelRules.raycast(
        byX: true,
        angleDeg: -6,
        posX: 320,
        posO: 60,
        barrelX: true,
        barrelO: true,
      );
      expect(hit.kind, 'barrel');
      expect(hit.barrelLeft, isTrue);
      expect(hit.damageX, greaterThan(0));
      expect(hit.damageO, 0);
    });

    test('akwoupi: bal anlè a pa touche, kanpe li touche', () {
      final standing = DuelRules.raycast(
        byX: true,
        angleDeg: 0,
        posX: 320,
        posO: 320,
        barrelX: true,
        barrelO: true,
      );
      expect(standing.kind, 'player');
      final crouched = DuelRules.raycast(
        byX: true,
        angleDeg: 0,
        posX: 320,
        posO: 320,
        barrelX: true,
        barrelO: true,
        crouchO: true,
      );
      expect(crouched.kind, isNot('player'));
      expect(crouched.damageO, 0);
    });

    test('sote: parabòl la monte epi retounen atè, bal anlè a pase', () {
      expect(DuelRules.jumpOffset(0), 0);
      expect(DuelRules.jumpOffset(DuelRules.jumpSeconds / 2),
          closeTo(DuelRules.jumpHeight, 0.01));
      expect(DuelRules.jumpOffset(DuelRules.jumpSeconds), 0);
      // Advèsè anlè nèt: bal dwat atè a pase anba l.
      final under = DuelRules.raycast(
        byX: true,
        angleDeg: 0,
        posX: 320,
        posO: 320,
        barrelX: true,
        barrelO: true,
        jumpO: DuelRules.jumpHeight,
      );
      expect(under.kind, isNot('player'));
      // Tirè anlè a vize desann sou advèsè atè a: li touche.
      final fromAir = DuelRules.raycast(
        byX: true,
        angleDeg: -14,
        posX: 320,
        posO: 320,
        barrelX: true,
        barrelO: true,
        jumpX: DuelRules.jumpHeight,
      );
      expect(fromAir.kind, 'player');
    });

    test('eta sèvè a li byen, 4 manch pou genyen', () {
      final st = DuelState.fromJson({
        'pos_x': 120,
        'pos_o': 200,
        'hp_x': 66,
        'hp_o': 32,
        'wins_x': 2,
        'wins_o': 1,
        'round': 4,
        'barrel_x': false,
        'barrel_o': true,
        'last_shot': {'seq': 9, 'by_x': false, 'angle': 8, 'from_pos': 200},
        'seq': 9,
        'status': 'active',
        'winner_id': null,
      });
      expect(st.hpX, 66);
      expect(st.winsX, 2);
      expect(st.barrelX, isFalse);
      expect(st.lastShot!.angle, 8);
      expect(DuelRules.winsNeeded, 4);
    });
  });

  group('Ken Duel Twati ekran yo', () {
    testWidgets('foto batay la landscape', (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: DuelTable(
          session: duelSession(),
          myName: 'Kendy',
          otherName: 'Advèsè',
          initialState: DuelState.fresh(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 350));
      final walk = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('duel-move-right'))));
      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.text('TIRE'), findsOneWidget);
      expect(find.textContaining('Manch 2'), findsOneWidget);
      await expectLater(
          find.byType(DuelTable), matchesGoldenFile('goldens/duel-batay.png'));
      await walk.up();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
        'lozanj 4 flèch, san gid anlè, yon sèl TIRE analogik, kenbe-dwèt',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: DuelTable(
          session: duelSession(),
          myName: 'Kendy',
          otherName: 'Advèsè',
          initialState: DuelState.fresh(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 350));
      // Pa gen gid/info anlè ankò: etikèt yo yon sèl fwa.
      expect(find.text('Bouje'), findsOneWidget);
      expect(find.text('Akwoupi'), findsNothing);
      expect(find.text('Vize'), findsNothing);
      expect(find.byKey(const Key('duel-aim')), findsNothing);
      expect(find.text('TIRE'), findsOneWidget);
      // Lozanj la: monte anlè nan mitan, agoch/adwat sou bò yo,
      // desann anba nan mitan, menm senbòl flèch.
      final jump = tester.getRect(find.byKey(const Key('duel-jump')));
      final left = tester.getRect(find.byKey(const Key('duel-move-left')));
      final right = tester.getRect(find.byKey(const Key('duel-move-right')));
      final crouch = tester.getRect(find.byKey(const Key('duel-crouch')));
      expect(jump.center.dx, closeTo(crouch.center.dx, 1));
      expect(jump.bottom, lessThanOrEqualTo(left.top + 4));
      expect(crouch.top, greaterThanOrEqualTo(left.bottom - 4));
      expect(left.right, lessThanOrEqualTo(jump.left + 4));
      expect(right.left, greaterThanOrEqualTo(jump.right - 4));
      expect(left.center.dy, closeTo(right.center.dy, 1));
      // Kontwòl yo antre anndan ekran an, pa kole nan kwen yo.
      final fire = tester.getRect(find.byKey(const Key('duel-fire')));
      expect(left.left, greaterThanOrEqualTo(40));
      expect(720 - crouch.bottom, greaterThanOrEqualTo(56));
      expect(1280 - fire.right, greaterThanOrEqualTo(64));
      expect(720 - fire.bottom, greaterThanOrEqualTo(88));
      dynamic painter() => tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .firstWhere(
              (c) => c.painter.runtimeType.toString().contains('DuelPainter'))
          .painter;
      // Flèch dwat la deplase pèsonaj la.
      final pos0 = painter().myPos as double;
      final g = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('duel-move-right'))));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 100));
      expect(painter().myPos as double, greaterThan(pos0));
      expect(painter().myFacing as double, greaterThan(0));
      expect(painter().myWalkPhase as double, greaterThan(0));
      // Deplase agoch: kò a vire agoch, kanpe li retounen vize.
      final g2 = await tester.startGesture(
          tester.getCenter(find.byKey(const Key('duel-move-left'))));
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(painter().myFacing as double, lessThan(0));
      await g2.up();
      for (var i = 0; i < 16; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(painter().myFacing as double, greaterThan(0));
      // Yon sèl bouton TIRE: kenbe-trennen monte vize, lage tire.
      final ang0 = painter().aimAngle as double;
      final gf = await tester
          .startGesture(tester.getCenter(find.byKey(const Key('duel-fire'))));
      for (var i = 0; i < 7; i++) {
        await gf.moveBy(const Offset(0, -12));
        await tester.pump(const Duration(milliseconds: 30));
      }
      expect(painter().aimAngle as double, greaterThan(ang0 + 20));
      expect((painter().bullets as List).length, 0);
      await gf.up();
      await tester.pump(const Duration(milliseconds: 60));
      expect((painter().bullets as List).length, greaterThan(0));
      // Bal la rapid epi dirèk: li avanse anpil nan 100 ms,
      // li pa trennen dousman ni rete pandye apre lage a.
      final bv = (painter().bullets as List).first;
      expect(
          math.sqrt(
              math.pow(bv.vx as double, 2) + math.pow(bv.vy as double, 2)),
          greaterThan(2400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(bv.done as bool, isTrue);
      // Anile: trennen monte, tounen nan sant la, lage = pa tire.
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final bulletsBefore = (painter().bullets as List).length;
      final gc2 = await tester
          .startGesture(tester.getCenter(find.byKey(const Key('duel-fire'))));
      for (var i = 0; i < 6; i++) {
        await gc2.moveBy(const Offset(0, -12));
        await tester.pump(const Duration(milliseconds: 30));
      }
      for (var i = 0; i < 6; i++) {
        await gc2.moveBy(const Offset(0, 12));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await gc2.up();
      await tester.pump(const Duration(milliseconds: 80));
      expect((painter().bullets as List).length, bulletsBefore);
      // Akwoupi kenbe-dwèt: kenbe bese, lage rekanpe touswit.
      final gc = await tester
          .startGesture(tester.getCenter(find.byKey(const Key('duel-crouch'))));
      await tester.pump(const Duration(milliseconds: 120));
      expect(painter().myCrouch, isTrue);
      await gc.up();
      await tester.pump(const Duration(milliseconds: 60));
      expect(painter().myCrouch, isFalse);
      // Vole: peze monte a, li sote, pa double-sote, li retounen atè.
      await tester.tap(find.byKey(const Key('duel-jump')));
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final jumpMid = painter().myJump as double;
      expect(jumpMid, greaterThan(50));
      await tester.tap(find.byKey(const Key('duel-jump')));
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(painter().myJump as double, greaterThan(20));
      // Tire pandan l anlè a mache, son tir la rele (GameFx).
      var fxCalls = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') fxCalls++;
          return null;
        },
      );
      await tester.tap(find.byKey(const Key('duel-fire')));
      await tester.pump(const Duration(milliseconds: 30));
      expect(fxCalls, greaterThan(0));
      tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
      await tester.pump(const Duration(milliseconds: 80));
      expect((painter().bullets as List).length, greaterThan(0));
      // Ti peze rapid san trennen = tir dwat devan (ang 0).
      expect(painter().aimAngle as double, 0);
      for (var i = 0; i < 14; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(painter().myJump as double, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('selebrasyon viktwa: 4 manch, konfeti, revanj relanse',
        (tester) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var rematch = false;
      var quit = false;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: DuelTable(
          session: duelSession(),
          myName: 'Kendy',
          otherName: 'Advèsè',
          initialState: const DuelState(
            posX: 60,
            posO: 60,
            hpX: 66,
            hpO: 0,
            winsX: 4,
            winsO: 2,
            round: 6,
            barrelX: true,
            barrelO: false,
            lastShot: null,
            seq: 40,
            status: 'finished',
            winnerId: 'a',
          ),
          onRematch: () => rematch = true,
          onLeave: () => quit = true,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('OU GENYEN !'), findsOneWidget);
      expect(find.text('Kendy'), findsWidgets);
      expect(find.text('4 — 2'), findsOneWidget);
      await expectLater(
          find.byType(DuelTable), matchesGoldenFile('goldens/duel-viktwa.png'));
      await tester.tap(find.byKey(const Key('duel-rematch')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(rematch, isTrue);
      await tester.tap(find.byKey(const Key('duel-quit')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(quit, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('hub la: Ken Duel Twati yon sèl fwa nan Aksyon',
        (tester) async {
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
        home: const GamePage(
          dark: false,
          conversationId: 'c1',
          otherId: 'b',
          otherName: 'Advèsè',
          myName: 'Kendy',
        ),
      ));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.text('Ken Duel Twati'), findsOneWidget);
      expect(find.text('Katapilt Kay'), findsOneWidget);
      await expectLater(
          find.byType(GamePage), matchesGoldenFile('goldens/duel-hub.png'));
    });
  });
}
