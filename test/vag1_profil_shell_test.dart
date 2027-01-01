import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/profile_page.dart';
import 'package:ken_messenger/shell_page.dart';

/// Vag 1 — ekip Profil/Shell: tèm yon sèl seleksyon, save profil
/// dirty/offline, mwa anivèsè, shell choice/orè, aperçu ephemeral.
void main() {
  final profile = File('lib/profile_page.dart').readAsStringSync();
  final shell = File('lib/shell_page.dart').readAsStringSync();

  setUp(() {
    AppSettings.instance.language.value = 'fr';
    AppSettings.instance.applyChoice(ThemeChoice.light);
  });
  tearDown(() {
    AppSettings.instance.language.value = 'fr';
    AppSettings.instance.applyChoice(ThemeChoice.light);
  });

  group('sous: ThemePage yon sèl seleksyon choice', () {
    test('seleksyon an soti nan choice, pa settings theme_mode ni dark', () {
      expect(profile, contains('ValueListenableBuilder<ThemeChoice>'));
      expect(profile, contains('selected: choice == ThemeChoice.oled'));
      expect(profile, contains('selected: choice == ThemeChoice.konfo'));
      expect(profile, contains('selected: choice == ThemeChoice.ore'));
      // Ansyen de sistèm seleksyon yo disparèt.
      expect(profile.contains("settings['theme_mode'] =="), isFalse);
      expect(profile.contains('selected = dark == value'), isFalse);
    });

    test('Clair/Sombre sove theme_mode, rollback + saving sou tout mòd', () {
      expect(profile, contains("'theme_mode': _modeName(choice)"));
      expect(profile, contains('ThemeChoice.light => \'light\''));
      expect(profile, contains('ThemeChoice.dark => \'dark\''));
      expect(profile, contains('settings.applyChoice(prevChoice)'));
      expect(profile, contains('onTap: _saving ? null : onTap'));
    });

    test('picker lè Orè + slider Konfò live', () {
      expect(profile, contains('showTimePicker'));
      expect(profile, contains("'ore_day': day.hour"));
      expect(profile, contains("'ore_night': night.hour"));
      // Slider a aplike gwosè a pandan glise a, pa sèlman apèsi a.
      expect(profile, contains('settings.konfoSize.value = v;'));
      expect(profile, contains("'konfo_size': settings.konfoSize.value"));
    });

    test('trailing Profil la montre non mòd la', () {
      expect(profile, contains('ThemeChoice.oled => \'OLED\''));
      expect(
          profile.contains("trailing: dark ? t('dark') : t('light')"), isFalse);
    });
  });

  group('sous: save profil dirty + offline', () {
    test('sèlman chan dirty yo pati, nan file profile la', () {
      expect(profile, contains("if (_bioDirty)"));
      expect(profile, contains("if (_auraDirty) payload['aura_id']"));
      expect(profile, contains('OfflineActions.instance.enqueue('));
      expect(profile, contains("'profile:\$ownerId'"));
      // Ansyen de ekriti dirèk yo pa la ankò nan save idantite a.
      expect(profile.contains('AuthService.instance.updateName'), isFalse);
    });

    test('non vid = mesaj, pa anilasyon an silans', () {
      expect(profile, contains('nameRefused'));
      expect(profile, contains('Le nom ne peut pas être vide.'));
    });

    test('re-seed live sèlman chan ki pa dirty', () {
      expect(profile, contains('if (!_nameDirty)'));
      expect(profile, contains('if (!_bioDirty)'));
      expect(profile, contains('if (!_auraDirty)'));
      expect(profile, contains('if (!_birthdayDirty)'));
      expect(profile.contains('_identitySeeded'), isFalse);
    });

    test('chip Aura Aucune la la nan Gérer le profil', () {
      expect(profile, contains("kenTr4('Aucune', 'Okenn'"));
      expect(profile, contains('_auraDirty = true'));
    });
  });

  group('sous: dropdown mwa + clamp jou', () {
    test('kenMonthNames nan lang lan, pa lis fransè hardcode', () {
      expect(profile, contains('kenMonthNames('));
      expect(profile, contains('capitalized: true'));
      expect(profile.contains("'janvier'"), isFalse);
      expect(profile, contains('_clampDay(_bDay!, v)'));
    });

    test('kenMonthNames ht: 12 mwa kapitalize', () {
      final months = kenMonthNames('ht', capitalized: true);
      expect(months, hasLength(12));
      expect(months.first, 'Janvye');
      expect(months[1], 'Fevriye');
    });
  });

  group('sous: shell', () {
    test('loadFromSettings + koute choice + resumed Orè', () {
      expect(shell, contains('AppSettings.instance.loadFromSettings(s)'));
      expect(shell, contains('valueListenable: AppSettings.instance.choice'));
      expect(shell, contains('ThemeChoice.ore'));
      expect(shell.contains("AppSettings.instance.dark.value = s['dark']"),
          isFalse);
    });

    test('_TabBar pa manyen: okenn choice anndan l', () {
      final start = shell.indexOf('class _TabBar');
      final end = shell.indexOf('class _HomeTab');
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      expect(shell.substring(start, end).contains('ThemeChoice'), isFalse);
    });

    test('aperçu ephemeral pase nan t(ephemeralTitle)', () {
      expect(shell, contains("t('ephemeralTitle')"));
    });
  });

  group('widget: ThemePage', () {
    testWidgets('yon sèl koche, li swiv choice la', (tester) async {
      AppSettings.instance.applyChoice(ThemeChoice.oled);
      await tester.pumpWidget(
        const MaterialApp(home: ThemePage(dark: true)),
      );
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      AppSettings.instance.applyChoice(ThemeChoice.light);
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      AppSettings.instance.applyChoice(ThemeChoice.ore);
      await tester.pump();
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

      // Anile timer Orè a anvan tès la fini.
      AppSettings.instance.applyChoice(ThemeChoice.light);
      AppSettings.instance.cancelOreTimer();
    });
  });

  group('aperçu ephemeral', () {
    test('tit tradui a, pa body a', () {
      final summary = ConversationSummary(
        conversationId: 'c1',
        otherId: 'other',
        otherName: 'Patricia',
        otherPhone: '+50912345678',
        otherPhotoUrl: null,
        lastMessage: ChatMessage(
          id: 'm1',
          conversationId: 'c1',
          senderId: 'other',
          kind: 'ephemeral',
          body: 'sekre',
          mediaUrl: null,
          mediaStartMs: 0,
          durationMs: 0,
          replyToId: null,
          statusText: null,
          deliveredAt: null,
          readAt: null,
          createdAt: DateTime(2027, 1, 1),
          deletedForEveryone: false,
          reactions: const [],
        ),
        unreadCount: 0,
        lastMessageAt: DateTime(2027, 1, 1),
      );
      final preview = chatPreview(summary);
      expect(preview, '⏳ ${AppSettings.instance.t('ephemeralTitle')}');
      expect(preview.contains('sekre'), isFalse);
    });
  });
}
