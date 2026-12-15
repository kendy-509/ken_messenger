import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/config.dart';
import 'package:ken_messenger/country_picker.dart';

void main() {
  test('Ayiti rete defò epi nimewo a pa chanje', () {
    expect(kCountries.first.code, '+509');
    final full = fullPhoneNumber(kCountries.first, '37123456');
    expect(full, '+50937123456');
    // Menm email sekrè ak ansyen kont yo: yo ka toujou konekte.
    expect(KmConfig.normalizePhone(full), '+50937123456');
    expect(KmConfig.emailFromPhone(KmConfig.normalizePhone(full)),
        '50937123456@kenmessenger.app');
  });

  test('lòt peyi: kòd la chanje, 0 devan an retire', () {
    final france = kCountries.firstWhere((c) => c.code == '+33');
    expect(fullPhoneNumber(france, '0612345678'), '+33612345678');
    final usa = kCountries.firstWhere((c) => c.name == 'États-Unis');
    expect(fullPhoneNumber(usa, '3055551234'), '+13055551234');
  });
}
