import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'ken_log.dart';
import 'cached_image.dart';
import 'camera_capture.dart';
import 'gallery_save_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'offline_media_cache.dart';
import 'status_service.dart';
import 'r2_media_service.dart';
import 'chat_page.dart';
import 'emoji_3d.dart';
import 'chat_service.dart';
import 'ken_features.dart';
import 'vibe_widgets.dart';

/// Pati STATUT la: sèk yo anlè Akèy la, kreyasyon (tèks ak 6 background,
/// foto, videyo 14 segond ak trim, vokal), visualizè ak ti ba pwogrè
/// an senkwo, J'aime, repons, maske moun, efase. Tout sou sèvè a.

const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF8B7CF0);

const statusBackgrounds = [
  'assets/images/status_bg_1.jpg',
  'assets/images/status_bg_2.jpg',
  'assets/images/status_bg_3.jpg',
  'assets/images/status_bg_4.jpg',
  'assets/images/status_bg_5.jpg',
  'assets/images/status_bg_6.jpg',
];

/// Koulè mwayèn chak background (mezire sou imaj yo): sèvi pou
/// kontras la. Fon fonse (computeLuminance < 0.5) = tèks,
/// placeholder, kurseur ak X blan #FFFFFF, otomatikman.
const statusBackgroundColors = [
  Color(0xFF252C3A),
  Color(0xFFF2F2F2),
  Color(0xFFF9DEE0),
  Color(0xFFFCF5E8),
  Color(0xFFFFE7D0),
  Color(0xFFF7E0E2),
];

bool statusBgIsDark(int index) =>
    statusBackgroundColors[index.clamp(0, statusBackgroundColors.length - 1)]
        .computeLuminance() <
    0.5;

/// Koulè tèks statut la: se koulè moun lan chwazi a egzakteman,
/// san okenn ranplasman otomatik. Anvan, sou fon fonse a tout
/// koulè fonse yo (nwa, ble, vyolèt, wouj, vèt) te vin blan,
/// kidonk tape ti koulè yo pa t chanje anyen nan aperçu a ni
/// nan statut pibliye a (remak Kendy 2026-12-27). Yon ti lonbraj
/// kontraste (statusTextShadowsFor) kenbe tèks la lizib menm
/// lè koulè a pre koulè fon an.
Color statusTextColorFor(int bgIndex, int textColor) => Color(textColor);

/// Ti lonbraj kontraste anba tèks statut la: fonse anba tèks
/// klè, klè anba tèks fonse, pou koulè chwazi a rete lizib.
List<Shadow> statusTextShadowsFor(Color color) {
  final light = color.computeLuminance() > 0.5;
  return [
    Shadow(
      color: light
          ? Colors.black.withValues(alpha: 0.45)
          : Colors.white.withValues(alpha: 0.55),
      offset: const Offset(0, 1),
      blurRadius: 6,
    ),
  ];
}

String statusTimeAgo(DateTime at) {
  final t = AppSettings.instance.t;
  final diff = DateTime.now().difference(at);
  if (diff.inMinutes < 1) return t('justNow');
  if (diff.inMinutes < 60) {
    return t('minutesAgo').replaceAll('{n}', '${diff.inMinutes}');
  }
  return t('hoursAgo').replaceAll('{n}', '${diff.inHours}');
}

void _toast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Yon ranje nan lis Vu par / J'aime yo: foto, non, kilè.
/// Tape ranje a louvri diskisyon 1-a-1 a ak moun nan (remak
/// Kendy 2026-12-27: klike moun ki gade statut ou a pou w
/// ekri l nòmal nan chat la), ikòn chat la montre l klè.
class StatusPersonRow extends StatelessWidget {
  const StatusPersonRow({
    super.key,
    required this.person,
    required this.icon,
    required this.iconColor,
    this.onTap,
  });

  final StatusViewer person;
  final IconData icon;
  final Color iconColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      key: ValueKey('status-person-${person.userId}'),
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: _blue.withValues(alpha: 0.55),
                  width: 2,
                ),
              ),
              child: PersonAvatar(
                name: person.name,
                radius: 21,
                photoUrl: person.photoUrl,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: Color(0xFF111114),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusTimeAgo(person.viewedAt),
                    style: const TextStyle(
                      color: Color(0xFF8A8A93),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              onTap == null ? icon : Icons.chat_bubble_rounded,
              size: 18,
              color: iconColor,
            ),
          ],
        ),
      ),
    );
  }
}


/// Fèy lis moun ki gade / renmen statut la (Vu par / Aimé
/// par): wotè otomatik selon kantite moun (kout pou 1 moun,
/// maksimòm 55% ekran an), statut la rete vizib dèyè anlè,
/// lis la defile anndan fèy la lè moun yo anpil
/// (koreksyon Kendy 2026-12-29: pa gwo espas blan vid ankò).
/// Tape yon moun louvri chat la avè l.
double peopleMinHeight(double screenHeight) {
  const wanted = 392.0;
  final cap = screenHeight * 0.65;
  return wanted < cap ? wanted : cap;
}

class StatusPeopleSheet extends StatelessWidget {
  const StatusPeopleSheet({
    super.key,
    required this.title,
    required this.emptyText,
    required this.stream,
    required this.icon,
    this.iconColor = _blue,
    this.onTapPerson,
  });

