import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'admin_questions.dart';
import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'cached_image.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'skeleton.dart';
import 'ui_polish.dart';

/// Panel admin Ken Messenger (sèl Kendy, wòl sou sèvè a):
/// diskisyon paralèl yo (mesaj chan anvlòp la), itilizatè + bloke/
/// debloke, rapò moun voye yo, anons ofisyèl, estatistik.
/// Admin lan pa li mesaj prive moun: sèlman rapò + chan anvlòp la.
const _blue = Color(0xFF2F7CF6);

class _Palette {
  const _Palette(this.dark);
  final bool dark;
  Color get bg => dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9);
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get card => dark ? const Color(0xFF17171B) : Colors.white;
  Color get field => dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);
}

String _dateLabel(DateTime at) {
  final d = at.day.toString().padLeft(2, '0');
  final m = at.month.toString().padLeft(2, '0');
  return '$d/$m ${at.year} · ${formatChatTime(at)}';
}

/// Banyè anons ofisyèl la ant Statut ak Discussions sou akèy la:
/// dènye anons lan + badj lè gen nouvo. Peze l louvri chan anons la.
class AnnouncementBanner extends StatefulWidget {
  const AnnouncementBanner({super.key, required this.dark});

  final bool dark;

  @override
  State<AnnouncementBanner> createState() => _AnnouncementBannerState();
}

class _AnnouncementBannerState extends State<AnnouncementBanner> {
  late final Stream<AnnouncementBannerData> _stream =
      AdminService.instance.announcementBannerStream();

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return StreamBuilder<AnnouncementBannerData>(
      stream: _stream,
      builder: (context, snapshot) {
        final latest = snapshot.data?.latest;
        if (latest == null) return const SizedBox.shrink();
        final unread = snapshot.data?.unread ?? 0;
        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: GestureDetector(
            onTap: () => safePush(
              context,
              MaterialPageRoute<void>(
                builder: (_) => AnnouncementsPage(dark: dark),
              ),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: dark
                      ? const [Color(0xFF14304D), Color(0xFF17171B)]
                      : const [Color(0xFFE3F0FE), Colors.white],
                ),
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: _blue.withValues(alpha: 0.35)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: const BoxDecoration(
                      color: _blue,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.campaign_rounded,
                      size: 23,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                t('announcements'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _blue,
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            const AdminBadge(size: 15),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          latest.title.isEmpty ? latest.body : latest.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: fg,
                          ),
                        ),
                        Text(
                          _dateLabel(latest.createdAt),
                          style: TextStyle(fontSize: 12, color: sub),
                        ),
                      ],
                    ),
                  ),
                  if (latest.imageUrl != null) ...[
                    const SizedBox(width: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: CachedNetImage(
                        url: latest.imageUrl!,
                        width: 52,
                        height: 52,
                      ),
                    ),
                  ],
                  if (unread > 0) ...[
                    const SizedBox(width: 10),
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 23,
                        minHeight: 23,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: _blue,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _blue.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          unread > 99 ? '99+' : '$unread',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Monte dousman (Motion): kat anons yo antre youn apre lòt.
class _AnnRise extends StatelessWidget {
  const _AnnRise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 16 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Chan anons ofisyèl la: sèl admin pibliye/siprime, tout moun li,
/// yo pa ka reponn. Foto anons la parèt gwo pou tout moun.
/// Siprime = efase sou sèvè a pou tout moun, foto a tou.
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key, required this.dark});

  final bool dark;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  late final Stream<List<Announcement>> _stream =
      AdminService.instance.announcementsStream();
  final Set<String> _markedIds = {};
  bool _publishing = false;

