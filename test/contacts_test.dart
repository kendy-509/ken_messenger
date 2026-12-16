import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/contact_display.dart';
import 'package:ken_messenger/contacts_page.dart';

void main() {
  test('Règle WhatsApp: enregistré -> nom choisi, non enregistré -> numéro', () {
    expect(
      resolveContactDisplayName(
        savedContactName: 'Tonton Jean',
        phone: '+50935340708',
      ),
      'Tonton Jean',
    );
    expect(
      resolveContactDisplayName(
        savedContactName: null,
        phone: '+50935340708',
      ),
      '+50935340708',
    );
    expect(
      resolveContactDisplayName(
        savedContactName: '   ',
        phone: '+50935340708',
      ),
      '+50935340708',
    );
  });

  test('smartContactPhone ne duplique jamais l\'indicatif pays', () {
    expect(smartContactPhone('+509', '35340708'), '+50935340708');
    expect(smartContactPhone('+509', '+50935340708'), '+50935340708');
    expect(smartContactPhone('+509', '50935340708'), '+50935340708');
    expect(smartContactPhone('+33', '0612345678'), '+33612345678');
  });

  test('buildSummaries avec contactNamesByPhone cache le display_name public', () {
    final summaries = buildSummaries(
      conversationRows: [
        {
          'id': 'c1',
          'user_low': 'me',
          'user_high': 'savedUser',
          'last_message_at': '2026-12-15T18:00:00Z',
        },
        {
          'id': 'c2',
          'user_low': 'me',
          'user_high': 'strangerUser',
          'last_message_at': '2026-12-15T18:01:00Z',
        },
      ],
      messageRows: const [],
      deletedForMeIds: const {},
      profilesById: {
        'savedUser': {'display_name': 'Pseudo Public', 'phone': '+50911111111'},
        'strangerUser': {'display_name': 'Inconnu Public', 'phone': '+50922222222'},
      },
      myId: 'me',
      contactNamesByPhone: {'+50911111111': 'Maman'},
    );

    final byOther = {for (final s in summaries) s.otherId: s};
    expect(byOther['savedUser']!.otherName, 'Maman');
    expect(byOther['strangerUser']!.otherName, '+50922222222');
  });

  testWidgets('Contacts: lis kontak + bouton New Contact, New Contact: chan yo',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: NewChatPage(dark: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('Mes contacts'), findsOneWidget);
    expect(
      find.text('Rechercher un nom ou composer un numéro'),
      findsOneWidget,
    );

    // Ouvri New Contact depi ikòn anlè a : chan senp (Nom + Numéro + Enregistrer)
    await tester.tap(find.byIcon(Icons.person_add_alt_1_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('New Contact'), findsOneWidget);
    expect(find.text('Nom'), findsOneWidget);
    expect(find.text('Numéro de téléphone'), findsOneWidget);
    expect(find.text('+509'), findsOneWidget);
    expect(find.text('Enregistrer'), findsOneWidget);
  });

  testWidgets('PersonTile affiche icône Message et icône Appel devant chaque contact',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PersonTile(
            dark: false,
            name: 'Widline',
            phone: '+50935340708',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Widline'), findsOneWidget);
    expect(find.text('+50935340708'), findsOneWidget);
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    expect(find.byIcon(Icons.call_rounded), findsOneWidget);
  });
}
