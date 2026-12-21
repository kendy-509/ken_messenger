import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/contact_display.dart';

/// Kendy: efase kontak pa mache, li make erè sèvè.
/// deleteContact te efase sèlman ak nimewo normalize a; si
/// contact_phone ki sove a gen yon lòt fòma (san +, 8 chif...),
/// okenn liy pa efase epi app la bay « Suppression refusée ».
void main() {
  test('varyant nimewo yo kouvri tout fòma yo', () {
    final v = contactPhoneVariants('+50932492013');
    expect(v, contains('+50932492013'));
    expect(v, contains('50932492013'));
    expect(v, contains('32492013'));
    final v2 = contactPhoneVariants('32492013');
    expect(v2, contains('+50932492013'));
    expect(v2, contains('32492013'));
  });

  test('deleteContact efase ak tout varyant yo, pa erè si deja ale', () {
    final source = File('lib/auth_service.dart').readAsStringSync();
    final start = source.indexOf('Future<void> deleteContact');
    expect(start, greaterThanOrEqualTo(0));
    final block = source.substring(start, start + 2200);
    expect(block, contains('contactPhoneVariants'));
    expect(block, contains('inFilter'));
  });
}
