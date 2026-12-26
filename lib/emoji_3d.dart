import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ken_emoji_catalog.dart';

/// Emoji 3D orijinal Ken Messenger (2026-12-26, lòd Kendy:
/// « Tout emoji app la an 3D »).
///
/// Metòd lejè epi onèt: koleksyon an desine nan kòd (CustomPaint
/// vektoryèl, gradyan, limyè, lonbray, relief) — okenn fichye imaj,
/// okenn kopi mak lòt moun, APK a pa gonfle. Emoji ki pa nan
/// koleksyon an tonbe sou fallback la: emoji telefòn lan ak
/// tretman relief (lonbray anba, ekla anlè), kontni tèks moun yo
/// pa janm chanje.
class KenEmoji3D extends StatelessWidget {
  const KenEmoji3D(this.emoji, {super.key, this.size = 32});

  final String emoji;
  final double size;

  /// True si [emoji] gen desen 3D orijinal Ken an (pa fallback).
  static bool hasOriginal(String emoji) =>
      _kindOf(_normalize(emoji)) != _Kind.fallback;

  static String _normalize(String emoji) => emoji
      .replaceAll('\u{FE0F}', '')
      .replaceAll(RegExp(r'[\u{1F3FB}-\u{1F3FF}]', unicode: true), '')
      .trim();

  @override
  Widget build(BuildContext context) {
    // Koleksyon Ken Emoji a an premye: foto 3D modèn yo.
    final asset = kenEmojiAssets[emoji] ??
        kenEmojiAssets[_normalize(emoji)] ??
        kenEmojiAssets['${_normalize(emoji)}\u{FE0F}'];
    if (asset != null) {
      return RepaintBoundary(
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned(
                bottom: size * 0.03,
                child: Container(
                  width: size * 0.6,
                  height: size * 0.13,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(size),
                  ),
                ),
              ),
              Image.asset(
                asset,
                width: size,
                height: size,
                fit: BoxFit.contain,
                cacheWidth: 192,
                filterQuality: FilterQuality.medium,
                errorBuilder: (context, error, stack) =>
                    _ReliefFallback(emoji: emoji, size: size),
              ),
            ],
          ),
        ),
      );
    }
    final normalized = _normalize(emoji);
    if (_kindOf(normalized) == _Kind.fallback) {
      return _ReliefFallback(emoji: emoji, size: size);
    }
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.square(size),
        painter: _Emoji3DPainter(normalized),
      ),
    );
  }
}

