import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/capsule_service.dart';
import 'package:ken_messenger/emoji_burst.dart';
import 'package:ken_messenger/emoji_panel.dart';

void main() {
  group('1.0.8+11 kapsil chips + kantite lib + AM/PM', () {
    final now = DateTime(2026, 12, 22, 15, 0);
    test('chips rapid yo', () {
      expect(capsuleChipTime(CapsuleTimeChip.in1Minute, now),
          now.add(const Duration(minutes: 1)));
      expect(capsuleChipTime(CapsuleTimeChip.in5Minutes, now),
          now.add(const Duration(minutes: 5)));
      expect(capsuleChipTime(CapsuleTimeChip.in15Minutes, now),
          now.add(const Duration(minutes: 15)));
      expect(capsuleChipTime(CapsuleTimeChip.in30Minutes, now),
          now.add(const Duration(minutes: 30)));
      expect(capsuleChipTime(CapsuleTimeChip.in1Hour, now),
          now.add(const Duration(hours: 1)));
      expect(capsuleChipTime(CapsuleTimeChip.in24Hours, now),
          now.add(const Duration(hours: 24)));
    });
    test('kantite lib', () {
      expect(
          capsuleCustomDuration(7, hours: false), const Duration(minutes: 7));
      expect(
          capsuleCustomDuration(45, hours: false), const Duration(minutes: 45));
      expect(capsuleCustomDuration(2, hours: true), const Duration(hours: 2));
      expect(capsuleCustomDuration(0, hours: false), isNull);
      expect(capsuleCustomDuration(-3, hours: false), isNull);
    });
    test('validasyon futur >= 1 min', () {
      expect(capsuleUnlockValid(now.add(const Duration(seconds: 30)), now),
          isFalse);
      expect(
          capsuleUnlockValid(now.add(const Duration(minutes: 1)), now), isTrue);
      expect(capsuleUnlockValid(now.subtract(const Duration(hours: 1)), now),
          isFalse);
    });
    test('AM/PM klè', () {
      expect(formatCapsuleTimeAmPm(DateTime(2026, 12, 22, 15, 45)), '3:45 PM');
      expect(formatCapsuleTimeAmPm(DateTime(2026, 12, 25, 0, 0)), '12:00 AM');
      expect(formatCapsuleTimeAmPm(DateTime(2026, 12, 22, 12, 5)), '12:05 PM');
    });
  });

  group('1.0.8+11 eksplozyon tout emoji', () {
    test('nenpòt sèl emoji eksploze', () {
      for (final e in ['🍕', '🚗', '👍🏽', '🇭🇹', '🦄', '❤️']) {
        expect(shouldBurst(e), isTrue, reason: e);
      }
      expect(shouldBurst('🍕🍕'), isFalse);
      expect(shouldBurst('salut'), isFalse);
    });
    test('insert + backspace grapheme', () {
      final c = TextEditingController(text: 'salut ');
      c.selection = TextSelection.collapsed(offset: c.text.length);
      insertEmojiAtCursor(c, '👨‍👩‍👧');
      expect(c.text, 'salut 👨‍👩‍👧');
      deleteLastGrapheme(c);
      expect(c.text, 'salut ');
      insertEmojiAtCursor(c, '❤️');
      deleteLastGrapheme(c);
      expect(c.text, 'salut ');
      c.dispose();
    });
  });
}
