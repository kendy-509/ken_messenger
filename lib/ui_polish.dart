import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'vag4_service.dart';

/// Ti motion pataje pou ekran Jwèt / Pwofil / Kontak yo sèlman:
/// GPU transform + opacity, 200–240 ms, epi li koupe nèt lè
/// sistèm lan mande disableAnimations oswa mòd Rezo fèb la louvri.
bool kenMotionEnabled(BuildContext context) =>
    !MediaQuery.disableAnimationsOf(context) &&
    !WeakNetworkService.instance.enabled.value;

Duration kenMotionDuration(BuildContext context, [int milliseconds = 220]) =>
    kenMotionEnabled(context)
        ? Duration(milliseconds: milliseconds)
        : Duration.zero;

/// Palèt pataje a (Vag 1, Pwen 2): fon ekran an swiv chwa
/// tèm lan. OLED = nwa pi 0xFF000000 (pixel AMOLED etenn),
/// Sombre = menm gri 0xFF0B0B0D la jan l te ye a (zewo
/// chanjman pou itilizatè Sombre yo), Clair = 0xFFF6F6F8.
Color kenScaffoldBg(bool dark) {
  if (!dark) return const Color(0xFFF6F6F8);
  return AppSettings.instance.choice.value == ThemeChoice.oled
      ? const Color(0xFF000000)
      : const Color(0xFF0B0B0D);
}

/// Kat yo: OLED 0xFF0A0A0A, Sombre 0xFF17171B jan l te ye a,
/// Clair blan.
Color kenCardBg(bool dark) {
  if (!dark) return Colors.white;
  return AppSettings.instance.choice.value == ThemeChoice.oled
      ? const Color(0xFF0A0A0A)
      : const Color(0xFF17171B);
}

/// Chan/field yo: OLED 0xFF111111, Sombre 0xFF1C1C20,
/// Clair 0xFFF1F1F4.
Color kenFieldBg(bool dark) {
  if (!dark) return const Color(0xFFF1F1F4);
  return AppSettings.instance.choice.value == ThemeChoice.oled
      ? const Color(0xFF111111)
      : const Color(0xFF1C1C20);
}

/// Polish 2026-12-31: style ba sistèm lan swiv fond ekran an.
/// Ekran klè = ikon nwa; ekran fonse = ikon blan + ba navigasyon
/// Android la menm koulè ak fond la (pa gri/blan ki flache).
SystemUiOverlayStyle kenSystemUiStyle({
  required bool dark,
  Color? background,
}) {
  final brightness = dark ? Brightness.light : Brightness.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: brightness,
    statusBarBrightness: dark ? Brightness.dark : Brightness.light,
    // OLED: ba navigasyon an nwa pi tou, menm jan ak fon an.
    systemNavigationBarColor:
        background ?? (dark ? kenScaffoldBg(true) : Colors.white),
    systemNavigationBarIconBrightness: brightness,
    systemNavigationBarDividerColor: Colors.transparent,
  );
}

/// Upgrade 10/10 pati C — yon sèl sistèm koulè/tipografi:
/// aksan prensipal #4361EE → #6366F1, vèt #16C47F sèlman pou
/// apèl/salon aktif, wouj #EF4444 sèlman pou danje. Tit/brand
/// an serif, non/mesaj/lè/chif/bouton/chan an sans-serif.
abstract final class KenDesign {
  static const Color accent = Color(0xFF4361EE);
  static const Color accentEnd = Color(0xFF6366F1);
  static const Color callGreen = Color(0xFF16C47F);
  static const Color danger = Color(0xFFEF4444);
  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentEnd],
  );
  static const String serif = 'serif';
  static const String sans = 'Roboto';

  static TextStyle title({
    required double size,
    required Color color,
    FontWeight weight = FontWeight.w800,
  }) =>
      TextStyle(
        fontFamily: serif,
        fontSize: size,
        height: 1.08,
        fontWeight: weight,
        color: color,
      );

  static TextStyle body({
    required double size,
    required Color color,
    FontWeight weight = FontWeight.normal,
  }) =>
      TextStyle(
        fontFamily: sans,
        fontSize: size,
        fontWeight: weight,
        color: color,
      );
}

/// Glassmorphism reyèl: BackdropFilter blur + bòdi 1px transparan,
/// olye degradé blan lave a. Sou Rezo fèb / disableAnimations,
/// blur la bese pou GPU a respire men vè a rete.
class KenGlass extends StatelessWidget {
  const KenGlass({
    super.key,
    required this.dark,
    required this.borderRadius,
    required this.child,
    this.blur = 18,
  });

  final bool dark;
  final BorderRadius borderRadius;
  final Widget child;
  final double blur;