/// Fallback relief: emoji telefòn lan, lonbray dou anba l,
/// ti ekla anlè — li parèt an relief menm si l pa nan koleksyon an.
class _ReliefFallback extends StatelessWidget {
  const _ReliefFallback({required this.emoji, required this.size});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              bottom: size * 0.04,
              child: Container(
                width: size * 0.62,
                height: size * 0.14,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(size),
                ),
              ),
            ),
            Text(
              emoji,
              style: TextStyle(
                fontSize: size * 0.86,
                height: 1,
                shadows: [
                  Shadow(
                    color: Colors.black.withValues(alpha: 0.28),
                    offset: Offset(0, size * 0.045),
                    blurRadius: size * 0.05,
                  ),
                ],
              ),
            ),
            Positioned(
              top: size * 0.06,
              left: size * 0.16,
              child: Container(
                width: size * 0.3,
                height: size * 0.16,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(size),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _Kind {
  face,
  heart,
  flame,
  star,
  party,
  thumbUp,
  thumbDown,
  gift,
  cake,
  balloon,
  music,
  ball,
  lips,
  rose,
  hundred,
  fallback,
}

const _faces = {
  '😀', '😂', '🤣', '😊', '😍', '🥰', '😘', '😎', '🤔', '😴',
  '🥳', '😢', '😭', '😡', '🤯', '🥺', '😱', '🙄', '😏', '🤗',
  '🫡', '🤫', '🫠', '😇', '😮', '😻', '🙂', '😉', '😋', '😜',
  '🤩', '🥵', '🥶', '🤠', '😈', '👻', '💀', '🤖', '🎃',
};

const _hearts = {
  '❤', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '💔', '💕',
  '💞', '💓', '💗', '💖', '💘', '💝', '🫶',
};

_Kind _kindOf(String e) {
  if (_faces.contains(e)) return _Kind.face;
  if (_hearts.contains(e)) return _Kind.heart;
  return switch (e) {
    '🔥' => _Kind.flame,
    '⭐' || '🌟' || '✨' => _Kind.star,
    '🎉' || '🎊' => _Kind.party,
    '👍' => _Kind.thumbUp,
    '👎' => _Kind.thumbDown,
    '🎁' => _Kind.gift,
    '🎂' => _Kind.cake,
    '🎈' => _Kind.balloon,
    '🎵' || '🎶' => _Kind.music,
    '⚽' || '🏀' => _Kind.ball,
    '💋' => _Kind.lips,
    '🌹' || '🥀' => _Kind.rose,
    '💯' => _Kind.hundred,
    _ => _Kind.fallback,
  };
}

class _Emoji3DPainter extends CustomPainter {
  const _Emoji3DPainter(this.emoji);

  final String emoji;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    _groundShadow(canvas, s);
    switch (_kindOf(emoji)) {
      case _Kind.face:
        _face(canvas, s);
      case _Kind.heart:
        _heart(canvas, s, _heartColor(emoji),
            broken: emoji == '💔',
            sparkle: const {'💖', '💘', '💝', '💓'}.contains(emoji),
            doubleHeart: const {'💕', '💞'}.contains(emoji));
      case _Kind.flame:
        _flame(canvas, s);
      case _Kind.star:
        _star(canvas, s, sparkles: emoji == '✨');
      case _Kind.party:
        _party(canvas, s);
      case _Kind.thumbUp:
        _thumb(canvas, s, up: true);
      case _Kind.thumbDown:
        _thumb(canvas, s, up: false);
      case _Kind.gift:
        _gift(canvas, s);
      case _Kind.cake:
        _cake(canvas, s);
      case _Kind.balloon:
        _balloon(canvas, s);
      case _Kind.music:
        _music(canvas, s);
      case _Kind.ball:
        _ball(canvas, s, basketball: emoji == '🏀');
      case _Kind.lips:
        _lips(canvas, s);
      case _Kind.rose:
        _rose(canvas, s);
      case _Kind.hundred:
        _hundred(canvas, s);
      case _Kind.fallback:
        break;
    }
  }

  @override
  bool shouldRepaint(_Emoji3DPainter old) => old.emoji != emoji;

  // ---- baz 3D: lonbray atè, esfè gradyan, ekla ----
  void _groundShadow(Canvas c, double s) {
    c.drawOval(
      Rect.fromCenter(
          center: Offset(s / 2, s * 0.92), width: s * 0.62, height: s * 0.13),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.20)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.03),
    );
  }

  Paint _spherePaint(Rect rect, List<Color> colors) => Paint()
    ..shader = RadialGradient(
      center: const Alignment(-0.35, -0.45),
      radius: 1.05,
      colors: colors,
      stops: const [0, 0.55, 1],
    ).createShader(rect);

  void _highlight(Canvas c, double s, {double x = 0.34, double y = 0.24}) {
    c.drawOval(
      Rect.fromCenter(
          center: Offset(s * x, s * y), width: s * 0.34, height: s * 0.18),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.035),
    );
  }

  // ---- figi ----
  void _face(Canvas c, double s) {
    final rect = Rect.fromCircle(center: Offset(s / 2, s * 0.48), radius: s * 0.42);
    final angry = emoji == '😡';
    final cat = emoji == '😻';
    if (cat) {
      final ear = Paint()..color = const Color(0xFFFFC93C);
      for (final dx in [0.22, 0.78]) {
        final p = Path()
          ..moveTo(s * (dx - 0.11), s * 0.22)
          ..lineTo(s * dx, s * 0.02)
          ..lineTo(s * (dx + 0.11), s * 0.22)
          ..close();
        c.drawPath(p, ear);
      }
    }
    c.drawCircle(
      rect.center,
      rect.width / 2,
      _spherePaint(rect, angry
          ? const [Color(0xFFFFB199), Color(0xFFFF6B4A), Color(0xFFD93A1E)]
          : const [Color(0xFFFFF3B0), Color(0xFFFFD93B), Color(0xFFF0A500)]),
    );
    _highlight(c, s);

    final dark = Paint()
      ..color = const Color(0xFF4A2F00)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final fillDark = Paint()..color = const Color(0xFF4A2F00);
    final eyeY = s * 0.42;
    final lx = s * 0.36, rx = s * 0.64;

    void eyeDot(double x, [double r = 0.045]) =>
        c.drawCircle(Offset(x, eyeY), s * r, fillDark);
    void eyeArc(double x, {bool happy = true}) {
      dark.strokeWidth = s * 0.045;
      c.drawArc(
        Rect.fromCenter(center: Offset(x, eyeY), width: s * 0.16, height: s * 0.13),
        happy ? math.pi * 1.08 : math.pi * 0.08,
        math.pi * 0.84,
        false,
        dark,
      );
    }

    void heartEye(double x) {
      _heartPath(c, Offset(x, eyeY), s * 0.17, const Color(0xFFE63950));
    }

    void mouthArc({double w = 0.34, double y = 0.58, bool smile = true}) {
      dark.strokeWidth = s * 0.05;
      c.drawArc(
        Rect.fromCenter(center: Offset(s / 2, s * y), width: s * w, height: s * 0.24),
        smile ? math.pi * 0.12 : math.pi * 1.12,
        math.pi * 0.76,
        false,
        dark,
      );
    }

    void openMouth({double w = 0.3, double h = 0.2, double y = 0.64}) {
      final r = Rect.fromCenter(center: Offset(s / 2, s * y), width: s * w, height: s * h);
      c.drawOval(r, Paint()..color = const Color(0xFF7A2E1D));
      c.drawOval(
        Rect.fromCenter(center: Offset(s / 2, s * (y + h * 0.22)), width: s * w * 0.62, height: s * h * 0.42),
        Paint()..color = const Color(0xFFFF7B93),
      );
    }

    void blush() {
      for (final x in [0.22, 0.78]) {
        c.drawOval(
          Rect.fromCenter(center: Offset(s * x, s * 0.58), width: s * 0.17, height: s * 0.1),
          Paint()
            ..color = const Color(0xFFFF8FA3).withValues(alpha: 0.65)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, s * 0.02),
        );
      }
    }

    switch (emoji) {
      case '😂' || '🤣':
        eyeArc(lx); eyeArc(rx); openMouth(w: 0.4, h: 0.26);
        // Dlo ri yo.
        for (final x in [0.13, 0.87]) {
          _drop(c, Offset(s * x, s * 0.4), s * 0.16, const Color(0xFF4FC3F7));
        }
      case '😍' || '😻' || '🤩':
        heartEye(lx); heartEye(rx); mouthArc(w: 0.3); blush();
      case '🥰':
        eyeArc(lx); eyeArc(rx); mouthArc(w: 0.26); blush();
        _heartPath(c, Offset(s * 0.82, s * 0.2), s * 0.2, const Color(0xFFE63950));
        _heartPath(c, Offset(s * 0.16, s * 0.28), s * 0.15, const Color(0xFFFF7B93));
      case '😘':
        eyeArc(lx); eyeDot(rx);
        _lipsAt(c, Offset(s * 0.56, s * 0.63), s * 0.24);
        _heartPath(c, Offset(s * 0.84, s * 0.52), s * 0.2, const Color(0xFFE63950));
      case '😎':
        // Linèt solèy 3D.
        final glass = Paint()..color = const Color(0xFF1B1E2A);
        for (final x in [lx, rx]) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(x, eyeY), width: s * 0.27, height: s * 0.2),
              Radius.circular(s * 0.07),
            ),
            glass,
          );
          c.drawLine(Offset(x - s * 0.08, eyeY - s * 0.05),
              Offset(x + s * 0.02, eyeY + s * 0.05),
              Paint()
                ..color = Colors.white.withValues(alpha: 0.5)
                ..strokeWidth = s * 0.035
                ..strokeCap = StrokeCap.round);
        }
        c.drawLine(Offset(lx + s * 0.13, eyeY - s * 0.03), Offset(rx - s * 0.13, eyeY - s * 0.03),
            Paint()..color = const Color(0xFF1B1E2A)..strokeWidth = s * 0.05);
        mouthArc(w: 0.28);
      case '🤔':
        eyeDot(lx); eyeDot(rx);
        dark.strokeWidth = s * 0.045;
        c.drawLine(Offset(s * 0.4, s * 0.68), Offset(s * 0.6, s * 0.65), dark);
        // Men anba manton.
        c.drawOval(Rect.fromCenter(center: Offset(s * 0.62, s * 0.8), width: s * 0.26, height: s * 0.16),
            Paint()..color = const Color(0xFFF2C186));
      case '😴':
        eyeArc(lx, happy: false); eyeArc(rx, happy: false);
        c.drawCircle(Offset(s / 2, s * 0.66), s * 0.055, fillDark);
        _text(c, 'Z', Offset(s * 0.78, s * 0.14), s * 0.3, const Color(0xFF2F7CF6));
        _text(c, 'z', Offset(s * 0.66, s * 0.3), s * 0.2, const Color(0xFF2F7CF6));
      case '🥳':
        eyeArc(lx); eyeArc(rx); openMouth(w: 0.32, h: 0.22);
        // Chapo fèt.
        final hat = Path()
          ..moveTo(s * 0.34, s * 0.16)
          ..lineTo(s * 0.5, s * -0.04)
          ..lineTo(s * 0.66, s * 0.16)
          ..close();
        c.drawPath(hat, Paint()..color = const Color(0xFF7B5CFF));
        c.drawCircle(Offset(s * 0.5, s * -0.02), s * 0.055, Paint()..color = const Color(0xFFFF5C8A));
        for (final (x, y, col) in [
          (0.14, 0.3, const Color(0xFF2F7CF6)),
          (0.88, 0.36, const Color(0xFF00C48C)),
          (0.8, 0.14, const Color(0xFFFF5C8A)),
        ]) {
          c.drawCircle(Offset(s * x, s * y), s * 0.035, Paint()..color = col);
        }
      case '😢' || '😭':
        eyeArc(lx, happy: false); eyeArc(rx, happy: false);
        mouthArc(smile: false, y: 0.78, w: 0.26);
        _drop(c, Offset(s * 0.24, s * 0.56), s * (emoji == '😭' ? 0.3 : 0.2), const Color(0xFF4FC3F7));
        if (emoji == '😭') {
          _drop(c, Offset(s * 0.76, s * 0.56), s * 0.3, const Color(0xFF4FC3F7));
        }
      case '😡':
        dark.strokeWidth = s * 0.055;
        c.drawLine(Offset(s * 0.27, s * 0.32), Offset(s * 0.44, s * 0.4), dark);
        c.drawLine(Offset(s * 0.73, s * 0.32), Offset(s * 0.56, s * 0.4), dark);
        eyeDot(lx, 0.04); eyeDot(rx, 0.04);
        mouthArc(smile: false, y: 0.8, w: 0.3);
      case '🤯':
        eyeDot(lx, 0.06); eyeDot(rx, 0.06);
        c.drawCircle(Offset(s / 2, s * 0.68), s * 0.09, Paint()..color = const Color(0xFF7A2E1D));
        // Eksplozyon anlè tèt la.
        for (var i = 0; i < 7; i++) {
          final a = math.pi * (0.08 + i * 0.14);
          final from = Offset(s / 2 + math.cos(a) * s * 0.3, s * 0.16 - math.sin(a) * s * 0.05);
          final to = Offset(s / 2 + math.cos(a) * s * 0.46, s * 0.16 - math.sin(a) * s * 0.2);
          c.drawLine(from, to,
              Paint()
                ..color = i.isEven ? const Color(0xFFFF7A1A) : const Color(0xFFFFC93C)
                ..strokeWidth = s * 0.05
                ..strokeCap = StrokeCap.round);
        }
      case '🥺':
        eyeDot(lx, 0.065); eyeDot(rx, 0.065);
        for (final x in [lx, rx]) {
          c.drawCircle(Offset(x + s * 0.02, eyeY - s * 0.025), s * 0.02,
              Paint()..color = Colors.white);
        }
        mouthArc(smile: false, y: 0.76, w: 0.2);
        blush();
      case '😱':
        eyeDot(lx, 0.055); eyeDot(rx, 0.055);
        c.drawOval(Rect.fromCenter(center: Offset(s / 2, s * 0.68), width: s * 0.2, height: s * 0.3),
            Paint()..color = const Color(0xFF7A2E1D));
        for (final x in [0.16, 0.84]) {
          c.drawOval(Rect.fromCenter(center: Offset(s * x, s * 0.58), width: s * 0.15, height: s * 0.24),
              Paint()..color = const Color(0xFFF2C186));
        }
      case '🙄':
        // Je yo anlè.
        for (final x in [lx, rx]) {
          c.drawCircle(Offset(x, eyeY), s * 0.075, Paint()..color = Colors.white);
          c.drawCircle(Offset(x, eyeY - s * 0.04), s * 0.04, fillDark);
        }
        dark.strokeWidth = s * 0.045;
        c.drawLine(Offset(s * 0.4, s * 0.68), Offset(s * 0.62, s * 0.66), dark);
      case '😏':
        eyeDot(lx); eyeArc(rx);
        dark.strokeWidth = s * 0.05;
        c.drawArc(Rect.fromCenter(center: Offset(s * 0.54, s * 0.6), width: s * 0.3, height: s * 0.2),
            math.pi * 0.1, math.pi * 0.55, false, dark);
      case '🤗':
        eyeArc(lx); eyeArc(rx); mouthArc(w: 0.3); blush();
        for (final x in [0.1, 0.9]) {
          c.drawOval(Rect.fromCenter(center: Offset(s * x, s * 0.66), width: s * 0.17, height: s * 0.22),
              Paint()..color = const Color(0xFFF2C186));
        }
      case '🫡':
        eyeDot(lx); eyeDot(rx); mouthArc(w: 0.24);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(s * 0.72, s * 0.26), width: s * 0.34, height: s * 0.13),
            Radius.circular(s * 0.06),
          ),
          Paint()..color = const Color(0xFFF2C186),
        );
      case '🤫':
        eyeDot(lx); eyeDot(rx);
        c.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(s / 2, s * 0.66), width: s * 0.11, height: s * 0.34),
            Radius.circular(s * 0.05),
          ),
          Paint()..color = const Color(0xFFF2C186),
        );
      case '😇':
        eyeArc(lx); eyeArc(rx); mouthArc(w: 0.26); blush();
        c.drawOval(
          Rect.fromCenter(center: Offset(s / 2, s * 0.02), width: s * 0.44, height: s * 0.13),
          Paint()
            ..color = const Color(0xFFFFC93C)
            ..style = PaintingStyle.stroke
            ..strokeWidth = s * 0.045,
        );
      case '🫠':
        eyeDot(lx); eyeDot(rx);
        dark.strokeWidth = s * 0.045;
        final wave = Path()..moveTo(s * 0.36, s * 0.68);
        for (var i = 1; i <= 4; i++) {
          wave.quadraticBezierTo(
            s * (0.36 + i * 0.07 - 0.035), s * (i.isOdd ? 0.62 : 0.74),
            s * (0.36 + i * 0.07), s * 0.68,
          );
        }
        c.drawPath(wave, dark);
      case '😮':
        eyeDot(lx, 0.055); eyeDot(rx, 0.055);
        c.drawCircle(Offset(s / 2, s * 0.68), s * 0.085, Paint()..color = const Color(0xFF7A2E1D));
      default:
        eyeDot(lx); eyeDot(rx); mouthArc();
        if (emoji == '😊') blush();
    }
  }

  void _drop(Canvas c, Offset center, double h, Color color) {
    final p = Path()
      ..moveTo(center.dx, center.dy - h / 2)
      ..quadraticBezierTo(center.dx + h * 0.42, center.dy + h * 0.12,
          center.dx, center.dy + h / 2)
      ..quadraticBezierTo(center.dx - h * 0.42, center.dy + h * 0.12,
          center.dx, center.dy - h / 2)
      ..close();
    c.drawPath(
      p,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.75), color],
        ).createShader(Rect.fromCenter(center: center, width: h, height: h)),
    );
    c.drawCircle(Offset(center.dx - h * 0.12, center.dy + h * 0.12), h * 0.09,
        Paint()..color = Colors.white.withValues(alpha: 0.8));
  }

  void _text(Canvas c, String text, Offset center, double fontSize, Color color) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w900,
          color: color,
          shadows: [
            Shadow(color: Colors.black.withValues(alpha: 0.25),
                offset: Offset(0, fontSize * 0.06), blurRadius: fontSize * 0.05),
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(c, center - Offset(painter.width / 2, painter.height / 2));
  }

  // ---- kè ----
  Color _heartColor(String e) => switch (e) {
        '🧡' => const Color(0xFFFF8A2A),
        '💛' => const Color(0xFFFFC93C),
        '💚' => const Color(0xFF22C55E),
        '💙' => const Color(0xFF2F7CF6),
        '💜' => const Color(0xFF8B5CF6),
        '🖤' => const Color(0xFF2B2B33),
        '🤍' => const Color(0xFFF2F2F7),
        _ => const Color(0xFFE63950),
      };

  Path _heartShape(Offset center, double w) {
    final h = w * 0.92;
    return Path()
      ..moveTo(center.dx, center.dy + h * 0.42)
      ..cubicTo(center.dx - w * 0.62, center.dy + h * 0.02,
          center.dx - w * 0.42, center.dy - h * 0.48,
          center.dx, center.dy - h * 0.18)
      ..cubicTo(center.dx + w * 0.42, center.dy - h * 0.48,
          center.dx + w * 0.62, center.dy + h * 0.02,
          center.dx, center.dy + h * 0.42)
      ..close();
  }

  void _heartPath(Canvas c, Offset center, double w, Color color) {
    final path = _heartShape(center, w);
    c.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.5),
          radius: 1.1,
          colors: [
            Color.lerp(color, Colors.white, 0.45)!,
            color,
            Color.lerp(color, Colors.black, 0.28)!,
          ],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCenter(center: center, width: w, height: w)),
    );
    c.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx - w * 0.2, center.dy - w * 0.18),
          width: w * 0.3,
          height: w * 0.16),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.04),
    );
  }

  void _heart(Canvas c, double s, Color color,
      {bool broken = false, bool sparkle = false, bool doubleHeart = false}) {
    if (doubleHeart) {
      _heartPath(c, Offset(s * 0.38, s * 0.42), s * 0.52, color);
      _heartPath(c, Offset(s * 0.66, s * 0.6), s * 0.44,
          Color.lerp(color, Colors.white, 0.25)!);
      return;
    }
    _heartPath(c, Offset(s / 2, s * 0.48), s * 0.78, color);
    if (broken) {
      final crack = Path()
        ..moveTo(s * 0.52, s * 0.18)
        ..lineTo(s * 0.42, s * 0.38)
        ..lineTo(s * 0.58, s * 0.5)
        ..lineTo(s * 0.46, s * 0.72);
      c.drawPath(
        crack,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.045
          ..strokeJoin = StrokeJoin.round,
      );
    }
    if (sparkle) {
      _sparkle(c, Offset(s * 0.82, s * 0.2), s * 0.2, const Color(0xFFFFC93C));
      _sparkle(c, Offset(s * 0.16, s * 0.34), s * 0.13, const Color(0xFFFFD93B));
    }
  }

  void _sparkle(Canvas c, Offset center, double w, Color color) {
    final p = Path()
      ..moveTo(center.dx, center.dy - w / 2)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + w / 2, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + w / 2)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - w / 2, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - w / 2)
      ..close();
    c.drawPath(p, Paint()..color = color);
  }

  // ---- flanm, zetwal, fèt ----
  void _flame(Canvas c, double s) {
    Path flame(double scale, double yBase) {
      final cx = s / 2, base = s * yBase, w = s * 0.34 * scale, h = s * 0.78 * scale;
      return Path()
        ..moveTo(cx, base - h)
        ..cubicTo(cx + w * 0.25, base - h * 0.62, cx + w, base - h * 0.42,
            cx + w * 0.82, base - h * 0.16)
        ..cubicTo(cx + w * 0.62, base + h * 0.04, cx - w * 0.62, base + h * 0.04,
            cx - w * 0.82, base - h * 0.16)
        ..cubicTo(cx - w, base - h * 0.42, cx - w * 0.35, base - h * 0.55,
            cx, base - h)
        ..close();
    }

    c.drawPath(flame(1, 0.9),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [Color(0xFFE63A1E), Color(0xFFFF7A1A), Color(0xFFFFB02A)],
          ).createShader(Rect.fromLTWH(0, 0, s, s)));
    c.drawPath(flame(0.62, 0.9), Paint()..color = const Color(0xFFFFC93C));
    c.drawPath(flame(0.34, 0.9), Paint()..color = const Color(0xFFFFF3B0));
  }

  void _star(Canvas c, double s, {bool sparkles = false}) {
    if (sparkles) {
      _sparkle(c, Offset(s * 0.42, s * 0.44), s * 0.62, const Color(0xFFFFC93C));
      _sparkle(c, Offset(s * 0.76, s * 0.24), s * 0.34, const Color(0xFFFFD93B));
      _sparkle(c, Offset(s * 0.72, s * 0.72), s * 0.26, const Color(0xFFFFB02A));
      return;
    }
    final center = Offset(s / 2, s * 0.48);
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final r = i.isEven ? s * 0.42 : s * 0.18;
      final a = -math.pi / 2 + i * math.pi / 5;
      final p = Offset(center.dx + math.cos(a) * r, center.dy + math.sin(a) * r);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    c.drawPath(
      path,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.4),
          radius: 1.1,
          colors: const [Color(0xFFFFF3B0), Color(0xFFFFC93C), Color(0xFFF08A00)],
          stops: const [0, 0.55, 1],
        ).createShader(Rect.fromCircle(center: center, radius: s * 0.42)),
    );
    _highlight(c, s, x: 0.4, y: 0.3);
  }

  void _party(Canvas c, double s) {
    // Kòn fèt la.
    final cone = Path()
      ..moveTo(s * 0.3, s * 0.88)
      ..lineTo(s * 0.62, s * 0.42)
      ..lineTo(s * 0.82, s * 0.62)
      ..close();
    c.drawPath(cone,
        Paint()
          ..shader = const LinearGradient(colors: [Color(0xFFFF5C8A), Color(0xFFB03A5B)])
              .createShader(Rect.fromLTWH(0, 0, s, s)));
    c.drawOval(Rect.fromCenter(center: Offset(s * 0.72, s * 0.52), width: s * 0.34, height: s * 0.2),
        Paint()..color = const Color(0xFFFFC93C));
    // Konfeti yo.
    const colors = [
      Color(0xFF2F7CF6), Color(0xFF00C48C), Color(0xFFFF5C8A),
      Color(0xFFFFC93C), Color(0xFF8B5CF6), Color(0xFFFF7A1A),
    ];
    const spots = [
      (0.24, 0.2), (0.48, 0.12), (0.72, 0.18), (0.88, 0.34),
      (0.16, 0.44), (0.4, 0.32), (0.6, 0.3), (0.3, 0.58),
    ];
    for (var i = 0; i < spots.length; i++) {
      final (x, y) = spots[i];
      c.save();
      c.translate(s * x, s * y);
      c.rotate(i * 0.7);
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: s * 0.13, height: s * 0.05),
          Radius.circular(s * 0.02),
        ),
        Paint()..color = colors[i % colors.length],
      );
      c.restore();
    }
  }

  // ---- men, kado, gato, balon, mizik, boul, bouch, roz, 100 ----
  void _thumb(Canvas c, double s, {required bool up}) {
    c.save();
    c.translate(s / 2, s / 2);
    if (!up) c.scale(1, -1);
    c.translate(-s / 2, -s / 2);
    const skin = Color(0xFFF2C186);
    const skinDark = Color(0xFFD99A5B);
    // Manch rad la.
    c.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(s * 0.14, s * 0.52, s * 0.2, s * 0.36),
        Radius.circular(s * 0.05),
      ),
      Paint()..color = const Color(0xFF2F7CF6),
    );
    // Pwen an.
    final fist = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.32, s * 0.44, s * 0.46, s * 0.44),
      Radius.circular(s * 0.13),
    );
    c.drawRRect(
      fist,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF8D3A5), skin, skinDark],
        ).createShader(fist.outerRect),
    );
    // Gwo pous la anlè.
    final thumb = RRect.fromRectAndRadius(
      Rect.fromLTWH(s * 0.44, s * 0.08, s * 0.2, s * 0.42),
      Radius.circular(s * 0.1),
    );
    c.save();
    c.translate(s * 0.54, s * 0.5);
    c.rotate(-0.16);
    c.translate(-s * 0.54, -s * 0.5);
    c.drawRRect(
      thumb,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF8D3A5), skin, skinDark],
        ).createShader(thumb.outerRect),
    );
    c.restore();
    // Liy dwèt yo.
    final line = Paint()
      ..color = skinDark.withValues(alpha: 0.7)
      ..strokeWidth = s * 0.03
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 3; i++) {
      final y = s * (0.56 + i * 0.11);
      c.drawLine(Offset(s * 0.58, y), Offset(s * 0.74, y), line);
    }
    _highlight(c, s, x: 0.42, y: 0.2);
    c.restore();
  }

  void _gift(Canvas c, double s) {
    final box = Rect.fromLTWH(s * 0.18, s * 0.42, s * 0.64, s * 0.48);
    c.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(s * 0.05)),
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF5C9DFF), Color(0xFF2F7CF6), Color(0xFF1D5FD1)],
          ).createShader(box));
    final lid = Rect.fromLTWH(s * 0.13, s * 0.3, s * 0.74, s * 0.16);
    c.drawRRect(RRect.fromRectAndRadius(lid, Radius.circular(s * 0.05)),
        Paint()..color = const Color(0xFF1D5FD1));
    c.drawRect(Rect.fromLTWH(s * 0.44, s * 0.3, s * 0.12, s * 0.6),
        Paint()..color = const Color(0xFFFFC93C));
    // Ne riban an.
    for (final dx in [-1, 1]) {
      c.drawOval(
        Rect.fromCenter(
            center: Offset(s * (0.5 + dx * 0.13), s * 0.2),
            width: s * 0.26,
            height: s * 0.15),
        Paint()..color = const Color(0xFFFF5C8A),
      );
    }
    _highlight(c, s, x: 0.3, y: 0.52);
  }

  void _cake(Canvas c, double s) {
    // Plat la.
    c.drawOval(Rect.fromCenter(center: Offset(s / 2, s * 0.9), width: s * 0.8, height: s * 0.12),
        Paint()..color = const Color(0xFFD7DEEA));
    // Kouch gato yo.
    final layers = [
      (0.62, 0.72, const Color(0xFFFF8FB3)),
      (0.5, 0.5, const Color(0xFFFFB3C9)),
    ];
    for (final (y, w, col) in layers) {
      final r = Rect.fromCenter(center: Offset(s / 2, s * y), width: s * w, height: s * 0.24);
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(s * 0.06)),
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color.lerp(col, Colors.white, 0.35)!, col],
            ).createShader(r));
    }
    // Krèm anlè a + seriz + balèn.
    c.drawOval(Rect.fromCenter(center: Offset(s / 2, s * 0.4), width: s * 0.52, height: s * 0.14),
        Paint()..color = Colors.white);
    c.drawRect(Rect.fromLTWH(s * 0.47, s * 0.18, s * 0.06, s * 0.2),
        Paint()..color = const Color(0xFF2F7CF6));
    _flameAt(c, Offset(s / 2, s * 0.12), s * 0.16);
    for (final x in [0.32, 0.68]) {
      c.drawCircle(Offset(s * x, s * 0.4), s * 0.055, Paint()..color = const Color(0xFFE63950));
    }
    _highlight(c, s, x: 0.34, y: 0.56);
  }

  void _flameAt(Canvas c, Offset center, double h) {
    final p = Path()
      ..moveTo(center.dx, center.dy - h / 2)
      ..quadraticBezierTo(center.dx + h * 0.4, center.dy + h * 0.2,
          center.dx, center.dy + h / 2)
      ..quadraticBezierTo(center.dx - h * 0.4, center.dy + h * 0.2,
          center.dx, center.dy - h / 2)
      ..close();
    c.drawPath(p, Paint()..color = const Color(0xFFFFB02A));
  }

  void _balloon(Canvas c, double s) {
    final rect = Rect.fromCenter(center: Offset(s / 2, s * 0.38), width: s * 0.58, height: s * 0.68);
    c.drawOval(rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.35, -0.45),
            radius: 1.05,
            colors: const [Color(0xFFFFB3C9), Color(0xFFFF5C8A), Color(0xFFD6336C)],
            stops: const [0, 0.55, 1],
          ).createShader(rect));
    _highlight(c, s, x: 0.36, y: 0.2);
    final knot = Path()
      ..moveTo(s * 0.44, s * 0.74)
      ..lineTo(s * 0.56, s * 0.74)
      ..lineTo(s * 0.5, s * 0.82)
      ..close();
    c.drawPath(knot, Paint()..color = const Color(0xFFD6336C));
    final string = Path()
      ..moveTo(s * 0.5, s * 0.82)
      ..quadraticBezierTo(s * 0.42, s * 0.9, s * 0.52, s * 0.98);
    c.drawPath(string,
        Paint()
          ..color = const Color(0xFF8A8A93)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.025);
  }

  void _music(Canvas c, double s) {
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFB18CFF), Color(0xFF7B5CFF), Color(0xFF5A3ED1)],
      ).createShader(Rect.fromLTWH(0, 0, s, s));
    // De nòt mizik.
    for (final (x, y) in [(0.34, 0.74), (0.68, 0.62)]) {
      c.save();
      c.translate(s * x, s * y);
      c.rotate(-0.35);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 0.3, height: s * 0.22), paint);
      c.restore();
      c.drawRect(Rect.fromLTWH(s * (x + 0.11), s * (y - 0.52), s * 0.055, s * 0.52), paint);
    }
    final beam = Path()
      ..moveTo(s * 0.45, s * 0.22)
      ..lineTo(s * 0.845, s * 0.1)
      ..lineTo(s * 0.845, s * 0.24)
      ..lineTo(s * 0.45, s * 0.36)
      ..close();
    c.drawPath(beam, paint);
    _highlight(c, s, x: 0.3, y: 0.66);
  }

  void _ball(Canvas c, double s, {required bool basketball}) {
    final rect = Rect.fromCircle(center: Offset(s / 2, s * 0.48), radius: s * 0.42);
    c.drawCircle(
      rect.center,
      rect.width / 2,
      _spherePaint(rect, basketball
          ? const [Color(0xFFFFC38A), Color(0xFFFF8A2A), Color(0xFFD95F06)]
          : const [Colors.white, Color(0xFFF2F2F7), Color(0xFFC9CEDA)]),
    );
    c.save();
    c.clipPath(Path()..addOval(rect));
    final line = Paint()
      ..color = basketball ? const Color(0xFF7A3A00) : const Color(0xFF2B2B33)
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.035;
    if (basketball) {
      c.drawLine(Offset(s * 0.08, s * 0.48), Offset(s * 0.92, s * 0.48), line);
      c.drawLine(Offset(s / 2, s * 0.06), Offset(s / 2, s * 0.9), line);
      c.drawArc(Rect.fromCenter(center: Offset(s * 0.08, s * 0.48), width: s * 0.5, height: s * 0.84),
          -math.pi / 2, math.pi, false, line);
      c.drawArc(Rect.fromCenter(center: Offset(s * 0.92, s * 0.48), width: s * 0.5, height: s * 0.84),
          math.pi / 2, math.pi, false, line);
    } else {
      // Pentagòn mitan an + tach yo.
      final center = Offset(s / 2, s * 0.48);
      final pent = Path();
      for (var i = 0; i < 5; i++) {
        final a = -math.pi / 2 + i * 2 * math.pi / 5;
        final p = Offset(center.dx + math.cos(a) * s * 0.17, center.dy + math.sin(a) * s * 0.17);
        i == 0 ? pent.moveTo(p.dx, p.dy) : pent.lineTo(p.dx, p.dy);
        c.drawLine(p, Offset(center.dx + math.cos(a) * s * 0.42, center.dy + math.sin(a) * s * 0.42), line);
      }
      pent.close();
      c.drawPath(pent, Paint()..color = const Color(0xFF2B2B33));
    }
    c.restore();
    _highlight(c, s);
  }

  void _lips(Canvas c, double s) => _lipsAt(c, Offset(s / 2, s * 0.48), s * 0.78);

  void _lipsAt(Canvas c, Offset center, double w) {
    final h = w * 0.52;
    final upper = Path()
      ..moveTo(center.dx - w / 2, center.dy)
      ..cubicTo(center.dx - w * 0.28, center.dy - h * 0.62,
          center.dx - w * 0.08, center.dy - h * 0.3, center.dx, center.dy - h * 0.18)
      ..cubicTo(center.dx + w * 0.08, center.dy - h * 0.3,
          center.dx + w * 0.28, center.dy - h * 0.62, center.dx + w / 2, center.dy)
      ..cubicTo(center.dx + w * 0.25, center.dy + h * 0.08,
          center.dx - w * 0.25, center.dy + h * 0.08, center.dx - w / 2, center.dy)
      ..close();
    final lower = Path()
      ..moveTo(center.dx - w / 2, center.dy)
      ..cubicTo(center.dx - w * 0.3, center.dy + h * 0.72,
          center.dx + w * 0.3, center.dy + h * 0.72, center.dx + w / 2, center.dy)
      ..cubicTo(center.dx + w * 0.25, center.dy + h * 0.1,
          center.dx - w * 0.25, center.dy + h * 0.1, center.dx - w / 2, center.dy)
      ..close();
    final rect = Rect.fromCenter(center: center, width: w, height: h);
    c.drawPath(upper,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF7B93), Color(0xFFE63950)],
          ).createShader(rect));
    c.drawPath(lower,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF5C7A), Color(0xFFC9183A)],
          ).createShader(rect));
    c.drawOval(
      Rect.fromCenter(
          center: Offset(center.dx - w * 0.16, center.dy + h * 0.3),
          width: w * 0.34,
          height: h * 0.2),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.4)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.03),
    );
  }

  void _rose(Canvas c, double s) {
    // Tij + fèy.
    final stem = Path()
      ..moveTo(s * 0.5, s * 0.52)
      ..quadraticBezierTo(s * 0.44, s * 0.74, s * 0.52, s * 0.96);
    c.drawPath(stem,
        Paint()
          ..color = const Color(0xFF1F9D55)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.05
          ..strokeCap = StrokeCap.round);
    for (final dx in [-1, 1]) {
      c.save();
      c.translate(s * (0.5 + dx * 0.13), s * 0.78);
      c.rotate(dx * 0.7);
      c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 0.3, height: s * 0.15),
          Paint()..color = const Color(0xFF22C55E));
      c.restore();
    }
    // Flè a: petal an espiral.
    final center = Offset(s / 2, s * 0.34);
    for (var i = 0; i < 6; i++) {
      final a = i * math.pi / 3;
      c.drawCircle(
        Offset(center.dx + math.cos(a) * s * 0.15, center.dy + math.sin(a) * s * 0.13),
        s * 0.16,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.3, -0.4),
            colors: const [Color(0xFFFF8FA3), Color(0xFFE63950), Color(0xFFB3122F)],
            stops: const [0, 0.6, 1],
          ).createShader(Rect.fromCircle(center: center, radius: s * 0.3)),
      );
    }
    c.drawCircle(center, s * 0.13, Paint()..color = const Color(0xFFC9183A));
    c.drawArc(Rect.fromCircle(center: center, radius: s * 0.08),
        0.4, math.pi * 1.5, false,
        Paint()
          ..color = const Color(0xFFFF8FA3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.035
          ..strokeCap = StrokeCap.round);
    _highlight(c, s, x: 0.38, y: 0.2);
  }

  void _hundred(Canvas c, double s) {
    _text(c, '100', Offset(s * 0.46, s * 0.44), s * 0.52, const Color(0xFFE63950));
    // De ti liy anba a.
    final line = Paint()
      ..color = const Color(0xFFE63950)
      ..strokeWidth = s * 0.055
      ..strokeCap = StrokeCap.round;
    c.drawLine(Offset(s * 0.2, s * 0.74), Offset(s * 0.8, s * 0.74), line);
    c.drawLine(Offset(s * 0.28, s * 0.86), Offset(s * 0.72, s * 0.86), line);
  }
}

