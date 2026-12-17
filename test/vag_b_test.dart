import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/admin_service.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/shared_stream.dart';
import 'package:ken_messenger/status_service.dart';

ChatMessage msg(
  String id,
  String conv,
  String sender,
  DateTime at, {
  DateTime? readAt,
  bool pending = false,
}) {
  return ChatMessage(
    id: id,
    conversationId: conv,
    senderId: sender,
    kind: 'text',
    body: 'm$id',
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: null,
    readAt: readAt,
    createdAt: at,
    pending: pending,
  );
}

ConversationSummary summary(String conv, ChatMessage? last,
    {int unread = 0, bool pinned = false}) {
  return ConversationSummary(
    conversationId: conv,
    otherId: 'other-$conv',
    otherName: '+5090000',
    otherPhone: '+5090000',
    otherPhotoUrl: null,
    lastMessage: last,
    unreadCount: unread,
    lastMessageAt: last?.createdAt ?? DateTime(2026),
    pinned: pinned,
  );
}

void main() {
  group('applyMessageToSummaries (payload dirèk Akèy)', () {
    final t0 = DateTime(2026, 12, 17, 10);
    test('nouvo mesaj lòt moun: monte anlè + non-li +1, zewo requête', () {
      final list = [
        summary('a', msg('1', 'a', 'me', t0.add(const Duration(minutes: 5)))),
        summary('b', msg('2', 'b', 'other-b', t0), unread: 1),
      ];
      final next = applyMessageToSummaries(
        list,
        msg('3', 'b', 'other-b', t0.add(const Duration(minutes: 9))),
        'me',
      )!;
      expect(next.first.conversationId, 'b');
      expect(next.first.unreadCount, 2);
      expect(next.first.lastMessage?.id, '3');
    });

    test('diskisyon louvri: non-li pa monte', () {
      final list = [summary('b', msg('2', 'b', 'other-b', t0), unread: 0)];
      final next = applyMessageToSummaries(
        list,
        msg('3', 'b', 'other-b', t0.add(const Duration(minutes: 1))),
        'me',
        countUnread: false,
      )!;
      expect(next.first.unreadCount, 0);
    });

    test('menm mesaj la: tik read la desann non-li a', () {
      final list = [summary('b', msg('2', 'b', 'other-b', t0), unread: 1)];
      final next = applyMessageToSummaries(
        list,
        msg('2', 'b', 'other-b', t0, readAt: t0),
        'me',
      )!;
      expect(next.first.unreadCount, 0);
      expect(next.first.lastMessage?.readAt, isNotNull);
    });

    test('diskisyon enkoni: null (refresh pou non/foto a)', () {
      final list = [summary('a', msg('1', 'a', 'me', t0))];
      expect(
        applyMessageToSummaries(list, msg('9', 'z', 'other-z', t0), 'me'),
        isNull,
      );
    });

    test('mesaj pi ansyen: lis la pa bouje', () {
      final list = [
        summary('a', msg('2', 'a', 'me', t0.add(const Duration(hours: 1)))),
      ];
      final next = applyMessageToSummaries(list, msg('1', 'a', 'me', t0), 'me');
      expect(identical(next, list), isTrue);
    });

    test('epingle rete anlè malgre nouvo mesaj lòt diskisyon', () {
      final list = [
        summary('a', msg('1', 'a', 'me', t0), pinned: true),
        summary('b', msg('2', 'b', 'other-b', t0)),
      ];
      final next = applyMessageToSummaries(
        list,
        msg('3', 'b', 'other-b', t0.add(const Duration(hours: 2))),
        'me',
      )!;
      expect(next.first.conversationId, 'a');
    });
  });

  group('pajinasyon + kach limite', () {
    final t0 = DateTime(2026, 12, 17);
    test('mergeOlderMessages san doublon, klase', () {
      final existing = [
        msg('3', 'a', 'me', t0.add(const Duration(minutes: 3)))
      ];
      final older = [
        msg('1', 'a', 'me', t0),
        msg('3', 'a', 'me', t0.add(const Duration(minutes: 3))),
        msg('2', 'a', 'me', t0.add(const Duration(minutes: 2))),
      ];
      final merged = mergeOlderMessages(existing, older);
      expect(merged.map((m) => m.id).toList(), ['1', '2', '3']);
    });

    test('limitCachedMessages kenbe dènye yo + pending yo', () {
      final messages = [
        for (var i = 0; i < 200; i++)
          msg('$i', 'a', 'me', t0.add(Duration(minutes: i))),
        msg('p', 'a', 'me', t0, pending: true),
      ];
      final limited = limitCachedMessages(messages, max: 150);
      expect(limited.where((m) => !m.pending).length, 150);
      expect(limited.any((m) => m.id == 'p'), isTrue);
      expect(limited.any((m) => m.id == '0'), isFalse);
    });
  });

  group('SharedStream', () {
    test('yon sèl sous, replay dènye valè a, teardown dènye a', () async {
      var creates = 0;
      var teardowns = 0;
      final source = StreamController<int>.broadcast();
      final shared = SharedStream<int>(
        () {
          creates++;
          return source.stream;
        },
        onTeardown: () => teardowns++,
      );
      final first = <int>[];
      final sub1 = shared.stream.listen(first.add);
      source.add(1);
      await Future<void>.delayed(Duration.zero);
      final second = <int>[];
      final sub2 = shared.stream.listen(second.add);
      await Future<void>.delayed(Duration.zero);
      expect(creates, 1);
      expect(first, [1]);
      expect(second, [1]); // replay touswit, san flash
      source.add(2);
      await Future<void>.delayed(Duration.zero);
      expect(second, [1, 2]);
      await sub1.cancel();
      expect(teardowns, 0);
      await sub2.cancel();
      await Future<void>.delayed(Duration.zero);
      expect(teardowns, 1);
      await source.close();
    });
  });

  group('kach imaj disk', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ken_img_test');
      CachedImageCache.overrideDirectory = dir;
      CachedImageCache.resetForTest();
    });
    tearDown(() async {
      CachedImageCache.overrideDirectory = null;
      CachedImageCache.resetForTest();
      await dir.delete(recursive: true);
    });

    test('fileNameFor stab epi diferan pa URL', () {
      expect(
        CachedImageCache.fileNameFor('https://x.test/a.jpg?v=1'),
        CachedImageCache.fileNameFor('https://x.test/a.jpg?v=1'),
      );
      expect(
        CachedImageCache.fileNameFor('https://x.test/a.jpg?v=1'),
        isNot(CachedImageCache.fileNameFor('https://x.test/a.jpg?v=2')),
      );
    });

    test('telechaje yon sèl fwa, apre depi disk la', () async {
      // Vrè HttpClient (flutter_test mock la ta bay 400).
      await HttpOverrides.runZoned(
        () async {
          var requests = 0;
          final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
          final sub = server.listen((request) async {
            requests++;
            request.response.add([1, 2, 3, 4]);
            await request.response.close();
          });
          final url = 'http://127.0.0.1:${server.port}/photo.jpg';
          final first = await CachedImageCache.fileFor(url);
          expect(first, isNotNull);
          expect(await first!.readAsBytes(), [1, 2, 3, 4]);
          // Nouvo sesyon app la: memwa a vid, disk la reponn.
          CachedImageCache.resetForTest();
          final second = await CachedImageCache.fileFor(url);
          expect(second?.path, first.path);
          expect(requests, 1);
          await sub.cancel();
          await server.close(force: true);
        },
        createHttpClient: (context) =>
            _RealHttpOverrides().createHttpClient(context),
      );
    });

  });

  test('StatusItem + Announcement toRow/fromRow ale-retou (kach)', () {
    final item = StatusItem(
      id: 's1',
      ownerId: 'u1',
      ownerName: 'Kendy',
      ownerPhone: '+5090000',
      ownerPhotoUrl: null,
      kind: 'photo',
      textContent: 'salut',
      textColor: 0xFF111114,
      bgIndex: 2,
      mediaUrl: 'https://x.test/p.jpg',
      mediaStartMs: 0,
      durationMs: 5000,
      createdAt: DateTime(2026, 12, 17, 10),
      expiresAt: DateTime(2026, 12, 18, 10),
    );
    final restored = StatusItem.fromRow(item.toRow());
    expect(restored.id, 's1');
    expect(restored.mediaUrl, item.mediaUrl);
    expect(restored.expiresAt, item.expiresAt);

    final ann = Announcement(
      id: 'a1',
      authorId: 'admin',
      title: 'Tit',
      body: 'Kò',
      createdAt: DateTime(2026, 12, 17),
    );
    expect(Announcement.fromRow(ann.toRow()).title, 'Tit');
  });

  test('limit gwosè videyo/foto yo defini', () {
    expect(ChatService.maxVideoBytes, 25 * 1024 * 1024);
    expect(ChatService.maxPhotoBytes, 10 * 1024 * 1024);
  });
}

class _RealHttpOverrides extends HttpOverrides {}
