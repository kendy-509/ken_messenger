import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/souvenir_page.dart';
import 'package:ken_messenger/streak_service.dart';
import 'package:ken_messenger/vag4_widgets.dart';

void main() {
  testWidgets('Mode réseau faible lizib an Thème Clair (dark: false)',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WeakNetworkSwitchTile(dark: false)),
      ),
    );
    final title = tester.widget<Text>(find.text('Réseau faible'));
    expect(title.style?.color, const Color(0xFF111114));
    final icon = tester.widget<Icon>(
        find.byIcon(Icons.signal_cellular_alt_rounded));
    expect(icon.color, const Color(0xFF111114));
  });

  testWidgets('Mode réseau faible blan an Thème Sombre (dark: true)',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WeakNetworkSwitchTile(dark: true)),
      ),
    );
    final title = tester.widget<Text>(find.text('Réseau faible'));
    expect(title.style?.color, Colors.white);
  });

  test('placeholder chan mesaj la kout, 1 liy', () {
    expect(AppSettings.instance.t('writeMessage'), 'Écrire...');
  });

  test('selebrasyon 3 jou: yon fwa, reset anba 3', () {
    expect(Streak3Logic.shouldCelebrate(3, false), isTrue);
    expect(Streak3Logic.shouldCelebrate(3, true), isFalse);
    expect(Streak3Logic.shouldCelebrate(2, false), isFalse);
    expect(Streak3Logic.shouldCelebrate(4, false), isFalse);
    expect(Streak3Logic.shouldReset(2, true), isTrue);
    expect(Streak3Logic.shouldReset(3, true), isFalse);
  });

  test('flag streak3_seen pa diskisyon sove epi reset', () async {
    final dir = await Directory.systemTemp.createTemp('streak3');
    addTearDown(() => dir.delete(recursive: true));
    final store = Streak3SeenStore(overrideDirectory: dir);
    expect(await store.seen('conv1'), isFalse);
    await store.setSeen('conv1', true);
    expect(await store.seen('conv1'), isTrue);
    expect(await store.seen('conv2'), isFalse);
    // Nouvo enstans li fichye a (pèsistans).
    final store2 = Streak3SeenStore(overrideDirectory: dir);
    expect(await store2.seen('conv1'), isTrue);
    await store2.setSeen('conv1', false);
    expect(await store2.seen('conv1'), isFalse);
  });

  testWidgets('overlay 3 jou a montre flanm + tèks', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: IgnorePointer(child: Streak3Celebration())),
      ),
    );
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('🔥'), findsOneWidget);
    expect(find.text('3 jours consécutifs !'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
  });
}
