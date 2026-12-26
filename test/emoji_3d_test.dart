import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/emoji_3d.dart';
import 'package:ken_messenger/emoji_burst.dart';
import 'package:ken_messenger/emoji_panel.dart';
import 'package:ken_messenger/ken_emoji_catalog.dart';

ChatMessage _msg(String id, String body, {bool mine = true}) => ChatMessage(
      id: id,
      conversationId: 'conv-test',
      senderId: mine ? 'me' : 'other',
      kind: 'text',
      body: body,
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: DateTime(2026, 12, 26, 7, 0),
      readAt: DateTime(2026, 12, 26, 7, 1),
      createdAt: DateTime(2026, 12, 26, 7, 0),
      reactions: const [(userId: 'other', emoji: '❤️')],
    );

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

  tearDownAll(() => AppSettings.instance.language.value = 'fr');

  test('Ken Emoji: tout kategori yo la, san emoji cheve', () {
    expect(kenEmojiCount, 813);
    expect(kenEmojiCategories.keys, [
      'Smileys & Emotion',
      'People & Body',
      'Animals & Nature',
      'Food & Drink',
      'Travel & Places',
      'Activities',
      'Objects',
      'Symbols',
      'Flags',
    ]);
    for (final entries in kenEmojiCategories.values) {
      expect(entries.length, greaterThanOrEqualTo(8));
      for (final e in entries) {
        expect(File(e.asset).existsSync(), isTrue, reason: e.asset);
      }
    }
    // Kendy: pa bezwen emoji cheve yo nan koleksyon an.
    final all = [for (final e in kenEmojiCategories.values) ...e];
    expect(all.length, kenEmojiCount);
    expect(all.any((e) => e.emoji == '👱' || e.emoji == '💇'), isFalse);
    // Kendy 2026-12-26: pa gen de emoji menm nan koleksyon an.
    // Okenn emoji, okenn fichye, okenn foto pa parèt de fwa
    // (figi chat la te gen menm foto egzak la nan Emosyon ak
    // Bèt & nati; doublon an retire, li rete nan Bèt & nati).
    expect(all.map((e) => e.emoji).toSet().length, all.length);
    expect(all.map((e) => e.asset).toSet().length, all.length);
    final photos = all
        .map((e) => File(e.asset).readAsBytesSync().join(','))
        .toSet();
    expect(photos.length, all.length);
    expect(all.where((e) => e.emoji == '🐱').length, 1);
    // Lisans MIT la akonpaye foto yo.
    expect(
      File('assets/ken_emoji/LICENSE-Microsoft-Fluent-Emoji.txt')
          .readAsStringSync(),
      contains('MIT License'),
    );
  });

  test('emotion yo: souri, fache, kè, kriye, fèt', () {
    expect(kenEmojiMoodOf('😂'), KenEmojiMood.happy);
    expect(kenEmojiMoodOf('😡'), KenEmojiMood.angry);
    expect(kenEmojiMoodOf('❤️'), KenEmojiMood.love);
    expect(kenEmojiMoodOf('😭'), KenEmojiMood.sad);
    expect(kenEmojiMoodOf('🎉'), KenEmojiMood.party);
  });

  test('animasyon semantik: chak emoji bouje selon sa li fè a', () {
    expect(kenEmojiMotionOf('😂'), KenEmojiMotion.laugh);
    expect(kenEmojiMotionOf('🤣'), KenEmojiMotion.laugh);
    expect(kenEmojiMotionOf('😭'), KenEmojiMotion.cry);
    expect(kenEmojiMotionOf('😡'), KenEmojiMotion.angry);
    expect(kenEmojiMotionOf('❤️'), KenEmojiMotion.love);
    expect(kenEmojiMotionOf('😘'), KenEmojiMotion.kiss);
    expect(kenEmojiMotionOf('🎉'), KenEmojiMotion.party);
    expect(kenEmojiMotionOf('✈️'), KenEmojiMotion.plane);
    expect(kenEmojiMotionOf('🚀'), KenEmojiMotion.plane);
    expect(kenEmojiMotionOf('🚗'), KenEmojiMotion.vehicle);
    expect(kenEmojiMotionOf('⛵'), KenEmojiMotion.boat);
    expect(kenEmojiMotionOf('⚽'), KenEmojiMotion.ball);
    expect(kenEmojiMotionOf('🔥'), KenEmojiMotion.fire);
    expect(kenEmojiMotionOf('⭐'), KenEmojiMotion.star);
    expect(kenEmojiMotionOf('👋'), KenEmojiMotion.hand);
    expect(kenEmojiMotionOf('🍕'), KenEmojiMotion.food);
    expect(kenEmojiMotionOf('🐶'), KenEmojiMotion.animal);
    expect(kenEmojiMotionOf('🌹'), KenEmojiMotion.nature);
    expect(kenEmojiMotionOf('🎵'), KenEmojiMotion.music);
    expect(kenEmojiMotionOf('💰'), KenEmojiMotion.money);
    expect(kenEmojiMotionOf('🏁'), KenEmojiMotion.flag);
    final all = [for (final e in kenEmojiCategories.values) ...e];
    for (final e in all) {
      expect(KenEmojiMotion.values, contains(kenEmojiMotionOf(e.emoji)),
          reason: e.emoji);
    }
  });

  Future<void> pumpPhone(WidgetTester tester, Widget home,
      {double navBottom = 0}) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    tester.view.viewPadding = FakeViewPadding(bottom: navBottom);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 400));
    // Tann foto 3D yo chaje vre anvan foto rezilta yo.
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 700)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  testWidgets(
      'panèl Ken Emoji: chan vizib anlè, kategori ikon anba, ti etikèt diskrè san X',
      (tester) async {
    EmojiPanel.recents.clear();
    final controller = TextEditingController(text: 'Bonjou ');
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
    var panelOpen = true;
    var sent = '';
    // Ba navigasyon telefòn lan simule (48 wotè), tankou sou telefòn
    // Kendy a: chan kategori miltip yo anba a pa dwe kole sou li.
    await pumpPhone(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Scaffold(
          backgroundColor: const Color(0xFFF7F7F9),
          body: Stack(
            children: [
              Column(
                children: [
                  const Spacer(),
                  // Chan mesaj la vizib epi aksesib anlè panèl la, tankou
                  // WhatsApp: ekri tèks epi mete emoji ansanm.
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('composer-field'),
                            controller: controller,
                            onTap: () => setState(() => panelOpen = false),
                            decoration: InputDecoration(
                              hintText: 'Ekri...',
                              filled: true,
                              fillColor: const Color(0xFFF1F3F8),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                            ),
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('composer-send'),
                          onPressed: () => sent = controller.text,
                          icon: const Icon(Icons.send_rounded,
                              color: Color(0xFF1D5FD1)),
                        ),
                      ],
                    ),
                  ),
                  if (panelOpen)
                    EmojiPanel(
                      dark: false,
                      onPick: (e) => insertEmojiAtCursor(controller, e),
                      onBackspace: () => deleteLastGrapheme(controller),
                      onClose: () => setState(() => panelOpen = false),
                    ),
                ],
              ),
              // Ba navigasyon Android simule a, pou foto a montre
              // espas ant chan kategori yo ak navigasyon an.
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: SizedBox(
                    height: 48,
                    child: ColoredBox(
                      color: Colors.black,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          Icon(Icons.crop_square_rounded,
                              color: Colors.white70, size: 22),
                          Icon(Icons.circle_outlined,
                              color: Colors.white70, size: 22),
                          Icon(Icons.arrow_back_ios_new_rounded,
                              color: Colors.white70, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      navBottom: 48,
    );
    // Kendy: pa gen tit ni ti X nan panèl la, minimòm nèt.
    expect(find.text('Ken Emoji'), findsOneWidget);
    expect(find.byKey(const ValueKey('ken-emoji-close')), findsNothing);
    // Kendy: kantite emoji yo pa parèt nan antèt la.
    expect(find.text('813 emoji 3D'), findsNothing);
    expect(find.byKey(const ValueKey('composer-field')), findsOneWidget);
    // Ba kategori ikon anba a la; rechèch la retire nèt (Kendy).
    expect(find.byIcon(Icons.search_rounded), findsNothing);
    expect(find.textContaining('Chèche'), findsNothing);
    expect(find.byKey(const ValueKey('ken-emoji-tabbar')), findsOneWidget);
    // Panèl la pa twò wo: 40% ekran an maksimòm, chan an vizib anlè.
    final panelRect = tester.getRect(find.byType(EmojiPanel));
    expect(panelRect.height, lessThanOrEqualTo(915 * 0.40));
    expect(tester.getRect(find.byKey(const ValueKey('composer-field'))).bottom,
        lessThanOrEqualTo(panelRect.top + 1));
    // Tab bar la fiks anba, li pa kouvri griy la.
    final gridRect = tester.getRect(
        find.byKey(const ValueKey('ken-emoji-grid-Smileys & Emotion')));
    final tabRect =
        tester.getRect(find.byKey(const ValueKey('ken-emoji-tabbar')));
    expect(tabRect.top, greaterThanOrEqualTo(gridRect.bottom - 1));
    // Chan kategori miltip yo monte yon ti kras (Kendy): anba yo gen
    // ba navigasyon an (48) + 12 espas konfò, yo pa kole sou li.
    // (Mezi bouton kategori a menm: rekt Container a gen maj la ladan l.)
    final catRect = tester
        .getRect(find.byKey(const ValueKey('ken-emoji-cat-Smileys & Emotion')));
    expect(915 - catRect.bottom, greaterThanOrEqualTo(48 + 12 - 2));
    expect(find.byKey(const ValueKey('ken-emoji-cat-Smileys & Emotion')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('ken-emoji-cat-Flags')), findsOneWidget);
    expect(find.byType(Image), findsWidgets);
    // Chwazi emoji: li antre nan chan an kote kisè a ye a, panèl la rete.
    await tester.tap(find.byType(KenEmoji3D).at(2));
    await tester.pump();
    expect(controller.text, startsWith('Bonjou '));
    expect(controller.text.length, greaterThan('Bonjou '.length));
    expect(find.byType(EmojiPanel), findsOneWidget);
    // Voye a mache ak panèl la ouvè.
    await tester.tap(find.byKey(const ValueKey('composer-send')));
    await tester.pump();
    expect(sent, controller.text);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/ken-emoji-panel.png'),
    );
    // Peze chan an: panèl la fèmen, klavye a parèt, tout nòmal.
    await tester.tap(find.byKey(const ValueKey('composer-field')));
    await tester.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('foto chak kategori pou Kendy wè lòt emoji yo',
      (tester) async {
    EmojiPanel.recents.clear();
    final controller = TextEditingController(text: 'Bonjou ');
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        body: Stack(
          children: [
            Column(
              children: [
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          decoration: InputDecoration(
                            hintText: 'Ekri...',
                            filled: true,
                            fillColor: const Color(0xFFF1F3F8),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(24),
                              borderSide: BorderSide.none,
                            ),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                          ),
                        ),
                      ),
                      const Icon(Icons.send_rounded,
                          color: Color(0xFF1D5FD1)),
                    ],
                  ),
                ),
                EmojiPanel(
                  dark: false,
                  onPick: (_) {},
                  onBackspace: () {},
                  onClose: () {},
                ),
              ],
            ),
            const Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                child: SizedBox(
                  height: 48,
                  child: ColoredBox(
                    color: Colors.black,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Icon(Icons.crop_square_rounded,
                            color: Colors.white70, size: 22),
                        Icon(Icons.circle_outlined,
                            color: Colors.white70, size: 22),
                        Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white70, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      navBottom: 48,
    );
    const categories = <String, String>{
      'Smileys & Emotion': 'emosyon',
      'People & Body': 'jes-moun',
      'Animals & Nature': 'bet-nati',
      'Food & Drink': 'manje',
      'Travel & Places': 'vwayaj-kote',
      'Activities': 'aktivite',
      'Objects': 'obje',
      'Symbols': 'senbol',
      'Flags': 'drapo',
    };
    for (final entry in categories.entries) {
      await tester.tap(find.byKey(ValueKey('ken-emoji-cat-${entry.key}')));
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('ken-emoji-grid-${entry.key}')),
          findsOneWidget);
      // Tann foto 3D kategori a chaje vre anvan foto rezilta a.
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 700)));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await expectLater(
        find.byType(Scaffold),
        matchesGoldenFile('goldens/ken-emoji-cat-${entry.value}.png'),
      );
    }
  });

  testWidgets('glise monte defile, glise agoch/adwat chanje kategori',
      (tester) async {
    EmojiPanel.recents.clear();
    await pumpPhone(
      tester,
      Scaffold(
        body: Column(
          children: [
            const Spacer(),
            EmojiPanel(
              dark: false,
              onPick: (_) {},
              onBackspace: () {},
              onClose: () {},
            ),
          ],
        ),
      ),
    );
    final grid = find.byKey(const ValueKey('ken-emoji-grid-Smileys & Emotion'));
    expect(grid, findsOneWidget);
    // Glise monte: griy la defile vètikalman.
    final before = tester.getTopLeft(find.byType(KenEmoji3D).at(2)).dy;
    await tester.drag(grid, const Offset(0, -160));
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(find.byType(KenEmoji3D).at(2)).dy;
    expect(after, lessThan(before));
    // Glise agoch: kategori a chanje, tab bar la swiv.
    await tester.drag(
        find.byKey(const ValueKey('ken-emoji-pages')), const Offset(-320, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('ken-emoji-grid-People & Body')),
        findsOneWidget);
    final activeIcon = tester.widget<Icon>(find.descendant(
      of: find.byKey(const ValueKey('ken-emoji-cat-People & Body')),
      matching: find.byType(Icon),
    ));
    expect(activeIcon.color, const Color(0xFF2F7CF6));
    // Glise adwat: retounen nan kategori anvan an.
    await tester.drag(
        find.byKey(const ValueKey('ken-emoji-pages')), const Offset(320, 0));
    await tester.pumpAndSettle();
    expect(grid, findsOneWidget);
  });

  testWidgets('peze chan an fèmen panèl la, klavye a parèt', (tester) async {
    EmojiPanel.recents.clear();
    final controller = TextEditingController();
    var panelOpen = true;
    await pumpPhone(
      tester,
      StatefulBuilder(
        builder: (context, setState) => Scaffold(
          body: Column(
            children: [
              const Spacer(),
              TextField(
                key: const ValueKey('composer-field'),
                controller: controller,
                onTap: () => setState(() => panelOpen = false),
                decoration: const InputDecoration(hintText: 'Ekri...'),
              ),
              if (panelOpen)
                EmojiPanel(
                  dark: false,
                  onPick: (e) => insertEmojiAtCursor(controller, e),
                  onBackspace: () => deleteLastGrapheme(controller),
                  onClose: () => setState(() => panelOpen = false),
                ),
            ],
          ),
        ),
      ),
    );
    expect(find.byType(EmojiPanel), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('composer-field')));
    await tester.pump();
    expect(find.byType(EmojiPanel), findsNothing);
    // Klavye a mande parèt (chan an gen focus).
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('gwo emoji nan chat + reyaksyon + eksplozyon 3D', (tester) async {
    final burst = EmojiBurstController();
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        body: EmojiBurstOverlay(
          controller: burst,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              ChatBubble(
                dark: false,
                message: _msg('m1', 'Bonjou fanmi pam!', mine: false),
                mine: false,
                otherOnline: true,
                showAvatar: true,
                otherName: 'Zanmi',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
              ChatBubble(
                dark: false,
                message: _msg('m2', '😍'),
                mine: true,
                otherOnline: true,
                showAvatar: false,
                otherName: 'Zanmi',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
              ChatBubble(
                dark: false,
                message: _msg('m3', '🔥', mine: false),
                mine: false,
                otherOnline: true,
                showAvatar: true,
                otherName: 'Zanmi',
                otherPhotoUrl: null,
                replyPreview: '',
                onTap: () {},
                onLongPress: () {},
              ),
            ],
          ),
        ),
      ),
    );
    // Gwo emoji anime yo la, gwosè 88, san bul.
    expect(find.byType(KenAnimatedEmoji3D), findsNWidgets(2));
    final animated = tester
        .widget<KenAnimatedEmoji3D>(find.byType(KenAnimatedEmoji3D).first);
    expect(animated.size, 88);
    burst.burst('❤️');
    await tester.pump();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 400)));
    await tester.pump(const Duration(milliseconds: 450));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/ken-emoji-chat.png'),
    );
    await tester.pump(const Duration(seconds: 3));
    burst.dispose();
  });

  testWidgets('klik rebondi: bis la deklanche animasyon an', (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: Center(
          child: KenAnimatedEmoji3D(emoji: '😂', messageId: 'm-bounce'),
        ),
      ),
    );
    EmojiBounceBus.instance.bounce('m-bounce');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final transform = tester.widget<Transform>(
      find
          .descendant(
            of: find.byType(KenAnimatedEmoji3D),
            matching: find.byType(Transform),
          )
          .first,
    );
    // Rebondisman an leve emoji a (dy negatif).
    expect(transform.transform.getTranslation().y, lessThan(0));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('ti animasyon emotion chak 10 segond', (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: Center(
          child: KenAnimatedEmoji3D(emoji: '❤️', messageId: 'm-idle'),
        ),
      ),
    );
    // Animasyon antre a fini anvan, apre ti animasyon an chak 10 segond.
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 8));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    final transforms = tester.widgetList<Transform>(
      find.descendant(
        of: find.byType(KenAnimatedEmoji3D),
        matching: find.byType(Transform),
      ),
    );
    // Kè a bat: scale la pi gwo pase 1 pandan animasyon an.
    final scales =
        transforms.map((t) => t.transform.getMaxScaleOnAxis()).toList();
    expect(scales.any((s) => s > 1.01), isTrue);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('foto egzanp animasyon semantik yo', (tester) async {
    const examples = [
      '😂', '✈️', '🚗', '🚢', '⚽', '🔥',
      '❤️', '👋', '🍕', '🐶', '🎵', '🎉',
    ];
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        body: GridView.count(
          crossAxisCount: 3,
          padding: const EdgeInsets.all(24),
          children: [
            for (var i = 0; i < examples.length; i++)
              Center(
                child: KenAnimatedEmoji3D(
                  emoji: examples[i],
                  messageId: 'm-anim-$i',
                  size: 88,
                ),
              ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 320));
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/ken-emoji-animasyon.png'),
    );
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('animasyon antre avyon an pa deplase tèks la',
      (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(
        body: Column(
          children: [
            Text('Mesaj anvan an', key: ValueKey('before-text')),
            KenAnimatedEmoji3D(emoji: '✈️', messageId: 'm-plane', size: 88),
            Text('Mesaj apre a', key: ValueKey('after-text')),
          ],
        ),
      ),
    );
    final beforeY =
        tester.getTopLeft(find.byKey(const ValueKey('before-text'))).dy;
    final afterY =
        tester.getTopLeft(find.byKey(const ValueKey('after-text'))).dy;
    final emojiSize = tester.getSize(find.byType(KenAnimatedEmoji3D));
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getTopLeft(find.byKey(const ValueKey('before-text'))).dy,
        beforeY);
    expect(tester.getTopLeft(find.byKey(const ValueKey('after-text'))).dy,
        afterY);
    expect(tester.getSize(find.byType(KenAnimatedEmoji3D)), emojiSize);
    expect(emojiSize, const Size(88, 88));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('fallback relief pou emoji ki pa nan koleksyon an',
      (tester) async {
    await pumpPhone(
      tester,
      const Scaffold(body: Center(child: KenEmoji3D('🫥', size: 64))),
    );
    expect(find.byType(KenEmoji3D), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
