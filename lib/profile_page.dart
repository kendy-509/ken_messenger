import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'chat_page.dart';

import 'admin_page.dart';
import 'app_background.dart';
import 'admin_service.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'live_location_service.dart';
import 'update_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'qr_profile_page.dart';
import 'cached_image.dart';
import 'r2_media_service.dart';
import 'vibe_widgets.dart';
import 'vag3_widgets.dart';
import 'vag4_widgets.dart';
import 'home_badge_logic.dart';
import 'salon_service.dart';
import 'salons_page.dart';
import 'security_page.dart';
import 'storage_page.dart';
import 'security_service.dart';
import 'welcome_page.dart';
import 'ui_polish.dart';
import 'ken_features.dart';
import 'offline_actions.dart';

/// Paj pwofil la, menm jan ak modèl la: tit Profil, kat foto+non+nimewo,
/// seksyon Compte / Préférences / Support. Tout bouton fonksyonèl,
/// tout done sou sèvè a.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.dark});

  final bool dark;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

/// Pwen 8: seksyon aktif la = dènye tit ki pase anba chan
/// anlè a (threshold). -1 = tit Profil la rete anlè a.
int kenProfileSectionIndex(List<double?> tops, double threshold) {
  var active = -1;
  for (var i = 0; i < tops.length; i++) {
    final top = tops[i];
    if (top != null && top <= threshold) active = i;
  }
  return active;
}

class _ProfilePageState extends State<ProfilePage> {
  final _scroll = ScrollController();
  final _sectionKeys = [for (var i = 0; i < 6; i++) GlobalKey()];
  int _activeSection = -1;
  bool _scrollingDown = true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onProfileScroll() {
    final tops = <double?>[
      for (final key in _sectionKeys)
        (key.currentContext?.findRenderObject() as RenderBox?)
            ?.localToGlobal(Offset.zero)
            .dy,
    ];
    final next = kenProfileSectionIndex(
        tops, MediaQuery.paddingOf(context).top + 72);
    if (next != _activeSection && mounted) {
      setState(() {
        _scrollingDown = next > _activeSection;
        _activeSection = next;
      });
    }
  }

  // Stream lan kreye yon sèl fwa: rebuild yo pa re-lanse SELECT/channel.
  late final Stream<Map<String, dynamic>?> _profileStream =
      AuthService.instance.myProfileStream();

  @override
  void initState() {
    super.initState();
    AdminService.instance.loadAdminIds();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    // Stream pataje a (yon sèl abònman pa kont, C27), kreye yon
    // sèl fwa nan _profileStream (pa nan build).
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kenSystemUiStyle(dark: dark),
      child: Stack(
      fit: StackFit.expand,
      children: [
        // Background jewometrik blan an, dèyè kat paramèt yo.
        AppBackground(
          bgKey: 'profile',
          asset: 'assets/images/profile_background.jpg',
          dark: dark,
        ),
        SafeArea(
          child: StreamBuilder<Map<String, dynamic>?>(
            stream: _profileStream,
            // Premye frame lan: pwofil kach la touswit, san « K »
            // vyolè, san non defò, offline kou online (vag 1).
            initialData: AuthService.instance.cachedMyProfile,
            builder: (context, snapshot) {
              final profile =
                  snapshot.data ?? AuthService.instance.cachedMyProfile;
              final name =
                  (profile?['display_name'] as String?) ?? 'Ken Messenger';
              final phone = (profile?['phone'] as String?) ?? '';
              final photo = profile?['photo_url'] as String?;
              final sectionTitles = [
                t('administration'),
                t('profileVoice'),
                t('securityPrivacy'),
                t('preferences'),
                t('support'),
                t('dangerZone'),
              ];
              final headerTitle = _activeSection < 0
                  ? t('profile')
                  : sectionTitles[_activeSection];
              return NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollUpdateNotification) _onProfileScroll();
                  return false;
                },
                child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverAppBar(
                    pinned: true,
                    elevation: 0,
                    scrolledUnderElevation: 0,
                    backgroundColor: Colors.transparent,
                    foregroundColor: fg,
                    automaticallyImplyLeading: false,
                    toolbarHeight: 58,
                    centerTitle: true,
                    title: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      transitionBuilder: (child, animation) {
                        final dy = _scrollingDown ? 0.55 : -0.55;
                        return FadeTransition(
                          opacity: animation,
                          child: SlideTransition(
                            position: Tween<Offset>(
                              begin: Offset(0, dy),
                              end: Offset.zero,
                            ).animate(CurvedAnimation(
                                parent: animation,
                                curve: Curves.easeOutCubic)),
                            child: child,
                          ),
                        );
                      },
                      child: Text(
                        headerTitle,
                        key: ValueKey(headerTitle),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KenDesign.title(size: 20, color: fg),
                      ),
                    ),
                    flexibleSpace: IgnorePointer(
                      child: ClipRect(
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                          child: Container(
                            color: (dark ? Colors.black : Colors.white)
                                .withValues(alpha: 0.34),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverSafeArea(
                    top: false,
                    sliver: SliverPadding(
                      padding: EdgeInsets.fromLTRB(22, 10, 22,
                          140 + MediaQuery.paddingOf(context).bottom),
                      sliver: SliverToBoxAdapter(
                        child: Material(
                          color: Colors.transparent,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                                // Kat Idantite pataje A/B (menm kat ak
                                // pwofil kontak la): carousel triptych,
                                // Bag Aura, bio anndan kat la, anivèsè.
                                // Pa gen doublon foto ni doublon badj
                                // Admin ankò (Fondateur • Admin sèlman).
                                KenIdentityCard(
                                  dark: dark,
                                        name: name,
                                  subtitle: phone,
                                        photoUrl: photo,
                                  profile: profile,
                                  userId: profile?['id']?.toString(),
                                  extraBelowName:
                                      profile?['id']?.toString() != null &&
                                              profile!['id']
                                                  .toString()
                                                  .isNotEmpty
                                          ? IntroPill(
                                              userId:
                                                  profile['id'].toString())
                                          : null,
                                  headerActions: Row(
                                    mainAxisSize: MainAxisSize.min,
                                                  children: [
                                      Material(
                                        color: const Color(0xFF8B7CF0)
                                            .withValues(
                                                alpha: dark ? 0.20 : 0.10),
                                        shape: const CircleBorder(),
                                        child: IconButton(
                                          onPressed: () =>
                                              showVibeSheet(context),
                                          tooltip: t('vibeTitle'),
                                          icon: const Icon(
                                            Icons.auto_awesome_rounded,
                                            color: Color(0xFF8B7CF0),
                                            size: 22,
                                          ),
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            width: 42,
                                            height: 42,
                                          ),
                                          padding: EdgeInsets.zero,
                                        ),
                                      ),
                                      const SizedBox(width: 7),
                                      Material(
                                        color: const Color(0xFF2F7CF6)
                                            .withValues(
                                                alpha: dark ? 0.20 : 0.10),
                                        shape: const CircleBorder(),
                                        child: IconButton(
                                          onPressed: () => _push(context,
                                              QrProfilePage(dark: dark)),
                                          tooltip: t('qrProfile'),
                                          icon: const Icon(
                                            Icons.qr_code_2_rounded,
                                            color: Color(0xFF2F7CF6),
                                            size: 22,
                                          ),
                                          constraints:
                                              const BoxConstraints.tightFor(
                                            width: 42,
                                            height: 42,
                                          ),
                                          padding: EdgeInsets.zero,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ValueListenableBuilder<Set<String>>(
                                valueListenable:
                                    AdminService.instance.adminIdsNotifier,
                                builder: (context, _, __) => AdminService
                                        .instance.iAmAdmin
                                    ? Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _SectionTitle(t('administration'), fg,
                                              key: _sectionKeys[0]),
                                          _Group(
                                            dark: dark,
                                            children: [
                                              _Row(
                                                dark: dark,
                                                icon: Icons
                                                    .admin_panel_settings_rounded,
                                                label: t('adminPanel'),
                                                onTap: () => _push(
                                                  context,
                                                  AdminPanelPage(dark: dark),
                                                ),
                                              ),
                                              _Row(
                                                dark: dark,
                                                icon: Icons.campaign_rounded,
                                                label: t('announcements'),
                                                onTap: () => _push(
                                                  context,
                                                    AnnouncementsPage(
                                                        dark: dark),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              _SectionTitle(t('profileVoice'), fg, key: _sectionKeys[1]),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.person_outline_rounded,
                                    label: t('manageProfile'),
                                    onTap: () => _push(
                                      context,
                                      ManageProfilePage(
                                          dark: dark, profile: profile),
                                    ),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.mic_rounded,
                                    label: t('introTitle'),
                                    onTap: () => showIntroSheet(context,
                                          currentRef:
                                              profile?['intro_audio_url']
                                            as String?),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.emoji_events_rounded,
                                    label: kenTr4(
                                        'Badges', 'Badj', 'Badges', 'Insignias'),
                                    onTap: () => showKenBadgesSheet(context,
                                        dark: dark, profile: profile),
                                  ),
                                  _SalonsRow(
                                    dark: dark,
                                    onTap: () =>
                                        _push(context, const SalonsPage()),
                                  ),
                                ],
                              ),
                              _SectionTitle(t('securityPrivacy'), fg, key: _sectionKeys[2]),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.lock_rounded,
                                    label: t('vaultTitle'),
                                    onTap: () =>
                                        _push(context, VaultPage(dark: dark)),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.lock_outline_rounded,
                                    label: t('passwordSecurity'),
                                    onTap: () => _push(
                                        context, PasswordPage(dark: dark)),
                                  ),
                                  ValueListenableBuilder<bool>(
                                    valueListenable: SecurityService
                                        .instance.pinEnabledNotifier,
                                    builder: (context, pinOn, _) => _Row(
                                      dark: dark,
                                      icon: Icons.shield_outlined,
                                      label: t('twoStepTitle'),
                                      trailing: pinOn
                                          ? t('twoStepOn')
                                          : t('twoStepOff'),
                                      onTap: () => _push(
                                          context, SecurityPage(dark: dark)),
                                    ),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.privacy_tip_outlined,
                                    label: t('privacy'),
                                    onTap: () => _push(context,
                                        PrivacySettingsPage(dark: dark)),
                                  ),
                                ],
                              ),
                              _SectionTitle(t('preferences'), fg, key: _sectionKeys[3]),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.notifications_none_rounded,
                                    label: t('notifications'),
                                      onTap: () => _push(context,
                                          NotificationsPage(dark: dark)),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.language_rounded,
                                    label: t('language'),
                                    trailing: AppSettings.languageNames[
                                        AppSettings.instance.language.value],
                                    onTap: () => _push(
                                        context, LanguagePage(dark: dark)),
                                  ),
                                  // Non mòd la swiv choice la (yon sèl
                                  // sous): OLED/Konfò/Orè parèt jan yo
                                  // ye a, pa sèlman Clair/Sombre.
                                  ValueListenableBuilder<ThemeChoice>(
                                    valueListenable:
                                        AppSettings.instance.choice,
                                    builder: (context, choice, _) => _Row(
                                      dark: dark,
                                      icon: Icons.brightness_6_outlined,
                                      label: t('theme'),
                                      trailing: switch (choice) {
                                        ThemeChoice.light => t('light'),
                                        ThemeChoice.dark => t('dark'),
                                        ThemeChoice.oled => 'OLED',
                                        ThemeChoice.konfo => kenTr4(
                                            'Confort',
                                            'Konfò',
                                            'Comfort',
                                            'Confort'),
                                        ThemeChoice.ore => kenTr4(
                                            'Horaire',
                                            'Orè',
                                            'Schedule',
                                            'Horario'),
                                      },
                                      onTap: () => _push(
                                          context, ThemePage(dark: dark)),
                                    ),
                                  ),
                                  WeakNetworkSwitchTile(dark: dark),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.storage_rounded,
                                    label: t('storageTitle'),
                                      onTap: () => _push(
                                          context, StoragePage(dark: dark)),
                                  ),
                                ],
                              ),
                              _SectionTitle(t('support'), fg, key: _sectionKeys[4]),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.help_outline_rounded,
                                    label: t('helpCenter'),
                                    onTap: () =>
                                        _push(context, HelpPage(dark: dark, onContact: () => _openSupportChat(context))),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.bug_report_outlined,
                                    label: kenTr4(
                                        'Envoyer un commentaire',
                                        'Voye yon kòmantè',
                                        'Send feedback',
                                        'Enviar un comentario'),
                                    onTap: () => _openSupportChat(context),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.shield_outlined,
                                    label: kenTr4(
                                        'Politique de confidentialité',
                                        'Politik konfidansyalite',
                                        'Privacy policy',
                                        'Política de privacidad'),
                                    onTap: () => _openPrivacySite(context),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.description_outlined,
                                    label: kenTr4(
                                        'Conditions de service',
                                        'Kondisyon sèvis',
                                        'Terms of service',
                                        'Condiciones de servicio'),
                                    onTap: () => _openTermsSite(context),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.info_outline_rounded,
                                    label: t('about'),
                                    onTap: () =>
                                        _push(context, AboutPage(dark: dark)),
                                  ),
                                ],
                              ),
                              // Zòn Danje: Supprimer compte la la
                              // sèlman (pa nan Sekirite ankò).
                              _SectionTitle(t('dangerZone'), fg, key: _sectionKeys[5]),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.logout_rounded,
                                    label: t('logout'),
                                    danger: true,
                                    onTap: () => _confirmLogout(context),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.delete_forever_rounded,
                                    label: t('deleteAccount'),
                                    danger: true,
                                    onTap: () => _push(
                                      context,
                                      DeleteAccountPage(dark: dark),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                ),
              );
            },
          ),
        ),
      ],
      ),
    );
  }

  void _push(BuildContext context, Widget page) {
    safePush(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  /// Politique de confidentialité: chan klikab ki louvri sit la
  /// dirèkteman (menm jan WhatsApp), pa chan mò.
  Future<void> _openPrivacySite(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse('https://kendy-509.github.io/ken-messenger/confidentialite/'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppSettings.instance.t('error'))),
      );
    }
  }

  /// Conditions de service: chan klikab ki louvri sit la
  /// dirèkteman, menm jan ak Politique la, pa chan mò.
  Future<void> _openTermsSite(BuildContext context) async {
    final ok = await launchUrl(
      Uri.parse('https://kendy-509.github.io/ken-messenger/conditions/'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppSettings.instance.t('error'))),
      );
    }
  }

  /// Envoyer un commentaire / Signaler: lonje sou diskisyon
  /// Support ki deja la a (admin lan antre nan panel la).
  Future<void> _openSupportChat(BuildContext context) async {
    final dark = widget.dark;
    await AdminService.instance.loadAdminIds();
    if (!context.mounted) return;
    if (AdminService.instance.iAmAdmin) {
      _push(context, AdminPanelPage(dark: dark));
      return;
    }
    try {
      final results = await Future.wait<dynamic>([
        AdminService.instance.adminProfile(),
        AdminService.instance.supportConversationId(),
      ]);
      if (!context.mounted) return;
      final profile = results[0] as Map<String, dynamic>?;
      final convId = results[1] as String;
      if (profile == null) throw StateError('support');
      _push(
        context,
        ChatPage(
          dark: dark,
          otherId: profile['id'].toString(),
          name: (profile['display_name'] ?? '').toString(),
          phone: (profile['phone'] ?? '').toString(),
          photoUrl: profile['photo_url']?.toString(),
          conversationId: convId,
          support: true,
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
        );
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final t = AppSettings.instance.t;
    final pending = ChatService.instance.pendingCount;
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('logout')),
        content: Text(
          pending > 0
              ? '${t('logoutConfirm')}\n\n${t('pendingLogoutWarning')}'
              : t('logoutConfirm'),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('logout')),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      // Dekoneksyon eksplisit sèlman: kach kont lan efase.
      await LiveLocationService.instance.stopAll();
      await ChatService.instance.clearAccountCache();
      await AuthService.instance.signOut();
    } catch (_) {
      // Dekoneksyon lokal la fèt kanmenm nan signOut; si yon bagay
      // echwe, nou pa kite moun lan bloke sou paj la.
    }
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute<void>(builder: (_) => const WelcomePage()),
      (_) => false,
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.color, {super.key});
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
        child: Text(
          text,
          textAlign: TextAlign.left,
          style: TextStyle(
              fontFamily: 'Roboto',
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: color),
        ),
      );
}

