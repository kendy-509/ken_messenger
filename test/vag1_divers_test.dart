import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/cached_image.dart';
import 'package:ken_messenger/chat_page.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/ken_motion.dart';
import 'package:ken_messenger/offline_cache.dart';
import 'package:ken_messenger/salon_service.dart';
import 'package:ken_messenger/voice_room_service.dart';

// Vag 1 ekip Divers (pwen 5,6,8,9,10,11,13b) + pwen 14
// (Effacer toute la discussion) + pwen 15 (bul gri Marcelin).
// Tès laboratwa: chèn lojik yo pwouve san Supabase.

ChatMessage msg(String id, {String kind = 'text', String body = 'salut'}) =>
    ChatMessage(
      id: id,
      conversationId: 'conv-1',
      senderId: 'other',
      kind: kind,
      body: body,
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime(2027, 1, 1),
    );

ConversationSummary summary(String otherId, {String? aura}) =>
    ConversationSummary(
      conversationId: 'conv-$otherId',
      otherId: otherId,
      otherName: otherId,
      otherPhone: '50900000000',
      otherPhotoUrl: null,
      lastMessage: null,
      unreadCount: 0,
      lastMessageAt: DateTime(2027, 1, 1),
      otherAuraId: aura,
    );

void main() {
  group('pwen 14 — Effacer toute la discussion', () {
    test('pakè 100: 2500 id = 25 pakè, okenn pèdi', () {
      final ids = [for (var i = 0; i < 2500; i++) 'id-$i'];
      final chunks = kenClearChunks(ids);
      expect(chunks.length, 25);
      expect(chunks.every((c) => c.length <= 100), isTrue);
      expect(chunks.expand((c) => c).toList(), ids);
    });

    test(
        'verifikasyon pa pakè 100 pase >1000, san gwo URL 500 UUID', () {
      // Simile sèvè a: tout 2500 liy yo la. Yon SELECT global
      // san range ta plafone a 1000 (chemen summaries la te gen
      // defo sa a); verifikasyon an fèt pakè pa pakè kounya.
      final server = {for (var i = 0; i < 2500; i++) 'id-$i'};
      final oldKeptCount = server.take(1000).length;
      expect(oldKeptCount < 1100, isTrue,
          reason: 'SELECT global san range plafone a 1000');
      // Nouvo chèk la: chak pakè verifye apa ak inFilter li.
      for (final chunk
          in kenClearChunks([for (var i = 0; i < 2500; i++) 'id-$i'])) {
        final kept = chunk.where(server.contains);
        expect(kenClearChunkVerified(chunk, kept), isTrue);
      }
      // Yon id manke = pakè a pa pase (erè klè, pa silans).
      expect(kenClearChunkVerified(['a', 'b'], ['a']), isFalse);
    });

    test('resirèksyon: mesaj efase yo pa reparèt nan fizyon an', () {
      final messages = [msg('1'), msg('2'), msg('3')];
      final visible = kenWithoutDeletedForMe(messages, {'1', '2', '3'});
      expect(visible, isEmpty);
      expect(kenWithoutDeletedForMe(messages, {'2'}).map((m) => m.id),
          ['1', '3']);
    });
  });

  group('pwen 15 — bul gri / skeleton', () {
    test('skeleton sèlman loading + kach verifye + vid + pa failed', () {
      expect(
          chatShowSkeleton(
              loading: true, cacheChecked: true, hasCachedMessages: false),
          isTrue);
      expect(
          chatShowSkeleton(
              loading: true, cacheChecked: true, hasCachedMessages: true),
          isFalse,
          reason: 'kach gen mesaj: yo parèt, pa bul gri');
      expect(
          chatShowSkeleton(
              loading: true,
              cacheChecked: true,
              hasCachedMessages: false,
              failed: true),
          isFalse,
          reason: 'apre timeout la: erè dous + Réessayer, pa shimmer');
      expect(
          chatShowSkeleton(
              loading: false, cacheChecked: true, hasCachedMessages: false),
          isFalse);
    });

    test('fizyon offline: lis vid/erè pa ranplase mesaj kach yo', () {
      final cached = [msg('1'), msg('2')];
      expect(offlineEffectiveMessages(const [], cached), cached);
      expect(offlineEffectiveMessages(null, cached), cached);
      expect(offlineEffectiveMessages([msg('2'), msg('3')], cached)!.length,
          3);
    });
  });

  group('pwen 5+11 — Aura retire + latans', () {
    test('merge: null eksplisit efase bag la, kle absan kenbe l', () {
      final list = [summary('a', aura: 'or'), summary('b', aura: 'rose')];
      final merged = kenMergeAura(list, {'a': null});
      expect(merged[0].otherAuraId, isNull,
          reason: 'Aura retire: bag la disparèt nan Discussions');
      expect(merged[1].otherAuraId, 'rose',
          reason: 'kle absan (RLS): pa efase fo');
      final changed = kenMergeAura(list, {'a': 'bleu', 'b': null});
      expect(changed[0].otherAuraId, 'bleu');
      expect(changed[1].otherAuraId, isNull);
    });

    test('RPC ak kolòn other_aura_id = zewo SELECT anplis', () {
      expect(
          kenRpcHasAuraColumn([
            {'conversation_id': 'c', 'other_aura_id': null}
          ]),
          isTrue);
      expect(
          kenRpcHasAuraColumn([
            {'conversation_id': 'c'}
          ]),
          isFalse);
      expect(kenRpcHasAuraColumn(const []), isTrue);
    });
  });

  group('pwen 6 — Forward', () {
    test('kind Moments yo pa forwardable, kind nòmal yo wi', () {
      for (final k in [
        'text',
        'contact',
        'location',
        'live_location',
        'photo',
        'video',
        'voice',
        'document'
      ]) {
        expect(kenForwardableKind(k), isTrue, reason: k);
      }
      for (final k in [
        'scratch',
        'letter',
        'promise',
        'checklist',
        'capsule',
        'theme',
        'safe_checkin',
        'screenshot',
        'missed_call'
      ]) {
        expect(kenForwardableKind(k), isFalse, reason: k);
      }
    });

    test('pending forward: ref orijinal la pèsiste nan kach la sèlman',
        () {
      final m = ChatMessage(
        id: 'new-id',
        conversationId: 'conv-2',
        senderId: 'me',
        kind: 'photo',
        body: '',
        mediaUrl: 'r2://chat/other/old.jpg',
        mediaStartMs: 0,
        durationMs: 0,
        replyToId: null,
        deliveredAt: null,
        readAt: null,
        createdAt: DateTime(2027, 1, 1),
        pending: true,
        forwarded: true,
        forwardSourceRef: 'r2://chat/other/old.jpg',
        forwardSourceId: 'old-id',
      );
      final row = m.toRow();
      expect(row['_forward_source'], 'r2://chat/other/old.jpg');
      final back = ChatMessage.fromRow(row);
      expect(back.forwardSourceRef, 'r2://chat/other/old.jpg');
      expect(back.forwardSourceId, 'old-id');
      expect(back.forwarded, isTrue);
    });
  });

  group('pwen 8 — voice-rooms dedouble', () {
    VoiceRoomMember member(String id, String role,
            {DateTime? seen, DateTime? left}) =>
        VoiceRoomMember(
          userId: id,
          role: role,
          displayName: id,
          phone: '509',
          leftAt: left,
          lastSeenAt: seen,
        );

    test('manm doublon: host genyen, konte a kòrèk', () {
      final now = DateTime.now();
      final deduped = VoiceRoomLogic.dedupeMembers([
        member('a', 'member', seen: now),
        member('a', 'host', seen: now),
        member('b', 'member', seen: now),
        member('b', 'member', seen: now),
      ]);
      expect(deduped.length, 2);
      expect(deduped.firstWhere((m) => m.userId == 'a').isHost, isTrue);
      expect(VoiceRoomLogic.activeCount(deduped, now), 2);
    });

    test('salon doublon nan kach la: yon sèl kat', () {
      final room = VoiceRoom(
        id: 'r1',
        name: 'Salon',
        createdBy: 'a',
        status: 'active',
        createdAt: DateTime(2027, 1, 1),
      );
      final summaries = VoiceRoomLogic.dedupeSummaries([
        VoiceRoomSummary(room: room, members: [member('a', 'host')]),
        VoiceRoomSummary(room: room, members: [member('a', 'host')]),
      ]);
      expect(summaries.length, 1);
      expect(summaries.single.memberCount, 1);
    });
  });

  group('pwen 13b — salon pending dedouble', () {
    SalonMessage salonMsg(String id, {bool pending = false, bool failed = false}) =>
        SalonMessage(
          id: id,
          salonId: 's1',
          senderId: 'me',
          kind: 'text',
          body: 'salut',
          createdAt: DateTime(2027, 1, 1),
          pending: pending,
          failed: failed,
        );

    test('menm UUID: sèvè + lokal = yon sèl bul, failed rete', () {
      final merged = SalonLogic.mergeMessages(
        [salonMsg('u1'), salonMsg('u2')],
        [salonMsg('u2', pending: true), salonMsg('u3', failed: true)],
      );
      expect(merged.map((m) => m.id), ['u1', 'u2', 'u3']);
    });
  });

  group('mwa contacts clamp', () {
    test('kenMonthName 0/13 pa crash, 4 lang', () {
      expect(kenMonthName(0, 'fr'), kenMonthName(1, 'fr'));
      expect(kenMonthName(13, 'ht'), kenMonthName(12, 'ht'));
      expect(kenMonthName(1, 'en'), isNotEmpty);
      expect(kenMonthName(12, 'es'), isNotEmpty);
    });
  });

  group('pwen 9+15 — kach imaj permanent', () {
    late Directory dir;
    const png =
        'iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAIAAAAlC+aJAAAAeklEQVR4nO3PUQkAIBTAwFfGZMa3hCH8OITBAtxm7fN1wwUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWNKAFDWhBA1rQgBY0oAUNaEEDWtCAFjSgBQ1oQQNa0IAWPHYBmGYxWlLxJbIAAAAASUVORK5CYII=';

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('km_vag1_divers');
      CachedImageCache.resetForTest();
      CachedImageCache.overrideDirectory = dir;
    });
    tearDown(() async {
      CachedImageCache.resetForTest();
      CachedImageCache.overrideDirectory = null;
      await dir.delete(recursive: true);
    });

    test('jenerasyon: 3 vèsyon ?v= = egzak aktyèl + estab sèlman',
        () async {
      for (final v in [1, 2, 3]) {
        await CachedImageCache.storeBytes(
            'https://x.test/avatars/u1.png?v=$v', base64Decode(png),
            permanent: true);
      }
      final stats = await CachedImageCache.stats();
      expect(stats.permanentFiles, 2,
          reason: 'ansyen jenerasyon yo efase, pa akimilasyon');
      expect(stats.files, 0);
      expect(stats.permanentBytes, greaterThan(0));
    });

    test('prune permanent: plafon an efase òfelen, pwoteje known yo',
        () async {
      await CachedImageCache.storeBytes(
          'https://x.test/avatars/keep.png?v=1', base64Decode(png),
          permanent: true);
      // Fichye òfelen (pa known) nan permanent/.
      final permanent =
          Directory('${dir.path}/ken_image_cache/permanent');
      for (var i = 0; i < 5; i++) {
        await File('${permanent.path}/orphan$i.png')
            .writeAsBytes(base64Decode(png));
      }
      await CachedImageCache.prunePermanentForTest(maxFilesLimit: 2);
      expect(
          CachedImageCache.knownFile('https://x.test/avatars/keep.png?v=1',
              permanent: true),
          isNotNull,
          reason: 'avatar aktyèl la pa janm efase pa prune la');
      final stats = await CachedImageCache.stats();
      expect(stats.permanentFiles, lessThanOrEqualTo(2));
    });

    test('pwen 15: fichye efase anba known/index = pa fantòm gri',
        () async {
      const url = 'https://x.test/avatars/u2.png?v=1';
      final stored = await CachedImageCache.storeBytes(
          url, base64Decode(png),
          permanent: true);
      expect(CachedImageCache.knownFile(url, permanent: true), isNotNull);
      // Efase fichye yo anba kach la (Libere espas/prune/os).
      await stored!.delete();
      final stable = File(
          '${dir.path}/ken_image_cache/permanent/${CachedImageCache.stableFileNameFor(url)}');
      if (await stable.exists()) await stable.delete();
      expect(CachedImageCache.knownFile(url, permanent: true), isNull,
          reason: 'knownFile pa retounen fichye fantòm ankò: '
              'fileFor ap re-telechaje olye avatar gri pou tout tan');
    });

    test('prune non-permanent: plafon bytes + endèks netwaye', () async {
      final cacheDir = Directory('${dir.path}/ken_image_cache');
      await cacheDir.create(recursive: true);
      for (var i = 0; i < 4; i++) {
        await File('${cacheDir.path}/f$i.png')
            .writeAsBytes(List.filled(1000, 1));
      }
      await CachedImageCache.pruneForTest(cacheDir,
          maxFilesLimit: 400, maxBytesLimit: 1500);
      final remaining = await cacheDir
          .list()
          .where((e) => e is File)
          .length;
      expect(remaining, lessThanOrEqualTo(1));
    });
  });

  group('pwen 13b — Gratter pèsiste', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('km_scratch');
      OfflineCache.instance.overrideDirectory = dir;
      ScratchRevealStore.instance.resetForTest();
    });
    tearDown(() async {
      OfflineCache.instance.overrideDirectory = null;
      ScratchRevealStore.instance.resetForTest();
      await dir.delete(recursive: true);
    });

    test('revele a rete apre relouvri, mare ak kont lan', () async {
      await ScratchRevealStore.instance.markRevealed('user-a', 'msg-1');
      expect(ScratchRevealStore.instance.isRevealed('user-a', 'msg-1'),
          isTrue);
      expect(ScratchRevealStore.instance.isRevealed('user-b', 'msg-1'),
          isFalse,
          reason: 'lòt kont sou menm telefòn lan: kat la kouvri ankò');
      // Simile relouvri app la: memwa vid, disk la rete.
      ScratchRevealStore.instance.resetForTest();
      await ScratchRevealStore.instance.load('user-a');
      expect(ScratchRevealStore.instance.isRevealed('user-a', 'msg-1'),
          isTrue);
    });

    testWidgets('initialRevealed: voile la pa parèt', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: ScratchReveal(
          initialRevealed: true,
          hint: 'Gratter pou wè',
          child: SizedBox(width: 200, height: 120, child: Text('SEKRE')),
        ),
      ));
      expect(find.text('SEKRE'), findsOneWidget);
      expect(find.text('Gratter pou wè'), findsNothing);
    });
  });
}
