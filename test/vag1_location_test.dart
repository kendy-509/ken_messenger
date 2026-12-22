import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/location_message.dart';

/// Vag 1 #15 — Localisation: tès pi payload/countdown/expire,
/// forward snapshot, rechèch, manifest ak tèks SQL apa a.
void main() {
  group('payload pozisyon fiks', () {
    test('encode/decode ale-retou', () {
      const payload = LocationPayload(
        lat: 18.5425,
        lng: -72.3388,
        accuracy: 12.5,
      );
      final body = encodeLocationPayload(payload);
      expect(body, contains('"v":1'));
      expect(body, isNot(contains('liveId')));
      expect(decodeLocationPayload(body), payload);
    });

    test('kowòdone deyò limit / JSON kase = null', () {
      expect(decodeLocationPayload('{"v":1,"lat":91,"lng":0}'), isNull);
      expect(decodeLocationPayload('{"v":1,"lat":0,"lng":-181}'), isNull);
      expect(decodeLocationPayload('pa json'), isNull);
      expect(decodeLocationPayload('{"name":"x","phone":"123"}'), isNull);
      expect(validCoordinates(90, 180), isTrue);
      expect(validCoordinates(-90, -180), isTrue);
      expect(validCoordinates(double.nan, 0), isFalse);
    });

    test('accuracy negatif/enkoni vin 0', () {
      final p = decodeLocationPayload('{"v":1,"lat":1,"lng":2}');
      expect(p!.accuracy, 0);
      final q = decodeLocationPayload('{"v":1,"lat":1,"lng":2,"accuracy":-5}');
      expect(q!.accuracy, 0);
    });
  });

  group('payload live + expire/countdown', () {
    final now = DateTime(2026, 12, 22, 15, 0);

    test('encode/decode live ak liveId + expiresAt', () {
      final payload = LocationPayload(
        lat: 18.5,
        lng: -72.3,
        accuracy: 8,
        liveId: 'abc-123',
        expiresAt: now.add(const Duration(minutes: 15)),
      );
      final decoded = decodeLocationPayload(encodeLocationPayload(payload))!;
      expect(decoded.isLive, isTrue);
      expect(decoded.liveId, 'abc-123');
      expect(decoded.expiresAt, payload.expiresAt);
    });

    test('expire: anvan/apre fen an', () {
      final payload = LocationPayload(
        lat: 0,
        lng: 0,
        liveId: 'x',
        expiresAt: now.add(const Duration(minutes: 15)),
      );
      expect(payload.isExpiredAt(now), isFalse);
      expect(payload.isExpiredAt(now.add(const Duration(minutes: 15))), isTrue);
      expect(payload.isExpiredAt(now.add(const Duration(hours: 1))), isTrue);
      // Pozisyon fiks pa janm ekspire.
      const fixed = LocationPayload(lat: 0, lng: 0);
      expect(fixed.isExpiredAt(now.add(const Duration(days: 365))), isFalse);
    });

    test('countdown minit awondi anlè, 0 lè fini', () {
      final end = now.add(const Duration(minutes: 14, seconds: 10));
      expect(liveRemainingMinutes(end, now), 15);
      expect(
        liveRemainingMinutes(now.add(const Duration(seconds: 30)), now),
        1,
      );
      expect(liveRemainingMinutes(now, now), 0);
      expect(
        liveRemainingMinutes(now.subtract(const Duration(minutes: 1)), now),
        0,
      );
      expect(liveRemainingMinutes(null, now), 0);
    });

    test('dire yo: 15 min / 1 h / 8 h', () {
      expect(liveLocationDurations, [
        const Duration(minutes: 15),
        const Duration(hours: 1),
        const Duration(hours: 8),
      ]);
    });

    test('snapshot fiks la retire liveId/expiresAt (forward)', () {
      final live = LocationPayload(
        lat: 18.5,
        lng: -72.3,
        accuracy: 9,
        liveId: 'abc',
        expiresAt: now.add(const Duration(hours: 1)),
      );
      final snapshot = live.asFixedSnapshot();
      expect(snapshot.isLive, isFalse);
      expect(snapshot.expiresAt, isNull);
      expect(snapshot.lat, 18.5);
      expect(encodeLocationPayload(snapshot), isNot(contains('liveId')));
    });
  });

  group('kind + fòma', () {
    test('isLocationKind', () {
      expect(isLocationKind('location'), isTrue);
      expect(isLocationKind('live_location'), isTrue);
      expect(isLocationKind('text'), isFalse);
      expect(isLocationKind('photo'), isFalse);
    });

    test('formatCoordinates + geoUri', () {
      expect(formatCoordinates(18.5425, -72.3388), '18.54250, -72.33880');
      expect(geoUri(18.5, -72.3), 'geo:18.5,-72.3?q=18.5,-72.3');
    });
  });

  group('chat_service entegrasyon minimòm', () {
    ChatMessage message(String kind, String body) => ChatMessage(
      id: 'm1',
      conversationId: 'c1',
      senderId: 'me',
      kind: kind,
      body: body,
      mediaUrl: null,
      mediaStartMs: 0,
      durationMs: 0,
      replyToId: null,
      deliveredAt: null,
      readAt: null,
      createdAt: DateTime(2026, 12, 22),
    );

    test('rechèch pa matche JSON pozisyon an', () {
      final loc = message(
        'location',
        encodeLocationPayload(const LocationPayload(lat: 18.5, lng: -72.3)),
      );
      final text = message('text', 'pozisyon 18.5 la');
      expect(searchChatMessages([loc, text], '18.5'), [text]);
    });

    test('tombstone efase kontni pozisyon an', () {
      final loc = message(
        'live_location',
        encodeLocationPayload(
          const LocationPayload(lat: 18.5, lng: -72.3, liveId: 'x'),
        ),
      );
      final tomb = loc.tombstone();
      expect(tomb.deletedForEveryone, isTrue);
      expect(tomb.body, isEmpty);
      expect(tomb.kind, 'text');
    });
  });

  group('manifest + SQL apa', () {
    test('pèmisyon lokalizasyon + INTERNET nan manifest la', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml')
          .readAsStringSync();
      expect(manifest, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(manifest, contains('android.permission.ACCESS_COARSE_LOCATION'));
      expect(manifest, contains('android.permission.INTERNET'));
    });

    test('SQL live_locations: tab, RLS patisipan, realtime, kind', () {
      final sqlFile = File('../sql-live-locations.sql');
      // Nan worktree a fichye a chita yon nivo anlè repo a;
      // si tès la kouri lòt kote, sote pati sa a san echwe.
      if (!sqlFile.existsSync()) return;
      final sql = sqlFile.readAsStringSync();
      expect(sql, contains('create table if not exists public.live_locations'));
      expect(sql, contains('enable row level security'));
      expect(sql, contains('c.user_low = auth.uid()'));
      expect(sql, contains('c.user_high = auth.uid()'));
      expect(sql, contains('sender_id = auth.uid()'));
      expect(sql, contains('supabase_realtime'));
      expect(sql, contains("'live_location'"));
      // Admin pa gen policy espesyal.
      expect(sql.toLowerCase(), isNot(contains('is_admin')));
    });
  });
}
