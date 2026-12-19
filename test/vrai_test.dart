import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/vrai_service.dart';

void main() {
  test('sesyon vrai_amour rekonèt', () {
    final s = GameSession.fromRow({
      'id': 's1',
      'conversation_id': 'c1',
      'game': 'vrai_amour',
      'status': 'active',
      'inviter_id': 'a',
      'invitee_id': 'b',
      'x_player_id': 'a',
      'o_player_id': 'b',
      'board': '.........',
    });
    expect(s.isVrai, isTrue);
    expect(s.isKesyon, isFalse);
    expect(s.gameName, 'Vrai Amour');
  });

  test('eta Vrai Amour: chwa vizib, istwa, tou', () {
    final st = VraiState.fromJson({
      'phase': 'reveal',
      'question': "Qu'est-ce qui te fait fondre chez [Son prénom] ?",
      'choices': ['Son sourire', 'Sa voix'],
      'idx': 2,
      'total': 10,
      'i_choose': false,
      'choice_idx': 1,
      'passed': false,
      'answered': 3,
      'passed_count': 0,
      'history': [
        {
          'question': 'Q1',
          'choice': 'Son sourire',
          'mine': true,
          'passed': false,
        },
      ],
    });
    expect(st.phase, 'reveal');
    expect(st.choiceIndex, 1);
    expect(st.iChoose, isFalse);
    expect(st.choices.length, 2);
    expect(st.history.single.mine, isTrue);
  });

  test('kle Vrai Amour yo nan 4 lang yo', () {
    const keys = [
      'gameVrai',
      'vraiSubtitle',
      'vraiQuestion',
      'vraiYourTurn',
      'vraiChoosing',
      'vraiChose',
      'vraiPass',
      'vraiPassed',
      'vraiNext',
      'vraiSeeResult',
      'vraiDone',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      for (final k in keys) {
        expect(AppSettings.instance.t(k), isNot(k),
            reason: '$k manke an $lang');
      }
    }
    AppSettings.instance.language.value = 'fr';
  });
}
