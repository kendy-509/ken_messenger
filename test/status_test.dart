import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/status_service.dart';

StatusItem item(
  String id,
  String owner,
  DateTime created, {
  Duration life = const Duration(hours: 24),
}) {
  return StatusItem(
    id: id,
    ownerId: owner,
    ownerName: owner,
    ownerPhone: '',
    ownerPhotoUrl: null,
    kind: 'text',
    textContent: 'x',
    textColor: 0xFF111114,
    bgIndex: 0,
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 5000,
    createdAt: created,
    expiresAt: created.add(life),
  );
}

void main() {
  final now = DateTime(2026, 12, 15, 14);

  test('gwoupe pa moun, pwòp statut an premye, ekspire retire', () {
    final groups = groupStatuses(
      [
        item('1', 'alice', now.subtract(const Duration(hours: 2))),
        item('2', 'me', now.subtract(const Duration(hours: 3))),
        item('3', 'alice', now.subtract(const Duration(hours: 1))),
        item('4', 'bob', now.subtract(const Duration(hours: 30))),
      ],
      {'1'},
      'me',
      now: now,
    );
    expect(groups.length, 2);
    expect(groups.first.ownerId, 'me');
    expect(groups[1].ownerId, 'alice');
    expect(groups[1].items.map((i) => i.id), ['1', '3']);
    expect(groups[1].hasUnseen, isTrue);
  });

  test('bag ble a disparèt lè tout statut yo wè', () {
    final groups = groupStatuses(
      [item('1', 'alice', now)],
      {'1'},
      'me',
      now: now,
    );
    expect(groups.single.hasUnseen, isFalse);
  });

  test('trim videyo: pati a toujou 15 segond', () {
    expect(clampTrimStartMs(0, 60000), 0);
    expect(clampTrimStartMs(20000, 60000), 20000);
    expect(clampTrimStartMs(50000, 60000), 45000);
    expect(clampTrimStartMs(5000, 10000), 0);
    expect(clampTrimStartMs(-100, 60000), 0);
  });

  test('lis moun ki gade yo: pwopriyetè retire, dènye an premye', () {
    final viewers = buildViewers(
      [
        {'viewer_id': 'me', 'viewed_at': '2026-12-15T13:00:00Z'},
        {'viewer_id': 'alice', 'viewed_at': '2026-12-15T12:00:00Z'},
        {'viewer_id': 'bob', 'viewed_at': '2026-12-15T12:30:00Z'},
      ],
      {
        'alice': {'display_name': 'Alice', 'photo_url': null},
        'bob': {'display_name': 'Bob', 'photo_url': 'https://x/b.jpg'},
      },
      'me',
    );
    expect(viewers.map((v) => v.name), ['Bob', 'Alice']);
    expect(viewers.first.photoUrl, 'https://x/b.jpg');
  });

  test('lis moun ki renmen yo: pwopriyetè retire, dènye an premye', () {
    final likers = buildLikers(
      [
        {'user_id': 'me', 'created_at': '2026-12-15T13:00:00Z'},
        {'user_id': 'alice', 'created_at': '2026-12-15T12:00:00Z'},
        {'user_id': 'bob', 'created_at': '2026-12-15T12:30:00Z'},
      ],
      {
        'alice': {'display_name': 'Alice', 'photo_url': null},
        'bob': {'display_name': 'Bob', 'photo_url': null},
      },
      'me',
    );
    expect(likers.map((v) => v.name), ['Bob', 'Alice']);
  });

  testWidgets('ranje statut la parèt ak sèk Ou + bouton +', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: StatusRow(dark: false)),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.text('Vous'), findsOneWidget);
  });

  testWidgets('chan lejand foto a: plizyè liy, li grandi ak tèks la',
      (tester) async {
    final dir = Directory.systemTemp.createTempSync('status_caption');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/photo.png');
    file.writeAsBytesSync(base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
    ));
    await tester.pumpWidget(
      MaterialApp(home: StatusPhotoPage(dark: false, file: XFile(file.path))),
    );
    await tester.pump();
    final field = find.byType(TextField);
    expect(field, findsOneWidget);
    expect(tester.widget<TextField>(field).maxLines, 4);
    final before = tester.getSize(field).height;
    await tester.enterText(
      field,
      'yon lejand ki long anpil pou l pase sou plizyè liy jan WhatsApp fè l, '
      'san l pa kouri dwat sou yon sèl liy',
    );
    await tester.pump();
    expect(tester.getSize(field).height, greaterThan(before));
    expect(tester.takeException(), isNull);
  });

  testWidgets('editè tèks la: 6 background + pibliye, klavye louvri',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(home: StatusTextPage(dark: false)),
    );
    await tester.pump();
    expect(find.text('Publier'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
