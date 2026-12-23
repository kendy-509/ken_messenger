import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/vag3_service.dart';

void main() {
  group('Vag3Logic', () {
    test('label koupe a 60 karaktè', () {
      expect(Vag3Logic.cleanLabel('  Lakay  '), 'Lakay');
      expect(Vag3Logic.cleanLabel('a' * 80).length, 60);
    });
    test('deadline pase refize', () {
      final now = DateTime(2026, 12, 22, 20);
      expect(Vag3Logic.validDeadline(now.add(const Duration(minutes: 10)), now),
          isTrue);
      expect(
          Vag3Logic.validDeadline(
              now.subtract(const Duration(minutes: 1)), now),
          isFalse);
    });
    test('intro clamp 5s', () {
      expect(Vag3Logic.clampIntroMs(9000), 5000);
      expect(Vag3Logic.clampIntroMs(0), 1);
      expect(Vag3Logic.clampIntroMs(3200), 3200);
    });
    test('safe body encode/decode', () {
      final c = SafeCheckin(
        id: 'x',
        conversationId: 'c',
        senderId: 'u',
        label: 'Lakay',
        deadlineAt: DateTime.utc(2026, 12, 22, 21),
        status: 'active',
        lastLat: 18.5,
        lastLng: -72.3,
      );
      final decoded = Vag3Logic.decodeSafeBody(Vag3Logic.encodeSafeBody(c));
      expect(decoded?['label'], 'Lakay');
      expect(decoded?['lat'], 18.5);
      expect(Vag3Logic.decodeSafeBody('pa json'), isNull);
    });
    test('remaining pa janm negatif', () {
      final c = SafeCheckin(
        id: 'x',
        conversationId: 'c',
        senderId: 'u',
        label: '',
        deadlineAt: DateTime(2026, 1, 1),
        status: 'active',
      );
      expect(c.remaining(DateTime(2026, 1, 2)), Duration.zero);
    });
  });
}
