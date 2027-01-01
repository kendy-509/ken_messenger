import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'admin_page.dart';
import 'app_background.dart';
import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'call_service.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'game_service.dart';
import 'home_badge_logic.dart';
import 'offline_media_cache.dart';
import 'salon_service.dart';
import 'storage_page.dart';
import 'ken_avatar.dart';
import 'live_location_service.dart';
import 'contacts_page.dart';
import 'ken_emoji_catalog.dart';
import 'nav.dart';
import 'profile_page.dart';
import 'push_service.dart';
import 'status_page.dart';
import 'status_service.dart';
import 'ui_polish.dart';
import 'ken_features.dart';
import 'vibe_service.dart';
import 'vag3_service.dart';
import 'vag3_widgets.dart';
import 'welcome_page.dart';

/// Anndan app la: tab bar idantik ak modèl la (kay agòch, bouton nwa won
/// « + New Chat » nan mitan, pwofil adwat) + paj pwofil la.
/// Fon blan tankou modèl la, menm nivo bèl ak login lan.
class ShellPage extends StatefulWidget {
  const ShellPage({super.key});

  @override
  State<ShellPage> createState() => _ShellPageState();
}

class _ShellPageState extends State<ShellPage> with WidgetsBindingObserver {
  int _tab = 0; // 0 = Akèy, 1 = Pwofil
  bool _profileVisited = false;
  bool _banned = false;

