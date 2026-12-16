import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/shell_page.dart';

void main() {
  testWidgets('tab bar + pwofil parèt, New Chat louvri kat la',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ShellPage()));
    await tester.pumpAndSettle();

    // Tab bar: kay, + New Chat, pwofil
    expect(find.text('+  New Chat'), findsOneWidget);
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.text('Discussions'), findsOneWidget);

    // New Chat: kat sou fon flou + Cancel
    await tester.tap(find.text('+  New Chat'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.contacts_outlined), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('New Contact'), findsOneWidget);
    expect(find.text('Composer un numéro'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Pwofil: seksyon yo
    await tester.tap(find.byIcon(Icons.person_outline));
    await tester.pumpAndSettle();
    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Gérer le profil'), findsOneWidget);
    expect(find.text('Mot de passe et sécurité'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Langue'), findsOneWidget);

    // Langue: 4 lang yo
    await tester.tap(find.text('Langue'));
    await tester.pumpAndSettle();
    expect(find.text('Français'), findsOneWidget);
    expect(find.text('Kreyòl'), findsOneWidget);
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Español'), findsOneWidget);
  });
}
