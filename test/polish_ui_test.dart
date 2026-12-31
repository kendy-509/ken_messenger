import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/call_tone_player.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/chat_theme_service.dart';
import 'package:ken_messenger/contacts_page.dart';
import 'package:ken_messenger/ui_polish.dart';

ConversationSummary _summary(String id, DateTime at, {bool pinned = false}) {
  return ConversationSummary(
    conversationId: id,
    otherId: 'other-$id',
    otherName: id,
    otherPhone: '+50900000000',
    otherPhotoUrl: null,
    lastMessage: null,
    unreadCount: 0,
    lastMessageAt: at,
    pinned: pinned,
  );
}

void main() {
  test('kenSystemUiStyle: klè = ikon nwa, fonse = ikon blan', () {
    final light = kenSystemUiStyle(dark: false);
    expect(light.statusBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarIconBrightness, Brightness.dark);
    expect(light.systemNavigationBarColor, Colors.white);

    final dark = kenSystemUiStyle(
      dark: true,
      background: const Color(0xFF0B0B0D),
    );
    expect(dark.statusBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarIconBrightness, Brightness.light);
    expect(dark.systemNavigationBarColor, const Color(0xFF0B0B0D));
  });

  test('sortSummaries: epingle anlè, apre lastMessageAt DESC', () {
    final list = [
      _summary('9h10', DateTime(2026, 12, 31, 9, 10)),
      _summary('9h14', DateTime(2026, 12, 31, 9, 14)),
      _summary('pin', DateTime(2026, 12, 31, 8, 0), pinned: true),
    ];
    sortSummaries(list);
    expect(list.map((s) => s.conversationId), ['pin', '9h14', '9h10']);
  });

  test('streak singulier 0/1 jour, pluriel apre', () {
    final t = AppSettings.instance.t;
    expect(t('streakDayOne').replaceAll('{count}', '0'), '0 jour de suite');
    expect(t('streakDayOne').replaceAll('{count}', '1'), '1 jour de suite');
    expect(t('streakDays').replaceAll('{count}', '3'), '3 jours de suite');
  });

  test('DTMF: WAV 120ms, frekans estanda, chak touche diferan', () {
    final one = CallToneSynthesizer.buildDtmfWav('1');
    final zero = CallToneSynthesizer.buildDtmfWav('0');
    // 44 header + 22050 * 0.12 * 2 bytes PCM16.
    expect(one.length, 44 + 5292);
    expect(one.sublist(0, 4), 'RIFF'.codeUnits);
    expect(one, isNot(equals(zero)));
    expect(CallToneSynthesizer.dtmfFrequencies['5'], (770.0, 1336.0));
    expect(CallToneSynthesizer.dtmfFrequencies.length, 12);
  });

  testWidgets('PersonTile Discussions: lè anlè, aperçu + badj anba',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PersonTile(
            dark: false,
            discussionRow: true,
            name: 'Kouz',
            phone: '+50932492013',
            subtitle: "Vous : Capture d'écran du jeu",
            trailingTime: '9h14',
            badgeCount: 2,
          ),
        ),
      ),
    );
    expect(find.text('Kouz'), findsOneWidget);
    expect(find.text('9h14'), findsOneWidget);
    expect(find.text("Vous : Capture d'écran du jeu"), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    // Lè a sou menm liy ak non an (anlè aperçu a).
    final nameY = tester.getTopLeft(find.text('Kouz')).dy;
    final timeY = tester.getTopLeft(find.text('9h14')).dy;
    final subY =
        tester.getTopLeft(find.text("Vous : Capture d'écran du jeu")).dy;
    expect((nameY - timeY).abs(), lessThan(6));
    expect(subY, greaterThan(nameY));
  });

  testWidgets('Coches Discussions: ✓✓ ble li, ✓ gri voye',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              PersonTile(
                dark: false,
                discussionRow: true,
                name: 'Kouz',
                phone: '+50932492013',
                subtitle: 'Vous : Baz',
                trailingTime: '9h14',
                tickState: TickState.read,
              ),
              PersonTile(
                dark: false,
                discussionRow: true,
                name: 'Marcelin',
                phone: '+50900000001',
                subtitle: 'Vous : Sou site lan',
                trailingTime: '9h10',
                tickState: TickState.sent,
              ),
            ],
          ),
        ),
      ),
    );
    final checks = find.byIcon(Icons.check_rounded);
    // ✓✓ li (2) + ✓ voye (1), tout 14px.
    expect(checks, findsNWidgets(3));
    for (final e in checks.evaluate()) {
      expect((e.widget as Icon).size, 14);
    }
    final colors =
        checks.evaluate().map((e) => (e.widget as Icon).color).toList();
    expect(colors.where((c) => c == const Color(0xFF2F7CF6)).length, 2);
  });

  testWidgets('Fèy Thème ti ekran: anndan ekran, Soleil vizib',
      (tester) async {
    tester.view.physicalSize = const Size(720, 1280);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: Container(
            height: 72,
            color: Colors.white,
            child: const Center(child: Text('+ Démarrer')),
          ),
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () =>
                    showThemePicker(context, 'conv-1', 'noir'),
                child: const Text('louvri'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('louvri'));
    await tester.pumpAndSettle();
    expect(find.text('Soleil'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final sheet = tester.getRect(find.text('Thème de la discussion'));
    expect(sheet.top, greaterThanOrEqualTo(0));
    final soleil = tester.getRect(find.text('Soleil'));
    expect(soleil.bottom, lessThanOrEqualTo(640));
  });

  testWidgets('KenPulseRings inaktif = pitit la sèlman', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: KenPulseRings(active: false, child: Text('avatar')),
        ),
      ),
    );
    expect(find.text('avatar'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(KenPulseRings),
        matching: find.byType(AnimatedBuilder),
      ),
      findsNothing,
    );
  });
}
