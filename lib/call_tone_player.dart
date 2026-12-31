import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Générateur pur Dart de sonneries PCM 16-bit (WAV) pour Ken Messenger.
/// Aucun fichier audio binaire requis, testable sans plugin natif.
class CallToneSynthesizer {
  CallToneSynthesizer._();

  static const int sampleRate = 22050;

  /// Sonnerie entrante Ken Messenger : double carillon harmonique doux (2,4 s).
  static Uint8List buildRingtoneWav() {
    const durationSec = 2.4;
    final totalSamples = (sampleRate * durationSec).round();
    final samples = Int16List(totalSamples);

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      double amp = 0.0;

      // Premier motif : 0.00s -> 0.55s (Do5 + Mi5 + Sol5)
      if (t >= 0.0 && t < 0.55) {
        final local = t;
        final env = _envelope(local, 0.55, 0.02, 0.14);
        amp = env *
            (0.45 * math.sin(2 * math.pi * 523.25 * t) +
                0.32 * math.sin(2 * math.pi * 659.25 * t) +
                0.23 * math.sin(2 * math.pi * 783.99 * t));
      }
      // Deuxième motif : 0.65s -> 1.30s (Mi5 + Sol5 + Si5)
      else if (t >= 0.65 && t < 1.30) {
        final local = t - 0.65;
        final env = _envelope(local, 0.65, 0.02, 0.18);
        amp = env *
            (0.42 * math.sin(2 * math.pi * 659.25 * t) +
                0.33 * math.sin(2 * math.pi * 783.99 * t) +
                0.25 * math.sin(2 * math.pi * 987.77 * t));
      }

      samples[i] = (amp * 0.42 * 32767).round().clamp(-32767, 32767);
    }

