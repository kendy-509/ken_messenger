import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'app_settings.dart';

import 'login_page.dart';
import 'nav.dart';

/// Entèfas 1: modèl Kendy a 100% — fon karo gri, 3 kat foto,
/// gwo kat blan anba, bouton nwa « Commencer ».
class WelcomePage extends StatefulWidget {
  const WelcomePage({super.key});

  @override
  State<WelcomePage> createState() => _WelcomePageState();
}

class _WelcomePageState extends State<WelcomePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<double> _rise;
  late final Animation<double> _float;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..forward();
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _rise = Tween<double>(begin: 40, end: 0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _float = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.3, 1, curve: Curves.easeOutBack),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _start() {
    safePush(context,
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 650),
        pageBuilder: (_, __, ___) => const LoginPage(),
        transitionsBuilder: (_, animation, __, child) {
          final curved =
              CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.06),
                end: Offset.zero,
              ).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    return RootPopScope(child: Scaffold(
      backgroundColor: const Color(0xFFF4F4F2),
      body: Stack(
        children: [
          const Positioned.fill(child: _GridBackground()),
          SafeArea(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return Opacity(
                  opacity: _fade.value,
                  child: Transform.translate(
                    offset: Offset(0, _rise.value),
                    child: Column(
                      children: [
                        const SizedBox(height: 28),
                        const Text(
                          'KEN MESSENGER',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 6,
                            color: Color(0xFF111111),
                          ),
                        ),
                        SizedBox(height: size.height * 0.045),
                        _PhotoCards(progress: _float.value),
                        const Spacer(),
                        _BottomCard(onStart: _start),
                        const SizedBox(height: 18),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ));
  }
}

class _GridBackground extends StatelessWidget {
  const _GridBackground();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _GridPainter());
  }
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE3E3DF)
      ..strokeWidth = 1;
    const step = 92.0;
    for (var x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (var y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _PhotoCards extends StatelessWidget {
  const _PhotoCards({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final centerW = width * 0.46;
    final centerH = centerW * 1.32;
    final sideW = width * 0.34;
    final sideH = sideW * 1.32;
    final spread = (1 - progress.clamp(0.0, 1.0)) * 26;
    return SizedBox(
      height: centerH + 14,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(-(centerW * 0.62) + spread, 16),
            child: Transform.rotate(
              angle: -6 * math.pi / 180,
              child: _Card(
                asset: 'assets/images/welcome_left.jpg',
                width: sideW,
                height: sideH,
              ),
            ),
          ),
          Transform.translate(
            offset: Offset(centerW * 0.62 - spread, 16),
            child: Transform.rotate(
              angle: 6 * math.pi / 180,
              child: _Card(
                asset: 'assets/images/welcome_right.jpg',
                width: sideW,
                height: sideH,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.92 + 0.08 * progress.clamp(0.0, 1.0),
            child: _Card(
              asset: 'assets/images/welcome_center.jpg',
              width: centerW,
              height: centerH,
              elevated: true,
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.asset,
    required this.width,
    required this.height,
    this.elevated = false,
  });

  final String asset;
  final double width;
  final double height;
  final bool elevated;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: elevated ? 0.20 : 0.12),
            blurRadius: elevated ? 28 : 18,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Image.asset(asset, fit: BoxFit.cover),
      ),
    );
  }
}

class _BottomCard extends StatelessWidget {
  const _BottomCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 18),
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 22),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(34),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppSettings.instance.t('welcomeTitle'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 27,
              height: 1.18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF111111),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            AppSettings.instance.t('welcomeSub'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.45,
              color: Color(0xFF8A8A86),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _bar(active: true),
              _bar(),
              _bar(),
              _bar(),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton(
              onPressed: onStart,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF0A0A0A),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
                textStyle: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text(AppSettings.instance.t('start')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar({bool active = false}) {
    return Container(
      width: active ? 26 : 16,
      height: 4,
      margin: const EdgeInsets.symmetric(horizontal: 3),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF111111) : const Color(0xFFDEDEDA),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
