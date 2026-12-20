import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/knife_page.dart';
import 'package:ken_messenger/knife_service.dart';

GameSession _session() => const GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'knife_hit',
      status: 'finished',
      inviterId: 'me',
      inviteeId: 'other',
      xPlayerId: 'me',
      oPlayerId: 'other',
      turnId: null,
      board: '.........',
      winnerId: 'other',
      winningLine: null,
      rematchRequestedBy: null,
      round: 1,
      scoreX: 0,
      scoreO: 0,
      draws: 0,
    );

KnifeState _done({
  required bool iAmX,
  required int scoreX,
  required int scoreO,
  required bool? winnerIsMe,
  String event = 'done',
}) =>
    KnifeState(
      phase: 'done',
      iAmX: iAmX,
      myTurn: false,
      readyX: true,
      readyO: true,
      carrotsLeft: List.filled(8, true),
      knivesX: const [],
      knivesO: const [],
      scoreX: scoreX,
      scoreO: scoreO,
      thrownX: 8,
      thrownO: 8,
      startAngle: 0,
      startedAt: DateTime.utc(2026, 12, 20, 10),
      deadline: DateTime.utc(2026, 12, 20, 10, 1),
      serverNow: DateTime.utc(2026, 12, 20, 10, 1),
      lastEvent: event,
      lastAngle: null,
      lastByX: null,
      lastCarrot: null,
      seq: 20,
      winnerIsMe: winnerIsMe,
      finishedGame: true,
    );

void main() {
  group('Knife viktwa + lanse enstantane + menu', () {
    test('foto Kendy a: 30 kont 20, score la deside, pa winner_id a', () {
      // Ekran Kendy (X, 30) te di « kouz gagne » paske winner_is_me
      // te false. Score la se verite a lè pati a fini sou score.
      final kendy =
          _done(iAmX: true, scoreX: 30, scoreO: 20, winnerIsMe: false);
      expect(kendy.effectiveWinnerIsMe, isTrue);
      // Lòt telefòn lan (O, 20): li pèdi.
      final kouz = _done(iAmX: false, scoreX: 30, scoreO: 20, winnerIsMe: true);
      expect(kouz.effectiveWinnerIsMe, isFalse);
      // Envès la tou: O gen plis pwen.
      expect(
          _done(iAmX: false, scoreX: 10, scoreO: 40, winnerIsMe: false)
              .effectiveWinnerIsMe,
          isTrue);
      expect(
          _done(iAmX: true, scoreX: 10, scoreO: 40, winnerIsMe: true)
              .effectiveWinnerIsMe,
          isFalse);
      // Egalite: okenn gayan, menm si winner_id di yon bagay.
      expect(
          _done(iAmX: true, scoreX: 20, scoreO: 20, winnerIsMe: true)
              .effectiveWinnerIsMe,
          isNull);
      // Tan fini: menm règ score la.
      expect(
          _done(
                  iAmX: true,
                  scoreX: 30,
                  scoreO: 20,
                  winnerIsMe: false,
                  event: 'time_up')
              .effectiveWinnerIsMe,
          isTrue);
      // Kouto kont kouto: defèt imedyat la rete, menm ak plis pwen.
      expect(
          _done(
                  iAmX: true,
                  scoreX: 30,
                  scoreO: 20,
                  winnerIsMe: false,
                  event: 'clash')
              .effectiveWinnerIsMe,
          isFalse);
    });

    testWidgets('gayan wè « Vous avez gagné ! », pèdan « Vous avez perdu »',
        (tester) async {
      Future<void> pump(KnifeState st) => tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: KnifeTable(
                    key: UniqueKey(),
                    dark: true,
                    session: _session(),
                    myName: 'Kendy',
                    otherName: 'Kouz',
                    initialState: st,
                  ),
                ),
              ),
            ),
          );
      await pump(_done(iAmX: true, scoreX: 30, scoreO: 20, winnerIsMe: false));
      await tester.pump();
      expect(find.text('Vous avez gagné !'), findsOneWidget);
      expect(find.text('30 — 20'), findsOneWidget);
      await pump(_done(iAmX: false, scoreX: 30, scoreO: 20, winnerIsMe: true));
      await tester.pump();
      expect(find.text('Vous avez perdu'), findsOneWidget);
      expect(find.text('20 — 30'), findsOneWidget);
    });

    test('tèks viktwa/defèt yo la nan 4 lang yo', () {
      final s = File('lib/app_settings.dart').readAsStringSync();
      for (final k in ['knifeYouWin', 'knifeYouLose']) {
        expect("'$k'".allMatches(s).length, 4, reason: k);
      }
      expect(AppSettings.instance.t('knifeYouWin'), isNotEmpty);
    });

    test('lanse a enstantane: vòl la anvan repons sèvè a', () {
      final page = File('lib/knife_page.dart').readAsStringSync();
      final pressed = page.substring(page.indexOf('_onThrowPressed'));
      // Vòl + son an kòmanse anvan apèl sèvè a.
      expect(pressed.indexOf('_startFlight(true)'),
          lessThan(pressed.indexOf('throwKnife')));
      expect(page.contains('pressedAtMs: pressedAtMs'), isTrue);
      // Advèsè a: vòl la sou evènman realtime la, anvan refresh la.
      final listener = page.substring(page.indexOf('_startFlight(false)'));
      expect(listener.indexOf('_refresh();'), greaterThan(0));
      final svc = File('lib/knife_service.dart').readAsStringSync();
      expect(svc.contains("'p_pressed_at_ms': pressedAtMs"), isTrue);
      // SQL la poko kouri: ansyen apèl la pran relè a.
      expect(svc.contains('on PostgrestException'), isTrue);
    });

    test('menu a pi piti, antèt la rete', () {
      final page = File('lib/knife_page.dart').readAsStringSync();
      expect(page.contains("'KNIFE HIT'"), isTrue);
      expect(page.contains('_avatar(photo, name, 46, color)'), isTrue);
      expect(page.contains('height: 52,'), isTrue);
    });
  });
}
