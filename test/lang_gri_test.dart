import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/main.dart';

void main() {
  test('ht pase an fr pou sistèm lan, lòt lang yo rete', () {
    expect(systemLocaleFor('ht'), const Locale('fr'));
    expect(systemLocaleFor('fr'), const Locale('fr'));
    expect(systemLocaleFor('en'), const Locale('en'));
    expect(systemLocaleFor('es'), const Locale('es'));
  });

  for (final lang in ['fr', 'ht', 'en', 'es']) {
    testWidgets('pa gen ekran gri an $lang ak yon chan tèks',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          locale: systemLocaleFor(lang),
          supportedLocales: const [
            Locale('fr'),
            Locale('en'),
            Locale('es'),
          ],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Scaffold(body: TextField()),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsOneWidget);
    });
  }
}
