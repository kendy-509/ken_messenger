import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ken_messenger/call_models.dart';
import 'package:ken_messenger/call_tone_player.dart';

void main() {
  group('CallLogic', () {
    test('formatDuration formats mm:ss and hh:mm:ss cleanly', () {
      expect(CallLogic.formatDuration(Duration.zero), '00:00');
      expect(CallLogic.formatDuration(const Duration(seconds: 7)), '00:07');
      expect(
        CallLogic.formatDuration(const Duration(minutes: 4, seconds: 32)),
        '04:32',
      );
      expect(
        CallLogic.formatDuration(
          const Duration(hours: 1, minutes: 2, seconds: 5),
        ),
        '01:02:05',
      );
      expect(CallLogic.formatDuration(const Duration(seconds: -5)), '00:00');
    });

    test('isSelfCall prevents calling own account', () {
      expect(CallLogic.isSelfCall('abc', 'abc'), isTrue);
      expect(CallLogic.isSelfCall(' abc ', 'abc'), isTrue);
      expect(CallLogic.isSelfCall('abc', 'def'), isFalse);
      expect(CallLogic.isSelfCall('', ''), isFalse);
      expect(CallLogic.isSelfCall(null, 'abc'), isFalse);
    });

    test('isTerminalStatus identifies terminal call states', () {
      expect(CallLogic.isTerminalStatus('declined'), isTrue);
      expect(CallLogic.isTerminalStatus('busy'), isTrue);
      expect(CallLogic.isTerminalStatus('missed'), isTrue);
      expect(CallLogic.isTerminalStatus('ended'), isTrue);
      expect(CallLogic.isTerminalStatus('failed'), isTrue);
      expect(CallLogic.isTerminalStatus('ringing'), isFalse);
      expect(CallLogic.isTerminalStatus('accepted'), isFalse);
      expect(CallLogic.isTerminalStatus(null), isFalse);
    });

    test('endReasonFromStatus maps honest reasons for caller and callee', () {
      expect(
        CallLogic.endReasonFromStatus(
          'declined',
          wasConnected: false,
          isIncoming: false,
        ),
        CallEndReason.declined,
      );
      expect(
        CallLogic.endReasonFromStatus(
          'busy',
          wasConnected: false,
          isIncoming: false,
        ),
        CallEndReason.busy,
      );
      expect(
        CallLogic.endReasonFromStatus(
          'missed',
          wasConnected: false,
          isIncoming: false,
        ),
        CallEndReason.noAnswer,
      );
      expect(
        CallLogic.endReasonFromStatus(
          'missed',
          wasConnected: false,
          isIncoming: true,
        ),
        CallEndReason.missed,
      );
      expect(
        CallLogic.endReasonFromStatus(
          'ended',
          wasConnected: true,
          isIncoming: true,
        ),
        CallEndReason.hangup,
      );
      expect(
        CallLogic.endReasonFromStatus(
          'failed',
          wasConnected: true,
          isIncoming: false,
        ),
        CallEndReason.connectionLost,
      );
    });

    test('isStaleRing ignores old ringing rows', () {
      final now = DateTime.utc(2026, 12, 15, 12, 0, 0);
      expect(
        CallLogic.isStaleRing(
          now.subtract(const Duration(seconds: 10)),
          now: now,
        ),
        isFalse,
      );
      expect(
        CallLogic.isStaleRing(
          now.subtract(const Duration(seconds: 65)),
          now: now,
        ),
        isTrue,
      );
    });

    test('asStringMap safely converts nested dynamic maps from Realtime', () {
      final raw = <dynamic, dynamic>{'status': 'accepted', 'ended_by': 'u-1'};
      final converted = CallLogic.asStringMap(raw);
      expect(converted, isNotNull);
      expect(converted!['status'], 'accepted');
      expect(converted['ended_by'], 'u-1');
      expect(CallLogic.asStringMap(null), isNull);
      expect(CallLogic.asStringMap('invalid'), isNull);
    });

    test('liveKitRoomName uses call id directly', () {
      expect(CallLogic.liveKitRoomName(' call-uuid-123 '), 'call-uuid-123');
    });

    test('normalizeLiveKitUrl converts https/http/bare host to wss/ws', () {
      expect(
        CallLogic.normalizeLiveKitUrl('https://demo.livekit.cloud/'),
        'wss://demo.livekit.cloud',
      );
      expect(
        CallLogic.normalizeLiveKitUrl('http://localhost:7880/'),
        'ws://localhost:7880',
      );
      expect(
        CallLogic.normalizeLiveKitUrl('wss://demo.livekit.cloud/'),
        'wss://demo.livekit.cloud',
      );
      expect(
        CallLogic.normalizeLiveKitUrl('demo.livekit.cloud'),
        'wss://demo.livekit.cloud',
      );
      expect(CallLogic.normalizeLiveKitUrl('   '), '');
    });

    test('parseLiveKitTokenResponse parses Map, JSON string and rejects invalid', () {
      expect(CallLogic.parseLiveKitTokenResponse(null), isNull);
      expect(CallLogic.parseLiveKitTokenResponse(''), isNull);
      expect(CallLogic.parseLiveKitTokenResponse('invalid-json'), isNull);
      expect(
        CallLogic.parseLiveKitTokenResponse({'url': 'wss://a.livekit.cloud'}),
        isNull,
      );
      expect(
        CallLogic.parseLiveKitTokenResponse({'token': 'jwt-only'}),
        isNull,
      );

      final fromMap = CallLogic.parseLiveKitTokenResponse({
        'url': 'https://ken.livekit.cloud/',
        'token': 'eyJhbGciOiJIUzI1NiJ9.test.sig',
        'room': 'call-1',
      });
      expect(fromMap, isNotNull);
      expect(fromMap!.url, 'wss://ken.livekit.cloud');
      expect(fromMap.token, 'eyJhbGciOiJIUzI1NiJ9.test.sig');
      expect(fromMap.room, 'call-1');

      final fromJson = CallLogic.parseLiveKitTokenResponse(
        '{"url":"wss://ken.livekit.cloud","token":"tok-2"}',
      );
      expect(fromJson, isNotNull);
      expect(fromJson!.url, 'wss://ken.livekit.cloud');
      expect(fromJson.token, 'tok-2');
      expect(fromJson.room, isNull);
    });

    test('isLiveKitCallConnected starts timer only when remote participant is present', () {
      expect(
        CallLogic.isLiveKitCallConnected(
          roomConnected: false,
          hasRemoteParticipant: false,
        ),
        isFalse,
      );
      expect(
        CallLogic.isLiveKitCallConnected(
          roomConnected: true,
          hasRemoteParticipant: false,
        ),
        isFalse,
      );
      expect(
        CallLogic.isLiveKitCallConnected(
          roomConnected: false,
          hasRemoteParticipant: true,
        ),
        isFalse,
      );
      expect(
        CallLogic.isLiveKitCallConnected(
          roomConnected: true,
          hasRemoteParticipant: true,
        ),
        isTrue,
      );
      expect(CallLogic.connectingTimeout.inSeconds, greaterThan(15));
      expect(CallLogic.reconnectGrace.inSeconds, greaterThanOrEqualTo(10));
    });
  });

  group('CallAudioConfig (pwen 5 son)', () {
    test('AEC/NS/AGC + DTX/RED aktive, speech 24-32 kbps', () {
      expect(CallAudioConfig.echoCancellation, isTrue);
      expect(CallAudioConfig.noiseSuppression, isTrue);
      expect(CallAudioConfig.autoGainControl, isTrue);
      expect(CallAudioConfig.dtx, isTrue);
      expect(CallAudioConfig.red, isTrue);
      expect(CallAudioConfig.speechBitrate, inInclusiveRange(24000, 32000));
    });

    test('adaptiveStream + dynacast rete aktive', () {
      expect(CallAudioConfig.adaptiveStream, isTrue);
      expect(CallAudioConfig.dynacast, isTrue);
    });
  });

  group('CallToneSynthesizer', () {
    test('builds valid RIFF/WAVE PCM16 ringtone and dialtone buffers', () {
      final ringtone = CallToneSynthesizer.buildRingtoneWav();
      final dialtone = CallToneSynthesizer.buildDialtoneWav();
      expect(ringtone.length, greaterThan(44));
      expect(dialtone.length, greaterThan(44));
      expect(String.fromCharCodes(ringtone.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(ringtone.sublist(8, 12)), 'WAVE');
      expect(String.fromCharCodes(dialtone.sublist(0, 4)), 'RIFF');
      expect(String.fromCharCodes(dialtone.sublist(8, 12)), 'WAVE');
      final ringHeader = ByteData.sublistView(ringtone, 0, 44);
      expect(ringHeader.getUint16(20, Endian.little), 1); // PCM
      expect(ringHeader.getUint16(22, Endian.little), 1); // Mono
      expect(
        ringHeader.getUint32(24, Endian.little),
        CallToneSynthesizer.sampleRate,
      );
    });

    test('ringback sortant audible: pic PCM fò, pa silans', () {
      final dialtone = CallToneSynthesizer.buildDialtoneWav();
      final data = ByteData.sublistView(dialtone, 44);
      var peak = 0;
      for (var i = 0; i + 1 < data.lengthInBytes; i += 2) {
        final v = data.getInt16(i, Endian.little).abs();
        if (v > peak) peak = v;
      }
      // Ansyen anplitid la te ~0.22 (twò fèb, Kendy pa t tande anyen).
      expect(peak, greaterThan(12000));
    });
  });
}
