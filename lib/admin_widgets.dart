import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'admin_service.dart';
import 'app_settings.dart';

/// Badj admin lan jan modèl Kendy a: so ble ak gwo koche blan an,
/// tit « Admin » bò non an. Li parèt sèlman si sèvè a di moun lan
/// admin vre (tab admin_users) — kliyan an pa ka foje l.
const adminBlue = Color(0xFF1D9BF0);
const adminGold = Color(0xFFF5B301);

class AdminBadge extends StatelessWidget {
  const AdminBadge({super.key, this.size = 18});

  final double size;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SealPainter(),
    );
  }
}

/// So a: fòm zetwal won (scalloped) ble, koche blan gra nan mitan.
class _SealPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outer = size.width / 2;
    final inner = outer * 0.82;
    const points = 12;
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = (i / (points * 2)) * math.pi * 2 - math.pi / 2;
      final point = Offset(
        center.dx + radius * math.cos(angle),
        center.dy + radius * math.sin(angle),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(
      path,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF3DB9F5), Color(0xFF1D7BF0)],
        ).createShader(Rect.fromCircle(center: center, radius: outer)),
    );
    final check = Path()
      ..moveTo(center.dx - outer * 0.42, center.dy + outer * 0.02)
      ..lineTo(center.dx - outer * 0.12, center.dy + outer * 0.34)
      ..lineTo(center.dx + outer * 0.46, center.dy - outer * 0.36);
    canvas.drawPath(
      check,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = outer * 0.30
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Ti tit « Admin » ble bò badj la.
class AdminTitleChip extends StatelessWidget {
  const AdminTitleChip({super.key, this.fontSize = 11});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: adminBlue.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: adminBlue.withValues(alpha: 0.45)),
      ),
      child: Text(
        AppSettings.instance.t('adminTitle'),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: adminBlue,
          height: 1.1,
        ),
      ),
    );
  }
}

/// Non + badj + tit Admin (si moun lan admin sou sèvè a).
/// Sèvi toupatou non an parèt: lis, chat, pwofil, panel.
class AdminNameRow extends StatelessWidget {
  const AdminNameRow({
    super.key,
    required this.name,
    required this.isAdmin,
    required this.style,
    this.badgeSize = 17,
    this.showTitle = true,
    this.alignment = MainAxisAlignment.start,
  });

  final String name;
  final bool isAdmin;
  final TextStyle style;
  final double badgeSize;
  final bool showTitle;
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: alignment,
      children: [
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        if (isAdmin) ...[
          const SizedBox(width: 5),
          AdminBadge(size: badgeSize),
          if (showTitle) ...[
            const SizedBox(width: 5),
            const AdminTitleChip(),
          ],
        ],
      ],
    );
  }
}

/// Menm bagay la, men li li wòl la dirèkteman sou sèvè a (notifier a)
/// pou ekran ki pa gen isAdmin an paramèt (chat, pwofil moun).
class LiveAdminNameRow extends StatelessWidget {
  const LiveAdminNameRow({
    super.key,
    required this.userId,
    required this.name,
    required this.style,
    this.badgeSize = 17,
    this.showTitle = true,
    this.alignment = MainAxisAlignment.start,
  });

  final String? userId;
  final String name;
  final TextStyle style;
  final double badgeSize;
  final bool showTitle;
  final MainAxisAlignment alignment;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<String>>(
      valueListenable: AdminService.instance.adminIdsNotifier,
      builder: (context, adminIds, _) => AdminNameRow(
        name: name,
        isAdmin: userId != null && adminIds.contains(userId),
        style: style,
        badgeSize: badgeSize,
        showTitle: showTitle,
        alignment: alignment,
      ),
    );
  }
}

/// Ti sèk Support ble (34, yon ti kras pi gwo pase rechèch la) anlè
/// adwat akèy la, separe byen ak rechèch la (okenn kouvri): kas
/// ekoutè nan mitan, ti etikèt kout « Support » anlè l, byen chita
/// nan pwòp espas
/// li pou moun konnen se la yo ekri admin lan, chif mesaj poko li
/// sou li, li rebondi lè gen nouvo mesaj, li kanpe lè yo li yo.
class SupportButton extends StatefulWidget {
  const SupportButton({
    super.key,
    required this.dark,
    required this.onTap,
  });

  final bool dark;
  final VoidCallback onTap;

  @override
  State<SupportButton> createState() => _SupportButtonState();
}

class _SupportButtonState extends State<SupportButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bounce = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 560),
  );
  late final Stream<int> _unreadStream =
      AdminService.instance.supportUnreadStream();
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    AdminService.instance.loadAdminIds();
  }

  @override
  void dispose() {
    _bounce.dispose();
    super.dispose();
  }

  void _syncBounce(int unread) {
    if (unread == _unread) return;
    _unread = unread;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (unread > 0) {
        if (!_bounce.isAnimating) _bounce.repeat(reverse: true);
      } else {
        _bounce.stop();
        _bounce.value = 0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return StreamBuilder<int>(
      stream: _unreadStream,
      builder: (context, snapshot) {
        final unread = snapshot.data ?? _unread;
        _syncBounce(unread);
        return Tooltip(
          message: t('adminChannel'),
          child: GestureDetector(
            onTap: widget.onTap,
            child: AnimatedBuilder(
              animation: _bounce,
              builder: (context, child) {
                final dy = unread > 0
                    ? -4.0 * Curves.easeInOut.transform(_bounce.value)
                    : 0.0;
                return Transform.translate(
                  offset: Offset(0, dy),
                  child: child,
                );
              },
              // Pwòp espas li (54 lajè): etikèt la pa janm soti deyò
              // pou kouvri rechèch la ki bò kote l.
              child: SizedBox(
                width: 54,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Etikèt kout anlè ikon an, byen chita: moun konnen
                    // se la yo ekri admin lan.
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1565D8),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.9),
                          width: 1.5,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color:
                                const Color(0xFF1D7BF0).withValues(alpha: 0.45),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        t('support'),
                        softWrap: false,
                        style: const TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [Color(0xFF4FC3F7), Color(0xFF1565D8)],
                            ),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.85),
                              width: 2,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF1D7BF0)
                                    .withValues(alpha: 0.45),
                                blurRadius: 12,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.headset_mic_rounded,
                                size: 17,
                                color: Color(0xFF1D7BF0),
                              ),
                            ),
                          ),
                        ),
                        if (unread > 0)
                          Positioned(
                            right: -5,
                            top: -5,
                            child: Container(
                              constraints: const BoxConstraints(
                                  minWidth: 18, minHeight: 18),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 5),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE5484D),
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: Colors.white, width: 2),
                                boxShadow: [
                                  BoxShadow(
                                    color: const Color(0xFFE5484D)
                                        .withValues(alpha: 0.5),
                                    blurRadius: 8,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: Text(
                                  unread > 99 ? '99+' : '$unread',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    height: 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
