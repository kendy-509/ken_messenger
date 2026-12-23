import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/app_settings.dart';
import 'package:ken_messenger/biometric_service.dart';
import 'package:ken_messenger/chat_service.dart';
import 'package:ken_messenger/link_text.dart';
import 'package:ken_messenger/screen_capture_service.dart';
import 'package:ken_messenger/shell_page.dart';
import 'package:ken_messenger/streak_service.dart';

ChatMessage _msg({
  String id = 'm1',
  String senderId = 'other',
  String kind = 'text',
  String body = 'bonjou',
  DateTime? readAt,
}) {
  return ChatMessage(
    id: id,
    conversationId: 'a',
    senderId: senderId,
    kind: kind,
    body: body,
    mediaUrl: null,
    mediaStartMs: 0,
    durationMs: 0,
    replyToId: null,
    deliveredAt: null,
    readAt: readAt,
    createdAt: DateTime(2026, 12, 23, 12),
  );
}

ConversationSummary _summary(ChatMessage? last, {int unread = 0}) {
  return ConversationSummary(
    conversationId: 'a',
    otherId: 'other',
    otherName: '+5090000',
    otherPhone: '+5090000',
    otherPhotoUrl: null,
    lastMessage: last,
    unreadCount: unread,
    lastMessageAt: last?.createdAt ?? DateTime(2026, 12, 23),
  );
}

