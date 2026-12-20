import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_fx.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/knife_page.dart';
import 'package:ken_messenger/knife_service.dart';
import 'package:ken_messenger/update_service.dart';

void main() {
  group('Knife Hit règ yo', () {
    test('8 kawòt, 8 kouto chak, 10 pwen, 1 minit, Rapide fiks', () {
      expect(KnifeRules.carrots, 8);
      expect(KnifeRules.knivesEach, 8);
      expect(KnifeRules.carrotPoints, 10);
      expect(KnifeRules.durationSeconds, 60);
      expect(KnifeRules.wheelSpeed, 1.32);
      expect(KnifeRules.flightSeconds, 0.30);
    });

    test('touche kawòt la bay rezilta kawòt ak bon endèks la', () {
      // Wou a a ang 0, X lanse anba (pi/2): enpak pi/2.
      // Kawòt 1 a 3pi/8, kawòt 2 a 5pi/8: pi/2 ant yo, a pi/8
      // chak, anndan papòt 0.16? pi/8 = 0.39, non. Nou vire wou
      // a pou kawòt 0 (pi/8) tonbe egzakteman anba: ang wou 3pi/8.
      final r = KnifeRules.resolveThrow(
        entryAngle: math.pi / 2,
        wheelAngle: 3 * math.pi / 8,
        carrotsLeft: List.filled(8, true),
        planted: const [],
      );
      expect(r.kind, KnifeThrowKind.carrot);
      expect(r.carrotIndex, 0);
    });

    test('rate san frape kouto: li rete plante nan wou a', () {
      final r = KnifeRules.resolveThrow(
        entryAngle: math.pi / 2,
        wheelAngle: 0,
        carrotsLeft: List.filled(8, true),
        planted: const [0.0, 2.5],
      );
      expect(r.kind, KnifeThrowKind.planted);
      expect(r.carrotIndex, isNull);
    });

    test('kouto kont kouto: defèt, menm si kawòt la pre', () {
      const hit = math.pi / 2 - 3 * math.pi / 8; // pi/8, sou kawòt 0
      final r = KnifeRules.resolveThrow(
        entryAngle: math.pi / 2,
        wheelAngle: 3 * math.pi / 8,
        carrotsLeft: List.filled(8, true),
        planted: [hit + 0.05],
      );
      expect(r.kind, KnifeThrowKind.clash);
    });

    test('kawòt ki deja soti a pa ka touche ankò', () {
      final carrots = List.filled(8, true)..[0] = false;
      final r = KnifeRules.resolveThrow(
        entryAngle: math.pi / 2,
        wheelAngle: 3 * math.pi / 8,
        carrotsLeft: carrots,
        planted: const [],
      );
      expect(r.kind, KnifeThrowKind.planted);
    });

    test('advèsè a lanse anlè (-pi/2), menm règ yo', () {
      // Kawòt 4 a 9pi/8; wou a -13pi/8 mete l anlè (-pi/2).
      final r = KnifeRules.resolveThrow(
        entryAngle: -math.pi / 2,
        wheelAngle: -13 * math.pi / 8,
        carrotsLeft: List.filled(8, true),
        planted: const [],
      );
      expect(r.kind, KnifeThrowKind.carrot);
      expect(r.carrotIndex, 4);
    });

    test('diferans angilè a vlope sou 2pi', () {
      expect(
          KnifeRules.angleDiff(0.1, 2 * math.pi - 0.1), closeTo(0.2, 0.0001));
      expect(KnifeRules.angleDiff(0, math.pi), closeTo(math.pi, 0.0001));
    });

    test('wou a vire ak vitès Rapide a depi lè kòmansman an', () {
      final start = DateTime.utc(2026, 12, 19, 16);
      final angle = KnifeRules.wheelAngleAt(
        startAngle: 0.5,
        startedAt: start,
        at: start.add(const Duration(seconds: 10)),
      );
      expect(angle, closeTo(0.5 + 13.2, 0.0001));
    });

    test('plis score genyen, egalite san gayan', () {
      expect(KnifeRules.winnerIsX(30, 20), isTrue);
      expect(KnifeRules.winnerIsX(10, 40), isFalse);
      expect(KnifeRules.winnerIsX(20, 20), isNull);
    });
  });

  group('Knife Hit eta sèvè a', () {
    test('fromJson: lis rete yo, score, tou, meni', () {
      final st = KnifeState.fromJson({
        'phase': 'active',
        'i_am_x': false,
        'my_turn': true,
        'ready_x': true,
        'ready_o': true,
        'carrots_left': [true, false, true, true, true, true, true, true],
        'knives_x': [0.5, 1.2],
        'knives_o': [2.0],
        'score_x': 10,
        'score_o': 20,
        'thrown_x': 2,
        'thrown_o': 3,
        'start_angle': 0.25,
        'started_at': '2026-12-19T21:00:00Z',
        'deadline': '2026-12-19T21:01:00Z',
        'server_now': '2026-12-19T21:00:10Z',
        'last_event': 'carrot',
        'last_angle': 2.0,
        'last_by_x': false,
        'last_carrot': 1,
        'seq': 7,
        'winner_is_me': null,
        'finished': false,
      });
      expect(st.myScore, 20);
      expect(st.otherScore, 10);
      expect(st.myLeft, 5);
      expect(st.otherLeft, 6);
      expect(st.myKnives, [2.0]);
      expect(st.carrotsLeft[1], isFalse);
      expect(st.isMenu, isFalse);
      expect(st.myTurn, isTrue);
    });

    test('sesyon knife_hit la rekonèt, non an Knife Hit', () {
      final s = GameSession.fromRow({
        'id': 'a',
        'conversation_id': 'b',
        'game': 'knife_hit',
        'status': 'active',
        'inviter_id': 'x',
        'invitee_id': 'o',
        'x_player_id': 'x',
        'o_player_id': 'o',
        'board': '.........',
        'round': 1,
        'score_x': 0,
        'score_o': 0,
        'draws': 0,
      });
      expect(s.isKnife, isTrue);
      expect(s.gameName, 'Knife Hit');
    });
  });

  group('Knife Hit tèks 4 lang + ikon', () {
    test('tout kle yo la nan 4 lang yo, okenn « Vous »', () {
      const keys = [
        'gameKnife',
        'knifeSubtitle',
        'knifeAim',
        'knifeMinute',
        'knifeCarrotsChip',
        'knifeEach',
        'knifeRuleCarrot',
        'knifeRuleMiss',
        'knifeRuleClash',
        'knifeRuleEight',
        'knifeSound',
        'knifeVibration',
        'knifePlay',
        'knifeWaitingReady',
        'knifeReadyOther',
        'knifeThrow',
        'knifeYourTurn',
        'knifeClash',
        'knifeTimeUp',
        'knifeTime',
        'knifeWin',
        'knifeDraw',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final k in keys) {
          final v = AppSettings.instance.t(k);
          expect(v, isNot(k), reason: '$lang $k manke');
          expect(v.contains('Vous'), isFalse, reason: '$lang $k');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });

    testWidgets('ikon Knife Hit la desine san erè', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Center(child: KnifeLogo()))),
      );
      expect(find.byType(KnifeLogo), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('paramèt Son/Vibrasyon yo la, dous epi kout', (tester) async {
      expect(GameFx.sound.value, isTrue);
      expect(GameFx.vibrate.value, isTrue);
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: GameFxToggles())),
      );
      expect(find.byType(GameFxToggles), findsOneWidget);
      expect(tester.takeException(), isNull);
      final fx = File('lib/game_fx.dart').readAsStringSync();
      expect(fx, contains('lightImpact'));
      expect(fx, isNot(contains('heavyImpact')));
      for (final f in [
        'lib/game_page.dart',
        'lib/kat_page.dart',
        'lib/balon_page.dart',
        'lib/kesyon_page.dart',
        'lib/vrai_page.dart',
        'lib/ludo_page.dart',
        'lib/knife_page.dart',
      ]) {
        expect(File(f).readAsStringSync(), contains('GameFx.play'), reason: f);
      }
    });

    test('mise à jour: silansye, opsyonèl, obligatwa apre 3 jou', () {
      final now = DateTime.utc(2026, 12, 19, 16);
      UpdateInfo info(int build, String url, DateTime? released) => UpdateInfo(
            latestBuild: build,
            latestVersion: '1.0.2',
            downloadUrl: url,
            releasedAt: released,
          );
      // Menm vèsyon an oswa lyen vid: silansye.
      expect(info(kCurrentBuild, 'https://x', now).decide(now),
          UpdateDecision.none);
      expect(info(kCurrentBuild + 1, '', now).decide(now), UpdateDecision.none);
      // Nouvo vèsyon fre: opsyonèl, « Plus tard » posib.
      expect(info(kCurrentBuild + 1, 'https://x', now).decide(now),
          UpdateDecision.optional);
      expect(
          info(kCurrentBuild + 1, 'https://x',
                  now.subtract(const Duration(days: 2, hours: 23)))
              .decide(now),
          UpdateDecision.optional);
      // Apre 3 jou: obligatwa.
      expect(
          info(kCurrentBuild + 1, 'https://x',
                  now.subtract(const Duration(days: 3, minutes: 1)))
              .decide(now),
          UpdateDecision.mandatory);
    });

    test('tèks mise à jour yo nan 4 lang yo', () {
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final k in [
          'updateTitle',
          'updateBody',
          'updateNow',
          'updateLater',
          'updateMandatory',
        ]) {
          expect(AppSettings.instance.t(k), isNot(k), reason: '$lang $k');
        }
      }
      AppSettings.instance.language.value = 'fr';
      expect(AppSettings.instance.t('updateNow'), 'Mettre à jour');
      expect(AppSettings.instance.t('updateLater'), 'Plus tard');
    });

    test('akèy: Discussions pa sote, okenn rezèv avèg', () {
      final shell = File('lib/shell_page.dart').readAsStringSync();
      expect(shell, isNot(contains('SizedBox(height: 94)')));
      expect(shell, isNot(contains('waitingBanner')));
      expect(shell, contains('AnimatedSize('));
    });

    test('koreksyon #59: sans kouto, wou pi piti, kouto lwen', () {
      // Kouto anba a pwente anlè (0), kouto anlè a pwente anba (pi).
      expect(KnifeArenaGeometry.knifeRotation(mine: true), 0);
      expect(KnifeArenaGeometry.knifeRotation(mine: false), math.pi);
      const size = Size(350, KnifeArenaGeometry.arenaHeight);
      final r = KnifeArenaGeometry.wheelRadius(size);
      // Pi piti pase Build #59 la (0.295 * 350 = 103.25).
      expect(r, lessThan(350 * 0.295));
      expect(r * 2, lessThan(175));
      // Pwent la lwen bò wou a: plis pase yon longè kouto.
      final gap = KnifeArenaGeometry.readyTipDistance(r) - r;
      expect(gap, greaterThan(KnifeArenaGeometry.knifeLength));
      // Manch la rete anndan arèn nan.
      final end = KnifeArenaGeometry.readyTipDistance(r) +
          KnifeArenaGeometry.knifeLength;
      expect(end, lessThan(KnifeArenaGeometry.arenaHeight / 2));
      final page = File('lib/knife_page.dart').readAsStringSync();
      expect(page, contains("ValueKey('knife-arena-tap')"));
      expect(page, isNot(contains('mine ? math.pi : 0')));
      expect(page, isNot(contains('flightMine ? math.pi : 0')));
    });

    testWidgets('bouton LANCER a gwo, etikèt vizib, klikab vre',
        (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: KnifeThrowButton(
                label: 'LANCER',
                onPressed: () => taps++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('LANCER'), findsOneWidget);
      final size =
          tester.getSize(find.byKey(const ValueKey('knife-throw-button')));
      expect(size.height, 64);
      expect(size.width, greaterThan(300));
      await tester.tap(find.text('LANCER'));
      await tester.pump();
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    test('kat la nan Amis + Couple, tablo a branche', () {
      final page = File('lib/game_page.dart').readAsStringSync();
      expect("game: 'knife_hit'".allMatches(page).length, 2);
      expect(page, contains('KnifeTable('));
      expect(page, contains('KnifeLogo()'));
    });

    // Koreksyon lanse 2026-12-19: bouton LANCER a te parèt mò
    // paske knife_angle_diff te sèvi ak mod(double, double),
    // ki pa egziste nan PostgreSQL, epi kliyan an te vale erè a.
    test('sik konplè: 16 lanse, tou pa lòt, stok, score, gayan', () {
      var carrots = List<bool>.filled(8, true);
      final planted = <double>[];
      var scoreX = 0;
      var scoreO = 0;
      var thrownX = 0;
      var thrownO = 0;
      // Chak lanse vize yon kawòt diferan: wou a vire pou kawòt
      // (tour % 8) tonbe egzakteman sou pwen antre jwè a.
      for (var tour = 0; tour < 16; tour++) {
        final xTurn = tour.isEven;
        final entry = xTurn ? math.pi / 2 : -math.pi / 2;
        final carrot = tour % 8;
        final wheel = entry - KnifeRules.carrotAngle(carrot);
        final r = KnifeRules.resolveThrow(
          entryAngle: entry,
          wheelAngle: wheel,
          carrotsLeft: carrots,
          planted: planted,
        );
        if (xTurn) {
          thrownX++;
        } else {
          thrownO++;
        }
        if (tour < 8) {
          // Premye 8 lanse yo: chak touche kawòt li, +10.
          expect(r.kind, KnifeThrowKind.carrot, reason: 'tour $tour');
          expect(r.carrotIndex, carrot);
          carrots[carrot] = false;
          planted.add(r.angle);
          if (xTurn) {
            scoreX += KnifeRules.carrotPoints;
          } else {
            scoreO += KnifeRules.carrotPoints;
          }
        } else {
          // Kawòt yo fini: lanse yo plante oswa frape kouto,
          // score a pa monte ankò.
          expect(r.kind, isNot(KnifeThrowKind.carrot),
              reason: 'tour $tour');
          if (r.kind == KnifeThrowKind.planted) planted.add(r.angle);
        }
        expect(thrownX, lessThanOrEqualTo(KnifeRules.knivesEach));
        expect(thrownO, lessThanOrEqualTo(KnifeRules.knivesEach));
      }
      expect(thrownX, 8);
      expect(thrownO, 8);
      expect(scoreX, 40);
      expect(scoreO, 40);
      expect(KnifeRules.winnerIsX(scoreX, scoreO), isNull);
      expect(carrots.every((c) => !c), isTrue);
    });

    test('erè lanse a parèt klè, pa janm silans, pa bouton mò', () {
      final page = File('lib/knife_page.dart').readAsStringSync();
      // Okenn catch vid nan paj Knife la ankò.
      expect(page, isNot(contains('catch (_)')));
      // Erè aksyon an montre mesaj la epi rafrechi eta a.
      expect(page, contains("SnackBar(content: Text(t('error')))"));
      expect(page, contains("logError('knife_action', e)"));
      // Bouton an branche sou RPC a, arèn nan tou.
      expect('_onThrowPressed'.allMatches(page).length, greaterThanOrEqualTo(3));
      expect(page, contains('pressedAtMs: pressedAtMs'));
    });

    test('SQL koreksyon an: atan2, okenn mod double', () {
      final sql = File('../sql-knife-koreksyon-lanse-v1.sql')
          .readAsStringSync();
      expect(sql, contains('atan2(sin(p_a - p_b), cos(p_a - p_b))'));
      expect(sql, isNot(contains(':= mod(')));
      expect(sql, contains('create or replace function public.knife_throw'));
      final orig = File('../sql-knife-hit-v1.sql').readAsStringSync();
      expect(orig, isNot(contains(':= mod(')));
    });
  });
}
