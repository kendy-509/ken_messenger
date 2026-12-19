import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/chat_page.dart';

void main() {
  test('formatChatTime: revèy 12h ak h, pa janm 21h/24h', () {
    expect(formatChatTime(DateTime(2026, 12, 18, 21, 45)), '9h45');
    expect(formatChatTime(DateTime(2026, 12, 18, 13, 5)), '1h05');
    expect(formatChatTime(DateTime(2026, 12, 18, 15, 0)), '3h00');
    expect(formatChatTime(DateTime(2026, 12, 18, 17, 30)), '5h30');
    expect(formatChatTime(DateTime(2026, 12, 18, 0, 0)), '12h00');
    expect(formatChatTime(DateTime(2026, 12, 18, 12, 0)), '12h00');
    expect(formatChatTime(DateTime(2026, 12, 18, 9, 7)), '9h07');
    expect(formatChatTime(DateTime(2026, 12, 18, 23, 59)), '11h59');
  });
}
