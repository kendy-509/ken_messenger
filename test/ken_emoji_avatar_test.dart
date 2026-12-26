import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/emoji_panel.dart';
import 'package:ken_messenger/ken_avatar.dart';
import 'package:ken_messenger/ken_emoji_catalog.dart';
import 'package:ken_messenger/link_text.dart';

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
  });

  test('token Ken Emoji: ale-retou tout katalòg la, 1 karaktè', () {
    for (final e in kenEmojiEntries) {
      final token = kenEmojiTokenFor(e.emoji);
      expect(token, isNotNull, reason: e.emoji);
      expect(token!.length, 1, reason: e.emoji);
      expect(decodeKenEmojiTokens(token), e.emoji);
      expect(encodeKenEmojiTokens(e.emoji), token, reason: e.emoji);
    }
    // Tèks melanje + ZWJ + san FE0F.
    const mixed = 'Bonjou 🫠❤️‍🔥🏳️‍🌈 ❤ fini';
    final encoded = encodeKenEmojiTokens(mixed);
    expect(encoded.contains('🫠'), isFalse);
    expect(decodeKenEmojiTokens(encoded), 'Bonjou 🫠❤️‍🔥🏳️‍🌈 ❤️ fini');
    // Tèks san emoji pase jan l ye a (preview/notif an sekirite).
    expect(decodeKenEmojiTokens('Bonjou tout moun'), 'Bonjou tout moun');
    expect(kenEmojiTokenFor('a'), isNull);
  });

  testWidgets('chan tèks: emoji a parèt an foto 3D, pa ▯ ni token brit',
      (tester) async {
    final controller = KenEmojiTextEditingController(text: 'Salut ');
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
    insertEmojiAtCursor(controller, '🫠');
    insertEmojiAtCursor(controller, '🩵');
    // Anndan chan an: 2 token 1 karaktè; deyò: emoji estanda.
    expect(controller.text.length, 'Salut '.length + 2);
    expect(controller.plainText, 'Salut 🫠🩵');

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        body: TextField(
          key: const ValueKey('composer'),
          controller: controller,
          decoration: const InputDecoration(hintText: 'Écrire...'),
        ),
      ),
    ));
    await tester.pump();
    // De foto 3D anndan chan an, okenn tèks token/▯.
    expect(find.byType(Image), findsNWidgets(2));
    final editable = tester.widget<EditableText>(find.byType(EditableText));
    final span = editable.controller.buildTextSpan(
      context: tester.element(find.byType(EditableText)),
      style: const TextStyle(fontSize: 16),
      withComposing: false,
    );
    final texts = <String>[];
    var widgets = 0;
    span.visitChildren((child) {
      if (child is TextSpan && child.text != null) texts.add(child.text!);
      if (child is WidgetSpan) widgets++;
      return true;
    });
    expect(widgets, 2);
    expect(texts.join(), 'Salut ');
    expect(texts.join().codeUnits.any((u) => u >= 0xE000 && u <= 0xF8FF),
        isFalse);

    // Efase: token an ale antye, yon sèl kou.
    deleteLastGrapheme(controller);
    expect(controller.plainText, 'Salut 🫠');
    deleteLastGrapheme(controller);
    expect(controller.plainText, 'Salut ');
  });

  testWidgets('tèks melanje bul la: emoji an foto 3D anndan fraz la',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: LinkifiedText(
          text: 'Mwen kontan 🫠 anpil ❤️',
          style: TextStyle(fontSize: 16, color: Colors.black),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(Image), findsNWidgets(2));
  });

  testWidgets('avatar defo: silwèt moun, pa lèt, fon klè/nwa',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Row(
          children: [
            KenAvatar(radius: 27, dark: false),
            KenAvatar(radius: 27, dark: true),
            PersonAvatar(name: 'Marie', radius: 27, dark: false),
            PersonAvatar(name: 'Lucas', radius: 15, dark: true),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(find.byIcon(Icons.person_rounded), findsNWidgets(4));
    expect(find.text('M'), findsNothing);
    expect(find.text('L'), findsNothing);
    final containers = tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => c.color != null)
        .map((c) => c.color)
        .toSet();
    expect(containers, contains(KenAvatar.lightBackground));
    expect(containers, contains(KenAvatar.darkBackground));
    expect(KenAvatar.lightBackground, const Color(0xFFDFE5E9));
    expect(KenAvatar.darkBackground, const Color(0xFF2A343E));
  });

  testWidgets('golden: chan ak emoji 3D anndan + avatar silwèt',
      (tester) async {
    tester.view.physicalSize = const Size(412, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AppSettings.instance.dark.value = false;
    final controller = KenEmojiTextEditingController(
        text: encodeKenEmojiTokens('Bonjou 🫠🩵❤️'));
    controller.selection =
        TextSelection.collapsed(offset: controller.text.length);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(fontFamily: 'Roboto'),
      home: Scaffold(
        backgroundColor: const Color(0xFFF7F7F9),
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  PersonAvatar(name: 'Marie', radius: 27, dark: false),
                  SizedBox(width: 12),
                  PersonAvatar(name: 'Lucas', radius: 27, dark: true),
                  SizedBox(width: 12),
                  KenAvatar(radius: 15, dark: false),
                ],
              ),
              const SizedBox(height: 20),
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3F8),
                  borderRadius: BorderRadius.circular(26),
                ),
                child: TextField(
                  controller: controller,
                  style: const TextStyle(fontSize: 16),
                  decoration: const InputDecoration(
                    hintText: 'Écrire...',
                    border: InputBorder.none,
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              const LinkifiedText(
                text: 'Bub melanje 🫠 ak tèks ❤️',
                style: TextStyle(fontSize: 16, color: Colors.black),
              ),
            ],
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 700)));
    await tester.pump();
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/ken-emoji-chan-avatar.png'),
    );
  });
}
