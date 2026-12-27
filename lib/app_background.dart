import 'package:flutter/material.dart';

import 'admin_service.dart';
import 'cached_image.dart';

/// Fond Akèy / Pwofil: foto admin lan chwazi nan panel la (sèvè,
/// an tan reyèl pou tout moun), oswa fond defò a si admin lan
/// poko mete youn / li remete defò a. Pa gen flash: fond defò a
/// parèt enstantane, foto sèvè a pran plas li lè l pare (kach disk).
class AppBackground extends StatefulWidget {
  const AppBackground({
    super.key,
    required this.bgKey,
    required this.asset,
    required this.dark,
  });

  /// 'home' | 'profile'
  final String bgKey;
  final String asset;
  final bool dark;

  @override
  State<AppBackground> createState() => _AppBackgroundState();
}

class _AppBackgroundState extends State<AppBackground> {
  late final Stream<AppBackgrounds> _stream = AdminService.instance
      .backgroundsStream();

  Widget _defaultBackground() {
    return Image.asset(
      widget.asset,
      fit: BoxFit.cover,
      color: widget.dark ? Colors.black.withValues(alpha: 0.82) : null,
      colorBlendMode: widget.dark ? BlendMode.darken : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<AppBackgrounds>(
      stream: _stream,
      // Premye frame lan: fond kach la touswit, pa fond defò a.
      initialData: AdminService.instance.cachedBackgrounds,
      builder: (context, snapshot) {
        final backgrounds =
            snapshot.data ?? AdminService.instance.cachedBackgrounds;
        final url = widget.bgKey == 'home'
            ? backgrounds?.homeUrl
            : backgrounds?.profileUrl;
        if (url == null || url.isEmpty) return _defaultBackground();
        return Stack(
          fit: StackFit.expand,
          children: [
            CachedNetImage(
              url: url,
              fit: BoxFit.cover,
              cacheWidth: 1440,
              permanent: true,
              placeholder: _defaultBackground(),
              errorWidget: _defaultBackground(),
            ),
            // Vwal lejè pou tèks la rete lizib sou nenpòt foto:
            // blan an mòd klè, nwa an mòd sonm.
            ColoredBox(
              color: widget.dark
                  ? Colors.black.withValues(alpha: 0.62)
                  : Colors.white.withValues(alpha: 0.22),
            ),
          ],
        );
      },
    );
  }
}