/// Bis rebondisman emoji a: klik sou yon gwo emoji nan chat la
/// deklanche l bò moun ki klike a, epi chanèl realtime diskisyon an
/// (ChatPresence, broadcast 'emoji-bounce') deklanche l bò lòt
/// telefòn lan tou — san nouvo SQL.
class EmojiBounceBus {
  EmojiBounceBus._();
  static final EmojiBounceBus instance = EmojiBounceBus._();
  final ValueNotifier<({String messageId, int seq})?> signal =
      ValueNotifier<({String messageId, int seq})?>(null);
  int _seq = 0;
  void bounce(String messageId) {
    _seq++;
    signal.value = (messageId: messageId, seq: _seq);
  }
}

/// Kadans/emotion yon emoji pou ti animasyon li a.
enum KenEmojiMood { happy, angry, love, sad, party, calm }

KenEmojiMood kenEmojiMoodOf(String emoji) {
  final e = KenEmoji3D._normalize(emoji);
  if (const {'😡', '🤬', '😤', '👿'}.contains(e)) return KenEmojiMood.angry;
  if (_hearts.contains(e) || const {'😍', '🥰', '😘', '😻'}.contains(e)) {
    return KenEmojiMood.love;
  }
  if (const {'😢', '😭', '🥺', '😔', '😞'}.contains(e)) return KenEmojiMood.sad;
  if (const {'🎉', '🎊', '🥳', '🎂', '🎈', '✨', '🔥'}.contains(e)) {
    return KenEmojiMood.party;
  }
  if (_faces.contains(e) || const {'👍', '👏', '🙏'}.contains(e)) {
    return KenEmojiMood.happy;
  }
  return KenEmojiMood.calm;
}