  @override
  Widget build(BuildContext context) {
    final sigma = kenMotionEnabled(context) ? blur : blur * 0.45;
    return ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
        child: Container(
          decoration: BoxDecoration(
            color: dark
                ? Colors.black.withValues(alpha: 0.42)
                : Colors.white.withValues(alpha: 0.52),
            borderRadius: borderRadius,
            border: Border.all(
              width: 1,
              color: dark
                  ? Colors.white.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.55),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Check ki parèt ak scale-pop 200 ms easeOutBack (Langue /
/// Konfidansyalite). Plas la rezève pou layout la pa sote.
class KenCheckPop extends StatelessWidget {
  const KenCheckPop({
    super.key,
    required this.selected,
    this.size = 25,
    this.color = KenDesign.accent,
  });

  final bool selected;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedSwitcher(
        duration: kenMotionDuration(context, 200),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: selected
            ? Icon(
                Icons.check_circle_rounded,
                key: const ValueKey('ken-check-on'),
                color: color,
                size: size,
              )
            : const SizedBox.shrink(key: ValueKey('ken-check-off')),
      ),
    );
  }
}

/// Equalizer salon aktif: ba vèt k ap pulse + glowing ring.
/// disableAnimations / Rezo fèb = ba yo rete fiks, san bouk.
class KenEqualizer extends StatefulWidget {
  const KenEqualizer({super.key, this.size = 44, this.active = true});

  final double size;
  final bool active;

  @override
  State<KenEqualizer> createState() => _KenEqualizerState();
}

class _KenEqualizerState extends State<KenEqualizer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = widget.active && kenMotionEnabled(context);
    if (run && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = kenMotionEnabled(context) ? _c.value : 0.5;
        final glow = widget.active ? 0.35 + 0.3 * t : 0.0;
        return Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: KenDesign.callGreen.withValues(alpha: 0.14),
            border: Border.all(
              color: KenDesign.callGreen.withValues(
                alpha: widget.active ? 0.55 + 0.35 * t : 0.25,
              ),
              width: 1.6,
            ),
            boxShadow: widget.active
                ? [
                    BoxShadow(
                      color: KenDesign.callGreen.withValues(alpha: glow),
                      blurRadius: 14 + 8 * t,
                      spreadRadius: 1.5,
                    ),
                  ]
                : const [],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Container(
                  width: 3.5,
                  height: widget.size *
                      (0.22 +
                          0.3 *
                              (0.5 +
                                  0.5 *
                                      math.sin(
                                        (t * math.pi * 2) + i * 1.35,
                                      ))),
                  decoration: BoxDecoration(
                    color: KenDesign.callGreen,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Peze a retresi kat la yon ti kras (0.97) ak yon ti vibrasyon
/// lejè; tap la rete sou InkWell/GestureDetector anndan an.
class KenPressScale extends StatefulWidget {
  const KenPressScale({
    super.key,
    required this.child,
    this.haptic = true,
    this.scale = 0.97,
    this.durationMs = 200,
  });

  final Widget child;
  final bool haptic;
  final double scale;
  final int durationMs;

  @override
  State<KenPressScale> createState() => _KenPressScaleState();
}

class _KenPressScaleState extends State<KenPressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final enabled = kenMotionEnabled(context);
    return Listener(
      onPointerDown: (_) {
        if (widget.haptic) HapticFeedback.lightImpact();
        if (enabled) setState(() => _down = true);
      },
      onPointerUp: (_) {
        if (_down) setState(() => _down = false);
      },
      onPointerCancel: (_) {
        if (_down) setState(() => _down = false);
      },
      child: AnimatedScale(
        scale: enabled && _down ? widget.scale : 1,
        duration: kenMotionDuration(context, widget.durationMs),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}

/// Chanjman kontni dous: fade + ti slide 8 px, san layout animasyon.
class KenFadeSlideSwitcher extends StatelessWidget {
  const KenFadeSlideSwitcher({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: kenMotionDuration(context, 240),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeOutCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.012),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Anneaux concentriques dous dèyè avatar la pandan sonri a
/// (« En train de sonner... »): 2 sèk ki grandi + fonn, GPU
/// transform/opacity sèlman, koupe sou Rezo fèb/disableAnimations.
class KenPulseRings extends StatefulWidget {
  const KenPulseRings({
    super.key,
    required this.child,
    this.active = true,
    this.color = KenDesign.accent,
  });

  final Widget child;
  final bool active;
  final Color color;

  @override
  State<KenPulseRings> createState() => _KenPulseRingsState();
}

class _KenPulseRingsState extends State<KenPulseRings>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(KenPulseRings old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.active && kenMotionEnabled(context);
    if (run && !_c.isAnimating) {
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active || !kenMotionEnabled(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, child) {
        Widget ring(double phase) {
          final t = (_c.value + phase) % 1.0;
          return IgnorePointer(
            child: Transform.scale(
              scale: 1 + 0.55 * t,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: widget.color.withValues(alpha: 0.35 * (1 - t)),
                    width: 2,
                  ),
                ),
              ),
            ),
          );
        }

        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(child: ring(0)),
            Positioned.fill(child: ring(0.5)),
            child!,
          ],
        );
      },
      child: widget.child,
    );
  }
}
