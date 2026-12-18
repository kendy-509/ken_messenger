import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contact_display.dart';

void main() {
  group('envitasyon WhatsApp', () {
    test('non moun ki envite a antre nan mesaj la, 4 lang', () {
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        final msg = inviteMessage(
            AppSettings.instance.t('inviteText'), 'Kendy');
        expect(msg, contains('Kendy'), reason: lang);
        expect(msg, isNot(contains('{name}')), reason: lang);
        expect(msg, contains('https://kendy-509.github.io/ken-messenger/'),
            reason: lang);
        expect(msg, contains('Play Store'), reason: lang);
      }
      AppSettings.instance.language.value = 'fr';
    });

    test('non vid: Ken Messenger parèt, mesaj la rete klè', () {
      final msg = inviteMessage('✨ {name} t\'invite', '  ');
      expect(msg, '✨ Ken Messenger t\'invite');
    });
  });
}
