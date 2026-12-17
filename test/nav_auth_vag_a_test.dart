import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/auth_service.dart';
import 'package:ken_messenger/country_picker.dart';
import 'package:ken_messenger/login_page.dart';
import 'package:ken_messenger/nav.dart';
import 'package:ken_messenger/register_page.dart';
import 'package:ken_messenger/welcome_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('navigasyon pwoteje kont doub peze (VAG A)', () {
    testWidgets('doub peze Cancel dialog sou rasin lan pa bay ekran nwa',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RootPopScope(
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () => safeShowDialog<void>(
                      context: context,
                      builder: (dialogContext) => AlertDialog(
                        content: const Text('Dialog tès'),
                        actions: [
                          TextButton(
                            onPressed: () => safePop(dialogContext),
                            child: const Text('Cancel'),
                          ),
                        ],
                      ),
                    ),
                    child: const Text('Louvri'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Louvri'));
      await tester.pumpAndSettle();
      expect(find.text('Dialog tès'), findsOneWidget);
      // 2 peze rapid pandan animasyon fèmti a.
      await tester.tap(find.text('Cancel'));
      await tester.tap(find.text('Cancel'), warnIfMissed: false);
      await tester.pumpAndSettle();
      // Rasin lan toujou la: pa gen ekran nwa.
      expect(find.text('Louvri'), findsOneWidget);
      expect(find.text('Dialog tès'), findsNothing);
    });

    testWidgets('doub peze retou yon paj pa fèmen rasin lan',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: RootPopScope(
            child: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: FilledButton(
                    onPressed: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (pageContext) => Scaffold(
                          appBar: AppBar(
                            leading: IconButton(
                              onPressed: () => safePop(pageContext),
                              icon: const Icon(Icons.arrow_back),
                            ),
                          ),
                          body: const Center(child: Text('Paj 2')),
                        ),
                      ),
                    ),
                    child: const Text('Ale paj 2'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Ale paj 2'));
      await tester.pumpAndSettle();
      expect(find.text('Paj 2'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.tap(find.byIcon(Icons.arrow_back), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Ale paj 2'), findsOneWidget);
    });

    testWidgets('doub peze pa louvri 2 paj menm jan an', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => safePush(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          const Scaffold(body: Center(child: Text('Paj X'))),
                    ),
                  ),
                  child: const Text('Louvri X'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Louvri X'));
      await tester.tap(find.text('Louvri X'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Paj X'), findsOneWidget);
      // Retounen: yon sèl pop sifi pou wè rasin lan ankò.
      final context = tester.element(find.text('Paj X'));
      expect(safePop(context), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Louvri X'), findsOneWidget);
    });

    testWidgets('doub peze pa anpile 2 dialog', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: FilledButton(
                  onPressed: () => safeShowDialog<void>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      content: const Text('Dialog Y'),
                      actions: [
                        TextButton(
                          onPressed: () => safePop(dialogContext),
                          child: const Text('OK'),
                        ),
                      ],
                    ),
                  ),
                  child: const Text('Louvri Y'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Louvri Y'));
      await tester.tap(find.text('Louvri Y'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Dialog Y'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Louvri Y'), findsOneWidget);
    });

    testWidgets('RootPopScope: canPop false sou rasin lan', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: RootPopScope(child: Scaffold(body: Text('Rasin'))),
        ),
      );
      final finder = find.byWidgetPredicate((w) => w is PopScope);
      expect(finder, findsOneWidget);
      final popScope = tester.widget<PopScope<dynamic>>(finder);
      expect(popScope.canPop, isFalse);
    });

    testWidgets('Welcome: doub peze Commencer louvri yon sèl login',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: WelcomePage()));
      await tester.pump(const Duration(milliseconds: 1500));
      await tester.tap(find.text('Commencer'));
      await tester.tap(find.text('Commencer'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 1200));
      expect(find.text('Bon retour'), findsOneWidget);
      expect(find.byType(LoginPage), findsOneWidget);
    });
  });

  group('validasyon telefòn pa peyi', () {
    final haiti = kCountries.first;
    final france = kCountries.firstWhere((c) => c.iso == 'FR');
    final italy = kCountries.firstWhere((c) => c.iso == 'IT');

    test('Ayiti: 8 chif egzakteman', () {
      expect(phoneValidationError(haiti, '37123456'), isNull);
      expect(phoneValidationError(haiti, '371234'), contains('8 chiffres'));
      expect(phoneValidationError(haiti, '371234567'), contains('trop long'));
      // 0 devan an pa konte: 0123456 = 6 chif reyèl.
      expect(phoneValidationError(haiti, '0123456'), contains('8 chiffres'));
      expect(phoneValidationError(haiti, ''), isNotNull);
    });

    test('Frans: 0 devan an retire, 9 chif', () {
      expect(phoneValidationError(france, '0612345678'), isNull);
      expect(fullPhoneNumber(france, '0612345678'), '+33612345678');
    });

    test('Itali: 0 devan an rete nan nimewo entènasyonal la', () {
      expect(fullPhoneNumber(italy, '0612345678'), '+390612345678');
    });
  });

  group('mesaj erè auth yo', () {
    test('timeout ak rezo bay mesaj koneksyon an', () {
      expect(
        AuthService.friendlyError(TimeoutException('x')),
        contains('Pas de connexion'),
      );
      expect(
        AuthService.friendlyError(
          Exception('Failed host lookup: xyz.supabase.co'),
        ),
        contains('Pas de connexion'),
      );
      // Mo "password" nan yon erè rezo pa dwe bay "modpas twò kout".
      expect(
        AuthService.friendlyError(
          Exception('SocketException: password endpoint unreachable'),
        ),
        contains('Pas de connexion'),
      );
    });

    test('kòd AuthException yo bay bon mesaj la', () {
      expect(
        AuthService.friendlyError(
          const AuthException('bad', code: 'invalid_credentials'),
        ),
        contains('incorrect'),
      );
      expect(
        AuthService.friendlyError(
          const AuthException('weak', code: 'weak_password'),
        ),
        contains('trop court'),
      );
      expect(
        AuthService.friendlyError(
          const AuthException('slow', statusCode: '429'),
        ),
        contains('Trop de tentatives'),
      );
      expect(
        AuthService.friendlyError(
          const AuthException('exists', code: 'user_already_exists'),
        ),
        contains('déjà un compte'),
      );
    });
  });

  group('login / enskripsyon / modpas bliye', () {
    testWidgets('login: lyen modpas bliye louvri paj rekiperasyon an',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pump(const Duration(milliseconds: 1100));
      final link = find.text('Mot de passe oublié ?');
      expect(link, findsOneWidget);
      await tester.ensureVisible(link);
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(find.text('Mot de passe oublié'), findsOneWidget);
      expect(find.text('Continuer'), findsOneWidget);
      // Nimewo twò kout: mesaj la di sa ki manke a.
      await tester.enterText(
        find.byType(TextField).first,
        '371234',
      );
      await tester.tap(find.text('Continuer'));
      await tester.pumpAndSettle();
      expect(find.textContaining('8 chiffres'), findsOneWidget);
    });

    testWidgets('login: nimewo 6 chif Ayiti refize ak mesaj klè',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: LoginPage()));
      await tester.pump(const Duration(milliseconds: 1100));
      await tester.enterText(find.byType(TextField).first, '371234');
      await tester.enterText(find.byType(TextField).at(1), 'secret1');
      await tester.ensureVisible(find.text('Se connecter'));
      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();
      expect(find.textContaining('8 chiffres'), findsOneWidget);
    });

    testWidgets(
        'enskripsyon: konfimasyon + kesyon sekirite, modpas diferan refize',
        (tester) async {
      await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
      await tester.pump(const Duration(milliseconds: 1100));
      expect(find.text('Confirmer le mot de passe'), findsOneWidget);
      expect(find.text('Question de sécurité'), findsOneWidget);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Kendy Test');
      await tester.enterText(fields.at(1), '37123456');
      await tester.enterText(fields.at(2), 'secret1');
      await tester.enterText(fields.at(3), 'secret2');
      await tester.ensureVisible(find.text("S'inscrire"));
      await tester.tap(find.text("S'inscrire"));
      await tester.pumpAndSettle();
      expect(
        find.text('Les mots de passe ne correspondent pas.'),
        findsOneWidget,
      );
    });
  });
}
