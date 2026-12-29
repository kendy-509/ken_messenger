import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_questions.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/quiz_service.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/status_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

void main() {
  group('Ken Quiz Duel: eta maske sèvè a', () {
    test('vi kesyon an pa gen bon repons la', () {
      final st = QuizState.fromJson({
        'phase': 'question',
        'idx': 3,
        'total': 10,
        'category': 'musique',
        'question': 'Ki atis ki chante « Dekole » ?',
        'answers': ['J Perry', 'Carimi', 'Fantom', 'Wendyyy'],
        'seconds_left': 7.5,
        'duration_seconds': 10,
        'my_choice': null,
        'other_answered': true,
        'other_choice': null,
        'correct_index': null,
        'score_mine': 850,
        'score_other': 720,
        'removed_mine': [1, 3],
      });
      expect(st.phase, 'question');
      expect(st.index, 3);
      expect(st.correctIndex, isNull);
      expect(st.otherChoice, isNull);
      expect(st.otherAnswered, isTrue);
      expect(st.removedMine, [1, 3]);
      expect(st.iAnswered, isFalse);
    });

    test('vi reveal la montre bon repons la ak pwen yo', () {
      final st = QuizState.fromJson({
        'phase': 'reveal',
        'idx': 3,
        'total': 10,
        'category': 'musique',
        'question': 'Q',
        'answers': ['A', 'B', 'C', 'D'],
        'my_choice': 0,
        'other_choice': 1,
        'correct_index': 0,
        'my_points': 140,
        'other_points': 0,
        'score_mine': 990,
        'score_other': 720,
        'correct_mine': 7,
        'correct_other': 5,
      });
      expect(st.isReveal, isTrue);
      expect(st.correctIndex, 0);
      expect(st.myPoints, 140);
    });

    test('kategori yo gen kle tèks nan 4 lang yo', () {
      for (final key in quizCategoryKeys.values) {
        for (final lang in ['fr', 'ht', 'en', 'es']) {
          AppSettings.instance.language.value = lang;
          expect(AppSettings.instance.t(key), isNot(key),
              reason: '$key manke nan $lang');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });

    test('sesyon ken_quiz la rekonèt nan hub la', () {
      final s = GameSession.fromRow({
        'id': 's1',
        'conversation_id': 'c1',
        'game': 'ken_quiz',
        'status': 'active',
        'inviter_id': 'a',
        'invitee_id': 'b',
        'x_player_id': 'a',
        'o_player_id': 'b',
        'board': '.........',
        'round': 1,
        'score_x': 0,
        'score_o': 0,
        'draws': 0,
      });
      expect(s.isQuiz, isTrue);
      expect(s.gameName, 'Ken Quiz Duel');
    });
  });

  group('Ken Quiz Duel: kous « kesyon apre a » ant 2 jwè yo', () {
    test('patnè a deja pase kesyon an = pa yon vrè erè', () {
      // Senaryo foto Kendy a: toude peze « Question suivante »,
      // dezyèm lan resevwa quiz_not_reveal sou sèvè a.
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'quiz_not_reveal')),
          isTrue);
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'already_answered')),
          isTrue);
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'quiz_time_up')),
          isTrue);
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'quiz_not_question')),
          isTrue);
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'joker_already_used')),
          isTrue);
    });

    test('vrè erè yo rete vrè erè', () {
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'not_authenticated')),
          isFalse);
      expect(
          isBenignQuizRace(
              const PostgrestException(message: 'quiz_not_started')),
          isFalse);
      expect(isBenignQuizRace(Exception('rezo koupe')), isFalse);
    });
  });

  group('Panel admin Questions: fòm inifòm 3 jwèt yo', () {
    test('kesyon quiz ak bon repons make', () {
      final q = AdminQuestion.fromJson({
        'id': 7,
        'game': 'ken_quiz',
        'category': 'musique',
        'question_fr': 'Quel artiste chante « Dekole » ?',
        'question_ht': 'Ki atis ki chante « Dekole » ?',
        'answers_fr': ['J Perry', 'Carimi', 'Fantom', 'Wendyyy'],
        'answers_ht': ['J Perry', 'Carimi', 'Fantom', 'Wendyyy'],
        'correct_index': 0,
        'active': true,
      });
      expect(q.correctIndex, 0);
      expect(q.answersFr.length, 4);
    });

    test('kesyon Vrai Amour kenbe placeholder [Son prénom] la', () {
      final q = AdminQuestion.fromJson({
        'id': 3,
        'game': 'vrai_amour',
        'category': null,
        'question_fr': 'Qu\'est-ce qui te fait fondre chez [Son prénom] ?',
        'answers_fr': ['Son sourire', 'Sa voix'],
        'answers_ht': ['Souris li', 'Vwa li'],
        'correct_index': null,
        'active': true,
      });
      expect(q.questionFr, contains('[Son prénom]'));
      expect(q.correctIndex, isNull);
    });
  });

  group('Fèy statut yo: wotè otomatik', () {
    testWidgets('1 moun = fèy kout, statut la rete vizib dèyè',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final people = [
        StatusViewer(
          userId: 'u1',
          name: 'Kouz',
          photoUrl: null,
          viewedAt: DateTime.now(),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: StatusPeopleSheet(
                title: 'Vu par',
                emptyText: 'Personne',
                stream: Stream.value(people),
                icon: Icons.visibility_rounded,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Kouz'), findsOneWidget);
      final sheet = tester.getSize(find.byType(StatusPeopleSheet));
      // Ekran an 800 pt wotè: fèy la dwe rete anba 55% (440 pt)
      // epi byen pi kout pou 1 sèl moun.
      expect(sheet.height, lessThan(440));
      expect(sheet.height, lessThan(300));
    });
  });
}
