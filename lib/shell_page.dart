import 'dart:ui';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'profile_page.dart';

/// Anndan app la: tab bar idantik ak modèl la (kay agòch, bouton nwa won
/// « + New Chat » nan mitan, pwofil adwat) + paj pwofil la.
/// Fon blan tankou modèl la, menm nivo bèl ak login lan.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> {
  int _tab = 0; // 0 = Akèy, 1 = Pwofil

  @override
  void initState() {
    super.initState();
    // Paramèt yo soti sou sèvè a (metadata kont lan).
    final s = AuthService.instance.settings;
    final lang = s['language'] as String?;
    if (lang != null && AppSettings.languageNames.containsKey(lang)) {
      AppSettings.instance.language.value = lang;
    }
    AppSettings.instance.dark.value = s['dark'] == true;
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.instance.language,
      builder: (context, _, __) => ValueListenableBuilder<bool>(
        valueListenable: AppSettings.instance.dark,
        builder: (context, dark, __) {
          final bg = dark ? const Color(0xFF0B0B0D) : Colors.white;
          return Scaffold(
            backgroundColor: bg,
            body: AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              switchInCurve: Curves.easeOutCubic,
              child: _tab == 0
                  ? _HomeTab(key: const ValueKey('home'), dark: dark)
                  : ProfilePage(key: const ValueKey('profile'), dark: dark),
            ),
            bottomNavigationBar: _TabBar(
              dark: dark,
              tab: _tab,
              onHome: () => setState(() => _tab = 0),
              onProfile: () => setState(() => _tab = 1),
              onNewChat: () => _showNewChatSheet(context, dark),
            ),
          );
        },
      ),
    );
  }

  void _showNewChatSheet(BuildContext context, bool dark) {
    final t = AppSettings.instance.t;
    showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'new-chat',
      barrierColor: Colors.black.withValues(alpha: 0.18),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (context, _, __) => const SizedBox.shrink(),
      transitionBuilder: (context, animation, _, __) {
        final curved =
            CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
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
                            color: dark
                                ? const Color(0xFF1C1C20)
                                : Colors.white,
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
                              _SheetOption(
                                dark: dark,
                                icon: Icons.chat_bubble_outline_rounded,
                                title: t('newChat'),
                                subtitle: t('newChatSub'),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  _openLookup(context, dark, t('newChat'));
                                },
                              ),
                              _SheetOption(
                                dark: dark,
                                icon: Icons.person_add_alt_1_outlined,
                                title: t('newContact'),
                                subtitle: t('newContactSub'),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  _openLookup(context, dark, t('newContact'));
                                },
                              ),
                              _SheetOption(
                                dark: dark,
                                icon: Icons.dialpad_rounded,
                                title: t('compose'),
                                subtitle: t('composeSub'),
                                onTap: () {
                                  Navigator.of(context).pop();
                                  _openLookup(context, dark, t('compose'));
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: 190,
                          height: 54,
                          child: FilledButton(
                            onPressed: () => Navigator.of(context).pop(),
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

  void _openLookup(BuildContext context, bool dark, String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LookupPage(title: title, dark: dark),
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.dark,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String title;
  final String subtitle;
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
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          child: Row(
            children: [
              Icon(icon, size: 24, color: fg),
              const SizedBox(width: 16),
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
                    const SizedBox(height: 2),
                    Text(subtitle, style: TextStyle(fontSize: 13, color: sub)),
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

class _TabBar extends StatelessWidget {
  const _TabBar({
    required this.dark,
    required this.tab,
    required this.onHome,
    required this.onProfile,
    required this.onNewChat,
  });

  final bool dark;
  final int tab;
  final VoidCallback onHome;
  final VoidCallback onProfile;
  final VoidCallback onNewChat;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final inactive = dark ? const Color(0xFF6E6E76) : const Color(0xFFB9B9C2);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
        child: Container(
          height: 72,
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF17171B) : Colors.white,
            borderRadius: BorderRadius.circular(36),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: dark ? 0.4 : 0.10),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: IconButton(
                  onPressed: onHome,
                  icon: Icon(
                    tab == 0 ? Icons.home_rounded : Icons.home_outlined,
                    size: 28,
                    color: tab == 0 ? fg : inactive,
                  ),
                ),
              ),
              SizedBox(
                width: 168,
                height: 52,
                child: FilledButton(
                  onPressed: onNewChat,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  child: const Text(
                    '+  New Chat',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Expanded(
                child: IconButton(
                  onPressed: onProfile,
                  icon: Icon(
                    tab == 1 ? Icons.person_rounded : Icons.person_outline,
                    size: 28,
                    color: tab == 1 ? fg : inactive,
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

class _HomeTab extends StatelessWidget {
  const _HomeTab({super.key, required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ken Messenger',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: fg,
                      letterSpacing: -0.4,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          LookupPage(title: t('search'), dark: dark),
                    ),
                  ),
                  icon: Icon(Icons.search_rounded, size: 26, color: fg),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Text(
              t('chats'),
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 92,
                      height: 92,
                      decoration: BoxDecoration(
                        color: dark
                            ? const Color(0xFF1C1C20)
                            : const Color(0xFFF3F2FA),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 40,
                        color: Color(0xFF8B7CF0),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      t('emptyTitle'),
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      t('emptyText'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: sub),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chèche yon kont pa nimewo sou sèvè a (New Chat / New Contact / konpoze).
class LookupPage extends StatefulWidget {
  const LookupPage({super.key, required this.title, required this.dark});

  final String title;
  final bool dark;

  @override
  State<LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends State<LookupPage> {
  final _phone = TextEditingController();
  bool _loading = false;
  Map<String, dynamic>? _result;
  bool _searched = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_phone.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _searched = false;
    });
    try {
      final found =
          await AuthService.instance.findProfileByPhone(_phone.text);
      if (!mounted) return;
      setState(() {
        _result = found;
        _searched = true;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppSettings.instance.t('error'))),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final dark = widget.dark;
    final bg = dark ? const Color(0xFF0B0B0D) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final field = dark ? const Color(0xFF1C1C20) : const Color(0xFFF5F5F7);
    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(
          widget.title,
          style: TextStyle(fontWeight: FontWeight.w800, color: fg),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              style: TextStyle(color: fg, fontSize: 17),
              decoration: InputDecoration(
                hintText: '+509 0000 0000',
                hintStyle: TextStyle(color: sub),
                filled: true,
                fillColor: field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 54,
              child: FilledButton(
                onPressed: _loading ? null : _search,
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.black,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27),
                  ),
                ),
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
                        t('find'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
            const SizedBox(height: 26),
            if (_searched && _result == null)
              Text(
                t('notFound'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15, color: sub),
              ),
            if (_result != null)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: field,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 28,
                      backgroundColor: const Color(0xFF8B7CF0),
                      backgroundImage: _result!['photo_url'] != null
                          ? NetworkImage(_result!['photo_url'] as String)
                          : null,
                      child: _result!['photo_url'] == null
                          ? Text(
                              ((_result!['display_name'] as String?) ?? 'K')
                                  .characters
                                  .first
                                  .toUpperCase(),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 20,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            (_result!['display_name'] as String?) ?? '',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: fg,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            (_result!['phone'] as String?) ?? '',
                            style: TextStyle(fontSize: 14, color: sub),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.check_circle_rounded,
                        color: Color(0xFF2ECC71), size: 26),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
