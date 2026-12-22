import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/call_models.dart';

/// Vag 1 #11 Partage d’écran : eta pi, separasyon track
/// kamera/ekran, anilasyon Android, ak manifest la — san LiveKit
/// natif (vre capture la se tès telefòn sèlman ki ka pwouve l).
void main() {
  group('CallStateSnapshot screen share', () {
    test('idle has no sharing, copyWith toggles both sides', () {
      const idle = CallStateSnapshot.idle();
      expect(idle.localScreenSharing, isFalse);
      expect(idle.remoteScreenSharing, isFalse);

      final sharing = idle.copyWith(
        phase: CallPhase.connected,
        localScreenSharing: true,
        remoteScreenSharing: true,
      );
      expect(sharing.localScreenSharing, isTrue);
      expect(sharing.remoteScreenSharing, isTrue);

      // copyWith san nonmen yo kenbe eta a (chrono, mute, elatriye).
      final later = sharing.copyWith(duration: const Duration(seconds: 9));
      expect(later.localScreenSharing, isTrue);
      expect(later.remoteScreenSharing, isTrue);

      final stopped = later.copyWith(
        localScreenSharing: false,
        remoteScreenSharing: false,
      );
      expect(stopped.localScreenSharing, isFalse);
      expect(stopped.remoteScreenSharing, isFalse);
    });
  });

  group('CallLogic.selectVideoTracks', () {
    ({CallTrackSource source, bool muted, bool subscribed, String track}) pub(
      CallTrackSource source,
      String track, {
      bool muted = false,
      bool subscribed = true,
    }) =>
        (source: source, muted: muted, subscribed: subscribed, track: track);

    test('camera and screen stay separate, screen never replaces camera', () {
      final selection = CallLogic.selectVideoTracks<String>([
        pub(CallTrackSource.screenShareVideo, 'screen'),
        pub(CallTrackSource.camera, 'camera'),
      ]);
      expect(selection.camera, 'camera');
      expect(selection.screen, 'screen');
    });

    test('screen alone does not count as camera video', () {
      final selection = CallLogic.selectVideoTracks<String>([
        pub(CallTrackSource.screenShareVideo, 'screen'),
      ]);
      expect(selection.camera, isNull);
      expect(selection.screen, 'screen');
    });

    test('muted or unsubscribed tracks are ignored per source', () {
      final selection = CallLogic.selectVideoTracks<String>([
        pub(CallTrackSource.camera, 'cam-muted', muted: true),
        pub(CallTrackSource.screenShareVideo, 'scr-unsub', subscribed: false),
        pub(CallTrackSource.screenShareVideo, 'scr-ok'),
      ]);
      expect(selection.camera, isNull);
      expect(selection.screen, 'scr-ok');
    });

    test('audio and unknown sources never fill video slots', () {
      final selection = CallLogic.selectVideoTracks<String>([
        pub(CallTrackSource.microphone, 'mic'),
        pub(CallTrackSource.screenShareAudio, 'screen-audio'),
        pub(CallTrackSource.unknown, 'mystery'),
      ]);
      expect(selection.camera, isNull);
      expect(selection.screen, isNull);
    });

    test('first valid track of each source wins', () {
      final selection = CallLogic.selectVideoTracks<String>([
        pub(CallTrackSource.camera, 'cam-1'),
        pub(CallTrackSource.camera, 'cam-2'),
        pub(CallTrackSource.screenShareVideo, 'scr-1'),
        pub(CallTrackSource.screenShareVideo, 'scr-2'),
      ]);
      expect(selection.camera, 'cam-1');
      expect(selection.screen, 'scr-1');
    });
  });

  group('CallLogic.isScreenShareCancelledError', () {
    test('Android MediaProjection refusal is a silent cancel', () {
      expect(
        CallLogic.isScreenShareCancelledError(
          "Unable to getDisplayMedia: User didn't give permission "
          'to capture the screen.',
        ),
        isTrue,
      );
      expect(
        CallLogic.isScreenShareCancelledError(
          'PlatformException(screenRequestPermissions, denied)',
        ),
        isTrue,
      );
      expect(
        CallLogic.isScreenShareCancelledError('DOMException, NotAllowedError'),
        isTrue,
      );
    });

    test('real failures are not cancels', () {
      expect(
        CallLogic.isScreenShareCancelledError(
          StateError('screen share foreground service refused'),
        ),
        isFalse,
      );
      expect(
        CallLogic.isScreenShareCancelledError(Exception('network lost')),
        isFalse,
      );
      expect(CallLogic.isScreenShareCancelledError(null), isFalse);
    });
  });

  group('Android 14+ start order (Build #100 crash regression)', () {
    test('consent first, foreground service second, track third', () {
      final source = File('lib/call_service.dart').readAsStringSync();
      final consent = source.indexOf('requestCapturePermission');
      final service = source.indexOf("invokeMethod<bool>('start')");
      final track = source.indexOf('lp.setScreenShareEnabled(');
      expect(consent, greaterThanOrEqualTo(0));
      expect(service, greaterThan(consent));
      expect(track, greaterThan(service));
    });

    test('service never crashes the app on SecurityException', () {
      final service = File(
        'android/app/src/main/kotlin/com/kendy/ken_messenger/'
        'ScreenShareService.kt',
      ).readAsStringSync();
      expect(service, contains('catch (e: SecurityException)'));
    });
  });

  group('Android manifest screen share', () {
    test('mediaProjection FGS declared, INTERNET kept', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('android.permission.INTERNET'));
      expect(
        manifest,
        contains('android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION'),
      );
      expect(manifest, contains('.ScreenShareService'));
      expect(
        manifest,
        contains('android:foregroundServiceType="mediaProjection"'),
      );
      // Sèvis pataj la pa ekspòte.
      final serviceBlock = RegExp(
        r'<service\s+android:name="\.ScreenShareService"[^>]*>',
      ).firstMatch(manifest);
      expect(serviceBlock, isNotNull);
      expect(serviceBlock!.group(0), contains('android:exported="false"'));
    });
  });
}
