import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/ken_features.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets('Moments sheet lisib dark=$dark', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(brightness: Brightness.dark),
        home: Builder(builder: (ctx) => Scaffold(
          body: TextButton(
            onPressed: () => showKenFeaturesSheet(ctx,
                conversationId: 'c1', dark: dark),
            child: const Text('open')))),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('✨ Moments & plus'), findsOneWidget);
      expect(find.text('Gratter pour voir'), findsOneWidget);
      final title = tester.widget<Text>(find.text('✨ Moments & plus'));
      expect(title.style!.color, dark ? Colors.white : const Color(0xFF111114));
      await tester.scrollUntilVisible(find.text('Pin sur Photo'), 120,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('Pin sur Photo'), findsOneWidget);
    });
  }
  testWidgets('carousel + bio + aura label', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Column(children: [
      KenBioText(bio: 'Bonjour ✨', dark: false),
      KenPhotoCarousel(urls: [], dark: false),
    ]))));
    expect(find.text('Bonjour ✨'), findsOneWidget);
    expect(kenAuraLabel('gold'), isNot('gold'));
  });
  testWidgets('preview refonte', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData(brightness: Brightness.dark),
      home: Builder(builder: (ctx) => Scaffold(
        backgroundColor: const Color(0xFFF6F7FB),
        body: TextButton(
          onPressed: () => showKenFeaturesSheet(ctx,
              conversationId: 'c1', dark: false),
          child: const Text('open')))),
    ));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/refonte-moments-clair.png'));
  });
}
