import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/shell_page.dart';

void main() {
  testWidgets('tab bar + pwofil parèt, New Chat louvri kat la',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ShellPage()));
    await tester.pumpAndSettle();

    // Tab bar: kay, + New Chat, pwofil
    expect(find.text('+  Démarrer'), findsOneWidget);
    expect(find.byIcon(Icons.home_rounded), findsOneWidget);
    expect(find.byIcon(Icons.person_outline), findsOneWidget);
    expect(find.text('Discussions'), findsOneWidget);

    // New Chat: kat sou fon flou + Cancel
    await tester.tap(find.text('+  Démarrer'));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.contacts_outlined), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('Nouveau contact'), findsOneWidget);
    expect(find.text('Composer un numéro'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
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

  testWidgets('Akèy byen òganize: Statut ak Discussions byen anlè',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ShellPage()));
    await tester.pumpAndSettle();

    final statutY = tester.getTopLeft(find.text('Statut')).dy;
    final discussionsY = tester.getTopLeft(find.text('Discussions')).dy;
    // Antèt la kole anlè: Statut pa desann lwen, Discussions swiv
    // touswit apre ranje statut a (pa gen gwo espas vid).
    expect(statutY, lessThan(75));
    expect(discussionsY, lessThan(200));
    expect(discussionsY, greaterThan(statutY));
    // Rechèch la vizib kòm opsyon: mo « Rechercher » sou menm liy
    // ak Support la, anlè nèt, pa bò Discussions ankò.
    expect(find.text('Rechercher'), findsOneWidget);
    final searchY = tester.getTopLeft(find.text('Rechercher')).dy;
    final supportY = tester.getTopLeft(find.text('Support')).dy;
    expect((searchY - supportY).abs(), lessThan(10));
    expect(searchY, lessThan(statutY));
    // Tab bar la rete jan l ye a.
    expect(find.text('+  Démarrer'), findsOneWidget);
  });

  testWidgets(
      'bul long-press: Enregistrer ce contact anlè, nimewo a deja ranpli',
      (tester) async {
    final summary = ConversationSummary(
      conversationId: 'c1',
      otherId: 'u2',
      otherName: '+50937000000',
      otherPhone: '+50937000000',
      otherPhotoUrl: null,
      lastMessage: null,
      unreadCount: 0,
      lastMessageAt: DateTime(2026, 12, 16),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showDiscussionOptions(
                  context,
                  dark: false,
                  summary: summary,
                ),
                child: const Text('Kenbe'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Kenbe'));
    await tester.pumpAndSettle();

    expect(find.text('Enregistrer ce contact'), findsOneWidget);
    expect(find.byIcon(Icons.person_add_alt_1_outlined), findsOneWidget);
    expect(find.text('Archiver'), findsOneWidget);
    expect(find.text('Épingler'), findsOneWidget);
    expect(find.text('Supprimer la discussion'), findsOneWidget);
    expect(find.text('Annuler'), findsOneWidget);
    // Opsyon anrejistre a anlè Archiver.
    expect(
      tester.getTopLeft(find.text('Enregistrer ce contact')).dy,
      lessThan(tester.getTopLeft(find.text('Archiver')).dy),
    );

    await tester.tap(find.text('Enregistrer ce contact'));
    await tester.pumpAndSettle();
    // Paj anrejistreman an louvri ak nimewo a deja ranpli (san +509 an doub).
    expect(find.text('Nouveau contact'), findsOneWidget);
    expect(find.text('37000000'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
  });

  testWidgets('bul long-press: kontak deja anrejistre = Modifier le nom',
      (tester) async {
    final summary = ConversationSummary(
      conversationId: 'c1',
      otherId: 'u2',
      otherName: 'Bon Bagay',
      otherPhone: '+50937000000',
      otherPhotoUrl: null,
      lastMessage: null,
      unreadCount: 0,
      lastMessageAt: DateTime(2026, 12, 16),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showDiscussionOptions(
                  context,
                  dark: false,
                  summary: summary,
                ),
                child: const Text('Kenbe'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Kenbe'));
    await tester.pumpAndSettle();

    expect(find.text('Modifier le nom'), findsOneWidget);
    expect(find.text('Enregistrer ce contact'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Modifier le nom')).dy,
      lessThan(tester.getTopLeft(find.text('Archiver')).dy),
    );

    await tester.tap(find.text('Modifier le nom'));
    await tester.pumpAndSettle();
    expect(find.text('Nouveau contact'), findsOneWidget);
    expect(find.text('Bon Bagay'), findsOneWidget);
    expect(find.text('37000000'), findsOneWidget);
  });
}