void main() {
  setUp(() => AppSettings.instance.language.value = 'fr');

  group('Pwen 1 — deteksyon lyen (Uri.tryParse, vrè host)', () {
    test('https + www klikab, ponktyasyon final la deyò', () {
      final links = detectMessageLinks(
        'Gade https://example.com/page?a=1, epi www.ken.ht/info.',
      );
      expect(links, hasLength(2));
      expect(links[0].host, 'example.com');
      expect(links[0].displayText, 'https://example.com/page?a=1');
      expect(links[0].suspicious, isFalse);
      expect(links[1].uri.toString(), 'https://www.ken.ht/info');
      expect(links[1].host, 'www.ken.ht');
    });

    test('parantèz balanse rete, parantèz fraz la soti', () {
      final links = detectMessageLinks(
        '(https://fr.wikipedia.org/wiki/Haïti_(pays))',
      );
      expect(links, hasLength(1));
      expect(links.single.displayText,
          'https://fr.wikipedia.org/wiki/Haïti_(pays)');
    });

    test('xn-- = sispèk punycode', () {
      final link = detectMessageLinks('https://xn--pypal-4ve.com/login').single;
      expect(link.suspicious, isTrue);
      expect(link.suspicions, contains(LinkSuspicion.punycode));
      expect(link.host, 'xn--pypal-4ve.com');
    });

    test('userinfo: vrè host la se sa apre @ la', () {
      final link =
          detectMessageLinks('https://paypal.com@evil.example/login').single;
      expect(link.host, 'evil.example');
      expect(link.suspicions, contains(LinkSuspicion.userInfo));
    });

    test('IP + raccourcisseur + port dwòl = sispèk', () {
      expect(
        detectMessageLinks('http://192.168.1.1/admin').single.suspicions,
        contains(LinkSuspicion.ipAddress),
      );
      expect(
        detectMessageLinks('https://bit.ly/abc123').single.suspicions,
        contains(LinkSuspicion.shortener),
      );
      expect(
        detectMessageLinks('https://example.com:8443/x').single.suspicions,
        contains(LinkSuspicion.unusualPort),
      );
    });

    test('fo host yo pa klikab ditou', () {
      for (final text in [
        'https://example',
        'https://exa_mple.com/',
        'https://.example.com/',
        'https://999.1.1.1/',
        'https://example.com:99999/',
        'javascript://example.com/%0aalert(1)',
        'ftp://example.com/fichye',
        'randevou a 3.30 demen',
      ]) {
        expect(detectMessageLinks(text), isEmpty, reason: text);
      }
    });
  });

  group('Pwen 1 — LinkifiedText tap / long-press', () {
    testWidgets('tap louvri, long-press kopye san aksyon bul la',
        (tester) async {
      DetectedLink? opened;
      DetectedLink? copied;
      var bubbleLongPress = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GestureDetector(
              onLongPress: () => bubbleLongPress++,
              child: LinkifiedText(
                text: 'ale https://example.com/page kounya',
                style: const TextStyle(fontSize: 16),
                onOpenLink: (link) => opened = link,
                onCopyLink: (link) => copied = link,
              ),
            ),
          ),
        ),
      );
      final linkFinder = find.byType(LinkifiedText);
      final box = tester.getRect(linkFinder);
      // Lyen an kòmanse apre « ale »: peze nan mitan tèks la.
      final tapPoint = Offset(box.left + box.width * 0.45, box.center.dy);
      await tester.tapAt(tapPoint);
      await tester.pump();
      expect(opened?.host, 'example.com');

      await tester.longPressAt(tapPoint);
      await tester.pump();
      expect(copied?.uri.toString(), 'https://example.com/page');
      expect(bubbleLongPress, 0);
    });

    testWidgets('lyen sispèk: dialog ak vrè host la anvan ouvèti',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: LinkifiedText(
              text: 'https://xn--pypal-4ve.com/login',
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      );
      await tester.tap(find.byType(LinkifiedText));
      await tester.pumpAndSettle();
      expect(find.text('Lien suspect'), findsOneWidget);
      expect(
        find.textContaining('xn--pypal-4ve.com'),
        findsWidgets,
      );
      await tester.tap(find.text('Annuler'));
      await tester.pumpAndSettle();
      expect(find.text('Lien suspect'), findsNothing);
    });
  });

  group('Pwen 2 — kaptire ekran 1-1', () {
    test('debounce 5 segond', () {
      final debouncer = ScreenshotDebouncer();
      final t0 = DateTime(2026, 12, 23, 12);
      expect(debouncer.accept(t0), isTrue);
      expect(debouncer.accept(t0.add(const Duration(seconds: 2))), isFalse);
      expect(
        debouncer.accept(t0.add(const Duration(seconds: 4, milliseconds: 999))),
        isFalse,
      );
      expect(debouncer.accept(t0.add(const Duration(seconds: 5))), isTrue);
    });

    test('kondisyon: 1-1 debloke vizib sèlman', () {
      bool check({
        bool support = false,
        bool unlocked = true,
        bool loading = false,
        bool failed = false,
        bool routeCurrent = true,
        bool resumed = true,
        String? conversationId = 'a',
        bool blockedByMe = false,
      }) =>
          shouldSendScreenshotAlert(
            support: support,
            unlocked: unlocked,
            loading: loading,
            failed: failed,
            routeCurrent: routeCurrent,
            resumed: resumed,
            conversationId: conversationId,
            blockedByMe: blockedByMe,
          );
      expect(check(), isTrue);
      expect(check(support: true), isFalse);
      expect(check(unlocked: false), isFalse);
      expect(check(loading: true), isFalse);
      expect(check(failed: true), isFalse);
      expect(check(routeCurrent: false), isFalse);
      expect(check(resumed: false), isFalse);
      expect(check(conversationId: null), isFalse);
      expect(check(blockedByMe: true), isFalse);
    });

    test('aperçu screenshot la lokalize, san body brit', () {
      final summary = _summary(_msg(kind: screenshotMessageKind, body: ''));
      expect(chatPreview(summary), '📸 Capture d’écran');
    });

    test('screenshot pa monte unread (realtime + buildSummaries)', () {
      final shot = _msg(id: 's1', kind: screenshotMessageKind, body: '');
      final next = applyMessageToSummaries([_summary(null)], shot, 'me')!;
      expect(next.first.lastMessage!.kind, screenshotMessageKind);
      expect(next.first.unreadCount, 0);

      final summaries = buildSummaries(
        conversationRows: [
          {
            'id': 'a',
            'user_low': 'me',
            'user_high': 'other',
            'last_message_at': shot.createdAt.toUtc().toIso8601String(),
          }
        ],
        messageRows: [shot.toRow()],
        deletedForMeIds: const {},
        profilesById: const {
          'other': {'phone': '+5090000', 'photo_url': null}
        },
        myId: 'me',
      );
      expect(summaries.first.unreadCount, 0);
    });

    test('screenshot pa konte nan Kat Souvni lokal la', () {
      final memories = StreakLogic.countMemories([
        _msg(id: 't1').toRow(),
        _msg(id: 's1', kind: screenshotMessageKind, body: '').toRow(),
      ]);
      expect(memories.totalMessages, 1);
    });

    test('rechèch la pa jwenn pil sistèm lan', () {
      final found = searchChatMessages(
        [_msg(kind: screenshotMessageKind, body: 'capture')],
        'capture',
      );
      expect(found, isEmpty);
    });
  });

  group('Pwen 3 — biyometrik kòf la', () {
    test('toggle OFF pa defò, save/load lokal', () async {
      final dir = await Directory.systemTemp.createTemp('ken_vault_bio');
      addTearDown(() async {
        VaultBiometricStore.overrideDirectory = null;
        VaultBiometricStore.resetForTest();
        await dir.delete(recursive: true);
      });
      VaultBiometricStore.overrideDirectory = dir;
      VaultBiometricStore.resetForTest();
      expect(await VaultBiometricStore.load(), isFalse);
      await VaultBiometricStore.save(true);
      VaultBiometricStore.resetForTest();
      expect(await VaultBiometricStore.load(), isTrue);
      await VaultBiometricStore.save(false);
      VaultBiometricStore.resetForTest();
      expect(await VaultBiometricStore.load(), isFalse);
    });

    test('mapping disponiblite + anile = PIN fallback an silans', () {
      expect(biometricAvailabilityFromNative('available'),
          BiometricAvailability.available);
      expect(biometricAvailabilityFromNative('none_enrolled'),
          BiometricAvailability.noneEnrolled);
      expect(biometricAvailabilityFromNative('no_hardware'),
          BiometricAvailability.noHardware);
      expect(biometricAvailabilityFromNative(null),
          BiometricAvailability.unavailable);
      expect(biometricErrorIsCancel(13), isTrue); // bouton PIN
      expect(biometricErrorIsCancel(10), isTrue); // user canceled
      expect(biometricErrorIsCancel(7), isFalse); // lockout
    });
  });

  group('Android + SQL (fichye reyèl yo)', () {
    test('manifest: DETECT_SCREEN_CAPTURE + USE_BIOMETRIC + INTERNET', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android.permission.INTERNET'));
      expect(manifest, contains('android.permission.DETECT_SCREEN_CAPTURE'));
      expect(manifest, contains('android.permission.USE_BIOMETRIC'));
    });

    test('MainActivity: API34 callback, BiometricPrompt, FLAG_SECURE rete', () {
      final kotlin = File(
        'android/app/src/main/kotlin/com/kendy/ken_messenger/MainActivity.kt',
      ).readAsStringSync();
      expect(kotlin, contains('registerScreenCaptureCallback'));
      expect(kotlin, contains('Build.VERSION.SDK_INT < 34'));
      expect(kotlin, contains('BiometricPrompt.Builder'));
      expect(kotlin, contains('ken_messenger/screen_capture'));
      expect(kotlin, contains('ken_messenger/biometric'));
      // FLAG_SECURE vue unique/kòf la pa touche.
      expect(kotlin, contains('WindowManager.LayoutParams.FLAG_SECURE'));
    });

    test('SQL: messages_kind_check egzak, san modèl tèks, limit yo entak', () {
      final sql = File('sql-capture-ecran-v1.txt').readAsStringSync();
      expect(sql, contains("c.conname = 'messages_kind_check'"));
      expect(sql, isNot(contains("ilike '%kind%'")));
      expect(sql, contains("'screenshot'"));
      expect(sql, contains('ken_screenshot_mark_read'));
      expect(sql, contains('messages_video_max_15s'));
      expect(sql, contains('messages_voice_max_120s'));
      // Streak la eskli screenshot la eksplisitman.
      expect(sql, contains("'safe_alert', 'screenshot'"));
    });
  });
}