    return _encodeWavPcm16(samples, sampleRate);
  }

  /// Tonalité de retour d'appel côté appelant : 440Hz + 480Hz (0,9s / 3,0s).
  static Uint8List buildDialtoneWav() {
    const durationSec = 3.0;
    final totalSamples = (sampleRate * durationSec).round();
    final samples = Int16List(totalSamples);

    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      double amp = 0.0;
      if (t >= 0.0 && t < 0.90) {
        final env = _envelope(t, 0.90, 0.025, 0.06);
        amp = env *
            (0.5 * math.sin(2 * math.pi * 440.0 * t) +
                0.5 * math.sin(2 * math.pi * 480.0 * t));
      }
      samples[i] = (amp * 0.55 * 32767).round().clamp(-32767, 32767);
    }

    return _encodeWavPcm16(samples, sampleRate);
  }

  /// Frekans DTMF estanda (ranje × kolòn) pou chak touche.
  static const Map<String, (double, double)> dtmfFrequencies = {
    '1': (697, 1209),
    '2': (697, 1336),
    '3': (697, 1477),
    '4': (770, 1209),
    '5': (770, 1336),
    '6': (770, 1477),
    '7': (852, 1209),
    '8': (852, 1336),
    '9': (852, 1477),
    '*': (941, 1209),
    '0': (941, 1336),
    '#': (941, 1477),
  };

  /// Ti son DTMF 120 ms pou konpoze nimewo: 2 frekans estanda,
  /// san asset, san nouvo package (menm sentetizè PCM la).
  static Uint8List buildDtmfWav(String key) {
    final freq = dtmfFrequencies[key] ?? dtmfFrequencies['0']!;
    const durationSec = 0.12;
    final totalSamples = (sampleRate * durationSec).round();
    final samples = Int16List(totalSamples);
    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      final env = _envelope(t, durationSec, 0.008, 0.03);
      final amp = env *
          0.5 *
          (math.sin(2 * math.pi * freq.$1 * t) +
              math.sin(2 * math.pi * freq.$2 * t));
      samples[i] = (amp * 0.5 * 32767).round().clamp(-32767, 32767);
    }
    return _encodeWavPcm16(samples, sampleRate);
  }

  /// Son anvoi mesaj « tok » inik 15% la (frape klè dous),
  /// mezire sou fichye referans
  /// 1-Tok-15-Frape-Kle-Dous.mp3: yon sèl nòt ~850 Hz,
  /// 90 ms, desann eksponansyèl (tau ~24 ms), pik -23,8 dB.
  /// Sentetizè a repwodui l egzakteman: pik 0,12 × volim
  /// player a 0,55 = 0,066 (~pik fichye a 0,065). San asset,
  /// san nouvo package.
  static Uint8List buildSendPopWav() {
    const durationSec = 0.09;
    const freq = 850.0;
    const tau = 0.024;
    final totalSamples = (sampleRate * durationSec).round();
    final samples = Int16List(totalSamples);
    for (var i = 0; i < totalSamples; i++) {
      final t = i / sampleRate;
      // Ti atak 2 ms pou frape a klè san klik.
      final attack = t < 0.002 ? t / 0.002 : 1.0;
      final env = attack * math.exp(-t / tau);
      final amp = env * math.sin(2 * math.pi * freq * t);
      samples[i] = (amp * 0.12 * 32767).round().clamp(-32767, 32767);
    }
    return _encodeWavPcm16(samples, sampleRate);
  }

  static double _envelope(
    double t,
    double total,
    double attack,
    double release,
  ) {
    if (t < 0 || t > total) return 0.0;
    if (t < attack) return t / attack;
    if (t > total - release) return math.max(0.0, (total - t) / release);
    return 1.0;
  }

  static Uint8List _encodeWavPcm16(Int16List samples, int rate) {
    final dataSize = samples.length * 2;
    final buffer = ByteData(44 + dataSize);

    // En-tête RIFF / WAVE
    buffer.setUint8(0, 0x52); // R
    buffer.setUint8(1, 0x49); // I
    buffer.setUint8(2, 0x46); // F
    buffer.setUint8(3, 0x46); // F
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    buffer.setUint8(8, 0x57); // W
    buffer.setUint8(9, 0x41); // A
    buffer.setUint8(10, 0x56); // V
    buffer.setUint8(11, 0x45); // E

    // Subchunk fmt
    buffer.setUint8(12, 0x66); // f
    buffer.setUint8(13, 0x6D); // m
    buffer.setUint8(14, 0x74); // t
    buffer.setUint8(15, 0x20); // ' '
    buffer.setUint32(16, 16, Endian.little); // PCM
    buffer.setUint16(20, 1, Endian.little); // AudioFormat = 1
    buffer.setUint16(22, 1, Endian.little); // Mono
    buffer.setUint32(24, rate, Endian.little);
    buffer.setUint32(28, rate * 2, Endian.little); // ByteRate
    buffer.setUint16(32, 2, Endian.little); // BlockAlign
    buffer.setUint16(34, 16, Endian.little); // BitsPerSample

    // Subchunk data
    buffer.setUint8(36, 0x64); // d
    buffer.setUint8(37, 0x61); // a
    buffer.setUint8(38, 0x74); // t
    buffer.setUint8(39, 0x61); // a
    buffer.setUint32(40, dataSize, Endian.little);

    for (var i = 0; i < samples.length; i++) {
      buffer.setInt16(44 + i * 2, samples[i], Endian.little);
    }

    return buffer.buffer.asUint8List();
  }
}

/// Lecteur dédié pour sonnerie d'appel entrant + tonalité d'appel sortant.
/// Un jeton de génération [_token] empêche toute lecture tardive après [stop].
class CallTonePlayer {
  CallTonePlayer._();
  static final CallTonePlayer instance = CallTonePlayer._();

  final AudioPlayer _player = AudioPlayer();
  late final Uint8List _ringtoneBytes = CallToneSynthesizer.buildRingtoneWav();
  late final Uint8List _dialtoneBytes = CallToneSynthesizer.buildDialtoneWav();
  Timer? _vibrationTimer;
  int _token = 0;

