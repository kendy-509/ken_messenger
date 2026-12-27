import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/capsule_service.dart';
import 'package:ken_messenger/capsule_widgets.dart';

void main() {
  group('canOpenAt — kapsil pa louvri anvan unlock_at', () {
    final unlock = DateTime.utc(2026, 12, 25, 0, 0);

    test('anvan lè a: fèmen', () {
      expect(
        canOpenAt(
          serverNow: unlock.subtract(const Duration(seconds: 1)),
          unlockAt: unlock,
        ),
        isFalse,
      );
    });

    test('egzakteman nan lè a: louvri', () {
      expect(canOpenAt(serverNow: unlock, unlockAt: unlock), isTrue);
    });

    test('apre lè a: louvri', () {
      expect(
        canOpenAt(
          serverNow: unlock.add(const Duration(days: 2)),
          unlockAt: unlock,
        ),
        isTrue,
      );
    });
  });

  group('isScheduledHiddenFor — planifye envizib pou B', () {
    final unlock = DateTime.utc(2026, 12, 25, 8, 0);
    final before = unlock.subtract(const Duration(hours: 1));
    final after = unlock.add(const Duration(hours: 1));

    test('B anvan lè a: envizib', () {
      expect(
        isScheduledHiddenFor(
          mode: CapsuleMode.scheduled,
          unlockAt: unlock,
          serverNow: before,
          isSender: false,
        ),
        isTrue,
      );
    });

    test('sender a wè pwòp planifye l la', () {
      expect(
        isScheduledHiddenFor(
          mode: CapsuleMode.scheduled,
          unlockAt: unlock,
          serverNow: before,
          isSender: true,
        ),
        isFalse,
      );
    });

    test('B apre lè a: vizib', () {
      expect(
        isScheduledHiddenFor(
          mode: CapsuleMode.scheduled,
          unlockAt: unlock,
          serverNow: after,
          isSender: false,
        ),
        isFalse,
      );
    });

    test('mòd capsule toujou vizib ( kat kadnase a )', () {
      expect(
        isScheduledHiddenFor(
          mode: CapsuleMode.capsule,
          unlockAt: unlock,
          serverNow: before,
          isSender: false,
        ),
        isFalse,
      );
    });
  });

  group('countdown', () {
    test('remaining pa janm negatif', () {
      final now = DateTime(2026, 12, 22, 12);
      expect(
        capsuleRemainingAt(
          now: now,
          unlockAt: now.subtract(const Duration(hours: 3)),
        ),
        Duration.zero,
      );
      expect(
        capsuleRemainingAt(
          now: now,
          unlockAt: now.add(const Duration(minutes: 90)),
        ),
        const Duration(minutes: 90),
      );
    });

    test('fòma yo', () {
      expect(formatCapsuleCountdown(Duration.zero), '00:00');
      expect(
        formatCapsuleCountdown(const Duration(minutes: 4, seconds: 5)),
        '04:05',
      );
      expect(
        formatCapsuleCountdown(
          const Duration(hours: 3, minutes: 4, seconds: 5),
        ),
        '03:04:05',
      );
      expect(
        formatCapsuleCountdown(
          const Duration(days: 2, hours: 3, minutes: 4, seconds: 5),
        ),
        '2j 03:04:05',
      );
    });
  });

  group('chip lè yo', () {
    final now = DateTime(2026, 12, 22, 16, 39);

    test('+1h', () {
      expect(
        capsuleChipTime(CapsuleTimeChip.in1Hour, now),
        DateTime(2026, 12, 22, 17, 39),
      );
    });

    test('Ce soir 00h00 = minwi k ap vini an', () {
      expect(
        capsuleChipTime(CapsuleTimeChip.tonightMidnight, now),
        DateTime(2026, 12, 23, 0, 0),
      );
    });

    test('minwi egzak: chip la bay pwochen minwi a ( toujou fiti )', () {
      final midnight = DateTime(2026, 12, 22, 0, 0);
      final result = capsuleChipTime(CapsuleTimeChip.tonightMidnight, midnight);
      expect(result, DateTime(2026, 12, 23, 0, 0));
      expect(result.isAfter(midnight), isTrue);
    });

    test('Demain matin = demen 08:00', () {
      expect(
        capsuleChipTime(CapsuleTimeChip.tomorrowMorning, now),
        DateTime(2026, 12, 23, 8, 0),
      );
    });

    test('+24h', () {
      expect(
        capsuleChipTime(CapsuleTimeChip.in24Hours, now),
        DateTime(2026, 12, 23, 16, 39),
      );
    });

    test('tout chip yo nan fiti a, nenpòt lè jounen an', () {
      for (final hour in [0, 7, 12, 23]) {
        final at = DateTime(2026, 12, 22, hour, 59);
        for (final chip in CapsuleTimeChip.values) {
          expect(capsuleChipTime(chip, at).isAfter(at), isTrue,
              reason: '$chip at $at');
        }
      }
    });
  });

  group('payload body a', () {
    test('encode/decode, okenn sekrè nan body a', () {
      final payload = CapsulePayload(
        mode: CapsuleMode.scheduled,
        unlockAt: DateTime.utc(2026, 12, 25, 8),
      );
      final body = payload.encode();
      expect(body.contains('secret'), isFalse);
      final decoded = CapsulePayload.decode(body);
      expect(decoded, isNotNull);
      expect(decoded!.mode, CapsuleMode.scheduled);
      expect(decoded.unlockAt.toUtc(), DateTime.utc(2026, 12, 25, 8));
    });

    test('body envalid = null', () {
      expect(CapsulePayload.decode('bonjou'), isNull);
      expect(CapsulePayload.decode('{"v":2}'), isNull);
      expect(
        CapsulePayload.decode('{"v":1,"mode":"x","unlockAt":"2026-01-01"}'),
        isNull,
      );
    });
  });

  group('parseCapsuleSecret — repons RPC a', () {
    test('map sekrè a', () {
      final secret = parseCapsuleSecret({
        'secret_kind': 'text',
        'secret_body': 'Bòn fèt!',
        'secret_media_url': null,
      });
      expect(secret!.kind, CapsuleSecretKind.text);
      expect(secret.body, 'Bòn fèt!');
    });

    test('lis ak yon sèl liy ( returns table )', () {
      final secret = parseCapsuleSecret([
        {
          'secret_kind': 'photo',
          'secret_body': 'lejand',
          'secret_media_url': 'r2://chat/x/capsule-y.jpg',
        },
      ]);
      expect(secret!.kind, CapsuleSecretKind.photo);
      expect(secret.mediaUrl, 'r2://chat/x/capsule-y.jpg');
    });

    test('null / vid = kadnase', () {
      expect(parseCapsuleSecret(null), isNull);
      expect(parseCapsuleSecret(const []), isNull);
      expect(
        parseCapsuleSecret({
          'secret_kind': 'text',
          'secret_body': null,
          'secret_media_url': null,
        }),
        isNull,
      );
    });
  });

  group('CapsuleCard', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Scaffold(body: Center(child: child)),
        );

    testWidgets('anvan lè a: dekont la parèt, klik = rete kadnase',
        (tester) async {
      final now = DateTime(2026, 12, 22, 12, 0, 0);
      final body = CapsulePayload(
        mode: CapsuleMode.capsule,
        unlockAt: now.add(const Duration(hours: 2, minutes: 3, seconds: 4)),
      ).encode();
      await tester.pumpWidget(
        wrap(
          CapsuleCard(
            messageId: 'm1',
            body: body,
            isMine: false,
            clock: () => now,
            opener: (_) async => throw const CapsuleLockedException(),
          ),
        ),
      );
      expect(find.textContaining('02:03:04'), findsOneWidget);
      await tester.tap(find.byType(CapsuleCard));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Kle tradiksyon yo poko nan app_settings: t() retounen kle a.
      expect(find.text("Pas encore… la capsule reste verrouillée."),
          findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('lè a rive: klik louvri plen ekran, prive nan lis la', (tester) async {
      final now = DateTime(2026, 12, 25, 12, 0, 0);
      final body = CapsulePayload(
        mode: CapsuleMode.capsule,
        unlockAt: now.subtract(const Duration(minutes: 1)),
      ).encode();
      await tester.pumpWidget(
        wrap(
          CapsuleCard(
            messageId: 'm2',
            body: body,
            isMine: false,
            clock: () => now,
            opener: (_) async => const CapsuleSecret(
              kind: CapsuleSecretKind.text,
              body: 'Sipriz!',
            ),
          ),
        ),
      );
      expect(find.text('Touchez pour ouvrir'), findsOneWidget);
      await tester.tap(find.byType(CapsuleCard));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Kontni a nan plen ekran an sèlman.
      expect(find.text('Sipriz!'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      // Apre soti, kontni a re-retounen kache nan lis la.
      expect(find.text('Sipriz!'), findsNothing);
      expect(find.text('Touchez pour ouvrir'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('scheduled apre lè a: louvri otomatikman', (tester) async {
      final now = DateTime(2026, 12, 25, 12, 0, 0);
      final body = CapsulePayload(
        mode: CapsuleMode.scheduled,
        unlockAt: now.subtract(const Duration(minutes: 1)),
      ).encode();
      await tester.pumpWidget(
        wrap(
          CapsuleCard(
            messageId: 'm3',
            body: body,
            isMine: false,
            clock: () => now,
            opener: (_) async => const CapsuleSecret(
              kind: CapsuleSecretKind.text,
              body: 'Bonjou demen!',
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Bonjou demen!'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('ScheduledBanner', () {
    testWidgets('lis la parèt epi anile a rele onCancel', (tester) async {
      var loads = 0;
      String? cancelledId;
      final item = CapsuleMeta(
        id: 'c1',
        messageId: 'm9',
        conversationId: 'conv1',
        senderId: 'me',
        mode: CapsuleMode.scheduled,
        unlockAt: DateTime.now().add(const Duration(hours: 5)),
        isOpened: false,
        createdAt: DateTime.now(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduledBanner(
              conversationId: 'conv1',
              loader: () async => loads++ == 0 ? [item] : const [],
              onCancel: (id) async => cancelledId = id,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("Messages programmés"), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      // Tit dialog la + bouton konfimasyon an gen menm kle a.
      await tester.tap(find.text("Annuler l'envoi").last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(cancelledId, 'm9');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('pa gen planifye = banner a kache', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ScheduledBanner(
              conversationId: 'conv1',
              loader: () async => const [],
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text("Messages programmés"), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  test('mediaUrls: lis JSON plizyè foto + ansyen sèl referans', () {
    const multi = CapsuleSecret(
        kind: CapsuleSecretKind.photo,
        mediaUrl: '["r2://chat/a.jpg","r2://chat/b.jpg"]');
    expect(multi.mediaUrls, ['r2://chat/a.jpg', 'r2://chat/b.jpg']);
    const single = CapsuleSecret(
        kind: CapsuleSecretKind.photo, mediaUrl: 'r2://chat/a.jpg');
    expect(single.mediaUrls, ['r2://chat/a.jpg']);
    // Foto + videyo melanje: prefiks v: = videyo.
    const mixed = CapsuleSecret(
        kind: CapsuleSecretKind.photo,
        mediaUrl: '["r2://chat/a.jpg","v:r2://chat/b.mp4"]');
    expect(mixed.mediaItems.length, 2);
    expect(mixed.mediaItems[0].isVideo, isFalse);
    expect(mixed.mediaItems[1].isVideo, isTrue);
    expect(mixed.mediaItems[1].url, 'r2://chat/b.mp4');
  });

  testWidgets('foto kapsil foto+videyo', (tester) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showCapsuleSheet(context,
                  conversationId: 'conv1', onSend: (_) async {}),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/kapsil-foto-videyo.png'));
  });

  group('showCapsuleSheet', () {
    testWidgets('tèks vid = erè; dat/lè/minit chwazi = draft la ale',
        (tester) async {
      CapsuleDraft? sent;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showCapsuleSheet(
                  context,
                  conversationId: 'conv1',
                  onSend: (draft) async => sent = draft,
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Capsule temporelle'), findsOneWidget);

      await tester.ensureVisible(find.text("Envoyer la capsule"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Envoyer la capsule"));
      await tester.pump();
      expect(find.text("Écrivez d'abord votre message."), findsOneWidget);
      expect(sent, isNull);

      await tester.enterText(find.byType(TextField).first, 'Pou demen');
      // Okenn chip rapid ankò, yon sèl bouton dat & lè.
      expect(find.text('Dans 1 h'), findsNothing);
      expect(find.text('Autres horaires'), findsNothing);
      expect(find.text("Dans 24 h"), findsNothing);
      // Chwa minit/èdtan egzak la vizib (Kendy 2026-12-26).
      expect(find.text('minutes'), findsOneWidget);
      expect(find.text('heures'), findsOneWidget);
      expect(find.text('Photos'), findsOneWidget);
      expect(find.text('Vidéo 15 s max'), findsOneWidget);
      expect(find.text('Max : 30 jours'), findsOneWidget);
      await tester.scrollUntilVisible(find.byIcon(Icons.add_rounded), 120,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(find.byIcon(Icons.add_rounded));
      await tester.pump();
      expect(find.text('6'), findsWidgets);
      expect(sent, isNull);
      final before = DateTime.now();
      expect(find.textContaining("Le message s'ouvrira"), findsOneWidget);
      await tester.ensureVisible(find.text("Envoyer la capsule"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Envoyer la capsule"));
      await tester.pumpAndSettle();
      expect(sent, isNotNull);
      expect(sent!.text, 'Pou demen');
      expect(sent!.mode, CapsuleMode.capsule);
      final expected = before.add(const Duration(minutes: 6));
      expect(
        sent!.unlockAt.difference(expected).inMinutes.abs(),
        lessThan(2),
      );
    });
  });
}
