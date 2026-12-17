import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'admin_page.dart';
import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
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
        Image.asset(
          'assets/images/profile_background.jpg',
          fit: BoxFit.cover,
          color: dark ? Colors.black.withValues(alpha: 0.82) : null,
          colorBlendMode: dark ? BlendMode.darken : null,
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
      snack(context, 'Mot de passe trop court (6 minimum).');
      return;
    }
    if (_password.text.length > 72 || _password.text != _password.text.trim()) {
      snack(
        context,
        'Mot de passe invalide : pas d\'espace au début ou à la fin.',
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
        'Répondez à la question de sécurité (3 caractères minimum).',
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
            'Question de sécurité',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Si vous oubliez votre mot de passe, cette réponse '
            'vous permettra de le récupérer. Retenez-la bien.',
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
                      child: Text(q, overflow: TextOverflow.ellipsis),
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
            decoration: decoration('Votre réponse'),
          ),
          const SizedBox(height: 22),
          blackButton(
            'Enregistrer la question',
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
              '${t('version')} 1.0.0',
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
    const text =
        'Bienvenue dans le centre d\'aide de Ken Messenger.\n\n'
        '• Pour commencer une conversation, appuyez sur « + New Chat » '
        'en bas de l\'écran.\n\n'
        '• Pour changer votre photo ou votre nom, allez dans '
        'Profil > Gérer le profil.\n\n'
        '• Pour changer la langue ou le thème, allez dans Profil > '
        'Langue ou Thème.\n\n'
        '• Votre compte est lié à votre numéro de téléphone. '
        'Ne partagez jamais votre mot de passe.\n\n'
        'Pour toute autre question, contactez DG Trading et Multiservices.';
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

/// Konfidansyalite: règleman konplè an fransè.
class PrivacyPage extends StatelessWidget with _SubPageMixin {
  const PrivacyPage({super.key, required this.dark});

  @override
  final bool dark;

  static const String _text =
      'Politique de confidentialité de Ken Messenger\n\n'
      'Dernière mise à jour : décembre 2026\n\n'
      '1. Vos données sont protégées\n'
      'Ken Messenger protège vos informations personnelles. Votre nom, '
      'votre numéro de téléphone et votre photo de profil sont conservés '
      'sur nos serveurs sécurisés et ne sont jamais vendus à des tiers.\n\n'
      '2. Vos messages sont privés\n'
      'Vos conversations vous appartiennent. Nous ne lisons pas vos '
      'messages et nous ne les partageons avec personne, sauf obligation '
      'légale.\n\n'
      '3. Ce que nous collectons\n'
      'Nous collectons uniquement les informations nécessaires au '
      'fonctionnement du service : votre nom, votre numéro de téléphone, '
      'votre photo de profil et vos préférences (langue, thème, '
      'notifications).\n\n'
      '4. Règles d\'utilisation\n'
      'En utilisant Ken Messenger, vous acceptez de ne pas :\n'
      '• envoyer de spam ou de messages indésirables en masse ;\n'
      '• harceler, menacer ou manquer de respect aux autres utilisateurs ;\n'
      '• partager du contenu illégal, violent ou haineux ;\n'
      '• usurper l\'identité d\'une autre personne ;\n'
      '• tenter de pirater ou de perturber le service.\n'
      'Tout compte qui enfreint ces règles peut être suspendu ou supprimé.\n\n'
      '5. Sécurité de votre compte\n'
      'Votre mot de passe est chiffré. Ne le partagez jamais, même avec '
      'quelqu\'un qui prétend travailler pour Ken Messenger.\n\n'
      '6. Vos droits\n'
      'Vous pouvez modifier vos informations à tout moment dans '
      'Profil > Gérer le profil, et demander la suppression de votre '
      'compte en nous contactant.\n\n'
      '7. Contact\n'
      'Ken Messenger est développé par DG Trading et Multiservices. '
      'Pour toute question sur cette politique, contactez-nous depuis '
      'le Centre d\'aide de l\'application.';

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return scaffold(
      context,
      t('privacy'),
      ListView(
        padding: const EdgeInsets.all(22),
        children: [
          Text(
            _text,
            style: TextStyle(fontSize: 15.5, height: 1.55, color: fg),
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