class _Group extends StatelessWidget {
  const _Group({required this.dark, required this.children});
  final bool dark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF17171B) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: Column(children: children),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.dark,
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
    this.danger = false,
  });

  final bool dark;
  final IconData icon;
  final String label;
  final String? trailing;
  final bool danger;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? KenDesign.danger
        : (dark ? Colors.white : const Color(0xFF111114));
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return KenPressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Icon(icon, size: 23, color: fg),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
                if (trailing != null)
                  Text(trailing!, style: TextStyle(fontSize: 14, color: sub)),
                const SizedBox(width: 6),
                Icon(Icons.arrow_forward_rounded, size: 18, color: sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Jere pwofil: chanje foto + non, sou sèvè a.
class ManageProfilePage extends StatefulWidget {
  const ManageProfilePage({super.key, required this.dark, this.profile});
  final bool dark;
  final Map<String, dynamic>? profile;

  @override
  State<ManageProfilePage> createState() => _ManageProfilePageState();
}

class _ManageProfilePageState extends State<ManageProfilePage>
    with _SubPageMixin {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _bio;
  late final Stream<Map<String, dynamic>?> _profileStream;
  bool _loading = false;
  // Edit idantite yo rete isit la sèlman (Gérer le profil):
  // Bio, Bag Aura, foto triptych 2-3, anivèsè jou/mwa san ane.
  String? _auraId;
  int? _bDay;
  int? _bMonth;
  // Chan moun lan touche li menm (dirty): sèlman yo ki ale nan
  // save la. Yon chan ki pa dirty pa janm ekraze valè sèvè a ak
  // yon null/stale ki soti nan yon pwofil pasyèl (pwen 12), epi
  // li kontinye re-seed apati pwofil live la jous li touche.
  bool _nameDirty = false;
  bool _bioDirty = false;
  bool _auraDirty = false;
  bool _birthdayDirty = false;
  String? _ownerId;

  @override
  bool get dark => widget.dark;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: (widget.profile?['display_name'] as String?) ?? '',
    );
    _phone = TextEditingController(
      text: (widget.profile?['phone'] as String?) ?? '',
    );
    _bio = TextEditingController(
      text: (widget.profile?['bio'] as String?) ?? '',
    );
    final rawAura = widget.profile?['aura_id']?.toString();
    _auraId = (rawAura == null || rawAura == 'none') ? null : rawAura;
    _bDay = (widget.profile?['birthday_day'] as num?)?.toInt();
    _bMonth = (widget.profile?['birthday_month'] as num?)?.toInt();
    _ownerId = widget.profile?['id']?.toString();
    _profileStream = AuthService.instance.myProfileStream();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_loading) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      imageQuality: 82,
    );
    if (picked == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.path.split('.').last.toLowerCase();
      await AuthService.instance.uploadAvatar(
        bytes,
        ext == 'png' ? 'png' : 'jpg',
      );
      if (!mounted) return;
      snack(context, AppSettings.instance.t('saved'));
    } catch (_) {
      if (!mounted) return;
      snack(context, AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static const _maxDay = [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];

  int _clampDay(int day, int? month) =>
      (month == null || month < 1 || month > 12)
          ? day.clamp(1, 31)
          : day.clamp(1, _maxDay[month - 1]);

  /// Save idantite a: sèlman chan moun lan touche yo (dirty) ki
  /// pati, kòm yon sèl aksyon `profile` nan file offline la
  /// (executor a verifye liy sèvè a ak .select() anvan li retire
  /// aksyon an nan file a — pwen 3 + 12). Yon chan ki pa touche
  /// (bio/aura/anivèsè) pa janm ekraze ak null/stale. Non vid:
  /// mesaj klè, non an pa sove, men lòt chan dirty yo sove kanmenm.
  Future<void> _saveName() async {
    if (_loading) return;
    final payload = <String, dynamic>{};
    var nameRefused = false;
    if (_nameDirty) {
      final name = _name.text.trim();
      if (name.isEmpty) {
        nameRefused = true;
      } else {
        payload['display_name'] = name;
      }
    }
    if (_bioDirty) {
      final bio = _bio.text.trim();
      payload['bio'] = bio.isEmpty ? null : bio;
    }
    if (_auraDirty) payload['aura_id'] = _auraId;
    if (_birthdayDirty) {
      // Jou a sere nan limit mwa a (31 fevriye pa janm ale sou
      // sèvè a, sinon check SQL la ta refize tout save la).
      payload['birthday_month'] = _bMonth;
      payload['birthday_day'] =
          _bDay == null ? null : _clampDay(_bDay!, _bMonth);
    }
    if (payload.isEmpty) {
      snack(
        context,
        nameRefused
            ? kenTr4(
                'Le nom ne peut pas être vide.',
                'Non an pa ka vid.',
                'The name cannot be empty.',
                'El nombre no puede estar vacío.')
            : kenTr4('Aucun changement à enregistrer.',
                'Pa gen chanjman pou anrejistre.',
                'No changes to save.', 'Sin cambios para guardar.'),
      );
      return;
    }
    final ownerId = AuthService.instance.currentUser?.id ?? _ownerId;
    if (ownerId == null || ownerId.isEmpty) {
      snack(context, AppSettings.instance.t('error'));
      return;
    }
    setState(() => _loading = true);
    try {
      // Yon sèl chemen save pwouve a (anvlòp values + executor
      // + verifikasyon sèvè + optimis A + realtime A/B).
      // Snack onèt: Enregistré sèlman apre verifikasyon an,
      // queued = ap pati lè siyal la tounen, failed = erè klè
      // epi chan yo retounen sou vrè valè sèvè a.
      final outcome = await KenFeatures.instance.updateProfile(payload);
      if (!mounted) return;
      if (outcome == OfflineSaveOutcome.failed) {
        setState(() {
          _nameDirty = false;
          _bioDirty = false;
          _auraDirty = false;
          _birthdayDirty = false;
        });
        snack(context, AppSettings.instance.t('error'));
        return;
      }
      setState(() {
        if (payload.containsKey('display_name')) _nameDirty = false;
        if (payload.containsKey('bio')) _bioDirty = false;
        if (payload.containsKey('aura_id')) _auraDirty = false;
        if (payload.containsKey('birthday_month')) _birthdayDirty = false;
      });
      snack(
        context,
        nameRefused
            ? kenTr4(
                'Enregistré, sauf le nom : il ne peut pas être vide.',
                'Anrejistre, sof non an: li pa ka vid.',
                'Saved, except the name: it cannot be empty.',
                'Guardado, excepto el nombre: no puede estar vacío.')
            : outcome == OfflineSaveOutcome.queued
                ? AppSettings.instance.t('saveQueued')
                : AppSettings.instance.t('saved'),
      );
    } catch (_) {
      if (!mounted) return;
      snack(context, AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _hasUnsaved =>
      _nameDirty || _bioDirty || _auraDirty || _birthdayDirty;

  /// Avètisman soti poko sove: chanjman dirty yo pa pèdi an
  /// silans ak flèch retou a / bouton retou telefòn lan.
  Future<void> _confirmLeave() async {
    if (!_hasUnsaved) {
      safePop(context);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(kenTr4(
            'Modifications non enregistrées',
            'Chanjman poko anrejistre',
            'Unsaved changes',
            'Cambios sin guardar')),
        content: Text(kenTr4(
            'Tu as des modifications non enregistrées. Les enregistrer avant de partir ?',
            'Ou gen chanjman poko anrejistre. Anrejistre yo anvan w pati?',
            'You have unsaved changes. Save them before leaving?',
            'Tienes cambios sin guardar. ¿Guardarlos antes de salir?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('cancel'),
            child: Text(kenTr4('Rester', 'Rete', 'Stay', 'Quedarse')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop('discard'),
            child: Text(kenTr4(
                'Partir sans enregistrer',
                'Pati san anrejistre',
                'Leave without saving',
                'Salir sin guardar')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop('save'),
            child: Text(AppSettings.instance.t('save')),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'discard') {
      safePop(context);
    } else if (choice == 'save') {
      await _saveName();
      if (mounted && !_hasUnsaved) safePop(context);
    }
  }

  List<String> _triptychOf(Map<String, dynamic>? live) =>
      ((live?['triptych_urls'] as List?) ?? const [])
          .map((e) => e.toString())
          .where((u) => u.isNotEmpty)
          .take(3)
          .toList();

  Future<void> _addTriptychPhoto(Map<String, dynamic>? live) async {
    final current = _triptychOf(live);
    if (_loading || current.length >= 3) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1000,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;
    setState(() => _loading = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext =
          picked.path.split('.').last.toLowerCase() == 'png' ? 'png' : 'jpg';
      final uid = live?['id']?.toString() ?? 'me';
      final ref = await R2MediaService.instance.uploadBytes(
        kind: 'avatar',
        key:
            'avatar/$uid/triptych-${DateTime.now().millisecondsSinceEpoch}.$ext',
        bytes: bytes,
        contentType: R2MediaService.contentTypeForExtension(ext),
      );
      await CachedImageCache.storeBytes(ref, bytes, permanent: true);
      await KenFeatures.instance.updateProfile({
        'triptych_urls': [...current, ref]
      });
      if (!mounted) return;
      snack(context, AppSettings.instance.t('saved'));
    } catch (_) {
      if (!mounted) return;
      snack(context, AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _removeTriptychPhoto(
      Map<String, dynamic>? live, String url) async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final next = _triptychOf(live).where((u) => u != url).toList();
      await KenFeatures.instance
          .updateProfile({'triptych_urls': next.isEmpty ? null : next});
      if (!mounted) return;
      snack(context, AppSettings.instance.t('saved'));
    } catch (_) {
      if (!mounted) return;
      snack(context, AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _editLabel(String text, {double top = 24}) => Padding(
        padding: EdgeInsets.only(top: top, bottom: 10),
        child: Text(
          text,
          style: TextStyle(
            fontFamily: 'serif',
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: fg,
          ),
        ),
      );

  /// Bouton Enregistrer sticky a: toujou vizib anba ekran an
  /// (chip Aura a pa sove an silans, bouton an pa lwen anba
  /// lis la ankò), SafeArea scaffold la pwoteje l.
  Widget _saveButton(String Function(String) t) => Opacity(
        opacity: _loading ? 0.65 : 1,
        child: Container(
          height: 54,
          decoration: BoxDecoration(
            gradient: KenDesign.accentGradient,
            borderRadius: BorderRadius.circular(27),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF8B7CF0)
                    .withValues(alpha: dark ? 0.35 : 0.30),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(27),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _loading ? null : _saveName,
              child: Center(
                child: _loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        t('save'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profileStream,
      initialData: AuthService.instance.cachedMyProfile,
      builder: (context, snapshot) {
        // Pwofil an dirèk la: foto a ajou touswit apre chanjman an.
        final live = snapshot.data ??
            widget.profile ??
            AuthService.instance.cachedMyProfile;
        final photo = live?['photo_url'] as String?;
        final livePhone = (live?['phone'] as String?) ?? '';
        if (livePhone.isNotEmpty && _phone.text != livePhone) {
          _phone.text = livePhone;
        }
        // Re-seed apati live la sèlman chan moun lan poko touche:
        // yon pwofil pasyèl/stale pase an paramèt pa janm bloke
        // vrè valè sèvè yo, epi sa moun lan ap tape pa ekraze.
        if (live != null) {
          _ownerId = live['id']?.toString() ?? _ownerId;
          if (!_nameDirty) {
            final liveName = (live['display_name'] as String?) ?? '';
            if (liveName.isNotEmpty && _name.text != liveName) {
              _name.text = liveName;
            }
          }
          if (!_bioDirty) {
            final liveBio = (live['bio'] as String?) ?? '';
            if (_bio.text != liveBio) _bio.text = liveBio;
          }
          if (!_auraDirty) {
            final liveAura = live['aura_id']?.toString();
            _auraId =
                (liveAura == null || liveAura == 'none') ? null : liveAura;
          }
          if (!_birthdayDirty) {
            _bMonth = (live['birthday_month'] as num?)?.toInt();
            final liveDay = (live['birthday_day'] as num?)?.toInt();
            _bDay = liveDay == null ? null : _clampDay(liveDay, _bMonth);
          }
        }
        final triptych = _triptychOf(live);
        return PopScope(
          canPop: !_hasUnsaved,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) _confirmLeave();
          },
          child: scaffold(
          context,
          t('manageProfile'),
          ListView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 40),
              children: [
                _SectionTitle(
                    kenTr4('Identité', 'Idantite', 'Identity', 'Identidad'),
                    fg),
                _Group(
                  dark: dark,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                Center(
                  child: Stack(
                    children: [
                      // 7 pwen #3: preview an dirèk bag Aura a sou
                      // pwòp avatar ou a — koulè w chwazi a parèt
                      // touswit isit la, anvan menm save la.
                      KenAuraRing(
                        colors: kenAuraColors[_auraId],
                        width: 3.2,
                        child: PersonAvatar(
                          name: (live?['display_name'] as String?) ??
                              'Ken Messenger',
                          radius: 52,
                          photoUrl: photo,
                          openOnTap: true,
                        ),
                      ),
                      Positioned(
                        right: 0,
                        bottom: 0,
                        child: Material(
                          color: Colors.black,
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _loading ? null : _pickPhoto,
                            child: const Padding(
                              padding: EdgeInsets.all(9),
                              child: Icon(
                                Icons.camera_alt_rounded,
                                size: 19,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  t('changePhoto'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, color: sub),
                ),
                const SizedBox(height: 4),
                Text(
                  kenTr4(
                      'Photo 1 · Avatar principal',
                      'Foto 1 · Avatar prensipal',
                      'Photo 1 · Main avatar',
                      'Foto 1 · Avatar principal'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: sub),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _name,
                  onChanged: (_) => _nameDirty = true,
                  style: TextStyle(color: fg, fontSize: 17),
                  decoration: decoration(t('name')),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _phone,
                  readOnly: true,
                  style: TextStyle(color: sub, fontSize: 17),
                  decoration: decoration(t('phone')),
                ),
              _editLabel(kenTr4('Bio', 'Byo', 'Bio', 'Biografía')),
              TextField(
                controller: _bio,
                onChanged: (_) => _bioDirty = true,
                minLines: 2,
                maxLines: 3,
                maxLength: 160,
                style: TextStyle(
                    color: fg,
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    height: 1.35),
                decoration: decoration(kenTr4('Dis quelque chose de toi…', 'Di yon bagay sou ou…', 'Say something about yourself…', 'Di algo sobre ti…')),
              ),
                        ],
                      ),
                    ),
                  ],
                ),
                _SectionTitle(
                    kenTr4('Apparence', 'Aparans', 'Appearance', 'Apariencia'),
                    fg),
                _Group(
                  dark: dark,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
              _editLabel('✨ ${kenTr4('Anneau Aura', 'Bag Aura', 'Aura Ring', 'Anillo Aura')}', top: 0),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(kenTr4('Aucune', 'Okenn', 'None', 'Ninguno')),
                    selected: _auraId == null,
                    backgroundColor:
                        dark ? const Color(0xFF232329) : Colors.white,
                    selectedColor: const Color(0xFF111114),
                    side: BorderSide(
                        color: dark
                            ? const Color(0xFF3A3A42)
                            : const Color(0xFFD8D8DE)),
                    labelStyle: TextStyle(
                        color: _auraId == null
                            ? Colors.white
                            : (dark ? Colors.white : const Color(0xFF111114)),
                        fontWeight: FontWeight.w700),
                    showCheckmark: false,
                    onSelected: _loading
                        ? null
                        : (_) => setState(() {
                              _auraId = null;
                              _auraDirty = true;
                            }),
                  ),
                  for (final e in kenAuraColors.entries)
                    ChoiceChip(
                      avatar: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(colors: e.value),
                        ),
                      ),
                      label: Text(kenAuraLabel(e.key)),
                      selected: _auraId == e.key,
                      // Clair: pil pa chwazi yo klè/outline, pa nwa;
                      // sèlman chwazi a plen ak koulè Aura a + chèk blan.
                      backgroundColor:
                          dark ? const Color(0xFF232329) : Colors.white,
                      selectedColor: e.value.last,
                      side: BorderSide(
                          color: _auraId == e.key
                              ? e.value.last
                              : (dark
                                  ? const Color(0xFF3A3A42)
                                  : const Color(0xFFD8D8DE))),
                      labelStyle: TextStyle(
                          color: _auraId == e.key
                              ? Colors.white
                              : (dark
                                  ? Colors.white
                                  : const Color(0xFF111114)),
                          fontWeight: FontWeight.w700),
                      checkmarkColor: Colors.white,
                      onSelected: _loading
                          ? null
                          : (_) => setState(() {
                                _auraId = e.key;
                                _auraDirty = true;
                              }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                kenTr4(
                    'L\u2019anneau colore ton avatar : visible par tout le monde dans Discussions, Statut et sur ton Profil. Aperçu en direct sur ta photo ci-dessus.',
                    'Bag la kolore avatar ou a: tout moun wè l nan Diskisyon, Estati ak sou Pwofil ou a. Preview an dirèk sou foto w anlè a.',
                    'The ring colours your avatar: everyone sees it in Chats, Status and on your Profile. Live preview on your photo above.',
                    'El anillo colorea tu avatar: todos lo ven en Chats, Estado y en tu Perfil. Vista previa en tu foto de arriba.'),
                style: TextStyle(fontSize: 13, height: 1.35, color: sub),
              ),
              _editLabel('${kenTr4('Photos de profil', 'Foto pwofil', 'Profile photos', 'Fotos de perfil')} (${triptych.length}/3)'),
              Text(
                kenTr4(
                    '2 ou 3 photos : carrousel dans ton avatar rond. 1 seule : avatar normal.',
                    '2 oswa 3 foto: carousel nan avatar won ou a. 1 sèl: avatar nòmal.',
                    '2 or 3 photos: carousel in your round avatar. 1 only: normal avatar.',
                    '2 o 3 fotos: carrusel en tu avatar redondo. 1 sola: avatar normal.'),
                style: TextStyle(fontSize: 13.5, height: 1.35, color: sub),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final url in triptych) ...[
                    Expanded(
                      child: Stack(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: CachedNetImage(
                              url: url,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: 96,
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: Material(
                              color: Colors.black.withValues(alpha: 0.55),
                              shape: const CircleBorder(),
                              child: InkWell(
                                customBorder: const CircleBorder(),
                                onTap: _loading
                                    ? null
                                    : () => _removeTriptychPhoto(live, url),
                                child: const Padding(
                                  padding: EdgeInsets.all(5),
                                  child: Icon(Icons.close_rounded,
                                      size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  if (triptych.length < 3)
                    Expanded(
                      child: Material(
                        color: field,
                        borderRadius: BorderRadius.circular(18),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap:
                              _loading ? null : () => _addTriptychPhoto(live),
                          child: SizedBox(
                            height: 96,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.add_photo_alternate_rounded,
                                    color: sub, size: 26),
                                const SizedBox(height: 6),
                                Text(kenTr4('Ajouter', 'Ajoute', 'Add', 'Añadir'),
                                    style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: fg)),
                              ],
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
                ),
                _SectionTitle(
                    '🎂 ${kenTr4('Anniversaire', 'Anivèsè', 'Birthday', 'Cumpleaños')}',
                    fg),
                _Group(
                  dark: dark,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
              Builder(builder: (context) {
                // Mwa yo nan lang APK a (sous pataje kenMonthNames),
                // jou a clamp nan limit mwa a: 31 + fevriye = 29.
                final months = kenMonthNames(
                  AppSettings.instance.language.value,
                  capitalized: true,
                );
                final maxDay = (_bMonth == null ||
                        _bMonth! < 1 ||
                        _bMonth! > 12)
                    ? 31
                    : _maxDay[_bMonth! - 1];
                final dayValue =
                    _bDay == null ? null : _clampDay(_bDay!, _bMonth);
                return Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('bday-$dayValue-$_bMonth'),
                      initialValue: dayValue,
                      isExpanded: true,
                      dropdownColor: field,
                      style: TextStyle(color: fg, fontSize: 16),
                      decoration: decoration(kenTr4('Jour', 'Jou', 'Day', 'Día')),
                      items: [
                        const DropdownMenuItem<int?>(
                            value: null, child: Text('—')),
                        for (var d = 1; d <= maxDay; d++)
                          DropdownMenuItem<int?>(value: d, child: Text('$d')),
                      ],
                      onChanged: _loading
                          ? null
                          : (v) => setState(() {
                                _birthdayDirty = true;
                                _bDay = v;
                                if (v == null) _bMonth = null;
                              }),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey(
                          'bmonth-$_bMonth-${AppSettings.instance.language.value}'),
                      initialValue: _bMonth,
                      isExpanded: true,
                      dropdownColor: field,
                      style: TextStyle(color: fg, fontSize: 16),
                      decoration: decoration(kenTr4('Mois', 'Mwa', 'Month', 'Mes')),
                      items: [
                        const DropdownMenuItem<int?>(
                            value: null, child: Text('—')),
                        for (var m = 1; m <= 12; m++)
                          DropdownMenuItem<int?>(
                            value: m,
                            child: Text(
                                m - 1 < months.length ? months[m - 1] : '$m'),
                          ),
                      ],
                      onChanged: _loading
                          ? null
                          : (v) => setState(() {
                                _birthdayDirty = true;
                                _bMonth = v;
                                if (v == null) {
                                  _bDay = null;
                                } else if (_bDay != null) {
                                  _bDay = _clampDay(_bDay!, v);
                                }
                              }),
                    ),
                  ),
                ],
                );
              }),
              const SizedBox(height: 8),
              Text(
                kenTr4('Jour et mois seulement, sans année.', 'Jou ak mwa sèlman, san ane.', 'Day and month only, no year.', 'Solo día y mes, sin año.'),
                style: TextStyle(fontSize: 13.5, color: sub),
              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          bottomBar: _saveButton(t),
          onBack: _confirmLeave,
          ),
        );
      },
    );
  }
}

/// Modpas ak sekirite: chanje modpas la sou sèvè a.
class PasswordPage extends StatefulWidget {
  const PasswordPage({super.key, required this.dark});
  final bool dark;

  @override
  State<PasswordPage> createState() => _PasswordPageState();
}

class _PasswordPageState extends State<PasswordPage> with _SubPageMixin {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _recoveryAnswer = TextEditingController();
  String _recoveryQuestion = AuthService.recoveryQuestions.first;
  bool _loading = false;
  bool _savingRecovery = false;

  @override
  bool get dark => widget.dark;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    _recoveryAnswer.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_loading) return;
    final t = AppSettings.instance.t;
    if (_password.text != _confirm.text) {
      snack(context, t('passwordMismatch'));
      return;
    }
    if (_password.text.length < 6) {
      snack(context, t('passwordTooShort'));
      return;
    }
    if (_password.text.length > 72 || _password.text != _password.text.trim()) {
      snack(
        context,
        t('passwordInvalidSpace'),
      );
      return;
    }
    setState(() => _loading = true);
    try {
      await AuthService.instance.changePassword(_password.text);
      if (!mounted) return;
      snack(context, t('passwordChanged'));
      safePop(context);
    } catch (_) {
      if (!mounted) return;
      snack(context, t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Kesyon sekirite rekiperasyon an: ansyen kont yo ka mete l
  /// isit la; nouvo kont yo chwazi l nan enskripsyon an.
  Future<void> _saveRecovery() async {
    if (_savingRecovery) return;
    final t = AppSettings.instance.t;
    if (_recoveryAnswer.text.trim().length < 3) {
      snack(
        context,
        t('answerSecurityMin'),
      );
      return;
    }
    setState(() => _savingRecovery = true);
    try {
      await AuthService.instance.setRecoveryQuestion(
        question: _recoveryQuestion,
        answer: _recoveryAnswer.text,
      );
      if (!mounted) return;
      _recoveryAnswer.clear();
      snack(context, t('saved'));
    } catch (_) {
      if (!mounted) return;
      snack(context, t('error'));
    } finally {
      if (mounted) setState(() => _savingRecovery = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return scaffold(
      context,
      t('passwordSecurity'),
      ListView(
        padding: const EdgeInsets.all(22),
        children: [
          TextField(
            controller: _password,
            obscureText: true,
            style: TextStyle(color: fg, fontSize: 17),
            decoration: decoration(t('newPassword')),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _confirm,
            obscureText: true,
            style: TextStyle(color: fg, fontSize: 17),
            decoration: decoration(t('confirmPassword')),
          ),
          const SizedBox(height: 22),
          blackButton(t('save'), _loading ? null : _save, loading: _loading),
          const SizedBox(height: 34),
          Text(
            t('securityQuestion'),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t('securityHintProfile'),
            style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              color: field,
              borderRadius: BorderRadius.circular(18),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _recoveryQuestion,
                isExpanded: true,
                dropdownColor: field,
                iconEnabledColor: sub,
                style: TextStyle(fontSize: 15, color: fg),
                items: [
                  for (final q in AuthService.recoveryQuestions)
                    DropdownMenuItem<String>(
                      value: q,
                      child: Text(t(q), overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _savingRecovery
                    ? null
                    : (q) {
                        if (q == null) return;
                        setState(() => _recoveryQuestion = q);
                      },
              ),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _recoveryAnswer,
            enabled: !_savingRecovery,
            style: TextStyle(color: fg, fontSize: 17),
            decoration: decoration(t('yourAnswer')),
          ),
          const SizedBox(height: 22),
          blackButton(
            t('saveQuestion'),
            _savingRecovery ? null : _saveRecovery,
            loading: _savingRecovery,
          ),
        ],
      ),
    );
  }
}

/// Notifikasyon: mesaj / apèl / jwèt, sou sèvè a.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, required this.dark});
  final bool dark;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage>
    with _SubPageMixin {
  late bool _messages;
  late bool _calls;
  late bool _games;

  @override
  bool get dark => widget.dark;

  @override
  void initState() {
    super.initState();
    final s = AuthService.instance.settings;
    _messages = s['notif_messages'] != false;
    _calls = s['notif_calls'] != false;
    _games = s['notif_games'] != false;
  }

  // Save yo pase youn apre lòt: repons yo pa ka rive nan lòd
  // envès epi ekraze nouvo valè a ak ansyen an.
  Future<void> _saveChain = Future<void>.value();

  Future<void> _save({
    required bool messages,
    required bool calls,
    required bool games,
  }) {
    final values = {
      'notif_messages': _messages,
      'notif_calls': _calls,
      'notif_games': _games,
    };
    _saveChain = _saveChain.then((_) async {
      try {
        await AuthService.instance.saveSettings(values);
      } catch (_) {
        // Sèvè a pa konfime: switch yo retounen jan yo te ye a
        // (sèlman sa yo ki poko chanje ankò depi save la).
        if (!mounted) return;
        setState(() {
          if (_messages == values['notif_messages']) _messages = messages;
          if (_calls == values['notif_calls']) _calls = calls;
          if (_games == values['notif_games']) _games = games;
        });
        snack(context, AppSettings.instance.t('error'));
      }
    });
    return _saveChain;
  }

  Widget _toggle(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
          Switch(
            value: value,
            activeThumbColor: Colors.white,
            activeTrackColor: Colors.black,
            onChanged: (v) {
              final beforeMessages = _messages;
              final beforeCalls = _calls;
              final beforeGames = _games;
              onChanged(v);
              _save(
                messages: beforeMessages,
                calls: beforeCalls,
                games: beforeGames,
              );
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return scaffold(
      context,
      t('notifications'),
      Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            _toggle(
              t('notifMessages'),
              _messages,
              (v) => setState(() => _messages = v),
            ),
            _toggle(t('notifCalls'), _calls, (v) => setState(() => _calls = v)),
            _toggle(t('notifGames'), _games, (v) => setState(() => _games = v)),
          ],
        ),
      ),
    );
  }
}

/// Lang: Français / Kreyòl / English / Español, sou sèvè a.
class LanguagePage extends StatefulWidget {
  const LanguagePage({super.key, required this.dark});

  final bool dark;

  @override
  State<LanguagePage> createState() => _LanguagePageState();
}

class _LanguagePageState extends State<LanguagePage> with _SubPageMixin {
  bool _saving = false;

  @override
  bool get dark => widget.dark;

  @override
  Widget build(BuildContext context) {
    // Tèks la swiv lang aktif la touswit: lè lang lan chanje,
    // tit la, sous-tit la ak kat yo re-afiche nan nouvo lang lan.
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.instance.language,
      builder: (context, current, _) {
        final t = AppSettings.instance.t;
        final entries = AppSettings.languageNames.entries.toList();
        return scaffold(
          context,
          t('language'),
          ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            children: [
              rise(
                0,
                // Pa gen doublon tit ankò: antèt la montre
                // sous-tit la sèlman (nan lang aktif la), tit
                // paj la rete anlè.
                gradientHeader(
                  Icons.language_rounded,
                  t('languageSubtitle'),
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < entries.length; i++) ...[
                rise(i + 1, _languageCard(context, entries[i], current)),
                if (i < entries.length - 1) const SizedBox(height: 12),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _languageCard(
    BuildContext context,
    MapEntry<String, String> entry,
    String current,
  ) {
    final t = AppSettings.instance.t;
    final selected = entry.key == current;
    return Material(
      color: field,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: _saving
            ? null
            : () async {
                setState(() => _saving = true);
                final previous = AppSettings.instance.language.value;
                AppSettings.instance.language.value = entry.key;
                try {
                  await AuthService.instance.saveSettings({
                    'language': entry.key,
                  });
                } catch (_) {
                  AppSettings.instance.language.value = previous;
                  if (!context.mounted) return;
                  setState(() => _saving = false);
                  snack(context, t('error'));
                  return;
                }
                if (!context.mounted) return;
                safePop(context);
              },
        child: AnimatedContainer(
          duration: kenMotionDuration(context, 200),
          curve: Curves.easeOutBack,
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? KenDesign.accent : Colors.transparent,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Row(
            children: [
              _FlagIcon(entry.key),
              const SizedBox(width: 15),
              Expanded(
                child: Text(
                  entry.value,
                  style: TextStyle(
                    fontFamily: KenDesign.sans,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              KenCheckPop(selected: selected),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tèm: yon sèl sous seleksyon an (`AppSettings.choice`), 5 mòd
/// yo (Clair/Sombre/OLED/Konfò Je/Orè) pase menm chemen an:
/// aplike lokalman touswit, sove `theme_mode` sou sèvè a, rollback
/// konplè si sèvè a refize. Pa gen 2 koche an menm tan ankò.
class ThemePage extends StatefulWidget {
  const ThemePage({super.key, required this.dark});

  final bool dark;

  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage> with _SubPageMixin {
  bool _saving = false;

  // Koulè paj la swiv eta reyèl la, pa valè yo te pase a: chwazi
  // Sombre/OLED/Orè chanje paj sa a menm moman an.
  @override
  bool get dark => AppSettings.instance.dark.value;

  static String _modeName(ThemeChoice choice) => switch (choice) {
        ThemeChoice.light => 'light',
        ThemeChoice.dark => 'dark',
        ThemeChoice.oled => 'oled',
        ThemeChoice.konfo => 'konfo',
        ThemeChoice.ore => 'ore',
      };

  /// Aplike + sove yon chwa. [extra] = kle anplis pou sèvè a
  /// (`konfo_size`, `ore_day`/`ore_night`). Si save la echwe,
  /// choice/konfoSize/oreDay/oreNight retounen jan yo te ye a.
  Future<bool> _select(
    ThemeChoice choice, {
    Map<String, dynamic> extra = const {},
  }) async {
    if (_saving) return false;
    final settings = AppSettings.instance;
    final prevChoice = settings.choice.value;
    final prevKonfo = settings.konfoSize.value;
    final prevKonfoDark = settings.konfoDark.value;
    final prevDay = settings.oreDay.value;
    final prevNight = settings.oreNight.value;
    setState(() => _saving = true);
    settings.applyChoice(choice);
    try {
      await AuthService.instance.saveSettings({
        'theme_mode': _modeName(choice),
        // Foto konpatibilite pou ansyen vèsyon yo, sof Orè: `dark`
        // Orè a chanje ak lè a, li pa dwe jele sou sèvè a.
        if (choice != ThemeChoice.ore) 'dark': settings.dark.value,
        ...extra,
      });
    } catch (_) {
      settings.konfoSize.value = prevKonfo;
      settings.konfoDark.value = prevKonfoDark;
      settings.oreDay.value = prevDay;
      settings.oreNight.value = prevNight;
      settings.applyChoice(prevChoice);
      if (mounted) {
        setState(() => _saving = false);
        snack(context, AppSettings.instance.t('error'));
      }
      return false;
    }
    if (mounted) setState(() => _saving = false);
    return true;
  }

  Future<void> _pickKonfo(String label) async {
    if (_saving) return;
    final settings = AppSettings.instance;
    final prevChoice = settings.choice.value;
    final prevSize = settings.konfoSize.value;
    final prevKonfoDark = settings.konfoDark.value;
    // Baz Clair/Sombre a: sa w te ye anvan w antre nan Konfò a.
    final baseDark = prevChoice == ThemeChoice.konfo
        ? prevKonfoDark
        : settings.dark.value;
    var size = prevSize.clamp(13.0, 20.0);
    // Live: slider a aplike gwosè a nan tout app la pandan w ap
    // glise l (pa sèlman yon liy apèsi). Anile = rollback.
    settings.konfoSize.value = size;
    settings.applyChoice(ThemeChoice.konfo, konfoDark: baseDark);
    final ok = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: dark ? const Color(0xFF17171B) : Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                    kenTr4('👁️ Confort des yeux', '👁️ Konfò Je',
                        '👁️ Eye comfort', '👁️ Confort visual'),
                    style: TextStyle(
                        fontFamily: 'serif',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: fg)),
                const SizedBox(height: 14),
                Text(
                    kenTr4('Aperçu — Ken Messenger', 'Apèsi — Ken Messenger',
                        'Preview — Ken Messenger',
                        'Vista previa — Ken Messenger'),
                    style: TextStyle(color: fg, fontSize: size, height: 1.4)),
                Slider(
                  value: size,
                  min: 13,
                  max: 20,
                  divisions: 7,
                  onChanged: (v) {
                    setLocal(() => size = v);
                    settings.konfoSize.value = v;
                    settings.applyChoice(ThemeChoice.konfo,
                        konfoDark: baseDark);
                  },
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(
                      kenTr4('Enregistrer', 'Anrejistre', 'Save', 'Guardar')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      settings.konfoSize.value = prevSize;
      settings.konfoDark.value = prevKonfoDark;
      settings.applyChoice(prevChoice);
      setState(() {});
      return;
    }
    // _select li prev la apati eta aktyèl la (deja konfo): si save
    // la echwe, nou remete ansyen chwa/gwosè a nou menm.
    final saved = await _select(ThemeChoice.konfo, extra: {
      'konfo_size': settings.konfoSize.value,
      'konfo_dark': baseDark,
    });
    if (!saved && mounted) {
      settings.konfoSize.value = prevSize;
      settings.konfoDark.value = prevKonfoDark;
      settings.applyChoice(prevChoice);
      setState(() {});
    } else if (mounted) {
      snack(context, '✓ $label');
    }
  }

  Future<void> _pickOre(String label) async {
    if (_saving) return;
    final settings = AppSettings.instance;
    final day = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: settings.oreDay.value.clamp(0, 23), minute: 0),
      helpText: kenTr4('Clair à partir de', 'Klè apati', 'Light from',
          'Claro desde'),
    );
    if (day == null || !mounted) return;
    final night = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay(hour: settings.oreNight.value.clamp(0, 23), minute: 0),
      helpText: kenTr4('Sombre à partir de', 'Sonm apati', 'Dark from',
          'Oscuro desde'),
    );
    if (night == null || !mounted) return;
    final prevDay = settings.oreDay.value;
    final prevNight = settings.oreNight.value;
    settings.oreDay.value = day.hour;
    settings.oreNight.value = night.hour;
    final saved = await _select(ThemeChoice.ore, extra: {
      'ore_day': day.hour,
      'ore_night': night.hour,
    });
    if (!saved && mounted) {
      // _select deja remete prev li a (nouvo lè yo): remete vre
      // ansyen lè yo epi re-derive si nou te deja an Orè.
      settings.oreDay.value = prevDay;
      settings.oreNight.value = prevNight;
      settings.applyChoice(settings.choice.value);
      setState(() {});
    } else if (mounted) {
      snack(context, '✓ $label');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    Widget option({
      required ThemeChoice choice,
      required String label,
      required IconData icon,
      required bool selected,
      String? subtitle,
      required Future<void> Function() onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: field,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _saving ? null : onTap,
            child: Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Row(
                children: [
                  Icon(icon, color: fg, size: 23),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                        ),
                        if (subtitle != null)
                          Text(subtitle,
                              style: TextStyle(fontSize: 13, color: sub)),
                      ],
                    ),
                  ),
                  if (_saving && selected)
                    const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2.2),
                    )
                  else if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF2563EB),
                      size: 24,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    String hourLabel(int h) =>
        '${h.clamp(0, 23).toString().padLeft(2, '0')}:00';

    return ValueListenableBuilder<ThemeChoice>(
      valueListenable: AppSettings.instance.choice,
      builder: (context, choice, _) => scaffold(
        context,
        t('theme'),
        Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              option(
                choice: ThemeChoice.light,
                label: t('light'),
                icon: Icons.light_mode_rounded,
                selected: choice == ThemeChoice.light,
                onTap: () async {
                  if (await _select(ThemeChoice.light) && context.mounted) {
                    safePop(context);
                  }
                },
              ),
              option(
                choice: ThemeChoice.dark,
                label: t('dark'),
                icon: Icons.dark_mode_rounded,
                selected: choice == ThemeChoice.dark,
                onTap: () async {
                  if (await _select(ThemeChoice.dark) && context.mounted) {
                    safePop(context);
                  }
                },
              ),
              option(
                choice: ThemeChoice.oled,
                label: kenTr4('⬛ Vrai Noir OLED', '⬛ Nwa OLED Vre',
                    '⬛ True Black OLED', '⬛ Negro OLED real'),
                icon: Icons.contrast_rounded,
                selected: choice == ThemeChoice.oled,
                onTap: () async {
                  final label = kenTr4('⬛ Vrai Noir OLED', '⬛ Nwa OLED Vre',
                      '⬛ True Black OLED', '⬛ Negro OLED real');
                  if (await _select(ThemeChoice.oled) && context.mounted) {
                    snack(context, '✓ $label');
                  }
                },
              ),
              option(
                choice: ThemeChoice.konfo,
                label: kenTr4('👁️ Confort des yeux', '👁️ Konfò Je',
                    '👁️ Eye comfort', '👁️ Confort visual'),
                icon: Icons.visibility_outlined,
                selected: choice == ThemeChoice.konfo,
                subtitle: choice == ThemeChoice.konfo
                    ? '${AppSettings.instance.konfoSize.value.round()}'
                    : null,
                onTap: () => _pickKonfo(kenTr4('👁️ Confort des yeux',
                    '👁️ Konfò Je', '👁️ Eye comfort', '👁️ Confort visual')),
              ),
              option(
                choice: ThemeChoice.ore,
                label: kenTr4('🌅 Horaire automatique', '🌅 Orè Otomatik',
                    '🌅 Automatic schedule', '🌅 Horario automático'),
                icon: Icons.schedule_rounded,
                selected: choice == ThemeChoice.ore,
                subtitle: choice == ThemeChoice.ore
                    ? '${hourLabel(AppSettings.instance.oreDay.value)} – '
                        '${hourLabel(AppSettings.instance.oreNight.value)}'
                    : null,
                onTap: () => _pickOre(kenTr4('🌅 Horaire automatique',
                    '🌅 Orè Otomatik', '🌅 Automatic schedule',
                    '🌅 Horario automático')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// À propos: logo, vèsyon, kreyatè a ak konpayi a, byen klase.
class AboutPage extends StatelessWidget with _SubPageMixin {
  const AboutPage({super.key, required this.dark});

  @override
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return scaffold(
      context,
      t('about'),
      ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          rise(
            0,
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2F7CF6), Color(0xFF7B61FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(28),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.22),
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(28),
                      child: Image.asset(
                        'assets/images/logo.jpg',
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Ken Messenger',
                    style: TextStyle(
                      fontSize: 25,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${t('version')} $kCurrentVersion',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          rise(
            1,
            _creditCard(
              icon: Icons.person_rounded,
              label: t('createdBy'),
              name: 'Metellus Kendy',
              detail: t('tradingTrainer'),
            ),
          ),
          const SizedBox(height: 12),
          rise(
            2,
            _creditCard(
              icon: Icons.business_rounded,
              label: t('developedBy'),
              name: 'DG Trading et Multiservices',
            ),
          ),
        ],
      ),
    );
  }

  Widget _creditCard({
    required IconData icon,
    required String label,
    required String name,
    String? detail,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: field,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFF2F7CF6).withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(
              icon,
              color: const Color(0xFF2F7CF6),
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.4,
                    color: sub,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                if (detail != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    detail,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF2F7CF6),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Centre d'aide / Pages d'aide: chak fonksyonalite eksplike
/// klè nan lang app la, kat aksesib, menm stil ak rès Profil la.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key, required this.dark, this.onContact});

  final bool dark;

  /// Nous contacter: lonje sou Support ki deja la a.
  final VoidCallback? onContact;

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> with _SubPageMixin {
  @override
  bool get dark => widget.dark;

  String _query = '';
  int _cat = -1;
  final Set<int> _open = {};

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final topics = <(IconData, String, String)>[
    (Icons.rocket_launch_rounded,
     kenTr4('Démarrer', 'Kòmanse', 'Getting started', 'Empezar'),
     kenTr4('Appuyez sur « + Démarrer » en bas pour commencer une discussion, ou touchez un contact sur l\'accueil. Votre compte est lié à votre numéro de téléphone.',
        'Peze « + Démarrer » anba a pou kòmanse yon diskisyon, oswa touche yon kontak nan akèy la. Kont ou mare ak nimewo telefòn ou.',
        'Tap “+ Démarrer” at the bottom to start a chat, or tap a contact on Home. Your account is linked to your phone number.',
        'Toca «+ Démarrer» abajo para iniciar un chat, o toca un contacto en Inicio. Tu cuenta está ligada a tu número de teléfono.')),
    (Icons.call_rounded,
     kenTr4('Appels vocaux et vidéo', 'Apèl vokal ak videyo', 'Voice and video calls', 'Llamadas de voz y video'),
     kenTr4('Dans une discussion, touchez le téléphone pour un appel vocal, la caméra pour la vidéo. Le micro des jeux se coupe tout seul si un vrai appel arrive.',
        'Nan yon diskisyon, touche telefòn lan pou apèl vokal, kamera a pou videyo. Mikwo jwèt yo koupe pou kont li si yon vrè apèl antre.',
        'In a chat, tap the phone for a voice call, the camera for video. The games microphone mutes itself if a real call comes in.',
        'En un chat, toca el teléfono para llamada de voz, la cámara para video. El micrófono de los juegos se silencia si entra una llamada real.')),
    (Icons.notifications_rounded,
     kenTr4('Notifications', 'Notifikasyon', 'Notifications', 'Notificaciones'),
     kenTr4('Les messages et appels vous préviennent même application fermée. Vous pouvez régler les sons et alertes dans Profil > Préférences.',
        'Mesaj ak apèl yo avèti w menm app fèmen. Ou ka regle son ak alèt yo nan Profil > Preferans.',
        'Messages and calls alert you even when the app is closed. Adjust sounds and alerts in Profile > Preferences.',
        'Los mensajes y llamadas te avisan incluso con la app cerrada. Ajusta sonidos y alertas en Perfil > Preferencias.')),
    (Icons.photo_library_rounded,
     kenTr4('Photos, vidéos et vocaux', 'Foto, videyo ak vokal', 'Photos, videos and voice notes', 'Fotos, videos y notas de voz'),
     kenTr4('Envoyez photos, vidéos de 15 secondes et messages vocaux dans une discussion. Sans réseau, ils attendent et partent dès que la connexion revient.',
        'Voye foto, videyo 15 segond ak mesaj vokal nan yon diskisyon. San net, yo tann epi yo pati kou koneksyon an tounen.',
        'Send photos, 15-second videos and voice messages in a chat. Offline, they wait and send as soon as the connection returns.',
        'Envía fotos, videos de 15 segundos y mensajes de voz en un chat. Sin red, esperan y se envían al volver la conexión.')),
    (Icons.auto_awesome_rounded,
     kenTr4('Statuts', 'Statut', 'Status', 'Estados'),
     kenTr4('Publiez une photo ou une vidéo de 14 secondes maximum, visible 24 heures par vos contacts enregistrés. Touchez un statut pour le regarder, il défile tout seul.',
        'Pibliye yon foto oswa videyo 14 segond maksimòm, kontak anrejistre w yo wè l pandan 24 èdtan. Touche yon statut pou gade l, li defile pou kont li.',
        'Post a photo or a video of up to 14 seconds, visible for 24 hours to your saved contacts. Tap a status to watch it, it plays through on its own.',
        'Publica una foto o un video de hasta 14 segundos, visible 24 horas para tus contactos guardados. Toca un estado para verlo, avanza solo.')),
    (Icons.groups_rounded,
     kenTr4('Salons', 'Salon', 'Rooms', 'Salas'),
     kenTr4('Salon vocal : jusqu\'à 10 personnes en direct. Salon texte : jusqu\'à 20 personnes qui écrivent ensemble. Touchez un salon pour entrer.',
        'Salon vokal: jous 10 moun an dirèk. Salon tèks: jous 20 moun k ap ekri ansanm. Touche yon salon pou antre.',
        'Voice room: up to 10 people live. Text room: up to 20 people writing together. Tap a room to join.',
        'Sala de voz: hasta 10 personas en vivo. Sala de texto: hasta 20 personas escribiendo juntas. Toca una sala para entrar.')),
    (Icons.lock_clock_rounded,
     kenTr4('Capsule', 'Kapsil', 'Capsule', 'Cápsula'),
     kenTr4('La capsule garde un message privé qui s\'ouvre plus tard, au moment choisi. Seules les personnes de la discussion peuvent l\'ouvrir.',
        'Kapsil la sere yon mesaj prive ki louvri pita, nan moman w chwazi a. Sèlman moun diskisyon an ka louvri l.',
        'A capsule keeps a private message that opens later, at the chosen time. Only the people in the chat can open it.',
        'La cápsula guarda un mensaje privado que se abre más tarde, en el momento elegido. Solo las personas del chat pueden abrirla.')),
    (Icons.push_pin_rounded,
     kenTr4('Pin sur Photo', 'Pin sou Foto', 'Pin on Photo', 'Pin en foto'),
     kenTr4('Touchez une photo pour poser un pin bleu à l\'endroit exact, avec un petit message. L\'autre personne voit « 📍 Touche pour lire » sur la photo et touche pour lire.',
        'Touche yon foto pou poze yon pin ble sou kote egzak la, ak yon ti mesaj. Lòt moun lan wè « 📍 Touche pour lire » sou foto a epi l touche pou li.',
        'Tap a photo to place a blue pin on the exact spot, with a short message. The other person sees the pin badge on the photo and taps to read it.',
        'Toca una foto para poner un pin azul en el lugar exacto, con un mensaje corto. La otra persona ve el pin en la foto y toca para leerlo.')),
    (Icons.card_giftcard_rounded,
     kenTr4('Gratter et Lettre qui Respire', 'Gratter ak Lèt ki Respire', 'Scratch and Breathing Letter', 'Rasca y Carta que Respira'),
     kenTr4('Gratter pour voir : la personne gratte pour découvrir votre message secret. Lettre qui Respire : une lettre douce qui s\'ouvre lentement. Sans réseau, ils partent dès que la connexion revient.',
        'Gratter pou wè: moun lan grate pou dekouvri mesaj sekrè w la. Lèt ki Respire: yon lèt dous ki louvri dousman. San net, yo pati kou koneksyon an tounen.',
        'Scratch to see: the person scratches to reveal your secret message. Breathing Letter: a gentle letter that opens slowly. Offline, they send as soon as the connection returns.',
        'Rasca para ver: la persona rasca para descubrir tu mensaje secreto. Carta que Respira: una carta suave que se abre despacio. Sin red, se envían al volver la conexión.')),
    (Icons.sports_esports_rounded,
     kenTr4('Jeux en discussion', 'Jwèt nan diskisyon', 'Games in chat', 'Juegos en el chat'),
     kenTr4('Ouvrez le bouton jeux dans une discussion : Tic-Tac-Toe, Ludo, Katapilt Kay, Ken Quiz Duel et plus, en amis ou en couple, avec micro en direct.',
        'Louvri bouton jwèt la nan yon diskisyon: Tic-Tac-Toe, Ludo, Katapilt Kay, Ken Quiz Duel ak plis, an zanmi oswa an koup, ak mikwo an dirèk.',
        'Open the games button in a chat: Tic-Tac-Toe, Ludo, Katapilt Kay, Ken Quiz Duel and more, with friends or as a couple, with live microphone.',
        'Abre el botón de juegos en un chat: Tic-Tac-Toe, Ludo, Katapilt Kay, Ken Quiz Duel y más, con amigos o en pareja, con micrófono en vivo.')),
    (Icons.delete_sweep_rounded,
     kenTr4('Effacer toute la discussion', 'Efase tout diskisyon an', 'Clear whole chat', 'Borrar todo el chat'),
     kenTr4('Elle efface la discussion pour vous seulement, tout de suite. L\'autre personne garde la sienne, et les anciens messages ne reviennent jamais, même après un nouveau message.',
        'Li efase diskisyon an pou ou sèlman, touswit. Lòt moun lan kenbe pa l la, epi ansyen mesaj yo pa janm reparèt, menm apre yon nouvo mesaj.',
        'It clears the chat for you only, instantly. The other person keeps theirs, and old messages never come back, even after a new message.',
        'Borra el chat solo para ti, al instante. La otra persona conserva el suyo, y los mensajes antiguos nunca vuelven, ni tras un mensaje nuevo.')),
    (Icons.storage_rounded,
     kenTr4('Espace et données (cache)', 'Espas ak done (kach)', 'Storage and data (cache)', 'Espacio y datos (caché)'),
     kenTr4('Profil > Espace et données montre la copie locale des médias. « Tout effacer » libère l\'espace, vos photos de profil et fonds d\'écran restent, les médias se re-téléchargent quand vous les regardez.',
        'Profil > Espas ak done montre kopi lokal medya yo. « Tout effacer » libere espas la, foto profil ak fon ekran w yo rete, medya yo re-telechaje lè w gade yo.',
        'Profile > Storage and data shows the local copy of media. Clear all frees space, your profile photos and wallpapers stay, media re-download when you view them.',
        'Perfil > Espacio y datos muestra la copia local de los medios. Borrar todo libera espacio, tus fotos de perfil y fondos quedan, los medios se vuelven a descargar al verlos.')),
    (Icons.pin_rounded,
     kenTr4('Code PIN et sécurité', 'Kòd PIN ak sekirite', 'PIN code and security', 'Código PIN y seguridad'),
     kenTr4('Profil > Mot de passe et sécurité : code PIN à 6 chiffres, une seule session à la fois, verrouillage des discussions sensibles. Ne partagez jamais votre mot de passe ni votre PIN.',
        'Profil > Modpas ak sekirite: kòd PIN 6 chif, yon sèl sesyon alafwa, verouyaj diskisyon sansib yo. Pa janm pataje modpas ni PIN ou.',
        'Profile > Password and security: 6-digit PIN, one session at a time, lock for sensitive chats. Never share your password or PIN.',
        'Perfil > Contraseña y seguridad: PIN de 6 dígitos, una sola sesión a la vez, bloqueo de chats sensibles. Nunca compartas tu contraseña ni tu PIN.')),
    (Icons.flare_rounded,
     kenTr4('Aura et Mood Glow', 'Aura ak Mood Glow', 'Aura and Mood Glow', 'Aura y Mood Glow'),
     kenTr4('Profil > Gérer le profil > Aura : choisissez la couleur de l\'anneau autour de votre photo, visible en discussion, statut et profil. Mood Glow montre votre humeur en douceur.',
        'Profil > Jere profil > Aura: chwazi koulè bag la otou foto w la, vizib nan diskisyon, statut ak profil. Mood Glow montre imè w an dousè.',
        'Profile > Manage profile > Aura: pick the ring colour around your photo, visible in chat, status and profile. Mood Glow shows your mood gently.',
        'Perfil > Gestionar perfil > Aura: elige el color del anillo alrededor de tu foto, visible en chat, estado y perfil. Mood Glow muestra tu ánimo con suavidad.')),
    (Icons.mic_rounded,
     kenTr4('Intro vocale et photos', 'Intro vokal ak foto', 'Voice intro and photos', 'Intro de voz y fotos'),
     kenTr4('Enregistrez une intro vocale de 5 secondes et jusqu\'à 3 photos de profil. Sur l\'accueil, toucher votre photo fait défiler les photos (1/2, 1/3) et la pilule Intro joue votre voix.',
        'Anrejistre yon intro vokal 5 segond ak jous 3 foto profil. Nan akèy la, touche foto w la fè foto yo defile (1/2, 1/3) epi pil Intro a jwe vwa w la.',
        'Record a 5-second voice intro and up to 3 profile photos. On Home, tapping your photo slides the photos (1/2, 1/3) and the Intro pill plays your voice.',
        'Graba una intro de voz de 5 segundos y hasta 3 fotos de perfil. En Inicio, tocar tu foto desliza las fotos (1/2, 1/3) y la píldora Intro reproduce tu voz.')),
    (Icons.flag_rounded,
     kenTr4('Signaler et bloquer', 'Siyale ak bloke', 'Report and block', 'Reportar y bloquear'),
     kenTr4('Dans une discussion, signalez un message ou bloquez une personne en un toucher. L\'administrateur traite les signalements sans lire vos discussions privées.',
        'Nan yon diskisyon, siyale yon mesaj oswa bloke yon moun ak yon touche. Administratè a trete siyalman yo san li diskisyon prive w yo.',
        'In a chat, report a message or block a person in one tap. The administrator handles reports without reading your private chats.',
        'En un chat, reporta un mensaje o bloquea a una persona con un toque. El administrador trata los reportes sin leer tus chats privados.')),
    ];
    // Kategori katalog la + atik popilè yo (endèks sijè yo).
    final cats = [
      kenTr4('Démarrer', 'Kòmanse', 'Getting started', 'Empezar'),
      kenTr4('Discussions', 'Diskisyon', 'Chats', 'Chats'),
      kenTr4('Appels', 'Apèl', 'Calls', 'Llamadas'),
      kenTr4('Statuts & Moments', 'Statut & Moments', 'Status & Moments',
          'Estados y Moments'),
      kenTr4('Jeux', 'Jwèt', 'Games', 'Juegos'),
      kenTr4('Sécurité & compte', 'Sekirite & kont', 'Security & account',
          'Seguridad y cuenta'),
    ];
    const topicCat = [0, 2, 1, 1, 3, 1, 3, 3, 3, 4, 1, 5, 5, 3, 0, 5];
    const popular = [0, 10, 7, 12];
    final q = _query.trim().toLowerCase();
    final shown = [
      for (var i = 0; i < topics.length; i++)
        if ((_cat < 0 || topicCat[i] == _cat) &&
            (q.isEmpty ||
                topics[i].$2.toLowerCase().contains(q) ||
                topics[i].$3.toLowerCase().contains(q)))
          i
    ];
    return scaffold(
      context,
      t('helpCenter'),
      ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          rise(
            0,
            gradientHeader(
              Icons.help_center_rounded,
              t('helpCenter'),
              kenTr4(
                'Comment pouvons-nous vous aider ? Consulter les pages d\'aide',
                'Kijan nou ka ede w ? Gade paj èd yo',
                'How can we help you? Browse the help pages',
                '¿Cómo podemos ayudarte? Consulta las páginas de ayuda',
              ),
            ),
          ),
          const SizedBox(height: 14),
          // Rechèch èd la: filtre sijè yo touswit.
          TextField(
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: kenTr4('Rechercher dans l\'aide…',
                  'Chèche nan èd la…', 'Search help…', 'Buscar en la ayuda…'),
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: field,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            kenTr4('Articles populaires', 'Atik popilè', 'Popular articles',
                'Artículos populares'),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: fg),
          ),
          const SizedBox(height: 10),
          for (final i in popular)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(topics[i].$1, color: const Color(0xFF2F7CF6)),
              title: Text(topics[i].$2,
                  style: TextStyle(
                      fontWeight: FontWeight.w700, color: fg)),
              trailing: Icon(Icons.arrow_forward_rounded, color: sub, size: 18),
              onTap: () => setState(() {
                _cat = -1;
                _query = '';
                _open.add(i);
              }),
            ),
          const SizedBox(height: 10),
          Text(
            kenTr4("Sujets d'aide", 'Sijè èd', 'Help topics',
                'Temas de ayuda'),
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: fg),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              ChoiceChip(
                label: Text(kenTr4('Tout', 'Tout', 'All', 'Todo')),
                selected: _cat < 0,
                onSelected: (_) => setState(() => _cat = -1),
              ),
              for (var c = 0; c < cats.length; c++) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(cats[c]),
                  selected: _cat == c,
                  onSelected: (_) => setState(() => _cat = c),
                ),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          if (shown.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                kenTr4('Aucun sujet trouvé. Essayez un autre mot.',
                    'Okenn sijè pa jwenn. Eseye yon lòt mo.',
                    'No topic found. Try another word.',
                    'Ningún tema encontrado. Prueba otra palabra.'),
                textAlign: TextAlign.center,
                style: TextStyle(color: sub, fontSize: 15),
              ),
            ),
          for (final i in shown) ...[
            _topicCard(i, topics[i].$1, topics[i].$2, topics[i].$3),
            const SizedBox(height: 12),
          ],
          const SizedBox(height: 6),
          // Nous contacter = Support ki deja la a.
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: widget.onContact,
              icon: const Icon(Icons.support_agent_rounded),
              label: Text(kenTr4('Nous contacter', 'Kontakte nou',
                  'Contact us', 'Contáctanos')),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 52),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topicCard(int index, IconData icon, String title, String body) {
    final open = _open.contains(index);
    return Semantics(
      button: true,
      label: '$title. $body',
      child: Material(
        color: field,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => setState(
              () => open ? _open.remove(index) : _open.add(index)),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFF2F7CF6).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(icon, color: const Color(0xFF2F7CF6), size: 24),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                              color: fg)),
                      if (open) ...[
                        const SizedBox(height: 4),
                        Text(body,
                            style: TextStyle(
                                fontSize: 14.5, height: 1.5, color: fg)),
                      ],
                    ],
                  ),
                ),
                Icon(
                    open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Konfidansyalite: tit klè, seksyon nimewote nan kat klase, Motion.
class PrivacyPage extends StatelessWidget with _SubPageMixin {
  const PrivacyPage({super.key, required this.dark});

  @override
  final bool dark;

  static const _blue = Color(0xFF2F7CF6);

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    // Tèks la separe: tit, dat, epi seksyon nimewote yo.
    final blocks = t('privacyText')
        .split('\n\n')
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();
    final title = blocks.isNotEmpty ? blocks.first : t('privacy');
    final updated = blocks.length > 1 ? blocks[1] : '';
    final sections = blocks.length > 2 ? blocks.sublist(2) : <String>[];
    return scaffold(
      context,
      t('privacy'),
      ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          _rise(
            0,
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2F7CF6), Color(0xFF7B61FF)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        if (updated.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            updated,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < sections.length; i++) ...[
            _rise(i + 1, _sectionCard(sections[i], i)),
            if (i < sections.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  /// Monte dousman (Motion): kat yo antre youn apre lòt.
  Widget _rise(int index, Widget child) {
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

  /// Yon seksyon: nimewo nan sèk ble, tit an gra, tèks nòmal anba.
  Widget _sectionCard(String block, int index) {
    final lines = block.split('\n');
    final head = lines.first.trim();
    final match = RegExp(r'^(\d+)\.\s*(.*)$').firstMatch(head);
    final number = match?.group(1) ?? '${index + 1}';
    final heading = match?.group(2) ?? head;
    final bodyLines = lines.skip(1).map((l) => l.trim()).toList();
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: field,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: _blue,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  number,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  heading,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          for (final line in bodyLines)
            if (line.startsWith('•'))
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(top: 8, right: 10),
                      decoration: const BoxDecoration(
                        color: _blue,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        line.substring(1).trim(),
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: fg,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(bottom: 7),
                child: Text(
                  line,
                  style: TextStyle(fontSize: 15, height: 1.55, color: fg),
                ),
              ),
        ],
      ),
    );
  }
}

/// Zouti komen pou sou-paj yo (fon, koulè, bouton).
mixin _SubPageMixin {
  bool get dark;

  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get field => dark ? const Color(0xFF1C1C20) : const Color(0xFFF5F5F7);

  Widget scaffold(BuildContext context, String title, Widget body,
      {Widget? bottomBar, VoidCallback? onBack}) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Ba estati: ikon NWA nan Clair, blan nan Sombre/OLED.
      value: kenSystemUiStyle(dark: dark),
      child: Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
          systemOverlayStyle: kenSystemUiStyle(dark: dark),
        foregroundColor: fg,
        // Flèch retou pwoteje: doub peze pa fèmen rasin lan.
        leading: IconButton(
          onPressed: onBack ?? () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: fg),
        ),
        title: Text(title, style: KenDesign.title(size: 20, color: fg)),
      ),
      // SafeArea anba: ba navigasyon telefòn lan / tab bar la pa janm
      // bare dènye bouton/chan an (egzanp Nous contacter Centre d'aide).
      body: SafeArea(top: false, child: body),
      // Bouton sticky anba a (egzanp Enregistrer Gérer le
      // profil): toujou vizib, SafeArea anba a pwoteje l kont
      // ba navigasyon an / tab bar la, li pa bare anyen.
      bottomNavigationBar: bottomBar == null
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 14),
                child: bottomBar,
              ),
            ),
      ),
    );
  }

  InputDecoration decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: sub),
        filled: true,
        fillColor: field,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
      );

  Widget blackButton(
    String label,
    VoidCallback? onPressed, {
    bool loading = false,
  }) =>
      SizedBox(
        height: 54,
        child: FilledButton(
          onPressed: onPressed,
          style: FilledButton.styleFrom(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
          ),
          child: loading
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.4,
                    color: Colors.white,
                  ),
                )
              : Text(
                  label,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
        ),
      );

  void snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// Monte dousman (Motion): kat yo antre youn apre lòt.
  Widget rise(int index, Widget child) {
    return Builder(
      builder: (context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: kenMotionDuration(context, 420 + index * 90),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - value)),
            child: child,
          ),
        ),
        child: child,
      ),
    );
  }

  /// Gwo kat tit degrade aksan, menm stil ak Konfidansyalite a.
  Widget gradientHeader(IconData icon, String title, [String? subtitle]) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: KenDesign.accentGradient,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: Colors.white, size: 28),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: KenDesign.title(size: 19, color: Colors.white),
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.white.withValues(alpha: 0.85),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vrè drapo lang yo, desine nan kòd (pa gen imaj anplis):
/// Fransè = Lafrans, Kreyòl = Ayiti, English = Etazini,
/// Español = Espay.
class _FlagIcon extends StatelessWidget {
  const _FlagIcon(this.code);

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 46,
      height: 33,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: Colors.black.withValues(alpha: 0.10)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: CustomPaint(painter: _FlagPainter(code)),
      ),
    );
  }
}

class _FlagPainter extends CustomPainter {
  const _FlagPainter(this.code);

  final String code;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    void rect(double x, double y, double rw, double rh, Color color) {
      canvas.drawRect(
        Rect.fromLTWH(x, y, rw, rh),
        Paint()..color = color,
      );
    }

    switch (code) {
      case 'ht':
        // Vrè drapo Ayiti a, desine nan kòd: ble anwo, wouj
        // anba, pano blan nan mitan ak anblèm lan — palmye,
        // kanno yo sou kote, ti drapo yo ak riban anba a.
        rect(0, 0, w, h / 2, const Color(0xFF00209F));
        rect(0, h / 2, w, h / 2, const Color(0xFFD21034));
        final px = w * 0.34, py = h * 0.22, pw = w * 0.32, ph = h * 0.56;
        rect(px, py, pw, ph, Colors.white);
        final cx = w / 2;
        // Ti drapo ble/wouj dèyè palmye a.
        rect(cx - pw * 0.42, py + ph * 0.10, pw * 0.30, ph * 0.16,
            const Color(0xFF00209F));
        rect(cx - pw * 0.42, py + ph * 0.26, pw * 0.30, ph * 0.16,
            const Color(0xFFD21034));
        rect(cx + pw * 0.12, py + ph * 0.10, pw * 0.30, ph * 0.16,
            const Color(0xFF00209F));
        rect(cx + pw * 0.12, py + ph * 0.26, pw * 0.30, ph * 0.16,
            const Color(0xFFD21034));
        // Palmye: kòf mawon + fèy vèt yo.
        final trunk = Paint()
          ..color = const Color(0xFF7A4A21)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
            Offset(cx, py + ph * 0.78), Offset(cx, py + ph * 0.34), trunk);
        final leaf = Paint()
          ..color = const Color(0xFF1E7A34)
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke;
        for (final dx in [-0.34, -0.17, 0.0, 0.17, 0.34]) {
          final path = Path()
            ..moveTo(cx, py + ph * 0.34)
            ..quadraticBezierTo(
              cx + pw * dx,
              py + ph * 0.08,
              cx + pw * dx * 1.25,
              py + ph * 0.30,
            );
          canvas.drawPath(path, leaf);
        }
        // Kanno yo sou kote palmye a.
        final cannon = Paint()..color = const Color(0xFF333333);
        canvas.drawRect(
            Rect.fromLTWH(cx - pw * 0.44, py + ph * 0.62, pw * 0.30, 2.2),
            cannon);
        canvas.drawRect(
            Rect.fromLTWH(cx + pw * 0.14, py + ph * 0.62, pw * 0.30, 2.2),
            cannon);
        canvas.drawCircle(Offset(cx - pw * 0.36, py + ph * 0.74), 1.8, cannon);
        canvas.drawCircle(Offset(cx + pw * 0.36, py + ph * 0.74), 1.8, cannon);
        // Riban blan anba anblèm lan.
        rect(px + pw * 0.08, py + ph * 0.84, pw * 0.84, ph * 0.12,
            const Color(0xFFF1F1F1));
      case 'en': // Etazini: bann wouj/blan + kare ble ak pwen blan.
        for (var i = 0; i < 7; i++) {
          rect(
            0,
            h * i / 7,
            w,
            h / 7 + 0.5,
            i.isEven ? const Color(0xFFB22234) : Colors.white,
          );
        }
        rect(0, 0, w * 0.42, h * 4 / 7, const Color(0xFF3C3B6E));
        final dot = Paint()..color = Colors.white;
        for (var r = 0; r < 3; r++) {
          for (var c = 0; c < 4; c++) {
            canvas.drawCircle(
              Offset(w * (0.07 + c * 0.10), h * (0.11 + r * 0.17)),
              1.15,
              dot,
            );
          }
        }
      case 'es': // Espay: wouj, jòn, wouj.
        rect(0, 0, w, h / 4, const Color(0xFFAA151B));
        rect(0, h / 4, w, h / 2, const Color(0xFFF1BF00));
        rect(0, h * 3 / 4, w, h / 4, const Color(0xFFAA151B));
        rect(w * 0.20, h * 0.36, w * 0.13, h * 0.28, const Color(0xFFAA151B));
      default: // Lafrans: ble, blan, wouj vètikal.
        rect(0, 0, w / 3, h, const Color(0xFF0055A4));
        rect(w / 3, 0, w / 3, h, Colors.white);
        rect(w * 2 / 3, 0, w / 3 + 0.5, h, const Color(0xFFEF4135));
    }
  }

  @override
  bool shouldRepaint(_FlagPainter oldDelegate) => oldDelegate.code != code;
}

/// Pwen 8 Kendy: vi prive nan Paramètres > Confidentialité.
/// Kache en ligne / dènye koneksyon, tik ble, foto pwofil.
/// Tout sove sou sèvè a, chanjman an parèt touswit.
class PrivacySettingsPage extends StatefulWidget {
  const PrivacySettingsPage({super.key, required this.dark});
  final bool dark;

  @override
  State<PrivacySettingsPage> createState() => _PrivacySettingsPageState();
}

class _PrivacySettingsPageState extends State<PrivacySettingsPage> {
  bool _busy = false;

  Map<String, dynamic> get _settings => AuthService.instance.settings;
  bool get _hideOnline => _settings['privacy_hide_online'] == true;
  bool get _hideLastSeen => _settings['privacy_hide_last_seen'] == true;
  bool get _readReceipts => _settings['privacy_read_receipts'] != false;
  String get _photo => _settings['privacy_photo']?.toString() ?? 'everyone';

  Future<void> _save(Map<String, dynamic> values) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await AuthService.instance.savePrivacy(values);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
        );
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
    const blue = KenDesign.accent;

    Widget toggle({
      required IconData icon,
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: blue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: blue, size: 21),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: TextStyle(fontSize: 13, color: sub, height: 1.3)),
                ],
              ),
            ),
            Switch(
              value: value,
              activeThumbColor: Colors.white,
              activeTrackColor: blue,
              // Eta etenn lan klè diferan de eta limen an:
              // tras gri pal, boul blan/gri, pa nwa tankou limen.
              inactiveThumbColor: dark ? const Color(0xFF9A9AA2) : Colors.white,
              inactiveTrackColor:
                  dark ? Colors.white24 : const Color(0xFFE3E3E8),
              trackOutlineColor: const WidgetStatePropertyAll(
                Colors.transparent,
              ),
              onChanged: _busy ? null : onChanged,
            ),
          ],
        ),
      );
    }

    Widget photoOption(String value, String label, IconData icon) {
      final selected = _photo == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          label: label,
          child: GestureDetector(
            onTap: _busy ? null : () => _save({'privacy_photo': value}),
            child: AnimatedContainer(
              duration: kenMotionDuration(context, 200),
              curve: Curves.easeOutBack,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                gradient: selected ? KenDesign.accentGradient : null,
                color: selected ? null : card,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: selected ? KenDesign.accentEnd : Colors.transparent,
                  width: selected ? 1.8 : 1.0,
                ),
              ),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        icon,
                        size: 21,
                        color: selected ? Colors.white : sub,
                      ),
                      Positioned(
                        right: -14,
                        top: -8,
                        child: KenCheckPop(
                          selected: selected,
                          size: 16,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : fg,
                    ),
                  ),
                ],
              ),
            ),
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
          style: KenDesign.title(size: 20, color: fg),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 24),
          children: [
            // 3 reglaj yo rasanble nan yon sèl kat ak separasyon.
            Container(
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                children: [
                  toggle(
                    icon: Icons.visibility_off_outlined,
                    title: t('hideOnline'),
                    subtitle: t('hideOnlineSub'),
                    value: _hideOnline,
                    onChanged: (v) => _save({'privacy_hide_online': v}),
                  ),
                  Divider(
                      height: 1,
                      indent: 71,
                      color: dark ? Colors.white12 : Colors.black12),
                  toggle(
                    icon: Icons.schedule_outlined,
                    title: t('hideLastSeen'),
                    subtitle: t('hideLastSeenSub'),
                    value: _hideLastSeen,
                    onChanged: (v) => _save({'privacy_hide_last_seen': v}),
                  ),
                  Divider(
                      height: 1,
                      indent: 71,
                      color: dark ? Colors.white12 : Colors.black12),
                  toggle(
                    icon: Icons.done_all_rounded,
                    title: t('readReceipts'),
                    subtitle: t('readReceiptsSub'),
                    value: _readReceipts,
                    onChanged: (v) => _save({'privacy_read_receipts': v}),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              t('photoVisibility'),
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                photoOption(
                    'everyone', t('photoEveryone'), Icons.public_rounded),
                const SizedBox(width: 10),
                photoOption(
                    'contacts', t('photoContacts'), Icons.contacts_outlined),
                const SizedBox(width: 10),
                photoOption(
                    'nobody', t('photoNobody'), Icons.lock_outline_rounded),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.lock_outline_rounded, size: 19, color: blue),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      t('privacyInfo'),
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.35,
                        fontFamily: 'Roboto',
                        color: sub,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ranje Salons la (Pati B): label « Salons », badj dedouble —
/// kontè salon tèks poko li + pwen vèt si yon salon vokal aktif.
class _SalonsRow extends StatefulWidget {
  const _SalonsRow({required this.dark, required this.onTap});
  final bool dark;
  final VoidCallback onTap;

  @override
  State<_SalonsRow> createState() => _SalonsRowState();
}

class _SalonsRowState extends State<_SalonsRow> {
  @override
  void initState() {
    super.initState();
    SalonService.instance.refresh();
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return KenPressScale(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: widget.onTap,
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                Icon(Icons.groups_rounded, size: 23, color: fg),
                const SizedBox(width: 15),
                Expanded(
                  child: Text(
                    AppSettings.instance.t('salonsTitle'),
                    style: TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
                // Badj chif = mesaj salon tèks poko li total
                // (99+ max); pwen vèt la sèlman si 0 mesaj epi
                // yon salon vokal aktif.
                ValueListenableBuilder<int>(
                  valueListenable: SalonService.instance.textUnreadMessages,
                  builder: (context, count, _) {
                    final label = badgeLabel(count);
                    if (label != null) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: KenDesign.callGreen,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      );
                    }
                    return ValueListenableBuilder<bool>(
                      valueListenable: SalonService.instance.vocalActive,
                      builder: (context, active, _) => active
                          ? Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: const BoxDecoration(
                                color: KenDesign.callGreen,
                                shape: BoxShape.circle,
                              ),
                            )
                          : const SizedBox.shrink(),
                    );
                  },
                ),
                Icon(Icons.arrow_forward_rounded, size: 18, color: sub),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
