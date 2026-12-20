import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'game_service.dart';

/// Son + vibrasyon tout jwèt yo: chak jwèt gen pwòp ti son dous
/// pwofesyonèl li (klik sistèm + vibrasyon selon fòs aksyon an),
/// paramèt Son/Vibrasyon pou koupe yo si moun lan vle, san
/// deranje. Chwa a pataje ant tout jwèt yo pandan sesyon an;
/// okenn done jwèt pa rete local, tout eta sou sèvè a.
class GameFx {
  GameFx._();

  static final ValueNotifier<bool> sound = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> vibrate = ValueNotifier<bool>(true);

  static AudioPlayer? _player;
  static Future<void> _soundQueue = Future<void>.value();
  static final Map<int, Uint8List> _tones = {};

  /// Ton sentetize a (WAV an memwa, okenn fichye): [strength] 1 =
  /// ti touche dous, 2 = aksyon, 3 = gwo moman. Frekans lan monte
  /// ak fòs la, volim lan rete dous.
  static Uint8List toneBytes(int strength) {
    return _tones.putIfAbsent(strength, () {
      const rate = 22050;
      final freq = strength >= 3
          ? 1180.0
          : strength == 2
              ? 880.0
              : 660.0;
      final ms = strength >= 3 ? 220 : 130;
      final count = rate * ms ~/ 1000;
      final dataSize = count * 2;
      final buffer = ByteData(44 + dataSize);
      void ascii(int offset, String text) {
        for (var i = 0; i < text.length; i++) {
          buffer.setUint8(offset + i, text.codeUnitAt(i));
        }
      }

      ascii(0, 'RIFF');
      buffer.setUint32(4, 36 + dataSize, Endian.little);
      ascii(8, 'WAVE');
      ascii(12, 'fmt ');
      buffer.setUint32(16, 16, Endian.little);
      buffer.setUint16(20, 1, Endian.little);
      buffer.setUint16(22, 1, Endian.little);
      buffer.setUint32(24, rate, Endian.little);
      buffer.setUint32(28, rate * 2, Endian.little);
      buffer.setUint16(32, 2, Endian.little);
      buffer.setUint16(34, 16, Endian.little);
      ascii(36, 'data');
      buffer.setUint32(40, dataSize, Endian.little);
      for (var i = 0; i < count; i++) {
        final t = i / rate;
        // Anvlòp dous: monte vit, desann dousman, pa gen klik rèd.
        final envelope = math.min(1.0, i / (rate * 0.012)) *
            math.pow(1 - i / count, 1.6);
        final sample =
            (math.sin(2 * math.pi * freq * t) * 0.42 * envelope * 32767)
                .round()
                .clamp(-32768, 32767);
        buffer.setInt16(44 + i * 2, sample, Endian.little);
      }
      return buffer.buffer.asUint8List();
    });
  }

  /// [strength] 1 = ti touche dous, 2 = aksyon, 3 = gwo moman
  /// (kawòt +10, kouto kont kouto, viktwa).
  ///
  /// Son an se yon ton reyèl (audioplayers), pa klik sistèm lan:
  /// klik sistèm lan silans sou anpil telefòn lè son touche yo
  /// koupe nan paramèt telefòn lan (Kendy te wè opsyon yo sèlman,
  /// okenn son). Vibrasyon an dous epi kout, pa twò fò.
  static void play({int strength = 1}) {
    if (sound.value) {
      // Verrou: de tape rapid pa melanje stop/play sou menm
      // player a; son yo pase youn apre lòt, san erè eta.
      _soundQueue = _soundQueue.then((_) async {
        try {
          final player = _player ??= AudioPlayer();
          await player.stop();
          await player.setVolume(0.55);
          await player.play(BytesSource(toneBytes(strength)));
        } catch (_) {
          // Son an pa janm bloke jwèt la.
        }
      });
      unawaited(_soundQueue);
    }
    if (!vibrate.value) return;
    if (strength >= 3) {
      HapticFeedback.mediumImpact();
    } else if (strength == 2) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.selectionClick();
    }
  }
}

/// De ti bouton Son / Vibrasyon, diskrè, pou koupe yo.
class GameFxToggles extends StatelessWidget {
  const GameFxToggles({super.key, this.dark = false});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    Widget toggle(
      IconData onIcon,
      IconData offIcon,
      String label,
      ValueNotifier<bool> notifier,
    ) {
      return ValueListenableBuilder<bool>(
        valueListenable: notifier,
        builder: (context, value, _) => Semantics(
          button: true,
          selected: value,
          label: label,
          child: InkWell(
            onTap: () {
              notifier.value = !value;
              if (notifier.value) GameFx.play();
            },
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: fg.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: fg.withValues(alpha: 0.10)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(value ? onIcon : offIcon,
                      size: 17,
                      color: value ? const Color(0xFF2F7CF6) : fg),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      color: fg,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        toggle(Icons.volume_up_rounded, Icons.volume_off_rounded,
            t('knifeSound'), GameFx.sound),
        const SizedBox(width: 8),
        toggle(Icons.vibration_rounded, Icons.phone_android_rounded,
            t('knifeVibration'), GameFx.vibrate),
      ],
    );
  }
}

/// Foto advèsè a an dirèk nan paj jwèt yo (vag 3): si advèsè a
/// chanje foto pandan pati a, nouvo foto a parèt enstantaneman
/// san restart, san refresh. [fallback] se foto yo te pase nan
/// ouvèti paj la; li rete si okenn evènman poko rive.
String? liveOtherPhotoUrl(
  Map<String, dynamic>? row,
  GameSession session,
  String? fallback, {
  String? myId,
}) {
  if (row == null) return fallback;
  final id = row['id']?.toString();
  if (id == null || id.isEmpty) return fallback;
  final mine = myId ?? AuthService.instance.currentUser?.id;
  final otherId = session.inviterId == mine
      ? session.inviteeId
      : session.inviteeId == mine
          ? session.inviterId
          : null;
  if (otherId == null || id != otherId) return fallback;
  final photo = row['photo_url']?.toString();
  return (photo != null && photo.isNotEmpty) ? photo : fallback;
}

class LiveGamePhotoBuilder extends StatelessWidget {
  const LiveGamePhotoBuilder({
    super.key,
    required this.session,
    required this.fallbackUrl,
    required this.builder,
  });

  final GameSession session;
  final String? fallbackUrl;
  final Widget Function(String? photoUrl) builder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthService.instance.profileUpdateNotifier,
      builder: (context, row, _) =>
          builder(liveOtherPhotoUrl(row, session, fallbackUrl)),
    );
  }
}