  final String title;
  final String emptyText;
  final Stream<List<StatusViewer>> stream;
  final IconData icon;
  final Color iconColor;
  final void Function(StatusViewer person, BuildContext sheetContext)?
      onTapPerson;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final maxHeight = screenHeight * 0.65;
    // Kendy 2026-12-29: fey la montre 4 non, res yo defile.
    return Container(
      constraints: BoxConstraints(
          minHeight: peopleMinHeight(screenHeight), maxHeight: maxHeight),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: StreamBuilder<List<StatusViewer>>(
        stream: stream,
        builder: (context, snapshot) {
          final people = snapshot.data ?? const <StatusViewer>[];
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD8D8DE),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: iconColor.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(icon, size: 20, color: iconColor),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF111114),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 11, vertical: 5),
                      decoration: BoxDecoration(
                        color: _blue.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${people.length}',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800,
                          color: _blue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (people.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
                  child: Text(
                    emptyText,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF8A8A93)),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    key: const ValueKey('status-people-list'),
                    shrinkWrap: true,
                    physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics(),
                    ),
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 22),
                    itemCount: people.length,
                    separatorBuilder: (_, __) => const Divider(
                      height: 1,
                      indent: 68,
                      color: Color(0xFFF0F0F3),
                    ),
                    itemBuilder: (context, i) {
                      final person = people[i];
                      return StatusPersonRow(
                        person: person,
                        icon: icon,
                        iconColor: iconColor,
                        onTap: onTapPerson == null
                            ? null
                            : () => onTapPerson!(person, context),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Ranje sèk statut yo anlè Akèy la, jan modèl la.
class StatusRow extends StatefulWidget {
  const StatusRow({super.key, required this.dark});

  final bool dark;

  @override
  State<StatusRow> createState() => _StatusRowState();
}

class _StatusRowState extends State<StatusRow> {
  late final Stream<List<StatusGroup>> _groupsStream =
      StatusService.instance.groupsStream();

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return StreamBuilder<List<StatusGroup>>(
      stream: _groupsStream,
      builder: (context, snapshot) {
        final groups = snapshot.data ?? const <StatusGroup>[];
        final mine = groups.where((g) => g.isMine).firstOrNull;
        final others = groups.where((g) => !g.isMine).toList();
        return SizedBox(
          height: 96,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(right: 4),
            itemCount: others.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return _OwnCircle(dark: dark, group: mine, groups: groups);
              }
              final group = others[index - 1];
              return Padding(
                key: ValueKey(group.ownerId),
                padding: const EdgeInsets.only(left: 16),
                child: _StatusCircle(
                  ownerId: group.ownerId,
                  name: group.ownerName,
                  photoUrl: group.ownerPhotoUrl,
                  unseen: group.hasUnseen,
                  ownerIsAdmin: group.ownerIsAdmin,
                  fg: fg,
                  onTap: () => safePush(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => StatusViewerPage(
                        groups: groups,
                        initialGroup: groups.indexOf(group),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }
}

class _OwnCircle extends StatefulWidget {
  const _OwnCircle({
    required this.dark,
    required this.group,
    required this.groups,
  });

  final bool dark;
  final StatusGroup? group;
  final List<StatusGroup> groups;

  @override
  State<_OwnCircle> createState() => _OwnCircleState();
}

class _OwnCircleState extends State<_OwnCircle> {
  // Stream lan kreye yon sèl fwa, pa chak build.
  late final Stream<Map<String, dynamic>?> _profileStream =
      AuthService.instance.myProfileStream();

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final group = widget.group;
    final groups = widget.groups;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profileStream,
      // Premye frame lan: pwofil kach la touswit, san « K ».
      initialData: AuthService.instance.cachedMyProfile,
      builder: (context, snapshot) {
        final profile = snapshot.data ?? AuthService.instance.cachedMyProfile;
        final name = (profile?['display_name'] as String?) ?? '';
        // Piblikasyon an background VIZIB: bag pwogrè a vire
        // otou foto a, « En cours… » anba sèk la. Klike sou
        // sèk la = ekran « en cours » la anlè. Pa yon
        // background kache moun pa wè.
        return ValueListenableBuilder<List<PendingStatus>>(
          valueListenable: StatusService.instance.pendingNotifier,
          builder: (context, pending, _) {
            final active = pending.where((j) => !j.isFailed).toList();
            final failed = pending.where((j) => j.isFailed).toList();
            final publishing = active.isNotEmpty;
            final compressing = active.any(
              (j) => j.phase == PendingStatusPhase.compressing,
            );
            final progress = compressing
                ? active
                    .where(
                      (j) => j.phase == PendingStatusPhase.compressing,
                    )
                    .first
                    .progress
                : null;
            return Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (pending.isNotEmpty) {
                          safePush(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => PendingStatusPage(
                                dark: dark,
                                group: group,
                                groups: groups,
                              ),
                            ),
                          );
                        } else if (group == null) {
                          showStatusCreateSheet(context, dark);
                        } else {
                          safePush(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => StatusViewerPage(
                                groups: groups,
                                initialGroup: groups.indexOf(group),
                              ),
                            ),
                          );
                        }
                      },
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          VibeGlowRing(
                            userId: StatusService.instance.myId ?? '',
                            child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: failed.isNotEmpty && !publishing
                                    ? const Color(0xFFE5484D)
                                    : group == null && !publishing
                                        // Pa gen statut: bag Aura pa w la;
                                        // statut aktif = priyorite lò/ble.
                                        ? (kenAuraColors[profile?['aura_id']
                                                    ?.toString()]
                                                ?.first ??
                                            (dark
                                                ? const Color(0xFF3A3A42)
                                                : const Color(0xFFD8D8DE)))
                                        : (AdminService.instance.iAmAdmin
                                            ? adminGold
                                            : _blue),
                                width: 2.6,
                              ),
                            ),
                            child: PersonAvatar(
                              name: name,
                              radius: 29,
                              photoUrl: profile?['photo_url'] as String?,
                            ),
                            ),
                          ),
                          if (publishing)
                            SizedBox(
                              width: 68,
                              height: 68,
                              child: CircularProgressIndicator(
                                value: progress,
                                strokeWidth: 3,
                                color: _blue,
                                backgroundColor: _blue.withValues(alpha: 0.18),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Positioned(
                      right: -3,
                      bottom: -3,
                      child: GestureDetector(
                        onTap: () => showStatusCreateSheet(context, dark),
                        child: Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: failed.isNotEmpty && !publishing
                                ? const Color(0xFFE5484D)
                                : _blue,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  dark ? const Color(0xFF0B0B0D) : Colors.white,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            failed.isNotEmpty && !publishing
                                ? Icons.priority_high_rounded
                                : Icons.add_rounded,
                            size: 19,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  publishing
                      ? t('statusPublishingShort')
                      : failed.isNotEmpty
                          ? t('statusPublishFailed')
                          : t('you'),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: publishing || failed.isNotEmpty ? 11 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: failed.isNotEmpty && !publishing
                        ? const Color(0xFFE5484D)
                        : fg,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _StatusCircle extends StatelessWidget {
  const _StatusCircle({
    required this.ownerId,
    required this.name,
    required this.photoUrl,
    required this.unseen,
    required this.fg,
    required this.onTap,
    this.ownerIsAdmin = false,
  });

  final String ownerId;
  final String name;
  final String? photoUrl;
  final bool unseen;

  /// Statut admin lan: sèk lò, lòt moun sèk ble.
  final bool ownerIsAdmin;
  final Color fg;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final firstName = name.trim().split(' ').first;
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.topCenter,
            children: [
              VibeGlowRing(
                userId: ownerId,
                child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: ownerIsAdmin
                        ? (unseen ? adminGold : const Color(0xFFE8CF8A))
                        : (unseen ? _blue : const Color(0xFFC9C9D1)),
                    width: 2.6,
                  ),
                ),
                child: PersonAvatar(name: name, radius: 29, photoUrl: photoUrl),
                ),
              ),
              Positioned(
                top: -10,
                child: VibeBubbleForUser(
                  userId: ownerId,
                  onTapVibe: (vibe) => showVibeCard(
                    context,
                    vibe: vibe,
                    ownerName: name,
                    onReply: () async {
                      final t = AppSettings.instance.t;
                      final convId =
                          await ChatService.instance.conversationWith(ownerId);
                      await ChatService.instance.sendText(
                        convId,
                        '${t('vibeReplyPrefix')} ${vibe.emoji}'
                        '${vibe.note.isEmpty ? '' : ' ${vibe.note}'}',
                      );
                      if (context.mounted) {
                        safePush(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => ChatPage(
                              dark: AppSettings.instance.dark.value,
                              otherId: ownerId,
                              name: name,
                              phone: '',
                              photoUrl: photoUrl,
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 68,
            child: Text(
              firstName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fèy kreyasyon an: Tèks, Foto, Videyo, Vokal + maske statut.
void showStatusCreateSheet(BuildContext context, bool dark) {
  final t = AppSettings.instance.t;
  final navigator = Navigator.of(context);
  safeShowGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'status-create',
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, _, __) => const SizedBox.shrink(),
    transitionBuilder: (dialogContext, animation, _, __) {
      final curved =
          CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      void open(Widget page) {
        if (!safePop(dialogContext)) return;
        safePushNavigator(
          navigator,
          MaterialPageRoute<void>(builder: (_) => page),
          sourceRoute: ModalRoute.of(dialogContext),
        );
      }

      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 14 * curved.value,
          sigmaY: 14 * curved.value,
        ),
        child: SafeArea(
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: FadeTransition(
                opacity: curved,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.12),
                    end: Offset.zero,
                  ).animate(curved),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: dark ? const Color(0xFF1C1C20) : Colors.white,
                          borderRadius: BorderRadius.circular(26),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.14),
                              blurRadius: 30,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CreateOption(
                              dark: dark,
                              icon: Icons.text_fields_rounded,
                              title: t('statusText'),
                              onTap: () => open(StatusTextPage(dark: dark)),
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.image_outlined,
                              title: t('statusPhoto'),
                              onTap: () async {
                                final sourceRoute =
                                    ModalRoute.of(dialogContext);
                                if (!safePop(dialogContext)) return;
                                final picked = await ImagePicker().pickImage(
                                  source: ImageSource.gallery,
                                  imageQuality: 82,
                                  maxWidth: 1440,
                                );
                                if (picked == null) return;
                                safePushNavigator(
                                  navigator,
                                  MaterialPageRoute<void>(
                                    builder: (_) => StatusPhotoPage(
                                      dark: dark,
                                      file: picked,
                                    ),
                                  ),
                                  sourceRoute: sourceRoute,
                                );
                              },
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.videocam_outlined,
                              title: t('statusVideo'),
                              onTap: () async {
                                final sourceRoute =
                                    ModalRoute.of(dialogContext);
                                if (!safePop(dialogContext)) return;
                                final picked = await ImagePicker().pickVideo(
                                  source: ImageSource.gallery,
                                );
                                if (picked == null) return;
                                safePushNavigator(
                                  navigator,
                                  MaterialPageRoute<void>(
                                    builder: (_) => StatusVideoPage(
                                      dark: dark,
                                      file: picked,
                                    ),
                                  ),
                                  sourceRoute: sourceRoute,
                                );
                              },
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.photo_camera_outlined,
                              title: t('cameraPhoto'),
                              onTap: () async {
                                final sourceRoute =
                                    ModalRoute.of(dialogContext);
                                if (!safePop(dialogContext)) return;
                                if (!await CameraCapture.ensurePermission(
                                    context)) {
                                  return;
                                }
                                final picked = await ImagePicker().pickImage(
                                  source: ImageSource.camera,
                                  imageQuality: 82,
                                  maxWidth: 1440,
                                );
                                if (picked == null) return;
                                safePushNavigator(
                                  navigator,
                                  MaterialPageRoute<void>(
                                    builder: (_) => StatusPhotoPage(
                                      dark: dark,
                                      file: picked,
                                    ),
                                  ),
                                  sourceRoute: sourceRoute,
                                );
                              },
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.videocam_outlined,
                              title: t('cameraVideo'),
                              onTap: () async {
                                final sourceRoute =
                                    ModalRoute.of(dialogContext);
                                if (!safePop(dialogContext)) return;
                                if (!await CameraCapture.ensurePermission(
                                    context)) {
                                  return;
                                }
                                final picked = await ImagePicker().pickVideo(
                                  source: ImageSource.camera,
                                  // Statut videyo: 14 segond maksimòm.
                                  maxDuration: const Duration(seconds: 14),
                                );
                                if (picked == null) return;
                                safePushNavigator(
                                  navigator,
                                  MaterialPageRoute<void>(
                                    builder: (_) => StatusVideoPage(
                                      dark: dark,
                                      file: picked,
                                    ),
                                  ),
                                  sourceRoute: sourceRoute,
                                );
                              },
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.mic_none_rounded,
                              title: t('statusVoice'),
                              onTap: () => open(StatusVoicePage(dark: dark)),
                            ),
                            _CreateOption(
                              dark: dark,
                              icon: Icons.visibility_off_outlined,
                              title: t('hideStatusFrom'),
                              subtitle: t('hideStatusSub'),
                              onTap: () => open(StatusPrivacyPage(dark: dark)),
                            ),
                            // Pwen 8 presizyon Kendy: vi prive apre
                            // Masquer mon statut; bouton Annuler a
                            // rete kote li ye a anba a.
                            _CreateOption(
                              dark: dark,
                              icon: Icons.privacy_tip_outlined,
                              title: t('privacySettings'),
                              subtitle: t('realtimePrivacySub'),
                              onTap: () =>
                                  open(RealtimePrivacyPage(dark: dark)),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: 190,
                        height: 54,
                        child: FilledButton(
                          onPressed: () => safePop(dialogContext),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.black,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(28),
                            ),
                          ),
                          child: Text(
                            t('cancel'),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _CreateOption extends StatelessWidget {
  const _CreateOption({
    required this.dark,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final bool dark;
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: _violet.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 21, color: _violet),
              ),
              const SizedBox(width: 15),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          style: TextStyle(fontSize: 13, color: sub)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PublishBar extends StatelessWidget {
  const _PublishBar({required this.busy, required this.onPublish});

  final bool busy;
  final VoidCallback? onPublish;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return FilledButton(
      onPressed: busy ? null : onPublish,
      style: FilledButton.styleFrom(
        // Aktif: ble vibran, tèks blan. Dezaktive: menm ble a a
        // 45% minimòm (pa gri fèb) pou l rete lizib sou tout fon.
        backgroundColor: const Color(0xFF0B6BFF),
        foregroundColor: Colors.white,
        disabledBackgroundColor:
            const Color(0xFF0B6BFF).withValues(alpha: 0.45),
        disabledForegroundColor: Colors.white.withValues(alpha: 0.92),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
      ),
      child: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Text(
              t('publish'),
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({
    this.light = false,
    this.enabled = true,
    this.backdrop = false,
  });

  final bool light;
  final bool enabled;

  /// Sou foto: ti sèk nwa transparan dèyè X la pou l rete klè
  /// sou foto klè kou fonse — yon sèl X, pa doub, pa flou.
  final bool backdrop;

  @override
  Widget build(BuildContext context) {
    final icon = Icon(
      Icons.close_rounded,
      size: 27,
      color: light ? const Color(0xFFFFFFFF) : const Color(0xFF111114),
    );
    return IconButton(
      // Pandan piblikasyon an, X la dezaktive: statut la pa
      // pibliye an silans apre moun lan fèmen paj la.
      onPressed: enabled ? () => safePop(context) : null,
      icon: backdrop
          ? Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.42),
                shape: BoxShape.circle,
              ),
              child: icon,
            )
          : icon,
    );
  }
}

/// Chan lejand statut (foto + videyo): miltiliy, tèks la defile anndan
/// chan an ak dwèt la, li pa janm maske ni defòme foto a. Stil pwòp
/// tankou gwo app yo, pi bèl: bwat nwa awondi, bòdi ble lè w ap ekri.
class StatusCaptionField extends StatefulWidget {
  const StatusCaptionField(
      {super.key, required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  static const emojis = [
    '😀',
    '😂',
    '🥰',
    '😍',
    '😘',
    '😎',
    '🤔',
    '😴',
    '😢',
    '😭',
    '😡',
    '🥳',
    '😇',
    '🤣',
    '😊',
    '🙏',
    '❤️',
    '💙',
    '🔥',
    '✨',
    '🎉',
    '👍',
    '👏',
    '💯',
    '🌹',
    '⭐',
    '☀️',
    '🌙',
    '🎵',
    '📸',
    '💪',
    '🙌',
  ];

  /// Mete emoji a nan chan an, kote kisè a ye a, san depase 140.
  static void insertEmoji(TextEditingController controller, String emoji) {
    final value = controller.value;
    final selection = value.selection;
    final start = selection.isValid ? selection.start : value.text.length;
    final end = selection.isValid ? selection.end : value.text.length;
    final next = value.text.replaceRange(start, end, emoji);
    if (next.length > 140) return;
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  @override
  State<StatusCaptionField> createState() => _StatusCaptionFieldState();
}

class _StatusCaptionFieldState extends State<StatusCaptionField> {
  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _openEmojis() async {
    _focus.unfocus();
    await safeShowModalBottomSheet<void>(
      context: context,
      guardKey: 'status-emoji',
      isScrollControlled: true,
      backgroundColor: const Color(0xFF17171C),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: GridView.count(
                  crossAxisCount: 8,
                  shrinkWrap: true,
                  children: [
                    for (final emoji in StatusCaptionField.emojis)
                      InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => StatusCaptionField.insertEmoji(
                            widget.controller, emoji),
                        child: Center(
                          child: KenEmoji3D(emoji, size: 36),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (mounted) _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      maxLength: 140,
      minLines: 1,
      maxLines: 4,
      keyboardType: TextInputType.multiline,
      textInputAction: TextInputAction.newline,
      scrollPadding: const EdgeInsets.only(bottom: 90),
      style: const TextStyle(color: Colors.white, fontSize: 15.5, height: 1.35),
      decoration: InputDecoration(
        counterText: '',
        hintText: widget.hint,
        hintStyle: const TextStyle(color: Colors.white70),
        prefixIcon: IconButton(
          onPressed: _openEmojis,
          icon: const Icon(Icons.emoji_emotions_outlined,
              color: Colors.white70, size: 22),
        ),
        filled: true,
        fillColor: Colors.black.withValues(alpha: 0.55),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.18)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(28),
          borderSide: const BorderSide(color: _blue, width: 1.6),
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      ),
    );
  }
}

/// Liy trim videyo a: yon sèl liy ble pou pati 14 segond la, moun lan
/// deplase l ak dwèt li sou liy lan (tape oswa glise), koulè a rete
/// ble tout tan. Etikèt tan yo anba, yo pa janm kouvri tèks la.
class StatusTrimLine extends StatelessWidget {
  const StatusTrimLine({
    super.key,
    required this.durationSec,
    required this.startSec,
    required this.onChanged,
    this.segmentSec = 14,
  });

  final double durationSec;
  final double startSec;
  final double segmentSec;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final maxStart = durationSec > segmentSec ? durationSec - segmentSec : 0.0;
    final start = startSec.clamp(0.0, maxStart);
    String fmt(double v) =>
        '${v.floor() ~/ 60}:${(v.floor() % 60).toString().padLeft(2, '0')}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final segW = durationSec <= 0
            ? width
            : (segmentSec / durationSec).clamp(0.0, 1.0) * width;
        final left = durationSec <= 0 ? 0.0 : (start / durationSec) * width;
        void moveTo(double dx) {
          if (durationSec <= 0 || maxStart <= 0) return;
          final center = dx - segW / 2;
          final next = (center / width * durationSec).clamp(0.0, maxStart);
          onChanged(next);
        }

        return Column(
          children: [
            GestureDetector(
              key: const ValueKey('status-trim-line'),
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => moveTo(d.localPosition.dx),
              onHorizontalDragUpdate: (d) => moveTo(d.localPosition.dx),
              child: SizedBox(
                height: 44,
                child: Stack(
                  alignment: Alignment.centerLeft,
                  children: [
                    Container(
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    Positioned(
                      left: left,
                      width: segW,
                      child: Container(
                        height: 9,
                        decoration: BoxDecoration(
                          color: _blue,
                          borderRadius: BorderRadius.circular(5),
                          boxShadow: [
                            BoxShadow(
                              color: _blue.withValues(alpha: 0.55),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: left - 2,
                      child: _TrimHandle(),
                    ),
                    Positioned(
                      left: left + segW - 10,
                      child: _TrimHandle(),
                    ),
                  ],
                ),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(fmt(start),
                    style: const TextStyle(
                        color: _blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
                Text('${segmentSec.toStringAsFixed(0)}s',
                    style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
                Text(fmt(start + segmentSec),
                    style: const TextStyle(
                        color: _blue,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _TrimHandle extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 12,
      height: 26,
      decoration: BoxDecoration(
        color: _blue,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: Colors.white, width: 1.6),
      ),
    );
  }
}

/// Animasyon audio k ap jwe a: ti ba yo danse pandan son an ap pase,
/// pwogrè a ranpli an ble. Lè l an poz, ba yo rete kalm.
class StatusVoiceWaveform extends StatefulWidget {
  const StatusVoiceWaveform({
    super.key,
    required this.playing,
    required this.progress,
  });

  final bool playing;
  final double progress;

  @override
  State<StatusVoiceWaveform> createState() => _StatusVoiceWaveformState();
}

class _StatusVoiceWaveformState extends State<StatusVoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 900));
    if (widget.playing) _anim.repeat();
  }

  @override
  void didUpdateWidget(StatusVoiceWaveform old) {
    super.didUpdateWidget(old);
    if (widget.playing && !_anim.isAnimating) {
      _anim.repeat();
    } else if (!widget.playing && _anim.isAnimating) {
      _anim.stop();
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const bars = 28;
    return AnimatedBuilder(
      animation: _anim,
      builder: (context, _) {
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < bars; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.6),
                child: Container(
                  width: 3.4,
                  height: widget.playing
                      ? 10 +
                          20 *
                              (0.5 +
                                  0.5 *
                                      math.sin(
                                          _anim.value * math.pi * 2 + i * 0.65))
                      : 10 + 8 * (0.5 + 0.5 * math.sin(i * 0.65)),
                  decoration: BoxDecoration(
                    color: i / bars <= widget.progress
                        ? _blue
                        : _violet.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Ring waveform statut vokal la: ti ba yo fè yon sèk otou
/// mikwo a, pwogrè a (0–30 s) ranpli an koulè, rès la rete
/// fèb. Pandan anrejistreman/koute, ba yo danse.
class StatusVoiceRing extends StatelessWidget {
  const StatusVoiceRing({
    super.key,
    required this.progress,
    required this.active,
    required this.dark,
    this.size = 168,
  });

  /// 0..1 (segond / 30, oswa pozisyon koute a).
  final double progress;
  final bool active;
  final bool dark;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _VoiceRingPainter(
          progress: progress.clamp(0.0, 1.0),
          active: active,
          dark: dark,
        ),
      ),
    );
  }
}

class _VoiceRingPainter extends CustomPainter {
  const _VoiceRingPainter({
    required this.progress,
    required this.active,
    required this.dark,
  });

  final double progress;
  final bool active;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    const bars = 48;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 16;
    for (var i = 0; i < bars; i++) {
      final angle = -math.pi / 2 + i / bars * math.pi * 2;
      final wave = 0.5 + 0.5 * math.sin(i * 0.9);
      final len = active ? 6 + 14 * wave : 6 + 7 * wave;
      final done = i / bars <= progress;
      final paint = Paint()
        ..color = done
            ? _violet
            : (dark ? Colors.white : const Color(0xFF111114))
                .withValues(alpha: 0.18)
        ..strokeWidth = 3.4
        ..strokeCap = StrokeCap.round;
      final inner =
          center + Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      final outer = center +
          Offset(math.cos(angle) * (radius + len),
              math.sin(angle) * (radius + len));
      canvas.drawLine(inner, outer, paint);
    }
  }

  @override
  bool shouldRepaint(_VoiceRingPainter old) =>
      old.progress != progress || old.active != active || old.dark != dark;
}

/// Statut tèks: 6 background Kendy yo, koulè tèks, pibliye.
/// Ekran « en cours » la: lè moun lan klike sou sèk pa l la
/// pandan yon statut ap pibliye an background, li wè anlè
/// ekran an « Publication en cours… » ak ba pwogrè a, aperçu
/// statut la, epi li ka soti, statut la kontinye ale nòmal.
/// Si piblikasyon an echwe: erè a vizib, bouton Réessayer +
/// Supprimer. Pa yon background kache.
class PendingStatusPage extends StatelessWidget {
  const PendingStatusPage({
    super.key,
    required this.dark,
    required this.group,
    required this.groups,
  });

  final bool dark;
  final StatusGroup? group;
  final List<StatusGroup> groups;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final bg = dark ? const Color(0xFF0B0B0D) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return Scaffold(
      backgroundColor: bg,
      body: SafeArea(
        child: ValueListenableBuilder<List<PendingStatus>>(
          valueListenable: StatusService.instance.pendingNotifier,
          builder: (context, pending, _) {
            return Column(
              children: [
                Row(
                  children: [
                    _CloseButton(light: dark, enabled: true),
                    const Spacer(),
                  ],
                ),
                Expanded(
                  child: pending.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                color: Color(0xFF0E9F6E),
                                size: 52,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                t('statusPublished'),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                              if (group != null) ...[
                                const SizedBox(height: 18),
                                FilledButton(
                                  onPressed: () {
                                    safePop(context);
                                    safePush(
                                      context,
                                      MaterialPageRoute<void>(
                                        builder: (_) => StatusViewerPage(
                                          groups: groups,
                                          initialGroup: groups.indexOf(group!),
                                        ),
                                      ),
                                    );
                                  },
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _blue,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: Text(t('status')),
                                ),
                              ],
                            ],
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
                          children: [
                            for (final job in pending)
                              _PendingStatusCard(
                                key: ValueKey(job.id),
                                job: job,
                                dark: dark,
                              ),
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PendingStatusCard extends StatelessWidget {
  const _PendingStatusCard({super.key, required this.job, required this.dark});

  final PendingStatus job;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final failed = job.isFailed;
    final compressing = job.phase == PendingStatusPhase.compressing;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1C1C20) : const Color(0xFFF4F4F7),
        borderRadius: BorderRadius.circular(22),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Banyè « en cours » la ANLÈ kat la, jan Kendy mande l.
          Container(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 11),
            color: failed
                ? const Color(0xFFE5484D).withValues(alpha: 0.12)
                : _blue.withValues(alpha: 0.10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      failed
                          ? Icons.error_outline_rounded
                          : Icons.cloud_upload_outlined,
                      size: 20,
                      color: failed ? const Color(0xFFE5484D) : _blue,
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Text(
                        failed
                            ? t('statusPublishFailed')
                            : t('statusPublishing'),
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: failed ? const Color(0xFFE5484D) : fg,
                        ),
                      ),
                    ),
                    if (!failed && compressing)
                      Text(
                        '${(job.progress * 100).round()} %',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: failed
                        ? 0
                        : compressing
                            ? job.progress
                            : null,
                    minHeight: 6,
                    color: failed ? const Color(0xFFE5484D) : _blue,
                    backgroundColor: (failed ? const Color(0xFFE5484D) : _blue)
                        .withValues(alpha: 0.18),
                  ),
                ),
              ],
            ),
          ),
          _preview(context),
          if (job.caption.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                job.caption,
                style: TextStyle(fontSize: 15, color: fg),
              ),
            ),
          if (failed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      onPressed: () =>
                          StatusService.instance.retryPending(job.id),
                      style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 48),
                      ),
                      child: Text(t('retry')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () =>
                          StatusService.instance.discardPending(job.id),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFFE5484D),
                        minimumSize: const Size(0, 48),
                      ),
                      child: Text(t('deleteStatus')),
                    ),
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: 14),
        ],
      ),
    );
  }

  Widget _preview(BuildContext context) {
    switch (job.kind) {
      case 'photo':
        final path = job.localPath;
        if (path == null) return const SizedBox(height: 40);
        return Image.file(
          File(path),
          height: 320,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => const SizedBox(height: 40),
        );
      case 'video':
        return Container(
          height: 220,
          color: Colors.black,
          child: const Center(
            child: Icon(
              Icons.play_circle_fill_rounded,
              color: Colors.white,
              size: 64,
            ),
          ),
        );
      case 'voice':
        return const SizedBox(
          height: 110,
          child: Center(
            child: Icon(Icons.mic_rounded, color: _blue, size: 44),
          ),
        );
      default:
        return Container(
          height: 220,
          decoration: BoxDecoration(
            image: DecorationImage(
              image: AssetImage(
                statusBackgrounds[job.bgIndex.clamp(0, 5)],
              ),
              fit: BoxFit.cover,
            ),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(24),
          child: Text(
            job.caption,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Color(job.textColor),
              shadows: statusTextShadowsFor(Color(job.textColor)),
            ),
          ),
        );
    }
  }
}

class StatusTextPage extends StatefulWidget {
  const StatusTextPage({super.key, required this.dark});

  final bool dark;

  @override
  State<StatusTextPage> createState() => _StatusTextPageState();
}

class _StatusTextPageState extends State<StatusTextPage> {
  final _controller = TextEditingController();
  int _bg = 0;
  // Background 1 an fonse: tèks la kòmanse blan #FFFFFF.
  int _color = 0xFFFFFFFF;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onTextChanged);
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  static const _colors = [
    0xFF111114,
    0xFFFFFFFF,
    0xFF2F7CF6,
    0xFF8B7CF0,
    0xFFE5484D,
    0xFF0E9F6E,
  ];

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      // Background vizib: anfile, soti touswit, pwogrè a sou
      // sèk pa w la anlè Akèy la.
      await StatusService.instance.enqueueText(
        text: text,
        textColor: statusTextColorFor(_bg, _color).toARGB32(),
        bgIndex: _bg,
      );
      if (!mounted) return;
      _toast(context, AppSettings.instance.t('statusPublishing'));
      safePop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, AppSettings.instance.t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final darkBg = statusBgIsDark(_bg);
    final textColor = statusTextColorFor(_bg, _color);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(statusBackgrounds[_bg], fit: BoxFit.cover),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    _CloseButton(light: darkBg, enabled: !_busy),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: _PublishBar(
                        busy: _busy,
                        // Vid = dezaktive (kontras 45%+), tèks = aktif.
                        onPublish:
                            _controller.text.trim().isEmpty ? null : _publish,
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 30),
                      child: TextField(
                        controller: _controller,
                        autofocus: true,
                        maxLines: null,
                        maxLength: 280,
                        textAlign: TextAlign.center,
                        // Fon fonse: kurseur blan #FFFFFF tou.
                        cursorColor: textColor,
                        style: TextStyle(
                          fontSize: 30,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                          shadows: statusTextShadowsFor(textColor),
                        ),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          counterText: '',
                          hintText: t('writeStatus'),
                          hintStyle: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: darkBg
                                ? const Color(0xFFFFFFFF)
                                    .withValues(alpha: 0.78)
                                : textColor.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  height: 58,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    itemCount: statusBackgrounds.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (context, i) => GestureDetector(
                      onTap: () => setState(() => _bg = i),
                      child: Container(
                        width: 44,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _bg == i ? _blue : Colors.transparent,
                            width: 2.6,
                          ),
                          image: DecorationImage(
                            image: AssetImage(statusBackgrounds[i]),
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (final color in _colors)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: GestureDetector(
                          key: ValueKey('status-text-color-$color'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _color = color),
                          child: Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Color(color),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: _color == color
                                    ? _blue
                                    : Colors.black.withValues(alpha: 0.15),
                                width: _color == color ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Statut foto: aperçu + lejand + pibliye.
class StatusPhotoPage extends StatefulWidget {
  const StatusPhotoPage({super.key, required this.dark, required this.file});

  final bool dark;
  final XFile file;

  @override
  State<StatusPhotoPage> createState() => _StatusPhotoPageState();
}

class _StatusPhotoPageState extends State<StatusPhotoPage> {
  final _caption = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await widget.file.readAsBytes();
      final ext = widget.file.name.split('.').last.toLowerCase();
      await StatusService.instance.enqueuePhoto(
        bytes: bytes,
        extension: ext.isEmpty ? 'jpg' : ext,
        caption: _caption.text,
      );
      if (!mounted) return;
      _toast(context, AppSettings.instance.t('statusPublishing'));
      safePop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, AppSettings.instance.t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final keyboard = MediaQuery.of(context).viewInsets.bottom;
    return Scaffold(
      backgroundColor: Colors.black,
      // Foto a pa defòme lè klavye a louvri: ekran an pa retresi,
      // se chan lejand la sèlman ki monte anlè klavye a.
      resizeToAvoidBottomInset: false,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Foto orizontal: menm foto a flou an backdrop ambient
          // dèyè l (pa bann nwa vid anlè/anba), foto a antye
          // nan mitan an san koupe.
          ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
              child: Image.file(
                File(widget.file.path),
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            ),
          ),
          const ColoredBox(color: Color(0x40000000)),
          Image.file(File(widget.file.path), fit: BoxFit.contain),
          SafeArea(
            child: Column(
              children: [
                Row(
                  children: [
                    _CloseButton(light: true, enabled: !_busy, backdrop: true),
                    const Spacer(),
                    Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: _PublishBar(busy: _busy, onPublish: _publish),
                    ),
                  ],
                ),
                const Spacer(),
                AnimatedPadding(
                  duration: const Duration(milliseconds: 180),
                  padding: EdgeInsets.fromLTRB(18, 0, 18, keyboard + 18),
                  child: StatusCaptionField(
                    controller: _caption,
                    hint: t('addCaption'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Statut videyo: chwazi pati 14 segond la (trim), aperçu an bouk, pibliye.
class StatusVideoPage extends StatefulWidget {
  const StatusVideoPage({super.key, required this.dark, required this.file});

  final bool dark;
  final XFile file;

  @override
  State<StatusVideoPage> createState() => _StatusVideoPageState();
}

class _StatusVideoPageState extends State<StatusVideoPage> {
  VideoPlayerController? _controller;
  final _caption = TextEditingController();
  double _startSec = 0;
  bool _busy = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final controller = VideoPlayerController.file(File(widget.file.path));
      _controller = controller;
      await controller.initialize();
      await controller.setLooping(false);
      controller.addListener(_onTick);
      if (!mounted) return;
      setState(() => _ready = true);
      await controller.play();
    } catch (_) {
      if (mounted) {
        _toast(context, AppSettings.instance.t('error'));
        safePop(context);
      }
    }
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final startMs = (_startSec * 1000).round();
    final posMs = controller.value.position.inMilliseconds;
    final totalMs = controller.value.duration.inMilliseconds;
    final endedShort =
        totalMs > 0 && !controller.value.isPlaying && posMs >= totalMs - 120;
    if (posMs >= startMs + 14000 || endedShort) {
      controller.seekTo(Duration(milliseconds: startMs));
      controller.play();
    }
  }

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    _caption.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ext = widget.file.name.split('.').last.toLowerCase();
      await StatusService.instance.enqueueVideo(
        filePath: widget.file.path,
        extension: ext.isEmpty ? 'mp4' : ext,
        caption: _caption.text,
        startMs: (_startSec * 1000).round(),
        sourceDurationMs: _controller?.value.duration.inMilliseconds ?? 0,
      );
      if (!mounted) return;
      _toast(context, AppSettings.instance.t('statusPublishing'));
      safePop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, AppSettings.instance.t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final controller = _controller;
    final durationSec =
        _ready ? controller!.value.duration.inMilliseconds / 1000 : 0.0;
    final maxStart = durationSec > 14 ? durationSec - 14 : 0.0;
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                _CloseButton(light: true, enabled: !_busy),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: _PublishBar(
                    busy: _busy,
                    onPublish: _ready ? _publish : null,
                  ),
                ),
              ],
            ),
            Expanded(
              child: Center(
                child: !_ready
                    ? const CircularProgressIndicator(color: Colors.white)
                    : GestureDetector(
                        onTap: () {
                          if (controller.value.isPlaying) {
                            controller.pause();
                          } else {
                            controller.play();
                          }
                          setState(() {});
                        },
                        child: AspectRatio(
                          aspectRatio: controller!.value.aspectRatio == 0
                              ? 9 / 16
                              : controller.value.aspectRatio,
                          child: VideoPlayer(controller),
                        ),
                      ),
              ),
            ),
            if (_ready && maxStart > 0) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Text(
                  t('trimVideo'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: StatusTrimLine(
                  durationSec: durationSec,
                  startSec: _startSec,
                  onChanged: (value) {
                    setState(() => _startSec = value);
                    controller?.seekTo(
                      Duration(milliseconds: (value * 1000).round()),
                    );
                    controller?.play();
                  },
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
              child: StatusCaptionField(
                controller: _caption,
                hint: t('addCaption'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Statut vokal: anrejistre (30 s maks), koute, pibliye.
class StatusVoicePage extends StatefulWidget {
  const StatusVoicePage({super.key, required this.dark});

  final bool dark;

  @override
  State<StatusVoicePage> createState() => _StatusVoicePageState();
}

class _StatusVoicePageState extends State<StatusVoicePage> {
  AudioRecorder? _recorder;
  final _player = AudioPlayer();
  Timer? _timer;
  String? _path;
  int _seconds = 0;
  bool _recording = false;
  bool _busy = false;
  bool _startingRecord = false;
  bool _playing = false;
  Duration _playPos = Duration.zero;
  Duration _playDur = Duration.zero;
  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    _subs.add(_player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() => _playing = state == PlayerState.playing);
    }));
    _subs.add(_player.onPositionChanged.listen((pos) {
      if (!mounted) return;
      setState(() => _playPos = pos);
    }));
    _subs.add(_player.onDurationChanged.listen((dur) {
      if (!mounted) return;
      setState(() => _playDur = dur);
    }));
    _subs.add(_player.onPlayerComplete.listen((_) {
      if (!mounted) return;
      setState(() {
        _playing = false;
        _playPos = Duration.zero;
      });
    }));
  }

  Future<void> _toggleListen() async {
    final path = _path;
    if (path == null) return;
    if (_playing) {
      await _player.pause();
    } else if (_playPos > Duration.zero &&
        _playDur > Duration.zero &&
        _playPos < _playDur) {
      await _player.resume();
    } else {
      await _player.play(DeviceFileSource(path));
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    final leftover = _path;
    _path = null;
    if (leftover != null) {
      unawaited(File(leftover).delete().catchError((_) => File(leftover)));
    }
    _recorder?.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      await _stop();
      return;
    }
    // Drapo a mete anvan premye await la: doub peze pa demare
    // 2 anrejistreman an paralèl.
    if (_startingRecord) return;
    _startingRecord = true;
    try {
      // Anrejistrè a kreye parese, sèlman lè yo peze mikwo a.
      _recorder ??= AudioRecorder();
      if (!await _recorder!.hasPermission()) {
        if (mounted) {
          _toast(context, AppSettings.instance.t('callPermissionDenied'));
        }
        return;
      }
      final dir = await getTemporaryDirectory();
      final path =
          '${dir.path}/status_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder!.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: path,
      );
      if (!mounted) return;
      setState(() {
        _recording = true;
        _seconds = 0;
        _path = null;
        _playing = false;
        _playPos = Duration.zero;
        _playDur = Duration.zero;
      });
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= 30) _stop();
      });
    } catch (_) {
      if (mounted) _toast(context, AppSettings.instance.t('error'));
    } finally {
      _startingRecord = false;
    }
  }

  Future<void> _stop() async {
    _timer?.cancel();
    String? path;
    try {
      path = await _recorder?.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _recording = false;
      _path = path;
    });
  }

  String _clock(int seconds) =>
      '0:${seconds.clamp(0, 30).toString().padLeft(2, '0')}';

  /// Efase anrejistreman an: fichye a ale, ekran an retounen
  /// nan eta kòmansman an (revèy 0:00 / 0:30).
  Future<void> _deleteRecording() async {
    await _player.stop();
    final path = _path;
    if (!mounted) return;
    setState(() {
      _path = null;
      _seconds = 0;
      _playing = false;
      _playPos = Duration.zero;
      _playDur = Duration.zero;
    });
    if (path != null) {
      unawaited(File(path).delete().catchError((_) => File(path)));
    }
  }

  /// Rekòmanse: efase sa ki la a epi anrejistre touswit.
  Future<void> _restartRecording() async {
    await _deleteRecording();
    if (mounted) await _toggleRecord();
  }

  Future<void> _publish() async {
    final path = _path;
    if (path == null || _busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await File(path).readAsBytes();
      await StatusService.instance.enqueueVoice(
        bytes: bytes,
        durationMs: (_seconds.clamp(1, 30)) * 1000,
      );
      if (!mounted) return;
      _toast(context, AppSettings.instance.t('statusPublishing'));
      safePop(context);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _toast(context, AppSettings.instance.t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = widget.dark ? Colors.white : const Color(0xFF111114);
    final sub = widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return Scaffold(
      backgroundColor: widget.dark ? const Color(0xFF0B0B0D) : Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: _busy ? null : () => safePop(context),
                  icon: Icon(Icons.close_rounded, size: 27, color: fg),
                ),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: _PublishBar(
                    busy: _busy,
                    onPublish: _path == null ? null : _publish,
                  ),
                ),
              ],
            ),
            const Spacer(),
            // Mikwo a nan mitan ring waveform la: pwogrè a vire
            // otou l pandan anrejistreman an (0–30 s) ak pandan
            // w ap koute l.
            Stack(
              alignment: Alignment.center,
              children: [
                StatusVoiceRing(
                  dark: widget.dark,
                  active: _recording || _playing,
                  progress: _recording
                      ? _seconds / 30
                      : (_path != null && _playDur.inMilliseconds > 0
                          ? _playPos.inMilliseconds / _playDur.inMilliseconds
                          : (_path != null ? _seconds / 30 : 0)),
                ),
                GestureDetector(
                  onTap: _toggleRecord,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 240),
                    width: 118,
                    height: 118,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _recording
                          ? const Color(0xFFE5484D)
                          : _violet.withValues(alpha: 0.14),
                      boxShadow: [
                        BoxShadow(
                          color:
                              (_recording ? const Color(0xFFE5484D) : _violet)
                                  .withValues(alpha: 0.35),
                          blurRadius: 34,
                          offset: const Offset(0, 12),
                        ),
                      ],
                    ),
                    child: Icon(
                      _recording ? Icons.stop_rounded : Icons.mic_rounded,
                      size: 52,
                      color: _recording ? Colors.white : _violet,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Revèy la toujou vizib: 0:00 / 0:30.
            Text(
              '${_clock(_playing || _playPos > Duration.zero ? _playPos.inSeconds : _seconds)} / 0:30',
              key: const ValueKey('status-voice-clock'),
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: fg,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _recording ? t('recording') : t('tapToRecord'),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              t('statusVoice'),
              style: TextStyle(fontSize: 14, color: sub),
            ),
            if (_path != null && !_recording) ...[
              const SizedBox(height: 26),
              StatusVoiceWaveform(
                playing: _playing,
                progress: _playDur.inMilliseconds == 0
                    ? 0
                    : (_playPos.inMilliseconds / _playDur.inMilliseconds)
                        .clamp(0.0, 1.0),
              ),
              const SizedBox(height: 8),
              Text(
                '${_playPos.inSeconds}s / '
                '${(_playDur.inSeconds == 0 ? _seconds : _playDur.inSeconds)}s',
                style: TextStyle(fontSize: 13.5, color: sub),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _toggleListen,
                    style: FilledButton.styleFrom(
                      backgroundColor: _violet,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 22, vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    icon: Icon(_playing
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded),
                    label: Text(_playing ? t('pauseListen') : t('listen')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _restartRecording,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: fg,
                      side: BorderSide(color: sub.withValues(alpha: 0.55)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                    label: Text(t('voiceRestart')),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _deleteRecording,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFFE5484D),
                      side: BorderSide(
                          color:
                              const Color(0xFFE5484D).withValues(alpha: 0.55)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(26),
                      ),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    label: Text(t('voiceDelete')),
                  ),
                ],
              ),
            ],
            const Spacer(),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}

/// Visualizè statut: ti ba pwogrè anlè an senkwo ak foto/videyo a,
/// non + pwofil + kilè l poste, J'aime, reponn, efase pou pwopriyetè a.
class StatusViewerPage extends StatefulWidget {
  const StatusViewerPage({
    super.key,
    required this.groups,
    required this.initialGroup,
  });

  final List<StatusGroup> groups;
  final int initialGroup;

  @override
  State<StatusViewerPage> createState() => _StatusViewerPageState();
}

class _StatusViewerPageState extends State<StatusViewerPage> {
  late int _groupIndex;
  int _itemIndex = 0;
  int _itemSeq = 0;
  final ValueNotifier<double> _progress = ValueNotifier(0);
  bool _paused = false;
  DateTime? _sheetClosedAt;
  bool _liked = false;
  int _views = 0;
  int _likes = 0;
  Timer? _timer;
  Timer? _seenTimer;
  StreamSubscription<List<StatusViewer>>? _viewersSub;
  StreamSubscription<List<StatusViewer>>? _likersSub;
  VideoPlayerController? _video;
  VideoPlayerController? _nextVideo;
  String? _nextVideoItemId;


  /// Id statut videyo/vokal ki pa nan kach epi ki pa ka chaje
  /// (offline): mesaj « Hors ligne » + Réessayer parèt, epi
  /// timer a kontinye olye l bloke sou yon spinner.
  String? _offlineMediaItemId;

  /// Telechajman kach an kou (kle status-<id>): yon sèl
  /// telechajman pa statut, tout apèlan pataje menm Future a
  /// (download-first pwen 10, pa streaming + telechajman).
  final Map<String, Future<File?>> _mediaDownloadsInFlight = {};
  AudioPlayer? _audio;
  final _reply = TextEditingController();
  final _replyFocus = FocusNode();
  final _zoomController = TransformationController();
  bool _zoomed = false;
  late List<StatusGroup> _groups;
  StreamSubscription<List<StatusGroup>>? _groupsSub;
  bool _closed = false;

  /// Direksyon slide tranzisyon ant kontak yo: true = nouvo
  /// kontak la antre depi adwat (pwochen), false = depi agòch.
  bool _slideFromRight = true;

  /// Glise desann pou fèmen (jan WhatsApp): distans dwèt la
  /// desann, kontni an swiv li epi li fonn.
  double _dragDy = 0;
  bool _likeBusy = false;
  bool _replyBusy = false;

  /// Yon sèl pwopriyetè navigasyon an: viewer a fèmen yon sèl fwa.
  void _closeViewer() {
    if (_closed || !mounted) return;
    // safePop: si yon dialog/fèy anlè viewer a, nou pa fèmen dialog
    // la; _closed rete false pou yon lòt esè ka fèmen viewer a vre.
    if (safePop(context)) {
      _closed = true;
    } else if (!Navigator.of(context).canPop()) {
      _closed = true;
    }
  }

  StatusGroup get _group => _groups[_groupIndex];
  StatusItem get _item => _group.items[_itemIndex];

  @override
  void initState() {
    super.initState();
    _groups = widget.groups;
    _groupIndex = widget.initialGroup;
    // Rekòmanse sou premye statut poko wè a (jan WhatsApp); si
    // tout wè, li rekòmanse nan kòmansman an.
    final firstUnseen = _group.firstUnseenIndex;
    _itemIndex =
        firstUnseen > 0 ? firstUnseen.clamp(0, _group.items.length - 1) : 0;
    // Chanjman statut yo an tan reyèl pandan w ap gade yo: nouvo
    // statut, efasman, ekspirasyon — tout bagay reyèl, apati sèvè a.
    _groupsSub = StatusService.instance.groupsStream().listen(
          _onGroupsChanged,
          onError: (_) {},
        );
    _replyFocus.addListener(() {
      if (_replyFocus.hasFocus) {
        _pause();
      } else {
        _resume();
      }
    });
    _startItem();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _seenTimer?.cancel();
    _progress.dispose();
    _nextVideo?.dispose();
    _groupsSub?.cancel();
    _viewersSub?.cancel();
    _likersSub?.cancel();
    _video?.dispose();
    _audio?.dispose();
    _reply.dispose();
    _replyFocus.dispose();
    _zoomController.dispose();
    super.dispose();
  }

  /// Sèvè a voye nouvo lis statut la: kenbe pozisyon an sou menm
  /// statut la si l toujou la; si yo efase l / li ekspire pandan w
  /// ap gade l, pase nan pwochen an oswa fèmen si pa genyen ankò.
  void _onGroupsChanged(List<StatusGroup> groups) {
    if (!mounted || _closed) return;
    if (groups.isEmpty) {
      // Tout statut yo disparèt: viewer a fèmen, li pa rete sou
      // ansyen done.
      _closeViewer();
      return;
    }
    final currentId = _item.id;
    final currentOwner = _group.ownerId;
    for (var g = 0; g < groups.length; g++) {
      final i = groups[g].items.indexWhere((e) => e.id == currentId);
      if (i >= 0) {
        setState(() {
          _groups = groups;
          _groupIndex = g;
          _itemIndex = i;
        });
        return;
      }
    }
    // Statut aktyèl la disparèt sou sèvè a.
    final ownerGroup = groups.where((g) => g.ownerId == currentOwner).toList();
    setState(() => _groups = groups);
    if (ownerGroup.isNotEmpty) {
      setState(() {
        _groupIndex = groups.indexOf(ownerGroup.first);
        _itemIndex = _itemIndex.clamp(0, ownerGroup.first.items.length - 1);
      });
      _startItem();
    } else if (_groupIndex < groups.length) {
      setState(() => _itemIndex = 0);
      _startItem();
    } else {
      _closeViewer();
    }
  }

  /// Kle kach offline medya statut la: kategori video/voice,
  /// kle status-<id> (mare ak kont lan nan OfflineMediaCache).
  String _statusMediaKey(StatusItem item) => 'status-${item.id}';

  String _statusMediaExtension(StatusItem item) {
    final fallback = item.kind == 'voice' ? 'm4a' : 'mp4';
    final url = item.mediaUrl ?? '';
    final path = url.split('?').first;
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return fallback;
    final ext = path.substring(dot + 1).toLowerCase();
    return RegExp(r'^[a-z0-9]{2,5}$').hasMatch(ext) ? ext : fallback;
  }

  /// Fichye kach la si statut la deja telechaje: viewer a li l
  /// AN PREMYE, san okenn resolve/rezo (offline vre).
  Future<File?> _cachedStatusMedia(StatusItem item) {
    final uid = StatusService.instance.myId ?? '';
    if (uid.isEmpty) return Future<File?>.value(null);
    return OfflineMediaCache.instance.cachedFile(
      uid,
      item.kind,
      _statusMediaKey(item),
      extension: _statusMediaExtension(item),
    );
  }

  /// Download-first (pwen 10): telechaje fichye a nan kach la
  /// AN PREMYE, apre jwe fichye lokal la — yon sèl telechajman,
  /// pa streaming ExoPlayer + telechajman konplè an paralèl
  /// (2x done mobil). Dedupe pa statut: preload + lekti a
  /// pataje menm telechajman an.
  Future<File?> _ensureStatusMedia(StatusItem item, String resolvedUrl) {
    final uid = StatusService.instance.myId ?? '';
    if (uid.isEmpty || resolvedUrl.isEmpty) {
      return Future<File?>.value(null);
    }
    final key = _statusMediaKey(item);
    return _mediaDownloadsInFlight.putIfAbsent(
      key,
      () => OfflineMediaCache.instance
          .download(uid, item.kind, key, resolvedUrl,
              extension: _statusMediaExtension(item))
          .whenComplete(() => _mediaDownloadsInFlight.remove(key)),
    );
  }

  void _markOfflineMedia(StatusItem item, int itemSeq) {
    if (!mounted || itemSeq != _itemSeq) return;
    setState(() => _offlineMediaItemId = item.id);
  }

  /// Bouton Réessayer mesaj offline la: rekòmanse menm statut
  /// la (kach an premye, sinon resolve ankò).
  void _retryCurrentMedia() {
    _progress.value = 0;
    unawaited(_startItem());
  }

  /// Prechaje pwochen statut la pandan aktyèl la ap jwe: foto a
  /// nan kach disk la, videyo a prepare an poz (apati kach
  /// disk la si l deja la, san resolve). Pa gen ekran
  /// nwa/vid lè yo pase nan pwochen an.
  void _preloadNext() {
    StatusItem? next;
    if (_itemIndex < _group.items.length - 1) {
      next = _group.items[_itemIndex + 1];
    } else if (_groupIndex < _groups.length - 1) {
      next = _groups[_groupIndex + 1].items.firstOrNull;
    }
    if (next == null) return;
    if (next.kind == 'photo') {
      CachedImageCache.warm(next.mediaUrl);
    } else if (next.kind == 'video' &&
        next.mediaUrl != null &&
        _nextVideoItemId != next.id) {
      final item = next;
      // Vag 2: ansyen kontwolè prechaje a dispose anvan ranplasman
      // (fwit dekodè videyo Android lè yo swipe rapid).
      _nextVideo?.dispose();
      _nextVideoItemId = item.id;
      _nextVideo = null;
      unawaited(() async {
        try {
          // Download-first (pwen 10): kach la an premye, sinon
          // telechaje nan kach la (yon sèl telechajman, pataje
          // ak lekti a), apre kontwolè FICHYE a prepare an poz.
          var file = await _cachedStatusMedia(item);
          if (file == null) {
            final resolved =
                await R2MediaService.instance.resolve(item.mediaUrl);
            if (resolved == null) return;
            file = await _ensureStatusMedia(item, resolved);
          }
          if (!mounted || _nextVideoItemId != item.id || file == null) {
            return;
          }
          final controller = VideoPlayerController.file(file);
          _nextVideo = controller;
          await controller.initialize();
          await controller.seekTo(Duration(milliseconds: item.mediaStartMs));
        } catch (_) {}
      }());
    }
  }

  Future<void> _startItem() async {
    final itemSeq = ++_itemSeq;
    _timer?.cancel();
    _timer = null;
    final oldVideo = _video;
    _video = null;
    final oldAudio = _audio;
    _audio = null;
    await oldVideo?.dispose();
    await oldAudio?.dispose();
    if (!mounted || itemSeq != _itemSeq) return;

    _progress.value = 0;
    _offlineMediaItemId = null;
    _paused = false;
    _zoomed = false;
    _zoomController.value = Matrix4.identity();
    final item = _item;
    if (!_group.isMine) {
      // « Wè » apre ~1 segond sou menm statut la, konfime sou sèvè a.
      _seenTimer?.cancel();
      _seenTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted && !_closed && _item.id == item.id) {
          StatusService.instance.markSeen(item.id);
        }
      });
    }
    _liked = false;
    _views = 0;
    _likes = 0;
    if (mounted) setState(() {});
    // J'aime + kontè yo soti sou sèvè a.
    StatusService.instance.hasLiked(item.id).then((value) {
      if (mounted && itemSeq == _itemSeq && _item.id == item.id) {
        setState(() => _liked = value);
      }
    }).catchError((Object e) => logError('hasLiked', e));
    _viewersSub?.cancel();
    _viewersSub = null;
    _likersSub?.cancel();
    _likersSub = null;
    if (_group.isMine) {
      // Kontè yo = longè lis stream yo sèlman (pa gen counts()
      // anplis, pa gen trip kontè). Menm stream pataje ak fèy
      // lis vues/likes la.
      // Kontè vues la an tan reyèl, apati vrè done sèvè a.
      _viewersSub =
          StatusService.instance.viewersStream(item).listen((viewers) {
        if (mounted && itemSeq == _itemSeq && _item.id == item.id) {
          setState(() => _views = viewers.length);
        }
      }, onError: (_) {});
      // Kontè J'aime la an tan reyèl tou, apati vrè done sèvè a.
      _likersSub = StatusService.instance.likersStream(item).listen((likers) {
        if (mounted && itemSeq == _itemSeq && _item.id == item.id) {
          setState(() => _likes = likers.length);
        }
      }, onError: (_) {});
    }

    _preloadNext();
    if (item.kind == 'video' && item.mediaUrl != null) {
      final prepared = _nextVideoItemId == item.id ? _nextVideo : null;
      if (prepared != null) {
        _nextVideo = null;
        _nextVideoItemId = null;
      }
      VideoPlayerController? controller = prepared;
      if (controller == null) {
        // Kach an premye, san resolve: offline li jwe dirèk.
        final cached = await _cachedStatusMedia(item);
        if (!mounted || itemSeq != _itemSeq) return;
        if (cached != null) {
          controller = VideoPlayerController.file(cached);
        } else {
          final resolved =
              await R2MediaService.instance.resolve(item.mediaUrl);
          if (!mounted || itemSeq != _itemSeq) return;
          if (resolved == null) {
            // Pa kache + offline: mesaj pwòp + Réessayer, epi
            // nou kontinye jous timer a (li pa bloke).
            _offlineMediaItemId = item.id;
            if (mounted) setState(() {});
          } else {
            // Download-first: yon sèl telechajman, apre fichye
            // lokal la jwe. Fallback streaming SÈLMAN si
            // telechajman an echwe (pa an paralèl, pwen 10).
            final file = await _ensureStatusMedia(item, resolved);
            if (!mounted || itemSeq != _itemSeq) return;
            controller = file != null
                ? VideoPlayerController.file(file)
                : VideoPlayerController.networkUrl(Uri.parse(resolved));
          }
        }
      }
      _video = controller;
      // Chajman an fèt an background: ekran an montre poster a
      // (premye imaj la depi l pare) ak yon ti endikatè diskrè,
      // pa janm ekran nwa ak gwo sèk. Lè siyal la monte, videyo
      // a li san pwoblèm (re-esè otomatik si chajman an echwe).
      if (controller != null) {
        unawaited(_initVideo(controller, item, itemSeq));
      }
    } else if (item.kind == 'voice' && item.mediaUrl != null) {
      final audio = AudioPlayer();
      _audio = audio;
      try {
        // Kach an premye, san resolve: offline li jwe dirèk.
        final cached = await _cachedStatusMedia(item);
        if (cached != null) {
          if (mounted && itemSeq == _itemSeq) {
            await audio.play(DeviceFileSource(cached.path));
          }
        } else {
          final resolved =
              await R2MediaService.instance.resolve(item.mediaUrl);
          if (resolved != null && mounted && itemSeq == _itemSeq) {
            // Download-first vokal la tou (pwen 10).
            final file = await _ensureStatusMedia(item, resolved);
            if (!mounted || itemSeq != _itemSeq) return;
            await audio.play(file != null
                ? DeviceFileSource(file.path)
                : UrlSource(resolved));
          } else if (mounted && itemSeq == _itemSeq) {
            _markOfflineMedia(item, itemSeq);
          }
        }
      } catch (_) {
        _markOfflineMedia(item, itemSeq);
      }
      if (!mounted || itemSeq != _itemSeq) {
        await audio.dispose();
        return;
      }
    }

    if (!mounted || itemSeq != _itemSeq) return;
    final totalMs = item.durationMs.clamp(1000, 30000);
    _timer = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (_paused || !mounted || itemSeq != _itemSeq) return;
      if (item.isExpired) {
        _next(auto: true);
        return;
      }
      final video = _video;
      if (item.kind == 'video') {
        if (_offlineMediaItemId == item.id) {
          // Pa kache + offline: mesaj la parèt ak Réessayer,
          // men timer a kontinye nòmalman (li pa bloke sou
          // spinner a): statut la pase apre dire li si moun
          // lan pa peze Réessayer anvan.
          _progress.value += 50 / totalMs;
          if (_progress.value >= 1) _next(auto: true);
          return;
        }
        // Pandan videyo a ap chaje, ba pwogrè a tann li: statut
        // la pa pase anvan moun lan wè l.
        if (video == null || !video.value.isInitialized) return;
        final posMs = video.value.position.inMilliseconds;
        final elapsed = posMs - item.mediaStartMs;
        _progress.value = (elapsed / totalMs).clamp(0, 1);
        if (elapsed >= totalMs) _next(auto: true);
        return;
      }
      _progress.value += 50 / totalMs;
      if (_progress.value >= 1) _next(auto: true);
    });
  }

  /// Inisyalize videyo statut la an background. Depi premye imaj
  /// la pare (poster a), ekran an montre l touswit menm si
  /// koneksyon an dousman; ti endikatè a rete diskrè sou videyo
  /// a pandan chajman an. Si chajman an echwe (siyal fèb), nou
  /// re-eseye otomatikman jous li pase.
  Future<void> _initVideo(
    VideoPlayerController controller,
    StatusItem item,
    int itemSeq, {
    int attempt = 0,
  }) async {
    void onChanged() {
      if (mounted && itemSeq == _itemSeq && _video == controller) {
        setState(() {});
      }
    }

    controller.addListener(onChanged);
    try {
      if (!controller.value.isInitialized) {
        await controller.initialize().timeout(const Duration(seconds: 15));
        await controller.seekTo(Duration(milliseconds: item.mediaStartMs));
      }
      if (!mounted || itemSeq != _itemSeq || _video != controller) return;
      setState(() {});
      if (!_paused) await controller.play();
    } catch (_) {
      if (!mounted || itemSeq != _itemSeq || _video != controller) return;
      if (attempt >= 4) {
        // Tout re-esè yo echwe: mesaj offline + Réessayer,
        // timer a debloke olye l tann pou tout tan.
        _markOfflineMedia(item, itemSeq);
        return;
      }
      await Future<void>.delayed(const Duration(seconds: 2));
      if (!mounted || itemSeq != _itemSeq || _video != controller) return;
      final resolved = await R2MediaService.instance
          .resolve(item.mediaUrl, forceRefresh: true);
      if (!mounted || itemSeq != _itemSeq) return;
      if (resolved == null) {
        _markOfflineMedia(item, itemSeq);
        return;
      }
      final file = await _ensureStatusMedia(item, resolved);
      if (!mounted || itemSeq != _itemSeq) return;
      final fresh = file != null
          ? VideoPlayerController.file(file)
          : VideoPlayerController.networkUrl(Uri.parse(resolved));
      _video = fresh;
      controller.removeListener(onChanged);
      unawaited(controller.dispose());
      if (mounted) setState(() {});
      await _initVideo(fresh, item, itemSeq, attempt: attempt + 1);
    }
  }

  void _pause() {
    _paused = true;
    _video?.pause();
    _audio?.pause();
  }

  void _resume() {
    _paused = false;
    _video?.play();
    _audio?.resume();
  }

  /// Pwochen statut la. Nan menm moun lan: 2yèm, 3yèm... youn
  /// apre lòt. Lè moun lan fini:
  /// - otomatik (timer): sote dirèk sou pwochen kontak ki gen
  ///   statut poko wè, li kòmanse sou premye poko wè li a; si
  ///   pa gen poko wè ankò, visualizè a fèmen (jan WhatsApp).
  /// - tape adwat (manyèl): kontak apre a nan lòd la, menm si
  ///   tout statut li yo deja wè.
  void _next({bool auto = false}) {
    if (_itemIndex < _group.items.length - 1) {
      setState(() => _itemIndex++);
      _startItem();
      return;
    }
    _slideFromRight = true;
    if (auto) {
      for (var g = _groupIndex + 1; g < _groups.length; g++) {
        final group = _groups[g];
        if (!group.isMine && group.hasUnseen) {
          setState(() {
            _groupIndex = g;
            final firstUnseen = group.firstUnseenIndex;
            _itemIndex = firstUnseen > 0
                ? firstUnseen.clamp(0, group.items.length - 1)
                : 0;
          });
          _startItem();
          return;
        }
      }
      _closeViewer();
      return;
    }
    if (_groupIndex < _groups.length - 1) {
      setState(() {
        _groupIndex++;
        _itemIndex = 0;
      });
      _startItem();
    } else {
      _closeViewer();
    }
  }

  void _previous() {
    if (_itemIndex > 0) {
      setState(() => _itemIndex--);
      _startItem();
    } else if (_groupIndex > 0) {
      _slideFromRight = false;
      setState(() {
        _groupIndex--;
        _itemIndex = _group.items.length - 1;
      });
      _startItem();
    } else {
      _progress.value = 0;
      _startItem();
    }
  }

  Future<void> _toggleLike() async {
    if (_likeBusy) return;
    _likeBusy = true;
    final itemId = _item.id;
    try {
      final liked = await StatusService.instance.toggleLike(itemId);
      if (mounted && _item.id == itemId) {
        setState(() => _liked = liked);
      }
    } catch (_) {
      if (mounted) _toast(context, AppSettings.instance.t('error'));
    } finally {
      _likeBusy = false;
    }
  }

  Future<void> _sendReply() async {
    if (_replyBusy) return;
    final body = _reply.text.trim();
    if (body.isEmpty) return;
    _replyBusy = true;
    final item = _item;
    try {
      await StatusService.instance.reply(item, body);
      // Tèks la efase sèlman apre sèvè a konfime.
      if (mounted) {
        _reply.clear();
        _replyFocus.unfocus();
        _toast(context, AppSettings.instance.t('replySent'));
      }
    } catch (_) {
      if (mounted) _toast(context, AppSettings.instance.t('error'));
    } finally {
      _replyBusy = false;
    }
  }

  Future<void> _delete() async {
    final t = AppSettings.instance.t;
    _pause();
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        content: Text(t('deleteStatusConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('no')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(
              t('yes'),
              style: const TextStyle(color: Color(0xFFE5484D)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      _resume();
      return;
    }
    final deletingId = _item.id;
    try {
      await StatusService.instance.deleteStatus(_item);
      if (!mounted || _closed) return;
      _toast(context, t('statusDeleted'));
      // Si stream lan deja avanse sou yon lòt statut, pa fèmen l.
      if (_item.id == deletingId) _closeViewer();
    } catch (_) {
      if (!mounted) return;
      _toast(context, t('error'));
      _resume();
    }
  }

  /// Lis moun ki gade statut la an tan reyèl: foto, non, kilè.
  void _showViewers() => _showPeopleSheet(
        title: AppSettings.instance.t('viewers'),
        emptyText: AppSettings.instance.t('noViews'),
        stream: StatusService.instance.viewersStream(_item),
        icon: Icons.visibility_rounded,
      );

  /// Lis moun ki renmen statut la an tan reyèl: foto, non, kilè.
  void _showLikers() => _showPeopleSheet(
        title: AppSettings.instance.t('likedBy'),
        emptyText: AppSettings.instance.t('noLikes'),
        stream: StatusService.instance.likersStream(_item),
        icon: Icons.favorite_rounded,
        iconColor: const Color(0xFFE5484D),
      );

  /// Chan modèn pwofesyonèl pou lis moun yo: li monte, li defile
  /// byen menm lè gen anpil moun, kontè a an tan reyèl.
  void _showPeopleSheet({
    required String title,
    required String emptyText,
    required Stream<List<StatusViewer>> stream,
    required IconData icon,
    Color iconColor = _blue,
  }) {
    _pause();
    final viewerContext = context;
    var openingChat = false;
    safeShowModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatusPeopleSheet(
        title: title,
        emptyText: emptyText,
        stream: stream,
        icon: icon,
        iconColor: iconColor,
        onTapPerson: (person, sheetCtx) {
          // Klike moun ki gade statut ou a: fèmen fèy la,
          // louvri diskisyon 1-a-1 a nòmal nan chat la.
          // Visualizè a rete an poz dèyè chat la, li
          // reprann lè w soti.
          openingChat = true;
          if (!safePop(sheetCtx)) {
            openingChat = false;
            return;
          }
          safePush(
            viewerContext,
            MaterialPageRoute<void>(
              builder: (_) => ChatPage(
                dark: AppSettings.instance.dark.value,
                otherId: person.userId,
                name: person.name,
                phone: '',
                photoUrl: person.photoUrl,
              ),
            ),
            guardKey: 'status-chat-${person.userId}',
          ).whenComplete(() {
            if (!mounted) return;
            _sheetClosedAt = DateTime.now();
            _resume();
          });
        },
      ),
    ).whenComplete(() {
      // Tape ki fèmen fèy la pa dwe tonbe sou zòn tape a epi
      // sote yon statut: nou inyore tape yo pandan 400 ms.
      // Si se chat la k ap louvri, visualizè a rete an poz
      // dèyè chat la epi li reprann lè w soti nan chat la.
      _sheetClosedAt = DateTime.now();
      if (!openingChat) _resume();
    });
  }

  void _showReplies() {
    final t = AppSettings.instance.t;
    _pause();
    safeShowModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.55),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: FutureBuilder<List<Map<String, dynamic>>>(
            future: StatusService.instance.repliesFor(_item.id),
            builder: (context, snapshot) {
              final replies = snapshot.data ?? const [];
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 42,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD8D8DE),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(22, 16, 22, 6),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.chat_bubble_rounded,
                            size: 19,
                            color: _blue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            t('replies'),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111114),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 11, vertical: 5),
                          decoration: BoxDecoration(
                            color: _blue.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            '${replies.length}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: _blue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (replies.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 18, 24, 40),
                      child: Text(
                        t('noReplies'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF5A5A63), fontWeight: FontWeight.w600),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 22),
                        itemCount: replies.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          indent: 68,
                          color: Color(0xFFF0F0F3),
                        ),
                        itemBuilder: (context, i) {
                          final reply = replies[i];
                          final name = (reply['sender_name'] as String?) ?? '';
                          final createdRaw = reply['created_at']?.toString();
                          final created = createdRaw == null
                              ? null
                              : DateTime.tryParse(createdRaw)?.toLocal();
                          return Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 9),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: _blue.withValues(alpha: 0.55),
                                      width: 2,
                                    ),
                                  ),
                                  child: PersonAvatar(
                                    name: name,
                                    radius: 21,
                                    photoUrl:
                                        reply['sender_photo_url'] as String?,
                                    openOnTap: true,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w700,
                                                fontSize: 15,
                                                color: Color(0xFF111114),
                                              ),
                                            ),
                                          ),
                                          if (created != null)
                                            Text(
                                              statusTimeAgo(created),
                                              style: const TextStyle(
                                                color: Color(0xFF8A8A93),
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        (reply['body'] as String?) ?? '',
                                        style: const TextStyle(
                                          fontSize: 14.5,
                                          color: Color(0xFF3A3A40),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
            ),
          ),
      ),
    ).whenComplete(() {
      // Tape ki fèmen fèy la pa dwe tonbe sou zòn tape a epi
      // sote yon statut: nou inyore tape yo pandan 400 ms.
      _sheetClosedAt = DateTime.now();
      _resume();
    });
  }

  Widget _content() {
    final item = _item;
    switch (item.kind) {
      case 'photo':
        return Stack(
          fit: StackFit.expand,
          children: [
            // Foto orizontal: backdrop ambient flou ak menm
            // foto a dèyè, pa bann nwa vid.
            ClipRect(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: CachedNetImage(
                  url: item.mediaUrl ?? '',
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  cacheWidth: 360,
                  placeholder: const ColoredBox(color: Colors.black),
                  errorWidget: const ColoredBox(color: Colors.black),
                ),
              ),
            ),
            const ColoredBox(color: Color(0x40000000)),
            // Zoum/agrandi foto a ak men (pinch), jan gwo APK yo.
            // Pandan zoum lan, ba pwogrè a kanpe; li reprann lè foto
            // a tounen nan gwosè nòmal li.
            InteractiveViewer(
              transformationController: _zoomController,
              minScale: 1,
              maxScale: 4,
              panEnabled: _zoomed,
              onInteractionStart: (_) {
                _zoomed = true;
                _pause();
              },
              onInteractionEnd: (_) {
                // Lage dwèt la = foto a dezoume, retounen nòmal
                // touswit (Kendy 2026-12-20): li pa rete zoom.
                _zoomed = false;
                _zoomController.value = Matrix4.identity();
                if (!_replyFocus.hasFocus) _resume();
                if (mounted) setState(() {});
              },
              child: CachedNetImage(
                url: item.mediaUrl ?? '',
                fit: BoxFit.contain,
                width: double.infinity,
                height: double.infinity,
                cacheWidth: 1080,
                placeholder: const SizedBox.expand(),
                errorWidget: const Center(
                  child: Icon(Icons.image_outlined,
                      size: 54, color: Colors.white38),
                ),
              ),
            ),
            // Lejand lan anba sou foto a menm, nan zòn foto a,
            // ak fond nwa transparan: li pa janm monte sou chan
            // repons lan, ki anba zòn foto a apa (2026-12-20).
            if (item.textContent.isNotEmpty)
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Center(
                  child: Container(
                    key: const ValueKey('status-caption'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      item.textContent,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(color: Colors.black54, blurRadius: 12)
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'video':
        final video = _video;
        final ready = video != null && video.value.isInitialized;
        final buffering = !ready || video.value.isBuffering;
        return Stack(
          fit: StackFit.expand,
          children: [
            // Pa janm ekran nwa: fond degrade + foto moun lan
            // flou dèyè, poster videyo a (premye imaj la) parèt
            // touswit depi l pare, menm si koneksyon an dousman.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF1B2A4A), Color(0xFF3B2A5E)],
                ),
              ),
            ),
            if (item.ownerPhotoUrl != null && item.ownerPhotoUrl!.isNotEmpty)
              ClipRect(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: CachedNetImage(
                    url: item.ownerPhotoUrl!,
                    fit: BoxFit.cover,
                    width: double.infinity,
                    height: double.infinity,
                    cacheWidth: 360,
                    permanent: true,
                    placeholder: const SizedBox.expand(),
                    errorWidget: const SizedBox.expand(),
                  ),
                ),
              ),
            const ColoredBox(color: Color(0x59000000)),
            if (ready)
              Center(
                child: AspectRatio(
                  aspectRatio: video.value.aspectRatio == 0
                      ? 9 / 16
                      : video.value.aspectRatio,
                  child: VideoPlayer(video),
                ),
              ),
            // Ti endikatè diskrè sou videyo a pandan chajman an,
            // pa gwo sèk nan mitan ekran nwa a.
            if (buffering && _offlineMediaItemId != item.id)
              Positioned(
                right: 16,
                bottom: 72,
                child: Container(
                  width: 30,
                  height: 30,
                  padding: const EdgeInsets.all(7),
                  decoration: const BoxDecoration(
                    color: Color(0x66000000),
                    shape: BoxShape.circle,
                  ),
                  child: const CircularProgressIndicator(
                    strokeWidth: 2.2,
                    color: Colors.white,
                  ),
                ),
              ),
            // Lejand lan anba sou foto a menm, nan zòn foto a,
            // ak fond nwa transparan: li pa janm monte sou chan
            // repons lan, ki anba zòn foto a apa (2026-12-20).
            if (item.textContent.isNotEmpty)
              Positioned(
                left: 20,
                right: 20,
                bottom: 18,
                child: Center(
                  child: Container(
                    key: const ValueKey('status-caption'),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      item.textContent,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        shadows: [
                          Shadow(color: Colors.black54, blurRadius: 12)
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      case 'voice':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8B7CF0), Color(0xFF2F7CF6)],
            ),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.mic_rounded,
                    size: 56,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 18; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2.5),
                        child: Container(
                          width: 4,
                          height: 14.0 + ((i * 37) % 30),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.85),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      default:
        final bg = item.bgIndex.clamp(0, statusBackgrounds.length - 1);
        return Stack(
          fit: StackFit.expand,
          children: [
            Image.asset(statusBackgrounds[bg], fit: BoxFit.cover),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(34, 90, 34, 120),
                child: Text(
                  item.textContent,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 30,
                    height: 1.28,
                    fontWeight: FontWeight.w800,
                    // Koulè chwazi a egzakteman, jan l te
                    // parèt nan aperçu a lè yo te pibliye l.
                    color: statusTextColorFor(bg, item.textColor),
                    shadows: statusTextShadowsFor(
                        statusTextColorFor(bg, item.textColor)),
                  ),
                ),
              ),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final item = _item;
    final darkBg = item.kind != 'text' || statusBgIsDark(item.bgIndex);
    final headerColor =
        darkBg ? const Color(0xFFFFFFFF) : const Color(0xFF111114);
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Tranzisyon slide/fade lè kontak la chanje (kle =
                // pwopriyetè a: chanjman statut menm moun pa
                // re-anime), epi kontni an swiv dwèt la lè yo
                // glise desann pou fèmen.
                Transform.translate(
                  offset: Offset(0, _dragDy),
                  child: Opacity(
                    opacity: 1 - (_dragDy / 500).clamp(0.0, 0.45),
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey('status-group-${_group.ownerId}'),
                      tween: Tween(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOutCubic,
                      builder: (context, value, child) => Opacity(
                        opacity: value,
                        child: Transform.translate(
                          offset: Offset(
                            (1 - value) * 34 * (_slideFromRight ? 1 : -1),
                            0,
                          ),
                          child: child,
                        ),
                      ),
                      child: _content(),
                    ),
                  ),
                ),
                // Zòn tape: agòch anvan, adwat apre; kenbe pou poz.
                // Yon sèl detektè pou pinch-zoum foto a ka genyen jès la
                // lè 2 dwèt sou ekran an; tape senp la navige toujou.
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.translucent,
                    onTapUp: _zoomed
                        ? null
                        : (details) {
                            final closedAt = _sheetClosedAt;
                            if (closedAt != null &&
                                DateTime.now().difference(closedAt) <
                                    const Duration(milliseconds: 400)) {
                              return;
                            }
                            final width = MediaQuery.of(context).size.width;
                            if (details.globalPosition.dx < width * 0.3) {
                              _previous();
                            } else {
                              _next();
                            }
                          },
                    onLongPressStart: _zoomed ? null : (_) => _pause(),
                    onLongPressEnd: _zoomed
                        ? null
                        : (_) {
                            if (!_replyFocus.hasFocus) _resume();
                          },
                    // Glise desann = fèmen (jan WhatsApp). Pandan
                    // zoum foto a, jès la dezaktive.
                    onVerticalDragStart: _zoomed ? null : (_) => _pause(),
                    onVerticalDragUpdate: _zoomed
                        ? null
                        : (details) {
                            setState(() {
                              _dragDy = (_dragDy + details.delta.dy)
                                  .clamp(0.0, 420.0);
                            });
                          },
                    onVerticalDragEnd: _zoomed
                        ? null
                        : (details) {
                            final velocity = details.primaryVelocity ?? 0;
                            if (_dragDy > 90 || velocity > 700) {
                              _closeViewer();
                              return;
                            }
                            setState(() => _dragDy = 0);
                            if (!_replyFocus.hasFocus) _resume();
                          },
                    onVerticalDragCancel: _zoomed
                        ? null
                        : () {
                            setState(() => _dragDy = 0);
                            if (!_replyFocus.hasFocus) _resume();
                          },
                  ),
                ),
                // Pa kache + offline (videyo/vokal): mesaj pwòp
                // + Réessayer, anlè zòn tape yo pou bouton an
                // resevwa klik la vre. Timer a kontinye anba.
                if (_offlineMediaItemId == item.id &&
                    (item.kind == 'video' || item.kind == 'voice'))
                  Center(
                    child: Container(
                      key: const ValueKey('status-offline-media'),
                      margin: const EdgeInsets.symmetric(horizontal: 36),
                      padding: const EdgeInsets.fromLTRB(22, 20, 22, 16),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.22),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: 24,
                            offset: const Offset(0, 10),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.wifi_off_rounded,
                            size: 38,
                            color: Colors.white,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            t('offlineEmptyTitle'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            key: const ValueKey('status-offline-retry'),
                            onPressed: _retryCurrentMedia,
                            style: FilledButton.styleFrom(
                              backgroundColor: _blue,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: Text(
                              t('retry'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 0),
                        child: Row(
                          children: [
                            for (var i = 0; i < _group.items.length; i++) ...[
                              if (i > 0) const SizedBox(width: 5),
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: i == _itemIndex
                                      ? ValueListenableBuilder<double>(
                                          valueListenable: _progress,
                                          builder: (context, progress, _) =>
                                              LinearProgressIndicator(
                                            value: progress.clamp(0, 1),
                                            minHeight: 3.4,
                                            backgroundColor: headerColor
                                                .withValues(alpha: 0.32),
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                    headerColor),
                                          ),
                                        )
                                      : LinearProgressIndicator(
                                          value: i < _itemIndex ? 1 : 0,
                                          minHeight: 3.4,
                                          backgroundColor: headerColor
                                              .withValues(alpha: 0.32),
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                  headerColor),
                                        ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                        child: Row(
                          children: [
                            PersonAvatar(
                              name: _group.ownerName,
                              radius: 21,
                              photoUrl: _group.ownerPhotoUrl,
                              openOnTap: true,
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    // Pwòp statut pa m: « Vous », pa non mwen.
                                    _group.isMine ? t('you') : _group.ownerName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: headerColor,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      shadows: darkBg
                                          ? const [
                                              Shadow(
                                                  color: Colors.black45,
                                                  blurRadius: 10)
                                            ]
                                          : null,
                                    ),
                                  ),
                                  Text(
                                    statusTimeAgo(item.createdAt),
                                    style: TextStyle(
                                      color:
                                          headerColor.withValues(alpha: 0.75),
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (item.kind == 'photo' || item.kind == 'video')
                              SaveToGalleryButton(
                                mediaUrl: item.mediaUrl,
                                isVideo: item.kind == 'video',
                                color: headerColor,
                                onSaveStart: _pause,
                                onSaveEnd: _resume,
                              ),
                            if (_group.isMine)
                              IconButton(
                                onPressed: _delete,
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  color: headerColor,
                                  size: 25,
                                ),
                              ),
                            IconButton(
                              onPressed: () => safePop(context),
                              icon: Icon(
                                Icons.close_rounded,
                                color: headerColor,
                                size: 27,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          // Chan repons lan / chips yo ANBA zòn foto a, apa nèt:
          // lejand lan rete sou foto a, li pa monte sou chan an.
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: _group.isMine
                  ? Row(
                      children: [
                        _CountChip(
                          icon: Icons.visibility_outlined,
                          label: '$_views ${t('views')}',
                          onTap: _showViewers,
                        ),
                        const SizedBox(width: 10),
                        _CountChip(
                          icon: Icons.favorite_rounded,
                          label: '$_likes ${t('likes')}',
                          onTap: _showLikers,
                        ),
                        const Spacer(),
                        _CountChip(
                          icon: Icons.chat_bubble_outline_rounded,
                          label: t('replies'),
                          onTap: _showReplies,
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _reply,
                            focusNode: _replyFocus,
                            maxLength: 280,
                            minLines: 1,
                            maxLines: 4,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              counterText: '',
                              hintText: t('replyStatus'),
                              hintStyle: const TextStyle(color: Colors.white70),
                              filled: true,
                              fillColor: Colors.black.withValues(alpha: 0.42),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(28),
                                borderSide: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(28),
                                borderSide: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _toggleLike,
                          child: AnimatedScale(
                            scale: _liked ? 1.18 : 1,
                            duration: const Duration(milliseconds: 180),
                            child: Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.42),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                ),
                              ),
                              child: Icon(
                                _liked
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: _liked
                                    ? const Color(0xFFE5484D)
                                    : Colors.white,
                                size: 27,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        GestureDetector(
                          onTap: _sendReply,
                          child: Container(
                            width: 52,
                            height: 52,
                            decoration: const BoxDecoration(
                              color: _blue,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 19, color: Colors.white),
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Maske statut: chwazi moun ki pap wè statut ou. Pa definitif.
class StatusPrivacyPage extends StatefulWidget {
  const StatusPrivacyPage({super.key, required this.dark});

  final bool dark;

  @override
  State<StatusPrivacyPage> createState() => _StatusPrivacyPageState();
}

class _StatusPrivacyPageState extends State<StatusPrivacyPage> {
  // Stream lan kreye yon sèl fwa, pa chak build.
  Set<String> _hidden = {};
  bool _loaded = false;
  late final Stream<List<Map<String, dynamic>>> _contactsStream =
      AuthService.instance.contactsStream();

  @override
  void initState() {
    super.initState();
    StatusService.instance.hiddenUserIds().then((value) {
      if (mounted) {
        setState(() {
          _hidden = value;
          _loaded = true;
        });
      }
    }).catchError((Object e) {
      logError('hiddenUserIds', e);
      if (mounted) {
        setState(() => _loaded = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('noConnection'))),
        );
      }
    });
  }

  Future<void> _toggle(String userId, bool hidden) async {
    setState(() {
      if (hidden) {
        _hidden.add(userId);
      } else {
        _hidden.remove(userId);
      }
    });
    try {
      await StatusService.instance.setHidden(userId, hidden);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        if (hidden) {
          _hidden.remove(userId);
        } else {
          _hidden.add(userId);
        }
      });
      _toast(context, AppSettings.instance.t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = widget.dark ? Colors.white : const Color(0xFF111114);
    final sub = widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return Scaffold(
      backgroundColor: widget.dark ? const Color(0xFF0B0B0D) : Colors.white,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => safePop(context),
                  icon: Icon(Icons.arrow_back_rounded, color: fg),
                ),
                Expanded(
                  child: Text(
                    t('hideStatusFrom'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(22, 6, 22, 16),
              child: Text(
                t('hideStatusSub'),
                style: TextStyle(fontSize: 14, color: sub),
              ),
            ),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: _contactsStream,
                builder: (context, snapshot) {
                  final contacts = (snapshot.data ?? const [])
                      .where((c) => c['profile_id'] != null)
                      .toList();
                  if (contacts.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(30),
                        child: Text(
                          t('noContacts'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: sub),
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.only(bottom: 30),
                    itemCount: contacts.length,
                    itemBuilder: (context, i) {
                      final contact = contacts[i];
                      final userId = contact['profile_id'] as String;
                      final name = (contact['contact_name'] as String?) ?? '';
                      final hidden = _hidden.contains(userId);
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 22,
                          vertical: 9,
                        ),
                        child: Row(
                          children: [
                            PersonAvatar(
                              name: name,
                              radius: 25,
                              photoUrl: contact['photo_url'] as String?,
                              openOnTap: true,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                  if (hidden)
                                    Text(
                                      t('hiddenFrom'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: sub,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            Switch(
                              value: hidden,
                              activeTrackColor: _blue,
                              onChanged: _loaded
                                  ? (value) => _toggle(userId, value)
                                  : null,
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pwen 8 presizyon Kendy: vi prive aktivite an tan reyèl la,
/// depi menu statut la (apre Masquer mon statut). Koche/dekoche:
/// prezans anliy, mesaj « Écrit… », anrejistreman vokal.
/// Dekoche = pèsonn pa wè aktivite a an tan reyèl.
class RealtimePrivacyPage extends StatefulWidget {
  const RealtimePrivacyPage({super.key, required this.dark});
  final bool dark;

  @override
  State<RealtimePrivacyPage> createState() => _RealtimePrivacyPageState();
}

class _RealtimePrivacyPageState extends State<RealtimePrivacyPage> {
  bool _busy = false;

  Map<String, dynamic> get _settings => AuthService.instance.settings;
  bool get _showOnline => _settings['privacy_hide_online'] != true;
  bool get _showTyping => _settings['privacy_show_typing'] != false;
  bool get _showRecording => _settings['privacy_show_recording'] != false;

  Future<void> _save(Map<String, dynamic> values) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.savePrivacy(values);
    } catch (_) {
      if (mounted) {
        _toast(context, AppSettings.instance.t('error'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final card = dark ? const Color(0xFF17171B) : Colors.white;

    Widget check({
      required IconData icon,
      required String title,
      required bool value,
      required ValueChanged<bool> onChanged,
      required String keyName,
    }) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(
          color: card,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Material(
          color: Colors.transparent,
          child: CheckboxListTile(
            key: ValueKey(keyName),
            value: value,
            onChanged: _busy
                ? null
                : (v) {
                    if (v != null) onChanged(v);
                  },
            activeColor: _blue,
            checkboxShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
            ),
            controlAffinity: ListTileControlAffinity.trailing,
            secondary: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: _violet.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: _violet, size: 21),
            ),
            title: Text(
              title,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
                color: fg,
              ),
            ),
            subtitle: Text(
              t('activityHiddenSub'),
              style: TextStyle(fontSize: 13, color: sub, height: 1.3),
            ),
            contentPadding: const EdgeInsets.fromLTRB(16, 8, 10, 8),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(
          t('privacySettings'),
          style: TextStyle(fontWeight: FontWeight.w800, color: fg),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 40),
        children: [
          Text(
            t('realtimePrivacy'),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t('realtimePrivacySub'),
            style: TextStyle(fontSize: 14, color: sub, height: 1.35),
          ),
          const SizedBox(height: 20),
          check(
            icon: Icons.circle_rounded,
            title: t('showOnline'),
            value: _showOnline,
            keyName: 'privacy-show-online',
            onChanged: (v) => _save({'privacy_hide_online': !v}),
          ),
          check(
            icon: Icons.edit_outlined,
            title: t('showTyping'),
            value: _showTyping,
            keyName: 'privacy-show-typing',
            onChanged: (v) => _save({'privacy_show_typing': v}),
          ),
          check(
            icon: Icons.mic_none_rounded,
            title: t('showRecording'),
            value: _showRecording,
            keyName: 'privacy-show-recording',
            onChanged: (v) => _save({'privacy_show_recording': v}),
          ),
        ],
      ),
    );
  }
}
