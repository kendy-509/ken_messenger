import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Statut maske: ansyen pa janm parèt apre demaske', () {
    final sql = File('../sql-statut-maske-v1.sql').readAsStringSync();

    test('snapshot anrejistre maske yo nan moman poste a', () {
      expect(sql.contains('status_hidden_snapshot'), isTrue);
      expect(sql.contains('after insert on public.statuses'), isTrue);
      expect(sql.contains('from public.status_hidden_from h'), isTrue);
      // Tout kalite pase nan menm trigger a (pa gen filtre kind).
      expect(sql.contains("kind in"), isFalse);
      expect(sql.contains("kind ="), isFalse);
    });

    test('lekti statut bloke ansyen statut maske a', () {
      expect(sql.contains('status_posted_while_hidden(id)'), isTrue);
      expect(sql.contains('can_see_statuses(owner_id)'), isTrue);
    });

    test('views/likes/replies menm règ la, is_banned rete', () {
      for (final policy in [
        'status_views_insert_own',
        'status_views_update_own',
        'status_likes_insert_own',
        'status_replies_insert_own',
      ]) {
        expect(sql.contains(policy), isTrue, reason: policy);
      }
      expect('status_posted_while_hidden(s.id)'.allMatches(sql).length, 4);
      expect('not public.is_banned()'.allMatches(sql).length, 3);
    });

    test('backfill statut aktif yo, idempotent, okenn efasman', () {
      expect(sql.contains('s.expires_at > now()'), isTrue);
      expect(sql.contains('on conflict do nothing'), isTrue);
      expect(sql.toLowerCase().contains('delete from'), isFalse);
      expect(sql.toLowerCase().contains('drop table'), isFalse);
    });
  });
}
