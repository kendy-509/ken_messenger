import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'dart:io';

import 'package:ken_messenger/offline_cache.dart';
import 'package:ken_messenger/profile_page.dart';

void main() {
  test('Konfidansyalite: pa gen kloz lalwa nan nimewo 2, 4 lang yo', () {
    const banned = [
      'sauf obligation légale',
      'sof si lalwa oblije nou',
      'except where legally required',
      'salvo obligación legal',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      final text = AppSettings.instance.t('privacyText');
      for (final phrase in banned) {
        expect(text.contains(phrase), isFalse,
            reason: '"$phrase" toujou la an $lang');
      }
      // 7 seksyon nimewote yo la nan chak lang.
      for (var i = 1; i <= 7; i++) {
        expect(text.contains('\n\n$i. '), isTrue,
            reason: 'seksyon $i manke an $lang');
      }
    }
    AppSettings.instance.language.value = 'fr';
  });

  testWidgets('Paj Konfidansyalite: tit + kat seksyon yo parèt',
      (tester) async {
    AppSettings.instance.language.value = 'ht';
    await tester.pumpWidget(
      const MaterialApp(home: PrivacyPage(dark: false)),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Konfidansyalite'), findsWidgets);
    expect(find.text('Politik konfidansyalite Ken Messenger'), findsOneWidget);
    expect(find.text('Done ou yo pwoteje'), findsOneWidget);
    expect(find.text('Mesaj ou yo prive'), findsOneWidget);
    expect(
      find.textContaining('nou pa pataje yo ak pèsonn.'),
      findsOneWidget,
    );
    expect(find.textContaining('lalwa'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    AppSettings.instance.language.value = 'fr';
  });

  test('kle anons foto nan 4 lang yo', () {
    const keys = [
      'announcementChannelSubtitle',
      'announcementAddPhoto',
      'announcementRemovePhoto',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      for (final key in keys) {
        expect(AppSettings.instance.t(key), isNot(key),
            reason: '$key manke an $lang');
      }
    }
    AppSettings.instance.language.value = 'fr';
  });

  test('dekonekte: foto yo rete, mesaj yo efase', () async {
    final dir = await Directory.systemTemp.createTemp('ken_cache_test');
    OfflineCache.instance.overrideDirectory = dir;
    try {
      await OfflineCache.instance.save('user1', {
        'owner': 'user1',
        'my_profile': {'id': 'user1', 'photo_url': 'https://x/me.jpg'},
        'summaries': [
          {'conversation_id': 'c1', 'last_message': {'body': 'sekre'}},
        ],
        'messages': {
          'c1': [
            {'body': 'sekre'},
          ],
        },
      });
      await OfflineCache.instance.stripToHomePhotos('user1', [
        {
          'conversation_id': 'c1',
          'other_id': 'user2',
          'other_name': 'Steph',
          'other_photo_url': 'https://x/steph.jpg',
          'last_message': null,
        },
      ]);
      final data = await OfflineCache.instance.load('user1');
      expect(data, isNotNull);
      expect((data!['my_profile'] as Map)['photo_url'], 'https://x/me.jpg');
      expect(data['home_skeleton'], isNotNull);
      expect(data.containsKey('messages'), isFalse);
      expect(data.containsKey('summaries'), isFalse);
      // Lòt kont pa li kach la.
      expect(await OfflineCache.instance.load('user2'), isNull);
    } finally {
      OfflineCache.instance.overrideDirectory = null;
      await dir.delete(recursive: true);
    }
  });
}
