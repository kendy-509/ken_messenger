import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/auth_service.dart';
import 'package:ken_messenger/country_picker.dart';

void main() {
  group('Lang tout APK', () {
    test('defò a se fransè, nouvo kle yo nan 4 lang yo', () {
      const keys = [
        'welcomeTitle',
        'signIn',
        'createAccount',
        'forgotTitle',
        'securityQuestion',
        'recoveryQ1',
        'chooseCountry',
        'gameKat',
        'gameKesyon',
        'helpText',
        'privacyText',
        'phoneIncompleteExpected',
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
      expect(AppSettings.instance.t('newChat'), 'Nouvelle discussion');
      expect(AppSettings.instance.t('cancel'), 'Annuler');
    });

    test('kesyon sekirite: kle nouvo + ansyen tèks fransè', () {
      AppSettings.instance.language.value = 'ht';
      expect(AuthService.recoveryQuestionLabel('recoveryQ3'),
          'Ki prenon manman ou ?');
      expect(
        AuthService.recoveryQuestionLabel(
            'Quel est le prénom de votre mère ?'),
        'Ki prenon manman ou ?',
      );
      AppSettings.instance.language.value = 'fr';
    });

    test('non peyi a swiv lang lan', () {
      final haiti = kCountries.first;
      AppSettings.instance.language.value = 'fr';
      expect(haiti.localizedName, 'Haïti');
      AppSettings.instance.language.value = 'ht';
      expect(haiti.localizedName, 'Ayiti');
      AppSettings.instance.language.value = 'en';
      expect(haiti.localizedName, 'Haiti');
      AppSettings.instance.language.value = 'fr';
    });
  });
}
