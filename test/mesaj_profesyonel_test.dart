import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';

void main() {
  test('mesaj pwofesyonèl la la nan 4 lang yo', () {
    final expected = <String, String>{
      'fr':
          "Vos messages sont protégés, personne n'a accès à vos informations ni à vos discussions.",
      'ht':
          'Mesaj ou yo pwoteje, pèsonn pa gen aksè ak enfòmasyon ou ni ak diskisyon ou yo.',
      'en':
          'Your messages are protected, no one has access to your information or your conversations.',
      'es':
          'Tus mensajes están protegidos, nadie tiene acceso a tu información ni a tus conversaciones.',
    };
    for (final entry in expected.entries) {
      AppSettings.instance.language.value = entry.key;
      expect(AppSettings.instance.t('protectedMessages'), entry.value);
    }
    AppSettings.instance.language.value = 'fr';
  });

  test('banyè a stab anlè diskisyon an, anvan envitasyon jwèt la', () {
    final source = File('lib/chat_page.dart').readAsStringSync();
    final banner = source.indexOf('_protectedBanner(t, p),');
    final invite = source.indexOf('_gameInviteBanner(convId, t, p),');
    expect(banner, greaterThan(-1));
    expect(invite, greaterThan(banner));
    expect(source, contains("ValueKey('protected-messages-banner')"));
    expect(source, contains('Icons.lock_rounded'));
  });
}