/// Animasyon semantik Ken Emoji: chak emoji bouje selon sa li fè a.
/// Ri soukous ri, avyon vole epi pran plas li, machin woule, bato
/// balanse, balon rebondi, dife flanbe, kè bat, men salye, manje
/// sote dousman, bèt balanse. Mouvman yo piti, kout, espase chak
/// 10 segond: yo pa deranje lekti, pa deplase tèks, pa chanje
/// wotè bul yo paske plas emoji a fiks nan layout la.
enum KenEmojiMotion {
  laugh, cry, angry, love, kiss, party, sleep, plane, vehicle, boat,
  ball, fire, star, hand, food, animal, nature, music, money, flag,
  object, symbol, people, face,
}

KenEmojiMotion kenEmojiMotionOf(String emoji) {
  final e = KenEmoji3D._normalize(emoji);
  String words = '', category = '';
  for (final c in kenEmojiCategories.entries) {
    for (final entry in c.value) {
      if (entry.emoji == emoji || KenEmoji3D._normalize(entry.emoji) == e) {
        words = entry.keywords.toLowerCase();
        category = c.key;
      }
    }
  }
  bool has(List<String> ns) => ns.any(words.contains);
  if (const {'😂', '🤣', '😹', '😆', '😄', '😁', '🤭'}.contains(e) ||
      has(['laugh', 'rofl', 'tears of joy'])) {
    return KenEmojiMotion.laugh;
  }
  if (const {'😢', '😭', '🥺', '😿', '😥', '😓'}.contains(e) ||
      has(['crying', 'tear'])) {
    return KenEmojiMotion.cry;
  }
  if (const {'😡', '🤬', '😤', '👿', '😠', '😾'}.contains(e) ||
      has(['angry', 'rage', 'pouting'])) {
    return KenEmojiMotion.angry;
  }
  if (const {'😘', '😚', '😙', '😽', '💋'}.contains(e) ||
      has(['kiss', 'kissing'])) {
    return KenEmojiMotion.kiss;
  }
  if (_hearts.contains(e) || const {'😍', '🥰', '😻', '🫶'}.contains(e) ||
      has(['heart', 'love'])) {
    return KenEmojiMotion.love;
  }
  if (const {'😴', '💤', '🥱', '😪'}.contains(e) ||
      has(['sleep', 'sleepy', 'zzz', 'yawn'])) {
    return KenEmojiMotion.sleep;
  }
  if (const {'✈', '🛩', '🛫', '🛬', '🚀', '🛸', '🚁'}.contains(e) ||
      has(['airplane', 'plane', 'rocket', 'helicopter', 'ufo'])) {
    return KenEmojiMotion.plane;
  }
  if (const {'⛵', '🚢', '🛳', '⛴', '🚤', '🛥', '🛶'}.contains(e) ||
      has(['ship', 'boat', 'sailboat', 'canoe', 'ferry', 'anchor'])) {
    return KenEmojiMotion.boat;
  }
  if (const {'🚗', '🚙', '🚌', '🚆', '🚲', '🏍'}.contains(e) ||
      has(['car', 'taxi', 'bus', 'train', 'tram', 'metro', 'bicycle',
      'motorcycle', 'truck', 'tractor', 'ambulance', 'scooter',
      'skateboard', 'roller skate'])) {
    return KenEmojiMotion.vehicle;
  }
  if (const {'🔥', '🧨', '🎇', '🎆', '🌋'}.contains(e) ||
      has(['fire', 'flame', 'firecracker', 'fireworks', 'volcano'])) {
    return KenEmojiMotion.fire;
  }
  if (const {'🎉', '🎊', '🥳', '🎂', '🎈', '🎁', '🪅', '🎀'}.contains(e) ||
      has(['party', 'celebration', 'confetti', 'balloon', 'gift'])) {
    return KenEmojiMotion.party;
  }
  if (const {'⚽', '🏀', '🎾', '🏈', '⚾'}.contains(e) ||
      has(['soccer', 'basketball', 'baseball', 'tennis', 'volleyball',
      'football', 'rugby', 'golf', 'ping pong', 'badminton', 'hockey',
      'cricket', 'ball', 'trophy', 'medal', 'target', 'bowling', 'boxing',
      'martial', 'ski', 'snowboard', 'surf', 'swim', 'running', 'dancing'])) {
    return KenEmojiMotion.ball;
  }
  if (const {'⭐', '🌟', '✨', '💫', '🌠', '☀', '🌞', '🌙', '🌚', '🌝'}
          .contains(e) ||
      has(['star', 'sparkle', 'sun', 'moon', 'comet'])) {
    return KenEmojiMotion.star;
  }
  if (const {'🎵', '🎶', '🎸', '🎹', '🥁'}.contains(e) ||
      has(['musical', 'music', 'guitar', 'violin', 'trumpet', 'saxophone',
      'drum', 'piano', 'microphone', 'headphone', 'radio', 'singer'])) {
    return KenEmojiMotion.music;
  }
  if (const {'💰', '💵', '💴', '💶', '💷', '🪙'}.contains(e) ||
      has(['money', 'dollar', 'euro', 'pound', 'yen', 'coin', 'banknote',
      'gem', 'diamond', 'crown'])) {
    return KenEmojiMotion.money;
  }
  if (const {'👋', '👍', '👎', '👏', '🙏', '✌', '🤟'}.contains(e) ||
      has(['hand', 'finger', 'thumb', 'fist', 'clap', 'wave', 'victory hand',
      'ok hand', 'pinched', 'love-you', 'metal', 'call me', 'writing hand',
      'nail polish', 'selfie', 'muscle', 'arm', 'leg', 'foot', 'ear',
      'nose', 'eye', 'tongue', 'mouth', 'brain', 'bone', 'tooth'])) {
    return KenEmojiMotion.hand;
  }
  if (const {'🍕', '🍔', '🍰', '☕', '🍓', '🥑', '🧋'}.contains(e)) {
    return KenEmojiMotion.food;
  }
  if (const {'🐶', '🐱', '🦁', '🐰', '🦊', '🐼'}.contains(e)) {
    return KenEmojiMotion.animal;
  }
  if (const {'🏁', '🚩', '🏳', '🏴'}.contains(e)) {
    return KenEmojiMotion.flag;
  }
  return switch (category) {
    'Food & Drink' => KenEmojiMotion.food,
    'Animals & Nature' => has(['flower', 'tree', 'leaf', 'plant', 'herb',
          'mushroom', 'cactus', 'earth', 'globe', 'rainbow', 'cloud',
          'rain', 'snow', 'ocean', 'wave', 'mountain', 'island', 'beach'])
        ? KenEmojiMotion.nature
        : KenEmojiMotion.animal,
    'Travel & Places' => KenEmojiMotion.vehicle,
    'Activities' => KenEmojiMotion.ball,
    'Objects' => KenEmojiMotion.object,
    'Symbols' => KenEmojiMotion.symbol,
    'Flags' => KenEmojiMotion.flag,
    'People & Body' => KenEmojiMotion.people,
    'Smileys & Emotion' => KenEmojiMotion.face,
    _ => _faces.contains(e) ? KenEmojiMotion.face : KenEmojiMotion.object,
  };
}

