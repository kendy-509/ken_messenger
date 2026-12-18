import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'admin_page.dart';
import 'app_background.dart';
import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'security_page.dart';
import 'security_service.dart';
import 'welcome_page.dart';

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
  late final Stream<Map<String, dynamic>?> _profileStream = AuthService.instance
      .myProfileStream();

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
            builder: (context, snapshot) {
              final profile = snapshot.data;
              final name =
                  (profile?['display_name'] as String?) ?? 'Ken Messenger';
              final phone = (profile?['phone'] as String?) ?? '';
              final photo = profile?['photo_url'] as String?;
              return ListView(
                padding: const EdgeInsets.fromLTRB(22, 14, 22, 116),
                children: [
                  Text(
                    t('profile'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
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
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ValueListenableBuilder<Set<String>>(
                                valueListenable:
                                    AdminService.instance.adminIdsNotifier,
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
                                        badgeSize: 21,
                                        style: TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.w800,
                                          color: fg,
                                        ),
                                      ),
                                      if (isAdmin) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          t('founderAdmin'),
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                            color: adminBlue,
                                          ),
                                        ),
                                      ],
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 3),
                              Text(
                                phone,
                                style: TextStyle(fontSize: 14, color: sub),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  ValueListenableBuilder<Set<String>>(
                    valueListenable: AdminService.instance.adminIdsNotifier,
                    builder: (context, _, __) => AdminService.instance.iAmAdmin
                        ? Column(
                            children: [
                              _SectionTitle(t('adminPanel'), sub),
                              _Group(
                                dark: dark,
                                children: [
                                  _Row(
                                    dark: dark,
                                    icon: Icons.admin_panel_settings_rounded,
                                    label: t('adminPanel'),
                                    trailing: t('adminTitle'),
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
                  _SectionTitle(t('account'), sub),
                  _Group(
                    dark: dark,
                    children: [
                      _Row(
                        dark: dark,
                        icon: Icons.person_outline_rounded,
                        label: t('manageProfile'),
                        onTap: () => _push(
                          context,
                          ManageProfilePage(dark: dark, profile: profile),
                        ),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.lock_outline_rounded,
                        label: t('passwordSecurity'),
                        onTap: () => _push(context, PasswordPage(dark: dark)),
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            SecurityService.instance.pinEnabledNotifier,
                        builder: (context, pinOn, _) => _Row(
                          dark: dark,
                          icon: Icons.shield_outlined,
                          label: t('twoStepTitle'),
                          trailing: pinOn ? t('twoStepOn') : t('twoStepOff'),
                          onTap: () =>
                              _push(context, SecurityPage(dark: dark)),
                        ),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.notifications_none_rounded,
                        label: t('notifications'),
                        onTap: () =>
                            _push(context, NotificationsPage(dark: dark)),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.language_rounded,
                        label: t('language'),
                        trailing: AppSettings
                            .languageNames[AppSettings.instance.language.value],
                        onTap: () => _push(context, LanguagePage(dark: dark)),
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
                  _SectionTitle(t('preferences'), sub),
                  _Group(
                    dark: dark,
                    children: [
                      _Row(
                        dark: dark,
                        icon: Icons.brightness_6_outlined,
                        label: t('theme'),
                        trailing: dark ? t('dark') : t('light'),
                        onTap: () => _push(context, ThemePage(dark: dark)),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.info_outline_rounded,
                        label: t('about'),
                        onTap: () => _push(context, AboutPage(dark: dark)),
                      ),
                    ],
                  ),
                  _SectionTitle(t('support'), sub),
                  _Group(
                    dark: dark,
                    children: [
                      _Row(
                        dark: dark,
                        icon: Icons.help_outline_rounded,
                        label: t('helpCenter'),
                        onTap: () => _push(context, HelpPage(dark: dark)),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.shield_outlined,
                        label: t('privacy'),
                        onTap: () => _push(context, PrivacyPage(dark: dark)),
                      ),
                      _Row(
                        dark: dark,
                        icon: Icons.logout_rounded,
                        label: t('logout'),
                        danger: true,
                        onTap: () => _confirmLogout(context),
                      ),
                    ],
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
      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: color),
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
      child: Column(children: children),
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
    return Material(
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
      builder: (context, snapshot) {
        // Pwofil an dirèk la: foto a ajou touswit apre chanjman an.
        final live = snapshot.data ?? widget.profile;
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
                        name:
                            (live?['display_name'] as String?) ??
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
    return scaffold(
      context,
      t('language'),
      ListView(
        padding: const EdgeInsets.all(22),
        children: [
          for (final entry in AppSettings.languageNames.entries)
            Padding(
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 18,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            entry.value,
                            style: TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ),
                        if (entry.key == current)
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
            ),
        ],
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

/// À propos: vèsyon, Ken Messenger, DG Trading et Multiservices.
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
      Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          children: [
            const SizedBox(height: 26),
            ClipRRect(
              borderRadius: BorderRadius.circular(26),
              child: Image.asset(
                'assets/images/logo.jpg',
                width: 104,
                height: 104,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Ken Messenger',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${t('version')} 1.0.1',
              style: TextStyle(fontSize: 15, color: sub),
            ),
            const SizedBox(height: 26),
            Text(
              '${t('developedBy')}\nDG Trading et Multiservices',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sant èd.
class HelpPage extends StatelessWidget with _SubPageMixin {
  const HelpPage({super.key, required this.dark});

  @override
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final text = t('helpText');
    return scaffold(
      context,
      t('helpCenter'),
      ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(text, style: TextStyle(fontSize: 15.5, height: 1.55, color: fg)),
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
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
  );

  Widget blackButton(
    String label,
    VoidCallback? onPressed, {
    bool loading = false,
  }) => SizedBox(
    height: 54,
    child: FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(27)),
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
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
    ),
  );

  void snack(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }
}
