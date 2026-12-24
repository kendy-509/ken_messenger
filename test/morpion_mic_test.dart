import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_mic.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/morpion_page.dart';
import 'package:ken_messenger/morpion_service.dart';

String boardWith(Map<int, String> marks) {
  final cells = List.filled(100, '.');
  marks.forEach((i, m) => cells[i] = m);
  return cells.join();
}

GameSession morpionSession() => const GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'morpion',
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
      scoreX: 2,
      scoreO: 1,
      draws: 0,
    );

void main() {
  group('Morpion 5 règ yo', () {
    test('5 an liy orizontal, vètikal, 2 dyagonal', () {
      final h = boardWith({20: 'X', 21: 'X', 22: 'X', 23: 'X', 24: 'X'});
      expect(MorpionRules.winningLineThrough(h, 24, 'X'),
          [20, 21, 22, 23, 24]);
      final v = boardWith({5: 'O', 15: 'O', 25: 'O', 35: 'O', 45: 'O'});
      expect(MorpionRules.winningLineThrough(v, 45, 'O'),
          [5, 15, 25, 35, 45]);
      final d1 = boardWith({0: 'X', 11: 'X', 22: 'X', 33: 'X', 44: 'X'});
      expect(MorpionRules.winningLineThrough(d1, 44, 'X'),
          [0, 11, 22, 33, 44]);
      final d2 = boardWith({60: 'X', 51: 'X', 42: 'X', 33: 'X', 24: 'X'});
      expect(MorpionRules.winningLineThrough(d2, 24, 'X'),
          [24, 33, 42, 51, 60]);
    });

    test('4 sèlman pa genyen, liy koupe pa genyen', () {
      final four = boardWith({20: 'X', 21: 'X', 22: 'X', 23: 'X'});
      expect(MorpionRules.winningLineThrough(four, 23, 'X'), isNull);
      final cut =
          boardWith({20: 'X', 21: 'X', 22: 'O', 23: 'X', 24: 'X', 25: 'X'});
      expect(MorpionRules.winningLineThrough(cut, 25, 'X'), isNull);
    });

    test('6 an liy: 5 kaz ki gen kaz jwe a', () {
      final six =
          boardWith({20: 'X', 21: 'X', 22: 'X', 23: 'X', 24: 'X', 25: 'X'});
      final line = MorpionRules.winningLineThrough(six, 25, 'X');
      expect(line, isNotNull);
      expect(line!.length, 5);
      expect(line.contains(25), isTrue);
    });

    test('egalite tab plen, eta sèvè a li byen', () {
      expect(MorpionRules.isDraw('X' * 100), isTrue);
      expect(MorpionRules.isDraw(MorpionRules.emptyBoard), isFalse);
      final st = MorpionState.fromJson({
        'board': boardWith({0: 'X', 99: 'O'}),
        'winning_line': null,
        'last_cell': 99,
        'seq': 3,
        'status': 'active',
        'turn_id': 'a',
        'winner_id': null,
      });
      expect(st.countOf('X'), 1);
      expect(st.countOf('O'), 1);
      expect(st.lastCell, 99);
      expect(morpionSession().isMorpion, isTrue);
      expect(morpionSession().gameName, 'Morpion 5');
    });
  });

  group('Morpion tab la chita san defile', () {
    testWidgets('ti telefòn 360x640: tout tab la vizib, zewo defile',
        (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final st = MorpionState(
        board: boardWith({44: 'X', 45: 'O', 55: 'X'}),
        winningLine: null,
        lastCell: 55,
        seq: 3,
        status: 'active',
        turnId: 'a',
        winnerId: null,
      );
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: MorpionTable(
              dark: true,
              session: morpionSession(),
              myName: 'Kendy',
              otherName: 'Chelo',
              initialState: st,
            ),
          ),
        ),
      ));
      await tester.pump();
      expect(find.byType(GridView), findsOneWidget);
      expect(find.byType(ListView), findsNothing);
      expect(tester.takeException(), isNull);
      // Tab la kare epi li rete anndan ekran an nèt.
      final grid = tester.getRect(find.byType(GridView));
      expect(grid.width, closeTo(grid.height, 1));
      expect(grid.bottom, lessThanOrEqualTo(640));
      expect(grid.right, lessThanOrEqualTo(360));
    });
  });

  group('Mikwo jwèt la', () {
    testWidgets('signe fèmen pa defò, etikèt louvri a la',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: GameVoiceButton(sessionId: 's1')),
      ));
      await tester.pump();
      expect(find.byIcon(Icons.mic_off_rounded), findsOneWidget);
      expect(find.byIcon(Icons.mic_rounded), findsNothing);
      expect(
          find.bySemanticsLabel(
              AppSettings.instance.t('gameMicOpen')),
          findsOneWidget);
    });

    test('kle Morpion + mikwo yo egziste nan 4 lang yo', () {
      const keys = [
        'gameMorpion',
        'morpionSubtitle',
        'morpionMoves',
        'morpionPlace',
        'gameMicOpen',
        'gameMicClose',
        'gameMicConnecting',
        'gameMicPermission',
        'gameMicUnavailable',
        'gameMuteOpponent',
        'gameUnmuteOpponent',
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
