import 'dart:math';

import 'package:flutter/material.dart';

/// Vag 2 #8 — Eksplozyon Emoji: lè yon mesaj se YON SÈL emoji
/// (egz. ❤️) oswa yon reyaksyon double-tap rive, emoji a eksploze
/// sou ekran diskisyon an: 12–18 kopi monte, grandi, disparèt
/// an ~1.8 s. Pa gen okenn nouvo done sèvè: eksplozyon an deklanche
/// apati mesaj/reyaksyon realtime ki deja egziste yo (gade rapò
/// entegrasyon an) — toude telefòn wè l paske toude resevwa menm
/// mesaj/reyaksyon an.

/// Emoji ki deklanche eksplozyon an lè yo voye yo pou kont yo
/// (oswa kòm reyaksyon). Lòt emoji sèl yo rete gwo nan bul la
/// san eksplozyon, selon chwa kowòdonatè a.
const List<String> burstEmojis = [
  '❤️',
  '🔥',
  '🎉',
  '😂',
  '😍',
  '👏',
  '🎂',
  '✨',
  '🥳',
  '💙',
];

/// Retire varyasyon selektè yo (U+FE0F) pou konpare emoji yo:
/// '❤' ak '❤️' se menm emoji a.
String normalizeEmoji(String emoji) => emoji.replaceAll('\u{FE0F}', '').trim();

/// True si [text] se egzakteman YON grapheme emoji, san okenn
/// lòt tèks: '❤️' wi, '❤️❤️' non, 'salut ❤️' non, 'a' non.
/// Aksepte koulè po (👍🏽), drapo (🇭🇹), keycap (1️⃣), sekans
/// ZWJ (👨‍👩‍👧) ak fòm san varyasyon (❤).
bool isSingleEmoji(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) return false;
  // Sekans ZWJ: chak pati dwe yon sèl emoji pou kont li.
  final parts = trimmed.split('\u{200D}');
  return parts.every(_isSingleEmojiPart);
}

/// Emoji a si [text] se yon sèl emoji (san espas), sinon null.
String? singleEmojiOf(String text) {
  final trimmed = text.trim();
  return isSingleEmoji(trimmed) ? trimmed : null;
}

/// True si [text] se yon sèl emoji ki nan [burstEmojis] yo —
/// se siyal pou deklanche eksplozyon an.
bool shouldBurst(String text) {
  final emoji = singleEmojiOf(text);
  if (emoji == null) return false;
  final normalized = normalizeEmoji(emoji);
  return burstEmojis.any((e) => normalizeEmoji(e) == normalized);
}

bool _isSingleEmojiPart(String part) {
  final runes = part.runes.toList();
  if (runes.isEmpty) return false;
  // Keycap: chif / # / * + (FE0F) + U+20E3.
  if (runes.last == 0x20E3) {
    final base = runes.where((r) => r != 0xFE0F && r != 0x20E3).toList();
    return base.length == 1 &&
        ((base.first >= 0x30 && base.first <= 0x39) ||
            base.first == 0x23 ||
            base.first == 0x2A);
  }
  // Retire varyasyon selektè + koulè po yo: rete baz la sèlman.
  final base = runes
      .where((r) => r != 0xFE0F && !(r >= 0x1F3FB && r <= 0x1F3FF))
      .toList();
  // Drapo: 2 endikatè rejyonal = 1 emoji.
  if (base.length == 2 && base.every((r) => r >= 0x1F1E6 && r <= 0x1F1FF)) {
    return true;
  }
  return base.length == 1 && _isEmojiRune(base.first);
}

bool _isEmojiRune(int r) {
  return (r >= 0x1F000 && r <= 0x1FAFF) || // pifò emoji yo
      (r >= 0x2600 && r <= 0x27BF) || // ☀ ❤ ✨ 👏(1F44F) elatriye
      (r >= 0x2B00 && r <= 0x2BFF) || // ⭐
      (r >= 0x2194 && r <= 0x2199) ||
      (r >= 0x231A && r <= 0x231B) ||
      (r >= 0x23E9 && r <= 0x23F3) ||
      (r >= 0x23F8 && r <= 0x23FA) ||
      (r >= 0x25AA && r <= 0x25AB) ||
      (r >= 0x25FB && r <= 0x25FE) ||
      (r >= 0x2934 && r <= 0x2935) ||
      r == 0x203C ||
      r == 0x2049 ||
      r == 0x2122 ||
      r == 0x2139 ||
      r == 0x21A9 ||
      r == 0x21AA ||
      r == 0x2328 ||
      r == 0x23CF ||
      r == 0x24C2 ||
      r == 0x25B6 ||
      r == 0x25C0 ||
      r == 0x3030 ||
      r == 0x303D ||
      r == 0x3297 ||
      r == 0x3299;
}

/// Paramèt yon patikil eksplozyon (lojik pi, detèminis apati seed).
class BurstParticleSpec {
  const BurstParticleSpec({
    required this.x,
    required this.drift,
    required this.size,
    required this.delay,
    required this.rotation,
    required this.rise,
  });

  /// Pozisyon orizontal depa a (0 = goch, 1 = dwat).
  final double x;

  /// Deplasman orizontal pandan monte a (-0.18..0.18 lajè ekran).
  final double drift;

  /// Gwosè emoji a an px (22..42).
  final double size;

  /// Reta depa a (0..0.35 nan dire total la).
  final double delay;

