import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/ken_features.dart';
import 'package:ken_messenger/vag3_service.dart';

/// SocketJoin (2026-12-31): SharedStream cache pa kle, badj
/// kach-anvan-sèvè, carousel won kontè + plen ekran slide.
void main() {
  test('KenSharedStreamCache: menm objè, yon sèl join, teardown retire kle',
      () async {
    final cache = KenSharedStreamCache();
    var creates = 0;
    Stream<int> create() {
      creates++;
      return Stream<int>.value(creates);
    }

    final a = cache.stream<int>('ambiance:c1', create);
    final b = cache.stream<int>('ambiance:c1', create);
    // Rebuild: menm objè stream lan, StreamBuilder pa re-abòne.
    expect(identical(a, b), isTrue);
    expect(creates, 0);

    final seen1 = <int>[];
    final seen2 = <int>[];
    final sub1 = a.listen(seen1.add);
    final sub2 = b.listen(seen2.add);
    await Future<void>.delayed(Duration.zero);
    // Banyè + overlay + fèy: yon sèl join anba.
    expect(creates, 1);
    expect(seen1, [1]);
    expect(seen2, [1]);
    expect(cache.contains('ambiance:c1'), isTrue);

    await sub1.cancel();
    await Future<void>.delayed(Duration.zero);
    expect(cache.contains('ambiance:c1'), isTrue);

    await sub2.cancel();
    await Future<void>.delayed(Duration.zero);
    // Dènye moun ki koute a pati: teardown retire kle a.
    expect(cache.contains('ambiance:c1'), isFalse);

    final c = cache.stream<int>('ambiance:c1', create);
    expect(identical(a, c), isFalse);
    final sub3 = c.listen((_) {});
    await Future<void>.delayed(Duration.zero);
    expect(creates, 2);
    await sub3.cancel();
  });

  test('KenFeatures: menm stream pa kle san re-join sou rebuild', () {
    final f = KenFeatures.instance;
    expect(identical(f.promiseStream('p1'), f.promiseStream('p1')), isTrue);
    expect(
        identical(
            f.checklistItemsStream('l1'), f.checklistItemsStream('l1')),
        isTrue);
    expect(identical(f.pinsStream('m1'), f.pinsStream('m1')), isTrue);
    expect(identical(f.goldenStream('c1'), f.goldenStream('c1')), isTrue);
    expect(
        identical(f.goldenRowsStream('c1'), f.goldenRowsStream('c1')), isTrue);
    expect(
        identical(f.timelineStream('c1'), f.timelineStream('c1')), isTrue);
    expect(
        identical(f.ambianceStream('c1'), f.ambianceStream('c1')), isTrue);
    expect(identical(f.anniversaryStream('c1'), f.anniversaryStream('c1')),
        isTrue);
    expect(identical(f.badgesStream('u1'), f.badgesStream('u1')), isTrue);
    // Kle diferan = stream diferan.
    expect(identical(f.ambianceStream('c1'), f.ambianceStream('c2')), isFalse);
  });

  test('safe_checkins: menm stream pa diskisyon', () {
    final s = SafeCheckinService.instance;
    expect(
        identical(s.watchConversation('c1'), s.watchConversation('c1')),
        isTrue);
    expect(
        identical(s.watchConversation('c1'), s.watchConversation('c2')),
        isFalse);
  });

  test('badj kach: liy apati {userId:[ids]}, fizyone san efase lòt yo', () {
    final raw = {
      'u1': ['premier_moment', 'lettre', 'lettre', ''],
      'u2': ['streak_7'],
    };
    expect(kenBadgesRowsFromCache(raw, 'u1'), [
      {'user_id': 'u1', 'badge_id': 'premier_moment'},
      {'user_id': 'u1', 'badge_id': 'lettre'},
    ]);
    expect(kenBadgesRowsFromCache(raw, 'u9'), isEmpty);
    expect(kenBadgesRowsFromCache(null, 'u1'), isEmpty);
    expect(kenBadgesRowsFromCache('kase', 'u1'), isEmpty);

    final merged = kenBadgesCacheMerged(raw, 'u1', [
      {'user_id': 'u1', 'badge_id': 'moment_or'},
      {'user_id': 'u1', 'badge_id': 'moment_or'},
      {'user_id': 'u1', 'badge_id': null},
    ]);
    expect(merged['u1'], ['moment_or']);
    // Badj lòt itilizatè a rete nan kach la.
    expect(merged['u2'], ['streak_7']);
  });

  testWidgets('carousel won: kontè sou kat la, plen ekran slide + kontè swiv',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: KenRoundPhotoCarousel(
            urls: [
              'r2://avatar/a/1.jpg',
              'r2://avatar/a/2.jpg',
              'r2://avatar/a/3.jpg',
            ],
            dark: false,
            name: 'Kendy',
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(PageView), findsOneWidget);
    expect(find.text('1/3'), findsOneWidget);

    await tester.drag(find.byType(PageView), const Offset(-160, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2/3'), findsOneWidget);

    // Tape: plen ekran sou menm paj la, slide kontinye, kontè swiv.
    await tester.tap(find.byType(PageView));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('2/3'), findsOneWidget);
    await tester.drag(find.byType(PageView).last, const Offset(-300, 0));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('3/3'), findsOneWidget);
  });

  testWidgets('triptych 1 foto: avatar won, pa PageView ni kontè',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Center(
          child: KenRoundPhotoCarousel(
            urls: ['r2://avatar/a/1.jpg'],
            dark: false,
            name: 'Kendy',
          ),
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(PageView), findsNothing);
    expect(find.text('1/1'), findsNothing);
    expect(find.byType(ClipOval), findsOneWidget);
  });
}
