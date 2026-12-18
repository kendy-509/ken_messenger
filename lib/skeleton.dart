import 'package:flutter/material.dart';

/// Skeleton lejè olye spinner sou lis yo (style WhatsApp):
/// fòm kontni an parèt touswit, done yo ranplase l san sote.
class SkeletonRows extends StatelessWidget {
  const SkeletonRows({super.key, required this.dark, this.rows = 6});
  final bool dark;
  final int rows;

  @override
  Widget build(BuildContext context) {
    final base = dark ? const Color(0xFF1C1C21) : const Color(0xFFECECF0);
    return Column(
      children: [
        for (var i = 0; i < rows; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: base,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 14,
                        width: 130.0 + (i % 3) * 34,
                        decoration: BoxDecoration(
                          color: base,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        height: 11,
                        width: 84.0 + (i % 2) * 40,
                        decoration: BoxDecoration(
                          color: base,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Skeleton tab jwèt la: ba skor + kat gri yo.
class SkeletonBoard extends StatelessWidget {
  const SkeletonBoard({super.key, required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final base = dark ? const Color(0xFF1C1C21) : const Color(0xFFECECF0);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        children: [
          Container(
            height: 44,
            decoration: BoxDecoration(
              color: base,
              borderRadius: BorderRadius.circular(22),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 4; i++)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  width: 58,
                  height: 82,
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Skeleton bul diskisyon yo: fòm mesaj yo parèt touswit pandan
/// chajman an, olye ekran vid la. Pa gen spinner.
class SkeletonBubbles extends StatelessWidget {
  const SkeletonBubbles({super.key, required this.dark});
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final base = dark ? const Color(0xFF1C1C21) : const Color(0xFFECECF0);
    final widths = [0.52, 0.68, 0.44, 0.60, 0.38, 0.56];
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < widths.length; i++)
              Align(
                alignment:
                    i.isEven ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: MediaQuery.sizeOf(context).width * widths[i],
                  height: 44,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: base,
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
