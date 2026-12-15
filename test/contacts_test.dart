import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contacts_page.dart';

void main() {
  testWidgets('New Chat: lis zanmi + rechèch, New Contact: chan yo',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: NewChatPage(dark: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('New Chat'), findsWidgets);
    expect(find.text('Mes contacts'), findsOneWidget);
    expect(
      find.text('Rechercher un nom ou composer un numéro'),
      findsOneWidget,
    );

    // New Contact: non + nimewo + sove
    await tester.tap(find.byIcon(Icons.person_add_alt_1_rounded));
    await tester.pumpAndSettle();
    expect(find.text('New Contact'), findsOneWidget);
    expect(find.text('Nom'), findsOneWidget);
    expect(find.text('Numéro de téléphone'), findsOneWidget);
    expect(find.text('+509'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
  });
}
