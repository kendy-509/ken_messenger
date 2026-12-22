import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/qr_profile_page.dart';

String src(String path) => File(path).readAsStringSync();

const _uuid = '123e4567-e89b-12d3-a456-426614174000';

void main() {
  group('kenMessengerProfileLink', () {
    test('kode sèlman user_id a, san nimewo', () {
      final link = kenMessengerProfileLink(_uuid);
      expect(link, 'kenmessenger://user/$_uuid');
      expect(link, isNot(contains('+')));
    });

    test('normalize majiskil ak espas', () {
      expect(
        kenMessengerProfileLink('  ${_uuid.toUpperCase()} '),
        'kenmessenger://user/$_uuid',
      );
    });
  });

  group('parseKenMessengerProfileLink', () {
    test('lyen valab retounen user_id a', () {
      expect(parseKenMessengerProfileLink('kenmessenger://user/$_uuid'), _uuid);
      expect(
        parseKenMessengerProfileLink(
          '  kenmessenger://user/${_uuid.toUpperCase()}  ',
        ),
        _uuid,
      );
    });

    test('roundtrip builder -> parse', () {
      expect(
        parseKenMessengerProfileLink(kenMessengerProfileLink(_uuid)),
        _uuid,
      );
    });

    test('nimewo telefòn refize, tout fòm', () {
      expect(parseKenMessengerProfileLink('+50912345678'), isNull);
      expect(parseKenMessengerProfileLink('50912345678'), isNull);
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/+50912345678'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/50912345678'),
        isNull,
      );
      expect(parseKenMessengerProfileLink('tel:+50912345678'), isNull);
    });

    test('lòt scheme/host refize', () {
      expect(
        parseKenMessengerProfileLink('https://kenmessenger/user/$_uuid'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://profile/$_uuid'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger:///user/$_uuid'),
        isNull,
      );
      expect(parseKenMessengerProfileLink('whatsapp://user/$_uuid'), isNull);
    });

    test('uuid envalab oswa manke refize', () {
      expect(parseKenMessengerProfileLink('kenmessenger://user/'), isNull);
      expect(parseKenMessengerProfileLink('kenmessenger://user'), isNull);
      expect(parseKenMessengerProfileLink('kenmessenger://user/pakod'), isNull);
      expect(
        parseKenMessengerProfileLink(
          'kenmessenger://user/123e4567e89b12d3a456426614174000',
        ),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink(
          'kenmessenger://user/zzze4567-e89b-12d3-a456-426614174000',
        ),
        isNull,
      );
    });

    test('segman anplis, query, fragment, port refize', () {
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/$_uuid/extra'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/$_uuid/'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/$_uuid?x=1'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/$_uuid#x'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://user:8080/$_uuid'),
        isNull,
      );
      expect(
        parseKenMessengerProfileLink('kenmessenger://a@user/$_uuid'),
        isNull,
      );
    });

    test('vid, null, espas anndan, fatra refize san crash', () {
      expect(parseKenMessengerProfileLink(null), isNull);
      expect(parseKenMessengerProfileLink(''), isNull);
      expect(parseKenMessengerProfileLink('   '), isNull);
      expect(
        parseKenMessengerProfileLink('kenmessenger://user/$_uuid extra'),
        isNull,
      );
      expect(parseKenMessengerProfileLink('pa yon lyen ditou'), isNull);
      expect(parseKenMessengerProfileLink('://'), isNull);
    });
  });

  group('garanti prive nan sous la', () {
    test('findPublicProfileById pa janm mande phone', () {
      final auth = src('lib/auth_service.dart');
      final start = auth.indexOf('findPublicProfileById');
      expect(start, greaterThan(-1));
      final body = auth.substring(start, auth.indexOf('\n  }', start));
      expect(body, contains("'id, display_name, photo_url"));
      expect(body, isNot(contains('phone')));
    });

    test('paj QR la louvri chat ak phone vid, san li phone pwofil la', () {
      final page = src('lib/qr_profile_page.dart');
      expect(page, contains("phone: ''"));
      expect(page, isNot(contains("['phone']")));
      expect(page, contains('kenMessengerProfileLink(userId)'));
      expect(page, contains('findPublicProfileById'));
      expect(page, contains('conversationWith(otherId)'));
    });

    test('bouton QR la nan paj pwofil la', () {
      final profile = src('lib/profile_page.dart');
      expect(profile, contains('QrProfilePage(dark: dark)'));
      expect(profile, contains("t('qrProfile')"));
    });
  });

  testWidgets('QrProfilePage montre 2 tab yo san crash san sesyon', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: QrProfilePage(dark: false)),
    );
    await tester.pump();
    expect(find.text('Mon QR'), findsOneWidget);
    expect(find.text('Scanner'), findsOneWidget);
    expect(find.text('Code QR du profil'), findsOneWidget);
  });
}
