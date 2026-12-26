import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/skeleton.dart';

ChatMessage msg(String id, String body, int minute,
        {bool mine = false, bool pending = false}) =>
    ChatMessage(
      id: id,
      conversationId: 'conv-fo',
      senderId: mine ? 'mwen' : 'zanmi',
      kind: 'text',
      body: body,
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: pending ? null : DateTime(2026, 12, 26, 6, minute),
      readAt: null,
      createdAt: DateTime(2026, 12, 26, 6, minute),
      pending: pending,
    );

Widget photoHarness(List<ChatMessage> messages) {
  return MaterialApp(
    theme: ThemeData(fontFamily: 'Roboto'),
    home: Scaffold(
      backgroundColor: const Color(0xFFF7F7F9),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: const Icon(Icons.arrow_back, color: Colors.black),
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Zanmi', style: TextStyle(color: Colors.black, fontSize: 17)),
            Text('san net', style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
        actions: const [
          Icon(Icons.call_outlined, color: Colors.black),
          SizedBox(width: 16),
          Icon(Icons.videocam_outlined, color: Colors.black),
          SizedBox(width: 16),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(16),
                children: [
                  for (final m in messages)
                    Align(
                      alignment: m.senderId == 'mwen'
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                        constraints: const BoxConstraints(maxWidth: 300),
                        decoration: BoxDecoration(
                          color: m.senderId == 'mwen'
                              ? const Color(0xFF111114)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(m.body,
                                style: TextStyle(
                                    color: m.senderId == 'mwen'
                                        ? Colors.white
                                        : Colors.black,
                                    fontSize: 15)),
                            const SizedBox(height: 3),
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(
                                  '6h${m.createdAt.minute.toString().padLeft(2, '0')}',
                                  style: TextStyle(
                                      color: m.senderId == 'mwen'
                                          ? Colors.white70
                                          : Colors.grey,
                                      fontSize: 11)),
                              const SizedBox(width: 4),
                              if (m.pending)
                                const Icon(Icons.schedule_rounded,
                                    size: 14, color: Colors.white70)
                              else if (m.senderId == 'mwen')
                                const Icon(Icons.done_all,
                                    size: 15, color: Color(0xFF2F7CF6)),
                            ]),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 18),
            child: Row(children: [
              const Icon(Icons.add_circle_outline, size: 30),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F1F4),
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Text('Ekri...',
                      style: TextStyle(color: Colors.grey)),
                ),
              ),
              const SizedBox(width: 10),
              const Icon(Icons.mic_none, size: 30),
            ]),
          ),
        ],
      ),
    ),
  );
}