  @override
  void initState() {
    super.initState();
    AdminService.instance.loadAdminIds();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kenSystemUiStyle(dark: dark, background: p.bg),
      child: Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.fg,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, size: 26, color: p.fg),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                t('announcements'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
              ),
            ),
            const SizedBox(width: 6),
            const AdminBadge(size: 19),
          ],
        ),
      ),
      floatingActionButton: ValueListenableBuilder<Set<String>>(
        valueListenable: AdminService.instance.adminIdsNotifier,
        builder: (context, _, __) => AdminService.instance.iAmAdmin
            ? FloatingActionButton.extended(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                onPressed: _publishing ? null : () => _publish(context),
                icon: const Icon(Icons.campaign_rounded),
                label: Text(t('announcementNew')),
              )
            : const SizedBox.shrink(),
      ),
      body: StreamBuilder<List<Announcement>>(
        stream: _stream,
        builder: (context, snapshot) {
          final list = snapshot.data ?? const <Announcement>[];
          if (snapshot.hasData && list.isNotEmpty) {
            final fresh =
                list.where((a) => !_markedIds.contains(a.id)).toList();
            if (fresh.isNotEmpty) {
              _markedIds.addAll(fresh.map((a) => a.id));
              unawaited(
                AdminService.instance.markAnnouncementsRead(fresh).catchError((
                  _,
                ) {
                  _markedIds.removeAll(fresh.map((a) => a.id));
                }),
              );
            }
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 96),
            children: [
              _AnnRise(index: 0, child: _header(p, t)),
              const SizedBox(height: 16),
              if (snapshot.hasData && list.isEmpty)
                _AnnRise(
                  index: 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 22,
                      vertical: 38,
                    ),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.campaign_rounded,
                            size: 32,
                            color: _blue,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          t('noAnnouncement'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15.5, color: p.sub),
                        ),
                      ],
                    ),
                  ),
                ),
              for (var i = 0; i < list.length; i++) ...[
                _AnnRise(index: i + 1, child: _card(p, t, list[i])),
                if (i < list.length - 1) const SizedBox(height: 14),
              ],
            ],
          );
        },
      ),
      ),
    );
  }

  Widget _header(_Palette p, String Function(String) t) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2F7CF6), Color(0xFF7B61FF)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(
              Icons.campaign_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              t('announcementChannelSubtitle'),
              style: TextStyle(
                fontSize: 15.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: Colors.white.withValues(alpha: 0.95),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(_Palette p, String Function(String) t, Announcement a) {
    return AnnouncementCard(
      announcement: a,
      dark: widget.dark,
      isAdmin: AdminService.instance.iAmAdmin,
      onDelete: () => _delete(context, a),
    );
  }

  Future<void> _publish(BuildContext context) async {
    if (_publishing) return;
    final t = AppSettings.instance.t;
    final result = await safeShowModalBottomSheet<_AnnouncementDraft>(
      context: context,
      isScrollControlled: true,
      guardKey: 'announcement-publish',
      backgroundColor: Colors.transparent,
      builder: (_) => _PublishAnnouncementSheet(dark: widget.dark),
    );
    if (result == null || !context.mounted) return;
    _publishing = true;
    if (mounted) setState(() {});
    try {
      await AdminService.instance.publishAnnouncement(
        title: result.title,
        body: result.body,
        images: result.images,
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      _publishing = false;
      if (mounted) setState(() {});
    }
  }

  Future<void> _delete(BuildContext context, Announcement a) async {
    final t = AppSettings.instance.t;
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Text(t('deleteAnnouncementConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(context, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64545),
            ),
            child: Text(t('deleteForEveryone')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AdminService.instance.deleteAnnouncement(a);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }
}

/// Foto anons la antye, pwopòsyon natirèl li, okenn koupe:
/// tout lajè kat la, wotè a swiv foto a (maxHeight 320, san
/// fwòte blan dèyè l). Tape l louvri visualiseur plen an.
class AnnouncementPhoto extends StatelessWidget {
  const AnnouncementPhoto({
    super.key,
    required this.url,
    required this.title,
    required this.body,
    required this.dark,
    @visibleForTesting this.debugChild,
  });

  final String url;
  final String title;
  final String body;
  final bool dark;

  /// Sèlman pou tès yo: ranplase foto rezo a.
  final Widget? debugChild;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return GestureDetector(
      key: const ValueKey('announcement-photo'),
      onTap: () => safePush(
        context,
        MaterialPageRoute<void>(
          builder: (_) => AnnouncementPhotoViewerPage(
            urls: [url],
            title: title,
            body: body,
          ),
        ),
      ),
      child: Stack(
        children: [
          // San fwòte blan dèyè foto a: kat la menm koulè a,
          // foto a maxHeight 320, tape l = plen ekran.
          ConstrainedBox(
            constraints: const BoxConstraints(
              maxHeight: 320,
              minWidth: double.infinity,
            ),
            child: debugChild ??
                CachedNetImage(
                  url: url,
                  width: double.infinity,
                  fit: BoxFit.contain,
                  cacheWidth: 1080,
                  placeholder: SizedBox(
                    height: 220,
                    child: Center(
                      child: Icon(
                        Icons.campaign_rounded,
                        size: 40,
                        color: _blue.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                  errorWidget: SizedBox(
                    height: 220,
                    child: Center(
                      child: Icon(
                        Icons.image_not_supported_outlined,
                        size: 40,
                        color: p.sub,
                      ),
                    ),
                  ),
                ),
          ),
          Positioned(
            right: 12,
            bottom: 12,
            child: Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.5),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.fullscreen_rounded,
                color: Colors.white,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Visualiseur foto anons plen ekran, menm modèl diskisyon an:
/// fond nwa, foto antye, pinch-zoom, lage dwèt la dezoume,
/// tit + mesaj an lejand anba.
class AnnouncementPhotoViewerPage extends StatefulWidget {
  const AnnouncementPhotoViewerPage({
    super.key,
    required this.urls,
    this.initialIndex = 0,
    required this.title,
    required this.body,
    @visibleForTesting this.debugChild,
  });

  final List<String> urls;
  final int initialIndex;
  final String title;
  final String body;
  final Widget? debugChild;

  @override
  State<AnnouncementPhotoViewerPage> createState() =>
      _AnnouncementPhotoViewerPageState();
}

class _AnnouncementPhotoViewerPageState
    extends State<AnnouncementPhotoViewerPage> {
  final _zoomController = TransformationController();
  late final PageController _pageController =
      PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _zoomController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasLegend = widget.title.isNotEmpty || widget.body.isNotEmpty;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: PageView.builder(
              controller: _pageController,
              itemCount: widget.urls.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (context, i) => InteractiveViewer(
                transformationController: _zoomController,
                maxScale: 4,
                onInteractionEnd: (_) {
                  // Lage dwèt la: foto a retounen nòmal touswit.
                  _zoomController.value = Matrix4.identity();
                },
                child: Center(
                  child: widget.debugChild ??
                      CachedNetImage(
                        url: widget.urls[i],
                        fit: BoxFit.contain,
                        cacheWidth: 1440,
                      ),
                ),
              ),
            ),
          ),
          if (widget.urls.length > 1)
            Positioned(
              top: 8,
              right: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${_index + 1}/${widget.urls.length}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          if (hasLegend)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (widget.title.isNotEmpty)
                        Text(
                          widget.title,
                          style: const TextStyle(
                            fontSize: 19,
                            height: 1.3,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      if (widget.body.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          widget.body,
                          style: TextStyle(
                            fontSize: 15,
                            height: 1.45,
                            color: Colors.white.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Carousel foto anons la: defile/slide pou wè lòt foto yo,
/// chak foto antye pwopòsyon natirèl (contain, okenn koupe),
/// endikatè pwen + kontè, tape louvri visualiseur plen an
/// sou foto aktyèl la.
class AnnouncementPhotoCarousel extends StatefulWidget {
  const AnnouncementPhotoCarousel({
    super.key,
    required this.urls,
    required this.title,
    required this.body,
    required this.dark,
    @visibleForTesting this.debugChildren,
  });

  final List<String> urls;
  final String title;
  final String body;
  final bool dark;
  final List<Widget>? debugChildren;

  @override
  State<AnnouncementPhotoCarousel> createState() =>
      _AnnouncementPhotoCarouselState();
}

class _AnnouncementPhotoCarouselState extends State<AnnouncementPhotoCarousel> {
  final _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(widget.dark);
    return Stack(
      children: [
        SizedBox(
          width: double.infinity,
          height: 320,
          child: PageView.builder(
            key: const ValueKey('announcement-carousel'),
            controller: _controller,
            itemCount: widget.urls.length,
            onPageChanged: (i) => setState(() => _index = i),
            itemBuilder: (context, i) => GestureDetector(
              onTap: () => safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => AnnouncementPhotoViewerPage(
                    urls: widget.urls,
                    initialIndex: i,
                    title: widget.title,
                    body: widget.body,
                  ),
                ),
              ),
              child: Center(
                child: widget.debugChildren?[i] ??
                    CachedNetImage(
                      url: widget.urls[i],
                      width: double.infinity,
                      height: 320,
                      fit: BoxFit.contain,
                      cacheWidth: 1080,
                      placeholder: Center(
                        child: Icon(
                          Icons.campaign_rounded,
                          size: 40,
                          color: _blue.withValues(alpha: 0.45),
                        ),
                      ),
                      errorWidget: Center(
                        child: Icon(
                          Icons.image_not_supported_outlined,
                          size: 40,
                          color: p.sub,
                        ),
                      ),
                    ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${_index + 1}/${widget.urls.length}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 12,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < widget.urls.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _index ? 20 : 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: i == _index
                        ? _blue
                        : Colors.white.withValues(alpha: 0.75),
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(color: Colors.black26, blurRadius: 4),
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

/// Kat yon anons: foto antye anlè, tit la an premye gwo,
/// mesaj lizib, Admin + dat an ti liy diskrè anba.
class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({
    super.key,
    required this.announcement,
    required this.dark,
    required this.isAdmin,
    this.onDelete,
    @visibleForTesting this.debugPhotoChild,
  });

  final Announcement announcement;
  final bool dark;
  final bool isAdmin;
  final VoidCallback? onDelete;
  final Widget? debugPhotoChild;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    final a = announcement;
    return Container(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: _blue.withValues(alpha: 0.22)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (a.photos.length > 1)
            AnnouncementPhotoCarousel(
              urls: a.photos,
              title: a.title,
              body: a.body,
              dark: dark,
            )
          else if (a.photos.isNotEmpty)
            AnnouncementPhoto(
              url: a.photos.first,
              title: a.title,
              body: a.body,
              dark: dark,
              debugChild: debugPhotoChild,
            ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (a.title.isNotEmpty)
                  Text(
                    a.title,
                    style: TextStyle(
                      fontSize: 20,
                      height: 1.3,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                if (a.body.isNotEmpty) ...[
                  if (a.title.isNotEmpty) const SizedBox(height: 7),
                  Text(
                    a.body,
                    style: TextStyle(
                      fontSize: 15.5,
                      color: p.fg,
                      height: 1.5,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    const AdminBadge(size: 16),
                    const SizedBox(width: 5),
                    Text(
                      t('adminTitle'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: adminBlue,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _dateLabel(a.createdAt),
                      style: TextStyle(fontSize: 12, color: p.sub),
                    ),
                    const Spacer(),
                    if (isAdmin)
                      IconButton(
                        onPressed: onDelete,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 21,
                          color: Color(0xFFE5484D),
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnnouncementDraft {
  const _AnnouncementDraft({
    required this.title,
    required this.body,
    this.images = const [],
  });

  final String title;
  final String body;
  final List<List<int>> images;
}

/// Fèy piblikasyon an: gwo chan klè, foto opsyonèl ak apèsi,
/// bouton pibliye anba. Tit obligatwa, mesaj oswa foto obligatwa.
class _PublishAnnouncementSheet extends StatefulWidget {
  const _PublishAnnouncementSheet({required this.dark});

  final bool dark;

  @override
  State<_PublishAnnouncementSheet> createState() =>
      _PublishAnnouncementSheetState();
}

class _PublishAnnouncementSheetState extends State<_PublishAnnouncementSheet> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final List<List<int>> _images = [];
  final PageController _previewController = PageController();
  int _previewIndex = 0;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _previewController.dispose();
    super.dispose();
  }

  bool get _canPublish =>
      _title.text.trim().isNotEmpty &&
      (_body.text.trim().isNotEmpty || _images.isNotEmpty);

  Future<void> _pickPhotos() async {
    final picked = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 1600,
      maxHeight: 1600,
      limit: 10 - _images.length,
    );
    if (picked.isEmpty || !mounted) return;
    final all = <List<int>>[];
    for (final file in picked) {
      all.add(await file.readAsBytes());
    }
    if (!mounted) return;
    setState(() => _images.addAll(all.take(10 - _images.length)));
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(widget.dark);
    final t = AppSettings.instance.t;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    InputDecoration fieldDecoration(String hint) => InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: p.sub),
          filled: true,
          fillColor: p.field,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(18),
            borderSide: BorderSide.none,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 17,
          ),
        );
    return Container(
      margin: EdgeInsets.only(bottom: bottom),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: p.sub.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _blue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.campaign_rounded,
                      color: _blue,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    t('announcementNew'),
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _title,
                autofocus: true,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.fg,
                ),
                decoration: fieldDecoration(t('announcementTitle')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _body,
                maxLines: 6,
                minLines: 4,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 15.5, height: 1.45, color: p.fg),
                decoration: fieldDecoration(t('announcementBody')),
              ),
              const SizedBox(height: 14),
              if (_images.isEmpty)
                GestureDetector(
                  onTap: _pickPhotos,
                  child: Container(
                    height: 92,
                    decoration: BoxDecoration(
                      color: p.field,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _blue.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_rounded,
                          color: _blue,
                          size: 26,
                        ),
                        const SizedBox(width: 10),
                        Text(
                          t('announcementAddPhotos'),
                          style: const TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: _blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                // Apèsi a menm jan ak rezilta reyèl la: foto antye,
                // defile pou wè lòt yo, kontè 1/N.
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    children: [
                      Container(
                        width: double.infinity,
                        height: 420,
                        color: p.field,
                        child: PageView.builder(
                          controller: _previewController,
                          itemCount: _images.length,
                          onPageChanged: (i) =>
                              setState(() => _previewIndex = i),
                          itemBuilder: (context, i) => Image.memory(
                            Uint8List.fromList(_images[i]),
                            fit: BoxFit.contain,
                            width: double.infinity,
                            height: 420,
                          ),
                        ),
                      ),
                      if (_images.length > 1)
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_previewIndex + 1}/${_images.length}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      Positioned(
                        top: 10,
                        right: 10,
                        child: GestureDetector(
                          onTap: () => setState(() {
                            _images.removeAt(_previewIndex);
                            if (_previewIndex >= _images.length &&
                                _previewIndex > 0) {
                              _previewIndex--;
                            }
                          }),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white,
                                  size: 17,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  t('announcementRemovePhoto'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (_images.length < 10) ...[
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: _pickPhotos,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.add_photo_alternate_rounded,
                            color: _blue, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          t('announcementAddPhotos'),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: _blue,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: KenPressScale(
                  scale: 0.96,
                  durationMs: 120,
                  haptic: _canPublish,
                  child: FilledButton.icon(
                  onPressed: _canPublish
                      ? () => safePop(
                            context,
                            _AnnouncementDraft(
                              title: _title.text.trim(),
                              body: _body.text.trim(),
                              images: _images,
                            ),
                          )
                      : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.white,
                      // Désactivé vizib: pa blan sou blan ankò.
                      disabledBackgroundColor: widget.dark
                          ? const Color(0xFF23232A)
                          : const Color(0xFFE2E8F0),
                      disabledForegroundColor: widget.dark
                          ? const Color(0xFF8A8A93)
                          : const Color(0xFF94A3B8),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                    ),
                    icon: const Icon(Icons.campaign_rounded),
                    label: Text(
                      t('publish'),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Panel admin lan nan pwofil Kendy a sèlman.
class AdminPanelPage extends StatefulWidget {
  const AdminPanelPage({super.key, required this.dark});

  final bool dark;

  @override
  State<AdminPanelPage> createState() => _AdminPanelPageState();
}

class _AdminPanelPageState extends State<AdminPanelPage> {
  int _tab = 0; // 0 diskisyon, 1 itilizatè, 2 rapò kont,
  // 3 siyalman salon/kont, 4 anons, 5 fond, 6 estatistik
  late final Stream<List<ConversationSummary>> _supportStream =
      ChatService.instance.supportSummariesStream();
  late final Stream<List<UserReport>> _reportsStream =
      AdminService.instance.reportsStream();
  late final Stream<List<SalonReport>> _salonReportsStream =
      AdminService.instance.salonReportsStream();
  // Itilizatè an tan reyèl: okenn rafrechi manyèl. Pa final:
  // bouton re-esè a kreye yon nouvo kouran si chajman an echwe.
  Stream<List<AdminUserRow>> _usersStream = AdminService.instance.usersStream();
  // Estatistik an tan reyèl: chif yo chanje pou kont yo, san refresh.
  late final Stream<AdminStats> _statsStream =
      AdminService.instance.statsStream();
  late final Stream<AppBackgrounds> _backgroundsStream =
      AdminService.instance.backgroundsStream();
  String? _backgroundBusy;
  // Netwayaj panel la: seleksyon pa onglet (rapò trete sèlman pou
  // Siyalman/Rapò; diskisyon Support yo efase pou admin lan sèlman).
  final Set<String> _selectedSalonReports = {};
  final Set<String> _selectedUserReports = {};
  final Set<String> _selectedSupport = {};
  final Map<String, DateTime> _hiddenSupportAt = {};
  bool _cleanupBusy = false;

  @override
  void initState() {
    super.initState();
    AdminService.instance.loadAdminIds();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    final tabs = [
      (Icons.mail_rounded, t('adminDiscussions')),
      (Icons.people_alt_rounded, t('adminUsers')),
      (Icons.flag_rounded, t('adminReports')),
      (Icons.report_rounded, t('adminSalonReports')),
      (Icons.campaign_rounded, t('announcements')),
      (Icons.wallpaper_rounded, t('adminBackgrounds')),
      (Icons.bar_chart_rounded, t('adminStats')),
      (Icons.quiz_rounded, t('adminQuestions')),
    ];
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.fg,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, size: 26, color: p.fg),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              t('adminPanel'),
              style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
            ),
            const SizedBox(width: 6),
            const AdminBadge(size: 20),
            const SizedBox(width: 6),
            const AdminTitleChip(),
          ],
        ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              itemCount: tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final selected = _tab == index;
                return GestureDetector(
                  onTap: () => setState(() => _tab = index),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: selected ? _blue : p.card,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: selected
                            ? _blue
                            : (dark
                                ? Colors.white.withValues(alpha: 0.08)
                                : Colors.black.withValues(alpha: 0.06)),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          tabs[index].$1,
                          size: 18,
                          color: selected ? Colors.white : p.fg,
                        ),
                        const SizedBox(width: 7),
                        Text(
                          tabs[index].$2,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : p.fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: switch (_tab) {
              0 => _supportTab(p, t),
              1 => _usersTab(p, t),
              2 => _reportsTab(p, t),
              3 => _salonReportsTab(p, t),
              4 => AnnouncementsPage(dark: widget.dark),
              5 => _backgroundsTab(p, t),
              6 => _statsTab(p, t),
              _ => AdminQuestionsTab(dark: widget.dark),
            },
          ),
        ],
      ),
    );
  }

  /// Diskisyon paralèl yo: mesaj chan anvlòp la rive isit la,
  /// non moun lan klikab, reponn nòmal nan menm entèfas la.
  Widget _supportTab(_Palette p, String Function(String) t) {
    return StreamBuilder<List<ConversationSummary>>(
      stream: _supportStream,
      builder: (context, snapshot) {
        final all = snapshot.data ?? const <ConversationSummary>[];
        // Diskisyon netwaye yo kache nan panel la sèlman; yon nouvo
        // mesaj apre netwayaj la fè yo reparèt.
        final list = [
          for (final s in all)
            if (!s.deleted &&
                !supportCleanupHidden(
                    s.lastMessageAt, _hiddenSupportAt[s.conversationId]))
              s,
        ];
        if (snapshot.hasData && list.isEmpty) {
          return Center(
            child: Text(
              t('supportEmpty'),
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
          );
        }
        final selectedIds = [
          for (final s in list)
            if (_selectedSupport.contains(s.conversationId)) s.conversationId,
        ];
        return Column(
          children: [
            _cleanupBar(
              p,
              t,
              selectedCount: selectedIds.length,
              onSelectAll: () => setState(() => _selectedSupport
                ..clear()
                ..addAll(list.map((s) => s.conversationId))),
              onDelete: () => _deleteSelectedSupport(p, t, selectedIds),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 40),
                children: [
                  for (final summary in list)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 16, right: 10),
                          child: _selectBubble(
                            p,
                            _selectedSupport.contains(summary.conversationId),
                            () => setState(() {
                              if (!_selectedSupport
                                  .remove(summary.conversationId)) {
                                _selectedSupport.add(summary.conversationId);
                              }
                            }),
                          ),
                        ),
                        Expanded(
                          child: PersonTile(
                            dark: widget.dark,
                            name: summary.otherName,
                            phone: summary.otherPhone,
                            photoUrl: summary.otherPhotoUrl,
                            calleeId: summary.otherId,
                            subtitle: _supportPreview(summary),
                            trailingTime: summary.lastMessage == null
                                ? null
                                : formatChatTime(
                                    summary.lastMessage!.createdAt),
                            badgeCount: summary.unreadCount,
                            isAdmin: summary.otherIsAdmin,
                            onTileTap: () => safePush(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => ChatPage(
                                  dark: widget.dark,
                                  otherId: summary.otherId,
                                  name: summary.otherName,
                                  phone: summary.otherPhone,
                                  photoUrl: summary.otherPhotoUrl,
                                  conversationId: summary.conversationId,
                                  support: true,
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
          ],
        );
      },
    );
  }

  /// Ti bul seleksyon netwayaj la bò chak kat trete / diskisyon.
  Widget _selectBubble(_Palette p, bool selected, VoidCallback onTap) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        width: 26,
        height: 26,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: selected ? _blue : Colors.transparent,
          border: Border.all(
            color: selected ? _blue : p.sub.withValues(alpha: 0.55),
            width: 1.6,
          ),
        ),
        child: selected
            ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
            : null,
      ),
    );
  }

  /// Ba netwayaj la anlè lis la: konte seleksyon an, tout
  /// seleksyone, epi bouton efase a (dezaktive si anyen seleksyone).
  Widget _cleanupBar(
    _Palette p,
    String Function(String) t, {
    required int selectedCount,
    required VoidCallback onSelectAll,
    required VoidCallback onDelete,
    String? hint,
  }) {
    return Container(
      margin: const EdgeInsets.fromLTRB(22, 8, 22, 12),
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cleaning_services_rounded, size: 18, color: p.sub),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${t('adminCleanup')} · '
                  '${t('selectedCount').replaceAll('{n}', '$selectedCount')}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: p.fg,
                  ),
                ),
              ),
            ],
          ),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint, style: TextStyle(fontSize: 12, color: p.sub)),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _cleanupBusy ? null : onSelectAll,
                child: Text(t('selectAll')),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed:
                    (_cleanupBusy || selectedCount == 0) ? null : onDelete,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFE5484D),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                label: Text(t('adminCleanupDelete')),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<bool> _confirmCleanup(
      _Palette p, String Function(String) t, String message) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.card,
        title: Text(t('adminCleanup'),
            style: TextStyle(fontWeight: FontWeight.w800, color: p.fg)),
        content: Text(message, style: TextStyle(color: p.fg, height: 1.35)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5484D)),
            child: Text(t('adminCleanupDelete')),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  Future<void> _deleteSelectedSalonReports(
      _Palette p, String Function(String) t, List<SalonReport> list) async {
    final ids = salonCleanupIds(list, _selectedSalonReports);
    if (ids.isEmpty) return;
    if (!await _confirmCleanup(p, t, t('adminCleanupConfirmReports'))) return;
    setState(() => _cleanupBusy = true);
    try {
      await AdminService.instance.deleteResolvedSalonReports(ids);
      if (!mounted) return;
      setState(() => _selectedSalonReports.removeAll(ids));
      _snack(t('adminCleanupDone'));
    } catch (_) {
      _snack(t('error'));
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Future<void> _deleteSelectedUserReports(
      _Palette p, String Function(String) t, List<UserReport> list) async {
    final ids = userCleanupIds(list, _selectedUserReports);
    if (ids.isEmpty) return;
    if (!await _confirmCleanup(p, t, t('adminCleanupConfirmReports'))) return;
    setState(() => _cleanupBusy = true);
    try {
      await AdminService.instance.deleteResolvedUserReports(ids);
      if (!mounted) return;
      setState(() => _selectedUserReports.removeAll(ids));
      _snack(t('adminCleanupDone'));
    } catch (_) {
      _snack(t('error'));
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  /// Netwaye diskisyon Support seleksyone yo nan panel admin lan
  /// sèlman (efase pou mwen): moun lan kenbe diskisyon pa l la,
  /// yon nouvo mesaj fè l reparèt nan panel la.
  Future<void> _deleteSelectedSupport(
      _Palette p, String Function(String) t, List<String> ids) async {
    if (ids.isEmpty) return;
    if (!await _confirmCleanup(p, t, t('adminCleanupConfirmSupport'))) return;
    setState(() => _cleanupBusy = true);
    try {
      for (final id in ids) {
        await ChatService.instance.deleteConversationForMe(id);
        _hiddenSupportAt[id] = DateTime.now();
      }
      if (!mounted) return;
      setState(() => _selectedSupport.removeAll(ids));
      _snack(t('adminCleanupDone'));
    } catch (_) {
      _snack(t('error'));
    } finally {
      if (mounted) setState(() => _cleanupBusy = false);
    }
  }

  Widget _usersTab(_Palette p, String Function(String) t) {
    return StreamBuilder<List<AdminUserRow>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        final users = snapshot.data;
        if (users == null && snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('error'), style: TextStyle(color: p.sub)),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: () => setState(
                    () => _usersStream = AdminService.instance.usersStream(),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(t('retrySend')),
                ),
              ],
            ),
          );
        }
        if (users == null) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
            child: SkeletonRows(dark: widget.dark),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          itemCount: users.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final user = users[index];
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PersonProfilePage(
                          dark: widget.dark,
                          name: user.name,
                          phone: user.phone,
                          photoUrl: user.photoUrl,
                          calleeId: user.id,
                        ),
                      ),
                    ),
                    child: PersonAvatar(
                      name: user.name,
                      radius: 26,
                      photoUrl: user.photoUrl,
                      openOnTap: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AdminNameRow(
                          name: user.name,
                          isAdmin: user.isAdmin,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: p.fg,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            user.phone,
                            if (user.banned) t('bannedAccount'),
                            if (user.reportCount > 0)
                              '${t('adminReports')}: ${user.reportCount}',
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 13,
                            color:
                                user.banned ? const Color(0xFFE5484D) : p.sub,
                            fontWeight: user.banned
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!user.isAdmin)
                    IconButton(
                      tooltip: user.banned ? t('unbanUser') : t('banUser'),
                      onPressed: () => _toggleBan(context, user),
                      icon: Icon(
                        user.banned
                            ? Icons.check_circle_outline_rounded
                            : Icons.block_rounded,
                        color: user.banned
                            ? const Color(0xFF22C55E)
                            : const Color(0xFFE5484D),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _toggleBan(BuildContext context, AdminUserRow user) async {
    final t = AppSettings.instance.t;
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(user.banned ? t('unbanUser') : t('banUser')),
        content: Text(user.banned ? t('unbanConfirm') : t('banConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(context, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(context, true),
            style: FilledButton.styleFrom(
              backgroundColor: user.banned
                  ? const Color(0xFF22C55E)
                  : const Color(0xFFD64545),
            ),
            child: Text(user.banned ? t('unbanUser') : t('banUser')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AdminService.instance.setBanned(
        userId: user.id,
        banned: !user.banned,
      );
      // Lis la mete ajou an tan reyèl pou kont li.
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }

  Widget _reportsTab(_Palette p, String Function(String) t) {
    return StreamBuilder<List<UserReport>>(
      stream: _reportsStream,
      builder: (context, snapshot) {
        final list = snapshot.data ?? const <UserReport>[];
        if (snapshot.hasData && list.isEmpty) {
          return Center(
            child: Text(
              t('noReports'),
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
          );
        }
        return Column(
          children: [
            _cleanupBar(
              p,
              t,
              selectedCount: userCleanupIds(list, _selectedUserReports).length,
              hint: t('adminCleanupTreatedOnly'),
              onSelectAll: () => setState(() => _selectedUserReports
                ..clear()
                ..addAll([
                  for (final r in list)
                    if (!r.isOpen) r.id,
                ])),
              onDelete: () => _deleteSelectedUserReports(p, t, list),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 40),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final report = list[index];
                  final selected = _selectedUserReports.contains(report.id);
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: p.card,
                      borderRadius: BorderRadius.circular(22),
                      border: selected && !report.isOpen
                          ? Border.all(color: _blue, width: 1.6)
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (!report.isOpen) ...[
                              _selectBubble(
                                  p,
                                  selected,
                                  () => setState(() {
                                        if (!_selectedUserReports
                                            .remove(report.id)) {
                                          _selectedUserReports.add(report.id);
                                        }
                                      })),
                              const SizedBox(width: 10),
                            ],
                            GestureDetector(
                              onTap: () => safePush(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => PersonProfilePage(
                                    dark: widget.dark,
                                    name: report.reportedName,
                                    phone: report.reportedPhone,
                                    photoUrl: report.reportedPhotoUrl,
                                    calleeId: report.reportedId,
                                  ),
                                ),
                              ),
                              child: PersonAvatar(
                                name: report.reportedName,
                                radius: 24,
                                photoUrl: report.reportedPhotoUrl,
                                openOnTap: true,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  GestureDetector(
                                    onTap: () => safePush(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => PersonProfilePage(
                                          dark: widget.dark,
                                          name: report.reportedName,
                                          phone: report.reportedPhone,
                                          photoUrl: report.reportedPhotoUrl,
                                          calleeId: report.reportedId,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      report.reportedName.isEmpty
                                          ? report.reportedPhone
                                          : report.reportedName,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        color: p.fg,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    '${t('reportedBy')} ${report.reporterName.isEmpty ? report.reporterPhone : report.reporterName} · ${_dateLabel(report.createdAt)}',
                                    style:
                                        TextStyle(fontSize: 12.5, color: p.sub),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: (report.isOpen
                                        ? const Color(0xFFE5484D)
                                        : const Color(0xFF22C55E))
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                report.isOpen
                                    ? t('reportOpen')
                                    : t('reportResolved'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: report.isOpen
                                      ? const Color(0xFFE5484D)
                                      : const Color(0xFF22C55E),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          report.reason,
                          style: TextStyle(
                              fontSize: 14.5, color: p.fg, height: 1.35),
                        ),
                        if (report.isOpen) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: () async {
                                try {
                                  await AdminService.instance.resolveReport(
                                    report.id,
                                  );
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(t('error'))),
                                    );
                                  }
                                }
                              },
                              style: FilledButton.styleFrom(
                                  backgroundColor: _blue),
                              icon: const Icon(Icons.check_rounded, size: 18),
                              label: Text(t('resolveReport')),
                            ),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, bottom + 16),
      ),
    );
  }

  /// Onglet Signalements (Salons & Comptes): rapò public.reports
  /// yo an tan reyèl, detay konplè, klike kat la montre tout
  /// detay yo, bouton trete a voye mesaj otomatik bay rapòtè a.
  Widget _salonReportsTab(_Palette p, String Function(String) t) {
    return StreamBuilder<List<SalonReport>>(
      stream: _salonReportsStream,
      builder: (context, snapshot) {
        final list = snapshot.data ?? const <SalonReport>[];
        if (snapshot.hasData && list.isEmpty) {
          return Center(
            child: Text(
              t('noReports'),
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
          );
        }
        return Column(
          children: [
            _cleanupBar(
              p,
              t,
              selectedCount:
                  salonCleanupIds(list, _selectedSalonReports).length,
              hint: t('adminCleanupTreatedOnly'),
              onSelectAll: () => setState(() => _selectedSalonReports
                ..clear()
                ..addAll([
                  for (final r in list)
                    if (!r.isPending) r.id,
                ])),
              onDelete: () => _deleteSelectedSalonReports(p, t, list),
            ),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(22, 0, 22, 40),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) =>
                    _salonReportCard(p, t, list[index]),
              ),
            ),
          ],
        );
      },
    );
  }

  String _salonReportTarget(SalonReport r, String Function(String) t) {
    final parts = <String>[];
    if (r.reportedUserId != null) {
      final who = r.reportedName.isNotEmpty
          ? r.reportedName
          : (r.reportedPhone.isNotEmpty ? r.reportedPhone : r.reportedUserId!);
      parts.add('${t('reportTargetAccount')}: $who');
    }
    if (r.salonId != null) {
      final label = r.salonKind == 'voice'
          ? t('reportTargetSalonVoice')
          : t('reportTargetSalonText');
      parts.add('$label: ${r.salonName.isNotEmpty ? r.salonName : r.salonId}');
    }
    return parts.join(' · ');
  }

  Widget _salonReportCard(
      _Palette p, String Function(String) t, SalonReport report) {
    final reporter = report.reporterName.isNotEmpty
        ? report.reporterName
        : report.reporterPhone;
    final selected = _selectedSalonReports.contains(report.id);
    return GestureDetector(
      onTap: () => _showSalonReportDetail(p, t, report),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(22),
          border: selected && !report.isPending
              ? Border.all(color: _blue, width: 1.6)
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (!report.isPending) ...[
                  _selectBubble(
                      p,
                      selected,
                      () => setState(() {
                            if (!_selectedSalonReports.remove(report.id)) {
                              _selectedSalonReports.add(report.id);
                            }
                          })),
                  const SizedBox(width: 10),
                ],
                PersonAvatar(
                  name: reporter,
                  radius: 24,
                  photoUrl: report.reporterPhotoUrl,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _salonReportTarget(report, t),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: p.fg,
                        ),
                      ),
                      Text(
                        '${t('reportedBy')} $reporter · ${_dateLabel(report.createdAt)}',
                        style: TextStyle(fontSize: 12.5, color: p.sub),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: (report.isPending
                            ? const Color(0xFFE5484D)
                            : const Color(0xFF22C55E))
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    report.isPending ? t('reportOpen') : t('reportResolved'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: report.isPending
                          ? const Color(0xFFE5484D)
                          : const Color(0xFF22C55E),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              t(report.reasonLabelKey),
              style: TextStyle(
                  fontSize: 14.5, fontWeight: FontWeight.w700, color: p.fg),
            ),
            if ((report.details ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '${t('reportDetailsLabel')}: ${report.details}',
                style: TextStyle(fontSize: 14, color: p.fg, height: 1.35),
              ),
            ],
            if (report.messageId != null) ...[
              const SizedBox(height: 4),
              Text(
                '${t('reportTargetMessage')}: '
                '${report.messageBody.isNotEmpty ? report.messageBody : report.messageKind}',
                style: TextStyle(fontSize: 14, color: p.sub, height: 1.35),
              ),
            ],
            if (!report.isPending && (report.adminNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '${t('reportAdminNoteLabel')}: ${report.adminNote}',
                style: TextStyle(fontSize: 14, color: p.sub, height: 1.35),
              ),
            ],
            if (report.isPending) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: () => _resolveSalonReport(p, t, report),
                  style: FilledButton.styleFrom(backgroundColor: _blue),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(t('resolveReport')),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showSalonReportDetail(
      _Palette p, String Function(String) t, SalonReport report) {
    final reporter = report.reporterName.isNotEmpty
        ? report.reporterName
        : report.reporterPhone;
    Widget line(String label, String value) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text('$label: $value',
              style: TextStyle(fontSize: 14.5, color: p.fg, height: 1.35)),
        );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                t('adminSalonReports'),
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: p.fg),
              ),
              const SizedBox(height: 14),
              line(t('reportedBy'),
                  '$reporter${report.reporterPhone.isNotEmpty ? ' · ${report.reporterPhone}' : ''}'),
              line(_salonReportTarget(report, t).split(':').first,
                  _salonReportTarget(report, t)),
              line(t('reportReason'), t(report.reasonLabelKey)),
              if ((report.details ?? '').isNotEmpty)
                line(t('reportDetailsLabel'), report.details!),
              if (report.messageId != null)
                line(
                    t('reportTargetMessage'),
                    report.messageBody.isNotEmpty
                        ? report.messageBody
                        : report.messageKind),
              line(t('reportOpen'),
                  report.isPending ? t('reportOpen') : t('reportResolved')),
              if ((report.adminNote ?? '').isNotEmpty)
                line(t('reportAdminNoteLabel'), report.adminNote!),
              line('Date', _dateLabel(report.createdAt)),
              if (report.isPending) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _resolveSalonReport(p, t, report);
                    },
                    style: FilledButton.styleFrom(backgroundColor: _blue),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: Text(t('resolveReport')),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _resolveSalonReport(
      _Palette p, String Function(String) t, SalonReport report) async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.card,
        title: Text(t('resolveReport'),
            style: TextStyle(fontWeight: FontWeight.w800, color: p.fg)),
        content: TextField(
          controller: controller,
          maxLines: 3,
          maxLength: 1000,
          style: TextStyle(color: p.fg),
          decoration: InputDecoration(
            hintText: t('reportAdminNoteHint'),
            hintStyle: TextStyle(color: p.sub),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: _blue),
            child: Text(t('resolveReport')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await AdminService.instance
          .resolveSalonReport(report.id, note: controller.text);
      _snack(t('reportResolveDone'));
    } catch (_) {
      _snack(t('error'));
    }
  }

  /// Fond Akèy / Pwofil: admin chwazi foto a nan galri a, li monte
  /// sou sèvè a nan rezolisyon orijinal li epi tout moun wè l an
  /// tan reyèl. Remete defò a efase foto a sou sèvè a.
  Widget _backgroundsTab(_Palette p, String Function(String) t) {
    return StreamBuilder<AppBackgrounds>(
      stream: _backgroundsStream,
      builder: (context, snapshot) {
        final backgrounds = snapshot.data ?? const AppBackgrounds();
        return ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          children: [
            Text(
              t('backgroundHint'),
              style: TextStyle(fontSize: 14, color: p.sub),
            ),
            const SizedBox(height: 16),
            _backgroundCard(
              p,
              t,
              key: 'home',
              title: t('backgroundHome'),
              url: backgrounds.homeUrl,
              asset: 'assets/images/home_background.jpg',
            ),
            const SizedBox(height: 16),
            _backgroundCard(
              p,
              t,
              key: 'profile',
              title: t('backgroundProfile'),
              url: backgrounds.profileUrl,
              asset: 'assets/images/profile_background.jpg',
            ),
          ],
        );
      },
    );
  }

  Widget _backgroundCard(
    _Palette p,
    String Function(String) t, {
    required String key,
    required String title,
    required String? url,
    required String asset,
  }) {
    final busy = _backgroundBusy == key;
    final custom = url != null && url.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: widget.dark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: p.fg,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: custom ? _blue.withValues(alpha: 0.12) : p.field,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  custom ? t('backgroundCustom') : t('backgroundDefault'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: custom ? _blue : p.sub,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 180,
              width: double.infinity,
              child: custom
                  ? CachedNetImage(
                      url: url,
                      fit: BoxFit.cover,
                      cacheWidth: 1080,
                      permanent: true,
                      placeholder: Image.asset(asset, fit: BoxFit.cover),
                      errorWidget: Image.asset(asset, fit: BoxFit.cover),
                    )
                  : Image.asset(asset, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: busy ? null : () => _pickBackground(key),
                  icon: busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.photo_library_rounded, size: 19),
                  label: Text(t('backgroundChoose')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
              ),
              if (custom) ...[
                const SizedBox(width: 10),
                OutlinedButton(
                  onPressed: busy ? null : () => _resetBackground(key),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.fg,
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                  child: Text(t('backgroundReset')),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _pickBackground(String key) async {
    if (_backgroundBusy != null) return;
    // Rezolisyon orijinal foto a: pa gen maxWidth, pa gen konpresyon.
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
    );
    if (picked == null || !mounted) return;
    setState(() => _backgroundBusy = key);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.path.split('.').last.toLowerCase();
      await AdminService.instance.setBackground(
        key: key,
        bytes: bytes,
        extension: ext == 'png' ? 'png' : 'jpg',
      );
      _snack(AppSettings.instance.t('saved'));
    } catch (_) {
      _snack(AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _backgroundBusy = null);
    }
  }

  Future<void> _resetBackground(String key) async {
    if (_backgroundBusy != null) return;
    final t = AppSettings.instance.t;
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('backgroundReset')),
        content: Text(t('backgroundResetConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('backgroundReset')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _backgroundBusy = key);
    try {
      await AdminService.instance.resetBackground(key);
      _snack(AppSettings.instance.t('saved'));
    } catch (_) {
      _snack(AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _backgroundBusy = null);
    }
  }

  Widget _statsTab(_Palette p, String Function(String) t) {
    return StreamBuilder<AdminStats>(
      stream: _statsStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(t('error'), style: TextStyle(color: p.sub)),
          );
        }
        final stats = snapshot.data;
        if (stats == null) return const SizedBox.shrink();
        final cards = [
          (Icons.people_alt_rounded, t('statsUsers'), stats.users),
          (Icons.person_add_alt_1_rounded, t('statsNewToday'), stats.newToday),
          (Icons.calendar_month_rounded, t('statsNewWeek'), stats.newWeek),
          (Icons.mail_rounded, t('statsSupport'), stats.supportConversations),
          (Icons.flag_rounded, t('statsOpenReports'), stats.openReports),
          (Icons.block_rounded, t('statsBanned'), stats.banned),
          (
            Icons.campaign_rounded,
            t('statsAnnouncements'),
            stats.announcements,
          ),
        ];
        // An tan reyèl: okenn rafrechi manyèl.
        return GridView.count(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          crossAxisCount: 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.35,
          children: [
            for (final card in cards)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _blue.withValues(alpha: 0.22)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(card.$1, size: 26, color: _blue),
                    const SizedBox(height: 8),
                    Text(
                      '${card.$3}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        color: p.fg,
                      ),
                    ),
                    Text(card.$2, style: TextStyle(fontSize: 13, color: p.sub)),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Aperçu dènye mesaj diskisyon paralèl la nan panel la.
String _supportPreview(ConversationSummary summary) {
  final t = AppSettings.instance.t;
  final m = summary.lastMessage;
  if (m == null) return summary.otherPhone;
  final prefix =
      m.senderId == ChatService.instance.myId ? '${t('you')} : ' : '';
  return switch (m.kind) {
    'photo' => m.body.isEmpty ? '$prefix📷 ${t('photo')}' : '$prefix${m.body}',
    'video' => m.body.isEmpty ? '$prefix🎥 ${t('video')}' : '$prefix${m.body}',
    'voice' => '$prefix🎤 ${t('voiceMessage')}',
    'contact' =>
      '$prefix👤 ${decodeContactCard(m.body)?.name ?? t('contacts')}',
    'document' => '$prefix📄 ${m.body}',
    'screenshot' => '$prefix${t('screenshotPreview')}',
    'missed_call' =>
      '$prefix📞 ${t(missedCallIsVideo(m.body) ? 'missedVideoCall' : 'missedCall')}',
    _ => '$prefix${m.body}',
  };
}
