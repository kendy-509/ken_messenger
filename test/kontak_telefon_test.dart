import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/phone_contacts_service.dart';

void main() {
  test('dedupe: normalize +509, doublon retire, pwòp nimewo retire', () {
    final entries = dedupePhoneContacts(
      [
        {'name': 'Manman', 'number': '3534 0708'},
        {'name': '', 'number': '+50935340708'},
        {'name': 'Manman', 'number': '50935340708'},
        {'name': 'Mwen', 'number': '+50911111111'},
        {'name': 'Kout', 'number': '123'},
        {'name': 'Bernard', 'number': '+1 305 555 0100'},
        {'name': '', 'number': '22223333'},
        {'name': 'Kouz', 'number': '2222-3333'},
      ],
      myPhone: '+50911111111',
    );
    expect(entries.length, 3);
    final manman = entries.firstWhere((e) => e.phone == '+50935340708');
    expect(manman.name, 'Manman');
    expect(
      entries.any((e) => e.phone == '+50911111111'),
      isFalse,
      reason: 'pwòp nimewo mèt kont lan pa parèt',
    );
    final kouz = entries.firstWhere((e) => e.phone == '+50922223333');
    expect(kouz.name, 'Kouz', reason: 'non ki pa vid la ranplase nimewo a');
    expect(entries.any((e) => e.phone == '+13055550100'), isTrue);
  });

  test('split: sou Ken anwo, envite anba, anrejistre pa double', () {
    final entries = [
      const PhoneContactEntry(
        name: 'Manman',
        phone: '+50935340708',
        profileId: 'p1',
        onKen: true,
      ),
      const PhoneContactEntry(
        name: 'Bernard',
        phone: '+50922223333',
        profileId: 'p2',
        onKen: true,
      ),
      const PhoneContactEntry(name: 'Kouz', phone: '+50944445555'),
    ];
    final sections = splitPhoneContacts(entries, {'35340708'});
    expect(sections.onKen.map((e) => e.name), ['Bernard']);
    expect(sections.invite.map((e) => e.name), ['Kouz']);
  });

  test('filter: rechèch non ak nimewo', () {
    final entries = [
      const PhoneContactEntry(name: 'Manman', phone: '+50935340708'),
      const PhoneContactEntry(name: 'Bernard', phone: '+50922223333'),
    ];
    expect(filterPhoneContacts(entries, 'man').length, 1);
    expect(filterPhoneContacts(entries, '2222').single.name, 'Bernard');
    expect(filterPhoneContacts(entries, '').length, 2);
    expect(filterPhoneContacts(entries, 'zzz'), isEmpty);
  });

  test('kach JSON: ale-retou san pèdi match la', () {
    const entry = PhoneContactEntry(
      name: 'Manman',
      phone: '+50935340708',
      profileId: 'p1',
      photoUrl: 'https://example.com/a.jpg',
      onKen: true,
    );
    final restored = PhoneContactEntry.fromJson(entry.toJson());
    expect(restored.name, entry.name);
    expect(restored.phone, entry.phone);
    expect(restored.profileId, entry.profileId);
    expect(restored.photoUrl, entry.photoUrl);
    expect(restored.onKen, isTrue);
  });

  test('manifest la gen READ_CONTACTS ak INTERNET', () {
    final manifest =
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android.permission.READ_CONTACTS'));
    expect(manifest, contains('android.permission.INTERNET'));
  });

  test('tèks kontak telefòn yo la nan 4 lang yo', () {
    final settings = AppSettings.instance;
    final previous = settings.language.value;
    addTearDown(() => settings.language.value = previous);
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      settings.language.value = lang;
      for (final key in [
        'onKenMessenger',
        'inviteOnKenMessenger',
        'inviteAction',
        'phoneContactsTitle',
        'phoneContactsText',
        'allowContacts',
        'contactsDeniedText',
        'openPhoneSettings',
        'refreshContacts',
      ]) {
        expect(settings.t(key), isNot(key), reason: '$lang/$key');
        expect(settings.t(key).trim(), isNotEmpty, reason: '$lang/$key');
      }
    }
  });

  testWidgets(
      'paj Kontak: eksplikasyon anvan pèmisyon, lis anrejistre a rete',
      (tester) async {
    final service = PhoneContactsService.instance;
    final previous = service.state.value;
    addTearDown(() => service.state.value = previous);
    service.state.value = const PhoneContactsState(
      permission: PhoneContactsPermission.denied,
      loaded: true,
    );
    await tester.pumpWidget(
      const MaterialApp(home: NewChatPage(dark: false)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Lis anrejistre a toujou la (refize pa kase app la).
    expect(find.text('Mes contacts'), findsOneWidget);
    // Kat eksplikasyon an parèt anvan nenpòt demann pèmisyon.
    await tester.scrollUntilVisible(
      find.text('Retrouvez vos contacts du téléphone'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Retrouvez vos contacts du téléphone'),
      findsOneWidget,
    );
    expect(find.text('Autoriser l\'accès aux contacts'), findsOneWidget);
  });

  testWidgets('seksyon telefòn yo: sou Ken anwo, envite anba',
      (tester) async {
    final service = PhoneContactsService.instance;
    final previous = service.state.value;
    addTearDown(() => service.state.value = previous);
    service.state.value = const PhoneContactsState(
      permission: PhoneContactsPermission.granted,
      loaded: true,
      entries: [
        PhoneContactEntry(
          name: 'Bernard',
          phone: '+50922223333',
          profileId: 'p2',
          onKen: true,
        ),
        PhoneContactEntry(name: 'Kouz', phone: '+50944445555'),
      ],
    );
    await tester.pumpWidget(
      const MaterialApp(home: NewChatPage(dark: false)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Sur Ken Messenger (1)'), findsOneWidget);
    expect(find.text('Bernard'), findsOneWidget);
    expect(find.text('Inviter sur Ken Messenger (1)'), findsOneWidget);
    expect(find.text('Kouz'), findsOneWidget);
    expect(find.text('Inviter'), findsOneWidget);
  });
}