  /// Wotasyon final la an radyan (-0.6..0.6).
  final double rotation;

  /// Wotè monte a (0.55..0.85 wotè ekran).
  final double rise;
}

/// Jenere [count] patikil (klanpe 12..18) detèminis apati [seed]:
/// menm seed = menm eksplozyon, tès yo ka verifye l.
List<BurstParticleSpec> burstParticleSpecs({
  required int seed,
  int count = 16,
}) {
  final n = count.clamp(12, 18);
  final random = Random(seed);
  return [
    for (var i = 0; i < n; i++)
      BurstParticleSpec(
        x: 0.06 + random.nextDouble() * 0.88,
        drift: (random.nextDouble() - 0.5) * 0.36,
        size: 22 + random.nextDouble() * 20,
        delay: random.nextDouble() * 0.35,
        rotation: (random.nextDouble() - 0.5) * 1.2,
        rise: 0.55 + random.nextDouble() * 0.30,
      ),
  ];
}

/// Kontwolè eksplozyon an: kreye youn nan chat_page, pase l bay
/// [EmojiBurstOverlay], rele [burst] lè yon mesaj/reyaksyon
/// deklanche l. Yon nouvo eksplozyon ranplase sa k ap kouri a.
class EmojiBurstController {
  final ValueNotifier<({String emoji, int seq})?> _signal =
      ValueNotifier<({String emoji, int seq})?>(null);
  int _seq = 0;

  /// Siyal entèn overlay a koute a.
  ValueNotifier<({String emoji, int seq})?> get signal => _signal;

  /// Deklanche eksplozyon [emoji] a (si se pa yon sèl emoji,
  /// anyen pa pase — gad la isit la, pa nan chak apèl).
  void burst(String emoji) {
    final single = singleEmojiOf(emoji);
    if (single == null) return;
    _seq++;
    _signal.value = (emoji: single, seq: _seq);
  }

  void dispose() => _signal.dispose();
}

/// Overlay eksplozyon an: vlope kontni diskisyon an, emoji yo
/// monte sou li san yo pa janm bloke touche yo (IgnorePointer).
/// Respekte MediaQuery.disableAnimations: si animasyon yo koupe
/// nan paramèt telefòn lan, okenn eksplozyon pa parèt.
class EmojiBurstOverlay extends StatefulWidget {
  const EmojiBurstOverlay({
    super.key,
    required this.controller,
    required this.child,
    this.particleCount = 16,
    this.duration = const Duration(milliseconds: 1800),
  });

  final EmojiBurstController controller;
  final Widget child;

  /// Kantite emoji pa eksplozyon (klanpe 12..18).
  final int particleCount;

  /// Dire total yon eksplozyon (~1.8 s).
  final Duration duration;

  @override
  State<EmojiBurstOverlay> createState() => _EmojiBurstOverlayState();
}

class _EmojiBurstOverlayState extends State<EmojiBurstOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation;
  String? _emoji;
  List<BurstParticleSpec> _particles = const [];

  @override
  void initState() {
    super.initState();
    _animation = AnimationController(vsync: this, duration: widget.duration);
    widget.controller.signal.addListener(_onBurst);
  }

  @override
  void didUpdateWidget(EmojiBurstOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.signal.removeListener(_onBurst);
      widget.controller.signal.addListener(_onBurst);
    }
    if (oldWidget.duration != widget.duration) {
      _animation.duration = widget.duration;
    }
  }

  @override
  void dispose() {
    widget.controller.signal.removeListener(_onBurst);
    _animation.dispose();
    super.dispose();
  }

  void _onBurst() {
    final signal = widget.controller.signal.value;
    if (signal == null || !mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    setState(() {
      _emoji = signal.emoji;
      _particles = burstParticleSpecs(
        seed: signal.seq * 7919,
        count: widget.particleCount,
      );
    });
    _animation.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _animation,
              builder: (context, _) {
                final emoji = _emoji;
                if (emoji == null || !_animation.isAnimating) {
                  return const SizedBox.shrink();
                }
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final height = constraints.maxHeight;
                    return Stack(
                      children: [
                        for (final spec in _particles)
                          _particle(emoji, spec, width, height),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _particle(
    String emoji,
    BurstParticleSpec spec,
    double width,
    double height,
  ) {
    // Pwogrè patikil la apre reta li, 0..1.
    final raw =
        ((_animation.value - spec.delay) / (1 - spec.delay)).clamp(0.0, 1.0);
    if (raw <= 0) return const SizedBox.shrink();
    final eased = Curves.easeOut.transform(raw);
    // Monte depi anba (88% wotè) rive anlè selon rise la.
    final bottom = height * (0.08 + spec.rise * eased);
    final left = width * (spec.x + spec.drift * eased) - spec.size / 2;
    // Fade: parèt vit, disparèt nan dènye 35% yo.
    final opacity =
        raw < 0.12 ? raw / 0.12 : (raw > 0.65 ? (1 - raw) / 0.35 : 1.0);
    // Scale: ti pop nan kòmansman an.
    final scale = 0.5 +
        0.5 *
            Curves.easeOutBack.transform(
              (raw / 0.25).clamp(0.0, 1.0),
            );
    return Positioned(
      left: left,
      bottom: bottom,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: spec.rotation * eased,
          child: Transform.scale(
            scale: scale,
            child: Text(emoji, style: TextStyle(fontSize: spec.size)),
          ),
        ),
      ),
    );
  }
}
