import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/auth_gate.dart';
import 'package:ken_messenger/security_page.dart';
import 'package:ken_messenger/security_service.dart';

void main() {
  group('Bouk sesyon: decideGate', () {
    test('login frèch + revoke + PIN: ekran PIN, pa dekoneksyon', () {
      expect(
        decideGate(
          freshLogin: true,
          revoked: true,
          trusted: false,
          pinEnabled: true,
        ),
        GateDecision.needsPin,
      );
    });
    test('login frèch + revoke san PIN: anrejistre epi antre', () {
      expect(
        decideGate(
          freshLogin: true,
          revoked: true,
          trusted: false,
          pinEnabled: false,
        ),
        GateDecision.register,
      );
    });
    test('restore + revoke: dekonekte (yon sèl sesyon rete)', () {
      expect(
        decideGate(
          freshLogin: false,
          revoked: true,
          trusted: false,
          pinEnabled: true,
        ),
        GateDecision.revoked,
      );
      expect(
        decideGate(
          freshLogin: false,
          revoked: true,
          trusted: true,
          pinEnabled: false,
        ),
        GateDecision.revoked,
      );
    });
    test('konfyans pa revoke: antre dirèk', () {
      expect(
        decideGate(
          freshLogin: false,
          revoked: false,
          trusted: true,
          pinEnabled: true,
        ),
        GateDecision.enter,
      );
    });
    test('nouvo aparèy PIN: ekran PIN; san PIN: anrejistre', () {
      expect(
        decideGate(
          freshLogin: true,
          revoked: false,
          trusted: false,
          pinEnabled: true,
        ),
        GateDecision.needsPin,
      );
      expect(
        decideGate(
          freshLogin: true,
          revoked: false,
          trusted: false,
          pinEnabled: false,
        ),
        GateDecision.register,
      );
    });
  });

  group('Vrè modèl telefòn lan', () {
    test('non aparèy la an premye', () {
      expect(
        composeDeviceLabel(
          deviceName: 'Redmi Note 14',
          manufacturer: 'Xiaomi',
          model: '24117RN76G',
        ),
        'Redmi Note 14',
      );
    });
    test('san non: mak + modèl, san doublon', () {
      expect(
        composeDeviceLabel(manufacturer: 'samsung', model: 'SM-A155F'),
        'Samsung SM-A155F',
      );
      expect(
        composeDeviceLabel(manufacturer: 'Xiaomi', model: 'Xiaomi 14'),
        'Xiaomi 14',
      );
      expect(composeDeviceLabel(deviceName: 'Android'), 'Android');
      expect(composeDeviceLabel(), 'Android');
    });
  });

  test('dat sesyon an fòmate jj/mm/aaaa hh:mm', () {
    final out = formatSessionDate('2026-12-20T15:04:00.000Z');
    expect(out, matches(RegExp(r'^\d{2}/12/2026 \d{2}:04$')));
    expect(formatSessionDate('pa yon dat'), 'pa yon dat');
  });

  test('nouvo kle yo nan 4 lang yo', () {
    const keys = [
      'reconnect',
      'deleteAccountPin',
      'deleteAccountWrongPassword',
      'sessionHistory',
      'sessionHistorySub',
      'connectedAt',
      'disconnectedAt',
      'currentSession',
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

  testWidgets('Siprime kont PIN aktive: chan PIN obligatwa 6 chif',
      (tester) async {
    AppSettings.instance.language.value = 'fr';
    SecurityService.instance.pinEnabled = true;
    addTearDown(() => SecurityService.instance.pinEnabled = false);
    await tester.pumpWidget(
      const MaterialApp(home: DeleteAccountPage(dark: false)),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Entrez votre code PIN à 6 chiffres.'), findsOneWidget);
    final button = find.widgetWithText(FilledButton, 'Supprimer mon compte');
    await tester.enterText(find.byType(TextField).first, 'secret123');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, '12345');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNull);
    await tester.enterText(find.byType(TextField).last, '123456');
    await tester.pump();
    expect(tester.widget<FilledButton>(button).onPressed, isNotNull);
  });

  test('SQL la: limit 5/15, PIN, istorik pwòp kont sèlman', () {
    final sql = File(
      '../sql-sekirite-sesyon-efase-v1.sql',
    ).readAsStringSync();
    expect(sql, contains('delete_account_attempts'));
    expect(sql, contains("interval '15 minutes'"));
    expect(sql, contains('verify_delete_password'));
    expect(sql, contains('needs_pin'));
    expect(sql, contains('wrong_pin'));
    expect(sql, contains('account_session_history'));
    expect(sql, contains('list_my_session_history'));
    expect(sql, contains('where user_id = auth.uid()'));
    expect(sql, contains('update_device_label'));
    expect(sql, contains('connected_at'));
    expect(sql, contains('disconnected_at'));
  });
}
