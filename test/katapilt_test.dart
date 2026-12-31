import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/katapilt_page.dart';
import 'package:ken_messenger/game_mic.dart';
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

KatapiltState katState({
  List<double>? hpX,
  List<double>? hpO,
  int seq = 1,
  KatapiltShot? lastShot,
  String status = 'active',
  String? winnerId,
  Map<String, int>? ammoX,
  Map<String, int>? ammoO,
}) {
  final fresh = KatapiltState.fresh();
  return KatapiltState(
    hpX: hpX ?? fresh.hpX,
    hpO: hpO ?? fresh.hpO,
    ammoX: ammoX ?? fresh.ammoX,
    ammoO: ammoO ?? fresh.ammoO,
    shieldX: 2,
    shieldO: 2,
    shieldUntilX: null,
    shieldUntilO: null,
    lastShot: lastShot,
    seq: seq,
    status: status,
    winnerId: winnerId,
  );
}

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
      expect(KatapiltRules.damageOf('boom').radius, 120);
      expect(KatapiltRules.damageOf('normal').penetration, 55);
      expect(KatapiltRules.damageOf('fire').maxDamage, 65);
      expect(KatapiltRules.damageOf('boom').maxDamage, 48);
      // De boulet nòmal kraze yon blok bwa (42 HP): premye a
      // fêlé l (<72% rete), dezyèm nan kraze l.
      expect(KatapiltRules.damageOf('normal').maxDamage, 38);
      expect(KatapiltRules.damageOf('normal').radius, 78);
    });

    test('boulet travèse moun/katapilt, pwòp kay pa bloke tir la', () {
      // Tir ba/fèb: anvan li te frape pwòp blok devan yo.
      final low = KatapiltRules.trajectory(true, 6, 20);
      expect(low.hitLeft, isNot(isTrue));
      // Kolizyon sou plas moun/katapilt advèsè a (anlè kay la)
      // pa janm yon frape moun: sèlman blok yo konte.
      final cx = KatapiltRules.towerCx(false);
      final hit = KatapiltRules.collide(cx + 50, KatapiltRules.slabTop - 60, 13,
          shooterLeft: true);
      expect(hit?.kind, isNot('person'));
    });

    test('clampShot pa janm voye ang/fòs deyò limit sèvè a', () {
      // Vize ba a te bay 5,73° anvan: sèvè a te refize l an
      // silans (invalid_shot), kontè yo te rete 24/3/2.
      expect(KatapiltRules.clampShot(5.73, 50).angle, 6);
      expect(KatapiltRules.clampShot(90, 50).angle, 82);
      expect(KatapiltRules.clampShot(42, 1).power, 5);
      expect(KatapiltRules.clampShot(42, 150).power, 100);
      expect(KatapiltRules.clampShot(42, 75), (angle: 42.0, power: 75.0));
    });

    test('withAmmoSpent desann kontè tirè a touswit, planche 0', () {
      final st = KatapiltState.fresh().withAmmoSpent(true, 'normal');
      expect(st.ammoX['normal'], 23);
      expect(st.ammoO['normal'], 24);
      final st2 = st.withAmmoSpent(false, 'boom').withAmmoSpent(false, 'boom');
      expect(st2.ammoO['boom'], 0);
      expect(st2.withAmmoSpent(false, 'boom').ammoO['boom'], 0);
    });

    test('last_shot ak hit_x/hit_y sèvè a + miwa ekran', () {
      final shot = KatapiltShot.fromJson({
        'seq': 3,
        'by_x': false,
        'kind': 'fire',
        'angle': 40,
        'power': 70,
        'hit_x': 185,
        'hit_y': 430,
      });
      expect(shot.hitX, 185);
      expect(shot.hitY, 430);
      // Mwen X: kowòdone kanonik = ekran. Mwen O: miwa 1280-x.
      expect(KatapiltRules.screenX(185, true), 185);
      expect(KatapiltRules.screenX(185, false), 1095);
      // Ansyen SQL san hit: null, kliyan an kalkile lokalman.
      final old = KatapiltShot.fromJson(
          {'seq': 1, 'by_x': true, 'kind': 'normal', 'angle': 42, 'power': 75});
      expect(old.hitX, isNull);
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

  test('pendingImpact: HP rete annatant jous t_impact', () {
    final gate = KatapiltImpactGate();
    final shown = KatapiltState.fresh();
    final damaged = katState(
      seq: 2,
      hpO: [for (final v in shown.hpO) v * 0.5],
      ammoO: const {'normal': 23, 'fire': 3, 'boom': 2},
    );
    // Boulet nan lè a: HP afiche a pa chanje, minisyon an wi.
    final held = gate.offer(shown, damaged, inFlight: true);
    expect(held.held, isTrue);
    expect(held.display.hpO, shown.hpO);
    expect(held.display.ammoO['normal'], 23);
    expect(gate.hasPending, isTrue);
    // t_impact: lage l nèt.
    final released = gate.release();
    expect(released!.hpO, damaged.hpO);
    expect(gate.hasPending, isFalse);
    // San boulet nan lè a: aplike touswit.
    final gate2 = KatapiltImpactGate();
    final now = gate2.offer(shown, damaged, inFlight: false);
    expect(now.held, isFalse);
    expect(now.display.hpO, damaged.hpO);
    // Fen pati a tann enpak la tou.
    final gate3 = KatapiltImpactGate();
    final finished = katState(
        seq: 3, hpO: List.filled(37, 0), status: 'finished', winnerId: 'a');
    final heldFinish = gate3.offer(shown, finished, inFlight: true);
    expect(heldFinish.display.isFinished, isFalse);
    expect(gate3.release()!.isFinished, isTrue);
  });

  test('miwa inik: start/projectile/impact/kolòn devan rete devan', () {
    // Mwen O: tout X kanonik vire 1280-x.
    expect(KatapiltRules.worldToScreenX(185, false), 1095);
    expect(KatapiltRules.worldToScreenX(221, true), 221);
    // Start: katapilt mwen (O kanonik, adwat) parèt agoch,
    // devan kay mwen an (bò sant la).
    final myStart = KatapiltRules.launchScreenOrigin(false, false);
    expect(myStart.x, lessThan(640));
    expect(myStart.x, greaterThan(KatapiltRules.towerCx(true)));
    // Advèsè X sou ekran mwen O: adwat, devan kay li bò sant.
    final otherStart = KatapiltRules.launchScreenOrigin(true, false);
    expect(otherStart.x, greaterThan(640));
    expect(otherStart.x, lessThan(KatapiltRules.towerCx(false)));
    // Kolòn devan an: kay X devan = col 4, kay O devan = col 0.
    expect(KatapiltRules.frontCol(true), 4);
    expect(KatapiltRules.frontCol(false), 0);
    final defs = KatapiltRules.blocks;
    final frontX = defs.firstWhere((b) => b.col == 4 && b.row == 7);
    final backX = defs.firstWhere((b) => b.col == 0 && b.row == 7);
    // Sou ekran O a, kay X a adwat: blok devan l (col 4) dwe
    // pi pre sant la pase blok dèyè l (col 0) — domaj devan
    // an pa parèt dèyè ankò.
    expect(KatapiltRules.blockScreenX(frontX, true, false),
        lessThan(KatapiltRules.blockScreenX(backX, true, false)));
    // Menm pou kay O a sou ekran O a (agoch): col 0 devan.
    final frontO = defs.firstWhere((b) => b.col == 0 && b.row == 7);
    final backO = defs.firstWhere((b) => b.col == 4 && b.row == 7);
    expect(KatapiltRules.blockScreenX(frontO, false, false),
        greaterThan(KatapiltRules.blockScreenX(backO, false, false)));
    // Impact kanonik devan kay O a (x ~1010) parèt devan kay
    // advèsè a sou ekran X a tou.
    expect(KatapiltRules.worldToScreenX(1010, true), 1010);
  });

  test('efondrèman: blok san sipò tonbe, katapilt desann', () {
    final defs = KatapiltRules.blocks;
    final hp = [for (final b in defs) b.maxHp];
    // Kay entak: anyen pa tonbe, tèt la = slabTop.
    expect(KatapiltRules.settledDy(hp), everyElement(0));
    expect(KatapiltRules.towerTopDy(hp), 0);
    // Kraze tout ranje anba yo (row 6-7): sa ki rete yo dwe
    // tonbe chita sou platfòm lan, okenn pa pandye.
    final broken = [
      for (var i = 0; i < defs.length; i++) defs[i].row >= 6 ? 0.0 : hp[i],
    ];
    final rows = KatapiltRules.settledRows(broken);
    for (var col = 0; col < 5; col++) {
      final aliveRows = [
        for (var i = 0; i < defs.length; i++)
          if (defs[i].col == col && rows[i] != null) rows[i]!,
      ]..sort();
      // Ranje yo kole youn sou lòt jous platfòm lan (7).
      expect(aliveRows.last, 7, reason: 'kolòn $col chita atè');
      for (var i = 1; i < aliveRows.length; i++) {
        expect(aliveRows[i] - aliveRows[i - 1], 1);
      }
    }
    // Katapilt/gèrye desann ak wotè a.
    expect(KatapiltRules.towerTopDy(broken), greaterThan(0));
    // Kay vid: tèt la = platfòm lan.
    expect(
        KatapiltRules.towerTopY(List.filled(37, 0)), KatapiltRules.platformTop);
  });

  test('Dife max 3: sèvè voye 4, efikas 3-2-1-0, pa 4yèm tir', () {
    final cap = KatapiltAmmoCap();
    KatapiltState raw(int fire) => katState(
        ammoX: {'normal': 24, 'fire': fire, 'boom': 2},
        ammoO: {'normal': 24, 'fire': fire, 'boom': 2});
    expect(cap.apply(raw(4)).ammoX['fire'], 3);
    expect(cap.apply(raw(3)).ammoX['fire'], 2);
    expect(cap.apply(raw(2)).ammoX['fire'], 1);
    expect(cap.apply(raw(1)).ammoX['fire'], 0);
    expect(cap.apply(raw(0)).ammoX['fire'], 0);
    // Rekòmanse: raw remonte a 4, plafon an rekalkile.
    expect(cap.apply(raw(4)).ammoX['fire'], 3);
    // Sèvè kòrèk a 3: sekans nòmal la pa chanje.
    final cap2 = KatapiltAmmoCap();
    expect(cap2.apply(raw(3)).ammoO['fire'], 3);
    expect(cap2.apply(raw(2)).ammoO['fire'], 2);
  });

  test('polling adaptatif: 450ms aktif, 2,8s kalm, poz aryèplan', () {
    bool poll(int lastMs, int actMs,
            {bool flight = false, bool fg = true, bool active = true}) =>
        KatapiltPollPolicy.shouldPoll(
          sinceLastPoll: Duration(milliseconds: lastMs),
          sinceActivity: Duration(milliseconds: actMs),
          inFlight: flight,
          foreground: fg,
          active: active,
        );
    // Echanj aktif: 450 ms ase, 449 pa ase.
    expect(poll(450, 1000), isTrue);
    expect(poll(449, 1000), isFalse);
    // Boulet nan lè a: aktif menm si dènye aktivite a lwen.
    expect(poll(450, 60000, flight: true), isTrue);
    // Kalm: tann 2,8 s (Egress).
    expect(poll(1200, 60000), isFalse);
    expect(poll(2800, 60000), isTrue);
    // Aryèplan / pati fini: pa janm poll.
    expect(poll(99999, 0, fg: false), isFalse);
    expect(poll(99999, 0, active: false), isFalse);
  });

  test('egalite 2%: kliyan pa deklare defèt, sèvè a deside nul', () {
    List<double> low(double total) {
      final hp = List<double>.filled(37, 0);
      hp[36] = total;
      return hp;
    }
    // Tou de a 30 HP (anba 38,08) egal: defeatSide null,
    // kat egalite a depann sou sèvè a fini pati a (SQL v4).
    final egal = katState(hpX: low(30), hpO: low(30));
    expect(egal.defeatSide, isNull);
    expect(egal.isEffectivelyFinished, isFalse);
    // Inegal anba papòt la: pi ba a pèdi.
    expect(katState(hpX: low(30), hpO: low(20)).defeatSide, isFalse);
    expect(katState(hpX: low(20), hpO: low(30)).defeatSide, isTrue);
  });

  group('Katapilt Kay ekran batay la', () {
    Future<void> pumpBattle(WidgetTester tester,
        {KatapiltState? state,
        StreamController<KatapiltState>? updates}) async {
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
          debugStateUpdates: updates?.stream,
        ),
      ));
      await tester.pump(const Duration(milliseconds: 120));
    }

    // Yon gwo pump = yon sèl tick; telefòn nan fè ~60 tick/s.
    Future<void> pumpSteps(WidgetTester tester, int ms) async {
      var left = ms;
      while (left > 0) {
        final step = left > 16 ? 16 : left;
        await tester.pump(Duration(milliseconds: step));
        left -= step;
      }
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

    testWidgets('tir desann kontè Boulet la touswit 24 -> 23', (tester) async {
      await pumpBattle(tester);
      expect(find.text('24'), findsOneWidget);
      final gesture = await tester.startGesture(const Offset(640, 420));
      await gesture.moveBy(const Offset(-95, 95));
      await tester.pump(const Duration(milliseconds: 60));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 120));
      expect(find.text('23'), findsOneWidget);
      expect(find.text('24'), findsNothing);
      await tester.pump(const Duration(milliseconds: 600));
    });

    testWidgets('HUD: mikwo a pa sipèpoze Recommencer', (tester) async {
      await pumpBattle(tester);
      final mic = tester.getRect(find.byType(GameVoiceButton));
      final restart = tester.getRect(find.byIcon(Icons.restart_alt_rounded));
      expect(mic.right, lessThanOrEqualTo(restart.left + 1));
      expect(mic.width, lessThanOrEqualTo(53));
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

    testWidgets('pendingImpact widget: fen an tann enpak + animasyon',
        (tester) async {
      final updates = StreamController<KatapiltState>();
      addTearDown(updates.close);
      await pumpBattle(tester, updates: updates);
      // Advèsè a tire epi sèvè a di m pèdi — men boulet la
      // poko frape: okenn kat defèt, HP a poko desann.
      updates.add(katState(
        seq: 2,
        hpX: List.filled(37, 0),
        status: 'finished',
        winnerId: 'b',
        lastShot: const KatapiltShot(
            seq: 2, byX: false, kind: 'boom', angle: 42, power: 75),
      ));
      await pumpSteps(tester, 250);
      expect(find.text('OU PÈDI'), findsNothing);
      // Enpak la + animasyon defèt la (tonbe/lafimen) anvan kat la.
      await pumpSteps(tester, 1600);
      expect(find.text('OU PÈDI'), findsNothing);
      await pumpSteps(tester, 2800);
      expect(find.text('OU PÈDI'), findsOneWidget);
    });

    testWidgets('mikwo san ikòn ble sipèpoze', (tester) async {
      await pumpBattle(tester);
      final mic = tester.widget<GameVoiceButton>(find.byType(GameVoiceButton));
      expect(mic.compact, isTrue);
      // Yon sèl ikòn son: bouton Son zouti a, pa muet advèsè a.
      expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
      expect(find.byIcon(Icons.volume_off_rounded), findsNothing);
    });

    testWidgets('foto boulet ak smokeTrail nan lè a', (tester) async {
      await pumpBattle(tester);
      final gesture = await tester.startGesture(const Offset(640, 420));
      await gesture.moveBy(const Offset(-95, 95));
      await tester.pump(const Duration(milliseconds: 60));
      await gesture.up();
      await pumpSteps(tester, 520);
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-boulet.png'));
      await tester.pump(const Duration(milliseconds: 900));
    });

    testWidgets('foto efondrèman ak pousyè', (tester) async {
      final updates = StreamController<KatapiltState>();
      addTearDown(updates.close);
      await pumpBattle(tester, updates: updates);
      final defs = KatapiltRules.blocks;
      final fresh = KatapiltState.fresh();
      // Kraze sipò anba kay advèsè a: blok anlè yo efondre.
      final brokenO = [
        for (var i = 0; i < defs.length; i++)
          defs[i].row >= 5 ? 0.0 : fresh.hpO[i],
      ];
      updates.add(katState(seq: 2, hpO: brokenO));
      await pumpSteps(tester, 400);
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-efondreman.png'));
      await tester.pump(const Duration(milliseconds: 900));
    });

    testWidgets('foto viktwa/defèt: selebrasyon + tonbe + lafimen',
        (tester) async {
      final updates = StreamController<KatapiltState>();
      addTearDown(updates.close);
      await pumpBattle(tester, updates: updates);
      updates.add(katState(
        seq: 2,
        hpO: List.filled(37, 0),
        status: 'finished',
        winnerId: 'a',
      ));
      await pumpSteps(tester, 950);
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-viktwa.png'));
      await tester.pump(const Duration(milliseconds: 1600));
    });

    testWidgets('viktwa sèlman lè moun nan touche atè a', (tester) async {
      final updates = StreamController<KatapiltState>();
      addTearDown(updates.close);
      await pumpBattle(tester, updates: updates);
      updates.add(katState(
        seq: 2,
        hpO: List.filled(37, 0),
        status: 'finished',
        winnerId: 'a',
      ));
      // Pandan l ap tonbe: okenn kat viktwa poko.
      await pumpSteps(tester, 1000);
      expect(find.text('OU GENYEN !'), findsNothing);
      // Li touche atè a (~1,7 s): foto tonbe-atè a, kat la
      // poko parèt (repo kout anvan deklarasyon an).
      await pumpSteps(tester, 800);
      await expectLater(find.byType(KatapiltTable),
          matchesGoldenFile('goldens/katapilt-tonbe-ate.png'));
      expect(find.text('OU GENYEN !'), findsNothing);
      // Apre touche a: kat viktwa a deklare.
      await pumpSteps(tester, 600);
      expect(find.text('OU GENYEN !'), findsOneWidget);
    });
    testWidgets('defèt a 1%: 2 blok rete, pa bloke', (tester) async {
      // Kendy 2026-12-26: moun nan touche atè a men rete 2-3
      // blok, HP a 1%, defèt la pa t deklare. Papòt 2% la
      // korije l: menm si sèvè a poko fini, kat la parèt apre
      // tonbe a.
      final updates = StreamController<KatapiltState>();
      addTearDown(updates.close);
      await pumpBattle(tester, updates: updates);
      final hpO = List<double>.filled(37, 0);
      hpO[0] = 10;
      hpO[1] = 9; // 19/1904 = 1%
      final st = katState(seq: 2, hpO: hpO);
      expect(st.hpPct(false), closeTo(1.0, 0.1));
      expect(st.defeatSide, isFalse);
      expect(st.isEffectivelyFinished, isTrue);
      updates.add(st);
      await pumpSteps(tester, 1000);
      expect(find.text('OU GENYEN !'), findsNothing);
      await pumpSteps(tester, 1600);
      expect(find.text('OU GENYEN !'), findsOneWidget);
    });
  });
}
