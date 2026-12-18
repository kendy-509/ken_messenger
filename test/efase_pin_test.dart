import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/security_page.dart';

void main() {
  test('kle efase kont + PIN bliye nan 4 lang yo', () {
    const keys = [
      'pinForgot',
      'pinResetTitle',
      'pinResetSubtitle',
      'pinResetAnswer',
      'pinResetContinue',
      'pinResetDone',
      'pinResetNoQuestion',
      'pinResetWrongAnswer',
      'deleteAccount',
      'deleteAccountSubtitle',
      'deleteAccountWarning',
      'deleteAccountPassword',
      'deleteAccountConfirmTitle',
      'deleteAccountConfirmBody',
      'deleteAccountDone',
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

  testWidgets('Paj efase kont: bouton an dezaktive san modpas', (tester) async {
    AppSettings.instance.language.value = 'fr';
    await tester.pumpWidget(
      const MaterialApp(home: DeleteAccountPage(dark: false)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    final button = find.widgetWithText(FilledButton, 'Supprimer mon compte');
    expect(button, findsOneWidget);
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField), 'secret123');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('Ekran PIN: bouton PIN bliye a la', (tester) async {
    AppSettings.instance.language.value = 'fr';
    await tester.pumpWidget(
      MaterialApp(home: PinVerifyPage(onVerified: () {})),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Code PIN oublié ?'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
