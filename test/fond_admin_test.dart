import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_service.dart';
import 'package:ken_messenger/app_background.dart';
import 'package:ken_messenger/app_settings.dart';

void main() {
  group('Fond Akèy / Pwofil (admin)', () {
    test('kle tradiksyon fond yo nan 4 lang yo', () {
      const keys = [
        'adminBackgrounds',
        'backgroundHome',
        'backgroundProfile',
        'backgroundHint',
        'backgroundDefault',
        'backgroundCustom',
        'backgroundChoose',
        'backgroundReset',
        'backgroundResetConfirm',
      ];
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in keys) {
          expect(AppSettings.instance.t(key), isNot(key),
              reason: '$lang $key');
          expect(AppSettings.instance.t(key), isNotEmpty);
        }
      }
      AppSettings.instance.language.value = 'fr';
      expect(AppSettings.instance.t('backgroundHome'),
          "Fond de l'accueil");
    });

    test('AppBackgrounds li liy sèvè yo, defò si pa genyen', () {
      final empty = AppBackgrounds.fromRows(const []);
      expect(empty.homeUrl, isNull);
      expect(empty.profileUrl, isNull);

      final backgrounds = AppBackgrounds.fromRows([
        {'key': 'home', 'image_url': 'https://x/home.jpg'},
        {'key': 'profile', 'image_url': 'https://x/profile.jpg'},
        {'key': 'home', 'image_url': ''},
      ]);
      expect(backgrounds.homeUrl, 'https://x/home.jpg');
      expect(backgrounds.profileUrl, 'https://x/profile.jpg');
    });

    testWidgets('san foto sèvè, fond defò a parèt', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AppBackground(
              bgKey: 'home',
              asset: 'assets/images/home_background.jpg',
              dark: false,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
    });
  });
}
