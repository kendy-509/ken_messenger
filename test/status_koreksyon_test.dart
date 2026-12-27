import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/status_page.dart';
import 'package:ken_messenger/status_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 2 ti koreksyon Kendy 2026-12-27 (foto statut):
/// 1) ti koulè tèks yo chanje koulè tèks la nòmal touswit;
/// 2) klike moun ki gade statut ou a (Vu par) louvri chat la.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final fontsDir =
        '${Platform.environment['HOME']}/workspace/.flutter/bin/cache/artifacts/material_fonts';
    Future<void> load(String family, String file) async {
      final loader = FontLoader(family)
        ..addFont(File('$fontsDir/$file')
            .readAsBytes()
            .then((b) => ByteData.sublistView(b)));
      await loader.load();
    }

    await load('Roboto', 'Roboto-Regular.ttf');
    await load('Roboto', 'Roboto-Bold.ttf');
    await load('MaterialIcons', 'MaterialIcons-Regular.otf');
    await load('serif', 'Roboto-Bold.ttf');
    try {
      await Supabase.initialize(
        url: 'https://example.supabase.co',
        publishableKey: 'test-publishable-key',
      );
    } catch (_) {}
    AppSettings.instance.language.value = 'fr';
  });

  Future<void> pumpPhone(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(fontFamily: 'Roboto'),
      home: home,
    ));
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('tape chak ti koulè chanje tèks la egzak (fon fonse)',
      (tester) async {
    await pumpPhone(tester, const StatusTextPage(dark: false));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'juuu');
    await tester.pump();
    // Fèmen klavye a pou ti koulè yo vizib epi klikab.
    tester.testTextInput.hide();
    await tester.pump(const Duration(milliseconds: 400));

    const colors = [
      0xFF111114, // nwa
      0xFFFFFFFF, // blan
      0xFF2F7CF6, // ble
      0xFF8B7CF0, // vyolèt
      0xFFE5484D, // wouj
      0xFF0E9F6E, // vèt
    ];
    for (final color in colors) {
      await tester.tap(find.byKey(ValueKey('status-text-color-$color')));
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.style!.color, Color(color),
          reason: 'koulè $color dwe parèt egzak nan aperçu a');
      expect(field.cursorColor, Color(color));
    }
    // Foto: dènye koulè tape a (vèt) sou fon fonse a.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/status-koule-teks-vet.png'),
    );
  });

  testWidgets('Vu par: tape ranje moun nan rele ouvèti chat la',
      (tester) async {
    StatusViewer? tapped;
    final person = StatusViewer(
      userId: 'kouz-id',
      name: 'Kouz',
      photoUrl: null,
      viewedAt: DateTime.now().subtract(const Duration(hours: 2)),
    );
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: Colors.black,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 0, 8, 8),
                  child: Text('Vu par',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                StatusPersonRow(
                  person: person,
                  icon: Icons.visibility_rounded,
                  iconColor: const Color(0xFF2F7CF6),
                  onTap: () => tapped = person,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Ikòn chat la montre tape a louvri diskisyon an.
    expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('status-person-kouz-id')));
    await tester.pump();
    expect(tapped?.userId, 'kouz-id');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/status-vu-par-chat.png'),
    );
  });

  testWidgets('Vu par anpil moun: lis la defile nòmal jous anba',
      (tester) async {
    StatusViewer? tapped;
    final people = [
      for (var i = 1; i <= 30; i++)
        StatusViewer(
          userId: 'moun-$i',
          name: 'Moun $i',
          photoUrl: null,
          viewedAt: DateTime.now().subtract(Duration(minutes: i * 7)),
        ),
    ];
    await pumpPhone(
      tester,
      Scaffold(
        backgroundColor: Colors.black,
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (sheetContext) => StatusPeopleSheet(
                  title: 'Vu par',
                  emptyText: 'Personne',
                  stream: Stream.value(people),
                  icon: Icons.visibility_rounded,
                  onTapPerson: (person, _) => tapped = person,
                ),
              ),
              child: const Text('Vu par'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Vu par'));
    await tester.pumpAndSettle();
    expect(find.text('30'), findsOneWidget);
    expect(find.text('Moun 1'), findsOneWidget);
    expect(find.text('Moun 30'), findsNothing);
    // Foto lis la ak anpil moun, fèy la louvri wo.
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/status-vu-par-anpil-moun.png'),
    );
    // Defile lis la plizyè fwa jous dènye moun nan parèt.
    final list = find.byKey(const ValueKey('status-people-list'));
    for (var i = 0; i < 8 && find.text('Moun 30').evaluate().isEmpty; i++) {
      await tester.drag(list, const Offset(0, -900));
      await tester.pumpAndSettle();
    }
    expect(find.text('Moun 30'), findsOneWidget);
    // Tape dènye a: ouvèti chat la rele ak bon moun nan.
    await tester.tap(find.byKey(const ValueKey('status-person-moun-30')));
    await tester.pump();
    expect(tapped?.userId, 'moun-30');
  });
}
