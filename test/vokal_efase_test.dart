import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';

void main() {
  test('clearChat + clearChatConfirm egziste nan 4 lang yo', () {
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      for (final key in ['clearChat', 'clearChatConfirm']) {
        expect(AppSettings.instance.t(key), isNot(key),
            reason: '$key manke nan $lang');
        expect(AppSettings.instance.t(key), isNotEmpty);
      }
    }
    AppSettings.instance.language.value = 'fr';
    expect(AppSettings.instance.t('clearChat'),
        'Effacer toute la discussion');
  });
}
