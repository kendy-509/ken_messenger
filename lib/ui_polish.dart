import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Peze a retresi kat la yon ti kras (0.97) ak yon ti vibrasyon
/// lejè; tap la rete sou InkWell/GestureDetector anndan an.
class KenPressScale extends StatefulWidget {
  const KenPressScale({super.key, required this.child, this.haptic = true});

  final Widget child;
  final bool haptic;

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
        scale: enabled && _down ? 0.97 : 1,
        duration: kenMotionDuration(context, 200),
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
