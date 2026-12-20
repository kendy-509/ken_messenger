import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/security_service.dart';

void main() {
  group('Istorik sesyon: yon liy pa aparèy', () {
    test('menm aparèy 3 login = 1 liy, premye/dènye kòrèk', () {
      final rows = [
        {
          'device_id': 'dev-etranje',
          'label': 'Android',
          'connected_at': '2026-12-19T06:45:00Z',
          'disconnected_at': '2026-12-19T08:25:00Z',
        },
        {
          'device_id': 'dev-etranje',
          'label': 'Samsung SM-A155F',
          'connected_at': '2026-12-19T09:00:00Z',
          'disconnected_at': '2026-12-19T10:00:00Z',
        },
        {
          'device_id': 'dev-etranje',
          'label': 'Android',
          'connected_at': '2026-12-20T08:00:00Z',
          'disconnected_at': null,
        },
      ];
      final grouped = groupSessionHistory(rows, 'dev-mwen');
      expect(grouped.length, 1);
      expect(grouped.single['first_connected_at'], '2026-12-19T06:45:00Z');
      expect(grouped.single['connected_at'], '2026-12-20T08:00:00Z');
      expect(grouped.single['disconnected_at'], isNull);
      // Vrè modèl la pa janm ranplase pa « Android » jenerik la.
      expect(grouped.single['label'], 'Samsung SM-A155F');
      expect(grouped.single['device_code'], isNotEmpty);
    });

    test('aparèy aktyèl la pa nan istorik la (kat konfyans sèlman)', () {
      final rows = [
        {
          'device_id': 'dev-mwen',
          'label': 'Redmi Note 14',
          'connected_at': '2026-12-20T08:25:00Z',
          'disconnected_at': null,
        },
        {
          'device_id': 'dev-mwen',
          'label': 'Android',
          'connected_at': '2026-12-19T06:45:00Z',
          'disconnected_at': '2026-12-19T08:25:00Z',
        },
      ];
      expect(groupSessionHistory(rows, 'dev-mwen'), isEmpty);
    });

    test('de aparèy étrange = de liy, pi resan an premye', () {
      final rows = [
        {
          'device_id': 'dev-a',
          'label': 'Pixel 8',
          'connected_at': '2026-12-18T10:00:00Z',
          'disconnected_at': '2026-12-18T11:00:00Z',
        },
        {
          'device_id': 'dev-b',
          'label': 'iPhone',
          'connected_at': '2026-12-20T10:00:00Z',
          'disconnected_at': null,
        },
        {'device_id': null, 'label': 'Android', 'connected_at': '2026-12-20T12:00:00Z'},
      ];
      final grouped = groupSessionHistory(rows, 'dev-mwen');
      expect(grouped.length, 2);
      expect(grouped.first['device_id'], 'dev-b');
      expect(
        grouped.map((r) => r['device_code']).toSet().length,
        2,
        reason: 'ti kòd yo distenge aparèy yo',
      );
    });

    test('ti kòd la stab pou menm aparèy la', () {
      expect(deviceShortCode('dev-a'), deviceShortCode('dev-a'));
      expect(deviceShortCode('dev-a').length, 4);
    });
  });

  test('nouvo kle istorik yo nan 4 lang yo', () {
    const keys = [
      'unknownDevice',
      'firstConnectedAt',
      'lastConnectedAt',
      'removeFromHistory',
      'removeFromHistoryConfirm',
      'removeFromHistoryDone',
      'sessionHistoryEmpty',
    ];
    for (final lang in ['fr', 'ht', 'en', 'es']) {
      AppSettings.instance.language.value = lang;
      for (final key in keys) {
        expect(AppSettings.instance.t(key), isNot(key),
            reason: '$key manke an $lang');
      }
    }
    AppSettings.instance.language.value = 'fr';
  });

  test('SQL v2: dedupe, upsert, retire, sèl mèt kont lan', () {
    final sql = File('../sql-istorik-sesyon-v2.sql').readAsStringSync();
    expect(sql, contains('first_connected_at'));
    expect(sql, contains('account_session_history_device_uidx'));
    expect(sql, contains('on conflict (user_id, device_id)'));
    expect(sql, contains('mark_my_disconnect'));
    expect(sql, contains('delete_my_session_history'));
    expect(sql, contains('current_device'));
    expect(sql, contains('auth.uid()'));
    expect(sql, contains('device_code'));
    // Okenn adrès IP pa kolekte.
    expect(sql.toLowerCase(), isNot(contains('ip_address')));
    expect(sql.toLowerCase(), isNot(contains('inet')));
  });
}
