import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/knife_page.dart';
import 'package:ken_messenger/knife_service.dart';

GameSession _session() => const GameSession(
  id: 's1',
  conversationId: 'c1',
  game: 'knife_hit',
  status: 'active',
  inviterId: 'me',
  inviteeId: 'other',
  xPlayerId: 'me',
  oPlayerId: 'other',
  turnId: 'me',
  board: '.........',
  winnerId: null,
  winningLine: null,
  rematchRequestedBy: null,
  round: 1,
  scoreX: 0,
  scoreO: 0,
  draws: 0,
);

void main() {
  group('koreksyon notif + Knife (Build #68)', () {
    testWidgets(
      'Knife: kont a rebou 3 -> 2 -> 1 -> disparèt, LANCER vin aktif',
      (tester) async {
        final t0 = DateTime.utc(2026, 12, 20, 13, 56);
        var fakeNow = t0;
        final st = KnifeState(
          phase: 'active',
          iAmX: true,
          myTurn: true,
          readyX: true,
          readyO: true,
          carrotsLeft: List.filled(8, true),
          knivesX: const [],
          knivesO: const [],
          scoreX: 0,
          scoreO: 0,
          thrownX: 0,
          thrownO: 0,
          startAngle: 0,
          startedAt: t0.add(const Duration(seconds: 3)),
          deadline: t0.add(const Duration(seconds: 63)),
          serverNow: t0,
          lastEvent: 'start',
          lastAngle: null,
          lastByX: null,
          lastCarrot: null,
          seq: 1,
          winnerIsMe: null,
          finishedGame: false,
        );

        FilledButton lancer() => tester.widget<FilledButton>(
          find.descendant(
            of: find.byKey(const ValueKey('knife-throw-button')),
            matching: find.byType(FilledButton),
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: KnifeTable(
                  dark: true,
                  session: _session(),
                  myName: 'Kendy',
                  otherName: 'Kouz',
                  initialState: st,
                  nowOverride: () => fakeNow,
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Kont a rebou a sou 3, LANCER gri: ou pa ka touche.
        expect(find.text('3'), findsOneWidget);
        expect(lancer().onPressed, isNull);

        fakeNow = t0.add(const Duration(seconds: 1));
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.text('2'), findsOneWidget);
        expect(find.text('3'), findsNothing);
        expect(lancer().onPressed, isNull);

        fakeNow = t0.add(const Duration(seconds: 2));
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.text('1'), findsOneWidget);
        expect(find.text('2'), findsNothing);
        expect(lancer().onPressed, isNull);

        // Kont a rebou a fini: overlay a disparèt, LANCER aktif,
        // arèn nan klikab (regresyon vag 3 la korije).
        fakeNow = t0.add(const Duration(seconds: 3));
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.text('1'), findsNothing);
        expect(find.text('3'), findsNothing);
        expect(lancer().onPressed, isNotNull);
        final arena = tester.widget<GestureDetector>(
          find.byKey(const ValueKey('knife-arena-tap')),
        );
        expect(arena.onTap, isNotNull);

        // Li rete aktif apre: pa gen jele ankò.
        fakeNow = t0.add(const Duration(seconds: 10));
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.text('3'), findsNothing);
        expect(lancer().onPressed, isNotNull);
      },
    );

    test('Knife: okenn fallback kont a rebou, tranzisyon an rebati', () {
      final page = File('lib/knife_page.dart').readAsStringSync();
      expect(page.contains('?? countdown'), isFalse);
      expect(page.contains('_lastCountdown'), isTrue);
      expect(page.contains('cd != _lastCountdown'), isTrue);
    });

    test('push: foreground + tap deklanche refresh rezime yo', () {
      final push = File('lib/push_service.dart').readAsStringSync();
      expect(push.contains('onPushReceived'), isTrue);
      // Foreground ak tap toude rele callback la.
      expect('onPushReceived?.call(data)'.allMatches(push).length, 2);

      final chat = File('lib/chat_service.dart').readAsStringSync();
      expect(
        chat.contains('PushService.onPushReceived = onPushReceived'),
        isTrue,
      );
      expect(
        chat.contains('void onPushReceived(Map<String, String> data)'),
        isTrue,
      );
      expect(chat.contains('_notifySummaryWatchers();'), isTrue);
      expect(chat.contains('resyncConversation(conv)'), isTrue);
    });

    test('realtime: kanal mouri yo verifye epi re-kreye', () {
      final chat = File('lib/chat_service.dart').readAsStringSync();
      expect(chat.contains('_reviveChannelsIfDead'), isTrue);
      expect(chat.contains('_presenceChannelDead = true'), isTrue);
      expect(chat.contains('_summariesChannelDead = true'), isTrue);
      expect(chat.contains('_summariesChannelReviver'), isTrue);
      expect(chat.contains('attachChannel(revive: true)'), isTrue);
      // Retou devan an verifye kanal yo anvan resinkronizasyon an.
      final resumed = chat.substring(chat.indexOf('Future<void> onAppResumed'));
      expect(resumed.contains('_reviveChannelsIfDead();'), isTrue);
    });
  });
}
