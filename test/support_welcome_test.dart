import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';

void main() {
  test('mesaj byenvini Support la la nan 4 lang yo', () {
    final expected = <String, String>{
      'fr':
          'Bienvenue au Support Ken Messenger. Écrivez-nous, nous vous répondons au plus vite.',
      'ht':
          'Byenveni nan Support Ken Messenger. Ekri nou, n ap reponn ou pi vit posib.',
      'en':
          'Welcome to Ken Messenger Support. Write to us, we will reply as soon as possible.',
      'es':
          'Bienvenido al Soporte de Ken Messenger. Escríbenos, te respondemos lo antes posible.',
    };
    for (final entry in expected.entries) {
      AppSettings.instance.language.value = entry.key;
      expect(AppSettings.instance.t('supportWelcome'), entry.value);
    }
    AppSettings.instance.language.value = 'fr';
  });

  test('banyè byenvini an anlè mesaj yo, diskisyon Support la sèlman', () {
    final source = File('lib/chat_page.dart').readAsStringSync();
    final protected = source.indexOf('_protectedBanner(t, p),');
    final welcome =
        source.indexOf('if (widget.support) _supportWelcomeBanner(t, p),');
    final messages = source.indexOf('_buildMessages(convId, t, p)');
    expect(protected, greaterThan(-1));
    expect(welcome, greaterThan(protected));
    expect(messages, greaterThan(welcome));
    expect(source, contains("ValueKey('support-welcome-banner')"));
    expect(source, contains('Icons.support_agent_rounded'));
    expect(source, contains("t('supportWelcome')"));
  });
}
