import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/ken_features.dart';

ChatMessage _msg({
  required String kind,
  required String body,
  bool mine = false,
}) {
  return ChatMessage(
    id: 'm-$kind-${mine ? 'me' : 'other'}',
    conversationId: 'c1',
    senderId: mine ? 'me' : 'other',
    kind: kind,
    body: body,
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: null,
    readAt: null,
    createdAt: DateTime(2026, 12, 31, 12),
  );
}

Widget _bubble(ChatMessage m,
    {required bool mine, bool dark = false, bool golden = false}) {
  return MaterialApp(
    theme: ThemeData(
      brightness: Brightness.dark,
      colorScheme: const ColorScheme.dark(),
    ),
    home: Scaffold(
      backgroundColor: dark ? Colors.black : const Color(0xFFF7F7F9),
      body: ChatBubble(
        dark: dark,
        message: m,
        mine: mine,
        golden: golden,
        otherOnline: false,
        showAvatar: false,
        otherName: 'Lòt',
        otherPhotoUrl: null,
        replyPreview: '',
        onTap: () {},
        onLongPress: () {},
      ),
    ),
  );
}

void main() {
  test('pwomès: kolòn due_at, pa deadline_at (PGRST204)', () {
    final src = File('lib/ken_features.dart').readAsStringSync();
    expect(src.contains("'due_at'"), isTrue);
    expect(src.contains("'deadline_at'"), isFalse);
    expect(src.contains("row?['due_at']"), isTrue);
  });

  test('fòma dat/lè, dekont anbyans, jou anivèsè', () {
    expect(kenFormatDue(DateTime(2027, 1, 12, 18, 30)), '12/01/2027 • 18h30');
    final now = DateTime(2026, 12, 31, 10);
    expect(
        kenAmbianceRemaining(
            now.add(const Duration(hours: 23, minutes: 40)), now),
        '23h40');
    expect(kenAmbianceRemaining(now.add(const Duration(minutes: 45)), now),
        '45 min');
    expect(kenAmbianceRemaining(now, now), '0 min');
    expect(kenDaysUntilAnniversary(31, 12, now), 0);
    expect(kenDaysUntilAnniversary(1, 1, now), 1);
    expect(kenDaysUntilAnniversary(30, 12, now), 364);
  });

  test('pwomès Expirée si due_at pase epi poko rezoud', () {
    final now = DateTime(2026, 12, 31, 12);
    final past = now.subtract(const Duration(hours: 1));
    final future = now.add(const Duration(hours: 1));
    expect(kenPromiseExpired('pending', past, now), isTrue);
    expect(kenPromiseExpired('accepted', past, now), isTrue);
    expect(kenPromiseExpired('kept', past, now), isFalse);
    expect(kenPromiseExpired('cancelled', past, now), isFalse);
    expect(kenPromiseExpired('pending', future, now), isFalse);
    expect(kenPromiseExpired('pending', null, now), isFalse);
  });

  test('grate revele a 55% sou tout kat yo', () {
    final features = File('lib/ken_features.dart').readAsStringSync();
    final chat = File('lib/chat_page.dart').readAsStringSync();
    expect('threshold: 0.55'.allMatches(features).length, 2);
    expect('threshold: 0.55'.allMatches(chat).length, 1);
  });

  test('lèt: wotè dinamik, tèks long make long', () {
    expect(kenLetterHeight('Bonjou', ''), 170);
    final mid = kenLetterHeight('a' * 300, 'Tit');
    expect(mid, greaterThan(170));
    expect(mid, lessThan(430));
    expect(kenLetterIsLong('a' * 2000, ''), isTrue);
    expect(kenLetterIsLong('Bonjou', ''), isFalse);
  });

  testWidgets('kat Moments yo san ankadreman nwa doub (bul transparan)',
      (tester) async {
    for (final kind in ['scratch', 'letter', 'promise', 'checklist']) {
      await tester.pumpWidget(_bubble(
        _msg(
            kind: kind,
            body: '{"v":1,"text":"Bonjou","title":"Tit"}',
            mine: true),
        mine: true,
      ));
      await tester.pump(const Duration(milliseconds: 100));
      final containers = tester
          .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
          .toList();
      expect(containers, isNotEmpty, reason: kind);
      final deco = containers.first.decoration as BoxDecoration;
      expect(deco.color, Colors.transparent, reason: kind);
    }
  });

  testWidgets('lis: tèks atik blan sou fon ble fonse A ak B', (tester) async {
    for (final mine in [true, false]) {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Scaffold(
          body: KenChecklistCard(body: '{"v":1,"title":"Mache"}', mine: mine),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('✅ Mache'), findsOneWidget);
      final title = tester.widget<Text>(find.text('✅ Mache'));
      expect(title.style!.color, Colors.white);
    }
  });

  testWidgets('lèt long: bouton Lire en entier parèt', (tester) async {
    final long = 'Mo ' * 500;
    await tester.pumpWidget(_bubble(
      _msg(kind: 'letter', body: '{"v":1,"text":"$long","title":""}'),
      mine: false,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Lire en entier'), findsOneWidget);
  });

  testWidgets('Moment Or: ikon dò vizib sou bul la', (tester) async {
    await tester.pumpWidget(_bubble(
      _msg(kind: 'text', body: 'Bonjou'),
      mine: false,
      golden: true,
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byIcon(Icons.star_rounded), findsOneWidget);
  });

  testWidgets('patikil anbyans yo pentire san erè, tout kalite',
      (tester) async {
    for (final id in [
      'pluie',
      'nuit_etoilee',
      'fete',
      'golden_hour',
      'rose',
      'neige',
      'ocean',
      'foret',
    ]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Stack(children: [
            const SizedBox.expand(),
            Positioned.fill(
                child:
                    IgnorePointer(child: KenAmbianceParticles(ambianceId: id))),
          ]),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull, reason: id);
    }
  });

  testWidgets('disableAnimations: patikil fiks, pa gen erè', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: true),
        child: Scaffold(
          body: KenAmbianceParticles(ambianceId: 'pluie'),
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
  });
}