  Future<void> _checkBanned() async {
    final banned = await AdminService.instance.amIBanned();
    if (mounted && banned && !_banned) {
      setState(() => _banned = true);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Paramèt yo soti sou sèvè a (metadata kont lan).
    final s = AuthService.instance.settings;
    final lang = s['language'] as String?;
    if (lang != null && AppSettings.languageNames.containsKey(lang)) {
      AppSettings.instance.language.value = lang;
    }
    // Tèm lan: yon sèl sous (choice + konfo/ore derive dark la),
    // migrasyon ansyen `dark` sèlman anndan loadFromSettings.
    AppSettings.instance.loadFromSettings(s);
    CallService.instance.startListening();
    AuthService.instance.startProfilesRealtime();
    ChatService.instance.startGlobal();
    SalonService.instance.startGlobal();
    VibeService.instance.start();
    _checkBanned();
    kenGoHomeNotifier.addListener(_goHome);
    PushService.instance.init(
      onOpenChat: (data) async {
        if (!mounted) return;
        var otherId = data['sender_id'] ?? '';
        var phone = data['sender_phone'] ?? '';
        var photoUrl =
            (data['sender_photo'] ?? '').isEmpty ? null : data['sender_photo'];
        final convId = data['conversation_id'] ?? '';
        // Kalite diskisyon an deside chan an: si l enkoni (san net),
        // nou pa devine — mesaj support pa janm louvri kòm diskisyon
        // nòmal, envitasyon jwèt pa mouri an silans.
        String? kind;
        if (convId.isNotEmpty) {
          kind = await AdminService.instance.conversationKind(convId);
          if (!mounted) return;
          if (kind == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(AppSettings.instance.t('error'))),
            );
            return;
          }
        }
        if (otherId.isEmpty || phone.isEmpty) {
          // Chèche lòt moun lan sou sèvè a apati diskisyon an.
          final other = convId.isEmpty
              ? null
              : await ChatService.instance.conversationOther(convId);
          if (!mounted) return;
          if (other == null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(AppSettings.instance.t('error'))),
            );
            return;
          }
          otherId = other['id']?.toString() ?? '';
          phone = other['phone']?.toString() ?? '';
          photoUrl ??= other['photo_url']?.toString();
          if (otherId.isEmpty) return;
        }
        if (kind == 'support') {
          final profile = await AdminService.instance.adminProfile();
          if (!mounted) return;
          safePush(
            context,
            MaterialPageRoute<void>(
              builder: (_) => ChatPage(
                dark: AppSettings.instance.dark.value,
                otherId: otherId,
                name: AdminService.instance.iAmAdmin
                    ? phone
                    : (profile?['display_name'] ?? phone).toString(),
                phone: phone,
                photoUrl: photoUrl,
                conversationId: convId,
                support: true,
              ),
            ),
          );
          return;
        }
        if (!mounted) return;
        openChat(
          context,
          dark: AppSettings.instance.dark.value,
          name: phone,
          phone: phone,
          photoUrl: photoUrl,
          otherId: otherId,
        );
      },
      onOpenCall: (_) {
        CallService.instance.startListening();
        CallService.instance.onAppResumed();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Orè: telefòn lan te ka dòmi atravè fwontyè lè a —
      // re-derive Clair/Sombre a apati lè aktyèl la.
      if (AppSettings.instance.choice.value == ThemeChoice.ore) {
        AppSettings.instance.refreshOre();
      }
      // Retounen nan APK a: badj ikon an soti.
      PushService.instance.clearMessageNotifications();
      CallService.instance.onAppResumed();
      ChatService.instance.onAppResumed();
      SalonService.instance.refresh();
      StatusService.instance.resync();
      _checkBanned();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      ChatService.instance.persistNow();
    }
  }

  void _goHome() {
    if (mounted && _tab != 0) setState(() => _tab = 0);
  }

  @override
  void dispose() {
    kenGoHomeNotifier.removeListener(_goHome);
    WidgetsBinding.instance.removeObserver(this);
    CallService.instance.stopListening();
    ChatService.instance.stopGlobal();
    SalonService.instance.stopGlobal();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.instance.language,
      builder: (context, _, __) => ValueListenableBuilder<ThemeChoice>(
        // Koute choice la anplis dark: OLED→Sombre kenbe dark=true,
        // san sa shell la pa ta rebati epi fon nwa pi a ta rete.
        valueListenable: AppSettings.instance.choice,
        builder: (context, choice, __) => ValueListenableBuilder<bool>(
        valueListenable: AppSettings.instance.dark,
        builder: (context, dark, __) {
          final bg = choice == ThemeChoice.oled
              ? Colors.black
              : dark
                  ? const Color(0xFF0B0B0D)
                  : Colors.white;
          if (_banned) {
            // Kont bloke sou sèvè a: ekran klè, sèlman dekonekte.
            final t = AppSettings.instance.t;
            final fg = dark ? Colors.white : const Color(0xFF111114);
            final sub =
                dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
            return RootPopScope(
              child: Scaffold(
                backgroundColor: bg,
                body: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Icon(
                          Icons.block_rounded,
                          size: 64,
                          color: KenDesign.danger,
                        ),
                        const SizedBox(height: 20),
                        Text(
                          t('accountBanned'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          t('accountBannedText'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15.5, color: sub),
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          height: 54,
                          child: FilledButton(
                            onPressed: () async {
                              try {
                                await LiveLocationService.instance.stopAll();
                                await ChatService.instance.clearAccountCache();
                                await AuthService.instance.signOut();
                              } catch (_) {}
                              if (!context.mounted) return;
                              Navigator.of(
                                context,
                                rootNavigator: true,
                              ).pushAndRemoveUntil(
                                MaterialPageRoute<void>(
                                  builder: (_) => const WelcomePage(),
                                ),
                                (_) => false,
                              );
                            },
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.black,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(27),
                              ),
                            ),
                            child: Text(
                              t('logout'),
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }
          return RootPopScope(
            child: Scaffold(
              backgroundColor: bg,
              // Tab bar la flote pou kont li sou kontni an, san fon anba l.
              extendBody: true,
              // Paj yo rete vivan: foto pwofil la pa rechaje, pa gen flache.
              body: IndexedStack(
                index: _tab,
                children: [
                  _HomeTab(dark: dark),
                  // Tab Profil la bati sèlman lè yo ale ladan l an
                  // premye: demaraj la pa lanse stream pwofil la
                  // an doub. Apre sa li rete vivan (pa gen flash).
                  if (_profileVisited)
                    ProfilePage(dark: dark)
                  else
                    const SizedBox.shrink(),
                ],
              ),
              bottomNavigationBar: _TabBar(
                dark: dark,
                tab: _tab,
                onHome: () => setState(() => _tab = 0),
                onProfile: () => setState(() {
                  _tab = 1;
                  _profileVisited = true;
                }),
                onNewChat: () => _showNewChatSheet(context, dark),
              ),
            ),
          );
        },
        ),
      ),
    );
  }

  void _showNewChatSheet(BuildContext context, bool dark) {
    final t = AppSettings.instance.t;
    safeShowGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'new-chat',
      barrierColor: Colors.black.withValues(alpha: 0.18),
      transitionDuration: const Duration(milliseconds: 320),
      pageBuilder: (context, _, __) => const SizedBox.shrink(),
      transitionBuilder: (context, animation, _, __) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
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
                            color:
                                dark ? const Color(0xFF1C1C20) : Colors.white,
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
                                icon: Icons.contacts_outlined,
                                title: t('contacts'),
                                subtitle: t('contactsSub'),
                                onTap: () {
                                  if (!safePop(context)) return;
                                  safePush(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => NewChatPage(dark: dark),
                                    ),
                                  );
                                },
                              ),
                              _SheetOption(
                                dark: dark,
                                icon: Icons.person_add_alt_1_outlined,
                                title: t('newContact'),
                                subtitle: t('newContactSub'),
                                onTap: () {
                                  if (!safePop(context)) return;
                                  safePush(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) =>
                                          NewContactPage(dark: dark),
                                    ),
                                  );
                                },
                              ),
                              _SheetOption(
                                dark: dark,
                                icon: Icons.dialpad_rounded,
                                title: t('compose'),
                                subtitle: t('composeSub'),
                                onTap: () {
                                  if (!safePop(context)) return;
                                  safePush(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => DialerPage(dark: dark),
                                    ),
                                  );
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
                            onPressed: () => safePop(context),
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

class _TabBar extends StatefulWidget {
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
  State<_TabBar> createState() => _TabBarState();
}

class _TabBarState extends State<_TabBar> {
  // Stream summaries pataje a, kreye yon sèl fwa: badj Akèy la
  // = kantite KONVÈSASYON ki gen mesaj poko li (pa total la).
  late final Stream<List<ConversationSummary>> _summariesStream =
      ChatService.instance.summariesStream();

  bool get dark => widget.dark;
  int get tab => widget.tab;
  VoidCallback get onHome => widget.onHome;
  VoidCallback get onProfile => widget.onProfile;
  VoidCallback get onNewChat => widget.onNewChat;

  /// Ti badj chif sou ikòn tab la (menm stil ak badj diskisyon
  /// yo): degrade aksan, tèks blan, 99+ maksimòm.
  Widget _badge(String label) {
    return Container(
      constraints: const BoxConstraints(minWidth: 19, minHeight: 19),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        gradient: KenDesign.accentGradient,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: dark ? const Color(0xFF0B0B0D) : Colors.white,
          width: 1.6,
        ),
      ),
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: KenDesign.sans,
            fontSize: 10.5,
            height: 1,
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _dotBadge() {
    return Container(
      width: 11,
      height: 11,
      decoration: BoxDecoration(
        gradient: KenDesign.accentGradient,
        shape: BoxShape.circle,
        border: Border.all(
          color: dark ? const Color(0xFF0B0B0D) : Colors.white,
          width: 1.6,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final inactive = dark ? const Color(0xFF6E6E76) : const Color(0xFFB9B9C2);
    // Floating dock glassmorphism: BackdropFilter blur + bòdi 1px
    // transparan (KenGlass), bottom padding nòmal.
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 6, 18, 10),
        child: KenGlass(
          dark: dark,
          borderRadius: BorderRadius.circular(36),
          child: SizedBox(
            height: 72,
            child: Row(
              children: [
                Expanded(
                  child: KenPressScale(
                    scale: 0.94,
                    child: IconButton(
                      onPressed: onHome,
                      icon: StreamBuilder<List<ConversationSummary>>(
                        stream: _summariesStream,
                        builder: (context, snap) {
                          final summaries = snap.data ?? const [];
                          final label = badgeLabel(
                            unreadConversationCount(
                              summaries
                                  .where((s) => !s.deleted)
                                  .map((s) => s.unreadCount),
                            ),
                          );
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              AnimatedSwitcher(
                                duration: kenMotionDuration(context, 200),
                                switchInCurve: Curves.easeOutBack,
                                transitionBuilder: (child, animation) =>
                                    ScaleTransition(
                                        scale: animation, child: child),
                                child: Icon(
                                  tab == 0
                                      ? Icons.home_rounded
                                      : Icons.home_outlined,
                                  key: ValueKey('dock-home-$tab'),
                                  size: 28,
                                  color: tab == 0 ? fg : inactive,
                                ),
                              ),
                              if (label != null)
                                Positioned(
                                  right: -11,
                                  top: -7,
                                  child: _badge(label),
                                ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
                KenPressScale(
                  scale: 0.96,
                  durationMs: 120,
                  child: SizedBox(
                    width: 168,
                    height: 52,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: KenDesign.accentGradient,
                        borderRadius: BorderRadius.circular(27),
                      ),
                      child: FilledButton(
                        onPressed: onNewChat,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          shadowColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(27),
                          ),
                        ),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: '+  '),
                              TextSpan(
                                text: AppSettings.instance.t('newChat'),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          style: const TextStyle(
                            fontFamily: KenDesign.sans,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: KenPressScale(
                    scale: 0.94,
                    child: IconButton(
                      onPressed: onProfile,
                      icon: ValueListenableBuilder<int>(
                        valueListenable:
                            SalonService.instance.textUnreadMessages,
                        builder: (context, textUnread, _) =>
                            ValueListenableBuilder<bool>(
                          valueListenable: SalonService.instance.vocalActive,
                          builder: (context, vocalActive, __) {
                            final label = badgeLabel(textUnread);
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                AnimatedSwitcher(
                                  duration: kenMotionDuration(context, 200),
                                  switchInCurve: Curves.easeOutBack,
                                  transitionBuilder: (child, animation) =>
                                      ScaleTransition(
                                          scale: animation, child: child),
                                  child: Icon(
                                    tab == 1
                                        ? Icons.person_rounded
                                        : Icons.person_outline,
                                    key: ValueKey('dock-profile-$tab'),
                                    size: 28,
                                    color: tab == 1 ? fg : inactive,
                                  ),
                                ),
                                if (label != null)
                                  Positioned(
                                    right: -11,
                                    top: -7,
                                    child: _badge(label),
                                  )
                                else if (vocalActive)
                                  Positioned(
                                    right: -3,
                                    top: -3,
                                    child: _dotBadge(),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeTab extends StatefulWidget {
  const _HomeTab({required this.dark});

  final bool dark;

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

/// Monte dousman (Motion): seksyon Akèy yo antre youn apre lòt.
class _HomeRise extends StatelessWidget {
  const _HomeRise({required this.index, required this.child});
  final int index;
  final Widget child;

  /// Animasyon tit yo jwe yon sèl fwa pa sesyon: retou sou Akèy la
  /// pa janm rejwe yo (santiman refresh la disparèt).
  static final Set<int> _played = {};

  @override
  Widget build(BuildContext context) {
    if (!kenMotionEnabled(context)) return child;
    if (_played.contains(index)) return child;
    _played.add(index);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 380 + index * 90),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

class _HomeTabState extends State<_HomeTab> {
  late final Stream<List<ConversationSummary>> _summariesStream =
      ChatService.instance.summariesStream();
  late final Stream<List<Map<String, dynamic>>> _contactsStream =
      AuthService.instance.contactsStream();
  bool _openingAdminChannel = false;

  /// Multi-seleksyon kache: null = mòd nòmal (Akèy 100% pwòp,
  /// okenn bouton anplis). Li parèt sèlman apati long-press sou
  /// yon chat → « Seleksyone ».
  Set<String>? _selected;

  /// Diskisyon vizib yo (pou « Tout seleksyone »), mete ajou nan
  /// builder lis la.
  List<ConversationSummary> _visibleSummaries = const [];

  /// Rapèl espas la: gwosè kopi lokal medya yo; kat la parèt
  /// sèlman si >= 220 Mo, epi × la fèmen l pou sesyon an.
  int _cacheBytes = 0;
  static bool _storageCardDismissed = false;

  @override
  void initState() {
    super.initState();
    // Vag 3 #5: chaje lis kof la pou chat kache yo pa parèt.
    VaultService.instance.load();
    _loadCacheBytes();
  }

  Future<void> _loadCacheBytes() async {
    final bytes = await kenCacheTotalBytes();
    if (mounted && bytes != _cacheBytes) {
      setState(() => _cacheBytes = bytes);
    }
  }

  void _toggleSelected(String conversationId) {
    setState(() {
      final selected = _selected ??= <String>{};
      if (!selected.remove(conversationId)) selected.add(conversationId);
    });
  }

  Future<void> _deleteSelected() async {
    final selected = _selected;
    if (selected == null || selected.isEmpty) return;
    final t = AppSettings.instance.t;
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('deleteDiscussion')),
        content: Text(
          t('deleteSelectedConfirm')
              .replaceAll('{n}', '${selected.length}'),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64545),
            ),
            child: Text(t('storageClear')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    // Efase pou itilizatè sa a sèlman (deleted_at sou sèvè a pa
    // kont), menm metòd ak opsyon efase yon sèl diskisyon an.
    var failed = false;
    for (final conversationId in selected.toList()) {
      try {
        await ChatService.instance.deleteConversationForMe(conversationId);
      } catch (_) {
        failed = true;
      }
    }
    if (!mounted) return;
    setState(() => _selected = null);
    if (failed) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('error'))));
    }
  }

  /// Ti kat rapèl espas la: sèlman lè kopi lokal yo >= 220 Mo,
  /// × fèmen l pou sesyon an, tape l louvri « Espas ak done ».
  Widget _storageCard(BuildContext context, bool dark, Color fg) {
    final t = AppSettings.instance.t;
    final show = !_storageCardDismissed &&
        shouldShowStorageReminder(_cacheBytes);
    return AnimatedSize(
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !show
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: dark ? const Color(0xFF1C1C20) : Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () async {
                    await safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => StoragePage(dark: dark),
                      ),
                    );
                    // Apre libere espas, kat la disparèt pou kont li.
                    _loadCacheBytes();
                  },
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 6, 11),
                    child: Row(
                      children: [
                        const Icon(Icons.storage_rounded,
                            size: 21, color: KenDesign.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                t('storageReminderTitle'),
                                style: TextStyle(
                                  fontFamily: KenDesign.sans,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: fg,
                                ),
                              ),
                              Text(
                                t('storageReminderText').replaceAll(
                                    '{size}', formatCacheSize(_cacheBytes)),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: dark
                                      ? const Color(0xFF9A9AA2)
                                      : const Color(0xFF8A8A93),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: kenTr4('Fermer', 'Fèmen', 'Close',
                              'Cerrar'),
                          onPressed: () => setState(
                              () => _storageCardDismissed = true),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 19,
                            color: dark
                                ? const Color(0xFF9A9AA2)
                                : const Color(0xFF8A8A93),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  /// Ba multi-seleksyon an: kontè · Tout seleksyone · Efase · ×.
  /// Li flote anlè tab bar la, li parèt sèlman nan mòd seleksyon.
  Widget _selectionBar(BuildContext context, bool dark) {
    final t = AppSettings.instance.t;
    final selected = _selected!;
    final padBottom = MediaQuery.paddingOf(context).bottom;
    final viewBottom = MediaQuery.viewPaddingOf(context).bottom;
    final double safeTabClear =
        padBottom > viewBottom + 96 ? padBottom : viewBottom + 96;
    return Positioned(
      left: 18,
      right: 18,
      bottom: safeTabClear + 12,
      child: KenGlass(
        dark: dark,
        borderRadius: BorderRadius.circular(28),
        child: SizedBox(
          height: 58,
          child: Row(
            children: [
              IconButton(
                onPressed: () => setState(() => _selected = null),
                icon: Icon(
                  Icons.close_rounded,
                  color: dark ? Colors.white : const Color(0xFF111114),
                ),
              ),
              Expanded(
                child: Text(
                  t('selectedCount').replaceAll('{n}', '${selected.length}'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: KenDesign.sans,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: dark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => setState(() {
                  _selected = _visibleSummaries
                      .map((s) => s.conversationId)
                      .toSet();
                }),
                child: Text(
                  t('selectAll'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: KenDesign.accent,
                  ),
                ),
              ),
              IconButton(
                onPressed: selected.isEmpty ? null : _deleteSelected,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: selected.isEmpty
                      ? (dark
                          ? const Color(0xFF6E6E76)
                          : const Color(0xFFB9B9C2))
                      : const Color(0xFFD64545),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Tit seksyon modèn, apa de lòt tèks yo: ti ba ble degrade
  // agòch, lèt byen klase, pwa fò.
  Widget _sectionTitle(String text, Color fg) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 4,
          height: 15,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [KenDesign.accent, KenDesign.accentEnd],
            ),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          text,
          style: KenDesign.title(size: 16, color: fg, weight: FontWeight.w700),
        ),
      ],
    );
  }

  // Akèy vid pwofesyonèl: kat byenvini modèn (gradient ble/vyolè,
  // menm stil ak lòt kat yo) olye gwo espas vid ak tèks fèb sou
  // fond la. Bouton an louvri menm paj NewChat ak + Démarrer la.
  Widget _emptyHomeCard(
    BuildContext context,
    bool dark,
    String Function(String) t,
  ) {
    return Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsets.only(top: 18),
        child: _HomeRise(
          index: 2,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: KenDesign.accentGradient,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: KenDesign.accent.withValues(alpha: 0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: const Icon(
                        Icons.forum_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t('homeWelcomeTitle'),
                            style: KenDesign.title(
                              size: 20,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t('homeWelcomeText'),
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.35,
                              color: Colors.white.withValues(alpha: 0.88),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => NewChatPage(dark: dark),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 12,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_rounded,
                            color: KenDesign.accent,
                            size: 20,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            t('newChat'),
                            style: const TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: KenDesign.accent,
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
        ),
      ),
    );
  }

  // Bouton rechèch la: sèk blan plat 42×42, ikòn nwa, menm liy
  // ak tit la ak Support la. Klik la pa chanje.
  Widget _searchButton(
    BuildContext context,
    bool dark,
    String Function(String) t,
  ) {
    return Tooltip(
      message: t('search'),
      child: GestureDetector(
        onTap: () => safePush(
          context,
          MaterialPageRoute<void>(builder: (_) => NewChatPage(dark: dark)),
        ),
        child: Container(
          width: 42,
          height: 42,
          decoration: const BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.search_rounded,
            size: 24,
            color: Colors.black,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    // Background Akèy la, epi kontak sove yo parèt la menm:
    // Akèy la se lis kontak/diskisyon an.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: kenSystemUiStyle(dark: dark),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AppBackground(
            bgKey: 'home',
            asset: 'assets/images/home_background.jpg',
            dark: dark,
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 2, 22, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Antèt la: « Ken Messenger », rechèch ak Support
                  // sou menm liy orizontal la, 2 sèk blan plat 42×42.
                  // Header flou dous sou wallpaper la (glass): brand
                  // serif la rete lizib sou nenpòt fond.
                  KenGlass(
                    dark: dark,
                    blur: 14,
                    borderRadius: BorderRadius.circular(24),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: RichText(
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              text: TextSpan(
                                style: KenDesign.title(size: 26, color: fg),
                                children: const [
                                  TextSpan(text: 'Ken '),
                                  TextSpan(
                                    text: 'Messenger',
                                    style: TextStyle(
                                      color: KenDesign.accent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _searchButton(context, dark, t),
                          const SizedBox(width: 8),
                          SupportButton(
                            dark: dark,
                            onTap: () => _openAdminChannel(context),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _HomeRise(index: 0, child: _sectionTitle(t('status'), fg)),
                  const SizedBox(height: 2),
                  StatusRow(dark: dark),
                  // Anons ofisyèl la ant Statut ak Discussions. Tit
                  // Discussions la monte pi pre Vous la, san espas
                  // initil ant yo.
                  StreamBuilder<AnnouncementBannerData>(
                    stream: AdminService.instance.announcementBannerStream(),
                    builder: (context, snap) {
                      final hasBanner = snap.data?.latest != null;
                      // Pa rezève espas avèg pandan banyè a poko konnen:
                      // rezèv 94 px la te fè Discussions desann lè app la
                      // fenk ouvè, apre l tonbe monte lè sèvè a reponn
                      // san banyè. San banyè, tit la rete dwat touswit;
                      // si banyè a rive, li antre dousman san sote.
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AnimatedSize(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            alignment: Alignment.topCenter,
                            child: hasBanner
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AnnouncementBanner(dark: dark),
                                      const SizedBox(height: 6),
                                    ],
                                  )
                                : const SizedBox.shrink(),
                          ),
                          _HomeRise(
                            index: 1,
                            child: _sectionTitle(t('chats'), fg),
                          ),
                          const SizedBox(height: 4),
                        ],
                      );
                    },
                  ),
                  // Envitasyon jwèt k ap tann yo: vizib nan akèy la
                  // tankou mesaj, menm si moun nan pa sou kontak la
                  // (Kendy 2026-12-26). Entrer/Refuser klè sou kat la.
                  StreamBuilder<List<GameSession>>(
                    stream: GameService.instance.pendingInvitesStream(),
                    builder: (context, snap) {
                      final invites = snap.data ?? const <GameSession>[];
                      if (invites.isEmpty) return const SizedBox.shrink();
                      return Column(
                        children: [
                          for (final invite in invites)
                            GameInviteCard(
                              key: ValueKey('game-invite-${invite.id}'),
                              session: invite,
                              dark: dark,
                            ),
                          const SizedBox(height: 6),
                        ],
                      );
                    },
                  ),
                  _storageCard(context, dark, fg),
                  Expanded(
                    child: ValueListenableBuilder<Set<String>>(
                      valueListenable: VaultService.instance.hiddenIds,
                      builder: (context, hidden, _) =>
                          ValueListenableBuilder<Set<String>>(
                        valueListenable: VaultService.instance.hiddenOtherIds,
                        builder: (context, hiddenOthers, _) =>
                            StreamBuilder<List<ConversationSummary>>(
                          stream: _summariesStream,
                          builder: (context, summarySnap) {
                            final allRaw = summarySnap.data ?? const [];
                            // Vag 3 #5: chat kache yo pa parèt nan lis
                            // nòmal la ni nan Archivées (kof la sèlman),
                            // epi hide/unhide la parèt touswit san
                            // tann yon nouvo emisyon summaries.
                            final all = allRaw
                                .where(
                                  (s) => !Vag3Logic.isHidden(
                                    conversationId: s.conversationId,
                                    otherId: s.otherId,
                                    hiddenIds: hidden,
                                    hiddenOtherIds: hiddenOthers,
                                  ),
                                )
                                .toList();
                            final summaries = all
                                .where((s) => !s.archived && !s.deleted)
                                .toList();
                            // Tri defansif: epingle anlè, apre
                            // lastMessageAt DESC (9h14 pa janm
                            // anba 9h10 san epinglaj).
                            sortSummaries(summaries);
                            _visibleSummaries = summaries;
                            final archived = all
                                .where((s) => s.archived && !s.deleted)
                                .toList();
                            return StreamBuilder<List<Map<String, dynamic>>>(
                              stream: _contactsStream,
                              builder: (context, contactSnap) {
                                final contacts = contactSnap.data ?? const [];
                                // #5: inChatIds soti nan allRaw (kache yo
                                // ladan l tou), sinon moun kache a ta
                                // reparèt anba kòm kontak san diskisyon.
                                final inChatIds =
                                    allRaw.map((s) => s.otherId).toSet();
                                final otherContacts = contacts
                                    .where(
                                      (c) =>
                                          !inChatIds
                                              .contains(c['profile_id']) &&
                                          !hiddenOthers
                                              .contains(c['profile_id']),
                                    )
                                    .toList();
                                if (!summarySnap.hasData) {
                                  // Kach la parèt enstantane; pandan premye
                                  // senkronizasyon an, pa montre splash vid la.
                                  return const SizedBox.shrink();
                                }
                                if (summaries.isEmpty &&
                                    archived.isEmpty &&
                                    otherContacts.isEmpty &&
                                    contactSnap.hasData &&
                                    ChatService.instance.summariesSynced) {
                                  return _emptyHomeCard(context, dark, t);
                                }
                                final archivedCount = archived.isEmpty ? 0 : 1;
                                // Fade dou 20 px anlè lis la, anba tit
                                // Discussions la: kat yo fonn dousman
                                // lè yo defile monte anba tit la.
                                return ListView.builder(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      bottom: 118,
                                    ),
                                    itemCount: archivedCount +
                                        summaries.length +
                                        otherContacts.length,
                                    itemBuilder: (context, index) {
                                      if (archivedCount == 1 && index == 0) {
                                        return _ArchivedTile(
                                          dark: dark,
                                          count: archived.length,
                                          onTap: _selected != null
                                              ? () {}
                                              : () => safePush(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) =>
                                                  _ArchivedPage(dark: dark),
                                            ),
                                          ),
                                        );
                                      }
                                      final i = index - archivedCount;
                                      if (i < summaries.length) {
                                        final summary = summaries[i];
                                        return KeyedSubtree(
                                          key: ValueKey(summary.conversationId),
                                          child: _summaryTile(context, summary),
                                        );
                                      }
                                      final c =
                                          otherContacts[i - summaries.length];
                                      return PersonTile(
                                        key: ValueKey(
                                            'contact-${c['contact_phone']}'),
                                        discussionRow: true,
                                        onTileTap: _selected != null
                                            ? () {}
                                            : () => openChat(
                                          context,
                                          dark: dark,
                                          name:
                                              (c['contact_name'] as String?) ??
                                                  '',
                                          phone:
                                              (c['contact_phone'] as String?) ??
                                                  '',
                                          photoUrl: c['photo_url'] as String?,
                                          otherId: c['profile_id'] as String?,
                                        ),
                                        dark: dark,
                                        name: (c['contact_name'] as String?) ??
                                            '',
                                        phone:
                                            (c['contact_phone'] as String?) ??
                                                '',
                                        photoUrl: c['photo_url'] as String?,
                                        calleeId: c['profile_id'] as String?,
                                        // Kontak san diskisyon: aksyon an anba
                                        // non an, pa nimewo a.
                                        subtitle: t('sendMessageAction'),
                                        isAdmin: c['is_admin'] == true,
                                      );
                                    },
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_selected != null) _selectionBar(context, dark),
        ],
      ),
    );
  }

  /// Peze anvlòp la: moun nòmal antre nan chan apa a pou ekri admin
  /// lan an tan reyèl (menm entèfas diskisyon an, tit/badj admin lan
  /// parèt); admin lan li menm antre nan panel diskisyon paralèl yo.
  Future<void> _openAdminChannel(BuildContext context) async {
    if (_openingAdminChannel) return;
    _openingAdminChannel = true;
    try {
      await _openAdminChannelOnce(context);
    } finally {
      _openingAdminChannel = false;
    }
  }

  Future<void> _openAdminChannelOnce(BuildContext context) async {
    final dark = widget.dark;
    await AdminService.instance.loadAdminIds();
    if (!context.mounted) return;
    if (AdminService.instance.iAmAdmin) {
      safePush(
        context,
        MaterialPageRoute<void>(builder: (_) => AdminPanelPage(dark: dark)),
      );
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
      if (profile == null) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(AppSettings.instance.t('error'))),
          );
        }
        return;
      }
      safePush(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(
            dark: dark,
            otherId: profile['id'].toString(),
            name: (profile['display_name'] ?? '').toString(),
            phone: (profile['phone'] ?? '').toString(),
            photoUrl: profile['photo_url']?.toString(),
            conversationId: convId,
            support: true,
          ),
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

  Widget _summaryTile(BuildContext context, ConversationSummary summary) {
    final dark = widget.dark;
    final selecting = _selected != null;
    final isSelected = _selected?.contains(summary.conversationId) ?? false;
    final tile = PersonTile(
      heroTag: 'ken-avatar-${summary.otherId}',
      discussionRow: true,
      dark: dark,
      name: summary.otherName,
      phone: summary.otherPhone,
      photoUrl: summary.otherPhotoUrl,
      calleeId: summary.otherId,
      subtitle: chatPreview(summary),
      subtitleDeleted: summary.lastMessage?.deletedForEveryone ?? false,
      subtitleMasked: summary.lastMessage != null &&
          ChatService.instance.summariesPreviewMasked,
      trailingTime: summary.lastMessage == null
          ? null
          : formatChatTime(summary.lastMessageAt),
      badgeCount: summary.unreadCount,
      // Coches sèlman si dènye mesaj la se pa mwen epi aperçu
      // a pa kache/siprime; done yo deja nan summary a
      // (senderId/deliveredAt/readAt), okenn rekèt anplis.
      tickState: summary.lastMessage != null &&
              summary.lastMessage!.senderId == ChatService.instance.myId &&
              !summary.lastMessage!.deletedForEveryone &&
              !ChatService.instance.summariesPreviewMasked
          ? tickState(summary.lastMessage!)
          : null,
      pinned: summary.pinned,
      auraId: summary.otherAuraId,
      isAdmin: summary.otherIsAdmin,
      onTileTap: selecting
          ? () => _toggleSelected(summary.conversationId)
          : () => safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ChatPage(
                    dark: dark,
                    otherId: summary.otherId,
                    name: summary.otherName,
                    phone: summary.otherPhone,
                    photoUrl: summary.otherPhotoUrl,
                  ),
                ),
              ),
      onTileLongPress: selecting
          ? () => _toggleSelected(summary.conversationId)
          : () => showDiscussionOptions(
                context,
                dark: dark,
                summary: summary,
                onSelect: () => setState(
                  () => _selected = {summary.conversationId},
                ),
              ),
    );
    if (!selecting) return tile;
    return Stack(
      children: [
        tile,
        Positioned(
          left: 8,
          top: 8,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: isSelected
                  ? KenDesign.accent
                  : (dark
                      ? const Color(0xFF2A2A30)
                      : Colors.white.withValues(alpha: 0.92)),
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected
                    ? KenDesign.accent
                    : (dark
                        ? const Color(0xFF4A4A52)
                        : const Color(0xFFC9C9D1)),
                width: 1.8,
              ),
            ),
            child: isSelected
                ? const Icon(Icons.check_rounded,
                    size: 16, color: Colors.white)
                : null,
          ),
        ),
      ],
    );
  }
}

/// Kòmansman dènye mesaj la nan lis la, jan modèl la.
String chatPreview(ConversationSummary summary) {
  final t = AppSettings.instance.t;
  final m = summary.lastMessage;
  // San mesaj: aksyon an, pa nimewo a (nimewo a pa yon aperçu).
  if (m == null) return t('sendMessageAction');
  if (m.deletedForEveryone) return t('messageDeleted');
  final prefix =
      m.senderId == ChatService.instance.myId ? '${t('you')} : ' : '';
  // Preview la montre emoji estanda a, pa janm token PUA a.
  final body = decodeKenEmojiTokens(m.body);
  return switch (m.kind) {
    'photo' => body.isEmpty ? '$prefix📷 ${t('photo')}' : '$prefix$body',
    'video' => body.isEmpty ? '$prefix🎥 ${t('video')}' : '$prefix$body',
    'voice' => '$prefix🎤 ${t('voiceMessage')}',
    'contact' =>
      '$prefix👤 ${decodeContactCard(m.body)?.name ?? t('contacts')}',
    'document' => '$prefix📄 $body',
    'location' => '$prefix${t('locationPreview')}',
    'live_location' => '$prefix${t('liveLocationPreview')}',
    'capsule' => '$prefix⏳ ${t('capsuleTitle')}',
    'scratch' || 'letter' || 'promise' || 'checklist' =>
      '$prefix${kenKindPreview(m.kind, m.body) ?? body}',
    'ephemeral' || 'ephemeral_change' =>
      '$prefix⏳ ${t('ephemeralTitle')}',
    'safe_checkin' => '$prefix🛡️ ${t('safeInProgress')}',
    'safe_alert' => '$prefix🚨 ${t('safeAlertTitle')}',
    'theme' => '$prefix🎨 ${t('themeChatTitle')}',
    'screenshot' => '$prefix${t('screenshotPreview')}',
    'missed_call' =>
      '$prefix📞 ${t(missedCallIsVideo(m.body) ? 'missedVideoCall' : 'missedCall')}',
    _ => '$prefix$body',
  };
}


/// Kat envitasyon jwèt nan akèy la: foto/silwèt, non anrejistre
/// oswa nimewo a sèlman (pa non piblik la), jwèt la, Entrer /
/// Refuser. Entrer aksepte epi louvri diskisyon an (banyè jwèt
/// la la); Refuser fèmen envitasyon an sou sèvè a.
class GameInviteCard extends StatefulWidget {
  const GameInviteCard({super.key, required this.session, required this.dark});

  final GameSession session;
  final bool dark;

  @override
  State<GameInviteCard> createState() => GameInviteCardState();
}

class GameInviteCardState extends State<GameInviteCard> {
  bool _busy = false;
  Map<String, dynamic>? _profile;

  String get _inviterId => widget.session.isInvited
      ? widget.session.inviterId
      : (widget.session.rematchRequestedBy ?? widget.session.inviterId);

  @override
  void initState() {
    super.initState();
    GameService.instance.inviterProfile(_inviterId).then((profile) {
      if (mounted) setState(() => _profile = profile);
    });
  }

  Future<void> _respond(bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (widget.session.isInvited) {
        await GameService.instance.respond(widget.session.id, accept);
      } else if (accept) {
        await GameService.instance.rematch(widget.session.id);
      } else {
        await GameService.instance.leave(widget.session.id);
      }
      if (!mounted || !accept) return;
      final phone = (_profile?['phone'] ?? '').toString();
      safePush(
        context,
        MaterialPageRoute<void>(
          builder: (_) => ChatPage(
            dark: widget.dark,
            otherId: _inviterId,
            name: AuthService.instance.resolveCachedDisplayName(
              phone: phone,
              profileId: _inviterId,
            ),
            phone: phone,
            photoUrl: _profile?['photo_url']?.toString(),
          ),
        ),
      );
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
    final t = AppSettings.instance.t;
    final dark = widget.dark;
    final phone = (_profile?['phone'] ?? '').toString();
    final name = phone.isEmpty
        ? 'Ken Messenger'
        : AuthService.instance.resolveCachedDisplayName(
            phone: phone,
            profileId: _inviterId,
          );
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B2430) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: KenDesign.accent.withValues(alpha: 0.45),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: KenDesign.accent.withValues(alpha: 0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          KenAvatar(
            radius: 24,
            photoUrl: _profile?['photo_url']?.toString(),
            dark: dark,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: dark ? Colors.white : const Color(0xFF111114),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '🎮 ${t('gameInvitesYou')} · ${widget.session.gameName}',
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13,
                    color: dark ? Colors.white70 : const Color(0xFF5B6472),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    FilledButton(
                      onPressed: _busy ? null : () => _respond(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: KenDesign.accent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(t('gameEnter')),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _busy ? null : () => _respond(false),
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            dark ? Colors.white : const Color(0xFF111114),
                        minimumSize: const Size(0, 40),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(t('gameRefuse')),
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

/// Ranje « Archivées » anlè lis la lè gen diskisyon achive.
class _ArchivedTile extends StatelessWidget {
  const _ArchivedTile({
    required this.dark,
    required this.count,
    required this.onTap,
  });

  final bool dark;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF1C1C20) : Colors.white,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: const BoxDecoration(
                gradient: KenDesign.accentGradient,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.archive_rounded,
                size: 26,
                color: Colors.white,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                t('archived'),
                style: KenDesign.title(size: 16, color: fg),
              ),
            ),
            Container(
              constraints: const BoxConstraints(minWidth: 23, minHeight: 23),
              padding: const EdgeInsets.symmetric(horizontal: 6),
              decoration: BoxDecoration(
                gradient: KenDesign.accentGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: KenDesign.accent.withValues(alpha: 0.45),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  '$count',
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
    );
  }
}

/// Paj diskisyon achive yo: peze youn louvri l, kenbe l dezachive l
/// (li repran plas li nan lis la) oswa efase l.
class _ArchivedPage extends StatefulWidget {
  const _ArchivedPage({required this.dark});

  final bool dark;

  @override
  State<_ArchivedPage> createState() => _ArchivedPageState();
}

class _ArchivedPageState extends State<_ArchivedPage> {
  late final Stream<List<ConversationSummary>> _summariesStream =
      ChatService.instance.summariesStream();

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final t = AppSettings.instance.t;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  IconButton(
                    onPressed: () => safePop(context),
                    icon: Icon(Icons.arrow_back_rounded, size: 26, color: fg),
                  ),
                  Expanded(
                    child: Text(
                      t('archived'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: ValueListenableBuilder<Set<String>>(
                  valueListenable: VaultService.instance.hiddenIds,
                  builder: (context, hidden, _) =>
                      ValueListenableBuilder<Set<String>>(
                    valueListenable: VaultService.instance.hiddenOtherIds,
                    builder: (context, hiddenOthers, _) =>
                        StreamBuilder<List<ConversationSummary>>(
                      stream: _summariesStream,
                      builder: (context, snapshot) {
                        if (!snapshot.hasData) {
                          return const SizedBox.shrink();
                        }
                        // #5: chat kache a pa parèt nan Archivées
                        // non plis (kof la sèlman).
                        final archived = (snapshot.data ?? const [])
                            .where(
                              (s) =>
                                  s.archived &&
                                  !s.deleted &&
                                  !Vag3Logic.isHidden(
                                    conversationId: s.conversationId,
                                    otherId: s.otherId,
                                    hiddenIds: hidden,
                                    hiddenOtherIds: hiddenOthers,
                                  ),
                            )
                            .toList();
                        if (archived.isEmpty) {
                          return Center(
                            child: Text(
                              t('emptyTitle'),
                              style: TextStyle(fontSize: 15, color: fg),
                            ),
                          );
                        }
                        return ListView.builder(
                          padding: const EdgeInsets.only(bottom: 24),
                          itemCount: archived.length,
                          itemBuilder: (context, index) {
                            final summary = archived[index];
                            return PersonTile(
                              key: ValueKey(summary.conversationId),
                              discussionRow: true,
                              dark: dark,
                              name: summary.otherName,
                              phone: summary.otherPhone,
                              photoUrl: summary.otherPhotoUrl,
                              calleeId: summary.otherId,
                              subtitle: chatPreview(summary),
                              subtitleDeleted:
                                  summary.lastMessage?.deletedForEveryone ??
                                      false,
                              subtitleMasked: summary.lastMessage != null &&
                                  ChatService.instance.summariesPreviewMasked,
                              trailingTime: summary.lastMessage == null
                                  ? null
                                  : formatChatTime(
                                      summary.lastMessage!.createdAt),
                              badgeCount: summary.unreadCount,
                              pinned: summary.pinned,
                              isAdmin: summary.otherIsAdmin,
                              onTileTap: () => safePush(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ChatPage(
                                    dark: dark,
                                    otherId: summary.otherId,
                                    name: summary.otherName,
                                    phone: summary.otherPhone,
                                    photoUrl: summary.otherPhotoUrl,
                                  ),
                                ),
                              ),
                              onTileLongPress: () => showDiscussionOptions(
                                context,
                                dark: dark,
                                summary: summary,
                              ),
                            );
                          },
                        );
                      },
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

/// Ti chan flou trè modèn lè w kenbe yon diskisyon: Enregistrer ce
/// contact (oswa Modifier le nom si l deja anrejistre) anlè, apre
/// Archiver/Désarchiver, Épingler/Désépingler, Supprimer la discussion.
/// Tout sou sèvè a, okenn demo, okenn local.
void showDiscussionOptions(
  BuildContext context, {
  required bool dark,
  required ConversationSummary summary,
  VoidCallback? onSelect,
}) {
  final t = AppSettings.instance.t;
  // otherName soti sou sèvè a: non anrejistre a si kontak la sove,
  // sinon nimewo a sèlman. Sa di nou si opsyon an se anrejistre
  // oswa modifye non an, san nou pa janm montre non piblik la.
  final savedName = AuthService.instance.savedContactNameFor(
    phone: summary.otherPhone,
    profileId: summary.otherId,
  );
  final hasSaved = (savedName != null && savedName.trim().isNotEmpty) ||
      (summary.otherName.trim().isNotEmpty &&
          summary.otherName.trim() != summary.otherPhone.trim());
  final savedDisplayName = (savedName != null && savedName.trim().isNotEmpty)
      ? savedName.trim()
      : summary.otherName.trim();
  safeShowGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'discussion-options',
    barrierColor: Colors.black.withValues(alpha: 0.18),
    transitionDuration: const Duration(milliseconds: 320),
    pageBuilder: (context, _, __) => const SizedBox.shrink(),
    transitionBuilder: (dialogContext, animation, _, __) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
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
                            // Multi-seleksyon kache: antre a se
                            // long-press sa a sèlman.
                            if (onSelect != null)
                              _SheetOption(
                                dark: dark,
                                icon: Icons.check_circle_outline_rounded,
                                title: t('selectAction'),
                                subtitle: summary.otherName,
                                onTap: () {
                                  if (!safePop(dialogContext)) return;
                                  onSelect();
                                },
                              ),
                            _SheetOption(
                              dark: dark,
                              icon: hasSaved
                                  ? Icons.edit_outlined
                                  : Icons.person_add_alt_1_outlined,
                              title: hasSaved
                                  ? t('editContactAction')
                                  : t('saveContactAction'),
                              subtitle: summary.otherName,
                              onTap: () {
                                if (!safePop(dialogContext)) return;
                                safePush(
                                  dialogContext,
                                  MaterialPageRoute<void>(
                                    builder: (_) => NewContactPage(
                                      dark: dark,
                                      initialPhone: summary.otherPhone,
                                      initialName:
                                          hasSaved ? savedDisplayName : null,
                                      popOnSave: true,
                                      editing: hasSaved,
                                    ),
                                  ),
                                );
                              },
                            ),
                            _SheetOption(
                              dark: dark,
                              icon: summary.archived
                                  ? Icons.unarchive_rounded
                                  : Icons.archive_rounded,
                              title: summary.archived
                                  ? t('unarchive')
                                  : t('archive'),
                              subtitle: summary.otherName,
                              onTap: () async {
                                if (!safePop(dialogContext)) return;
                                try {
                                  await ChatService.instance.setArchived(
                                    summary.conversationId,
                                    !summary.archived,
                                  );
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(t('error'))),
                                    );
                                  }
                                }
                              },
                            ),
                            _SheetOption(
                              dark: dark,
                              icon: summary.pinned
                                  ? Icons.push_pin_outlined
                                  : Icons.push_pin_rounded,
                              title: summary.pinned ? t('unpin') : t('pin'),
                              subtitle: summary.otherName,
                              onTap: () async {
                                if (!safePop(dialogContext)) return;
                                try {
                                  await ChatService.instance.setPinned(
                                    summary.conversationId,
                                    !summary.pinned,
                                  );
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(t('error'))),
                                    );
                                  }
                                }
                              },
                            ),
                            _SheetOption(
                              dark: dark,
                              icon: Icons.lock_rounded,
                              title: t('vaultHide'),
                              subtitle: summary.otherName,
                              onTap: () async {
                                if (!safePop(dialogContext)) return;
                                try {
                                  await VaultService.instance.hide(
                                    summary.conversationId,
                                    otherId: summary.otherId,
                                  );
                                  // #5: hide san PIN = kreye PIN
                                  // kof la otomatikman touswit apre,
                                  // sinon chat la kache san kadna.
                                  if (context.mounted &&
                                      !await VaultPin.isSet()) {
                                    if (context.mounted) {
                                      await showVaultCreatePinDialog(
                                        context,
                                        dark: dark,
                                      );
                                    }
                                  }
                                } catch (_) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text(t('error'))),
                                    );
                                  }
                                }
                              },
                            ),
                            _SheetOption(
                              dark: dark,
                              icon: Icons.delete_outline_rounded,
                              title: t('deleteDiscussion'),
                              subtitle: summary.otherName,
                              onTap: () async {
                                if (!safePop(dialogContext)) return;
                                final ok = await safeShowDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text(t('deleteDiscussion')),
                                    content: Text(t('deleteDiscussionConfirm')),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            safePop(context, false),
                                        child: Text(t('cancel')),
                                      ),
                                      FilledButton(
                                        onPressed: () => safePop(context, true),
                                        style: FilledButton.styleFrom(
                                          backgroundColor: const Color(
                                            0xFFD64545,
                                          ),
                                        ),
                                        child: Text(t('deleteDiscussion')),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  try {
                                    await ChatService.instance
                                        .deleteConversationForMe(
                                      summary.conversationId,
                                    );
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text(t('error'))),
                                      );
                                    }
                                  }
                                }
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
