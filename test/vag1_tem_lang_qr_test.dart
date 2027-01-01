import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/deep_link_service.dart';
import 'package:ken_messenger/qr_profile_page.dart';
import 'package:ken_messenger/ui_polish.dart';

void main() {
  final settings = AppSettings.instance;

  tearDown(() {
    settings.resetTheme();
    settings.language.value = 'fr';
    DeepLinkService.instance.clearPending();
  });

  group('Pwen 2 — derive tèm lan', () {
    test('chak chwa derive bon bool dark la', () {
      expect(AppSettings.deriveDark(ThemeChoice.light), isFalse);
      expect(AppSettings.deriveDark(ThemeChoice.dark), isTrue);
      expect(AppSettings.deriveDark(ThemeChoice.oled), isTrue);
      expect(
        AppSettings.deriveDark(ThemeChoice.konfo, konfoDark: true),
        isTrue,
      );
      expect(
        AppSettings.deriveDark(ThemeChoice.konfo, konfoDark: false),
        isFalse,
      );
    });

    test('isDayAt fwontyè 7h/19h + ka envèse 19h/7h', () {
      DateTime at(int h, [int m = 0]) => DateTime(2027, 1, 1, h, m);
      expect(AppSettings.isDayAt(at(6, 59), 7, 19), isFalse);
      expect(AppSettings.isDayAt(at(7), 7, 19), isTrue);
      expect(AppSettings.isDayAt(at(18, 59), 7, 19), isTrue);
      expect(AppSettings.isDayAt(at(19), 7, 19), isFalse);
      // Envèse: Clair 19h -> 7h.
      expect(AppSettings.isDayAt(at(20), 19, 7), isTrue);
      expect(AppSettings.isDayAt(at(12), 19, 7), isFalse);
      expect(AppSettings.isDayAt(at(7), 19, 7), isFalse);
      expect(AppSettings.isDayAt(at(19), 19, 7), isTrue);
    });

    test('untilNextBoundary rive egzakteman sou fwontyè a', () {
      expect(
        AppSettings.untilNextBoundary(DateTime(2027, 1, 1, 6, 59), 7, 19),
        const Duration(minutes: 1),
      );
      expect(
        AppSettings.untilNextBoundary(DateTime(2027, 1, 1, 19, 1), 7, 19),
        const Duration(hours: 11, minutes: 59),
      );
      expect(
        AppSettings.untilNextBoundary(DateTime(2027, 1, 1, 12), 7, 19),
        const Duration(hours: 7),
      );
    });

    test('applyChoice Orè derive dark + reset anile tout', () {
      settings.applyChoice(ThemeChoice.ore, now: DateTime(2027, 1, 1, 20));
      expect(settings.choice.value, ThemeChoice.ore);
      expect(settings.dark.value, isTrue);
      settings.refreshOre(now: DateTime(2027, 1, 2, 8));
      expect(settings.dark.value, isFalse);
      settings.resetTheme();
      expect(settings.choice.value, ThemeChoice.light);
      expect(settings.dark.value, isFalse);
      expect(settings.textScaleFactor, 1.0);
    });

    test('Konfò Je: faktè borne, 1,0 egzakteman deyò Konfò', () {
      settings.applyChoice(ThemeChoice.dark);
      expect(settings.textScaleFactor, 1.0);
      settings.applyChoice(
        ThemeChoice.konfo,
        konfoSize: 20,
        konfoDark: true,
      );
      expect(settings.dark.value, isTrue);
      expect(settings.textScaleFactor, 1.25);
      settings.applyChoice(ThemeChoice.konfo, konfoSize: 13);
      expect(settings.textScaleFactor, 0.85);
      settings.applyChoice(ThemeChoice.konfo, konfoSize: 16);
      expect(settings.textScaleFactor, 1.0);
    });

    test('palèt OLED nwa pi, Sombre/Clair pa chanje', () {
      settings.applyChoice(ThemeChoice.oled);
      expect(settings.dark.value, isTrue);
      expect(kenScaffoldBg(true), const Color(0xFF000000));
      expect(kenCardBg(true), const Color(0xFF0A0A0A));
      expect(kenFieldBg(true), const Color(0xFF111111));
      settings.applyChoice(ThemeChoice.dark);
      expect(kenScaffoldBg(true), const Color(0xFF0B0B0D));
      expect(kenCardBg(true), const Color(0xFF17171B));
      settings.applyChoice(ThemeChoice.light);
      expect(kenScaffoldBg(false), const Color(0xFFF6F6F8));
      expect(kenCardBg(false), Colors.white);
    });

    test('loadFromSettings migrasyon + valè fatra san crash', () {
      settings.loadFromSettings({'dark': true});
      expect(settings.choice.value, ThemeChoice.dark);
      settings.loadFromSettings({'theme_mode': 'oled', 'dark': false});
      expect(settings.choice.value, ThemeChoice.oled);
      expect(settings.dark.value, isTrue);
      settings.loadFromSettings({
        'theme_mode': 'konfo',
        'konfo_size': 18,
        'konfo_dark': true,
      });
      expect(settings.choice.value, ThemeChoice.konfo);
      expect(settings.konfoSize.value, 18);
      expect(settings.dark.value, isTrue);
      settings.loadFromSettings({
        'theme_mode': 'ore',
        'ore_day': 6,
        'ore_night': 18,
      }, now: DateTime(2027, 1, 1, 20));
      expect(settings.choice.value, ThemeChoice.ore);
      expect(settings.oreDay.value, 6);
      expect(settings.oreNight.value, 18);
      expect(settings.dark.value, isTrue);
      settings.cancelOreTimer();
      settings.loadFromSettings({'theme_mode': 'fatras', 'dark': true});
      expect(settings.choice.value, ThemeChoice.dark);
      settings.loadFromSettings(null);
      expect(settings.choice.value, ThemeChoice.light);
      expect(settings.dark.value, isFalse);
    });
  });

  group('Pwen 13a — parite lang yo', () {
    test('ht/en/es gen egzakteman menm kle ak fr, okenn vid', () {
      final fr = AppSettings.translationKeys('fr');
      expect(fr.length, greaterThan(1000));
      for (final lang in ['ht', 'en', 'es']) {
        final keys = AppSettings.translationKeys(lang);
        expect(fr.difference(keys), isEmpty, reason: '$lang manke kle');
        expect(keys.difference(fr), isEmpty, reason: '$lang gen kle anplis');
        for (final key in keys) {
          expect(
            AppSettings.tFor(lang, key).trim(),
            isNotEmpty,
            reason: '$lang/$key vid',
          );
        }
      }
    });

    test('kle Trajet/Coffre/Intro yo tradui vre', () {
      for (final key in [
        'safeTitle',
        'safeStart',
        'vaultHide',
        'vaultPinWrong',
        'introDelete',
        'safeStartWithoutLocation',
        'vaultNotifMessages',
        'ephemeralTitle',
      ]) {
        for (final lang in ['ht', 'en', 'es']) {
          expect(
            AppSettings.tFor(lang, key),
            isNot(AppSettings.tFor('fr', key)),
            reason: '$lang/$key rete fransè',
          );
        }
      }
      expect(AppSettings.tFor('ht', 'safeTitle'), 'Trajè sekirize');
      expect(AppSettings.tFor('en', 'vaultTitle'), 'Secret vault');
      expect(AppSettings.tFor('es', 'introTitle'), 'Intro de voz (5 s)');
    });

    test('kopi fransè ki te rete yo korije', () {
      expect(AppSettings.tFor('ht', 'likes'), 'Mwen renmen');
      expect(AppSettings.tFor('ht', 'status'), 'Estati');
      expect(AppSettings.tFor('ht', 'wallpaper'), 'Fon ekran');
      expect(AppSettings.tFor('ht', 'salonMute'), 'Silansye');
      expect(AppSettings.tFor('en', 'themeNoir'), 'Classic Black');
    });
  });

  group('Pwen 13a — mwa anivèsè yo', () {
    test('4 lang, kapitalize, clamp 0/13 san crash', () {
      expect(kenMonthNames('fr').length, 12);
      expect(kenMonthName(1, 'fr'), 'janvier');
      expect(kenMonthName(12, 'ht'), 'desanm');
      expect(kenMonthName(1, 'ht', capitalized: true), 'Janvye');
      expect(kenMonthName(2, 'en'), 'February');
      expect(kenMonthName(9, 'es'), 'septiembre');
      expect(kenMonthName(0, 'ht'), 'janvye');
      expect(kenMonthName(13, 'ht'), 'desanm');
      expect(kenMonthName(5, 'xx'), 'mai');
    });
  });

  group('Pwen 13a — QR deep-link', () {
    const uuid = '123e4567-e89b-12d3-a456-426614174000';

    test('manifest + MainActivity gen intent-filter/kanal la', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android.intent.action.VIEW'));
      expect(manifest, contains('android.intent.category.BROWSABLE'));
      expect(manifest, contains('android:scheme="kenmessenger"'));
      expect(manifest, contains('android:host="user"'));
      expect(manifest, contains('android.permission.INTERNET'));
      final activity = File(
        'android/app/src/main/kotlin/com/kendy/ken_messenger/MainActivity.kt',
      ).readAsStringSync();
      expect(activity, contains('ken_messenger/deep_link'));
      expect(activity, contains('onNewIntent'));
      expect(activity, contains('initialLink'));
      expect(activity, contains('onLink'));
    });

    test('lyen envalab inyore, valab rete an atant', () {
      final service = DeepLinkService.instance;
      service.handleLink('https://example.com/user/$uuid');
      expect(service.pendingUserId, isNull);
      service.handleLink('kenmessenger://user/pa-yon-uuid');
      expect(service.pendingUserId, isNull);
      service.handleLink('kenmessenger://user/$uuid');
      expect(service.pendingUserId, uuid);
      service.clearPending();
      expect(service.pendingUserId, isNull);
    });

    testWidgets('openKenProfileLink: pwòp QR / pa jwenn / erè', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      expect(
        await openKenProfileLink(ctx, uuid, dark: false, myId: uuid),
        OpenKenProfileResult.ownProfile,
      );
      expect(
        await openKenProfileLink(
          ctx,
          uuid,
          dark: false,
          myId: 'autre',
          profileFetcher: (_) async => null,
        ),
        OpenKenProfileResult.notFound,
      );
      expect(
        await openKenProfileLink(
          ctx,
          uuid,
          dark: false,
          myId: 'autre',
          profileFetcher: (_) async => throw Exception('rezo'),
        ),
        OpenKenProfileResult.error,
      );
    });
  });
}
