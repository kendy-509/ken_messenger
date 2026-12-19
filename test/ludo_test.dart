import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/ludo_page.dart';
import 'package:ken_messenger/ludo_service.dart';

void main() {
  group('Ken Ludo règ yo', () {
    test('6 pou soti pyon, san 6 pyon baz pa bouje', () {
      const mine = [-1, -1, -1, -1];
      const theirs = [-1, -1, -1, -1];
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 5),
        isEmpty,
      );
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 6),
        [0, 1, 2, 3],
      );
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 2,
        dice: 6,
      );
      expect(r.mine[2], 0);
      expect(r.extraTurn, isTrue); // 6 = jwe ankò
    });

    test('kaptire: tonbe sou pyon advèsè voye l baz + tou anplis', () {
      // X pyon 0 sou pwogrè 10 (absoli 10), dez 3 -> absoli 13?
      // 13 se kaz sekirite, kidonk pran egzanp absoli 14: O pwogrè
      // (14 - 26) mod 52 = 40.
      const mine = [11, -1, -1, -1];
      const theirs = [40, -1, -1, -1];
      expect(LudoRules.absoluteCell(true, 14), 14);
      expect(LudoRules.absoluteCell(false, 40), 14);
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 3,
      );
      expect(r.captured, isTrue);
      expect(r.theirs[0], -1);
      expect(r.extraTurn, isTrue);
    });

    test('kaz sekirite pwoteje: pa gen kaptire sou zetwal/depa', () {
      // Absoli 8 = zetwal sekirite. O pwogrè (8-26) mod 52 = 34.
      const mine = [5, -1, -1, -1];
      const theirs = [34, -1, -1, -1];
      expect(LudoRules.isSafe(true, 8), isTrue);
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 3,
      );
      expect(r.captured, isFalse);
      expect(r.theirs[0], 34);
      expect(r.extraTurn, isFalse);
    });

    test('blòk 2 pyon advèsè pa ka pase ni tonbe sou li', () {
      // Blòk O sou absoli 14 (pwogrè 40,40).
      const mine = [11, 12, -1, -1];
      const theirs = [40, 40, -1, -1];
      // Tonbe sou blòk la (11+3=14): entèdi.
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 3,
        ),
        isFalse,
      );
      // Pase sou blòk la (12+4=16, pase 14): entèdi.
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 1,
          dice: 4,
        ),
        isFalse,
      );
      // Kanpe anvan blòk la (11+2=13 sekirite): legal.
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 2,
        ),
        isTrue,
      );
    });

    test('blòk advèsè sou depa a bloke soti pyon baz', () {
      // O blòk sou absoli 0 = depa X: pwogrè O (0-26) mod 52 = 26.
      const mine = [-1, -1, -1, -1];
      const theirs = [26, 26, -1, -1];
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 6),
        isEmpty,
      );
    });

    test('fini egzakteman: depase lakay pa legal, egzak = tou anplis', () {
      const mine = [54, 53, 56, 56];
      const theirs = [-1, -1, -1, -1];
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 3,
        ),
        isFalse,
      ); // 54+3=57 depase
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 2,
        ),
        isTrue,
      ); // 54+2=56 egzak
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 2,
      );
      expect(r.pawnFinished, isTrue);
      expect(r.extraTurn, isTrue);
      expect(r.won, isFalse);
    });

    test('gayan: 4 pyon lakay fini pati a', () {
      const mine = [56, 56, 56, 53];
      const theirs = [10, -1, -1, -1];
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 3,
        dice: 3,
      );
      expect(r.won, isTrue);
      expect(r.extraTurn, isFalse);
    });

    test('pyon fini pa bouje ankò, okenn mouvman = lis vid', () {
      const mine = [56, 56, 56, 55];
      const theirs = [-1, -1, -1, -1];
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 6),
        isEmpty,
      );
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 1),
        [3],
      );
    });

    test('wout la: 52 kaz inik, depa X/O fas a fas', () {
      expect(ludoTrack.length, 52);
      expect(ludoTrack.toSet().length, 52);
      expect(ludoTrack[0], (1, 6));
      expect(ludoTrack[26], (13, 8));
      expect(ludoPawnCell(true, 0, 0), (1.0, 6.0));
      expect(ludoPawnCell(false, 0, 0), (13.0, 8.0));
      expect(ludoPawnCell(true, 51, 0), (1.0, 7.0));
      expect(ludoPawnCell(false, 55, 0), (9.0, 7.0));
    });
  });

  group('Ken Ludo eta + sesyon', () {
    test('sesyon ludo rekonèt, non an tradui', () {
      final s = GameSession.fromRow({
        'id': 's1',
        'conversation_id': 'c1',
        'game': 'ludo',
        'status': 'active',
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
        'board': '.........',
      });
      expect(s.isLudo, isTrue);
      expect(s.isVrai, isFalse);
      expect(s.gameName, 'Ken Ludo');
    });

    test('eta sèvè a: pyon, dez, legal, lakay', () {
      final st = LudoState.fromJson({
        'pawns_x': [0, 20, 56, -1],
        'pawns_o': [5, -1, -1, -1],
        'dice': 6,
        'phase': 'move',
        'i_am_x': true,
        'my_turn': true,
        'legal': [0, 1, 3],
        'last_event': 'rolled',
        'last_dice': 6,
        'seq': 7,
        'winner_is_me': null,
        'finished': false,
      });
      expect(st.myHome, 1);
      expect(st.otherHome, 0);
      expect(st.legal, [0, 1, 3]);
      expect(st.dice, 6);
    });

    test('lis Amis + Couple yo, Devine-moi absan', () {
      final src = File('lib/game_page.dart').readAsStringSync();
      final amis = src.substring(
          src.indexOf('if (_category == 0)'), src.indexOf('else ...['));
      final couple = src.substring(src.indexOf('else ...['),
          src.indexOf('Widget _categoryTab'));
      List<String> order(String section, List<String> keys) =>
          keys.toList()
            ..sort((a, b) =>
                section.indexOf(a).compareTo(section.indexOf(b)));
      // Amis: Tic-Tac-Toe, Cartes, Ballon, Ludo.
      expect(
          order(amis,
              ["'Tic-Tac-Toe'", 'gameKat', 'gameBalon', 'gameLudo']),
          ["'Tic-Tac-Toe'", 'gameKat', 'gameBalon', 'gameLudo']);
      // Couple: Questions du cœur, Ludo, Vrai Amour, Cartes,
      // Tic-Tac-Toe, Ballon (Kendy 2026-12-19).
      expect(
          order(couple, [
            'gameKesyon',
            'gameLudo',
            'gameVrai',
            'gameKat',
            "'Tic-Tac-Toe'",
            'gameBalon',
          ]),
          [
            'gameKesyon',
            'gameLudo',
            'gameVrai',
            'gameKat',
            "'Tic-Tac-Toe'",
            'gameBalon',
          ]);
      // Menm jwèt yo nan de kote yo: 2 kat chak, menm envitasyon.
      expect("game: 'ludo'".allMatches(src).length, 2);
      expect("game: 'kat'".allMatches(src).length, 2);
      expect("game: 'balon'".allMatches(src).length, 2);
      // Ludo ranplase Devine-moi nan Couple: kat la pa parèt ankò.
      expect(src, isNot(contains("t('gameDevin')")));
    });

    test('kle Ludo yo nan 4 lang yo', () {
      const keys = [
        'gameLudo',
        'ludoSubtitle',
        'ludoRoll',
        'ludoRollHint',
        'ludoChoosePawn',
        'ludoPlaying',
        'ludoNoMove',
        'ludoThreeSix',
        'ludoCaptured',
        'ludoPawnHome',
        'ludoExtra',
        'ludoPawn',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key), reason: '$lang/$key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });

    testWidgets('logo Ludo a parèt', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: LudoLogo())),
        ),
      );
      expect(find.byType(LudoLogo), findsOneWidget);
    });
  });
}
