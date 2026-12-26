import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'admin_page.dart';
import 'app_background.dart';
import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'live_location_service.dart';
import 'update_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'qr_profile_page.dart';
import 'vibe_widgets.dart';
import 'vag3_widgets.dart';
import 'vag4_widgets.dart';
import 'voice_room_page.dart';
import 'security_page.dart';
import 'security_service.dart';
import 'welcome_page.dart';
import 'ui_polish.dart';

/// Paj pwofil la, menm jan ak modèl la: tit Profil, kat foto+non+nimewo,
/// seksyon Compte / Préférences / Support. Tout bouton fonksyonèl,
/// tout done sou sèvè a.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.dark});

  final bool dark;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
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
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final card = dark ? const Color(0xFF17171B) : Colors.white;
    // Stream pataje a (yon sèl abònman pa kont, C27), kreye yon
    // sèl fwa nan _profileStream (pa nan build).
    return Stack(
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
              return CustomScrollView(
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
                    title: Text(
                      t('profile'),
                      style: TextStyle(
                        fontFamily: 'Roboto',
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: fg,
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
                              Material(
                                color: Colors.transparent,
                                child: Container(
                                  padding: const EdgeInsets.all(18),
                                  decoration: BoxDecoration(
                                    color: card,
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: dark ? 0.35 : 0.06,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 6),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    children: [
                                      PersonAvatar(
                                        name: name,
                                        radius: 32,
                                        photoUrl: photo,
                                        openOnTap: true,
                                      ),
                                      const SizedBox(width: 14),
                                      Expanded(
                                        child:
                                            ValueListenableBuilder<Set<String>>(
                                          valueListenable: AdminService
                                              .instance.adminIdsNotifier,
                                          builder: (context, adminIds, _) {
                                            final isAdmin =
                                                AdminService.instance.iAmAdmin;
                                            return Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                AdminNameRow(
                                                  name: name,
                                                  isAdmin: isAdmin,
                                                  showTitle: false,
                                                  badgeSize: 21,
                                                  style: TextStyle(
                                                    fontFamily: 'Roboto',
                                                    fontSize: 18,
                                                    fontWeight: FontWeight.w800,
                                                    color: fg,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Wrap(
                                                  spacing: 7,
                                                  runSpacing: 4,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    if (isAdmin) ...[
                                                      Text(
                                                        t('founderAdmin'),
                                                        style: const TextStyle(
                                                          fontFamily: 'Roboto',
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color: adminBlue,
                                                        ),
                                                      ),
                                                      const AdminTitleChip(),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 3),
                                                Text(
                                                  phone,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                      fontFamily: 'Roboto',
                                                      fontSize: 14,
                                                      color: sub),
                                                ),
                                              ],
                                            );
                                          },
                                        ),
                                      ),
                                      const SizedBox(width: 8),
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
                                          _SectionTitle(
                                              t('administration'), fg),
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
                                                  AnnouncementsPage(dark: dark),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      )
                                    : const SizedBox.shrink(),
                              ),
                              _SectionTitle(t('profileVoice'), fg),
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
                                        currentRef: profile?['intro_audio_url']
                                            as String?),
                                  ),
                                  _Row(
                                    dark: dark,
                                    icon: Icons.headset_mic_rounded,
                                    label: t('voiceRoom'),
                                    onTap: () =>
                                        _push(context, VoiceRoomsPage()),
                                  ),
                                ],
                              ),
                              _SectionTitle(t('securityPrivacy'), fg),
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
                              _SectionTitle(t('preferences'), fg),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.notifications_none_rounded,
                                    label: t('notifications'),
                                    onTap: () => _push(
                                        context, NotificationsPage(dark: dark)),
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
                                  _Row(
                                    dark: dark,
                                    icon: Icons.brightness_6_outlined,
                                    label: t('theme'),
                                    trailing: dark ? t('dark') : t('light'),
                                    onTap: () =>
                                        _push(context, ThemePage(dark: dark)),
                                  ),
                                  WeakNetworkSwitchTile(dark: dark),
                                ],
                              ),
                              _SectionTitle(t('support'), fg),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.help_outline_rounded,
                                    label: t('helpCenter'),
                                    onTap: () =>
                                        _push(context, HelpPage(dark: dark)),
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
                              _SectionTitle(t('dangerZone'), fg),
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
                                ],
                              ),
                              const SizedBox(height: 14),
                              _Group(
                                dark: dark,
                                children: [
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
              );
            },
          ),
        ),
      ],
    );
  }

  void _push(BuildContext context, Widget page) {
    safePush(context, MaterialPageRoute<void>(builder: (_) => page));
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
  const _SectionTitle(this.text, this.color);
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
        ? const Color(0xFFE5484D)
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
  late final Stream<Map<String, dynamic>?> _profileStream;
  bool _loading = false;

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
    _profileStream = AuthService.instance.myProfileStream();
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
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

  Future<void> _saveName() async {
    if (_name.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      await AuthService.instance.updateName(_name.text);
      if (!mounted) return;
      snack(context, AppSettings.instance.t('saved'));
    } catch (_) {
      if (!mounted) return;
      snack(context, AppSettings.instance.t('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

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
        return scaffold(
          context,
          t('manageProfile'),
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Stack(
                    children: [
                      PersonAvatar(
                        name: (live?['display_name'] as String?) ??
                            'Ken Messenger',
                        radius: 52,
                        photoUrl: photo,
                        openOnTap: true,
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
                const SizedBox(height: 28),
                TextField(
                  controller: _name,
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
                const SizedBox(height: 22),
                blackButton(
                  t('save'),
                  _loading ? null : _saveName,
                  loading: _loading,
                ),
              ],
            ),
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
    final t = AppSettings.instance.t;
    final current = AppSettings.instance.language.value;
    final entries = AppSettings.languageNames.entries.toList();
    return scaffold(
      context,
      t('language'),
      ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          rise(
            0,
            gradientHeader(Icons.language_rounded, t('language')),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < entries.length; i++) ...[
            rise(i + 1, _languageCard(context, entries[i], current)),
            if (i < entries.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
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
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? const Color(0xFF2F7CF6) : Colors.transparent,
              width: 1.6,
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
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF2F7CF6),
                  size: 25,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tèm Clair / Sombre, sou sèvè a.
class ThemePage extends StatefulWidget {
  const ThemePage({super.key, required this.dark});

  final bool dark;

  @override
  State<ThemePage> createState() => _ThemePageState();
}

class _ThemePageState extends State<ThemePage> with _SubPageMixin {
  bool _saving = false;

  @override
  bool get dark => widget.dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    Widget option(String label, bool value, IconData icon) {
      final selected = dark == value;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Material(
          color: field,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _saving
                ? null
                : () async {
                    setState(() => _saving = true);
                    final previous = AppSettings.instance.dark.value;
                    AppSettings.instance.dark.value = value;
                    try {
                      await AuthService.instance.saveSettings({'dark': value});
                    } catch (_) {
                      AppSettings.instance.dark.value = previous;
                      if (!context.mounted) return;
                      setState(() => _saving = false);
                      snack(context, t('error'));
                      return;
                    }
                    if (!context.mounted) return;
                    safePop(context);
                  },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
              child: Row(
                children: [
                  Icon(icon, color: fg, size: 23),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                  if (selected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.black,
                      size: 24,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return scaffold(
      context,
      t('theme'),
      Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            option(t('light'), false, Icons.light_mode_rounded),
            option(t('dark'), true, Icons.dark_mode_rounded),
          ],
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

/// Sant èd: kat klase an Motion, menm stil ak Konfidansyalite a.
class HelpPage extends StatelessWidget with _SubPageMixin {
  const HelpPage({super.key, required this.dark});

  @override
  final bool dark;

  static const _icons = [
    Icons.chat_bubble_rounded,
    Icons.person_rounded,
    Icons.language_rounded,
    Icons.lock_rounded,
  ];

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final blocks = t('helpText')
        .split('\n\n')
        .map((b) => b.trim())
        .where((b) => b.isNotEmpty)
        .toList();
    final welcome = blocks.isNotEmpty ? blocks.first : t('helpCenter');
    final rest = blocks.length > 1 ? blocks.sublist(1) : <String>[];
    final tips = rest.where((b) => b.startsWith('•')).toList();
    final contact = rest.where((b) => !b.startsWith('•')).toList();
    return scaffold(
      context,
      t('helpCenter'),
      ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          rise(
            0,
            gradientHeader(Icons.help_center_rounded, t('helpCenter'), welcome),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < tips.length; i++) ...[
            rise(
              i + 1,
              _helpCard(
                _icons[i < _icons.length ? i : _icons.length - 1],
                tips[i].substring(1).trim(),
              ),
            ),
            const SizedBox(height: 12),
          ],
          for (var i = 0; i < contact.length; i++)
            rise(
              tips.length + i + 1,
              _helpCard(Icons.support_agent_rounded, contact[i]),
            ),
        ],
      ),
    );
  }

  Widget _helpCard(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: field,
        borderRadius: BorderRadius.circular(22),
      ),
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
            child: Text(
              text,
              style: TextStyle(fontSize: 15, height: 1.55, color: fg),
            ),
          ),
        ],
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

  Widget scaffold(BuildContext context, String title, Widget body) {
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        // Flèch retou pwoteje: doub peze pa fèmen rasin lan.
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: fg),
        ),
        title: Text(
          title,
          style: TextStyle(fontWeight: FontWeight.w800, color: fg),
        ),
      ),
      body: body,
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

  /// Gwo kat tit degrade ble/vyolè, menm stil ak Konfidansyalite a.
  Widget gradientHeader(IconData icon, String title, [String? subtitle]) {
    return Container(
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
            child: Icon(icon, color: Colors.white, size: 28),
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
      case 'ht': // Ayiti: ble anwo, wouj anba, kare blan nan mitan.
        rect(0, 0, w, h / 2, const Color(0xFF00209F));
        rect(0, h / 2, w, h / 2, const Color(0xFFD21034));
        rect(w * 0.36, h * 0.28, w * 0.28, h * 0.44, Colors.white);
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
    const blue = Color(0xFF2F7CF6);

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
              duration: kenMotionDuration(context, 220),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                gradient: selected
                    ? const LinearGradient(
                        colors: [Color(0xFF2F7CF6), Color(0xFF8B7CF0)],
                      )
                    : null,
                color: selected ? null : card,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Icon(icon, size: 21, color: selected ? Colors.white : sub),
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
          style: TextStyle(fontWeight: FontWeight.w800, color: fg),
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
