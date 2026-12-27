import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';

/// Avatar defo Ken Messenger (koreksyon 2026-12-26): foto a si
/// genyen, sinon SILWÈT MOUN nan (person_rounded) sou fon gri
/// #DFE5E9 (klè) / #2A343E (nwa) — pa janm lèt inisyal (M, L...)
/// ankò, jan WhatsApp. Erè foto / foto k ap chaje: silwèt la
/// rete, okenn lèt pa flache.
class KenAvatar extends StatelessWidget {
  const KenAvatar({
    super.key,
    required this.radius,
    this.photoUrl,
    this.dark,
    this.ringColor,
  });

  final double radius;
  final String? photoUrl;

  /// Mòd nwa a; null = swiv reglaj app la (AppSettings.dark).
  final bool? dark;

  /// Bag koulè otou a (jwèt yo: koulè jwè a), si genyen.
  final Color? ringColor;

  static const Color lightBackground = Color(0xFFDFE5E9);
  static const Color darkBackground = Color(0xFF2A343E);
  static const Color lightSilhouette = Color(0xFF8A9BA5);
  static const Color darkSilhouette = Color(0xFF9AA8B5);

  @override
  Widget build(BuildContext context) {
    final override = dark;
    if (override != null) return _build(override);
    return ValueListenableBuilder<bool>(
      valueListenable: AppSettings.instance.dark,
      builder: (context, isDark, _) => _build(isDark),
    );
  }

  Widget _build(bool isDark) {
    final size = radius * 2;
    final silhouette = Container(
      width: size,
      height: size,
      color: isDark ? darkBackground : lightBackground,
      alignment: Alignment.center,
      child: Icon(
        Icons.person_rounded,
        size: radius * 1.35,
        color: isDark ? darkSilhouette : lightSilhouette,
      ),
    );
    final url = photoUrl;
    final core = (url == null || url.isEmpty)
        ? silhouette
        : CachedNetImage(
            url: url,
            width: size,
            height: size,
            fit: BoxFit.cover,
            // Yon sèl bucket dekodaj pou tout avatar: dekodaj
            // prechaje demaraj la koresponn, foto a parèt
            // enstantane san re-dekode / sèk vid.
            cacheWidth: CachedImageCache.avatarDecodeWidth,
            permanent: true,
            // Pandan foto a ap soti nan kach la: silwèt la, pa lèt.
            placeholder: silhouette,
            errorWidget: silhouette,
          );
    final avatar = ClipOval(
      child: SizedBox(width: size, height: size, child: core),
    );
    if (ringColor == null) return avatar;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: ringColor!, width: 2.4),
        boxShadow: [
          BoxShadow(
            color: ringColor!.withValues(alpha: 0.35),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: avatar,
    );
  }
}
