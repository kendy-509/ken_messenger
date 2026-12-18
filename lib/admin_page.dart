import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'cached_image.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'nav.dart';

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
  final h = at.hour.toString().padLeft(2, '0');
  final min = at.minute.toString().padLeft(2, '0');
  return '$d/$m ${at.year} · $h:$min';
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
  late final Stream<AnnouncementBannerData> _stream = AdminService.instance
      .announcementBannerStream();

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
          padding: const EdgeInsets.only(top: 14),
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
                  if (unread > 0)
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
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Chan anons ofisyèl la: sèl admin pibliye/siprime, tout moun li,
/// yo pa ka reponn. Siprime = efase sou sèvè a pou tout moun.
class AnnouncementsPage extends StatefulWidget {
  const AnnouncementsPage({super.key, required this.dark});

  final bool dark;

  @override
  State<AnnouncementsPage> createState() => _AnnouncementsPageState();
}

class _AnnouncementsPageState extends State<AnnouncementsPage> {
  late final Stream<List<Announcement>> _stream = AdminService.instance
      .announcementsStream();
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
                onPressed: () => _publish(context),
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
            // Chak nouvo anons ki parèt pandan paj la louvri make li;
            // sou erè, make yo retire pou re-esè pwochen lis la.
            final fresh = list
                .where((a) => !_markedIds.contains(a.id))
                .toList();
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
          if (snapshot.hasData && list.isEmpty) {
            return Center(
              child: Text(
                t('noAnnouncement'),
                style: TextStyle(fontSize: 15, color: p.sub),
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(22, 10, 22, 110),
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final a = list[index];
              return Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _blue.withValues(alpha: 0.25)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const AdminBadge(size: 18),
                        const SizedBox(width: 6),
                        Text(
                          t('adminTitle'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: adminBlue,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          _dateLabel(a.createdAt),
                          style: TextStyle(fontSize: 12, color: p.sub),
                        ),
                        if (AdminService.instance.iAmAdmin)
                          IconButton(
                            onPressed: () => _delete(context, a),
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
                    if (a.title.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        a.title,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: p.fg,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      a.body,
                      style: TextStyle(fontSize: 15, color: p.fg, height: 1.4),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _publish(BuildContext context) async {
    if (_publishing) return;
    final t = AppSettings.instance.t;
    final titleController = TextEditingController();
    final bodyController = TextEditingController();
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('announcementNew')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleController,
              autofocus: true,
              decoration: InputDecoration(hintText: t('announcementTitle')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: bodyController,
              maxLines: 4,
              decoration: InputDecoration(hintText: t('announcementBody')),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(context, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(context, true),
            child: Text(t('publish')),
          ),
        ],
      ),
    );
    final title = titleController.text.trim();
    final body = bodyController.text.trim();
    // Controller yo dispose apre animasyon fèmti dialog la.
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      titleController.dispose();
      bodyController.dispose();
    });
    if (ok != true) return;
    if (title.isEmpty || body.isEmpty) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
      return;
    }
    _publishing = true;
    try {
      await AdminService.instance.publishAnnouncement(title: title, body: body);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      _publishing = false;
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
      await AdminService.instance.deleteAnnouncement(a.id);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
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
  int _tab = 0; // 0 diskisyon, 1 itilizatè, 2 rapò, 3 anons, 4 fond, 5 estatistik
  late final Stream<List<ConversationSummary>> _supportStream = ChatService
      .instance
      .supportSummariesStream();
  late final Stream<List<UserReport>> _reportsStream = AdminService.instance
      .reportsStream();
  // Itilizatè an tan reyèl: okenn rafrechi manyèl.
  late final Stream<List<AdminUserRow>> _usersStream = AdminService.instance
      .usersStream();
  // Estatistik an tan reyèl: chif yo chanje pou kont yo, san refresh.
  late final Stream<AdminStats> _statsStream = AdminService.instance
      .statsStream();
  late final Stream<AppBackgrounds> _backgroundsStream = AdminService
      .instance
      .backgroundsStream();
  String? _backgroundBusy;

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
      (Icons.campaign_rounded, t('announcements')),
      (Icons.wallpaper_rounded, t('adminBackgrounds')),
      (Icons.bar_chart_rounded, t('adminStats')),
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
              3 => AnnouncementsPage(dark: widget.dark),
              4 => _backgroundsTab(p, t),
              _ => _statsTab(p, t),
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
        final list = snapshot.data ?? const <ConversationSummary>[];
        if (snapshot.hasData && list.isEmpty) {
          return Center(
            child: Text(
              t('supportEmpty'),
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          children: [
            for (final summary in list)
              PersonTile(
                dark: widget.dark,
                name: summary.otherName,
                phone: summary.otherPhone,
                photoUrl: summary.otherPhotoUrl,
                calleeId: summary.otherId,
                subtitle: _supportPreview(summary),
                trailingTime: summary.lastMessage == null
                    ? null
                    : formatChatTime(summary.lastMessage!.createdAt),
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
          ],
        );
      },
    );
  }

  Widget _usersTab(_Palette p, String Function(String) t) {
    return StreamBuilder<List<AdminUserRow>>(
      stream: _usersStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(t('error'), style: TextStyle(color: p.sub)),
          );
        }
        final users = snapshot.data;
        if (users == null) return const SizedBox.shrink();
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
                            color: user.banned
                                ? const Color(0xFFE5484D)
                                : p.sub,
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
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, index) {
            final report = list[index];
            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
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
                              style: TextStyle(fontSize: 12.5, color: p.sub),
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
                          color:
                              (report.isOpen
                                      ? const Color(0xFFE5484D)
                                      : const Color(0xFF22C55E))
                                  .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          report.isOpen ? t('reportOpen') : t('reportResolved'),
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
                    style: TextStyle(fontSize: 14.5, color: p.fg, height: 1.35),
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
                        style: FilledButton.styleFrom(backgroundColor: _blue),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: Text(t('resolveReport')),
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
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
                  color: custom
                      ? _blue.withValues(alpha: 0.12)
                      : p.field,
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
  final prefix = m.senderId == ChatService.instance.myId
      ? '${t('you')} : '
      : '';
  return switch (m.kind) {
    'photo' => m.body.isEmpty ? '$prefix📷 ${t('photo')}' : '$prefix${m.body}',
    'video' => m.body.isEmpty ? '$prefix🎥 ${t('video')}' : '$prefix${m.body}',
    'voice' => '$prefix🎤 ${t('voiceMessage')}',
    _ => '$prefix${m.body}',
  };
}
