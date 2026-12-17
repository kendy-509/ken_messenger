import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';

void main() {
  group('Tic-Tac-Toe lojik', () {
    test('liy gayan orizontal, vètikal, dyagonal', () {
      expect(ticTacToeWinningLine('XXX......'), [0, 1, 2]);
      expect(ticTacToeWinningLine('O..O..O..'), [0, 3, 6]);
      expect(ticTacToeWinningLine('X...X...X'), [0, 4, 8]);
      expect(ticTacToeWinningLine('..O.O.O..'), [2, 4, 6]);
    });

    test('pa gen gayan, egalite', () {
      expect(ticTacToeWinningLine('XO.XO....'), isNull);
      expect(ticTacToeIsDraw('XOXXOOOXX'), isTrue);
      expect(ticTacToeIsDraw('XXXOO....'), isFalse);
      expect(ticTacToeIsDraw('.........'), isFalse);
    });
  });

  group('GameSession', () {
    test('fromRow li skor, liy gayan ak estati a', () {
      final s = GameSession.fromRow({
        'id': 's1',
        'conversation_id': 'c1',
        'status': 'finished',
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
        'turn_id': null,
        'board': 'XXXOO....',
        'winner_id': 'a',
        'winning_line': [0, 1, 2],
        'rematch_requested_by': null,
        'round': 2,
        'score_x': 3,
        'score_o': 1,
        'draws': 1,
      });
      expect(s.isFinished, isTrue);
      expect(s.markOf('a'), 'X');
      expect(s.markOf('b'), 'O');
      expect(s.scoreOf('a'), 3);
      expect(s.winningLine, [0, 1, 2]);
      expect(s.round, 2);
    });
  });

  group('Tradiksyon jwèt', () {
    test('kle jwèt yo egziste nan 4 lang yo', () {
      const keys = [
        'gameFriends',
        'gameCouple',
        'gameEnter',
        'gameRefuse',
        'gameYourTurn',
        'gameYouWin',
        'gameRematch',
        'gameLeave',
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
