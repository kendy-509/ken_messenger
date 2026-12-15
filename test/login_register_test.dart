import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/country_picker.dart';
import 'package:ken_messenger/login_page.dart';
import 'package:ken_messenger/register_page.dart';

void main() {
  testWidgets('login: foto mitan an, chan yo monte, enskripsyon parèt',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Bon retour'), findsOneWidget);
    expect(find.text('Pas encore de compte ? '), findsOneWidget);
    expect(find.text('Créer un compte'), findsOneWidget);
    // Drapo Ayiti + kòd la parèt nan bouton an.
    expect(find.text('+509'), findsOneWidget);
  });

  testWidgets('enskripsyon: paj la parèt ak chan yo', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
    await tester.pump(const Duration(milliseconds: 1100));
    expect(find.text('Créer un compte'), findsOneWidget);
    expect(find.text("S'inscrire"), findsOneWidget);
    expect(find.text('Déjà un compte ? '), findsOneWidget);
  });

  testWidgets('lis peyi: drapo bò kòd yo, bouton soti a fèmen l',
      (tester) async {
    Country chosen = kCountries.first;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CountryCodeButton(
              country: chosen,
              onChanged: (c) => setState(() => chosen = c),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(CountryCodeButton));
    await tester.pumpAndSettle();
    expect(find.text('Choisissez votre pays'), findsOneWidget);
    expect(find.text('Haïti'), findsOneWidget);
    // Soti san chwazi: bouton X la fèmen lis la.
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.text('Choisissez votre pays'), findsNothing);
    expect(chosen.code, '+509');
    // Chwazi yon lòt peyi: kòd la chanje.
    await tester.tap(find.byType(CountryCodeButton));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'France');
    await tester.pumpAndSettle();
    await tester.tap(find.text('France').last);
    await tester.pumpAndSettle();
    expect(chosen.code, '+33');
  });
}