void main() {
  setUpAll(() async {
    final fontsDir =
        '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, String file) async {
      final loader = FontLoader(family)
        ..addFont(File('$fontsDir/$file')
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)));
      await loader.load();
    }

    await load('Roboto', 'Roboto-Regular.ttf');
    await load('Roboto', 'Roboto-Bold.ttf');
    await load('MaterialIcons', 'MaterialIcons-Regular.otf');
    AppSettings.instance.language.value = 'ht';
  });

  test('san net: mesaj kach yo parèt, san doublon, nan lòd', () {
    final cached = [msg('2', 'Dezyèm', 32, mine: true), msg('1', 'Premye', 30)];
    final pending = [msg('3', 'An atant', 35, mine: true, pending: true)];
    final initial = offlineInitialMessages(cached, pending);
    expect(initial.map((m) => m.id), ['1', '2', '3']);
    // Menm mesaj la nan kach + pending: yon sèl fwa, revèy la rete.
    final dedup = offlineInitialMessages(
      [msg('3', 'An atant', 35, mine: true)],
      pending,
    );
    expect(dedup.length, 1);
    expect(dedup.single.pending, isTrue);
    expect(offlineInitialMessages(null, const []), isEmpty);
  });

  test('mesaj san net: revèy la, pa tik', () {
    expect(
      tickState(msg('3', 'An atant', 35, mine: true, pending: true)),
      TickState.pending,
    );
  });

  testWidgets('foto diskisyon san net: mesaj vizib, pa bul gri',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messages = offlineInitialMessages([
      msg('1', 'Bonjou zanmi m, ou la?', 30),
      msg('2', 'Wi m la, m ap tann ou', 32, mine: true),
      msg('3', 'Dakò, n ap pale talè', 33),
    ], const []);
    await tester.pumpWidget(photoHarness(messages));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SkeletonBubbles), findsNothing);
    expect(find.text('Bonjou zanmi m, ou la?'), findsOneWidget);
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/offline-konvesasyon.png'));
  });

  testWidgets('foto mesaj san net ak revèy la', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messages = offlineInitialMessages([
      msg('1', 'Bonjou zanmi m, ou la?', 30),
    ], [
      msg('2', 'Mesaj sa a ap tann net la', 35, mine: true, pending: true),
    ]);
    await tester.pumpWidget(photoHarness(messages));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    expect(find.byType(SkeletonBubbles), findsNothing);
    await expectLater(
        find.byType(Scaffold), matchesGoldenFile('goldens/offline-revey.png'));
  });

  test('erè stream san net: mesaj kach yo rete vizib, pa erè', () {
    final initial = offlineInitialMessages(
      [msg('1', 'Mesaj sere sou telefòn lan', 30)],
      [msg('2', 'An atant', 35, mine: true, pending: true)],
    );
    // Snapshot erè a pa gen done: afichaj la kenbe kach la.
    expect(offlineEffectiveMessages(null, initial), initial);
    // Lis vid (erè/timeout/glitch) pa janm ranplase kach la pa
    // vid: mesaj afiche yo rete (koreksyon bul gri 2026-12-26).
    expect(offlineEffectiveMessages(const [], initial), initial);
    // Kach vid + erè: mesaj dous la, pa lis mesaj.
    expect(offlineEffectiveMessages(null, const []), isNull);
    // Kach vid + lis vid sèvè a: diskisyon vid vre.
    expect(offlineEffectiveMessages(const [], const []), isEmpty);
  });

  test('fizyon stale-while-revalidate: pa id, san doublon, san pèdi', () {
    final initial = [
      msg('1', 'Kach premye', 30),
      msg('2', 'Kach dezyèm', 32, mine: true),
    ];
    // Sèvè a pote mesaj 2 korije + mesaj 3 nouvo: 1 rete afiche,
    // 2 pran vèsyon sèvè a, 3 antre, okenn doublon.
    final merged = offlineEffectiveMessages(
      [msg('2', 'Sèvè dezyèm', 32, mine: true), msg('3', 'Nouvo', 35)],
      initial,
    )!;
    expect(merged.map((m) => m.id), ['1', '2', '3']);
    expect(merged[1].body, 'Sèvè dezyèm');
  });

  test('bul gri: sèlman nouvo diskisyon san kach, apre verifikasyon an', () {
    // Kach gen mesaj: pa janm skeleton, menm pandan chajman an.
    expect(
      chatShowSkeleton(
          loading: true, cacheChecked: true, hasCachedMessages: true),
      isFalse,
    );
    // Kach disk la poko verifye: pa skeleton (fon an sèlman),
    // mesaj kach yo parèt touswit apre verifikasyon lokal la.
    expect(
      chatShowSkeleton(
          loading: true, cacheChecked: false, hasCachedMessages: false),
      isFalse,
    );
    // Nouvo diskisyon, kach vid verifye, rezo ap chaje: skeleton.
    expect(
      chatShowSkeleton(
          loading: true, cacheChecked: true, hasCachedMessages: false),
      isTrue,
    );
    // Chajman fini: pa skeleton.
    expect(
      chatShowSkeleton(
          loading: false, cacheChecked: true, hasCachedMessages: false),
      isFalse,
    );
  });

  test('mesaj dous san net la nan 4 lang yo', () {
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      expect(AppSettings.instance.t('offlineEmptyTitle'), isNotEmpty);
      expect(AppSettings.instance.t('offlineEmptyTitle'),
          isNot('offlineEmptyTitle'));
      expect(AppSettings.instance.t('offlineEmptyBody'),
          isNot('offlineEmptyBody'));
    }
    AppSettings.instance.language.value = 'ht';
  });

  testWidgets('foto v2 diskisyon san net: mesaj vizib, pa erè', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final messages = offlineEffectiveMessages(
        null,
        offlineInitialMessages([
          msg('1', 'Bonjou zanmi m, ou la?', 30),
          msg('2', 'Wi m la, mesaj yo sere sou telefòn lan', 32, mine: true),
        ], [
          msg('3', 'Mesaj sa a ap tann net la', 35, mine: true, pending: true),
        ]))!;
    await tester.pumpWidget(photoHarness(messages));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(SkeletonBubbles), findsNothing);
    expect(find.text('Yon erè rive. Eseye ankò.'), findsNothing);
    expect(find.text('Wi m la, mesaj yo sere sou telefòn lan'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    await expectLater(find.byType(Scaffold),
        matchesGoldenFile('goldens/offline-konvesasyon-v2.png'));
  });
}