  Future<void> startRingtone() async {
    final token = ++_token;
    await _stopInternal();
    if (token != _token) return;

    try {
      await _player.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: true,
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType.notificationRingtone,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
        ),
      );
    } catch (_) {}

    if (token != _token) {
      await _stopInternal();
      return;
    }
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      if (token != _token) {
        await _stopInternal();
        return;
      }
      await _player.setVolume(1.0);
      if (token != _token) {
        await _stopInternal();
        return;
      }
      await _player.play(BytesSource(_ringtoneBytes));
    } catch (_) {}

    if (token != _token) {
      await _stopInternal();
      return;
    }

    _startVibrationLoop(token);
  }

  Future<void> startDialtone({bool speakerOn = false}) async {
    final token = ++_token;
    await _stopInternal();
    if (token != _token) return;

    try {
      // Ringback audible : le flux "signalling" est muet/très faible sur
      // beaucoup de téléphones. Avant le décrochage, la room LiveKit n'est
      // pas encore connectée : on peut prendre le focus transitoire, et
      // stop() le libère dès la réponse/refus/raccrochage.
      await _player.setAudioContext(
        AudioContext(
          android: AudioContextAndroid(
            isSpeakerphoneOn: speakerOn,
            stayAwake: true,
            contentType: speakerOn
                ? AndroidContentType.sonification
                : AndroidContentType.speech,
            usageType: speakerOn
                ? AndroidUsageType.media
                : AndroidUsageType.voiceCommunication,
            audioFocus: AndroidAudioFocus.gainTransient,
          ),
        ),
      );
    } catch (_) {}

    if (token != _token) {
      await _stopInternal();
      return;
    }
    try {
      await _player.setReleaseMode(ReleaseMode.loop);
      if (token != _token) {
        await _stopInternal();
        return;
      }
      await _player.setVolume(1.0);
      if (token != _token) {
        await _stopInternal();
        return;
      }
      await _player.play(BytesSource(_dialtoneBytes));
    } catch (_) {}

    if (token != _token) {
      await _stopInternal();
    }
  }

  void _startVibrationLoop(int token) {
    _vibrationTimer?.cancel();
    HapticFeedback.vibrate();
    _vibrationTimer = Timer.periodic(const Duration(milliseconds: 1400), (_) {
      if (token != _token) {
        _vibrationTimer?.cancel();
        _vibrationTimer = null;
        return;
      }
      HapticFeedback.vibrate();
    });
  }

  Future<void> stop() async {
    _token++;
    await _stopInternal();
  }

  Future<void> _stopInternal() async {
    _vibrationTimer?.cancel();
    _vibrationTimer = null;
    try {
      await _player.stop();
    } catch (_) {}
    // Libère explicitement l'AudioFocus Android avant la prise de main WebRTC.
    try {
      await _player.release();
    } catch (_) {}
  }

  Future<void> dispose() async {
    await stop();
    try {
      await _player.dispose();
    } catch (_) {}
  }
}


/// Son touche konpozisyon nimewo (DTMF lejè): yon sèl player
/// apa, kach WAV pa touche, volim dous. Li pa manyen lojik
/// apèl/sonri jele a (CallTonePlayer rete jan l ye a).
class DtmfTonePlayer {
  DtmfTonePlayer._();
  static final DtmfTonePlayer instance = DtmfTonePlayer._();

  final AudioPlayer _player = AudioPlayer();
  final Map<String, Uint8List> _cache = {};
  bool _configured = false;

  Future<void> playKey(String key) async {
    final normalized = key == '+' ? '0' : key;
    if (!CallToneSynthesizer.dtmfFrequencies.containsKey(normalized)) {
      return;
    }
    try {
      if (!_configured) {
        _configured = true;
        await _player.setAudioContext(
          AudioContext(
            android: AudioContextAndroid(
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.assistanceSonification,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
          ),
        );
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.setVolume(0.55);
      }
      final bytes = _cache.putIfAbsent(
        normalized,
        () => CallToneSynthesizer.buildDtmfWav(normalized),
      );
      await _player.stop();
      await _player.play(BytesSource(bytes));
    } catch (_) {
      // Son an pa janm bloke konpozisyon nimewo a.
    }
  }

  Uint8List? _sendPopBytes;

  /// Ti son dous lè mesaj la pati epi tik la parèt. Menm
  /// kanal sonification an: mòd silansye telefòn lan respekte,
  /// volim ba pou l pa deranje.
  Future<void> playSendPop() async {
    try {
      if (!_configured) {
        _configured = true;
        await _player.setAudioContext(
          AudioContext(
            android: AudioContextAndroid(
              contentType: AndroidContentType.sonification,
              usageType: AndroidUsageType.assistanceSonification,
              audioFocus: AndroidAudioFocus.gainTransientMayDuck,
            ),
          ),
        );
        await _player.setReleaseMode(ReleaseMode.stop);
        await _player.setVolume(0.55);
      }
      _sendPopBytes ??= CallToneSynthesizer.buildSendPopWav();
      await _player.stop();
      await _player.play(BytesSource(_sendPopBytes!));
    } catch (_) {
      // Son an pa janm bloke anvoi mesaj la.
    }
  }
}
