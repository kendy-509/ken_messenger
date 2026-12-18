import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/security_page.dart';
import 'package:ken_messenger/skeleton.dart';

void main() {
  test('kle sekirite yo nan 4 lang yo', () {
    const keys = [
      'twoStepTitle',
      'twoStepEnterPin',
      'twoStepWrongPin',
      'trustedDevices',
      'sessionEndedOtherDevice',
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

  testWidgets('PinPad: 6 chif rele onComplete', (tester) async {
    String? completed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PinPad(
            dark: false,
            onComplete: (pin) => completed = pin,
          ),
        ),
      ),
    );
    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(digit));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 300));
    expect(completed, '123456');
  });

  testWidgets('SkeletonRows parèt san spinner', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SkeletonRows(dark: false)),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(SkeletonRows), findsOneWidget);
  });
}
