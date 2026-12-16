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

    test('buildIceRow serializes Supabase ICE payload', () {
      final row = CallLogic.buildIceRow(
        callId: 'call-1',
        senderId: 'user-1',
        candidate: 'candidate:1 1 UDP 123 1.2.3.4 5000 typ host',
        sdpMid: '0',
        sdpMLineIndex: 0,
      );
      expect(row['call_id'], 'call-1');
      expect(row['sender_id'], 'user-1');
      expect(row['sdp_mid'], '0');
      expect(row['sdp_mline_index'], 0);
    });

    test('asStringMap safely converts nested dynamic maps from Realtime', () {
      final raw = <dynamic, dynamic>{'sdp': 'v=0...', 'type': 'answer'};
      final converted = CallLogic.asStringMap(raw);
      expect(converted, isNotNull);
      expect(converted!['sdp'], 'v=0...');
      expect(converted['type'], 'answer');
      expect(CallLogic.asStringMap(null), isNull);
      expect(CallLogic.asStringMap('invalid'), isNull);
    });

    test('parseInt handles int, num, String and null safely', () {
      expect(CallLogic.parseInt(0), 0);
      expect(CallLogic.parseInt(1.0), 1);
      expect(CallLogic.parseInt(' 2 '), 2);
      expect(CallLogic.parseInt(null), isNull);
      expect(CallLogic.parseInt('abc'), isNull);
    });

    test('parseIceServersPayload supports Map, List, JSON string and empty', () {
      expect(CallLogic.parseIceServersPayload(null), isEmpty);
      expect(CallLogic.parseIceServersPayload(''), isEmpty);
      expect(CallLogic.parseIceServersPayload('invalid-json'), isEmpty);

      final fromMap = CallLogic.parseIceServersPayload({
        'iceServers': [
          {'urls': 'turn:turn.example.com:3478', 'username': 'u', 'credential': 'p'},
          {'invalid': true},
        ],
      });
      expect(fromMap.length, 1);
      expect(fromMap.first['urls'], 'turn:turn.example.com:3478');

      final fromJson = CallLogic.parseIceServersPayload(
        '{"iceServers":[{"urls":["stun:a:3478","turn:a:3478"]}]}',
      );
      expect(fromJson.length, 1);
      expect(fromJson.first['urls'], ['stun:a:3478', 'turn:a:3478']);
    });

    test('buildRtcConfiguration configures bundle/mux and merges TURN servers', () {
      final cfg = CallLogic.buildRtcConfiguration();
      expect(cfg['bundlePolicy'], 'max-bundle');
      expect(cfg['rtcpMuxPolicy'], 'require');
      expect(CallLogic.iceRestartDelay.inSeconds, greaterThanOrEqualTo(5));
      expect(CallLogic.connectingTimeout.inSeconds, greaterThan(15));
    });

    test('buildRtcConfiguration merges extra TURN servers cleanly', () {
      final base = CallLogic.buildRtcConfiguration();
      expect(
        (base['iceServers'] as List).length,
        CallLogic.defaultStunServers.length,
      );
      expect(base['sdpSemantics'], 'unified-plan');
      expect(base['iceCandidatePoolSize'], 4);

      final withTurn = CallLogic.buildRtcConfiguration(
        extraIceServers: const [
          {
            'urls': 'turn:turn.example.com:3478',
            'username': 'u',
            'credential': 'p',
          },
        ],
      );
      expect(
        (withTurn['iceServers'] as List).length,
        CallLogic.defaultStunServers.length + 1,
      );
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
  });
}
