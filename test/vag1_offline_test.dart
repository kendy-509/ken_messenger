import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/ken_features.dart';
import 'package:ken_messenger/offline_actions.dart';
import 'package:ken_messenger/offline_cache.dart';

/// Vag 1 ekip Offline (Pwen 3+4): file aksyon pèsistan
/// `ken_actions` (shard `_ken`), coalescing, backoff/retry,
/// failed ki rete, kach Travay C + overlay aksyon an atant yo.
void main() {
  late Directory dir;
  var ownerSeq = 0;
  String newOwner() => 'vag1-owner-${ownerSeq++}';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vag1_offline_test');
    OfflineCache.instance.overrideDirectory = dir;
  });
  tearDown(() async {
    OfflineCache.instance.overrideDirectory = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  OfflineActions newEngine() => OfflineActions.forTest(OfflineCache.instance);

  Map<String, dynamic> action(
          String type, String key, Map<String, dynamic> payload) =>
      {
        'id': newOfflineUuid(),
        'type': type,
        'key': key,
        'payload': payload,
        'created_at': '2027-01-01T05:00:00Z',
        'state': 'queued',
        'attempts': 0,
      };

  group('coalescing pi', () {
    test('accept -> kept: yon sèl aksyon, accepted_at konsève', () {
      var list = coalesceOfflineActions(
          [],
          action('promise_status', 'promise:p1',
              {'status': 'accepted', 'accepted_at': 'T0'}));
      list = coalesceOfflineActions(
          list, action('promise_status', 'promise:p1', {'status': 'kept'}));
      expect(list, hasLength(1));
      expect(list.single['payload']['status'], 'kept');
      expect(list.single['payload']['accepted_at'], 'T0');
    });

    test('pin add + delete menm pin offline: toude anile', () {
      var list =
          coalesceOfflineActions([], action('pin_add', 'pin:x', {'id': 'x'}));
      list = coalesceOfflineActions(
          list, action('pin_delete', 'pin:x', {'pin_id': 'x'}));
      expect(list, isEmpty);
    });

    test('profile: chan yo fizyone an yon sèl update', () {
      var list = coalesceOfflineActions(
          [],
          action('profile', 'profile:u1', {
            'values': {'bio': 'Bonjou'}
          }));
      list = coalesceOfflineActions(
          list,
          action('profile', 'profile:u1', {
            'values': {'aura_id': 'or'}
          }));
      expect(list, hasLength(1));
      expect(
          list.single['payload']['values'], {'bio': 'Bonjou', 'aura_id': 'or'});
    });

    test('golden/vibe/ambiance: dènye eta absoli a genyen', () {
      var list = coalesceOfflineActions(
          [], action('golden', 'golden:m1', {'on': true}));
      list = coalesceOfflineActions(
          list, action('golden', 'golden:m1', {'on': false}));
      expect(list, hasLength(1));
      expect(list.single['payload']['on'], isFalse);
    });

    test('kle vid: pa coalesce, FIFO konsève', () {
      var list = coalesceOfflineActions([], action('timeline_add', '', {}));
      list = coalesceOfflineActions(list, action('timeline_add', '', {}));
      expect(list, hasLength(2));
    });
  });

  group('file pèsistan + flush', () {
    test('enqueue pèsiste nan shard _ken, lòt kont pa wè l', () async {
      final owner = newOwner();
      final engine = newEngine();
      await engine.enqueue(
          ownerId: owner,
          type: 'promise_status',
          key: 'promise:p1',
          payload: {'promise_id': 'p1', 'status': 'accepted'});
      // Pa gen executor: aksyon an rete, li pa bloke anyen.
      await engine.flush(owner);
      final pending = await engine.pending(owner);
      expect(pending, hasLength(1));
      expect(pending.single['payload']['status'], 'accepted');
      expect(await newEngine().pending(newOwner()), isEmpty);
      // Sou disk: shard _ken la sèlman ki gen ken_actions.
      final kenFile = File('${dir.path}/ken_messenger_cache_${owner}_ken.json');
      expect(await kenFile.exists(), isTrue);
      expect(await kenFile.readAsString(), contains('ken_actions'));
      final chatFile =
          File('${dir.path}/ken_messenger_cache_${owner}_chat.json');
      if (await chatFile.exists()) {
        expect(await chatFile.readAsString(), isNot(contains('ken_actions')));
      }
      // Nouvo enstans (relouvri app la): aksyon an toujou la.
      expect(await newEngine().pending(owner), hasLength(1));
    });

    test('siksè retire aksyon an, overlay gras la kenbe eta a', () async {
      final owner = newOwner();
      final engine = newEngine();
      final seen = <Map<String, dynamic>>[];
      engine.register('golden', (p) async => seen.add(p));
      await engine.enqueue(
          ownerId: owner,
          type: 'golden',
          key: 'golden:m1',
          payload: {'message_id': 'm1', 'on': true});
      await engine.flush(owner);
      expect(seen, hasLength(1));
      expect(await engine.pending(owner), isEmpty);
      expect(engine.overlaySync(owner), hasLength(1));
    });

    test('erè rezo: rete queued, backoff re-eseye pou kont li', () async {
      final owner = newOwner();
      final engine = newEngine()
        ..backoffDelays = const [Duration(milliseconds: 10)];
      var calls = 0;
      engine.register('golden', (p) async {
        calls++;
        if (calls == 1) throw const SocketException('Failed host lookup');
      });
      await engine.enqueue(
          ownerId: owner,
          type: 'golden',
          key: 'golden:m1',
          payload: {'message_id': 'm1', 'on': true});
      await engine.flush(owner);
      var pending = await engine.pending(owner);
      expect(pending, hasLength(1));
      expect(pending.single['state'], 'queued');
      expect(pending.single['attempts'], 1);
      // Backoff la re-deklanche flush la san moun peze anyen.
      await Future<void>.delayed(const Duration(milliseconds: 80));
      pending = await engine.pending(owner);
      expect(calls, 2);
      expect(pending, isEmpty);
    });

    test('refi sèvè: failed rete, pa retry otomatik, retryFailed relanse',
        () async {
      final owner = newOwner();
      final engine = newEngine();
      var calls = 0;
      var refuse = true;
      engine.register('profile', (p) async {
        calls++;
        if (refuse) throw Exception('42501 row-level security');
      });
      await engine.enqueue(
          ownerId: owner,
          type: 'profile',
          key: 'profile:$owner',
          payload: {
            'values': {'bio': 'x'}
          });
      await engine.flush(owner);
      var pending = await engine.pending(owner);
      expect(pending.single['state'], 'failed');
      await engine.flush(owner);
      expect(calls, 1, reason: 'failed pa janm retry otomatik');
      refuse = false;
      await engine.retryFailed(owner);
      await engine.flush(owner);
      pending = await engine.pending(owner);
      expect(calls, 2);
      expect(pending, isEmpty);
    });

    test('konfli jete, deferred rete queued san konte echèk', () async {
      final owner = newOwner();
      final engine = newEngine()..backoffDelays = const [Duration(days: 1)];
      engine.register(
          'promise_status', (p) async => throw const OfflineActionConflict());
      engine.register(
          'checklist_toggle', (p) async => throw const OfflineActionDeferred());
      await engine.enqueue(
          ownerId: owner,
          type: 'promise_status',
          key: 'promise:p1',
          payload: {'status': 'kept'});
      await engine.enqueue(
          ownerId: owner,
          type: 'checklist_toggle',
          key: 'check_item:i1',
          payload: {'item_id': 'i1', 'is_done': true});
      await engine.flush(owner);
      final pending = await engine.pending(owner);
      expect(pending, hasLength(1));
      expect(pending.single['type'], 'checklist_toggle');
      expect(pending.single['state'], 'queued');
      expect(pending.single['attempts'], 0);
      engine.forgetOwner(owner);
    });

    test('executor ki manke pa bloke lòt aksyon yo', () async {
      final owner = newOwner();
      final engine = newEngine();
      var ran = false;
      engine.register('golden', (p) async => ran = true);
      await engine.enqueue(
          ownerId: owner, type: 'reaction', key: 'reaction:m1', payload: {});
      await engine.enqueue(
          ownerId: owner, type: 'golden', key: 'golden:m1', payload: {});
      await engine.flush(owner);
      expect(ran, isTrue);
      final pending = await engine.pending(owner);
      expect(pending.single['type'], 'reaction');
      // Kou executor a anrejistre, flush la re-deklanche.
      var reactionRan = false;
      engine.register('reaction', (p) async => reactionRan = true);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(reactionRan, isTrue);
      expect(await engine.pending(owner), isEmpty);
    });

    test('ambiance/vibe ekspire anvan flush: jete san executor', () async {
      final owner = newOwner();
      final engine = newEngine();
      var calls = 0;
      engine.register('ambiance', (p) async => calls++);
      await engine.enqueue(
          ownerId: owner,
          type: 'ambiance',
          key: 'ambiance:c1',
          payload: {
            'conversation_id': 'c1',
            'ambiance_id': 'pluie',
            'expires_at': DateTime.now()
                .toUtc()
                .subtract(const Duration(hours: 1))
                .toIso8601String(),
          });
      await engine.flush(owner);
      expect(calls, 0);
      expect(await engine.pending(owner), isEmpty);
    });

    test('idempotans: repons pèdi + retry menm UUID = yon sèl liy', () async {
      final owner = newOwner();
      final engine = newEngine()
        ..backoffDelays = const [Duration(milliseconds: 10)];
      final serverRows = <String, Map<String, dynamic>>{};
      var calls = 0;
      engine.register('pin_add', (p) async {
        calls++;
        serverRows[p['id'].toString()] = p; // upsert ignoreDuplicates
        if (calls == 1) throw const SocketException('connection reset');
      });
      await engine.enqueue(
          ownerId: owner,
          type: 'pin_add',
          key: 'pin:pin-1',
          payload: {'id': 'pin-1', 'message_id': 'm1', 'note': 'la'});
      await engine.flush(owner);
      await Future<void>.delayed(const Duration(milliseconds: 80));
      expect(calls, 2);
      expect(serverRows, hasLength(1));
      expect(await engine.pending(owner), isEmpty);
    });

    test('coalescing nan enqueue: accept+kept, pin add+delete, profile',
        () async {
      final owner = newOwner();
      final engine = newEngine();
      await engine.enqueue(
          ownerId: owner,
          type: 'promise_status',
          key: 'promise:p1',
          payload: {'status': 'accepted', 'accepted_at': 'T0'});
      await engine.enqueue(
          ownerId: owner,
          type: 'promise_status',
          key: 'promise:p1',
          payload: {'status': 'kept'});
      await engine.enqueue(
          ownerId: owner, type: 'pin_add', key: 'pin:x', payload: {'id': 'x'});
      await engine.enqueue(
          ownerId: owner,
          type: 'pin_delete',
          key: 'pin:x',
          payload: {'pin_id': 'x'});
      await engine.enqueue(
          ownerId: owner,
          type: 'profile',
          key: 'profile:$owner',
          payload: {
            'values': {'bio': 'a'}
          });
      await engine.enqueue(
          ownerId: owner,
          type: 'profile',
          key: 'profile:$owner',
          payload: {
            'values': {'aura_id': 'or'}
          });
      final pending = await engine.pending(owner);
      expect(pending, hasLength(2));
      final promise = pending.firstWhere((a) => a['type'] == 'promise_status');
      expect(promise['payload']['status'], 'kept');
      expect(promise['payload']['accepted_at'], 'T0');
      final profile = pending.firstWhere((a) => a['type'] == 'profile');
      expect(profile['payload']['values'], {'bio': 'a', 'aura_id': 'or'});
    });
  });

  group('shard _ken: strip/clear kouvri l', () {
    test('stripToHomePhotos efase ken_actions/ken_cache/vibes', () async {
      final owner = newOwner();
      await OfflineCache.instance.saveMerged(owner, {
        'my_profile': {'id': owner, 'display_name': 'Kendy'},
        'ken_actions': [
          {'id': 'a1', 'type': 'golden', 'key': 'golden:m1', 'payload': {}}
        ],
        'ken_cache': {
          'promises': {
            'p1': {'id': 'p1', 'status': 'accepted'}
          }
        },
        'vibes': {
          owner: {'user_id': owner, 'emoji': '🔥'}
        },
        'messages': {'c1': []},
      });
      await OfflineCache.instance.stripToHomePhotos(owner, const []);
      final after = await OfflineCache.instance.load(owner);
      expect(after?['my_profile'], isNotNull);
      expect(after?['ken_actions'], isNull);
      expect(after?['ken_cache'], isNull);
      expect(after?['vibes'], isNull);
      final kenFile = File('${dir.path}/ken_messenger_cache_${owner}_ken.json');
      if (await kenFile.exists()) {
        final raw = await kenFile.readAsString();
        expect(raw, isNot(contains('ken_actions')));
        expect(raw, isNot(contains('accepted')));
      }
    });

    test('clear efase fichye _ken la nèt', () async {
      final owner = newOwner();
      await OfflineCache.instance.saveMerged(owner, {
        'ken_actions': [
          {'id': 'a1', 'type': 'golden', 'key': 'k', 'payload': {}}
        ],
      });
      final kenFile = File('${dir.path}/ken_messenger_cache_${owner}_ken.json');
      expect(await kenFile.exists(), isTrue);
      await OfflineCache.instance.clear(owner);
      expect(await kenFile.exists(), isFalse);
      expect(await OfflineCache.instance.load(owner), isNull);
    });
  });

  group('kach Travay C + overlay', () {
    test('kenCacheWithEntry: LRU, limit, retire, lòt seksyon entak', () {
      var cache = kenCacheWithEntry(
          null,
          'golden',
          'c1',
          [
            {'message_id': 'm1'}
          ],
          limit: 2);
      cache = kenCacheWithEntry(cache, 'golden', 'c2', const [], limit: 2);
      cache = kenCacheWithEntry(cache, 'timeline', 'c1', const [], limit: 2);
      cache = kenCacheWithEntry(cache, 'golden', 'c3', const [], limit: 2);
      final golden = cache['golden'] as Map;
      expect(golden.keys, ['c2', 'c3']);
      expect((cache['timeline'] as Map).keys, ['c1']);
      cache = kenCacheWithEntry(cache, 'golden', 'c2', null, limit: 2);
      expect((cache['golden'] as Map).keys, ['c3']);
      expect(kenCacheEntry(cache, 'golden', 'c3'), isNotNull);
      expect(kenCacheEntry(cache, 'golden', 'absan'), isNull);
    });

    test('overlay pwomès/lis/pin/golden/timeline/ambiance/anniversary', () {
      final actions = [
        action('promise_status', 'promise:p1', {'status': 'accepted'}),
        action('checklist_toggle', 'check_item:i1',
            {'item_id': 'i1', 'is_done': true}),
        action('checklist_add', 'check_item_add:i2', {
          'id': 'i2',
          'checklist_id': 'l1',
          'label': 'Nouvo',
          'position': 1,
        }),
        action('pin_add', 'pin:x',
            {'id': 'x', 'message_id': 'm1', 'note': 'la', 'x': .5, 'y': .5}),
        action('golden', 'golden:m2',
            {'conversation_id': 'c1', 'message_id': 'm2', 'on': true}),
        action('timeline_add', 'timeline:t1', {
          'id': 't1',
          'conversation_id': 'c1',
          'title': 'Jou a',
          'event_at': '2027-01-01T00:00:00Z',
        }),
        action('ambiance', 'ambiance:c1', {
          'conversation_id': 'c1',
          'ambiance_id': 'pluie',
          'expires_at': DateTime.now()
              .toUtc()
              .add(const Duration(hours: 2))
              .toIso8601String(),
        }),
        action('anniversary', 'anniversary:c1',
            {'conversation_id': 'c1', 'anniversary_date': '2020-05-01'}),
      ];
      // Pwomès san liy sèvè: liy minimòm ak eta a (bouton yo).
      expect(kenPromiseOverlay(null, actions, 'p1')?['status'], 'accepted');
      final items = kenChecklistOverlay([
        {'id': 'i1', 'label': 'A', 'position': 0, 'is_done': false},
      ], actions, 'l1');
      expect(items, hasLength(2));
      expect(items[0]['is_done'], isTrue);
      expect(items[1]['label'], 'Nouvo');
      // Dedup: emisyon sèvè a deja gen atik la.
      expect(kenChecklistOverlay(items, actions, 'l1'), hasLength(2));
      expect(kenPinsOverlay(const [], actions, 'm1'), hasLength(1));
      expect(
          kenPinsOverlay([
            {'id': 'x', 'message_id': 'm1'}
          ], [
            action('pin_delete', 'pin:x', {'pin_id': 'x'})
          ], 'm1'),
          isEmpty);
      expect(kenGoldenOverlay(const [], actions, 'c1'), hasLength(1));
      expect(
          kenGoldenOverlay([
            {'message_id': 'm2', 'conversation_id': 'c1'}
          ], [
            action('golden', 'golden:m2',
                {'conversation_id': 'c1', 'message_id': 'm2', 'on': false})
          ], 'c1'),
          isEmpty);
      expect(
          kenTimelineOverlay(const [], actions, 'c1').single['title'], 'Jou a');
      expect(kenAmbianceOverlay(null, actions, 'c1')?['ambiance_id'], 'pluie');
      expect(kenAnniversaryOverlay(null, actions, 'c1')?['anniversary_date'],
          '2020-05-01');
      // Ambiance ekspire: overlay a inyore l.
      final expired = [
        action('ambiance', 'ambiance:c1', {
          'conversation_id': 'c1',
          'ambiance_id': 'pluie',
          'expires_at': '2020-01-01T00:00:00Z',
        }),
      ];
      expect(kenAmbianceOverlay(null, expired, 'c1'), isNull);
    });

    test('kenPendingState: queued/failed/null', () {
      final queued = action('golden', 'golden:m1', {});
      final failed = {...action('golden', 'golden:m2', {}), 'state': 'failed'};
      expect(kenPendingState([queued], (a) => true), 'queued');
      expect(kenPendingState([queued, failed], (a) => true), 'failed');
      expect(kenPendingState([queued], (a) => false), isNull);
    });
  });

  group('sous-gad: aksyon yo pase nan file a', () {
    test('ken_features/vibe/vag3 branche sou OfflineActions', () {
      final ken = File('lib/ken_features.dart').readAsStringSync();
      final vibe = File('lib/vibe_service.dart').readAsStringSync();
      final vag3 = File('lib/vag3_service.dart').readAsStringSync();
      // Pa gen insert dirèk ankò nan ken_features (executor yo
      // fè upsert/update/delete verifye ak .select()).
      expect(ken.contains('.insert('), isFalse);
      expect(ken, contains("register('promise_status'"));
      expect(ken, contains("register('profile'"));
      expect(ken, contains('ken_cache'));
      expect(vibe, contains("register('vibe'"));
      expect(vibe, contains("'vibes': snapshot"));
      expect(vag3, contains("register('intro'"));
      expect(vag3, contains('pending_media'));
      expect(vag3, contains('intro-\$uuid.m4a'));
    });
  });

  group('kat yo offline (body + overlay)', () {
    testWidgets('kat Pwomès: tit/status apati body a san sèvè', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: KenPromiseCard(
            body: jsonEncode({
              'v': 1,
              'promise_id': 'p-widget-1',
              'title': 'M ap vini',
              'detail': 'Demain',
            }),
            mine: true,
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('M ap vini'), findsOneWidget);
      expect(find.textContaining('En attente'), findsOneWidget);
    });

    testWidgets('kat Lis: atik body yo parèt san sèvè', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: KenChecklistCard(
            body: jsonEncode({
              'v': 1,
              'checklist_id': 'l-widget-1',
              'title': 'Makèt',
              'items': [
                {'id': 'i-a', 'label': 'Diri', 'position': 0},
                {'id': 'i-b', 'label': 'Pwa', 'position': 1},
              ],
            }),
            mine: false,
          ),
        ),
      ));
      await tester.pump();
      expect(find.text('Diri'), findsOneWidget);
      expect(find.text('Pwa'), findsOneWidget);
      expect(find.text('0/2'), findsOneWidget);
    });
  });
}
