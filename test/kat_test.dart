import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/kat_service.dart';

void main() {
  group('Kat lojik', () {
    test('valè kat yo: A=1, J=11, Q=12, K=13', () {
      expect(katCardValue('AS'), 1);
      expect(katCardValue('7H'), 7);
      expect(katCardValue('10D'), 10);
      expect(katCardValue('JC'), 11);
      expect(katCardValue('QD'), 12);
      expect(katCardValue('KS'), 13);
      expect(katCardRank('10D'), '10');
      expect(katCardRed('QH'), isTrue);
      expect(katCardRed('QS'), isFalse);
    });

    test('manje: menm valè, sòm, plizyè gwoup', () {
      expect(katCanPartition([12], 12), isTrue); // Q manje Q
      expect(katCanPartition([3, 1], 4), isTrue); // 3+1 ak yon 4
      expect(katCanPartition([9, 4, 5], 9), isTrue); // 9 + (4+5)
      expect(katCanPartition([6, 6, 3, 3], 9), isTrue);
      expect(katCanPartition([8, 7, 2, 1], 9), isTrue);
      expect(katCanPartition([7, 3], 10), isTrue); // pil Bati 10
      expect(katCanPartition([7, 4], 10), isFalse);
      expect(katCanPartition([5], 9), isFalse);
      expect(katCanPartition([], 9), isTrue);
    });

    test('KatState li tab la, pil yo ak skor match la', () {
      final st = KatState.fromRow({
        'table_groups': [
          {
            'cards': ['7H', '3S'],
            'value': 10,
            'build': true,
            'owner': 'a',
          },
          {
            'cards': ['QD'],
            'value': 12,
            'build': false,
            'owner': null,
          },
        ],
        'pile_x': 3,
        'pile_o': 0,
        'hand_x': 4,
        'hand_o': 4,
        'deck_count': 28,
        'match_x': 0,
        'match_o': 3,
        'men': 1,
        'last_action': null,
        'turn_id': 'b',
      });
      expect(st.groups.length, 2);
      expect(st.groups.first.isBuild, isTrue);
      expect(st.groups.first.value, 10);
      expect(st.tableCards, 3);
      expect(st.pileX, 3);
      expect(st.matchO, 3);
      expect(st.men, 1);
      // Tou a nan eta tab la menm: pa rete kole toude bò.
      expect(st.turnId, 'b');
    });

    test('bati sou bati: pil 11 + kat 2 = pil 13', () {
      // Valè nouvo pil la = kat la + sòm gwoup chwazi yo,
      // pil Bati ladan yo tou; manje l ak yon K (13).
      final buildValue = katCardValue('2H') + 11;
      expect(buildValue, 13);
      expect(katCanPartition([buildValue], katCardValue('KS')), isTrue);
    });

    test('skor egzak: 26-26 egalite, 25 pèdi', () {
      String winner(int pileX, int pileO) =>
          pileX > pileO ? 'x' : (pileO > pileX ? 'o' : 'draw');
      expect(winner(26, 26), 'draw');
      expect(winner(25, 27), 'o');
      expect(winner(27, 25), 'x');
    });
  });

  group('Tradiksyon Kat', () {
    test('kle Kat yo egziste nan 4 lang yo', () {
      const keys = [
        'katSubtitle',
        'katDeposit',
        'katBuild',
        'katCapture',
        'katOnTable',
        'katTableEmpty',
        'katMyCards',
        'katChooseCard',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key),
              reason: '$lang/$key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
