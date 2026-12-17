import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/balon_service.dart';

void main() {
  group('Flèch Pete Balon lojik', () {
    test('orè a: 60 segonn, balon chak 650 ms', () {
      expect(balonDurationMs, 60000);
      expect(balonCount, 93);
      expect(balonLifetimeMs, 4200);
    });

    test('hash detèministik: menm seed + id = menm balon toude bò', () {
      expect(balonHash(12345, 7), balonHash(12345, 7));
      expect(balonHash(12345, 7), isNot(balonHash(12345, 8)));
      expect(balonX(999, 3), inInclusiveRange(0.08, 0.92));
    });

    test('pwen yo: 1, 2 oswa 3 (lò), distribisyon an rezonab', () {
      var gold = 0, two = 0, one = 0;
      for (var id = 0; id < balonCount; id++) {
        final p = balonPoints(424242, id);
        expect(p, inInclusiveRange(1, 3));
        if (p == 3) gold++;
        if (p == 2) two++;
        if (p == 1) one++;
      }
      expect(gold, greaterThan(0));
      expect(two, greaterThan(0));
      expect(one, greaterThan(gold));
    });

    test('gayan an: plis pwen genyen, egalite = null', () {
      expect(balonWinnerSide(30, 25), 'x');
      expect(balonWinnerSide(25, 30), 'o');
      expect(balonWinnerSide(26, 26), isNull);
    });

    test('BalonState li skor toude bò yo', () {
      final st = BalonState.fromRow({
        'seed': 777,
        'starts_at': '2026-12-16T22:00:00Z',
        'ends_at': '2026-12-16T22:01:00Z',
        'pops_x': 12,
        'pops_o': 9,
        'points_x': 17,
        'points_o': 11,
        'popped_x': [1, 4, 9],
        'popped_o': [2, 3],
      });
      expect(st.pointsOf(true), 17);
      expect(st.pointsOf(false), 11);
      expect(st.popsOf(true), 12);
      expect(st.poppedOf(false), [2, 3]);
    });

    test('tradiksyon Balon yo nan 4 lang yo', () {
      for (final lang in ['fr', 'ht', 'en', 'es']) {
        AppSettings.instance.language.value = lang;
        for (final key in ['balonSubtitle', 'balonPoints', 'balonAimHint']) {
          expect(AppSettings.instance.t(key), isNot(key), reason: '$lang $key');
        }
      }
      AppSettings.instance.language.value = 'fr';
    });
  });
}
