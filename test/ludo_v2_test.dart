import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/ludo_page.dart';
import 'package:ken_messenger/ludo_service.dart';

void main() {
  group('Ken Ludo v2 oryantasyon', () {
    test('chak jwè wè pwòp baz li anba, advèsè a anlè', () {
      // Jwè X: rotasyon 180°, baz ble li (kanonik anwo agòch) anba.
      final rotateX = ludoRotateFor(true);
      final myBaseX = ludoPawnViewCell(true, LudoRules.base, 0, rotateX);
      final otherBaseX = ludoPawnViewCell(false, LudoRules.base, 0, rotateX);
      expect(myBaseX.$2, greaterThan(7)); // anba
      expect(otherBaseX.$2, lessThan(7)); // anlè

      // Jwè O: san rotasyon, baz woz li (kanonik anba adwat) anba.
      final rotateO = ludoRotateFor(false);
      final myBaseO = ludoPawnViewCell(false, LudoRules.base, 0, rotateO);
      final otherBaseO = ludoPawnViewCell(true, LudoRules.base, 0, rotateO);
      expect(myBaseO.$2, greaterThan(7));
      expect(otherBaseO.$2, lessThan(7));

      // Menm kaz kanonik la parèt envès sou de telefòn yo.
      final cellX = ludoPawnViewCell(true, 10, 0, rotateX);
      final cellO = ludoPawnViewCell(true, 10, 0, rotateO);
      expect(cellX.$1, 14 - cellO.$1);
      expect(cellX.$2, 14 - cellO.$2);
    });

    test('mak destinasyon: baz -> depa, deyò -> +dez', () {
      expect(ludoDestinationProgress(LudoRules.base, 6), 0);
      expect(ludoDestinationProgress(10, 3), 13);
      expect(ludoDestinationProgress(10, 4), 14);
      expect(ludoDestinationProgress(50, 6), 56);
    });
  });

  group('Ken Ludo v2 koule vrè Ludo', () {
    test('6: chwa soti nouvo pyon OSWA mache ak youn deyò pa 6', () {
      const mine = [-1, 10, -1, 56];
      const theirs = [-1, -1, -1, -1];
      final legal = LudoRules.legalPawns(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        dice: 6,
      );
      expect(legal, containsAll([0, 1, 2]));
      expect(legal, isNot(contains(3))); // fini deja
      final out = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 6,
      );
      expect(out.mine[0], 0);
      expect(out.extraTurn, isTrue);
      final walk = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 1,
        dice: 6,
      );
      expect(walk.mine[1], 16);
    });

    test('san 6 pyon baz pa soti; okenn mouvman legal = pase', () {
      const mine = [-1, -1, -1, -1];
      const theirs = [5, -1, -1, -1];
      expect(
        LudoRules.legalPawns(mine: mine, theirs: theirs, iAmX: true, dice: 4),
        isEmpty,
      );
    });

    test('kaptire voye advèsè lakay + tou anplis; sekirite pwoteje', () {
      const mine = [11, -1, -1, -1];
      const theirs = [40, -1, -1, -1]; // absoli 14 toude
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 3,
      );
      expect(r.captured, isTrue);
      expect(r.theirs[0], LudoRules.base);
      expect(r.extraTurn, isTrue);
      // Zetwal absoli 8: pa gen kaptire.
      const mine2 = [5, -1, -1, -1];
      const theirs2 = [34, -1, -1, -1];
      final r2 = LudoRules.applyMove(
        mine: mine2,
        theirs: theirs2,
        iAmX: true,
        pawn: 0,
        dice: 3,
      );
      expect(r2.captured, isFalse);
      expect(r2.theirs[0], 34);
    });

    test('blokaj 2 pyon enpasab epi enkaptirab', () {
      const mine = [11, 9, -1, -1];
      const theirs = [40, 40, -1, -1]; // blòk absoli 14
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 3,
        ),
        isFalse,
      ); // tonbe sou blòk la
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 1,
          dice: 6,
        ),
        isFalse,
      ); // pase sou blòk la
    });

    test('fini egzak sèlman; 4 pyon lakay genyen', () {
      const mine = [53, 56, 56, 56];
      const theirs = [-1, -1, -1, -1];
      expect(
        LudoRules.canMove(
          mine: mine,
          theirs: theirs,
          iAmX: true,
          pawn: 0,
          dice: 4,
        ),
        isFalse,
      );
      final r = LudoRules.applyMove(
        mine: mine,
        theirs: theirs,
        iAmX: true,
        pawn: 0,
        dice: 3,
      );
      expect(r.pawnFinished, isTrue);
      expect(r.won, isTrue);
      expect(r.extraTurn, isFalse); // pati a fini
    });
  });

  group('Ken Ludo v2 non yo san Vous', () {
    test('tèks Ludo yo pa di Vous nan okenn lang', () {
      final src = File('lib/ludo_page.dart').readAsStringSync();
      expect(src.contains("t('you')"), isFalse);
      expect(src.contains('Ken Messenger'), isTrue);
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in [
          'ludoRollHint',
          'ludoTapDice',
          'ludoChoosePawn',
          'ludoSubtitle',
        ]) {
          final value = AppSettings.instance.t(key).toLowerCase();
          expect(value.contains('vous'), isFalse, reason: '$lang $key');
          expect(value, isNot(key), reason: '$lang $key manke');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
