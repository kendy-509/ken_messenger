import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/kesyon_service.dart';

void main() {
  group('Kesyon kè eta maske', () {
    test('anvan revelasyon, repons patnè a pa la', () {
      final st = KesyonState.fromJson({
        'phase': 'question',
        'level': 'konplis',
        'question': 'Q?',
        'idx': 2,
        'total': 10,
        'my_answer': 'mwen',
        'other_answered': true,
        'other_answer': null,
        'my_passed': false,
        'other_passed': false,
        'together': 2,
        'passed': 0,
      });
      expect(st.iAnswered, isTrue);
      expect(st.otherAnswered, isTrue);
      expect(st.otherAnswer, isNull);
      expect(st.index, 2);
    });

    test('pase konte kòm reponn, revelasyon montre toude', () {
      final st = KesyonState.fromJson({
        'phase': 'reveal',
        'my_answer': null,
        'my_passed': true,
        'other_answer': 'li',
        'other_passed': false,
        'together': 3,
        'passed': 1,
      });
      expect(st.iAnswered, isTrue);
      expect(st.otherAnswer, 'li');
      expect(st.together, 3);
    });

    test('tou chwazi nivo: pati + i_choose', () {
      final mine = KesyonState.fromJson(
          {'phase': 'level', 'part': 1, 'i_choose': true});
      expect(mine.part, 1);
      expect(mine.iChoose, isTrue);
      final other = KesyonState.fromJson(
          {'phase': 'level', 'part': 2, 'i_choose': false});
      expect(other.part, 2);
      expect(other.iChoose, isFalse);
      // Ansyen sèvè san v2: toude ka chwazi.
      final oldServer = KesyonState.fromJson({'phase': 'level'});
      expect(oldServer.iChoose, isTrue);
      expect(oldServer.part, 1);
    });

    test('sesyon kesyon_ke rekonèt', () {
      final s = GameSession.fromRow({
        'id': 's1',
        'conversation_id': 'c1',
        'game': 'kesyon_ke',
        'status': 'active',
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
      });
      expect(s.isKesyon, isTrue);
      expect(s.gameName, 'Questions du cœur');
    });
  });

  group('Tradiksyon Kesyon kè', () {
    test('kle yo egziste nan 4 lang yo', () {
      const keys = [
        'kesyonSubtitle',
        'kesyonChooseLevel',
        'kesyonDous',
        'kesyonKonplis',
        'kesyonPikan',
        'kesyonPass',
        'kesyonNext',
        'kesyonTogether',
        'kesyonYourTurnChoose',
        'kesyonOtherChoosing',
        'kesyonWaitingChoice',
        'kesyonPart',
        'kesyonLevelHint',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key), reason: '$lang/$key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
