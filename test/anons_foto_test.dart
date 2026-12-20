import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_page.dart';
import 'package:ken_messenger/admin_service.dart';

Announcement _ann(List<String> urls) => Announcement(
      id: 'a1',
      authorId: 'admin',
      title: 'Bonsoir tout moun',
      body: 'Apk preske konplè',
      createdAt: DateTime(2026, 12, 20, 11, 8),
      imageUrl: urls.isEmpty ? null : urls.first,
      imageUrls: urls,
    );

Widget _wrap(Widget child) => MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  group('Anons foto antye + carousel', () {
    test('modèl la: photos soti nan image_urls, ansyen an rete', () {
      final multi = Announcement.fromRow({
        'id': '1',
        'author_id': 'x',
        'title': 'T',
        'body': 'B',
        'image_url': 'https://x/1.jpg',
        'image_urls': ['https://x/1.jpg', 'https://x/2.jpg'],
        'created_at': '2026-12-20T11:08:00Z',
      });
      expect(multi.photos, ['https://x/1.jpg', 'https://x/2.jpg']);
      final old = Announcement.fromRow({
        'id': '2',
        'author_id': 'x',
        'title': 'T',
        'body': 'B',
        'image_url': 'https://x/old.jpg',
        'created_at': '2026-12-20T11:08:00Z',
      });
      expect(old.photos, ['https://x/old.jpg']);
      expect(_ann(const []).photos, isEmpty);
    });

    testWidgets('foto vètikal/kare/orizontal antye, okenn koupe 16/10',
        (tester) async {
      for (final size in const [Size(200, 800), Size(400, 400), Size(800, 200)]) {
        await tester.pumpWidget(_wrap(SizedBox(
          width: 360,
          child: AnnouncementCard(
            announcement: _ann(const ['https://x/1.jpg']),
            dark: false,
            isAdmin: false,
            debugPhotoChild: SizedBox(
              key: const ValueKey('debug-photo'),
              width: size.width,
              height: size.height,
              child: const ColoredBox(color: Colors.blue),
            ),
          ),
        )));
        await tester.pump();
        final photo = tester.getSize(find.byKey(const ValueKey('debug-photo')));
        // Foto a pa depase limit wotè a, lajè kat la antye.
        expect(photo.height, lessThanOrEqualTo(480));
        expect(find.byType(AspectRatio), findsNothing);
      }
      final page = File('lib/admin_page.dart').readAsStringSync();
      expect(page.contains('aspectRatio: 16 / 10'), isFalse);
      expect(page.contains('fit: BoxFit.contain'), isTrue);
      expect(page.contains('cacheWidth: 1080'), isTrue);
    });

    testWidgets('tit la an premye gwo, Admin+dat anba diskrè',
        (tester) async {
      await tester.pumpWidget(_wrap(SizedBox(
        width: 360,
        child: AnnouncementCard(
          announcement: _ann(const []),
          dark: false,
          isAdmin: false,
        ),
      )));
      await tester.pump();
      final titleY = tester.getTopLeft(find.text('Bonsoir tout moun')).dy;
      final bodyY = tester.getTopLeft(find.text('Apk preske konplè')).dy;
      final adminY = tester.getTopLeft(find.text('Admin')).dy;
      expect(titleY, lessThan(bodyY));
      expect(bodyY, lessThan(adminY));
      final title = tester.widget<Text>(find.text('Bonsoir tout moun'));
      expect(title.style!.fontSize, 20);
      expect(title.style!.fontWeight, FontWeight.w800);
    });

    testWidgets('carousel: defile, endikatè 1/3 -> 2/3, tape louvri plen',
        (tester) async {
      await tester.pumpWidget(_wrap(SizedBox(
        width: 360,
        child: AnnouncementPhotoCarousel(
          urls: const ['https://x/1.jpg', 'https://x/2.jpg', 'https://x/3.jpg'],
          title: 'Tit',
          body: 'Mesaj',
          dark: false,
          debugChildren: const [
            SizedBox(width: 200, height: 800, child: ColoredBox(color: Colors.red)),
            SizedBox(width: 400, height: 400, child: ColoredBox(color: Colors.green)),
            SizedBox(width: 800, height: 200, child: ColoredBox(color: Colors.blue)),
          ],
        ),
      )));
      await tester.pump();
      expect(find.text('1/3'), findsOneWidget);
      await tester.fling(
          find.byKey(const ValueKey('announcement-carousel')),
          const Offset(-300, 0),
          800);
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('announcement-carousel')));
      await tester.pumpAndSettle();
      // Visualiseur plen an: lejand tit + mesaj, kontè a rete.
      expect(find.byType(AnnouncementPhotoViewerPage), findsOneWidget);
      expect(find.text('Tit'), findsOneWidget);
      expect(find.text('Mesaj'), findsOneWidget);
      expect(find.text('2/3'), findsOneWidget);
    });

    test('piblikasyon: plizyè foto, konpresyon, apèsi antye', () {
      final page = File('lib/admin_page.dart').readAsStringSync();
      expect(page.contains('pickMultiImage'), isTrue);
      expect(page.contains('imageQuality: 85'), isTrue);
      expect(page.contains('maxWidth: 1600'), isTrue);
      expect(page.contains("t('announcementAddPhotos')"), isTrue);
      final service = File('lib/admin_service.dart').readAsStringSync();
      expect(service.contains("'image_urls': urls"), isTrue);
      expect(service.contains('for (final url in announcement.photos)'),
          isTrue);
    });
  });
}
