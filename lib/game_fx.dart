import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';

/// Son + vibrasyon tout jwèt yo: chak jwèt gen pwòp ti son dous
/// pwofesyonèl li (klik sistèm + vibrasyon selon fòs aksyon an),
/// paramèt Son/Vibrasyon pou koupe yo si moun lan vle, san
/// deranje. Chwa a pataje ant tout jwèt yo pandan sesyon an;
/// okenn done jwèt pa rete local, tout eta sou sèvè a.
class GameFx {
  GameFx._();

  static final ValueNotifier<bool> sound = ValueNotifier<bool>(true);
  static final ValueNotifier<bool> vibrate = ValueNotifier<bool>(true);

  /// [strength] 1 = ti touche dous, 2 = aksyon, 3 = gwo moman
  /// (kawòt +10, kouto kont kouto, viktwa).
  static void play({int strength = 1}) {
    if (sound.value) SystemSound.play(SystemSoundType.click);
    if (!vibrate.value) return;
    // Dous epi kout, pa twò fò: okenn gwo sekous.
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
