import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/game_service.dart';
import 'package:ken_messenger/shell_page.dart';

void main() {
  setUpAll(() async {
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
  });

  testWidgets('envitasyon jwèt vizib nan akèy: Entrer/Refuser',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 700);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    const session = GameSession(
      id: 's1',
      conversationId: 'c1',
      game: 'katapilt',
      status: 'invited',
      inviterId: 'b',
      inviteeId: 'a',
      xPlayerId: 'b',
      oPlayerId: 'a',
      turnId: null,
      board: '.........',
      winnerId: null,
      winningLine: null,
      rematchRequestedBy: null,
      round: 1,
      scoreX: 0,
      scoreO: 0,
      draws: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'Roboto'),
        home: Scaffold(
          backgroundColor: Color(0xFFEAF2FF),
          body: const Padding(
            padding: EdgeInsets.all(22),
            child: GameInviteCard(session: session, dark: false),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Katapilt Kay'), findsOneWidget);
    expect(find.text('Entrer'), findsOneWidget);
    expect(find.text('Refuser'), findsOneWidget);
    await expectLater(
      find.byType(GameInviteCard),
      matchesGoldenFile('goldens/envitasyon-jwet-ake.png'),
    );
  });
}
