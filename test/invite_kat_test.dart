import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contact_display.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/phone_contacts_service.dart';

void main() {
  test('whatsAppJid: nimewo a vin destinataire WhatsApp dirèk', () {
    expect(whatsAppJid('+50935340708'), '50935340708@s.whatsapp.net');
    expect(whatsAppJid('509 3534 0708'), '50935340708@s.whatsapp.net');
    expect(whatsAppJid('+1 (305) 555-0100'), '13055550100@s.whatsapp.net');
    expect(whatsAppJid(''), isNull);
    expect(whatsAppJid('abc'), isNull);
  });

  test('invite: foto + mesaj + nimewo destinataire pase bay natif la', () {
    final page = File('lib/contacts_page.dart').readAsStringSync();
    expect(page.contains("'phone': phone"), isTrue,
        reason: 'nimewo a pase bay kanal share la');
    final kotlin = File(
      'android/app/src/main/kotlin/com/kendy/ken_messenger/MainActivity.kt',
    ).readAsStringSync();
    expect(kotlin.contains('putExtra("jid"'), isTrue,
        reason: 'jid destinataire a sou intent foto a');
    expect(kotlin.contains('@s.whatsapp.net'), isTrue);
    expect(kotlin.contains('Intent.EXTRA_STREAM'), isTrue,
        reason: 'foto piblisite a rete');
    expect(kotlin.contains('Intent.EXTRA_TEXT'), isTrue,
        reason: 'mesaj + lyen an rete');
  });

  test('kat la anlè anba rechèch la, tab bar pwoteje', () {
    final page = File('lib/contacts_page.dart').readAsStringSync();
    final cardAt = page.indexOf('return PhoneContactsCard(');
    final sectionAt = page.indexOf('text: sectionLabel');
    expect(cardAt, greaterThan(0));
    expect(cardAt, lessThan(sectionAt),
        reason: 'kat la anvan « Mes contacts »');
    expect(page.contains('fromLTRB(20, 4, 20, 110)'), isTrue,
        reason: 'padding anba pwoteje tab bar flotant lan');
    expect(page.contains('_PhoneContactsCard'), isFalse,
        reason: 'ansyen kat anba a pa la ankò');
  });

  testWidgets('kat otorizasyon an konpak, fraz la rete, bouton klè',
      (tester) async {
    AppSettings.instance.language.value = 'fr';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: PhoneContactsCard(
              dark: false,
              permission: PhoneContactsPermission.denied,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Retrouvez vos contacts du téléphone'), findsOneWidget);
    expect(
      find.textContaining('Vos statuts restent visibles uniquement'),
      findsOneWidget,
      reason: 'fraz Kendy renmen an rete egzakteman',
    );
    expect(find.text("Autoriser l'accès aux contacts"), findsOneWidget);
    final height = tester.getSize(find.byType(PhoneContactsCard)).height;
    expect(height, lessThan(210),
        reason: 'kat la nòmal, pa gwo (ansyen an ~270)');
    expect(height, greaterThan(120));
  });

  testWidgets('kat refize a: menm konpak, Ouvrir les réglages',
      (tester) async {
    AppSettings.instance.language.value = 'fr';
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.symmetric(horizontal: 20),
            child: PhoneContactsCard(
              dark: true,
              permission: PhoneContactsPermission.permanentlyDenied,
            ),
          ),
        ),
      ),
    );
    expect(find.text('Ouvrir les réglages'), findsOneWidget);
    final height = tester.getSize(find.byType(PhoneContactsCard)).height;
    expect(height, lessThan(210));
  });
}
