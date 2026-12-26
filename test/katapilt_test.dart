import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/katapilt_page.dart';
import 'package:ken_messenger/katapilt_service.dart';

GameSession katapiltSession({String status = 'active'}) => GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'katapilt',
      status: status,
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

void main() {
  setUpAll(() async {
    // Vrè font pou foto yo montre tèks/ikon jan telefòn nan.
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
  });

  group('Katapilt Kay règ yo', () {
    test('37 blok, HP total 1904, minisyon kòmansman', () {
      expect(KatapiltRules.blocks.length, 37);
      expect(KatapiltRules.totalHp, 1904);
      final st = KatapiltState.fresh();
      expect(st.hpPct(true), 100);
      expect(st.ammoX, {'normal': 24, 'fire': 3, 'boom': 2});
      expect(st.shieldX, 2);
    });

    test('trajectoire 42°/75% frape chato advèsè a', () {
      final traj = KatapiltRules.trajectory(true, 42, 75);
      expect(traj.points.length, greaterThan(20));
      expect(traj.hitKind, 'block');
      expect(traj.hitLeft, isFalse);
    });

    test('tir fèb tonbe anvan, tir fò pase', () {
      final weak = KatapiltRules.trajectory(true, 42, 25);
      expect(weak.hitX, lessThan(900));
      final strong = KatapiltRules.trajectory(true, 30, 100);
      expect(strong.hitX, greaterThan(900));
    });

    test('domaj: eksplozyon pi laj, dife pi fò', () {
      expect(KatapiltRules.damageOf('boom').radius, 100);
      expect(KatapiltRules.damageOf('fire').maxDamage, 50);
      expect(KatapiltRules.damageOf('normal').radius, 62);
    });

    test('eta sèvè a li byen', () {
      final st = KatapiltState.fromJson({
        'hp_x': List.filled(37, 10),
        'hp_o': List.filled(37, 0),
        'ammo_x': {'normal': 20, 'fire': 2, 'boom': 1},
        'ammo_o': {'normal': 0, 'fire': 0, 'boom': 0},
        'shield_x': 1,
        'shield_o': 0,
        'last_shot': {
          'seq': 9,
          'by_x': false,
          'kind': 'boom',
          'angle': 45,
          'power': 80,
        },
        'seq': 9,
        'status': 'finished',
        'winner_id': 'a',
      });
      expect(st.hpPct(false), 0);
      expect(st.lastShot!.kind, 'boom');
      expect(st.isFinished, isTrue);
    });
  });

  group('Katapilt Kay ekran batay la', () {
    Future<void> pumpBattle(WidgetTester tester, {KatapiltState? state}) async {
      AppSettings.instance.language.value = 'ht';
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: KatapiltTable(
          session: katapiltSession(),
          myName: 'Kendy',
          otherName: 'Advèsè',
          initialState: state ?? KatapiltState.fresh(),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 120));
    }

    testWidgets('HUD konplè: Mikwo/Rekòmanse/Son/Kite + zam yo',
        (tester) async {
      await pumpBattle(tester);
      expect(find.text('Mikwo'), findsOneWidget);
      expect(find.text('Rekòmanse'), findsOneWidget);
      expect(find.text('Son'), findsOneWidget);
      expect(find.text('Kite'), findsOneWidget);
      expect(find.text('Boulet'), findsOneWidget);
      expect(find.text('Boulet dife'), findsNothing);
      expect(find.text('Dife'), findsOneWidget);
      expect(find.text('Eksplozyon'), findsOneWidget);
      expect(find.text('Pwoteksyon'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
      expect(find.text('Pare pou tire'), findsNothing);
    });

    testWidgets('rale pou vize: liy pwentiye + Ang/Fòs parèt', (tester) async {
      await pumpBattle(tester);
      final gesture = await tester.startGesture(const Offset(640, 420));
      await gesture.moveBy(const Offset(-95, 95));
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.textContaining('Ang '), findsOneWidget);
      expect(find.textContaining('Fòs '), findsOneWidget);
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 300));
    });

    testWidgets('Rekòmanse mande konfimasyon, pa reset touswit',
        (tester) async {
      await pumpBattle(tester);
      await tester.tap(find.byIcon(Icons.restart_alt_rounded));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Rekòmanse batay la ?'), findsOneWidget);
      await tester.tap(find.text('MANDE'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('N ap tann lòt jwè a…'), findsOneWidget);
      expect(find.text('24'), findsOneWidget);
    });

    testWidgets('demann Rekòmanse lòt la: AKSEPTE/REFIZE parèt',
        (tester) async {
      await pumpBattle(tester,
          state: KatapiltState.fresh().withRestartRequest('b'));
      expect(find.text('Lòt jwè a vle rekòmanse'), findsOneWidget);
      expect(find.text('AKSEPTE'), findsOneWidget);
      await tester.tap(find.text('REFIZE'));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Lòt jwè a vle rekòmanse'), findsNothing);
    });

    testWidgets('foto batay pwòp la', (tester) async {
      await pumpBattle(tester);
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-batay.png'));
    });

    testWidgets('foto batay ak vize an kou', (tester) async {
      await pumpBattle(tester);
      final gesture = await tester.startGesture(const Offset(640, 420));
      await gesture.moveBy(const Offset(-100, 100));
      await tester.pump(const Duration(milliseconds: 60));
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-vize.png'));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 200));
    });
  });
}