/// Gwo emoji 3D anime nan chat la: animasyon antre lè li parèt,
/// ti animasyon semantik chak 10 segond, gwo rebondisman lè yo
/// klike l (toude telefòn, pa [EmojiBounceBus]). Rezo fèb /
/// disableAnimations koupe yo nèt. Plas la fiks nan layout la.
class KenAnimatedEmoji3D extends StatefulWidget {
  const KenAnimatedEmoji3D({
    super.key,
    required this.emoji,
    required this.messageId,
    this.size = 84,
    this.motionEnabled = true,
  });

  final String emoji;
  final String messageId;
  final double size;

  /// False = rezo fèb: okenn animasyon.
  final bool motionEnabled;

  @override
  State<KenAnimatedEmoji3D> createState() => _KenAnimatedEmoji3DState();
}

class _KenAnimatedEmoji3DState extends State<KenAnimatedEmoji3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _idleTimer;
  bool _bouncing = false;

  bool get _enabled =>
      widget.motionEnabled && !MediaQuery.disableAnimationsOf(context);

  void _play() {
    if (!mounted || !_enabled || _controller.isAnimating) return;
    _bouncing = false;
    _controller.forward(from: 0);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    EmojiBounceBus.instance.signal.addListener(_onBounceSignal);
    WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    _idleTimer =
        Timer.periodic(const Duration(seconds: 10), (_) => _play());
  }

  void _onBounceSignal() {
    final signal = EmojiBounceBus.instance.signal.value;
    if (signal == null || signal.messageId != widget.messageId) return;
    if (!mounted || !_enabled) return;
    _bouncing = true;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    EmojiBounceBus.instance.signal.removeListener(_onBounceSignal);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value;
          final wave = math.sin(t * math.pi);
          final swing = math.sin(t * math.pi * 2) * wave;
          final size = widget.size;
          double dx = 0, dy = 0, scale = 1, angle = 0;
          if (_bouncing) {
            dy = -size * 0.34 * wave;
            scale = 1 + 0.16 * wave;
            angle = 0.1 * math.sin(t * math.pi * 2);
          } else {
            switch (kenEmojiMotionOf(widget.emoji)) {
              case KenEmojiMotion.laugh:
                dy = -size * 0.055 * math.sin(t * math.pi * 4).abs() * wave;
                angle = 0.11 * math.sin(t * math.pi * 4) * wave;
                scale = 1 + 0.045 * wave;
              case KenEmojiMotion.cry:
                dy = size * 0.055 * wave;
                angle = -0.045 * swing;
              case KenEmojiMotion.angry:
                dx = size * 0.032 * math.sin(t * math.pi * 10) * wave;
                scale = 1 + 0.035 * wave;
              case KenEmojiMotion.love:
                scale = 1 + 0.09 * math.sin(t * math.pi * 2).abs() * wave;
              case KenEmojiMotion.kiss:
                dx = size * 0.045 * wave;
                angle = 0.07 * wave;
                scale = 1 + 0.04 * wave;
              case KenEmojiMotion.party:
                dy = -size * 0.11 * wave;
                angle = 0.11 * swing;
                scale = 1 + 0.06 * wave;
              case KenEmojiMotion.sleep:
                dy = size * 0.035 * wave;
                angle = -0.06 * wave;
                scale = 1 + 0.025 * wave;
              case KenEmojiMotion.plane:
                dx = size * 0.16 * math.sin((t - 0.5) * math.pi);
                dy = -size * 0.09 * wave;
                angle = -0.1 * wave;
              case KenEmojiMotion.vehicle:
                dx = size * 0.13 * math.sin((t - 0.5) * math.pi);
                dy = -size * 0.018 * math.sin(t * math.pi * 6).abs() * wave;
                angle = 0.025 * swing;
              case KenEmojiMotion.boat:
                dx = size * 0.045 * swing;
                dy = -size * 0.035 * wave;
                angle = 0.09 * swing;
              case KenEmojiMotion.ball:
                dy = -size * 0.13 * math.sin(t * math.pi * 2).abs() * wave;
                angle = 0.22 * swing;
              case KenEmojiMotion.fire:
                dy = -size * 0.035 * wave;
                dx = size * 0.018 * math.sin(t * math.pi * 8) * wave;
                scale = 1 + 0.09 * wave;
                angle = 0.045 * swing;
              case KenEmojiMotion.star:
                scale = 1 + 0.1 * wave;
                angle = 0.16 * swing;
              case KenEmojiMotion.hand:
                angle = 0.14 * math.sin(t * math.pi * 4) * wave;
                dy = -size * 0.035 * wave;
              case KenEmojiMotion.food:
                dy = -size * 0.065 * wave;
                angle = 0.055 * swing;
                scale = 1 + 0.035 * wave;
              case KenEmojiMotion.animal:
                dy = -size * 0.075 * math.sin(t * math.pi * 2).abs() * wave;
                angle = 0.055 * swing;
              case KenEmojiMotion.nature:
                angle = 0.07 * swing;
                dy = -size * 0.025 * wave;
              case KenEmojiMotion.music:
                dy = -size * 0.07 * math.sin(t * math.pi * 4).abs() * wave;
                angle = 0.09 * swing;
              case KenEmojiMotion.money:
                dy = -size * 0.06 * wave;
                scale = 1 + 0.07 * wave;
                angle = 0.05 * swing;
              case KenEmojiMotion.flag:
                angle = 0.09 * swing;
                dx = size * 0.03 * swing;
              case KenEmojiMotion.object:
                dy = -size * 0.05 * wave;
                scale = 1 + 0.045 * wave;
              case KenEmojiMotion.symbol:
                scale = 1 + 0.075 * wave;
                angle = 0.04 * swing;
              case KenEmojiMotion.people:
                dy = -size * 0.055 * wave;
                angle = 0.06 * swing;
              case KenEmojiMotion.face:
                angle = 0.075 * swing;
                dy = -size * 0.04 * wave;
            }
          }
          return Transform.translate(
            offset: Offset(dx, dy),
            child: Transform.rotate(
              angle: angle,
              child: Transform.scale(scale: scale, child: child),
            ),
          );
        },
        child: KenEmoji3D(widget.emoji, size: widget.size),
      ),
    );
  }
}
