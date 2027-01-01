import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:video_player/video_player.dart';

import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'call_models.dart';
import 'call_service.dart';
import 'call_tone_player.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'game_page.dart';
import 'game_service.dart';
import 'ken_avatar.dart';
import 'ken_log.dart';
import 'nav.dart';
import 'push_service.dart';
import 'skeleton.dart';
import 'contact_display.dart';
import 'status_page.dart' show StatusViewerPage;
import 'status_service.dart';
import 'voice_player_service.dart';
import 'phone_contacts_service.dart';
import 'r2_media_service.dart';
import 'live_location_service.dart';
import 'location_message.dart';
import 'location_picker_page.dart';
import 'camera_capture.dart';
import 'capsule_widgets.dart';
import 'gallery_save_service.dart';
import 'chat_theme_service.dart';
import 'emoji_3d.dart';
import 'emoji_burst.dart';
import 'emoji_panel.dart';
import 'ken_emoji_catalog.dart';
import 'streak_service.dart';
import 'vag3_widgets.dart';
import 'souvenir_page.dart';
import 'vag4_service.dart';
import 'vag4_widgets.dart';
import 'link_text.dart';
import 'screen_capture_service.dart';
import 'offline_media_cache.dart';
import 'ui_polish.dart';
import 'ken_features.dart';
import 'ken_motion.dart';

/// Diskisyon Ken Messenger, jan modèl la: bul nwa (tèks blan) pou pwòp
/// mesaj mwen, bul blan (tèks nwa) pou lòt moun lan, tik onèt,
/// chan ekriti modèn jan WhatsApp, tout sou sèvè a an tan reyèl.
const _blue = Color(0xFF2F7CF6);

class _Palette {
  const _Palette(this.dark);
  final bool dark;
  Color get bg => dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9);
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get bar => dark ? const Color(0xFF141417) : Colors.white;
  Color get field => dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);
  // Pwen 5 Kendy: bul konvèsasyon yo rete menm koulè nan toude
  // mòd yo; mòd sombre chanje sèlman fon yo.
  Color get otherBubble => Colors.white;
  Color get otherText => const Color(0xFF111114);
}

/// Revèy 12h ak « h »: 21:45 vin « 9h45 », 13:05 vin « 1h05 »,
/// 15:00 vin « 3h00 », minwi vin « 12h00 ». Pa janm 21h/24h.
String formatChatTime(DateTime time) {
  final h12 = time.hour % 12 == 0 ? 12 : time.hour % 12;
  final m = time.minute.toString().padLeft(2, '0');
  return '${h12}h$m';
}

/// Premye afichaj san net: mesaj kach yo + mesaj an atant yo
/// (revèy la), san doublon, nan lòd. Sa a se AFICHAJ sèlman:
/// chemen resepsyon an (realtime, refresh, aperçu) pa touche,
/// stream lan ranplase lis la lè sèvè a reponn.
List<ChatMessage> offlineInitialMessages(
  List<ChatMessage>? cached,
  List<ChatMessage> pending,
) {
  final byId = <String, ChatMessage>{
    for (final m in cached ?? const <ChatMessage>[]) m.id: m,
  };
  for (final m in pending) {
    byId[m.id] = m;
  }
  return byId.values.toList()..sort(compareChatMessages);
}

/// Done afichaj yo (stale-while-revalidate): mesaj kach yo rete
/// afiche, done stream/sèvè a fizyone pa id san doublon (vèsyon
/// sèvè a genyen pou menm id a). Yon erè/timeout/lis vid pa janm
/// ranplase kach la pa vid oswa bul gri: si stream lan vid epi
/// kach la gen mesaj, mesaj kach yo rete. [initial] re-kalkile
/// apati kach sèvis la chak evènman, kidonk yon mesaj siprime
/// (kach la mete ajou anvan stream lan emèt) pa reparèt.
List<ChatMessage>? offlineEffectiveMessages(
  List<ChatMessage>? streamData,
  List<ChatMessage> initial,
) {
  if (streamData == null) return initial.isEmpty ? null : initial;
  if (initial.isEmpty) return streamData;
  if (streamData.isEmpty) return initial;
  final byId = <String, ChatMessage>{for (final m in initial) m.id: m};
  for (final m in streamData) {
    byId[m.id] = m;
  }
  return byId.values.toList()..sort(compareChatMessages);
}

/// Bul gri skeleton yo sèlman pou yon diskisyon san okenn mesaj
/// kach, apre verifikasyon kach lokal la fini. Si kach la gen
/// mesaj, yo parèt enstantane; pandan kach disk la ap chaje
/// (initState, anvan rezo a), ekran an rete sou fon an san bul
/// gri — bul gri yo pa janm kouvri mesaj ki sere sou telefòn lan.
bool chatShowSkeleton({
  required bool loading,
  required bool cacheChecked,
  required bool hasCachedMessages,
  bool failed = false,
}) =>
    loading && cacheChecked && !hasCachedMessages && !failed;

class ChatPage extends StatefulWidget {
  const ChatPage({
    super.key,
    required this.dark,
    required this.otherId,
    required this.name,
    required this.phone,
    this.photoUrl,
    this.conversationId,
    this.support = false,
  });

  final bool dark;
  final String otherId;
  final String name;
  final String phone;
  final String? photoUrl;

  /// Diskisyon paralèl admin lan (chan anvlòp la): menm entèfas
  /// diskisyon an, men apa de diskisyon nòmal la, pa melanje.
  /// [conversationId] deja konnen lè admin lan reponn nan panel la.
  final String? conversationId;
  final bool support;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> with WidgetsBindingObserver {
  // Vag 2: eksplozyon emoji + gad mesaj deja wè yo.
  final EmojiBurstController _burst = EmojiBurstController();
  final Set<String> _burstSeenIds = <String>{};
  final Set<String> _burstSeenReactions = <String>{};
  bool _burstPrimed = false;
  Stream<ChatTheme>? _themeStream;
  String? _themeConvId;
  Stream<ConversationStreak?>? _streakStream;
  String? _streakConvId;
  OverlayEntry? _streak3Entry;
  Timer? _streak3Timer;
  String? _streak3CheckedKey;

  /// Selebrasyon 3 jou konsekitif: yon sèl fwa pa diskisyon
  /// (flag lokal `streak3_seen_<convId>`), reset si streak la
  /// retombe anba 3 pou l ka re-selebre pwochen fwa a.
  Future<void> _maybeCelebrateStreak3(String convId, int count) async {
    final key = '$convId:$count';
    if (_streak3CheckedKey == key) return;
    _streak3CheckedKey = key;
    final store = Streak3SeenStore.instance;
    if (Streak3Logic.shouldReset(count, await store.seen(convId))) {
      await store.setSeen(convId, false);
      return;
    }
    if (!Streak3Logic.shouldCelebrate(count, await store.seen(convId))) {
      return;
    }
    await store.setSeen(convId, true);
    if (!mounted) return;
    _streak3Entry?.remove();
    final entry = OverlayEntry(
      builder: (_) => const IgnorePointer(child: Streak3Celebration()),
    );
    _streak3Entry = entry;
    Overlay.of(context).insert(entry);
    _streak3Timer?.cancel();
    _streak3Timer = Timer(const Duration(milliseconds: 2600), () {
      entry.remove();
      if (_streak3Entry == entry) _streak3Entry = null;
    });
  }

  Stream<ChatTheme> _themeFor(String convId) {
    if (_themeConvId != convId) {
      _themeConvId = convId;
      _themeStream = ChatThemeService.instance.themeStream(convId);
    }
    return _themeStream!;
  }

  Stream<ConversationStreak?> _streakFor(String convId) {
    if (_streakConvId != convId) {
      _streakConvId = convId;
      _streakStream = StreakService.instance.stream(convId);
    }
    return _streakStream!;
  }

  void _openSouvenir() {
    final convId = _conversationId;
    if (convId == null) return;
    safePush(
      context,
      MaterialPageRoute<void>(
        builder: (_) => SouvenirPage(
          conversationId: convId,
          otherName: _displayName,
          otherPhotoUrl: _otherPhotoUrl ?? widget.photoUrl,
        ),
      ),
    );
  }

  // Chan mesaj la: token Ken Emoji yo parèt an 3D anndan l
  // (pa ▯ sou telefòn san glyph la); voye/brouillon dekode yo.
  final _composer = KenEmojiTextEditingController();
  final _composerFocusNode = FocusNode();
  bool _supportCardDismissed = false;
  final _scroll = ScrollController();
  String? _conversationId;
  Stream<List<ChatMessage>>? _messagesStream;
  Stream<GameSession?>? _gameStream;
  String? _gameStreamConvId;
  ChatPresence? _presence;
  Timer? _typingTimer;
  ChatMessage? _replyTo;
  bool _hasText = false;
  // Brouillon: tèks kòmanse ekri a rete nan chan an lè moun lan
  // soti nan diskisyon an / ale Akèy / kite APK a epi li retounen.
  bool _draftRestored = false;
  bool _loading = true;
  // Kach lokal la (pa user_id + conversation_id) fin verifye:
  // anvan sa, pa gen bul gri — mesaj kach yo parèt touswit apre,
  // skeleton an sèlman si kach la vid vre (nouvo diskisyon).
  bool _cacheChecked = false;
  bool _failed = false;
  String _wallpaper = 'default';
  bool _blockedByMe = false;
  bool _clearChatBusy = false;
  // Pwen 15: bul gri skeleton yo pa janm rete pou tout tan.
  // Si ni kach ni stream/sèvè pa bay mesaj apre delè a, ekran
  // dous san net la parèt ak Réessayer olye shimmer enfini an.
  Timer? _skeletonTimer;
  bool _messagesArrived = false;
  bool _hasLock = false;
  bool _unlocked = true;
  String? _lastBottomMessageId;
  bool _didInitialScroll = false;
  // Pwen 1 Kendy: ankraj inisyal la kenbe lis la anba nèt pandan
  // premye afichaj la, jous wotè bul yo stab; manyen moun lan
  // kanpe l touswit.
  bool _anchorActive = false;
  bool _anchorCancelled = false;
  bool _markingRead = false;
  bool _bannerDismissed = false;
  bool _openingGames = false;
  // Stream prezans lan kreye yon sèl fwa, pa chak build.
  late final Stream<Set<String>> _onlineStream =
      ChatService.instance.onlineStream;
  bool _pickingMedia = false;
  // Pwen 6: rechèch anndan mesaj yo.
  bool _searching = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';
  // Pwen 9: wè-yon-sèl-fwa aktive pou pwochen medya a.
  String? _otherPublicName;
  String? _otherPhotoUrl;
  bool _otherHideOnline = false;
  Stream<({bool typing, bool recording})>? _presenceStream;
  StreamSubscription<({String messageId, String emoji})>? _bounceSub;

  void _listenEmojiBounce() {
    _bounceSub?.cancel();
    _bounceSub = _presence?.emojiBounceStream.listen((event) {
      EmojiBounceBus.instance.bounce(event.messageId);
      _burst.burst(event.emoji);
    });
  }

  bool _loadingOlder = false;
  // Ekip A: Moments Or (halo dò A+B), flash sote Chronologie/
  // Moments Or, kle sib sote a.
  Set<String> _goldenIds = const {};
  StreamSubscription<Set<String>>? _goldenSub;
  String? _goldenConvId;
  String? _flashMessageId;
  Timer? _flashTimer;
  String? _jumpTargetId;
  final GlobalKey _jumpKey = GlobalKey();
  bool _jumping = false;

  void _ensureGoldenSub(String convId) {
    if (_goldenConvId == convId) return;
    _goldenConvId = convId;
    _goldenSub?.cancel();
    _goldenSub = KenFeatures.instance.goldenStream(convId).listen(
      (ids) {
        if (mounted) setState(() => _goldenIds = ids);
      },
      onError: (_) {},
    );
  }

  String _previewOf(ChatMessage m) {
    final kindPreview = kenKindPreview(m.kind, m.body);
    if (kindPreview != null) return kindPreview;
    final body = m.body.trim();
    return switch (m.kind) {
      'photo' => body.isEmpty ? '📷 Photo' : '📷 $body',
      'video' => body.isEmpty ? '🎥 Vidéo' : '🎥 $body',
      'voice' => '🎤 Message vocal',
      _ => body.length > 90 ? '${body.substring(0, 90)}…' : body,
    };
  }

  /// Sote sou yon mesaj (Moments Or / Chronologie): chaje paj
  /// ansyen yo jous mesaj la la, scroll, flash dò.
  Future<void> _jumpToMessage(String messageId) async {
    final convId = _conversationId;
    if (convId == null || _jumping) return;
    _jumping = true;
    _loadingOlder = true;
    try {
      if (_searching) {
        setState(() {
          _searching = false;
          _searchQuery = '';
          _searchController.clear();
        });
      }
      var guard = 0;
      while (!_lastMessages.any((m) => m.id == messageId) &&
          ChatService.instance.hasMoreOlder(convId) &&
          guard++ < 60) {
        final more = await ChatService.instance.loadOlderMessages(convId);
        await Future<void>.delayed(const Duration(milliseconds: 90));
        if (!mounted) return;
        if (!more && !_lastMessages.any((m) => m.id == messageId)) {
          break;
        }
      }
      if (!mounted) return;
      if (!_lastMessages.any((m) => m.id == messageId)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(kenTr4('Message introuvable dans l’historique', 'Mesaj la pa jwenn nan istorik la', 'Message not found in history', 'Mensaje no encontrado en el historial'))),
        );
        return;
      }
      await _scrollToMessage(messageId);
    } finally {
      _jumping = false;
      _loadingOlder = false;
    }
  }

  /// Sote sou dat la (null = 1er message): premye mesaj ki
  /// nan/apre dat la, apre chaje istwa a jous la.
  Future<void> _jumpToDate(DateTime? date) async {
    final convId = _conversationId;
    if (convId == null || _jumping) return;
    _jumping = true;
    _loadingOlder = true;
    try {
      if (_searching) {
        setState(() {
          _searching = false;
          _searchQuery = '';
          _searchController.clear();
        });
      }
      var guard = 0;
      bool needOlder() {
        if (_lastMessages.isEmpty) return false;
        if (date == null) return true;
        return _lastMessages.first.createdAt.isAfter(date);
      }

      while (needOlder() &&
          ChatService.instance.hasMoreOlder(convId) &&
          guard++ < 60) {
        final more = await ChatService.instance.loadOlderMessages(convId);
        await Future<void>.delayed(const Duration(milliseconds: 90));
        if (!mounted) return;
        if (!more) break;
      }
      if (!mounted || _lastMessages.isEmpty) return;
      final target = date == null
          ? _lastMessages.first
          : _lastMessages.firstWhere(
              (m) => !m.createdAt.isBefore(date),
              orElse: () => _lastMessages.first,
            );
      await _scrollToMessage(target.id);
    } finally {
      _jumping = false;
      _loadingOlder = false;
    }
  }

  Future<void> _scrollToMessage(String messageId) async {
    setState(() {
      _jumpTargetId = messageId;
      _flashMessageId = messageId;
    });
    _flashTimer?.cancel();
    _flashTimer = Timer(const Duration(milliseconds: 2400), () {
      if (mounted) setState(() => _flashMessageId = null);
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scroll.hasClients) return;
    final index = _lastMessages.indexWhere((m) => m.id == messageId);
    if (index < 0) return;
    final pos = _scroll.position;
    if (_lastMessages.length > 1) {
      final fraction = index / (_lastMessages.length - 1);
      _scroll.jumpTo((pos.maxScrollExtent * fraction)
          .clamp(pos.minScrollExtent, pos.maxScrollExtent));
    }
    // Lis parese a: avanse pa fenèt jous sib la bati, apre
    // ensureVisible santre l.
    for (var attempt = 0; attempt < 14; attempt++) {
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || !_scroll.hasClients) return;
      final ctx = _jumpKey.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          alignment: 0.35,
          duration: kenAnimationsDisabled(context)
              ? Duration.zero
              : const Duration(milliseconds: 350),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      final p2 = _scroll.position;
      final fraction =
          _lastMessages.length > 1 ? index / (_lastMessages.length - 1) : 0.0;
      final currentFraction =
          p2.maxScrollExtent == 0 ? 0.0 : p2.pixels / p2.maxScrollExtent;
      final step = p2.viewportDimension * 0.85;
      _scroll.jumpTo((p2.pixels + (fraction >= currentFraction ? step : -step))
          .clamp(p2.minScrollExtent, p2.maxScrollExtent));
    }
  }

  bool _lockVerified = false;
  final Set<String> _reactionBusy = {};
  // Pwen 7 Kendy: seleksyon plizyè mesaj pou siprime.
  final Set<String> _selectedIds = {};
  List<ChatMessage> _lastMessages = const [];

  // Pwen 2: kaptire ekran 1-1 (Android 14+), debounce 5 segond.
  StreamSubscription<void>? _screenshotSub;
  StreamSubscription<String>? _sharedWallpaperSub;

  /// Stream fond pataje a deja bay yon valè nan sesyon paj sa a:
  /// rezilta chatOpenSettings la (snapshot pi ansyen posib) pa
  /// dwe ekri sou li an dènye.
  bool _sharedWallpaperReceived = false;
  final ScreenshotDebouncer _screenshotDebouncer = ScreenshotDebouncer();

  void _onScreenshotCaptured() {
    if (!mounted) return;
    final convId = _conversationId;
    final allowed = shouldSendScreenshotAlert(
      support: widget.support,
      unlocked: _unlocked,
      loading: _loading,
      failed: _failed,
      routeCurrent: ModalRoute.of(context)?.isCurrent ?? false,
      resumed:
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed,
      conversationId: convId,
      blockedByMe: _blockedByMe,
    );
    if (!allowed || convId == null) return;
    if (!_screenshotDebouncer.accept(DateTime.now())) return;
    unawaited(ScreenCaptureService.instance.sendScreenshotAlert(convId));
  }

  bool get _selecting => _selectedIds.isNotEmpty;

  void _toggleSelected(ChatMessage message) {
    // Pil sistèm kaptire a pa seleksyone, pa siprime.
    if (message.kind == screenshotMessageKind) return;
    setState(() {
      if (!_selectedIds.remove(message.id)) {
        _selectedIds.add(message.id);
      }
    });
  }

  Future<void> _deleteSelected({required bool forEveryone}) async {
    final selected =
        _lastMessages.where((m) => _selectedIds.contains(m.id)).toList();
    if (selected.isEmpty) return;
    setState(() => _selectedIds.clear());
    try {
      if (forEveryone) {
        await ChatService.instance.deleteManyForEveryone(selected);
      } else {
        await ChatService.instance.deleteManyForMe(selected);
      }
    } catch (_) {
      _showError();
    }
  }

  void _showDeleteSelectedSheet() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    final selected =
        _lastMessages.where((m) => _selectedIds.contains(m.id)).toList();
    // Pou tout moun: sèlman pwòp mesaj mwen ki poko siprime yo.
    final canEveryone = selected.isNotEmpty &&
        selected.every((m) => m.isMine(_myId) && !m.deletedForEveryone);
    safeShowModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            decoration: BoxDecoration(
              color: p.bar,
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
                  dark: widget.dark,
                  icon: Icons.delete_outline_rounded,
                  color: const Color(0xFFEF4444),
                  title: t('deleteForMe'),
                  onTap: () {
                    if (!safePop(sheetContext)) return;
                    _deleteSelected(forEveryone: false);
                  },
                ),
                if (canEveryone)
                  _SheetOption(
                    dark: widget.dark,
                    icon: Icons.delete_forever_rounded,
                    color: const Color(0xFFEF4444),
                    title: t('deleteForEveryone'),
                    onTap: () async {
                      if (!safePop(sheetContext)) return;
                      final confirmed = await safeShowDialog<bool>(
                        context: context,
                        builder: (dialogContext) => AlertDialog(
                          title: Text(t('deleteForEveryone')),
                          content: Text(t('deleteMessageConfirm')),
                          actions: [
                            TextButton(
                              onPressed: () => safePop(dialogContext, false),
                              child: Text(t('no')),
                            ),
                            TextButton(
                              onPressed: () => safePop(dialogContext, true),
                              child: Text(t('yes')),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await _deleteSelected(forEveryone: true);
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String get _myId => ChatService.instance.myId ?? '';

  /// Kle brouillon an: diskisyon nòmal la pa lòt moun lan (stab
  /// menm anvan conversationId a konnen), chan admin lan apa.
  String get _draftKey => widget.support
      ? 'support:${widget.conversationId ?? widget.otherId}'
      : 'other:${widget.otherId}';

  /// Remete brouillon sove a nan chan an, yon sèl fwa, sèlman si
  /// moun lan poko kòmanse ekri anyen (pa janm ekraze tèks li).
  void _restoreDraft() {
    if (_draftRestored) return;
    final draft = ChatService.instance.draftFor(_draftKey);
    if (draft == null) return;
    _draftRestored = true;
    if (_composer.text.isNotEmpty) return;
    _composer.text = encodeKenEmojiTokens(draft);
    _hasText = draft.trim().isNotEmpty;
    _composer.selection = TextSelection.fromPosition(
      TextPosition(offset: _composer.text.length),
    );
  }

  void _onContactsChanged() {
    if (mounted) setState(() {});
  }

  /// Foto/non piblik lòt moun lan chanje an dirèk: diskisyon
  /// louvri a mete ajou enstantaneman, san refresh.
  void _onProfileUpdated() {
    final row = AuthService.instance.profileUpdateNotifier.value;
    if (row == null || row['id']?.toString() != widget.otherId) return;
    if (!mounted) return;
    setState(() {
      _otherPhotoUrl = row['photo_url']?.toString() ?? _otherPhotoUrl;
      _otherPublicName = row['display_name']?.toString() ?? _otherPublicName;
    });
  }

  String get _displayName {
    final saved = AuthService.instance.savedContactNameFor(
      phone: widget.phone,
      profileId: widget.otherId,
    );
    if (saved != null && saved.trim().isNotEmpty) return saved.trim();
    // Chan admin lan: non admin lan parèt ak badj + tit li, se idantite
    // ofisyèl li, pa yon kontak prive.
    if (widget.support && widget.name.trim().isNotEmpty) {
      return widget.name.trim();
    }
    if (widget.phone.trim().isNotEmpty) return widget.phone.trim();
    return widget.name;
  }

  @override
  void initState() {
    super.initState();
    AuthService.instance.contactNamesNotifier.addListener(_onContactsChanged);
    AuthService.instance.profileUpdateNotifier.addListener(_onProfileUpdated);
    unawaited(AuthService.instance.loadContactNamesByPhone());
    // Brouillon an parèt touswit si kach la deja chaje (demaraj
    // app la pre-chaje l); sinon _open() remete l apre chajman an.
    _restoreDraft();
    _composer.addListener(_onComposerChanged);
    _scroll.addListener(_onScroll);
    WidgetsBinding.instance.addObserver(this);
    if (!widget.support) {
      _screenshotSub = ScreenCaptureService.instance.events.listen(
        (_) => _onScreenshotCaptured(),
        onError: (_) {},
      );
    }
    AdminService.instance.loadAdminIds();
    // Kach la deja an memwa (pre-chaje demaraj la): verifikasyon
    // lokal la fini depi initState, mesaj yo parèt enstantane
    // anvan nenpòt apèl rezo nan _open().
    _cacheChecked = ChatService.instance.cacheLoaded;
    if (widget.support && widget.conversationId != null) {
      // Chan admin lan pa gen kadna: mesaj yo parèt touswit.
      _conversationId = widget.conversationId;
      PushService.pushActiveConversation(_conversationId);
      _messagesStream = ChatService.instance.messagesStream(
        widget.conversationId!,
      );
      _hasLock = false;
      _unlocked = true;
      _lockVerified = true;
      _loading = false;
    }
    final cachedConvId = widget.support
        ? null
        : ChatService.instance.cachedConversationId(widget.otherId);
    if (cachedConvId != null) {
      // Fond la, enfòmasyon yo ak mesaj yo apati kach la touswit
      // si kach la konnen pa gen kadna; verifikasyon sèvè a fèt
      // an background nan _open().
      _conversationId = cachedConvId;
      PushService.pushActiveConversation(cachedConvId);
      _messagesStream = ChatService.instance.messagesStream(cachedConvId);
      _wallpaper =
          ChatService.instance.cachedWallpaper(cachedConvId) ?? 'default';
      _blockedByMe =
          ChatService.instance.cachedBlocked(widget.otherId) ?? false;
      _bannerDismissed =
          ChatService.instance.cachedBannerDismissed(cachedConvId) ?? false;
      final cachedLock = ChatService.instance.cachedHasLock(cachedConvId);
      _hasLock = cachedLock ?? false;
      // Kach la konnen diskisyon an pa gen kadna: mesaj yo parèt
      // ENSTANTANE, verifikasyon sèvè a kontinye an background
      // nan _open() (si kadna a te mete sou yon lòt telefòn,
      // ekran kadna a pran plas la touswit). Kach di gen kadna
      // oswa li pa konnen: nou tann verifikasyon an, pa gen flash.
      _unlocked = cachedLock == false;
      _loading = cachedLock != false;
    }
    _open();
    _armSkeletonTimeout();
  }

  void _armSkeletonTimeout() {
    _skeletonTimer?.cancel();
    _skeletonTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted || _messagesArrived) return;
      final convId = _conversationId;
      final hasCached = convId != null &&
          offlineInitialMessages(
            ChatService.instance.cachedMessages(convId),
            ChatService.instance.pendingFor(convId),
          ).isNotEmpty;
      if (hasCached) return;
      logError('chatSkeletonTimeout',
          StateError('no cache, no stream data after 10s conv=$convId'));
      setState(() {
        _loading = false;
        _failed = true;
      });
    });
  }

  Future<void> _open() async {
    try {
      // Kach la anvan sèvè a: si li poko chaje lè paj la louvri,
      // diskisyon an parèt apati kach la touswit menm san net,
      // san ekran erè (jan WhatsApp). Sèvè a verifye apre.
      await ChatService.instance.ensureCacheLoaded();
      if (!mounted) return;
      _cacheChecked = true;
      _restoreDraft();
      if (_conversationId != null &&
          !widget.support &&
          !_lockVerified &&
          _loading &&
          ChatService.instance.cachedHasLock(_conversationId!) != true) {
        // Diskisyon an te konnen depi initState men eta kadna a
        // pa t nan kach la: san koreksyon sa a, bul gri yo te
        // rete jous repons sèvè hasLock la (15 segond timeout
        // san net) malgre mesaj kach yo te la. Menm règ ak chemen
        // kach disk la anba a: mesaj yo parèt touswit, verifikasyon
        // sèvè a kontinye an background epi li ka re-kadnase.
        _unlocked = true;
        _loading = false;
        _failed = false;
      }
      if (mounted) setState(() {});
      if (_conversationId == null && !widget.support) {
        final cachedConvId =
            ChatService.instance.cachedConversationId(widget.otherId);
        if (cachedConvId != null) {
          _conversationId = cachedConvId;
          PushService.pushActiveConversation(cachedConvId);
          _messagesStream = ChatService.instance.messagesStream(cachedConvId);
          _wallpaper =
              ChatService.instance.cachedWallpaper(cachedConvId) ?? 'default';
          _blockedByMe =
              ChatService.instance.cachedBlocked(widget.otherId) ?? false;
          _bannerDismissed =
              ChatService.instance.cachedBannerDismissed(cachedConvId) ?? false;
          final cachedLock = ChatService.instance.cachedHasLock(cachedConvId);
          _hasLock = cachedLock ?? false;
          if (cachedLock != true) {
            // Pa gen kadna konnen: mesaj kach yo parèt touswit,
            // verifikasyon sèvè a kontinye anba a.
            _unlocked = true;
            _loading = false;
            _failed = false;
          }
          if (mounted) setState(() {});
        }
      }
      final convId = _conversationId ??
          (widget.support
              ? await AdminService.instance.supportConversationId()
              : await ChatService.instance.conversationWith(widget.otherId));
      if (!mounted) return;
      _conversationId = convId;
      PushService.pushActiveConversation(convId);
      _messagesStream ??= ChatService.instance.messagesStream(convId);
      // Fond pataje a an tan reyèl (tankou tèm nan): si lòt
      // moun lan chanje l, li chanje isit la touswit. Si tab
      // sèvè a poko la, stream lan rete an silans.
      _sharedWallpaperSub ??=
          ChatService.instance.sharedWallpaperStream(convId).listen((value) {
        _sharedWallpaperReceived = true;
        if (mounted && value != _wallpaper) {
          setState(() => _wallpaper = value);
        }
      });

      // Kadna a verifye AN PREMYE sou sèvè a (erè = eta enkoni, pa
      // « pa gen kadna »), pandan paramèt yo + pwofil la chaje an
      // paralèl an background: mesaj yo parèt pi vit posib san
      // janm flache anvan kadna a. Yon sèl apèl hasLock la pataje
      // ak chatOpenSettings la.
      final lockFuture = widget.support
          ? Future<bool>.value(false)
          : ChatService.instance.hasLock(convId);
      final settingsFuture = ChatService.instance
          .chatOpenSettings(convId, widget.otherId, hasLockFuture: lockFuture)
          .then<Object?>((v) => v, onError: (_) => null);
      final profileFuture = AuthService.instance
          .findProfileByPhone(widget.phone)
          .catchError((_) => null);
      final hasLock = await lockFuture;
      if (!mounted) return;
      _lockVerified = true;
      setState(() {
        _hasLock = hasLock;
        _unlocked = !hasLock;
        _loading = false;
        _failed = false;
      });
      if (!hasLock) {
        unawaited(ChatService.instance.markRead(convId));
      }
      if (_presence == null) {
        _presence = ChatPresence(convId)..start(_myId);
        _presenceStream = _presence!.stream;
        _listenEmojiBounce();
      }
      final results = await Future.wait<dynamic>([
        settingsFuture,
        profileFuture,
      ]);
      if (!mounted) return;
      final settings = results[0] as ({
        String wallpaper,
        bool blocked,
        bool hasLock,
        bool bannerDismissed,
      })?;
      final otherProfile = results[1] as Map<String, dynamic>?;
      setState(() {
        if (settings != null) {
          // Stream pataje a deja pale: valè tan reyèl li a
          // genyen, snapshot settings la pa ekri sou li.
          if (!_sharedWallpaperReceived) {
            _wallpaper = settings.wallpaper;
          }
          // Chan admin lan: pa gen blokaj pèsonèl, pa gen banyè.
          _blockedByMe = widget.support ? false : settings.blocked;
          _bannerDismissed = widget.support ? true : settings.bannerDismissed;
        }
        _otherPublicName = otherProfile?['display_name']?.toString();
        // Pwen 8: foto pwofil la swiv règ vi prive lòt moun lan.
        final photoRule =
            otherProfile?['privacy_photo']?.toString() ?? 'everyone';
        final savedName = AuthService.instance.savedContactNameFor(
          phone: widget.phone,
          profileId: widget.otherId,
        );
        final photoVisible = photoRule == 'everyone' ||
            (photoRule == 'contacts' &&
                savedName != null &&
                savedName.trim().isNotEmpty);
        _otherPhotoUrl =
            photoVisible ? (otherProfile?['photo_url']?.toString()) : null;
        _otherHideOnline = otherProfile?['privacy_hide_online'] == true;
      });
    } catch (e) {
      // Tras la rete: kòz reyèl la (RPC kadna, timeout, sèvè)
      // pa janm vale an silans.
      logError('chatOpen', e);
      if (!mounted) return;
      // San net: si diskisyon an konnen nan kach la, mesaj yo
      // rete afiche apati kach la, san ekran erè; voye a rete an
      // atant epi li pati lè net la retounen. Ekran kadna a
      // sèlman si kach la di gen kadna. Erè ak re-esè sèlman si
      // okenn diskisyon pa konnen ditou.
      setState(() {
        _loading = false;
        if (!_lockVerified && _hasLock && _conversationId != null) {
          _unlocked = false;
          _failed = false;
        } else if (_conversationId != null) {
          _unlocked = true;
          _failed = false;
          _messagesStream ??=
              ChatService.instance.messagesStream(_conversationId!);
          if (_presence == null) {
            _presence = ChatPresence(_conversationId!)..start(_myId);
            _presenceStream = _presence!.stream;
            _listenEmojiBounce();
          }
        } else if (!_lockVerified) {
          _failed = true;
        }
      });
    }
  }

  @override
  void dispose() {
    _skeletonTimer?.cancel();
    _screenshotSub?.cancel();
    _sharedWallpaperSub?.cancel();
    _streak3Timer?.cancel();
    _streak3Entry?.remove();
    _streak3Entry = null;
    // Dènye eta brouillon an sove touswit anvan paj la fèmen:
    // retounen nan diskisyon an remete tèks la nan chan an.
    ChatService.instance.saveDraft(_draftKey, _composer.plainText);
    ChatService.instance.flushDrafts();
    PushService.removeActiveConversation(_conversationId);
    AuthService.instance.contactNamesNotifier.removeListener(
      _onContactsChanged,
    );
    AuthService.instance.profileUpdateNotifier
        .removeListener(_onProfileUpdated);
    _typingTimer?.cancel();
    _composerFocusNode.dispose();
    _goldenSub?.cancel();
    _flashTimer?.cancel();
    _scroll.removeListener(_onScroll);
    _bounceSub?.cancel();
    _presence?.setTyping(_myId, false);
    _presence?.setRecording(_myId, false);
    _presence?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _composer.dispose();
    _searchController.dispose();
    if (VoicePlayerService.instance.openConversationId.value ==
        _conversationId) {
      VoicePlayerService.instance.openConversationId.value = null;
    }
    _scroll.dispose();
    super.dispose();
  }

  /// Defile monte pre anlè a: chaje 60 mesaj pi ansyen yo,
  /// kenbe pozisyon defile a (pa gen sote).
  void _onScroll() {
    final convId = _conversationId;
    if (convId == null || _loadingOlder || !_scroll.hasClients) return;
    if (_scroll.position.pixels > 240) return;
    if (!ChatService.instance.hasMoreOlder(convId)) return;
    _loadingOlder = true;
    final beforeExtent = _scroll.position.maxScrollExtent;
    final beforePixels = _scroll.position.pixels;
    ChatService.instance.loadOlderMessages(convId).whenComplete(() {
      _loadingOlder = false;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_scroll.hasClients) return;
        final delta = _scroll.position.maxScrollExtent - beforeExtent;
        if (delta > 0) {
          _scroll.jumpTo(beforePixels + delta);
        }
      });
    });
  }

  bool get _nearBottom {
    if (!_scroll.hasClients) return true;
    final pos = _scroll.position;
    return pos.maxScrollExtent - pos.pixels < 320;
  }

  /// Klavye a louvri/fèmen: lis la retresi, dènye mesaj la rete
  /// vizib si moun lan te pre anba a (mesaj yo monte anlè).
  @override
  void didChangeMetrics() {
    if (_nearBottom) _scrollToBottom(animate: false);
  }

  void _onComposerChanged() {
    // Chak chanjman sove brouillon an (voye mesaj la vide chan an,
    // brouillon an efase pou kont li; echèk voye remete tèks la,
    // brouillon an retounen tou).
    ChatService.instance.saveDraft(_draftKey, _composer.plainText);
    final hasText = _composer.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
    // Chan an grandi (jous 4 liy): mesaj yo monte anlè, dènye
    // mesaj la rete vizib pandan ekri a, san flash. Si moun lan
    // ap li ansyen mesaj anlè, nou pa deplase l.
    if (_nearBottom) _scrollToBottom(animate: false);
    _presence?.setTyping(_myId, hasText);
    _typingTimer?.cancel();
    if (hasText) {
      _typingTimer = Timer(const Duration(seconds: 2), () {
        _presence?.setTyping(_myId, false);
      });
    }
  }

  void _scrollToBottom({bool animate = true, bool anchor = false}) {
    if (anchor) {
      _anchorActive = true;
      _anchorCancelled = false;
      var frames = 0;
      var stable = 0;
      var lastExtent = -1.0;
      void step() {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || _anchorCancelled || !_scroll.hasClients) {
            _anchorActive = false;
            return;
          }
          frames++;
          final extent = _scroll.position.maxScrollExtent;
          if (extent == lastExtent) {
            stable++;
          } else {
            stable = 0;
            lastExtent = extent;
          }
          if (_scroll.position.pixels < extent - 0.5) {
            _scroll.jumpTo(extent);
          }
          // ~750 ms maksimòm: apre sa règ nòmal la reprann.
          if (stable >= 3 || frames > 45) {
            _anchorActive = false;
            return;
          }
          step();
        });
      }

      step();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (animate) {
        _scroll.animateTo(
          target,
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
        );
      } else {
        _scroll.jumpTo(target);
      }
    });
  }

  void _showError([Object? error]) {
    if (!mounted) return;
    final t = AppSettings.instance.t;
    final raw = error?.toString().toLowerCase() ?? '';
    final blocked = raw.contains('42501') ||
        raw.contains('row-level security') ||
        raw.contains('policy');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(blocked ? t('cannotMessageBlocked') : t('error'))),
    );
  }

  Future<void> _sendText() async {
    final convId = _conversationId;
    final body = _composer.plainText.trim();
    if (convId == null || body.isEmpty) return;
    final replyTo = _replyTo;
    _composer.clear();
    setState(() => _replyTo = null);
    _presence?.setTyping(_myId, false);
    try {
      await ChatService.instance.sendText(convId, body, replyToId: replyTo?.id);
      // Ti son dous anvoi a, lè tik la parèt (silansye respekte).
      unawaited(DtmfTonePlayer.instance.playSendPop());
      if (shouldBurst(body)) _burst.burst(singleEmojiOf(body)!);
      _scrollToBottom();
    } catch (e) {
      if (mounted && _composer.text.isEmpty) {
        _composer.text = encodeKenEmojiTokens(body);
        _composer.selection = TextSelection.fromPosition(
          TextPosition(offset: _composer.text.length),
        );
        if (replyTo != null) setState(() => _replyTo = replyTo);
      }
      _showError(e);
    }
  }

  Future<void> _pickPhoto({bool camera = false}) async {
    final convId = _conversationId;
    if (convId == null || _pickingMedia) return;
    _pickingMedia = true;
    try {
      await _pickPhotoOnce(convId, camera: camera);
    } finally {
      _pickingMedia = false;
    }
  }

  Future<void> _pickPhotoOnce(String convId, {bool camera = false}) async {
    // Kamera (Kendy 2026-12-26): pran foto dirèk, menm preview,
    // lejand, vue unique ak chemen voye R2 a. Galeri a rete la.
    final List<XFile> picked;
    if (camera) {
      if (!await CameraCapture.ensurePermission(context)) return;
      final shot = await ImagePicker().pickImage(
        source: ImageSource.camera,
        imageQuality: 82,
        maxWidth: 1440,
      );
      if (shot == null) return;
      picked = [shot];
    } else {
      // Pwen 6 Kendy: seleksyone plizyè foto depi nan galeri a.
      picked = await ImagePicker().pickMultiImage(
        imageQuality: 82,
        maxWidth: 1440,
      );
    }
    if (picked.isEmpty || !mounted) return;
    final replyTo = _replyTo;
    final sent = await safePush<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => _ChatPhotoPage(
          dark: widget.dark,
          files: picked,
          onSend: (caption, viewOnce) async {
            // Chak foto = yon mesaj, nan lòd seleksyon an; lejand
            // la sou premye foto a, repons lan tou.
            for (var i = 0; i < picked.length; i++) {
              final file = picked[i];
              try {
                await ChatService.instance.sendPhoto(
                  convId,
                  bytes: await file.readAsBytes(),
                  extension: file.path.split('.').last.toLowerCase(),
                  caption: i == 0 ? caption : '',
                  replyToId: i == 0 ? replyTo?.id : null,
                  localMediaPath: file.path,
                  viewOnce: viewOnce,
                );
              } catch (e) {
                _showError(e);
              }
            }
          },
        ),
      ),
    );
    if (sent == true && mounted) {
      setState(() {
        _replyTo = null;
      });
      _scrollToBottom();
    }
  }

  Future<void> _pickVideo({bool camera = false}) async {
    final convId = _conversationId;
    if (convId == null || _pickingMedia) return;
    _pickingMedia = true;
    try {
      await _pickVideoOnce(convId, camera: camera);
    } finally {
      _pickingMedia = false;
    }
  }

  Future<void> _pickVideoOnce(String convId, {bool camera = false}) async {
    if (camera && !await CameraCapture.ensurePermission(context)) return;
    final picked = await ImagePicker().pickVideo(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      // Videyo kamera a kout: menm limit 15 segond diskisyon an.
      maxDuration: camera ? const Duration(seconds: 15) : null,
    );
    if (picked == null || !mounted) return;
    final replyTo = _replyTo;
    final sent = await safePush<bool>(
      context,
      MaterialPageRoute<bool>(
        builder: (_) => _ChatVideoPage(
          dark: widget.dark,
          file: picked,
          onSend: (caption, startMs, viewOnce) async {
            try {
              await ChatService.instance.sendVideoFile(
                convId,
                filePath: picked.path,
                extension: picked.path.split('.').last.toLowerCase(),
                caption: caption,
                startMs: startMs,
                replyToId: replyTo?.id,
                viewOnce: viewOnce,
              );
            } catch (e) {
              _showError(e);
            }
          },
        ),
      ),
    );
    if (sent == true && mounted) {
      setState(() {
        _replyTo = null;
      });
      _scrollToBottom();
    }
  }

  /// Pwen 3: chwazi kontak yo (seleksyon miltip, anrejistre +
  /// telefòn) epi voye chak kat kòm mesaj contact apa.
  Future<void> _pickContact() async {
    final convId = _conversationId;
    if (convId == null) return;
    final picked = await safePush<
        List<
            ({
              String name,
              String phone,
              String? photoUrl,
              String? profileId
            })>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ContactPickerPage(dark: widget.dark),
      ),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    Object? firstError;
    for (final contact in picked) {
      try {
        await ChatService.instance.sendContact(
          convId,
          name: contact.name,
          phone: contact.phone,
          photoUrl: contact.photoUrl,
          profileId: contact.profileId,
        );
      } catch (e) {
        // Yon kontak ki echwe pa bloke lòt yo.
        firstError ??= e;
      }
    }
    if (!mounted) return;
    _scrollToBottom();
    if (firstError != null) _showError(firstError);
  }

  /// Pwen 7: dokiman 10 Mo maksimòm.
  Future<void> _pickDocument() async {
    final convId = _conversationId;
    if (convId == null || _pickingMedia) return;
    _pickingMedia = true;
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      final file = result?.files.singleOrNull;
      if (file == null || !mounted) return;
      final bytes = file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) return;
      if (!documentWithinLimit(bytes.length)) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppSettings.instance.t('documentTooLarge')),
          ),
        );
        return;
      }
      await ChatService.instance.sendDocument(
        convId,
        bytes: bytes,
        fileName: file.name,
        extension: file.extension ?? 'bin',
        localMediaPath: file.path,
      );
      _scrollToBottom();
    } catch (e) {
      _showError(e);
    } finally {
      _pickingMedia = false;
    }
  }

  /// Pwen 5: transfere mesaj la bay yon lòt diskisyon.
  Future<void> _forwardMessage(ChatMessage message) async {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    await safeShowModalBottomSheet<void>(
      context: context,
      // Gad apa: menu mesaj la se yon fèy tou, ak menm etikèt
      // defò a lis la pa t janm louvri (gad la te toujou kenbe
      // kle a pandan animasyon fèmti menu an).
      guardKey: 'forward-sheet',
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(context).size.height * 0.62,
            ),
            decoration: BoxDecoration(
              color: p.bar,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.forward_rounded, color: _blue),
                      const SizedBox(width: 10),
                      Text(
                        t('forwardTo'),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: p.fg,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: AuthService.instance.contactsStream(),
                    builder: (context, contactSnapshot) {
                      return StreamBuilder<List<ConversationSummary>>(
                        stream: ChatService.instance.summariesStream(),
                        builder: (context, snapshot) {
                          // Lis kontak Ken Messenger yo an premye
                          // (Kendy): transfere bay nenpot kontak
                          // anrejistre, menm si diskisyon an poko
                          // egziste; diskisyon ki deja la yo apre.
                          final byId = <String,
                              ({
                            String name,
                            String phone,
                            String? photoUrl,
                            String? conversationId
                          })>{};
                          for (final c in contactSnapshot.data ?? const []) {
                            final profileId = c['profile_id']?.toString();
                            if (profileId == null ||
                                profileId.isEmpty ||
                                profileId == widget.otherId) {
                              continue;
                            }
                            final phone = c['contact_phone']?.toString() ?? '';
                            byId[profileId] = (
                              name: c['contact_name']?.toString() ?? phone,
                              phone: phone,
                              photoUrl: c['photo_url']?.toString(),
                              conversationId: null,
                            );
                          }
                          // Selman kontak ki sou Ken Messenger yo
                          // paret (Kendy): diskisyon yo sevi selman
                          // pou jwenn conversationId kontak la, yo
                          // pa ajoute moun ki pa nan kontak yo.
                          for (final item in snapshot.data ?? const []) {
                            final existing = byId[item.otherId];
                            if (existing == null) continue;
                            byId[item.otherId] = (
                              name: existing.name,
                              phone: existing.phone,
                              photoUrl: existing.photoUrl ?? item.otherPhotoUrl,
                              conversationId: item.conversationId,
                            );
                          }
                          final items = byId.entries.toList()
                            ..sort((a, b) => a.value.name
                                .toLowerCase()
                                .compareTo(b.value.name.toLowerCase()));
                          if (items.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(t('noResults'),
                                  style: TextStyle(color: p.sub)),
                            );
                          }
                          return ListView.builder(
                            shrinkWrap: true,
                            itemCount: items.length,
                            itemBuilder: (context, i) {
                              final entry = items[i];
                              final item = entry.value;
                              return ListTile(
                                leading: PersonAvatar(
                                  name: item.name,
                                  radius: 22,
                                  photoUrl: item.photoUrl,
                                ),
                                title: Text(item.name,
                                    style: TextStyle(
                                        color: p.fg,
                                        fontWeight: FontWeight.w700)),
                                subtitle: Text(item.phone,
                                    style: TextStyle(color: p.sub)),
                                onTap: () async {
                                  if (!safePop(sheetContext)) return;
                                  try {
                                    final conversationId =
                                        item.conversationId ??
                                            await ChatService.instance
                                                .conversationWith(entry.key);
                                    await ChatService.instance.forwardMessage(
                                      message,
                                      conversationId,
                                    );
                                    if (mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(content: Text(t('forwarded'))),
                                      );
                                    }
                                  } catch (e) {
                                    _showError(e);
                                  }
                                },
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPlusSheet() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    safeShowModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            decoration: BoxDecoration(
              color: p.bar,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.78,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.photo_camera_outlined,
                      color: _blue,
                      title: t('cameraPhoto'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickPhoto(camera: true);
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.videocam_outlined,
                      color: const Color(0xFF8B7CF0),
                      title: t('cameraVideo'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickVideo(camera: true);
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.image_outlined,
                      color: _blue,
                      title: t('sendPhoto'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickPhoto();
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.videocam_outlined,
                      color: const Color(0xFF8B7CF0),
                      title: t('sendVideo'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickVideo();
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.contact_page_outlined,
                      color: const Color(0xFF22C55E),
                      title: t('sendContact'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickContact();
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.description_outlined,
                      color: const Color(0xFFF59E0B),
                      title: t('sendDocument'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _pickDocument();
                      },
                    ),
                    if (!widget.support)
                      _SheetOption(
                      dark: widget.dark,
                      icon: Icons.location_on_rounded,
                      color: const Color(0xFFEF4444),
                      title: t('location'),
                      onTap: () async {
                        if (!safePop(sheetContext)) return;
                        final convId = _conversationId;
                        if (convId == null) return;
                        final sent = await openLocationPicker(
                          context,
                          conversationId: convId,
                        );
                        if (sent && mounted) _scrollToBottom();
                      },
                    ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.hourglass_top_rounded,
                        color: const Color(0xFF8B7CF0),
                        title: t('capsuleTitle'),
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          final convId = _conversationId;
                          if (convId == null) return;
                          final sent = await showCapsuleSheet(
                            context,
                            conversationId: convId,
                          );
                          if (sent == true && mounted) _scrollToBottom();
                        },
                      ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.auto_awesome_rounded,
                        color: const Color(0xFFDB2777),
                        title: kenTr4('✨ Moments & plus', '✨ Moman & plis',
                            '✨ Moments & more', '✨ Momentos y más'),
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          final convId = _conversationId;
                          if (convId == null) return;
                          final sent = await showKenFeaturesSheet(context,
                              conversationId: convId,
                              dark: widget.dark,
                              messagePreviews: {
                                for (final m in _lastMessages)
                                  m.id: _previewOf(m)
                              },
                              onJumpToMessage: _jumpToMessage,
                              onJumpToDate: _jumpToDate);
                          if (sent && mounted) _scrollToBottom();
                        },
                      ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.shield_rounded,
                        color: const Color(0xFF22C55E),
                        title: t('safeTitle'),
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          final convId = _conversationId;
                          if (convId == null) return;
                          await showSafeCheckinSheet(context,
                              conversationId: convId);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showMessageActions(ChatMessage message) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    const emojis = ['❤️', '😂', '😮', '😢', '🙏', '👍'];
    safeShowModalBottomSheet<void>(
      context: context,
      // San isScrollControlled, Flutter koupe fèy la a 9/16
      // ekran an: ba emoji a te kole anlè epi opsyon anba yo
      // (Sélectionner/Supprimer) te soti anba ekran an. Ak
      // limit 85% + scroll la, tout menu a anndan ekran an,
      // anlè tab bar la, menm sou ti ekran.
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: p.bar,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.14),
                        blurRadius: 30,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final emoji in emojis)
                        GestureDetector(
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            if (!_reactionBusy.add(message.id)) return;
                            final hadMine = message.reactions.any(
                              (r) => r.userId == _myId && r.emoji == emoji,
                            );
                            try {
                              await ChatService.instance.toggleReaction(
                                message,
                                emoji,
                              );
                              if (!hadMine) {
                                _burst.burst(emoji);
                              }
                            } catch (_) {
                              _showError();
                            } finally {
                              _reactionBusy.remove(message.id);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: KenEmoji3D(emoji, size: 38),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: p.bar,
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
                      if (!message.deletedForEveryone)
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.reply_rounded,
                          color: _blue,
                          title: t('reply'),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            setState(() => _replyTo = message);
                          },
                        ),
                      // Pwen 6: Forward sèlman pou kind ki transfere
                      // vre; kat Moments yo kache nan meni a.
                      if (!message.deletedForEveryone &&
                          !message.pending &&
                          !message.viewOnce &&
                          kenForwardableKind(message.kind))
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.forward_rounded,
                          color: _blue,
                          title: t('forward'),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            _forwardMessage(message);
                          },
                        ),
                      if (!message.deletedForEveryone &&
                          !message.viewOnce &&
                          (message.kind == 'photo' ||
                              message.kind == 'video') &&
                          ((message.mediaUrl != null &&
                                  message.mediaUrl!.isNotEmpty) ||
                              (message.localMediaPath != null &&
                                  message.localMediaPath!.isNotEmpty)))
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.download_rounded,
                          color: _blue,
                          title: t('saveToGallery'),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            unawaited(saveMediaToGalleryWithFeedback(
                              context,
                              mediaUrl: message.mediaUrl,
                              localPath: message.localMediaPath,
                              isVideo: message.kind == 'video',
                              viewOnce: message.viewOnce,
                            ));
                          },
                        ),
                      if (message.isMine(_myId) &&
                          !message.deletedForEveryone &&
                          !message.pending &&
                          !message.failed &&
                          (message.kind == 'text' ||
                              message.kind == 'photo' ||
                              message.kind == 'video'))
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.edit_outlined,
                          color: _blue,
                          title: t('editMessage'),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            _showEditMessageDialog(message);
                          },
                        ),
                      if (!message.deletedForEveryone &&
                          !message.pending &&
                          !message.viewOnce)
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.star_rounded,
                          color: const Color(0xFFF5B841),
                          title: _goldenIds.contains(message.id)
                              ? kenTr4(
                                  '⭐ Retirer le Moment Or',
                                  '⭐ Retire Moment Or a',
                                  '⭐ Remove Moment Or',
                                  '⭐ Quitar Moment Or')
                              : '⭐ Moment Or',
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            final on = !_goldenIds.contains(message.id);
                            try {
                              await KenFeatures.instance.toggleGolden(
                                  message.conversationId, message.id, on);
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(on
                                      ? kenTr4(
                                          '⭐ Moment Or enregistré',
                                          '⭐ Moment Or anrejistre',
                                          '⭐ Moment Or saved',
                                          '⭐ Moment Or guardado')
                                      : kenTr4(
                                          '⭐ Moment Or retiré',
                                          '⭐ Moment Or retire',
                                          '⭐ Moment Or removed',
                                          '⭐ Moment Or quitado')),
                                ),
                              );
                            } catch (e) {
                              if (!mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(kenFeatureError(e))),
                              );
                            }
                          },
                        ),
                      // Pin sèlman sou foto ki deja sou sèvè a
                      // (media_url): foto pending lokal la poko gen
                      // id sèvè pou pin yo mare sou li.
                      if (!message.deletedForEveryone &&
                          message.kind == 'photo' &&
                          !message.viewOnce &&
                          !message.pending &&
                          message.mediaUrl != null &&
                          message.mediaUrl!.isNotEmpty)
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.pin_drop_rounded,
                          color: const Color(0xFFEF4444),
                          title: kenTr4('📍 Pin sur Photo', '📍 Pin sou Foto',
                              '📍 Photo Pin', '📍 Pin en la foto'),
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            await showKenPhotoPins(context,
                                message: message,
                                dark: widget.dark,
                                myId: _myId,
                                otherName: _displayName);
                          },
                        ),
                      // Lekti Kalm: mesaj tèks, oswa lejand foto/
                      // videyo a. Koulè yo eksplisit Clair/Sombre
                      // (tèm app la toujou sombre: san sa, mòd
                      // Clair la te montre yon dyalòg nwa).
                      if (!message.deletedForEveryone &&
                          (message.kind == 'text' ||
                              ((message.kind == 'photo' ||
                                      message.kind == 'video') &&
                                  message.body.trim().isNotEmpty)))
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.self_improvement_rounded,
                          color: const Color(0xFF0EA5E9),
                          title: kenTr4('🧘 Lecture calme', '🧘 Lekti Kalm',
                              '🧘 Calm reading', '🧘 Lectura tranquila'),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            showDialog<void>(
                              context: context,
                              builder: (dialogContext) => Dialog(
                                backgroundColor: p.bar,
                                shape: RoundedRectangleBorder(
                                    borderRadius:
                                        BorderRadius.circular(28)),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      28, 18, 28, 24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              kenTr4(
                                                  '🧘 Lecture calme',
                                                  '🧘 Lekti Kalm',
                                                  '🧘 Calm reading',
                                                  '🧘 Lectura tranquila'),
                                              style: TextStyle(
                                                  color: p.fg,
                                                  fontSize: 17,
                                                  fontWeight:
                                                      FontWeight.w800),
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: kenTr4(
                                                'Fermer',
                                                'Fèmen',
                                                'Close',
                                                'Cerrar'),
                                            onPressed: () =>
                                                safePop(dialogContext),
                                            icon: Icon(Icons.close_rounded,
                                                color: p.sub),
                                          ),
                                        ],
                                      ),
                                      Text(
                                        kenTr4(
                                            'Le message en très gros, sans distraction, pour le lire tranquillement.',
                                            'Mesaj la an gwo anpil, san distraksyon, pou w li l trankilman.',
                                            'The message in very large text, without distraction, to read it calmly.',
                                            'El mensaje en texto muy grande, sin distracción, para leerlo con calma.'),
                                        style: TextStyle(
                                            color: p.sub,
                                            fontSize: 13,
                                            height: 1.35),
                                      ),
                                      const SizedBox(height: 18),
                                      CalmRead(
                                        expandedChild: Text(message.body,
                                            textAlign: TextAlign.center,
                                            style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 30,
                                                height: 1.7)),
                                        child: Text(message.body,
                                            style: TextStyle(
                                                color: p.fg,
                                                fontSize: 24,
                                                height: 1.7)),
                                      ),
                                      const SizedBox(height: 14),
                                      Text(
                                        kenTr4(
                                            'Appui long : plein écran 🧘',
                                            'Peze lontan : plen ekran 🧘',
                                            'Long-press: full screen 🧘',
                                            'Mantén pulsado: pantalla completa 🧘'),
                                        style: TextStyle(
                                            color: p.sub, fontSize: 12.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.check_circle_outline_rounded,
                        color: _blue,
                        title: t('selectMessages'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          setState(() => _selectedIds.add(message.id));
                        },
                      ),
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.delete_outline_rounded,
                        color: const Color(0xFFEF4444),
                        title: t('deleteForMe'),
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          try {
                            await ChatService.instance.deleteForMe(message);
                          } catch (_) {
                            _showError();
                          }
                        },
                      ),
                      if (message.isMine(_myId) &&
                          !message.deletedForEveryone &&
                          message.kind != 'missed_call')
                        _SheetOption(
                          dark: widget.dark,
                          icon: Icons.delete_forever_rounded,
                          color: const Color(0xFFEF4444),
                          title: t('deleteForEveryone'),
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            final confirmed = await safeShowDialog<bool>(
                              context: context,
                              builder: (dialogContext) => AlertDialog(
                                title: Text(t('deleteForEveryone')),
                                content: Text(t('deleteMessageConfirm')),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        safePop(dialogContext, false),
                                    child: Text(t('no')),
                                  ),
                                  TextButton(
                                    onPressed: () =>
                                        safePop(dialogContext, true),
                                    child: Text(t('yes')),
                                  ),
                                ],
                              ),
                            );
                            if (confirmed != true) return;
                            try {
                              await ChatService.instance.deleteForEveryone(
                                message,
                              );
                            } catch (_) {
                              _showError();
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showEditMessageDialog(ChatMessage message) async {
    final t = AppSettings.instance.t;
    final controller = TextEditingController(text: message.body);
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('editMessage')),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 1,
          maxLines: 5,
          keyboardType: TextInputType.multiline,
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('no')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('yes')),
          ),
        ],
      ),
    );
    final newBody = controller.text.trim();
    controller.dispose();
    if (confirmed != true || newBody.isEmpty) return;
    try {
      await ChatService.instance.editMessage(message, newBody);
    } catch (_) {
      _showError();
    }
  }

  String _replyPreview(ChatMessage message, Map<String, ChatMessage> byId) {
    final t = AppSettings.instance.t;
    final m = byId[message.replyToId];
    if (m == null) return '';
    if (m.deletedForEveryone) return '🚫 ${t('messageDeleted')}';
    return switch (m.kind) {
      'photo' => m.body.isEmpty ? '📷 ${t('photo')}' : m.body,
      'video' => m.body.isEmpty ? '🎥 ${t('video')}' : m.body,
      'voice' => '🎤 ${t('voiceMessage')}',
      'contact' => '👤 ${decodeContactCard(m.body)?.name ?? t('contacts')}',
      'document' => '📄 ${m.body}',
      'screenshot' => t('screenshotPreview'),
      'missed_call' =>
        '📞 ${t(missedCallIsVideo(m.body) ? 'missedVideoCall' : 'missedCall')}',
      _ => m.body,
    };
  }

  String _composerReplyPreview(ChatMessage message) {
    final t = AppSettings.instance.t;
    if (message.deletedForEveryone) return '🚫 ${t('messageDeleted')}';
    return switch (message.kind) {
      'photo' => message.body.isEmpty ? '📷 ${t('photo')}' : message.body,
      'video' => message.body.isEmpty ? '🎥 ${t('video')}' : message.body,
      'voice' => '🎤 ${t('voiceMessage')}',
      'contact' =>
        '👤 ${decodeContactCard(message.body)?.name ?? t('contacts')}',
      'document' => '📄 ${message.body}',
      'screenshot' => t('screenshotPreview'),
      'missed_call' =>
        '📞 ${t(missedCallIsVideo(message.body) ? 'missedVideoCall' : 'missedCall')}',
      _ => message.body,
    };
  }

  void _showChatSettings() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    safeShowModalBottomSheet<void>(
      context: context,
      guardKey: 'chat-settings',
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            decoration: BoxDecoration(
              color: p.bar,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.14),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.82,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.search_rounded,
                      color: _blue,
                      title: t('searchInChat'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        setState(() => _searching = true);
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.wallpaper_rounded,
                      color: _blue,
                      title: t('wallpaper'),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        _showWallpaperPicker();
                      },
                    ),
                    if (!widget.support && _conversationId != null)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.palette_rounded,
                        color: const Color(0xFFEC4899),
                        title: t('themeChatTitle'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          showThemePicker(
                            context,
                            _conversationId!,
                            ChatThemeService.instance
                                .knownThemeId(_conversationId!),
                          );
                        },
                      ),
                    if (!widget.support && _conversationId != null)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.photo_library_rounded,
                        color: const Color(0xFFF59E0B),
                        title: t('souvenirTitle'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          _openSouvenir();
                        },
                      ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.lock_outline_rounded,
                        color: const Color(0xFF8B7CF0),
                        title: _hasLock ? t('changeLock') : t('lockChat'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          _showSetLockDialog();
                        },
                      ),
                    if (_hasLock)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.lock_open_rounded,
                        color: const Color(0xFF22C55E),
                        title: t('removeLock'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          _showRemoveLockDialog();
                        },
                      ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: _blockedByMe
                            ? Icons.check_circle_outline_rounded
                            : Icons.block_rounded,
                        color: const Color(0xFFEF4444),
                        title: _blockedByMe ? t('unblock') : t('block'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          if (_blockedByMe) {
                            _unblock();
                          } else {
                            _confirmBlock();
                          }
                        },
                      ),
                    if (!widget.support && _conversationId != null)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.timer_outlined,
                        color: const Color(0xFF8B7CF0),
                        title: 'Messages éphémères',
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          final convId = _conversationId!;
                          final current = await EphemeralService.instance
                              .fetchDurationSec(convId);
                          if (!mounted) return;
                          final choice = await showEphemeralSheet(context,
                              conversationId: convId,
                              currentDurationSec: current);
                          if (choice != null) {
                            try {
                              await EphemeralService.instance
                                  .setDurationSec(convId, choice.durationSec);
                            } catch (_) {
                              _showError();
                            }
                          }
                        },
                      ),
                    if (!widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.notifications_active_rounded,
                        color: const Color(0xFF2F7CF6),
                        title: t('soundTitle'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          showContactSoundSheet(context,
                              contactId: widget.otherId,
                              contactName: widget.name);
                        },
                      ),
                    // Pwen 2 (Kendy 2027-01-01): tout moun ka efase
                    // diskisyon an pou li SELMAN, enstantaneman;
                    // lot pati a pa afekte (message_deletions pa user).
                    if (_conversationId != null && !widget.support)
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.delete_sweep_rounded,
                        color: const Color(0xFFEF4444),
                        title: t('clearChat'),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          _confirmClearChat();
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _unblock() async {
    try {
      await ChatService.instance.unblock(widget.otherId);
      if (mounted) setState(() => _blockedByMe = false);
    } catch (_) {
      _showError();
    }
  }

  Future<void> _confirmBlock() async {
    final t = AppSettings.instance.t;
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('block')),
        content: Text(t('blockConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('no')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('yes')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await ChatService.instance.block(widget.otherId);
      if (mounted) setState(() => _blockedByMe = true);
    } catch (_) {
      _showError();
    }
  }

  Future<void> _confirmClearChat() async {
    final convId = _conversationId;
    if (convId == null) return;
    final t = AppSettings.instance.t;
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('clearChat')),
        content: Text(t('clearChatConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('no')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('yes')),
          ),
        ],
      ),
    );
    if (confirmed != true || _clearChatBusy) return;
    _clearChatBusy = true;
    // Feedback imedya (pwen 14): efasman gwo diskisyon pran
    // kèk segond (pakè sèvè yo); san siy, bouton Oui a te
    // parèt mò epi moun lan te peze ankò / soti nan paj la.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(kenTr4('Effacement de la discussion…',
            'N ap efase diskisyon an…', 'Clearing the chat…',
            'Borrando la conversación…')),
        duration: const Duration(seconds: 30),
      ),
    );
    try {
      await ChatService.instance.clearConversation(convId);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(kenTr4('Discussion effacée.',
                'Diskisyon an efase.', 'Chat cleared.',
                'Conversación borrada.')),
          ),
        );
    } catch (e) {
      logError('clearChat', e);
      if (!mounted) return;
      // Erè klè espesifik efasman an (pa mesaj blokaj jenerik la).
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
                '${t('deleteRefused')} ${kenTr4('Réessayez avec une bonne connexion.', 'Re-eseye ak bon koneksyon.', 'Retry with a good connection.', 'Reinténtalo con buena conexión.')}'),
          ),
        );
    } finally {
      _clearChatBusy = false;
    }
  }

  void _showWallpaperPicker() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    safeShowModalBottomSheet<void>(
      context: context,
      guardKey: 'wallpaper-picker',
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 14),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
              decoration: BoxDecoration(
                color: p.bar,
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
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('wallpaper'),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final preset in wallpaperPresets)
                        GestureDetector(
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            await _applyWallpaper('preset:${preset.key}');
                          },
                          child: Container(
                            width: 58,
                            height: 58,
                            decoration: BoxDecoration(
                              gradient: preset.asset == null
                                  ? LinearGradient(
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                      colors: preset.colors,
                                    )
                                  : null,
                              image: preset.asset == null
                                  ? null
                                  : DecorationImage(
                                      image: AssetImage(preset.asset!),
                                      fit: BoxFit.cover,
                                    ),
                              shape: BoxShape.circle,
                              border: Border.all(
                                // Rond klè yo gen yon ti bordi gri
                                // pou yo parèt sou fond blan an.
                                color: _wallpaper == 'preset:${preset.key}'
                                    ? _blue
                                    : const Color(0xFFD8DCE6),
                                width: _wallpaper == 'preset:${preset.key}'
                                    ? 3
                                    : 1,
                              ),
                            ),
                            child: _wallpaper == 'preset:${preset.key}'
                                ? const Icon(
                                    Icons.check_rounded,
                                    color: Colors.white,
                                  )
                                : null,
                          ),
                        ),
                      GestureDetector(
                        onTap: () async {
                          if (!safePop(sheetContext)) return;
                          final picked = await ImagePicker().pickImage(
                            source: ImageSource.gallery,
                            imageQuality: 82,
                            maxWidth: 1440,
                          );
                          if (picked == null) return;
                          final convId = _conversationId;
                          if (convId == null) return;
                          try {
                            final url =
                                await ChatService.instance.uploadWallpaperPhoto(
                              await picked.readAsBytes(),
                              picked.path.split('.').last.toLowerCase(),
                              conversationId: convId,
                            );
                            final applied = await _applyWallpaper(url);
                            if (!applied) {
                              // Anrejistreman an echwe: foto ki fenk
                              // monte a òfelen, efase l sou sèvè a.
                              await ChatService.instance
                                  .deleteOwnWallpaperFile(url);
                            }
                          } catch (_) {
                            _showError();
                          }
                        },
                        child: Container(
                          width: 58,
                          height: 58,
                          decoration: BoxDecoration(
                            color: p.field,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.image_outlined,
                            size: 26,
                            color: p.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    t('wallpaperPhoto'),
                    style: TextStyle(fontSize: 13, color: p.sub),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _applyWallpaper(String value) async {
    final convId = _conversationId;
    if (convId == null) return false;
    final previous = _wallpaper;
    setState(() => _wallpaper = value);
    try {
      // Pataje ant toude moun yo an premye; si tab sèvè a poko
      // kreye (SQL annatant), fond pèsonèl la pran relè a.
      final shared =
          await ChatService.instance.setSharedWallpaper(convId, value);
      if (shared) {
        // Double-ekriti miwa: ansyen sous pèsonèl la rete ajou
        // tou, konsa li pa janm rete dèyè pou ekri sou chwa a
        // nan pwochen antre a. Echèk miwa a pa anile chwa a:
        // sous pataje a se verite a.
        try {
          await ChatService.instance.setWallpaper(convId, value);
        } catch (e) {
          logError('wallpaperMirror', e);
        }
      } else {
        await ChatService.instance.setWallpaper(convId, value);
      }
      return true;
    } catch (_) {
      // Sèvè a pa konfime: ansyen fond la retounen, pa manti.
      if (mounted) setState(() => _wallpaper = previous);
      _showError();
      return false;
    }
  }

  /// Chan modèn dialog verrouillage la: plen, won, ikon, je pou wè.
  Widget _lockField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool dark,
    bool obscure = false,
    VoidCallback? onToggleObscure,
    TextInputAction action = TextInputAction.next,
  }) {
    final p = _Palette(dark);
    return TextField(
      controller: controller,
      obscureText: obscure,
      textInputAction: action,
      style: TextStyle(fontSize: 15.5, color: p.fg),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(fontSize: 14, color: p.sub),
        prefixIcon: Icon(icon, size: 21, color: _blue),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                onPressed: onToggleObscure,
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 21,
                  color: p.sub,
                ),
              ),
        filled: true,
        fillColor: dark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF2F4F8),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.08)
                : const Color(0xFFE3E8F0),
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: _blue, width: 1.6),
        ),
      ),
    );
  }

  /// Antèt dialog la: ti sèk kadna degrade + tit + sou-tit.
  Widget _lockHeader({
    required String title,
    required String subtitle,
    required bool dark,
  }) {
    final p = _Palette(dark);
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF8B7CF0), _blue],
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: _blue.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: const Icon(Icons.lock_rounded, size: 30, color: Colors.white),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: p.fg,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, height: 1.35, color: p.sub),
        ),
      ],
    );
  }

  void _showSetLockDialog() {
    final t = AppSettings.instance.t;
    final password = TextEditingController();
    final confirm = TextEditingController();
    final keyword = TextEditingController();
    var showPassword = false;
    var showConfirm = false;
    var saving = false;
    String? error;
    safeShowDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final p = _Palette(widget.dark);
          return AlertDialog(
            backgroundColor: p.bar,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _lockHeader(
                    title: _hasLock ? t('changeLock') : t('lockChat'),
                    subtitle: t('lockSubtitle'),
                    dark: widget.dark,
                  ),
                  const SizedBox(height: 22),
                  _lockField(
                    controller: password,
                    label: t('lockPassword'),
                    icon: Icons.lock_outline_rounded,
                    dark: widget.dark,
                    obscure: !showPassword,
                    onToggleObscure: () =>
                        setDialogState(() => showPassword = !showPassword),
                  ),
                  const SizedBox(height: 13),
                  _lockField(
                    controller: confirm,
                    label: t('lockConfirmPassword'),
                    icon: Icons.lock_outline_rounded,
                    dark: widget.dark,
                    obscure: !showConfirm,
                    onToggleObscure: () =>
                        setDialogState(() => showConfirm = !showConfirm),
                  ),
                  const SizedBox(height: 13),
                  _lockField(
                    controller: keyword,
                    label: t('lockKeyword'),
                    icon: Icons.key_rounded,
                    dark: widget.dark,
                    action: TextInputAction.done,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: Color(0xFFE5484D),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            error!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE5484D),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              if (password.text != confirm.text) {
                                setDialogState(() => error = t('lockMismatch'));
                                return;
                              }
                              if (password.text.trim().length < 4 ||
                                  keyword.text.trim().length < 3) {
                                setDialogState(() => error = t('lockTooShort'));
                                return;
                              }
                              final convId = _conversationId;
                              if (convId == null) return;
                              setDialogState(() {
                                saving = true;
                                error = null;
                              });
                              try {
                                await ChatService.instance.setLock(
                                  convId,
                                  password: password.text,
                                  keyword: keyword.text,
                                );
                                if (!mounted) return;
                                setState(() => _hasLock = true);
                                if (dialogContext.mounted) {
                                  safePop(dialogContext);
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(t('lockSaved'))),
                                );
                              } catch (e) {
                                if (dialogContext.mounted) {
                                  setDialogState(() => saving = false);
                                }
                                _showError(e);
                              }
                            },
                      child: saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(t('save')),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: saving ? null : () => safePop(dialogContext),
                    style: TextButton.styleFrom(
                      foregroundColor: p.sub,
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(t('cancel')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        password.dispose();
        confirm.dispose();
        keyword.dispose();
      });
    });
  }

  void _showRemoveLockDialog() {
    final t = AppSettings.instance.t;
    final secret = TextEditingController();
    var showSecret = false;
    var saving = false;
    String? error;
    safeShowDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final p = _Palette(widget.dark);
          return AlertDialog(
            backgroundColor: p.bar,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 26, 24, 24),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _lockHeader(
                    title: t('removeLock'),
                    subtitle: t('removeLockSubtitle'),
                    dark: widget.dark,
                  ),
                  const SizedBox(height: 22),
                  _lockField(
                    controller: secret,
                    label: t('enterLockSecret'),
                    icon: Icons.key_rounded,
                    dark: widget.dark,
                    obscure: !showSecret,
                    onToggleObscure: () =>
                        setDialogState(() => showSecret = !showSecret),
                    action: TextInputAction.done,
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          size: 18,
                          color: Color(0xFFE5484D),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            error!,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFFE5484D),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: _blue,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      onPressed: saving
                          ? null
                          : () async {
                              final convId = _conversationId;
                              if (convId == null) return;
                              setDialogState(() {
                                saving = true;
                                error = null;
                              });
                              bool ok;
                              try {
                                ok = await ChatService.instance.removeLock(
                                  convId,
                                  secret.text,
                                );
                              } catch (_) {
                                if (dialogContext.mounted) {
                                  setDialogState(() {
                                    saving = false;
                                    error = t('error');
                                  });
                                }
                                return;
                              }
                              if (!mounted) return;
                              if (ok) {
                                setState(() => _hasLock = false);
                                if (dialogContext.mounted) {
                                  safePop(dialogContext);
                                }
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(t('lockRemoved'))),
                                );
                              } else if (dialogContext.mounted) {
                                setDialogState(() {
                                  saving = false;
                                  error = t('wrongLockSecret');
                                });
                              }
                            },
                      child: saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: Colors.white,
                              ),
                            )
                          : Text(t('yes')),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: saving ? null : () => safePop(dialogContext),
                    style: TextButton.styleFrom(
                      foregroundColor: p.sub,
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    child: Text(t('cancel')),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(() {
      Future<void>.delayed(const Duration(milliseconds: 300), () {
        secret.dispose();
      });
    });
  }

  Future<void> _openGames() async {
    if (_openingGames) return;
    _openingGames = true;
    try {
      final convId = _conversationId ??
          await ChatService.instance.conversationWith(widget.otherId);
      if (!mounted) return;
      setState(() => _conversationId = convId);
      await safePush(
        context,
        MaterialPageRoute<void>(
          builder: (_) => GamePage(
            dark: widget.dark,
            conversationId: convId,
            otherId: widget.otherId,
            otherName: _displayName,
            otherPhotoUrl: _otherPhotoUrl ?? widget.photoUrl,
          ),
        ),
      );
    } catch (e) {
      _showError(e);
    } finally {
      _openingGames = false;
    }
  }

  /// Banyè envitasyon jwèt la: parèt enstantane nan diskisyon an
  /// lè lòt moun lan envite m, ak Entrer/Refuser.
  Widget _gameInviteBanner(
    String convId,
    String Function(String) t,
    _Palette p,
  ) {
    // Stream lan kreye yon sèl fwa pa diskisyon (pa nan chak build):
    // banyè a pa re-abòne ni re-chaje a chak rafrechisman ekran an.
    if (_gameStream == null || _gameStreamConvId != convId) {
      _gameStreamConvId = convId;
      _gameStream = GameService.instance.sessionStream(convId);
    }
    return StreamBuilder<GameSession?>(
      stream: _gameStream,
      builder: (context, snap) {
        final s = snap.data;
        final invited = s != null && s.isInvited && s.inviteeId == _myId;
        final rematch = s != null &&
            s.isFinished &&
            s.rematchRequestedBy != null &&
            s.rematchRequestedBy != _myId;
        // Kat Action ou Vérité nan diskisyon an: pati aktif la
        // parèt ak avatar toude jwè yo, klike ouvri ekran jwèt la.
        if (s != null && s.isActionVerite && s.isActive) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: _openGames,
                borderRadius: BorderRadius.circular(20),
                child: Ink(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF2F7CF6), Color(0xFFFF5A5F)],
                    ),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      StreamBuilder<Map<String, dynamic>?>(
                        stream: AuthService.instance.myProfileStream(),
                        builder: (context, profileSnap) => KenAvatar(
                          radius: 18,
                          photoUrl: profileSnap.data?['photo_url']?.toString(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      KenAvatar(
                        radius: 18,
                        photoUrl: _otherPhotoUrl ?? widget.photoUrl,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              t('gameActionVerite'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15.5,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text(
                              t('avOpenGame'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.play_circle_fill_rounded,
                          color: Colors.white, size: 30),
                    ],
                  ),
                ),
              ),
            ),
          );
        }
        if (!invited && !rematch) return const SizedBox.shrink();
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 10, 14, 0),
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF111114), Color(0xFF1B2A4A)],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.sports_esports_rounded,
                color: Colors.white,
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  invited
                      ? '$_displayName ${t('gameInvitesYou')} · ${s.gameName}'
                      : '$_displayName ${t('gameRematchInvites')}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton(
                onPressed: () async {
                  try {
                    if (invited) {
                      await GameService.instance.respond(s.id, false);
                    } else {
                      await GameService.instance.leave(s.id);
                    }
                  } catch (e) {
                    _showError(e);
                  }
                },
                child: Text(
                  t('gameRefuse'),
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
              ElevatedButton(
                onPressed: _openGames,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(t('gameEnter')),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    final convId = _conversationId;
    if (VoicePlayerService.instance.openConversationId.value != convId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        VoicePlayerService.instance.openConversationId.value = convId;
      });
    }
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) {
          setState(() => _selectedIds.clear());
        }
      },
      child: Scaffold(
        backgroundColor: p.bg,
        resizeToAvoidBottomInset: true,
        appBar: _buildHeader(context, t, p),
        body: !_unlocked && _conversationId != null && !_loading && !_failed
            ? _LockScreen(
                dark: widget.dark,
                name: _displayName,
                photoUrl: _otherPhotoUrl ?? widget.photoUrl,
                onUnlock: (secret) async {
                  final ok = await ChatService.instance.verifyLock(
                    _conversationId!,
                    secret,
                  );
                  if (ok && mounted) {
                    setState(() {
                      _unlocked = true;
                      _lockVerified = true;
                    });
                    ChatService.instance.markRead(_conversationId!);
                  }
                  return ok;
                },
              )
            : Column(
                children: [
                  if (_searching) _searchBar(t, p),
                  _protectedBanner(t, p),
                  if (!widget.support && convId != null)
                    KenAnniversaryBanner(
                        conversationId: convId, dark: widget.dark),
                  if (!widget.support && convId != null)
                    KenAmbianceBanner(
                        conversationId: convId, dark: widget.dark),
                  // Pa gen pill streak pèmanan ankò (espas vètikal
                  // rekipere); sèlman selebrasyon 3 jou a, yon fwa.
                  if (!widget.support && convId != null)
                    StreamBuilder<ConversationStreak?>(
                      stream: _streakFor(convId),
                      builder: (context, snap) {
                        final count = snap.data?.displayCount;
                        if (count != null) {
                          WidgetsBinding.instance.addPostFrameCallback((_) {
                            if (mounted) _maybeCelebrateStreak3(convId, count);
                          });
                        }
                        return const SizedBox.shrink();
                      },
                    ),
                  // Kat demaraj Support la pou itilizatè a sèlman:
                  // admin an (Kendy) pa wè l lè l ap gade fil
                  // Support yon moun, composer a rete nòmal.
                  if (widget.support && !_supportCardDismissed)
                    ValueListenableBuilder<Set<String>>(
                      valueListenable:
                          AdminService.instance.adminIdsNotifier,
                      builder: (context, _, __) =>
                          AdminService.instance.iAmAdmin
                              ? const SizedBox.shrink()
                              : _supportStartCard(t, p),
                    ),
                  if (!widget.support && convId != null)
                    _gameInviteBanner(convId, t, p),
                  if (convId != null && !widget.support) _liveLocationBanner(convId, t, p),
                  if (!widget.support && convId != null)
                    ScheduledBanner(conversationId: convId),
                  if (!widget.support && convId != null)
                    SafeCheckinBanner(conversationId: convId),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (isWallpaperPhoto(_wallpaper))
                          // Fond chat la pèmanan: Libere espas
                          // pa janm efase l.
                          CachedNetImage(
                            url: _wallpaper,
                            fit: BoxFit.cover,
                            cacheWidth: 1080,
                            permanent: true,
                          ),
                        if (isWallpaperPhoto(_wallpaper))
                          ColoredBox(
                            color: Colors.white.withValues(
                              alpha: widget.dark ? 0.08 : 0.22,
                            ),
                          ),
                        StreamBuilder<ChatTheme>(
                          stream: convId == null || widget.support
                              ? null
                              : _themeFor(convId),
                          initialData: themeById(convId == null
                              ? 'default'
                              : ChatThemeService.instance.knownThemeId(convId)),
                          builder: (context, themeSnap) {
                            final chatTheme =
                                themeSnap.data ?? themeById('default');
                            final themed = chatTheme.id != 'default' &&
                                !isWallpaperPhoto(_wallpaper);
                            return ThemedChatBackground(
                              theme: chatTheme,
                              dark: widget.dark,
                              child: DecoratedBox(
                                decoration:
                                    themed || isWallpaperPhoto(_wallpaper)
                                        ? const BoxDecoration()
                                        : wallpaperDecoration(
                                            _wallpaper, widget.dark),
                                child: EmojiBurstOverlay(
                                  controller: _burst,
                                  child: _chatBody(convId, t, p),
                                ),
                              ),
                            );
                          },
                        ),
                        // Patikil anbyans yo ANLÈ fon tèm/wallpaper la
                        // (sinon fon opak la kouvri yo) — IgnorePointer,
                        // yo pa bloke ni scroll ni tap.
                        if (!widget.support && convId != null)
                          Positioned.fill(
                              child:
                                  KenAmbianceOverlay(conversationId: convId)),
                      ],
                    ),
                  ),
                  if (_replyTo != null) _buildReplyBar(t, p),
                  if (_blockedByMe)
                    _BlockedBanner(
                      dark: widget.dark,
                      onUnblock: () async {
                        try {
                          await ChatService.instance.unblock(widget.otherId);
                          if (mounted) setState(() => _blockedByMe = false);
                        } catch (_) {
                          _showError();
                        }
                      },
                    )
                  else
                    _ComposerBar(
                      dark: widget.dark,
                      controller: _composer,
                      focusNode: _composerFocusNode,
                      hasText: _hasText,
                      onPlus: _showPlusSheet,
                      onSend: _sendText,
                      onRecordingChanged: (recording) =>
                          _presence?.setRecording(_myId, recording),
                      onVoiceSend: (bytes, durationMs) async {
                        if (convId == null) return;
                        final replyTo = _replyTo;
                        setState(() => _replyTo = null);
                        try {
                          await ChatService.instance.sendVoice(
                            convId,
                            bytes: bytes,
                            durationMs: durationMs,
                            replyToId: replyTo?.id,
                          );
                          _scrollToBottom();
                        } catch (e) {
                          _showError(e);
                        }
                      },
                    ),
                ],
              ),
      ),
    );
  }

  /// Vag 1 #15: banyè pataj pozisyon an dirèk mwen an, ak
  /// dekont la + bouton Arrêter. Li disparèt poukont li lè
  /// pataj la fini/ekspire (sèvis la notifye activeShares).
  Widget _liveLocationBanner(
    String convId,
    String Function(String) t,
    _Palette p,
  ) {
    return ValueListenableBuilder<Map<String, LiveLocationState>>(
      valueListenable: LiveLocationService.instance.activeShares,
      builder: (context, shares, _) {
        final share = shares[convId];
        if (share == null) return const SizedBox.shrink();
        return StreamBuilder<DateTime>(
          stream: Stream<DateTime>.periodic(
            const Duration(seconds: 20),
            (_) => DateTime.now(),
          ),
          builder: (context, tick) {
            final minutes = liveRemainingMinutes(
              share.expiresAt,
              tick.data ?? DateTime.now(),
            );
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 7, 10, 7),
              decoration: BoxDecoration(
                color: const Color(0xFF22C55E).withValues(alpha: 0.12),
                border: Border(
                  bottom: BorderSide(color: p.fg.withValues(alpha: 0.06)),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: Color(0xFF22C55E),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      '${t('livePosition')} · ${t('liveRemaining').replaceAll('{n}', '$minutes')}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: p.fg,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => LiveLocationService.instance.stop(convId),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFEF4444),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: const Size(0, 34),
                    ),
                    child: Text(
                      t('stopLocation'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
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

  /// Mesaj pwofesyonèl Kendy: stab anlè diskisyon an, modèn,
  /// pa deplase ak mesaj yo, pa gwo.
  Widget _protectedBanner(String Function(String) t, _Palette p) {
    return Container(
      key: const ValueKey('protected-messages-banner'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      decoration: BoxDecoration(
        color: p.bar,
        border: Border(
          bottom: BorderSide(color: p.fg.withValues(alpha: 0.06)),
        ),
      ),
      // Pwen 2: kadna a anndan mesaj la menm, kole ak pawol yo,
      // pa nan fen ekran an.
      child: Text.rich(
        TextSpan(
          children: [
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(right: 7),
                decoration: BoxDecoration(
                  color: _blue.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_rounded, size: 12, color: _blue),
              ),
            ),
            TextSpan(text: t('protectedMessages')),
          ],
        ),
        textAlign: TextAlign.center,
        style: TextStyle(
          color: p.sub,
          fontSize: 12,
          height: 1.3,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  /// Kat demaraj Support la: bèl kat modèn pwofesyonèl ki
  /// ranplase ansyen banyè tèks anlè a. Chak moun wè l,
  /// eksplikasyon klè sa diskisyon Support la fè, endis
  /// klikab yo prepare mesaj la, bouton Démarrer la
  /// discussion an mennen focus chan Écrire a. X la fèmen l
  /// pou sesyon an, li pa bare composer/tab bar la, mesaj ki
  /// deja la yo pa deranje.
  Widget _supportStartCard(String Function(String) t, _Palette p) {
    void startWith(String? template) {
      if (template != null && _composer.text.trim().isEmpty) {
        _composer.text = template;
        _composer.selection =
            TextSelection.collapsed(offset: _composer.text.length);
        setState(() => _hasText = true);
      }
      _composerFocusNode.requestFocus();
    }

    Widget chip(IconData icon, String label, String template) =>
        ActionChip(
          avatar: Icon(icon, size: 16, color: _blue),
          label: Text(label),
          onPressed: () => startWith(template),
          backgroundColor: _blue.withValues(alpha: 0.08),
          side: BorderSide(color: _blue.withValues(alpha: 0.18)),
          labelStyle: TextStyle(
              color: p.fg, fontSize: 12.5, fontWeight: FontWeight.w600),
        );

    return Container(
      key: const ValueKey('support-start-card'),
      margin: const EdgeInsets.fromLTRB(14, 10, 14, 6),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            _blue.withValues(alpha: widget.dark ? 0.22 : 0.12),
            const Color(0xFF8B7CF0).withValues(alpha: widget.dark ? 0.18 : 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _blue.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: const BoxDecoration(
                  color: _blue,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.support_agent_rounded,
                    color: Colors.white, size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      kenTr4('Bienvenue au Support Ken Messenger',
                          'Byenvini nan Support Ken Messenger',
                          'Welcome to Ken Messenger Support',
                          'Bienvenido al Soporte de Ken Messenger'),
                      style: TextStyle(
                          color: p.fg,
                          fontSize: 16,
                          fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      kenTr4(
                          'Pose ta question, signale un problème technique ou envoie une photo/vidéo comme preuve : l’admin te répond ici même.',
                          'Poze kesyon w, rapòte yon pwoblèm teknik oswa voye foto/videyo kòm prèv: admin lan reponn ou isit la menm.',
                          'Ask your question, report a technical problem or send a photo/video as proof: the admin replies right here.',
                          'Haz tu pregunta, reporta un problema técnico o envía una foto/video como prueba: el admin te responde aquí mismo.'),
                      style: TextStyle(color: p.sub, fontSize: 13, height: 1.35),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: kenTr4('Fermer', 'Fèmen', 'Close', 'Cerrar'),
                onPressed: () =>
                    setState(() => _supportCardDismissed = true),
                icon: Icon(Icons.close_rounded, color: p.sub, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip(
                  Icons.help_outline_rounded,
                  kenTr4('Poser une question', 'Poze yon kesyon',
                      'Ask a question', 'Hacer una pregunta'),
                  kenTr4('Bonjour, j’ai une question : ',
                      'Bonjou, m gen yon kesyon: ',
                      'Hello, I have a question: ',
                      'Hola, tengo una pregunta: ')),
              chip(
                  Icons.bug_report_outlined,
                  kenTr4('Problème technique', 'Pwoblèm teknik',
                      'Technical problem', 'Problema técnico'),
                  kenTr4('Bonjour, j’ai un problème technique : ',
                      'Bonjou, m gen yon pwoblèm teknik: ',
                      'Hello, I have a technical problem: ',
                      'Hola, tengo un problema técnico: ')),
              chip(
                  Icons.photo_camera_outlined,
                  kenTr4('Envoyer une preuve', 'Voye yon prèv',
                      'Send proof', 'Enviar una prueba'),
                  kenTr4('Bonjour, voici la preuve de mon problème : ',
                      'Bonjou, men prèv pwoblèm mwen an: ',
                      'Hello, here is proof of my problem: ',
                      'Hola, aquí está la prueba de mi problema: ')),
            ],
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: () => startWith(null),
              icon: const Icon(Icons.chat_bubble_rounded, size: 18),
              label: Text(kenTr4(
                  'Démarrer la discussion',
                  'Kòmanse diskisyon an',
                  'Start the discussion',
                  'Iniciar la conversación')),
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25)),
                textStyle: const TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 15,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Pwen 6: ba rechech la nan tet diskisyon an, X pou soti.
  Widget _searchBar(String Function(String) t, _Palette p) {
    final count = _searchQuery.trim().isEmpty
        ? null
        : searchChatMessages(_lastMessages, _searchQuery).length;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      color: p.bar,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: p.field,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                key: const ValueKey('chat-search-field'),
                controller: _searchController,
                autofocus: true,
                onChanged: (value) => setState(() => _searchQuery = value),
                style: TextStyle(fontSize: 15.5, color: p.fg),
                decoration: InputDecoration(
                  hintText: t('searchMessagesHint'),
                  hintStyle: TextStyle(fontSize: 15.5, color: p.sub),
                  prefixIcon:
                      Icon(Icons.search_rounded, color: p.sub, size: 21),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
          if (count != null)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                '$count',
                style: const TextStyle(
                  color: _blue,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          IconButton(
            key: const ValueKey('chat-search-close'),
            tooltip: t('cancel'),
            onPressed: () => setState(() {
              _searching = false;
              _searchQuery = '';
              _searchController.clear();
            }),
            icon: Icon(Icons.close_rounded, color: p.fg),
          ),
        ],
      ),
    );
  }

  PreferredSizeWidget _buildHeader(
    BuildContext context,
    String Function(String) t,
    _Palette p,
  ) {
    if (_selecting) {
      return AppBar(
        backgroundColor: p.bar,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: p.fg,
        leading: IconButton(
          onPressed: () => setState(() => _selectedIds.clear()),
          icon: Icon(Icons.close_rounded, color: p.fg),
        ),
        title: Text(
          '${_selectedIds.length}',
          style: TextStyle(
            color: p.fg,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _showDeleteSelectedSheet,
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: Color(0xFFEF4444),
            ),
          ),
        ],
      );
    }
    return AppBar(
      backgroundColor: p.bar,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: p.fg,
      leadingWidth: 44,
      leading: IconButton(
        onPressed: () => safePop(context),
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: p.fg, size: 22),
      ),
      titleSpacing: 0,
      title: GestureDetector(
        onTap: () => safePush(
          context,
          MaterialPageRoute<void>(
            builder: (_) => PersonProfilePage(
              dark: widget.dark,
              name: _displayName,
              phone: widget.phone,
              photoUrl: _otherPhotoUrl ?? widget.photoUrl,
              calleeId: widget.otherId,
            ),
          ),
        ),
        child: Row(
          children: [
            Hero(
              tag: 'ken-avatar-${widget.otherId}',
              child: PersonAvatar(
                name: _displayName,
                radius: 21,
                photoUrl: _otherPhotoUrl ?? widget.photoUrl,
                openOnTap: true,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: LiveAdminNameRow(
                          userId: widget.otherId,
                          name: _displayName,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: p.fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  StreamBuilder<({bool typing, bool recording})>(
                    stream: _presenceStream,
                    builder: (context, presenceSnap) {
                      final presence = presenceSnap.data;
                      return StreamBuilder<Set<String>>(
                        stream: _onlineStream,
                        builder: (context, onlineSnap) {
                          final online = !_otherHideOnline &&
                              (onlineSnap.data ?? const <String>{})
                                  .contains(widget.otherId);
                          final String status;
                          final Color statusColor;
                          if (presence?.recording == true) {
                            status = t('recordingVoice');
                            statusColor = _blue;
                          } else if (presence?.typing == true) {
                            status = t('typing');
                            statusColor = _blue;
                          } else if (online) {
                            status = t('online');
                            statusColor = const Color(0xFF22C55E);
                          } else {
                            status = '';
                            statusColor = p.sub;
                          }
                          final sameAsPhone =
                              _displayName.trim() == widget.phone.trim();
                          final secondaryLabel = sameAsPhone
                              ? (status.isEmpty ? t('unsavedContact') : '')
                              : widget.phone;
                          return Row(
                            children: [
                              if (secondaryLabel.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    secondaryLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: sameAsPhone ? p.sub : _blue,
                                    ),
                                  ),
                                ),
                              if (status.isNotEmpty) ...[
                                if (secondaryLabel.isNotEmpty)
                                  Text(
                                    ' · ',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: p.sub,
                                    ),
                                  ),
                                if (online &&
                                    presence?.typing != true &&
                                    presence?.recording != true)
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(right: 4),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF22C55E),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                Flexible(
                                  child: Text(
                                    status,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: statusColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (!widget.support)
          Container(
            width: 40,
            height: 40,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
              color: _blue.withValues(alpha: widget.dark ? 0.22 : 0.12),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              onPressed: _openGames,
              tooltip: t('games'),
              icon: const Icon(
                Icons.sports_esports_rounded,
                size: 21,
                color: _blue,
              ),
              padding: EdgeInsets.zero,
            ),
          ),
        if (!widget.support)
          IconButton(
            onPressed: () => CallService.instance.startCall(
              context: context,
              callType: CallType.audio,
              phone: widget.phone,
              calleeId: widget.otherId,
              displayName: _displayName,
              photoUrl: _otherPhotoUrl ?? widget.photoUrl,
            ),
            tooltip: t('call'),
            icon: Icon(Icons.call_rounded, size: 24, color: p.fg),
          ),
        if (!widget.support)
          IconButton(
            onPressed: () => CallService.instance.startCall(
              context: context,
              callType: CallType.video,
              phone: widget.phone,
              calleeId: widget.otherId,
              displayName: _displayName,
              photoUrl: _otherPhotoUrl ?? widget.photoUrl,
            ),
            tooltip: t('video'),
            icon: Icon(Icons.videocam_rounded, size: 27, color: p.fg),
          ),
        IconButton(
          onPressed: _showChatSettings,
          tooltip: t('chatSettings'),
          icon: Icon(Icons.more_vert_rounded, size: 24, color: p.fg),
        ),
        const SizedBox(width: 2),
      ],
    );
  }

  Widget _buildReplyBar(String Function(String) t, _Palette p) {
    final replyTo = _replyTo!;
    return Container(
      color: p.bar,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: p.field,
          borderRadius: BorderRadius.circular(14),
          border: const Border(left: BorderSide(color: _blue, width: 4)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    replyTo.isMine(_myId) ? t('you') : _displayName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _blue,
                    ),
                  ),
                  Text(
                    _composerReplyPreview(replyTo),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13.5, color: p.sub),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: () => setState(() => _replyTo = null),
              icon: Icon(Icons.close_rounded, size: 20, color: p.sub),
            ),
          ],
        ),
      ),
    );
  }

  /// Bul « pa voye » a: re-eseye oswa efase, sou desizyon moun lan.
  Future<void> _showFailedActions(ChatMessage message) async {
    final t = AppSettings.instance.t;
    final choice = await safeShowDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        content: Text(t('messageFailed')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, 'delete'),
            child: Text(
              t('deleteForMe'),
              style: const TextStyle(color: Color(0xFFE5484D)),
            ),
          ),
          FilledButton(
            onPressed: () => safePop(dialogContext, 'retry'),
            child: Text(t('retrySend')),
          ),
        ],
      ),
    );
    if (choice == 'retry') {
      await ChatService.instance.retryFailed(message.id);
      _scrollToBottom();
    } else if (choice == 'delete') {
      await ChatService.instance.discardPending(message.id);
    }
  }

  /// San net epi kach la vid: mesaj klè dous, pa ekran erè di.
  /// Chan mesaj la rete aksesib anba a; mesaj ekri a rete an
  /// atant ak revèy la epi li pati lè net la retounen.
  Widget _offlineSoftEmpty(
    String Function(String) t,
    _Palette p,
    VoidCallback onRetry,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 40, color: p.sub),
            const SizedBox(height: 14),
            Text(
              t('offlineEmptyTitle'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: p.fg,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              t('offlineEmptyBody'),
              textAlign: TextAlign.center,
              style: TextStyle(color: p.sub, fontSize: 14, height: 1.35),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(t('retry')),
            ),
          ],
        ),
      ),
    );
  }

  /// Kò diskisyon an: mesaj kach yo enstantane, bul gri yo
  /// sèlman pou yon diskisyon san kach apre verifikasyon lokal
  /// la, fon vid kout pandan kach disk la / kadna a ap verifye
  /// (pa bul gri, pa flash mesaj kadnase), mesaj dous san net
  /// sèlman si kach la vid vre.
  Widget _chatBody(String? convId, String Function(String) t, _Palette p) {
    final hasCached = convId != null &&
        offlineInitialMessages(
          ChatService.instance.cachedMessages(convId),
          ChatService.instance.pendingFor(convId),
        ).isNotEmpty;
    if (chatShowSkeleton(
      loading: _loading,
      cacheChecked: _cacheChecked,
      hasCachedMessages: hasCached,
      failed: _failed,
    )) {
      return SkeletonBubbles(dark: widget.dark);
    }
    if (_loading && (!_unlocked || convId == null || !_cacheChecked)) {
      // Kach disk la poko fin chaje, diskisyon an poko konnen,
      // oswa kadna konnen an ap verifye sou sèvè a: fon an
      // sèlman, san bul gri, san ekran erè anvan lè.
      return const SizedBox.expand();
    }
    if ((_failed || convId == null) && !hasCached) {
      // Kach la gen mesaj: yo rete vizib, ekran erè a pa parèt
      // ditou. Kach vid san net: mesaj dous, chan an aksesib.
      return _offlineSoftEmpty(t, p, () {
        setState(() {
          _failed = false;
          _loading = true;
        });
        _armSkeletonTimeout();
        _open();
      });
    }
    return _buildMessages(convId, t, p);
  }

  Widget _buildMessages(String convId, String Function(String) t, _Palette p) {
    _ensureGoldenSub(convId);
    // San net: mesaj kach yo parèt enstantane kòm premye done,
    // san bul gri, san tann stream/sèvè a. Stream lan (resepsyon
    // an) rete egzakteman jan l ye a epi li ranplase lis la apre.
    final initial = offlineInitialMessages(
      ChatService.instance.cachedMessages(convId),
      ChatService.instance.pendingFor(convId),
    );
    return StreamBuilder<List<ChatMessage>>(
      stream: _messagesStream ??= ChatService.instance.messagesStream(convId),
      initialData: initial.isEmpty ? null : initial,
      builder: (context, snapshot) {
        // Erè stream san net: mesaj kach yo rete vizib sou
        // telefòn lan tankou WhatsApp, ekran erè a pa parèt.
        // Kach vid: mesaj dous san net, pa erè di. Resepsyon an
        // (stream/realtime/refresh) pa touche: se afichaj sèlman.
        // Kach la re-li chak evènman: fizyon an pa ka fè yon
        // mesaj siprime reparèt, epi yon lis vid/erè pa janm
        // ranplase mesaj afiche yo pa vid oswa bul gri.
        final freshInitial = offlineInitialMessages(
          ChatService.instance.cachedMessages(convId),
          ChatService.instance.pendingFor(convId),
        );
        final effective = offlineEffectiveMessages(snapshot.data, freshInitial);
        if (effective != null) _messagesArrived = true;
        if (effective == null) {
          if (snapshot.hasError) {
            return _offlineSoftEmpty(t, p, () {
              // Re-esè vre: resinkronize mesaj yo epi
              // re-verifye kadna a an background.
              ChatService.instance.resyncConversation(convId);
              _open();
            });
          }
          // Bul gri sèlman apre verifikasyon kach la, san mesaj
          // kach (nouvo diskisyon), epi sèlman jous timeout
          // pwen 15 la: apre sa, erè dous + Réessayer.
          if (_failed) {
            return _offlineSoftEmpty(t, p, () {
              setState(() {
                _failed = false;
                _loading = true;
              });
              _armSkeletonTimeout();
              ChatService.instance.resyncConversation(convId);
              _open();
            });
          }
          return _cacheChecked
              ? SkeletonBubbles(dark: widget.dark)
              : const SizedBox.expand();
        }
        // Pajinasyon 60 pa 60 nan sèvis la (defile monte chaje
        // pi ansyen yo): stream lan pote fenèt la nèt.
        final messages = List<ChatMessage>.from(
          effective,
        )..sort(compareChatMessages);
        _lastMessages = messages;
        VoicePlayerService.instance.setQueue([
          for (final m in messages
              .where((m) => m.kind == 'voice' && !m.deletedForEveryone))
            (
              id: m.id,
              url: m.mediaUrl,
              localPath: m.localMediaPath,
              durationMs: m.durationMs,
              conversationId: m.conversationId,
              label:
                  m.isMine(_myId) ? AppSettings.instance.t('you') : widget.name,
              photoUrl: m.isMine(_myId) ? null : widget.photoUrl
            ),
        ]);
        unawaited(EphemeralService.instance.fetchDurationSec(convId));
        unawaited(WeakNetworkService.instance.load());
        unawaited(VoiceSpeedService.instance.load());
        // Vag 2 eksplozyon: nouvo mesaj 1 emoji sèlman, pa istorik la.
        if (!_burstPrimed) {
          _burstPrimed = true;
          _burstSeenIds.addAll(messages.map((m) => m.id));
          for (final m in messages) {
            for (final r in m.reactions) {
              _burstSeenReactions.add('${m.id}|${r.userId}|${r.emoji}');
            }
          }
        } else {
          // Nouvo reyaksyon lòt moun lan: eksplozyon sou telefòn sa a tou.
          for (final m in messages) {
            for (final r in m.reactions) {
              if (_burstSeenReactions.add('${m.id}|${r.userId}|${r.emoji}') &&
                  r.userId != _myId &&
                  shouldBurst(r.emoji)) {
                final emoji = r.emoji;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) _burst.burst(emoji);
                });
              }
            }
          }
          for (final m in messages) {
            if (_burstSeenIds.add(m.id) &&
                m.kind == 'text' &&
                !m.isMine(_myId) &&
                shouldBurst(m.body)) {
              final emoji = singleEmojiOf(m.body)!;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _burst.burst(emoji);
              });
            }
          }
        }
        final searching = _searching && _searchQuery.trim().isNotEmpty;
        final displayed =
            searching ? searchChatMessages(messages, _searchQuery) : messages;
        final bottomId = messages.isEmpty ? null : messages.last.id;
        if (!_didInitialScroll || bottomId != _lastBottomMessageId) {
          final isInitial = !_didInitialScroll;
          final ownMessage =
              messages.isNotEmpty && messages.last.senderId == _myId;
          // Defile anba sèlman si moun lan te deja pre anba a, se
          // pwòp mesaj li, oswa se premye afichaj la: li pa pèdi
          // plas li pandan l ap li ansyen mesaj anlè.
          var nearBottom = true;
          if (_scroll.hasClients) {
            final pos = _scroll.position;
            nearBottom = pos.maxScrollExtent - pos.pixels < 220;
          }
          _didInitialScroll = true;
          _lastBottomMessageId = bottomId;
          if (isInitial) {
            _scrollToBottom(animate: false, anchor: true);
          } else if (_anchorActive && !_anchorCancelled) {
            // Senkronizasyon an ajoute dènye mesaj la pandan ankraj
            // la: nou rete anba nèt.
            _scrollToBottom(animate: false, anchor: true);
          } else if (ownMessage || nearBottom) {
            _scrollToBottom(animate: true);
          }
        }
        // Make li yon fwa pa dènye mesaj non-li a, sèlman lè paj la
        // devan epi vizib vre (✓✓ ble onèt).
        final unread = messages
            .where((m) =>
                m.senderId != _myId &&
                m.kind != screenshotMessageKind &&
                m.readAt == null)
            .toList();
        final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
        final resumed =
            WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
        if (_unlocked &&
            routeCurrent &&
            resumed &&
            !_markingRead &&
            unread.isNotEmpty) {
          _markingRead = true;
          final upTo = unread.last.id;
          // Vag 2: pa janm RPC nan build la; apre frame lan.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            unawaited(
              ChatService.instance
                  .markRead(convId, upToMessageId: upTo)
                  .whenComplete(() => _markingRead = false),
            );
          });
        }
        if (searching && displayed.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.search_off_rounded, size: 44, color: p.sub),
                  const SizedBox(height: 14),
                  Text(
                    t('noSearchResults'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.fg,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        if (messages.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 92,
                    height: 92,
                    decoration: BoxDecoration(
                      color: p.bar,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 40,
                      color: _blue,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    t('emptyTitle'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: p.fg,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return StreamBuilder<Set<String>>(
          stream: _onlineStream,
          builder: (context, onlineSnap) {
            final otherOnline = (onlineSnap.data ?? const <String>{}).contains(
              widget.otherId,
            );
            final messagesById = {for (final m in messages) m.id: m};
            final savedName = AuthService.instance.savedContactNameFor(
              phone: widget.phone,
              profileId: widget.otherId,
            );
            final showBanner = shouldShowContactBanner(
              isSaved: isSavedContactName(savedName),
              dismissed: _bannerDismissed,
              hasIncomingMessage: messages.any((m) => m.senderId != _myId),
            );
            return Column(
              children: [
                if (showBanner)
                  UnsavedContactBanner(
                    dark: widget.dark,
                    phone: widget.phone,
                    photoUrl: _otherPhotoUrl ?? widget.photoUrl,
                    onProfileTap: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => PersonProfilePage(
                          dark: widget.dark,
                          name: _displayName,
                          phone: widget.phone,
                          photoUrl: _otherPhotoUrl ?? widget.photoUrl,
                          calleeId: widget.otherId,
                        ),
                      ),
                    ),
                    onAdd: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => NewContactPage(
                          dark: widget.dark,
                          initialPhone: widget.phone,
                          initialName: _otherPublicName,
                          popOnSave: true,
                        ),
                      ),
                    ),
                    onDismiss: () async {
                      setState(() => _bannerDismissed = true);
                      try {
                        await ChatService.instance.dismissContactBanner(convId);
                      } catch (_) {
                        // SQL la poko kouri: banner a rete kache sesyon sa a.
                      }
                    },
                  ),
                Expanded(
                  child: NotificationListener<ScrollStartNotification>(
                    onNotification: (notification) {
                      // Manyen moun lan kanpe ankraj inisyal la.
                      if (notification.dragDetails != null) {
                        _anchorCancelled = true;
                        _anchorActive = false;
                      }
                      return false;
                    },
                    // Fade dou 16 px anlè lis mesaj la, anba banyè
                    // kadna a; +12 px espas anba lis la (14 -> 26)
                    // pou dènye bul la respire anwo chan ekriti a.
                    child: ListTopFade(
                      height: 16,
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(14, 14, 14, 26),
                        itemCount: displayed.length,
                        itemBuilder: (context, i) {
                          final message = displayed[i];
                          final mine = message.isMine(_myId);
                          final previous = i > 0 ? displayed[i - 1] : null;
                          final next = i + 1 < displayed.length
                              ? displayed[i + 1]
                              : null;
                          final newDay = previous == null ||
                              previous.createdAt.day != message.createdAt.day ||
                              previous.createdAt.month !=
                                  message.createdAt.month ||
                              previous.createdAt.year != message.createdAt.year;
                          final lastOfGroup =
                              next == null || next.senderId != message.senderId;
                          return Column(
                            key: message.id == _jumpTargetId
                                ? _jumpKey
                                : ValueKey(message.id),
                            children: [
                              if (newDay)
                                _DateChip(
                                  dark: widget.dark,
                                  date: message.createdAt,
                                ),
                              GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: _selecting
                                    ? () => _toggleSelected(message)
                                    : null,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _flashMessageId == message.id
                                        ? const Color(0xFFF5B841)
                                            .withValues(alpha: 0.30)
                                        : _selectedIds.contains(message.id)
                                            ? _blue.withValues(alpha: 0.14)
                                            : Colors.transparent,
                                    borderRadius: BorderRadius.circular(18),
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (_selecting)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                            left: 2,
                                            right: 6,
                                            top: 10,
                                          ),
                                          child: Icon(
                                            _selectedIds.contains(message.id)
                                                ? Icons.check_circle_rounded
                                                : Icons.circle_outlined,
                                            size: 22,
                                            color: _selectedIds
                                                    .contains(message.id)
                                                ? _blue
                                                : _Palette(widget.dark).sub,
                                          ),
                                        ),
                                      Expanded(
                                        child: AbsorbPointer(
                                          absorbing: _selecting,
                                          child: message.kind ==
                                                      screenshotMessageKind &&
                                                  !message.deletedForEveryone
                                              ? _ScreenshotPill(
                                                  dark: widget.dark,
                                                  mine: mine,
                                                  otherName: _displayName,
                                                  createdAt: message.createdAt,
                                                )
                                              : ChatBubble(
                                                  dark: widget.dark,
                                                  message: message,
                                                  mine: mine,
                                                  golden: _goldenIds
                                                      .contains(message.id),
                                                  otherOnline: otherOnline,
                                                  showAvatar:
                                                      !mine && lastOfGroup,
                                                  otherName: _displayName,
                                                  otherPhotoUrl:
                                                      _otherPhotoUrl ??
                                                          widget.photoUrl,
                                                  replyPreview: _replyPreview(
                                                      message, messagesById),
                                                  highlight: searching
                                                      ? _searchQuery
                                                      : '',
                                                  otherId: widget.otherId,
                                                  otherPhone: widget.phone,
                                                  onTap: () {
                                                    if (_selecting) {
                                                      _toggleSelected(message);
                                                      return;
                                                    }
                                                    if (message.failed) {
                                                      _showFailedActions(
                                                          message);
                                                      return;
                                                    }
                                                    final single =
                                                        singleEmojiOf(
                                                            message.body);
                                                    if (single != null &&
                                                        !message
                                                            .deletedForEveryone) {
                                                      // Klik: rebondi isit la
                                                      // epi sou lòt telefòn lan.
                                                      EmojiBounceBus.instance
                                                          .bounce(message.id);
                                                      _burst.burst(single);
                                                      unawaited(_presence
                                                              ?.sendEmojiBounce(
                                                                  message.id,
                                                                  single) ??
                                                          Future<void>.value());
                                                      return;
                                                    }
                                                    _showMessageActions(
                                                        message);
                                                  },
                                                  onLongPress: () => _selecting
                                                      ? _toggleSelected(message)
                                                      : message.failed
                                                          ? _showFailedActions(
                                                              message)
                                                          : _showMessageActions(
                                                              message),
                                                ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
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

class _DateChip extends StatelessWidget {
  const _DateChip({required this.dark, required this.date});
  final bool dark;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(date.year, date.month, date.day);
    final label = day == today
        ? t('today')
        : day == today.subtract(const Duration(days: 1))
            ? t('yesterday')
            : '${date.day.toString().padLeft(2, '0')}/'
                '${date.month.toString().padLeft(2, '0')}/${date.year}';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF232329) : const Color(0xFFE9E9EE),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: dark ? const Color(0xFF9A9AA2) : const Color(0xFF6E6E76),
          ),
        ),
      ),
    );
  }
}

/// Pwen 2: pil sistèm kaptire ekran an, santre, san bul, san tik,
/// san aksyon (pa reyaji, pa reponn, pa siprime).
class _ScreenshotPill extends StatelessWidget {
  const _ScreenshotPill({
    required this.dark,
    required this.mine,
    required this.otherName,
    required this.createdAt,
  });

  final bool dark;
  final bool mine;
  final String otherName;
  final DateTime createdAt;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final label = mine
        ? t('screenshotMine')
        : t('screenshotOther').replaceAll('{name}', otherName);
    // Pil avètisman an dwe diferan nèt de chip dat la (gri
    // kalm): fon amber cho, bòdi + lonbraj, ikon nan sèk plen,
    // tèks kontras fò. Lojik kaptire a pa touche.
    final accent = dark ? const Color(0xFFF5B841) : const Color(0xFFB45309);
    final fg = dark ? const Color(0xFFFFE3B3) : const Color(0xFF7C3A06);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Center(
        child: Container(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.86,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF3A2A12) : const Color(0xFFFFF1D6),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: accent.withValues(alpha: dark ? 0.65 : 0.55),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: dark ? 0.28 : 0.22),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.screenshot_rounded,
                  size: 13,
                  color: dark ? const Color(0xFF2A1D05) : Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              // Lè a apa, toujou vizib: se non an ki koupe
              // ak « … » si pil la twò long, pa lè a.
              Text(
                '· ${formatChatTime(createdAt)}',
                maxLines: 1,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: fg.withValues(alpha: 0.75),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Yon bul mesaj: nwa tèks blan pou mwen, blan tèks nwa pou lòt moun lan,
/// lè + tik anba adwat, reyaksyon anba bul la.
class ChatBubble extends StatelessWidget {
  const ChatBubble({
    super.key,
    required this.dark,
    required this.message,
    required this.mine,
    required this.otherOnline,
    required this.showAvatar,
    required this.otherName,
    required this.otherPhotoUrl,
    required this.replyPreview,
    required this.onTap,
    required this.onLongPress,
    this.highlight = '',
    this.otherId = '',
    this.otherPhone = '',
    this.golden = false,
  });

  final bool dark;
  final ChatMessage message;
  final bool mine;
  final bool otherOnline;
  final bool showAvatar;
  final String otherName;
  final String? otherPhotoUrl;
  final String replyPreview;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// Pwen 6: pawol rechech la make an jòn nan bul la.
  final String highlight;

  /// Pwen 4: rele anko depi mesaj apel manke a.
  final String otherId;
  final String otherPhone;

  /// Moment Or: halo + ikon dò vizib A ak B.
  final bool golden;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final deleted = message.deletedForEveryone;
    // Vag 2 tèm pataje: koulè bil yo swiv tèm diskisyon an
    // (paran an rebati sou stream tèm lan, knownThemeId ajou).
    final chatTheme = themeById(
        ChatThemeService.instance.knownThemeId(message.conversationId));
    final themed = chatTheme.id != 'default';
    final bubbleColor = deleted
        ? const Color(0xFFF1F1F5)
        : themed
            ? (mine ? chatTheme.bubbleMine : chatTheme.bubbleOther)
            : (mine ? const Color(0xFF111114) : p.otherBubble);
    final textColor = deleted
        ? const Color(0xFF6E6E78)
        : themed
            ? (mine ? chatTheme.textOnMine : chatTheme.textOnOther)
            : (mine ? Colors.white : p.otherText);
    final maxWidth = MediaQuery.of(context).size.width * 0.76;
    // Yon sèl emoji: GWO, san bul (bul minimòm transparan).
    final bigEmoji = !deleted &&
        message.kind == 'text' &&
        singleEmojiOf(decodeKenEmojiTokens(message.body)) != null;
    // Kapsil: kat degradé a li menm vin bul la, san gwo bwat
    // nwa/blan ekstra otou l, lè/tik anndan kat la.
    final bareCapsule = !deleted && message.kind == 'capsule';
    // Kat Moments yo (Gratter/Lèt/Pwomès/Lis): kat la li menm
    // se bul la — pa gen gwo bwat nwa/blan ekstra otou l
    // (ankadreman doub la), menm jan ak kapsil la.
    final bareCard = !deleted &&
        !message.viewOnce &&
        (message.kind == 'scratch' ||
            message.kind == 'letter' ||
            message.kind == 'promise' ||
            message.kind == 'checklist');
    final bare = bareCapsule || bareCard;
    // Sou wallpaper a (gwo emoji san bul), lè/tik yo chita sou
    // yon ti pil nwa dous pou yo rete lizib sou nenpòt fond.
    // Polish: lè/coches lizib sou tèm fonse yo (Noir Classic):
    // pa m blan 70%, lòt la swiv koulè tèks tèm lan.
    final metaColor = bigEmoji
        ? Colors.white.withValues(alpha: 0.92)
        : mine
            ? Colors.white70
            : themed
                ? textColor.withValues(alpha: 0.65)
                : const Color(0xFF8A8A93);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        mainAxisAlignment:
            mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!mine) ...[
            SizedBox(
              width: 34,
              child: showAvatar
                  ? PersonAvatar(
                      name: otherName,
                      radius: 15,
                      photoUrl: otherPhotoUrl,
                      openOnTap: true,
                    )
                  : null,
            ),
            const SizedBox(width: 6),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    GestureDetector(
                      onTap: onTap,
                      onLongPress: onLongPress,
                      child: AnimatedContainer(
                        duration: kenMotionDuration(context, 250),
                        curve: Curves.easeOutCubic,
                        constraints: BoxConstraints(maxWidth: maxWidth),
                        padding: bare
                            ? EdgeInsets.zero
                            : bigEmoji
                                ? const EdgeInsets.all(2)
                                : message.kind == 'photo' ||
                                        message.kind == 'video'
                                    ? const EdgeInsets.all(4)
                                    : const EdgeInsets.fromLTRB(14, 9, 14, 7),
                        decoration: BoxDecoration(
                          color: bigEmoji || bare
                              ? Colors.transparent
                              : bubbleColor,
                          borderRadius: BorderRadius.only(
                            topLeft: const Radius.circular(22),
                            topRight: const Radius.circular(22),
                            bottomLeft: Radius.circular(mine ? 22 : 6),
                            bottomRight: Radius.circular(mine ? 6 : 22),
                          ),
                          border: golden
                              ? Border.all(
                                  color: const Color(0xFFF5B841), width: 2)
                              : null,
                          boxShadow: golden
                              ? [
                                  BoxShadow(
                                    color: const Color(0xFFF5B841)
                                        .withValues(alpha: 0.45),
                                    blurRadius: 16,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : bigEmoji || bare
                                  ? const []
                                  : [
                                      BoxShadow(
                                        color: Colors.black
                                            .withValues(alpha: 0.06),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (replyPreview.isNotEmpty)
                              Container(
                                margin: EdgeInsets.only(
                                  bottom: 6,
                                  left: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 8
                                      : 0,
                                  right: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 8
                                      : 0,
                                  top: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 6
                                      : 0,
                                ),
                                padding:
                                    const EdgeInsets.fromLTRB(10, 6, 10, 6),
                                decoration: BoxDecoration(
                                  color: bareCard
                                      ? const Color(0xFF111114)
                                          .withValues(alpha: 0.78)
                                      : mine
                                          ? Colors.white.withValues(alpha: 0.14)
                                          : _blue.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(12),
                                  border: const Border(
                                    left: BorderSide(color: _blue, width: 3),
                                  ),
                                ),
                                child: Text(
                                  replyPreview,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: bareCard
                                        ? Colors.white
                                        : textColor.withValues(alpha: 0.8),
                                  ),
                                ),
                              ),
                            if (message.isStatusReply)
                              _StatusReplyCard(
                                message: message,
                                mine: mine,
                                otherName: otherName,
                                otherPhotoUrl: otherPhotoUrl,
                              ),
                            if (message.forwarded)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.forward_rounded,
                                      size: 14,
                                      color: textColor.withValues(alpha: 0.55),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      AppSettings.instance.t('forwarded'),
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontStyle: FontStyle.italic,
                                        color:
                                            textColor.withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            _bubbleContent(context, textColor),
                            if (!bareCapsule)
                              Padding(
                                padding: EdgeInsets.only(
                                  top: bareCard ? 5 : 3,
                                  left: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 10
                                      : 0,
                                  right: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 10
                                      : 0,
                                  bottom: message.kind == 'photo' ||
                                          message.kind == 'video'
                                      ? 5
                                      : 0,
                                ),
                                // 7 pwen #4: Align te pran tout lajè
                                // bul la (0.76 ekran) — ti mo kout
                                // ak vwa yo te defòme. San Align,
                                // bul la sere sou kontni an jan
                                // anvan; kat Moments yo kenbe
                                // aliyman adwat yo ak Row min.
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  mainAxisAlignment: bareCard
                                      ? MainAxisAlignment.end
                                      : MainAxisAlignment.start,
                                  children: [
                                    Container(
                                    padding: bigEmoji || bareCard
                                        ? const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3)
                                        : EdgeInsets.zero,
                                    decoration: bigEmoji || bareCard
                                        ? BoxDecoration(
                                            color: Colors.black
                                                .withValues(alpha: 0.32),
                                            borderRadius:
                                                BorderRadius.circular(12),
                                          )
                                        : null,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (message.editedAt != null) ...[
                                          Text(
                                            AppSettings.instance.t('edited'),
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontStyle: FontStyle.italic,
                                              color: metaColor,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                        ],
                                        if (message.expiresAt != null) ...[
                                          EphemeralRemainingChip(
                                              expiresAt: message.expiresAt),
                                          const SizedBox(width: 4),
                                        ],
                                        Text(
                                          formatChatTime(message.createdAt),
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: bareCard
                                                ? Colors.white
                                                : metaColor,
                                          ),
                                        ),
                                        if (mine) ...[
                                          const SizedBox(width: 4),
                                          _Ticks(
                                            state: tickState(
                                              message,
                                              otherOnline: otherOnline,
                                            ),
                                            metaColor: bareCard
                                                ? Colors.white70
                                                : metaColor,
                                            // Coches lu blan sou bul ble tèm
                                            // fonse yo (ble sou ble = envizib).
                                            readColor: themed &&
                                                    chatTheme.isDarkBackground
                                                ? Colors.white
                                                : _blue,
                                          ),
                                        ],
                                      ],
                                    ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (golden)
                      Positioned(
                        top: -9,
                        right: mine ? -4 : null,
                        left: mine ? null : -4,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5B841),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 1.6),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFFF5B841)
                                    .withValues(alpha: 0.55),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                          child: const Icon(Icons.star_rounded,
                              size: 14, color: Colors.white),
                        ),
                      ),
                  ],
                ),
                if (message.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: p.bar,
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final r in message.reactions)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 1),
                              child: KenEmoji3D(r.emoji, size: 18),
                            ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _highlightedText(String body, Color textColor) {
    // Pwen 1: lyen klikab/sispèk + long-press kopye, ak
    // surlignage rechèch la an menm tan (link_text.dart).
    return LinkifiedText(
      text: body,
      style: TextStyle(fontSize: 16, height: 1.25, color: textColor),
      highlight: highlight,
    );
  }

  Widget _bubbleContent(BuildContext context, Color textColor) {
    if (message.deletedForEveryone) {
      final t = AppSettings.instance.t;
      // Style pwòp Ken Messenger: ti sèk diskre ak ikon entèdi,
      // tèks italik dous, animasyon Motion kout lè l parèt.
      return TweenAnimationBuilder<double>(
        key: ValueKey('deleted-${message.id}'),
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        builder: (context, value, child) => Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 5 * (1 - value)),
            child: child,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: textColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.block_rounded,
                size: 15,
                color: textColor.withValues(alpha: 0.9),
              ),
            ),
            const SizedBox(width: 9),
            Flexible(
              child: Text(
                t('messageDeleted'),
                style: TextStyle(
                  fontSize: 15,
                  height: 1.25,
                  fontStyle: FontStyle.italic,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      );
    }
    // Pwen 9: we-yon-sel-fwa lot moun lan poko louvri = kat
    // « 1 » a; apre louvri, kontni an disparèt pou tout tan.
    // Vue unique: foto/videyo a pa janm paret nan bul la, ni
    // pou moun ki voye l la ni pou lot moun lan (Kendy): se
    // chan klikab ak ti siy « 1 » an selman; lot moun lan klike,
    // medya a louvri gran plan yon sel fwa, apre li pa janm
    // ka louvri anko.
    if (message.viewOnce) {
      if (message.isViewOnceOpened) {
        return _ViewOnceOpenedLabel(textColor: textColor);
      }
      return _ViewOnceCard(message: message, mine: mine, dark: dark);
    }
    // Kat Moments yo: koulè tèks eksplisit. Tèm app la toujou
    // sombre, kidonk tèks san koulè (tit pwomès, liy checklist)
    // ta blan sou kat blan lòt moun lan. Pa m: kat fonse, tèks
    // blan; lòt moun lan: kat blan, tèks nwa.
    Widget kindCard(Widget card) => DefaultTextStyle.merge(
          style:
              TextStyle(color: mine ? Colors.white : const Color(0xFF111114)),
          child: card,
        );
    switch (message.kind) {
      case 'scratch':
        // Scratch foto: media_url la sou mesaj la (pa nan body
        // a) — foto a anba voile grate a, lejand la avè l.
        final hasPhoto =
            (message.mediaUrl != null && message.mediaUrl!.isNotEmpty) ||
                (message.localMediaPath != null &&
                    message.localMediaPath!.isNotEmpty);
        return kindCard(hasPhoto
            ? _ScratchPhotoCard(message: message, mine: mine)
            : KenScratchCard(body: message.body, mine: mine, messageId: message.id, ownerId: ChatService.instance.myId));
      case 'letter':
        return kindCard(
            KenLetterCard(body: message.body, mine: mine, dark: dark));
      case 'promise':
        return kindCard(KenPromiseCard(body: message.body, mine: mine));
      case 'checklist':
        return kindCard(
            KenChecklistCard(body: message.body, mine: mine, dark: dark));
      case 'capsule':
        return CapsuleCard(
          messageId: message.id,
          body: message.body,
          isMine: mine,
          conversationId: message.conversationId,
          metaLabel: formatChatTime(message.createdAt),
          metaTicks: mine
              ? _Ticks(
                  state: tickState(message, otherOnline: otherOnline),
                  metaColor: Colors.white.withValues(alpha: 0.85),
                )
              : null,
        );
      case 'safe_checkin':
      case 'safe_alert':
        return SafeMessageCard(
          body: message.body,
          isAlert: message.kind == 'safe_alert',
          otherPhone: otherPhone,
        );
      case 'theme':
        final t = AppSettings.instance.t;
        return Text(
          themeChangedLabel(
            name: mine ? t('you') : otherName,
            themeId: decodeThemeMessage(message.body) ?? 'default',
            t: t,
          ),
          style: TextStyle(
            fontSize: 13.5,
            fontStyle: FontStyle.italic,
            color: textColor.withValues(alpha: 0.85),
          ),
        );
      case 'contact':
        return _ContactCard(message: message, mine: mine, dark: dark);
      case 'document':
        return _DocumentCard(message: message, mine: mine, dark: dark);
      case 'location':
      case 'live_location':
        final payload = decodeLocationPayload(message.body);
        if (payload == null) return _highlightedText(message.body, textColor);
        return LocationBubble(
          payload: payload,
          isLiveKind: message.kind == liveLocationKind,
          isMine: mine,
          senderName: mine ? null : otherName,
          senderPhotoUrl: mine ? null : otherPhotoUrl,
          onStopLive: mine
              ? () => LiveLocationService.instance.stop(message.conversationId)
              : null,
        );
      case 'missed_call':
        return _MissedCallCard(
          message: message,
          mine: mine,
          dark: dark,
          textColor: textColor,
          otherId: otherId,
          otherName: otherName,
          otherPhone: otherPhone,
          otherPhotoUrl: otherPhotoUrl,
        );
      case 'photo':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: message.mediaUrl == null || message.mediaUrl!.isEmpty
                  ? null
                  : () => safePush(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _PhotoViewerPage(
                            url: message.mediaUrl!,
                            localPath: message.localMediaPath,
                            viewOnce: message.viewOnce,
                            createdAt: message.createdAt,
                          ),
                        ),
                      ),
              child: _PinOverlay(
                message: message,
                dark: dark,
                otherName: otherName,
                child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: message.localMediaPath != null &&
                        (message.mediaUrl == null || message.mediaUrl!.isEmpty)
                    ? Image.file(
                        File(message.localMediaPath!),
                        width: 240,
                        height: 280,
                        fit: BoxFit.cover,
                        cacheWidth: 720,
                        gaplessPlayback: true,
                        errorBuilder: (context, error, stack) => Container(
                          width: 240,
                          height: 180,
                          color: const Color(0xFFE9E9EE),
                          child: const Icon(
                            Icons.image_outlined,
                            size: 40,
                            color: Color(0xFF8A8A93),
                          ),
                        ),
                      )
                    : CachedNetImage(
                        url: message.mediaUrl ?? '',
                        width: 240,
                        height: 280,
                        fit: BoxFit.cover,
                        cacheWidth: 720,
                        placeholder: Container(
                          width: 240,
                          height: 280,
                          color: const Color(0xFFE9E9EE),
                        ),
                        // Erè chajman + plis pase 30 jou + pa nan
                        // kach la = medya ekspire, mesaj pwòp olye
                        // ikòn kase a. Kopi nan kach la parèt nòmal.
                        errorWidget:
                            OfflineMediaCache.isExpiredMedia(message.createdAt)
                                ? const _ExpiredMediaCard()
                                : Container(
                                    width: 240,
                                    height: 180,
                                    color: const Color(0xFFE9E9EE),
                                    child: const Icon(
                                      Icons.broken_image_outlined,
                                      size: 40,
                                      color: Color(0xFF8A8A93),
                                    ),
                                  ),
                      ),
                ),
              ),
            ),
            if (message.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
                child: LinkifiedText(
                  text: message.body,
                  style: TextStyle(fontSize: 15.5, color: textColor),
                  highlight: highlight,
                ),
              ),
          ],
        );
      case 'video':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _VideoBubble(message: message),
            if (message.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
                child: LinkifiedText(
                  text: message.body,
                  style: TextStyle(fontSize: 15.5, color: textColor),
                  highlight: highlight,
                ),
              ),
          ],
        );
      case 'voice':
        return _VoiceBubble(
          message: message,
          mine: mine,
          dark: dark,
          label: mine ? AppSettings.instance.t('you') : otherName,
          photoUrl: mine ? null : otherPhotoUrl,
        );
      default:
        final single = singleEmojiOf(decodeKenEmojiTokens(message.body));
        if (single != null) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: KenAnimatedEmoji3D(
              emoji: single,
              messageId: message.id,
              size: 88,
              motionEnabled: kenMotionEnabled(context),
            ),
          );
        }
        return _highlightedText(message.body, textColor);
    }
  }
}


/// 7 pwen #1: endis Pin sou foto a dirèkteman nan diskisyon an.
/// Si foto a gen pin, yon ti pil diskre 📍 n · Touche parèt anba
/// adwat foto a (pa deranje anyen); tape l louvri fèy pin yo pou
/// li mesaj la. San pin: anyen pa parèt, foto a rete pwòp.
class _PinOverlay extends StatelessWidget {
  const _PinOverlay({
    required this.message,
    required this.dark,
    required this.otherName,
    required this.child,
  });

  final ChatMessage message;
  final bool dark;
  final String otherName;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final eligible = !message.deletedForEveryone &&
        !message.viewOnce &&
        !message.pending &&
        message.mediaUrl != null &&
        message.mediaUrl!.isNotEmpty;
    if (!eligible) return child;
    return Stack(
      children: [
        child,
        Positioned(
          right: 8,
          bottom: 8,
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: KenFeatures.instance.pinsStream(message.id),
            builder: (context, snap) {
              final pins = snap.data ?? const [];
              if (pins.isEmpty) return const SizedBox.shrink();
              final label = kenTr4(
                  '📍 ${pins.length} · Touche pour lire',
                  '📍 ${pins.length} · Tape pou li',
                  '📍 ${pins.length} · Tap to read',
                  '📍 ${pins.length} · Toca para leer');
              return Semantics(
                button: true,
                label: label,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => showKenPhotoPins(context,
                        message: message,
                        dark: dark,
                        myId: ChatService.instance.myId,
                        otherName: otherName),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      child: Text(
                        label,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Scratch foto: foto a (media_url mesaj la, oswa fichye lokal
/// pandan l pending) kache anba voile grate a; lejand `text`
/// body a parèt anba foto a lè voile la leve.
class _ScratchPhotoCard extends StatelessWidget {
  const _ScratchPhotoCard({required this.message, this.mine = false});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final caption =
        kenDecodeBody(message.body)['text']?.toString().trim() ?? '';
    final url = message.mediaUrl;
    return SizedBox(
      width: 250,
      child: KenScratchHaptics(
        child: ScratchReveal(
          hint: 'Gratter pou wè ✨',
          // Revele a 55% grate (lòd Kendy), pa 70% defò a.
          threshold: 0.55,
          // Pwen 13b: revelasyon an pèsiste pa kont; moun ki
          // voye a wè pwòp kat li revele touswit.
          initialRevealed: mine,
          messageId: message.id,
          ownerId: ChatService.instance.myId,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (url != null && url.isNotEmpty)
                CachedNetImage(
                  url: url,
                  width: 250,
                  height: 260,
                  fit: BoxFit.cover,
                  cacheWidth: 720,
                  placeholder: Container(
                    width: 250,
                    height: 260,
                    color: const Color(0xFFE9E9EE),
                  ),
                  errorWidget: Container(
                    width: 250,
                    height: 260,
                    color: const Color(0xFFE9E9EE),
                    child: const Icon(
                      Icons.broken_image_outlined,
                      size: 40,
                      color: Color(0xFF8A8A93),
                    ),
                  ),
                )
              else
                Image.file(
                  File(message.localMediaPath!),
                  width: 250,
                  height: 260,
                  fit: BoxFit.cover,
                  cacheWidth: 720,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stack) => Container(
                    width: 250,
                    height: 260,
                    color: const Color(0xFFE9E9EE),
                    child: const Icon(
                      Icons.image_outlined,
                      size: 40,
                      color: Color(0xFF8A8A93),
                    ),
                  ),
                ),
              if (caption.isNotEmpty)
                Container(
                  color: const Color(0xFF7C3AED),
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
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

/// Chan statut trè modèn nan bul repons lan (jan WhatsApp): aperçu
/// statut yo te komante a, klikab pou gade l. Si se pwòp statut mwen
/// yo reponn, non an se « Vous »; si se mwen ki reponn statut lòt
/// moun lan, se non li (oswa nimewo l si l pa anrejistre).
class _StatusReplyCard extends StatelessWidget {
  const _StatusReplyCard({
    required this.message,
    required this.mine,
    required this.otherName,
    required this.otherPhotoUrl,
  });

  final ChatMessage message;
  final bool mine;
  final String otherName;
  final String? otherPhotoUrl;

  Future<void> _open(BuildContext context) async {
    final t = AppSettings.instance.t;
    StatusItem? item;
    try {
      item = await StatusService.instance.statusById(message.statusId!);
    } catch (_) {
      item = null;
    }
    if (!context.mounted) return;
    if (item == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('statusExpired'))));
      return;
    }
    final isMine = !mine;
    await safePush(
      context,
      MaterialPageRoute<void>(
        builder: (_) => StatusViewerPage(
          groups: [
            StatusGroup(
              ownerId: item!.ownerId,
              ownerName: isMine ? t('you') : otherName,
              ownerPhotoUrl: isMine ? item.ownerPhotoUrl : otherPhotoUrl,
              items: [item],
              hasUnseen: false,
              isMine: isMine,
            ),
          ],
          initialGroup: 0,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final ownerLabel = mine ? otherName : t('you');
    final kind = message.statusKind ?? 'text';
    final caption = (message.statusText ?? '').trim();
    final mediaUrl = message.statusMediaUrl;
    final fg = mine ? Colors.white : const Color(0xFF111114);
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Material(
        color: mine
            ? Colors.white.withValues(alpha: 0.13)
            : _blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(context),
          child: IntrinsicHeight(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3.5, color: _blue),
                Flexible(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.donut_large_rounded,
                              size: 14,
                              color: _blue,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                mine
                                    ? t('statusReplyMine')
                                    : t('statusReplyLabel'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: _blue,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          ownerLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: fg.withValues(alpha: 0.85),
                          ),
                        ),
                        if (caption.isNotEmpty)
                          Text(
                            caption,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: fg.withValues(alpha: 0.65),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 46,
                  child: switch (kind) {
                    'photo' || 'video' => mediaUrl == null
                        ? const ColoredBox(
                            color: Color(0xFFE9E9EE),
                            child: Icon(
                              Icons.image_outlined,
                              color: Color(0xFF8A8A93),
                            ),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              CachedNetImage(
                                url: mediaUrl,
                                fit: BoxFit.cover,
                                cacheWidth: 138,
                                placeholder: const ColoredBox(
                                  color: Color(0xFFE9E9EE),
                                ),
                                errorWidget: const ColoredBox(
                                  color: Color(0xFFE9E9EE),
                                  child: Icon(
                                    Icons.broken_image_outlined,
                                    color: Color(0xFF8A8A93),
                                  ),
                                ),
                              ),
                              if (kind == 'video')
                                const Center(
                                  child: Icon(
                                    Icons.play_circle_fill_rounded,
                                    color: Colors.white,
                                    size: 22,
                                  ),
                                ),
                            ],
                          ),
                    'voice' => const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Color(0xFF8B7CF0), Color(0xFF2F7CF6)],
                          ),
                        ),
                        child: Icon(Icons.mic_rounded, color: Colors.white),
                      ),
                    _ => const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF8B7CF0), Color(0xFF2F7CF6)],
                          ),
                        ),
                        child: Icon(
                          Icons.text_fields_rounded,
                          color: Colors.white,
                        ),
                      ),
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Medya chat ekspire: plis pase 30 jou, kopi lokal la pa la epi
/// telechajman an pa pase. Mesaj pwòp, pa erè brit. Kopi ki deja
/// nan kach la kontinye parèt apre 30 jou (pa efase otomatik).
class _ExpiredMediaCard extends StatelessWidget {
  const _ExpiredMediaCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 240,
      height: 180,
      color: const Color(0xFFE9E9EE),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.timer_off_outlined,
            size: 38,
            color: Color(0xFF8A8A93),
          ),
          const SizedBox(height: 10),
          Text(
            AppSettings.instance.t('mediaExpired'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.3,
              fontWeight: FontWeight.w600,
              color: Color(0xFF6E6E76),
            ),
          ),
        ],
      ),
    );
  }
}

class _Ticks extends StatelessWidget {
  const _Ticks({
    required this.state,
    required this.metaColor,
    this.readColor = _blue,
  });
  final TickState state;
  final Color metaColor;
  final Color readColor;

  @override
  Widget build(BuildContext context) {
    final color = state == TickState.read ? readColor : metaColor;
    if (state == TickState.failed) {
      // Sèvè a refize l: ! wouj, peze bul la pou re-eseye.
      return const Icon(
        Icons.error_rounded,
        size: 15,
        color: Color(0xFFE5484D),
      );
    }
    if (state == TickState.pending) {
      // An atant: ti revèy nan plas tik yo.
      return Icon(Icons.schedule_rounded, size: 14, color: color);
    }
    if (state == TickState.sent) {
      return Icon(Icons.check_rounded, size: 15, color: color);
    }
    return SizedBox(
      width: 21,
      height: 15,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: Icon(Icons.check_rounded, size: 15, color: color),
          ),
          Positioned(
            left: 7,
            child: Icon(Icons.check_rounded, size: 15, color: color),
          ),
        ],
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.dark,
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final Color color;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(26),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 21, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: p.fg,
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

/// Chan ekriti modèn jan WhatsApp: [+] [Écrire... emoji] [Mikwo]
/// (kamera foto/videyo nan meni + la, pa nan ba a): + an sèk,
/// bul ekriti ki grandi
/// plizyè liy, mikwo an sèk ki tounen bouton voye pwofesyonèl
/// (flèch ble an sèk) lè gen tèks.
class _ComposerBar extends StatefulWidget {
  const _ComposerBar({
    required this.dark,
    required this.controller,
    this.focusNode,
    required this.hasText,
    required this.onPlus,
    required this.onSend,
    required this.onRecordingChanged,
    required this.onVoiceSend,
  });

  final bool dark;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool hasText;
  final VoidCallback onPlus;
  final VoidCallback onSend;
  final void Function(bool recording) onRecordingChanged;
  final Future<void> Function(List<int> bytes, int durationMs) onVoiceSend;

  @override
  State<_ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<_ComposerBar> {
  // Focus stab pou chan mesaj la: peze chan an louvri klavye a
  // seryezman sou tout telefòn.
  late final _composerFocus = widget.focusNode ?? FocusNode();
  AudioRecorder? _recorder;
  Timer? _timer;
  bool _recording = false;
  bool _emojiOpen = false;
  bool _sendingVoice = false;
  bool _starting = false;
  bool _stopping = false;
  int _seconds = 0;
  DateTime? _recordStartedAt;
  String? _recordPath;

  @override
  void dispose() {
    _timer?.cancel();
    if (widget.focusNode == null) _composerFocus.dispose();
    final leftover = _recordPath;
    _recordPath = null;
    if (leftover != null) {
      unawaited(File(leftover).delete().catchError((_) => File(leftover)));
    }
    _recorder?.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    // Drapo yo mete anvan premye await la: doub peze pa demare
    // 2 anrejistreman an paralèl.
    if (_starting || _recording || _stopping || _sendingVoice) return;
    _starting = true;
    try {
      _recorder ??= AudioRecorder();
      final allowed = await _recorder!.hasPermission();
      if (!allowed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppSettings.instance.t('callPermissionDenied')),
            ),
          );
        }
        return;
      }
      final dir = await getTemporaryDirectory();
      _recordPath =
          '${dir.path}/chat_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder!.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: _recordPath!,
      );
      if (!mounted) return;
      _recordStartedAt = DateTime.now();
      setState(() {
        _recording = true;
        _seconds = 0;
      });
      widget.onRecordingChanged(true);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _seconds++);
        if (_seconds >= 120) _stopAndSend();
      });
    } catch (_) {
      widget.onRecordingChanged(false);
      if (mounted) {
        setState(() => _recording = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
        );
      }
    } finally {
      _starting = false;
    }
  }

  Future<void> _cancelRecording() async {
    if (_stopping) return;
    _stopping = true;
    _timer?.cancel();
    _recordStartedAt = null;
    try {
      await _recorder?.cancel();
    } catch (_) {}
    final path = _recordPath;
    _recordPath = null;
    if (path != null) {
      unawaited(File(path).delete().catchError((_) => File(path)));
    }
    _stopping = false;
    if (!mounted) return;
    setState(() => _recording = false);
    widget.onRecordingChanged(false);
  }

  Future<void> _stopAndSend() async {
    if (_stopping || _sendingVoice || !_recording) return;
    _stopping = true;
    _sendingVoice = true;
    _timer?.cancel();
    final startedAt = _recordStartedAt;
    _recordStartedAt = null;
    String? path;
    try {
      path = await _recorder?.stop();
    } catch (_) {}
    widget.onRecordingChanged(false);
    if (!mounted) {
      _stopping = false;
      _sendingVoice = false;
      return;
    }
    setState(() {
      _recording = false;
    });
    final filePath = path ?? _recordPath;
    _recordPath = null;
    try {
      final elapsedMs = startedAt != null
          ? DateTime.now().difference(startedAt).inMilliseconds
          : _seconds * 1000;
      if (filePath != null && elapsedMs >= 500) {
        final bytes = await File(filePath).readAsBytes();
        await widget.onVoiceSend(bytes, elapsedMs.clamp(1000, 120000));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
        );
      }
    } finally {
      if (filePath != null) {
        unawaited(File(filePath).delete().catchError((_) => File(filePath)));
      }
      _stopping = false;
      if (mounted) setState(() => _sendingVoice = false);
    }
  }

  String get _timerLabel {
    final m = (_seconds ~/ 60).toString();
    final s = (_seconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          color: p.bar,
          padding: EdgeInsets.fromLTRB(
            10,
            8,
            10,
            _emojiOpen ? 8 : 8 + MediaQuery.of(context).padding.bottom,
          ),
          child: _recording
              ? Row(
                  children: [
                    _CircleButton(
                      dark: widget.dark,
                      icon: Icons.delete_outline_rounded,
                      color: const Color(0xFFEF4444),
                      onTap: _cancelRecording,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 52,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        decoration: BoxDecoration(
                          color: p.field,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 11,
                              height: 11,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEF4444),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              _timerLabel,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: p.fg,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                t('recording'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 14, color: p.sub),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    _SendButton(onTap: _sendingVoice ? null : _stopAndSend),
                  ],
                )
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _CircleButton(
                      dark: widget.dark,
                      icon: Icons.add_rounded,
                      color: p.fg,
                      onTap: widget.onPlus,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 52),
                        decoration: BoxDecoration(
                          color: p.field,
                          borderRadius: BorderRadius.circular(26),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: widget.controller,
                                focusNode: _composerFocus,
                                onTap: () {
                                  if (_emojiOpen) {
                                    setState(() => _emojiOpen = false);
                                  }
                                },
                                minLines: 1,
                                maxLines: 3,
                                textAlignVertical: TextAlignVertical.center,
                                keyboardType: TextInputType.multiline,
                                textInputAction: TextInputAction.newline,
                                textCapitalization:
                                    TextCapitalization.sentences,
                                style: TextStyle(fontSize: 16, color: p.fg),
                                decoration: InputDecoration(
                                  hintText: t('writeMessage'),
                                  hintMaxLines: 1,
                                  hintStyle:
                                      TextStyle(fontSize: 16, color: p.sub),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.fromLTRB(
                                    18,
                                    14,
                                    6,
                                    14,
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.only(bottom: 4, right: 4),
                              child: IconButton(
                                onPressed: () {
                                  setState(() => _emojiOpen = !_emojiOpen);
                                  if (_emojiOpen) {
                                    _composerFocus.unfocus();
                                  } else {
                                    _composerFocus.requestFocus();
                                  }
                                },
                                icon: Icon(
                                  _emojiOpen
                                      ? Icons.keyboard_rounded
                                      : Icons.sentiment_satisfied_alt_rounded,
                                  color: p.sub,
                                  size: 26,
                                ),
                                constraints: const BoxConstraints.tightFor(
                                    width: 44, height: 44),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (child, animation) =>
                          ScaleTransition(scale: animation, child: child),
                      child: widget.hasText
                          ? _SendButton(
                              key: const ValueKey('send'),
                              onTap: widget.onSend,
                            )
                          : _CircleButton(
                              key: const ValueKey('mic'),
                              dark: widget.dark,
                              icon: Icons.mic_none_rounded,
                              color: p.fg,
                              onTap: _sendingVoice ? null : _startRecording,
                            ),
                    ),
                  ],
                ),
        ),
        if (_emojiOpen && !_recording)
          EmojiPanel(
            dark: widget.dark,
            onPick: (emoji) => insertEmojiAtCursor(widget.controller, emoji),
            onBackspace: () => deleteLastGrapheme(widget.controller),
            // Ti X la fèmen panèl la; peze chan an fèmen l tou (onTap anlè a).
            onClose: () => setState(() => _emojiOpen = false),
          ),
      ],
    );
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    super.key,
    required this.dark,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Material(
      color: p.field,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 25, color: color),
        constraints: const BoxConstraints.tightFor(width: 52, height: 52),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

/// Bouton voye pwofesyonèl: sèk ble, flèch blan, ti lonbraj.
class _SendButton extends StatelessWidget {
  const _SendButton({super.key, required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 52,
      height: 52,
      decoration: BoxDecoration(
        color: _blue,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: _blue.withValues(alpha: 0.35),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        shape: const CircleBorder(),
        child: IconButton(
          onPressed: onTap,
          icon: const Icon(Icons.send_rounded, size: 23, color: Colors.white),
          padding: EdgeInsets.zero,
        ),
      ),
    );
  }
}

/// Bul vokal: bouton jwe/pòz, ba pwogrè, dire.
class _VoiceBubble extends StatefulWidget {
  const _VoiceBubble({
    required this.message,
    required this.mine,
    required this.dark,
    this.label = '',
    this.photoUrl,
  });

  final ChatMessage message;
  final bool mine;
  final bool dark;
  final String label;
  final String? photoUrl;

  @override
  State<_VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<_VoiceBubble> {
  // Pwen 3 Kendy: player a viv nan sèvis global la, pa nan bul la.
  // Defile / soti diskisyon an pa kanpe vwa a ankò.
  final _service = VoicePlayerService.instance;

  Future<void> _toggle() async {
    final ok = await _service.toggle(
      messageId: widget.message.id,
      url: widget.message.mediaUrl,
      localPath: widget.message.localMediaPath,
      durationMs: widget.message.durationMs,
      conversationId: widget.message.conversationId,
      label: widget.label,
      photoUrl: widget.photoUrl,
    );
    if (!ok && mounted) {
      final expired =
          OfflineMediaCache.isExpiredMedia(widget.message.createdAt) &&
              (widget.message.localMediaPath == null ||
                  widget.message.localMediaPath!.isEmpty);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppSettings.instance.t(expired ? 'mediaExpired' : 'error'),
          ),
        ),
      );
    }
  }

  void _seekToFraction(double fraction) {
    _service.seek(
      messageId: widget.message.id,
      fraction: fraction,
      durationMs: widget.message.durationMs,
    );
  }

  String _durationLabel(double progress) {
    final total = (widget.message.durationMs / 1000).round();
    String fmt(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
    if (progress <= 0) return fmt(total);
    final elapsed = (widget.message.durationMs * progress / 1000).floor();
    return '${fmt(elapsed)} / ${fmt(total)}';
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : _Palette(widget.dark).otherText;
    return ValueListenableBuilder<VoicePlaybackState>(
      valueListenable: _service.state,
      builder: (context, playback, _) {
        final isThis = playback.messageId == widget.message.id;
        final playing = isThis && playback.playing;
        final loading = isThis && playback.loading;
        final progress = isThis ? playback.progress : 0.0;
        return SizedBox(
          width: 210,
          child: Row(
            children: [
              GestureDetector(
                onTap: _toggle,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: widget.mine
                        ? Colors.white.withValues(alpha: 0.16)
                        : _blue.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: loading
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4,
                              color: widget.mine ? Colors.white : _blue))
                      : Icon(
                          playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          size: 24,
                          color: widget.mine ? Colors.white : _blue,
                        ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) {
                        void seekAt(Offset local) {
                          if (constraints.maxWidth <= 0) return;
                          _seekToFraction(local.dx / constraints.maxWidth);
                        }

                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapDown: (d) => seekAt(d.localPosition),
                          onHorizontalDragStart: (d) => seekAt(d.localPosition),
                          onHorizontalDragUpdate: (d) =>
                              seekAt(d.localPosition),
                          child: _VoiceWaveform(
                            playing: playing,
                            progress: progress,
                            activeColor: widget.mine ? Colors.white : _blue,
                            idleColor: fg.withValues(alpha: 0.28),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 5),
                    Row(children: [
                      Text(
                        _durationLabel(progress),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: fg.withValues(alpha: 0.75),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder<double>(
                        valueListenable: VoiceSpeedService.instance.speed,
                        builder: (context, speed, _) => VoiceSpeedPill(
                          speed: speed,
                          onTap: () async {
                            await VoiceSpeedService.instance.cycle();
                            await _service.applySpeed();
                          },
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Ti animasyon vokal diskisyon an: ba yo danse lè audio a ap jwe,
/// ba ki deja pase yo pran koulè aktif la (pwogrè a), rès yo rete fèb.
/// Lè l an pòz, ba yo kanpe trankil nan fòm vag la.
class _VoiceWaveform extends StatefulWidget {
  const _VoiceWaveform({
    required this.playing,
    required this.progress,
    required this.activeColor,
    required this.idleColor,
  });

  final bool playing;
  final double progress;
  final Color activeColor;
  final Color idleColor;

  @override
  State<_VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<_VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.playing) _anim.repeat();
  }

  @override
  void didUpdateWidget(_VoiceWaveform old) {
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
    const bars = 24;
    return SizedBox(
      height: 30,
      child: AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (var i = 0; i < bars; i++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.1),
                    child: Container(
                      height: widget.playing
                          ? 8 +
                              20 *
                                  (0.5 +
                                      0.5 *
                                          math.sin(
                                            _anim.value * math.pi * 2 +
                                                i * 0.65,
                                          ))
                          : 8 + 10 * (0.5 + 0.5 * math.sin(i * 0.65)),
                      decoration: BoxDecoration(
                        color: i / bars <= widget.progress
                            ? widget.activeColor
                            : widget.idleColor,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Bul videyo: peze pou jwe pati 15 segond lan, peze ankò pou pòz.
class _VideoBubble extends StatefulWidget {
  const _VideoBubble({required this.message});
  final ChatMessage message;

  @override
  State<_VideoBubble> createState() => _VideoBubbleState();
}

class _VideoBubbleState extends State<_VideoBubble> {
  static _VideoBubbleState? _activeVideo;

  VideoPlayerController? _controller;
  bool _playing = false;
  bool _ready = false;
  bool _initializing = false;
  Timer? _thumbTimer;
  bool _error = false;
  bool _weakLoaded = false;

  /// 7 pwen #7: videyo deja nan kach lokal la (voye pa mwen oswa
  /// deja gade) dwe parèt pare, san kat « telechaje » mòd fèb la.
  bool _cachedLocal = false;

  @override
  void initState() {
    super.initState();
    unawaited(WeakNetworkService.instance.load());
    // Thumbnail: prepare premye frame la an poz apre yon ti delè
    // (defile rapid pa inisyalize tout videyo yo). San plugin
    // thumbnail lou; limit: se video_player ki chaje kòmansman
    // fichye a an background.
    _thumbTimer = Timer(const Duration(milliseconds: 700), () {
      if (mounted && _controller == null) unawaited(_prepare());
    });
    unawaited(_checkCachedLocal());
  }

  Future<void> _checkCachedLocal() async {
    final uid = ChatService.instance.myId ?? '';
    if (uid.isEmpty) return;
    final hit = await OfflineMediaCache.instance.cachedFile(
        uid, 'video', widget.message.id,
        extension: widget.message.mediaExtension ?? 'mp4');
    if (hit != null && mounted && !_cachedLocal) {
      setState(() => _cachedLocal = true);
    }
  }

  @override
  void dispose() {
    _thumbTimer?.cancel();
    if (identical(_activeVideo, this)) _activeVideo = null;
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _prepare() async {
    if (_controller != null || _initializing) return;
    final localPath = widget.message.localMediaPath;
    final url = widget.message.mediaUrl;
    if ((localPath == null || localPath.isEmpty) &&
        (url == null || url.isEmpty)) {
      return;
    }
    _initializing = true;
    try {
      // Offline Media: videyo deja gade a soti nan kach disk la
      // (user_id + message_id), san okenn apèl rezo.
      final uid = ChatService.instance.myId ?? '';
      final ext = widget.message.mediaExtension ?? 'mp4';
      var effectiveLocal = localPath;
      if ((effectiveLocal == null || effectiveLocal.isEmpty) &&
          uid.isNotEmpty) {
        final hit = await OfflineMediaCache.instance
            .cachedFile(uid, 'video', widget.message.id, extension: ext);
        if (hit != null) effectiveLocal = hit.path;
      }
      String? resolvedUrl;
      if (effectiveLocal == null || effectiveLocal.isEmpty) {
        resolvedUrl = await R2MediaService.instance.resolve(url);
        if (resolvedUrl == null || resolvedUrl.isEmpty) return;
        // Gade = sove nan kach la pou re-gade offline (LRU 250 MB).
        if (uid.isNotEmpty) {
          unawaited(OfflineMediaCache.instance.download(
              uid, 'video', widget.message.id, resolvedUrl,
              extension: ext));
        }
      }
      final controller = (effectiveLocal != null && effectiveLocal.isNotEmpty)
          ? VideoPlayerController.file(File(effectiveLocal))
          : VideoPlayerController.networkUrl(Uri.parse(resolvedUrl!));
      _controller = controller;
      await controller.initialize().timeout(const Duration(seconds: 15));
      await controller.seekTo(
        Duration(milliseconds: widget.message.mediaStartMs),
      );
      controller.addListener(_onTick);
      if (mounted) {
        setState(() {
          _ready = true;
          _error = false;
        });
      }
    } catch (_) {
      // Controller kase a retire: pwochen tap la re-eseye pwòp.
      final broken = _controller;
      _controller = null;
      _ready = false;
      broken?.removeListener(_onTick);
      unawaited(broken?.dispose() ?? Future<void>.value());
      if (mounted) setState(() => _error = true);
    } finally {
      _initializing = false;
    }
  }

  Future<void> _pauseFromOutside() async {
    try {
      await _controller?.pause();
    } catch (_) {}
    if (mounted) setState(() => _playing = false);
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || !mounted || !_playing) return;
    final posMs = controller.value.position.inMilliseconds;
    final totalMs = controller.value.duration.inMilliseconds;
    final endMs = widget.message.mediaStartMs + 15000;
    final endedShortVideo =
        totalMs > 0 && !controller.value.isPlaying && posMs >= totalMs - 120;
    if (posMs >= endMs || endedShortVideo) {
      controller.pause();
      controller.seekTo(Duration(milliseconds: widget.message.mediaStartMs));
      setState(() => _playing = false);
    }
  }

  String get _durationLabel {
    final seconds = (widget.message.durationMs / 1000).round();
    final shown = seconds <= 0 ? 15 : seconds;
    return '${shown ~/ 60}:${(shown % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final weak = WeakNetworkService.instance.enabled.value;
    final hasLocal = _cachedLocal ||
        (widget.message.localMediaPath != null &&
            widget.message.localMediaPath!.isNotEmpty);
    if (weak && !_weakLoaded && !hasLocal) {
      return WeakVideoPreviewCard(
        sizeBytes: WeakNetworkLogic.estimateVideoBytes(
            durationMs: widget.message.durationMs, weakNetwork: true),
        durationLabel: _durationLabel,
        loading: _initializing,
        onLoad: () {
          setState(() => _weakLoaded = true);
          unawaited(_prepare());
        },
      );
    }
    return GestureDetector(
      onTap: () {
        unawaited(_pauseFromOutside());
        safePush(
          context,
          MaterialPageRoute<void>(
            builder: (_) => _VideoViewerPage(message: widget.message),
          ),
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          width: 240,
          height: 300,
          color: Colors.black,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_ready && controller != null)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: controller.value.size.width,
                    height: controller.value.size.height,
                    child: VideoPlayer(controller),
                  ),
                )
              else if (_error &&
                  OfflineMediaCache.isExpiredMedia(widget.message.createdAt))
                // Videyo ekspire (plis pase 30 jou, pa nan kach
                // la): mesaj pwòp nan plas ikòn erè a.
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.timer_off_outlined,
                            size: 44, color: Colors.white54),
                        const SizedBox(height: 10),
                        Text(
                          AppSettings.instance.t('mediaExpired'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 13.5,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Center(
                  child: Icon(
                    _error
                        ? Icons.error_outline_rounded
                        : Icons.videocam_rounded,
                    size: 52,
                    color: Colors.white54,
                  ),
                ),
              if (_initializing)
                const Center(
                    child: CircularProgressIndicator(color: Colors.white))
              else if (!_playing &&
                  !(_error &&
                      OfflineMediaCache.isExpiredMedia(
                          widget.message.createdAt)))
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      size: 34,
                      color: Colors.white,
                    ),
                  ),
                ),
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$_durationLabel · ${WeakNetworkLogic.formatBytes(WeakNetworkLogic.estimateVideoBytes(durationMs: widget.message.durationMs, weakNetwork: WeakNetworkService.instance.enabled.value))}',
                    style: const TextStyle(fontSize: 12, color: Colors.white),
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

/// Antèt foto/videyo an gran plan. Bouton yo rete anba ba estati
/// telefòn lan ak yon espas konfò anplis, pou X la ak telechaje a
/// pa kole nan tèt ekran an (Kendy 2026-12-26).
class KenMediaViewerAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const KenMediaViewerAppBar({
    super.key,
    required this.topInset,
    required this.onClose,
    this.actions = const [],
  });

  final double topInset;
  final VoidCallback onClose;
  final List<Widget> actions;

  static const double comfortTop = 12;
  static const double toolbarHeight = 56;

  @override
  Size get preferredSize =>
      Size.fromHeight(topInset + comfortTop + toolbarHeight);

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      padding: EdgeInsets.only(top: topInset + comfortTop),
      child: AppBar(
        primary: false,
        toolbarHeight: toolbarHeight,
        backgroundColor: Colors.black,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: Colors.white,
        leadingWidth: 60,
        leading: IconButton(
          key: const ValueKey('media-viewer-close'),
          onPressed: onClose,
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        actions: [
          ...actions,
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// Videyo an gran plan, menm jan ak foto: tap sou bul la louvri l
/// plen ekran, jwe touswit, tap ankò mete poz, X fèmen.
class _VideoViewerPage extends StatefulWidget {
  const _VideoViewerPage({required this.message});
  final ChatMessage message;
  @override
  State<_VideoViewerPage> createState() => _VideoViewerPageState();
}

class _VideoViewerPageState extends State<_VideoViewerPage> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _error = false;
  String? _cachedPath;

  @override
  void initState() {
    super.initState();
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      final uid = ChatService.instance.myId ?? '';
      final ext = widget.message.mediaExtension ?? 'mp4';
      var localPath = widget.message.localMediaPath;
      if ((localPath == null || localPath.isEmpty) && uid.isNotEmpty) {
        final hit = await OfflineMediaCache.instance
            .cachedFile(uid, 'video', widget.message.id, extension: ext);
        if (hit != null) localPath = hit.path;
      }
      _cachedPath = localPath;
      VideoPlayerController controller;
      if (localPath != null && localPath.isNotEmpty) {
        controller = VideoPlayerController.file(File(localPath));
      } else {
        var url =
            await R2MediaService.instance.resolve(widget.message.mediaUrl);
        if (url == null || url.isEmpty) {
          url = await R2MediaService.instance
              .resolve(widget.message.mediaUrl, forceRefresh: true);
        }
        if (url == null || url.isEmpty) throw StateError('no_url');
        // Gade = telechaje nan kach la pou offline (LRU 250 MB).
        if (uid.isNotEmpty) {
          unawaited(OfflineMediaCache.instance
              .download(uid, 'video', widget.message.id, url, extension: ext));
        }
        controller = VideoPlayerController.networkUrl(Uri.parse(url));
      }
      _controller = controller;
      await controller.initialize().timeout(const Duration(seconds: 15));
      await controller
          .seekTo(Duration(milliseconds: widget.message.mediaStartMs));
      controller.setLooping(true);
      await controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: KenMediaViewerAppBar(
        topInset: MediaQuery.viewPaddingOf(context).top,
        onClose: () => safePop(context),
        actions: [
          // San kach + san net: ikòn download la kache, mesaj
          // koneksyon an parèt anba a pito.
          if (!_error)
            SaveToGalleryButton(
              mediaUrl: widget.message.mediaUrl,
              localPath: _cachedPath ?? widget.message.localMediaPath,
              isVideo: true,
              viewOnce: widget.message.viewOnce,
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: _error
              ? Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      OfflineMediaCache.isExpiredMedia(widget.message.createdAt)
                          ? Icons.timer_off_outlined
                          : Icons.error_outline_rounded,
                      color: Colors.white54,
                      size: 52),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Text(
                        OfflineMediaCache.isExpiredMedia(
                                widget.message.createdAt)
                            ? AppSettings.instance.t('mediaExpired')
                            : OfflineMediaCache.videoNeedsConnectionMessage,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white70)),
                  ),
                ])
              : (!_ready || controller == null)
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
                        aspectRatio: controller.value.aspectRatio == 0
                            ? 16 / 9
                            : controller.value.aspectRatio,
                        child: VideoPlayer(controller),
                      ),
                    ),
        ),
      ),
    );
  }
}

/// Foto an gran plan, tout moun ka louvri l.
class _PhotoViewerPage extends StatelessWidget {
  const _PhotoViewerPage({
    required this.url,
    this.localPath,
    this.viewOnce = false,
    this.createdAt,
  });
  final String url;
  final String? localPath;
  final DateTime? createdAt;

  /// Vue unique: bouton sove a absan nèt.
  final bool viewOnce;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: KenMediaViewerAppBar(
        topInset: MediaQuery.viewPaddingOf(context).top,
        onClose: () => safePop(context),
        actions: [
          SaveToGalleryButton(
            mediaUrl: url,
            localPath: localPath,
            isVideo: false,
            viewOnce: viewOnce,
          ),
        ],
      ),
      // SafeArea anba: ba navigasyon Android la pa janm koupe
      // ni defòme anba foto a (Kendy 2026-12-26); foto antye
      // an contain nan espas ki rete a.
      body: SafeArea(
        top: false,
        child: SizedBox.expand(
          child: InteractiveViewer(
            child: CachedNetImage(
              url: url,
              fit: BoxFit.contain,
              cacheWidth: 1440,
              errorWidget: createdAt != null &&
                      OfflineMediaCache.isExpiredMedia(createdAt!)
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.timer_off_outlined,
                                color: Colors.white54, size: 52),
                            const SizedBox(height: 10),
                            Text(
                              AppSettings.instance.t('mediaExpired'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

/// Aperçu foto anvan voye, ak lejand plizyè liy.
class _ChatPhotoPage extends StatefulWidget {
  const _ChatPhotoPage({
    required this.dark,
    required this.files,
    required this.onSend,
  });

  final bool dark;
  final List<XFile> files;
  final Future<void> Function(String caption, bool viewOnce) onSend;

  @override
  State<_ChatPhotoPage> createState() => _ChatPhotoPageState();
}

class _ChatPhotoPageState extends State<_ChatPhotoPage> {
  final _caption = TextEditingController();
  bool _sending = false;
  bool _viewOnce = false;
  int _index = 0;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      // onSend mete bul optimiste a nan ke a epi retounen: preview
      // a fèmen touswit, upload la kontinye an background.
      await widget.onSend(_caption.text.trim(), _viewOnce);
      if (mounted) safePop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        final raw = e.toString().toLowerCase();
        final blocked = raw.contains('42501') ||
            raw.contains('row-level security') ||
            raw.contains('policy');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppSettings.instance.t(
                blocked ? 'cannotMessageBlocked' : 'error',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: _sending ? null : () => safePop(context, false),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        title: widget.files.length > 1
            ? Text(
                '${_index + 1} / ${widget.files.length}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              )
            : null,
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                PageView.builder(
                  itemCount: widget.files.length,
                  onPageChanged: (i) => setState(() => _index = i),
                  itemBuilder: (context, i) => Center(
                    child: Image.file(
                      File(widget.files[i].path),
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                _ViewOnceOverlay(
                  armed: _viewOnce,
                  onToggle: () => setState(() => _viewOnce = !_viewOnce),
                ),
              ],
            ),
          ),
          Container(
            color: p.bar,
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              10 + MediaQuery.of(context).padding.bottom,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.field,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: TextField(
                      controller: _caption,
                      minLines: 1,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      style: TextStyle(fontSize: 16, color: p.fg),
                      decoration: InputDecoration(
                        hintText: t('addCaption'),
                        hintStyle: TextStyle(fontSize: 16, color: p.sub),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          18,
                          14,
                          18,
                          14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _sending
                    ? const SizedBox(
                        width: 52,
                        height: 52,
                        child: Center(
                          child: CircularProgressIndicator(color: _blue),
                        ),
                      )
                    : _SendButton(onTap: _send),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Vue unique sou foto/videyo seleksyone a selman (Kendy, 1.0.4 final):
/// bouton « 1 » aksesib sou medya a + ti banye yon liy le aktive.
/// Non piblik pou tès/foto (menm widget la).
typedef ViewOnceOverlay = _ViewOnceOverlay;

class _ViewOnceOverlay extends StatefulWidget {
  const _ViewOnceOverlay({required this.armed, required this.onToggle});

  final bool armed;
  final VoidCallback onToggle;

  @override
  State<_ViewOnceOverlay> createState() => _ViewOnceOverlayState();
}

class _ViewOnceOverlayState extends State<_ViewOnceOverlay> {
  Timer? _bannerTimer;
  bool _showBanner = false;

  @override
  void dispose() {
    _bannerTimer?.cancel();
    super.dispose();
  }

  void _tap() {
    final turningOn = !widget.armed;
    widget.onToggle();
    _bannerTimer?.cancel();
    if (turningOn) {
      // Mesaj la paret 3 segond selman apre li soti (Kendy).
      setState(() => _showBanner = true);
      _bannerTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showBanner = false);
      });
    } else {
      setState(() => _showBanner = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final armed = widget.armed;
    final t = AppSettings.instance.t;
    return Stack(
      children: [
        Positioned(
          right: 14,
          bottom: 14,
          child: Semantics(
            button: true,
            label: t('viewOnce'),
            child: Tooltip(
              message: t('viewOnce'),
              child: GestureDetector(
                key: const ValueKey('view-once-toggle'),
                onTap: _tap,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  width: 50,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: armed
                        ? const LinearGradient(
                            colors: [Color(0xFF2F7CF6), Color(0xFF8B7CF0)],
                          )
                        : null,
                    color: armed ? null : Colors.black.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: armed
                          ? Colors.transparent
                          : Colors.white.withValues(alpha: 0.85),
                      width: 1.8,
                    ),
                  ),
                  alignment: Alignment.center,
                  // « 1× » klè: vue unique, yon sèl fwa.
                  child: const Text(
                    '1×',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 66,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 320),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.35),
                  end: Offset.zero,
                ).animate(
                  CurvedAnimation(
                    parent: animation,
                    curve: Curves.easeOutCubic,
                  ),
                ),
                child: child,
              ),
            ),
            child: !_showBanner
                ? const SizedBox.shrink(key: ValueKey('view-once-off'))
                : Container(
                    key: const ValueKey('view-once-banner'),
                    padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF2F7CF6), Color(0xFF8B7CF0)],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    // Yon sel liy, teks la paret net (Kendy):
                    // FittedBox la retresi l olye li koupe l.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        t('viewOnceBanner'),
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

/// Timeline trim 15 segond la: TOUJOU vizib, menm si videyo a
/// pi kout pase 15 segond (lè sa a tout videyo a chwazi, li pa
/// deplase). Etikèt tan yo: kòmansman / 15s / fen.
class ChatTrimTimeline extends StatelessWidget {
  const ChatTrimTimeline({
    super.key,
    required this.durationMs,
    required this.startMs,
    required this.onChanged,
  });

  final int durationMs;
  final int startMs;
  final ValueChanged<int> onChanged;

  String _fmt(int ms) {
    final sec = ms ~/ 1000;
    return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final movable = durationMs > 15000;
    final maxStart = movable ? durationMs - 15000 : 0;
    final start = startMs.clamp(0, maxStart);
    return Padding(
      key: const ValueKey('chat-trim-timeline'),
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 2),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              // Dezaktive (videyo kout): timeline lan rete vizib.
              disabledActiveTrackColor: _blue.withValues(alpha: 0.45),
              disabledInactiveTrackColor: Colors.white24,
              disabledThumbColor: _blue.withValues(alpha: 0.65),
              trackHeight: 5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 10),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
            ),
            child: Slider(
              value: start.toDouble(),
              min: 0,
              max: movable ? maxStart.toDouble() : 1,
              activeColor: _blue,
              inactiveColor: Colors.white24,
              onChanged: movable ? (value) => onChanged(value.round()) : null,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fmt(start),
                  style: const TextStyle(
                    color: _blue,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Text(
                  '15s',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  _fmt(start + (durationMs < 15000 ? durationMs : 15000)),
                  style: const TextStyle(
                    color: _blue,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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

/// Aperçu videyo ak trim: chwazi pati 15 segond pou voye a.
class _ChatVideoPage extends StatefulWidget {
  const _ChatVideoPage({
    required this.dark,
    required this.file,
    required this.onSend,
  });

  final bool dark;
  final XFile file;
  final Future<void> Function(String caption, int startMs, bool viewOnce)
      onSend;

  @override
  State<_ChatVideoPage> createState() => _ChatVideoPageState();
}

class _ChatVideoPageState extends State<_ChatVideoPage> {
  final _caption = TextEditingController();
  VideoPlayerController? _controller;
  int _startMs = 0;
  int _durationMs = 0;
  bool _sending = false;
  bool _viewOnce = false;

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
      setState(() => _durationMs = controller.value.duration.inMilliseconds);
      await controller.play();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
        );
        safePop(context, false);
      }
    }
  }

  void _onTick() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    final posMs = controller.value.position.inMilliseconds;
    final totalMs = controller.value.duration.inMilliseconds;
    final reachedTrimEnd = posMs >= _startMs + 15000;
    final reachedVideoEnd =
        totalMs > 0 && !controller.value.isPlaying && posMs >= totalMs - 120;
    if (reachedTrimEnd || reachedVideoEnd) {
      controller.seekTo(Duration(milliseconds: _startMs));
      controller.play();
    }
  }

  @override
  void dispose() {
    _caption.dispose();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending) return;
    setState(() => _sending = true);
    try {
      await widget.onSend(_caption.text.trim(), _startMs, _viewOnce);
      if (mounted) safePop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        final raw = e.toString().toLowerCase();
        final blocked = raw.contains('42501') ||
            raw.contains('row-level security') ||
            raw.contains('policy');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppSettings.instance.t(
                blocked ? 'cannotMessageBlocked' : 'error',
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: _sending ? null : () => safePop(context, false),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
        title: Text(
          t('trimVideoChat'),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: ready
                      ? AspectRatio(
                          aspectRatio: controller.value.aspectRatio,
                          child: VideoPlayer(controller),
                        )
                      : const CircularProgressIndicator(color: _blue),
                ),
                _ViewOnceOverlay(
                  armed: _viewOnce,
                  onToggle: () => setState(() => _viewOnce = !_viewOnce),
                ),
              ],
            ),
          ),
          // Timeline lan toujou vizib (menm videyo kout).
          ChatTrimTimeline(
            durationMs: _durationMs,
            startMs: _startMs,
            onChanged: (value) {
              setState(() {
                _startMs = clampTrimStartMs(value, _durationMs);
              });
              controller?.seekTo(Duration(milliseconds: _startMs));
            },
          ),
          Container(
            color: p.bar,
            padding: EdgeInsets.fromLTRB(
              14,
              10,
              14,
              10 + MediaQuery.of(context).padding.bottom,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: p.field,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: TextField(
                      controller: _caption,
                      // Klavye a pa louvri otomatik: moun lan
                      // chwazi pati 15 segond la anvan.
                      autofocus: false,
                      minLines: 1,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      style: TextStyle(fontSize: 16, color: p.fg),
                      decoration: InputDecoration(
                        hintText: t('addCaption'),
                        hintStyle: TextStyle(fontSize: 16, color: p.sub),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.fromLTRB(
                          18,
                          14,
                          18,
                          14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _sending
                    ? const SizedBox(
                        width: 52,
                        height: 52,
                        child: Center(
                          child: CircularProgressIndicator(color: _blue),
                        ),
                      )
                    : _SendButton(onTap: _send),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fond d'écran diskisyon yo: preset gradyan modèn oswa foto moun lan.
class WallpaperPreset {
  const WallpaperPreset(this.key, this.colors, {this.asset});
  final String key;
  final List<Color> colors;
  final String? asset;
}

const wallpaperPresets = <WallpaperPreset>[
  WallpaperPreset('default', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)]),
  WallpaperPreset('blue', [Color(0xFFDCEBFF), Color(0xFFB9D4FF)]),
  WallpaperPreset('violet', [Color(0xFFE9E2FF), Color(0xFFD3C2FF)]),
  WallpaperPreset('emerald', [Color(0xFFD9F5E7), Color(0xFFA9E8C8)]),
  WallpaperPreset('rose', [Color(0xFFFFE3EC), Color(0xFFFFC2D4)]),
  WallpaperPreset('sand', [Color(0xFFF6EBDD), Color(0xFFEAD9BE)]),
  WallpaperPreset('dark', [Color(0xFF17171B), Color(0xFF232329)]),
  WallpaperPreset('ocean', [Color(0xFFD6F0FF), Color(0xFF8FD0F2)]),
  WallpaperPreset('sunset', [Color(0xFFFFE3C2), Color(0xFFFFB3A7)]),
  WallpaperPreset('mint', [Color(0xFFE2FFF2), Color(0xFFB2F2D8)]),
  WallpaperPreset('peach', [Color(0xFFFFEFE6), Color(0xFFFFD9C4)]),
  WallpaperPreset('lavande', [Color(0xFFEDE7FF), Color(0xFFC9B8FF)]),
  WallpaperPreset('berry', [Color(0xFFFFE0F0), Color(0xFFF2A7C3)]),
  WallpaperPreset('graphite', [Color(0xFF2A2D34), Color(0xFF17191F)]),
  WallpaperPreset('nuit-bleue', [Color(0xFF16264D), Color(0xFF0B1226)]),
  WallpaperPreset(
      'photo1',
      [
        Color(0xFFF7F7F9),
        Color(0xFFEFF3FB),
      ],
      asset: 'assets/images/chat_bg_1.jpg'),
  WallpaperPreset(
      'photo2',
      [
        Color(0xFFF7F7F9),
        Color(0xFFEFF3FB),
      ],
      asset: 'assets/images/chat_bg_2.jpg'),
  WallpaperPreset(
      'photo3',
      [
        Color(0xFFF7F7F9),
        Color(0xFFEFF3FB),
      ],
      asset: 'assets/images/chat_bg_3.jpg'),
  WallpaperPreset(
      'photo4',
      [
        Color(0xFFF7F7F9),
        Color(0xFFEFF3FB),
      ],
      asset: 'assets/images/chat_bg_4.jpg'),
  WallpaperPreset(
      'photo5',
      [
        Color(0xFFF7F7F9),
        Color(0xFFEFF3FB),
      ],
      asset: 'assets/images/chat_bg_5.jpg'),
];

/// Foto fond la: ansyen URL Supabase (`http...`) oswa nouvo
/// referans R2 (`r2://chat/...`, CachedNetImage rezoud li).
/// San `r2://` la, foto galri a te toujou tonbe sou defò a.
bool isWallpaperPhoto(String value) =>
    value.startsWith('http') || value.startsWith('r2://');

BoxDecoration wallpaperDecoration(String value, bool dark) {
  if (isWallpaperPhoto(value)) {
    // Foto fond la pase pa CachedNetImage (kach disk) nan paj la.
    return const BoxDecoration();
  }
  final key = value.startsWith('preset:')
      ? value.substring('preset:'.length)
      : 'default';
  final preset = wallpaperPresets.firstWhere(
    (p) => p.key == key,
    orElse: () => wallpaperPresets.first,
  );
  if (preset.asset != null) {
    return BoxDecoration(
      image: DecorationImage(
        image: AssetImage(preset.asset!),
        fit: BoxFit.cover,
        colorFilter: ColorFilter.mode(
          Colors.white.withValues(alpha: dark ? 0.08 : 0.18),
          BlendMode.lighten,
        ),
      ),
    );
  }
  final colors = dark && key == 'default'
      ? const [Color(0xFF0B0B0D), Color(0xFF141417)]
      : preset.colors;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: colors,
    ),
  );
}

/// Ekran verrouillage: yo mande modpas la oswa mo kle a anvan antre.
class _LockScreen extends StatefulWidget {
  const _LockScreen({
    required this.dark,
    required this.name,
    required this.photoUrl,
    required this.onUnlock,
  });

  final bool dark;
  final String name;
  final String? photoUrl;
  final Future<bool> Function(String secret) onUnlock;

  @override
  State<_LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<_LockScreen> {
  final _secret = TextEditingController();
  bool _checking = false;
  bool _wrong = false;

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  Future<void> _tryUnlock() async {
    if (_secret.text.isEmpty) return;
    setState(() {
      _checking = true;
      _wrong = false;
    });
    final ok = await widget.onUnlock(_secret.text);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _wrong = !ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            PersonAvatar(
              name: widget.name,
              radius: 44,
              photoUrl: widget.photoUrl,
            ),
            const SizedBox(height: 18),
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: _blue.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_rounded, size: 27, color: _blue),
            ),
            const SizedBox(height: 14),
            Text(
              t('lockedTitle'),
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: p.fg,
              ),
            ),
            const SizedBox(height: 6),
            Text(widget.name, style: TextStyle(fontSize: 15, color: p.sub)),
            const SizedBox(height: 24),
            Container(
              decoration: BoxDecoration(
                color: p.field,
                borderRadius: BorderRadius.circular(26),
                border: _wrong
                    ? Border.all(color: const Color(0xFFEF4444), width: 1.4)
                    : null,
              ),
              child: TextField(
                controller: _secret,
                obscureText: true,
                textAlign: TextAlign.center,
                onSubmitted: (_) => _tryUnlock(),
                style: TextStyle(fontSize: 17, color: p.fg),
                decoration: InputDecoration(
                  hintText: t('enterLockSecret'),
                  hintStyle: TextStyle(fontSize: 16, color: p.sub),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 16,
                  ),
                ),
              ),
            ),
            if (_wrong) ...[
              const SizedBox(height: 10),
              Text(
                t('wrongLockSecret'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFEF4444),
                ),
              ),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                onPressed: _checking ? null : _tryUnlock,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(27),
                  ),
                ),
                child: _checking
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        t('unlock'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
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

/// Bannyè blokaj: ou bloke moun sa a, bouton debloke.
class _BlockedBanner extends StatelessWidget {
  const _BlockedBanner({required this.dark, required this.onUnblock});
  final bool dark;
  final VoidCallback onUnblock;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    return Container(
      color: p.bar,
      padding: EdgeInsets.fromLTRB(
        18,
        12,
        18,
        12 + MediaQuery.of(context).padding.bottom,
      ),
      child: Row(
        children: [
          const Icon(Icons.block_rounded, size: 22, color: Color(0xFFEF4444)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              t('blockedBanner'),
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: p.fg,
              ),
            ),
          ),
          FilledButton(
            onPressed: onUnblock,
            style: FilledButton.styleFrom(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
            ),
            child: Text(t('unblock')),
          ),
        ],
      ),
    );
  }
}

/// Pwoteksyon screenshot vue unique: FLAG_SECURE Android la
/// bloke screenshot, anrejistreman ekran ak aperçu Recents
/// pandan medya a vizib. Aktive anvan viewer a louvri,
/// dezaktive apre li fèmen — rès app la pa afekte.
class _SecureScreen {
  static const _channel = MethodChannel('ken_messenger/secure');

  static Future<void> set(bool secure) async {
    try {
      await _channel.invokeMethod<void>('setSecure', {'secure': secure});
    } catch (_) {
      // Platfòm san kanal la: vue unique la kontinye mache.
    }
  }
}

/// Pwen 9: kat we-yon-sel-fwa a anvan louvri.
class _ViewOnceCard extends StatefulWidget {
  const _ViewOnceCard({
    required this.message,
    required this.mine,
    required this.dark,
  });
  final ChatMessage message;
  final bool mine;
  final bool dark;

  @override
  State<_ViewOnceCard> createState() => _ViewOnceCardState();
}

class _ViewOnceCardState extends State<_ViewOnceCard> {
  bool _opening = false;

  Future<void> _open() async {
    // Moun ki voye l la pa ka louvri l: klike a pa konsome
    // vue unique la, se lot moun lan selman ki louvri l.
    if (widget.mine || _opening) return;
    setState(() => _opening = true);
    final t = AppSettings.instance.t;
    try {
      final url = await ChatService.instance.openViewOnce(widget.message);
      if (!mounted) return;
      if (url == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('viewOnceOpened'))));
        return;
      }
      switch (widget.message.kind) {
        case 'photo':
          await _SecureScreen.set(true);
          try {
            if (mounted) {
              await safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _PhotoViewerPage(url: url, viewOnce: true),
                ),
              );
            }
          } finally {
            await _SecureScreen.set(false);
          }
          unawaited(ChatService.instance.deleteViewOnceMedia(url));
        case 'video':
          await _SecureScreen.set(true);
          try {
            if (mounted) {
              await safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => _ViewOnceVideoPage(url: url),
                ),
              );
            }
          } finally {
            await _SecureScreen.set(false);
          }
          unawaited(ChatService.instance.deleteViewOnceMedia(url));
        case 'voice':
          await _SecureScreen.set(true);
          await VoicePlayerService.instance.toggle(
            messageId: widget.message.id,
            url: url,
            localPath: null,
            durationMs: widget.message.durationMs,
            conversationId: widget.message.conversationId,
          );
          unawaited(
            Future<void>.delayed(
              Duration(milliseconds: widget.message.durationMs + 3000),
              () async {
                await _SecureScreen.set(false);
                await ChatService.instance.deleteViewOnceMedia(url);
              },
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final icon = switch (widget.message.kind) {
      'photo' => Icons.image_outlined,
      'video' => Icons.videocam_outlined,
      _ => Icons.mic_none_rounded,
    };
    return Semantics(
      button: true,
      label: t('viewOnceTap'),
      child: GestureDetector(
        key: const ValueKey('view-once-card'),
        onTap: _open,
        child: Container(
          width: 232,
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF2F7CF6), Color(0xFF8B7CF0)],
            ),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.22),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.8),
                    ),
                    alignment: Alignment.center,
                    child: const Text(
                      '1',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Icon(icon, color: Colors.white, size: 24),
                  const Spacer(),
                  if (_opening)
                    const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                t('viewOnce'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                t('viewOnceTap'),
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.88),
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ViewOnceOpenedLabel extends StatelessWidget {
  const _ViewOnceOpenedLabel({required this.textColor});
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: textColor.withValues(alpha: 0.45),
              width: 1.6,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            '1',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: textColor.withValues(alpha: 0.65),
            ),
          ),
        ),
        const SizedBox(width: 9),
        Flexible(
          child: Text(
            t('viewOnceOpened'),
            style: TextStyle(
              fontSize: 14.5,
              fontStyle: FontStyle.italic,
              color: textColor.withValues(alpha: 0.75),
            ),
          ),
        ),
      ],
    );
  }
}

class _ViewOnceVideoPage extends StatefulWidget {
  const _ViewOnceVideoPage({required this.url});
  final String url;

  @override
  State<_ViewOnceVideoPage> createState() => _ViewOnceVideoPageState();
}

class _ViewOnceVideoPageState extends State<_ViewOnceVideoPage> {
  VideoPlayerController? _controller;

  @override
  void initState() {
    super.initState();
    unawaited(_init());
  }

  Future<void> _init() async {
    final resolved = await R2MediaService.instance.resolve(widget.url);
    if (!mounted || resolved == null || resolved.isEmpty) return;
    final controller = VideoPlayerController.networkUrl(Uri.parse(resolved));
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted) return;
      setState(() {});
      await controller.play();
    } catch (_) {}
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar:
          AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
      body: Center(
        child: controller != null && controller.value.isInitialized
            ? AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              )
            : const CircularProgressIndicator(color: Colors.white),
      ),
    );
  }
}

/// Pwen 3: kat kontak la — non, foto pwofil, nimewo, anrejistre / ekri.
class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.message,
    required this.mine,
    required this.dark,
  });
  final ChatMessage message;
  final bool mine;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final card = decodeContactCard(message.body);
    final fg = mine ? Colors.white : _Palette(dark).otherText;
    if (card == null) {
      return Text(message.body, style: TextStyle(fontSize: 16, color: fg));
    }
    return SizedBox(
      width: 248,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              PersonAvatar(
                name: card.name,
                radius: 24,
                photoUrl: message.mediaUrl,
                openOnTap: true,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.phone,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: fg.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('contact-card-save'),
                  onPressed: () async {
                    try {
                      await AuthService.instance
                          .saveContact(name: card.name, phone: card.phone);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(t('contactSaved'))),
                        );
                      }
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(t('error'))),
                        );
                      }
                    }
                  },
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
                  label: Text(t('save')),
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  key: const ValueKey('contact-card-message'),
                  onPressed: () async {
                    final profile = await AuthService.instance
                        .findProfileByPhone(card.phone)
                        .catchError((_) => null);
                    if (!context.mounted) return;
                    if (profile == null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(t('notFound'))),
                      );
                      return;
                    }
                    await safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ChatPage(
                          dark: dark,
                          otherId: profile['id'].toString(),
                          name: card.name,
                          phone: card.phone,
                          photoUrl: profile['photo_url']?.toString() ??
                              message.mediaUrl,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                  label: Text(t('messageContact')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: fg,
                    side: BorderSide(color: fg.withValues(alpha: 0.3)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Pwen 7: kat dokiman an — non fichye, gwosè, peze louvri.
class _DocumentCard extends StatelessWidget {
  const _DocumentCard({
    required this.message,
    required this.mine,
    required this.dark,
  });
  final ChatMessage message;
  final bool mine;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = mine ? Colors.white : _Palette(dark).otherText;
    final mb = message.durationMs / (1024 * 1024);
    final size = message.durationMs <= 0
        ? ''
        : mb >= 1
            ? '${mb.toStringAsFixed(1)} Mo'
            : '${(message.durationMs / 1024).round()} Ko';
    return Semantics(
      button: true,
      label: message.body,
      child: GestureDetector(
        key: const ValueKey('document-card'),
        onTap: () async {
          final url = message.mediaUrl;
          if (url == null || url.isEmpty) return;
          final resolved = await R2MediaService.instance.resolve(url);
          if (resolved == null || resolved.isEmpty) return;
          await launchUrl(
            Uri.parse(resolved),
            mode: LaunchMode.externalApplication,
          );
        },
        child: SizedBox(
          width: 248,
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.description_rounded,
                  color: Color(0xFFF59E0B),
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      message.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    if (size.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        size,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: fg.withValues(alpha: 0.65),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(
                Icons.download_rounded,
                size: 20,
                color: fg.withValues(alpha: 0.55),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pwen 4: mesaj apel manke a — ti ikon moden, rele anko, siprime
/// pa menu mesaj la (pou mwen, toude moun yo).
class _MissedCallCard extends StatelessWidget {
  const _MissedCallCard({
    required this.message,
    required this.mine,
    required this.dark,
    required this.textColor,
    required this.otherId,
    required this.otherName,
    required this.otherPhone,
    required this.otherPhotoUrl,
  });
  final ChatMessage message;
  final bool mine;
  final bool dark;

  /// Koulè tèks bul la (tèm lan): Appel manqué a rete lizib
  /// sou Noir Classic ak lòt tèm fonse yo.
  final Color textColor;
  final String otherId;
  final String otherName;
  final String otherPhone;
  final String? otherPhotoUrl;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final video = missedCallIsVideo(message.body);
    final fg = textColor;
    return SizedBox(
      width: 232,
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0xFFEF4444).withValues(alpha: 0.22),
              shape: BoxShape.circle,
            ),
            child: Icon(
              video ? Icons.videocam_off_rounded : Icons.phone_missed_rounded,
              color: const Color(0xFFEF4444),
              size: 20,
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t(video ? 'missedVideoCall' : 'missedCall'),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
          Semantics(
            button: true,
            label: t('callBack'),
            child: IconButton(
              key: const ValueKey('missed-call-back'),
              tooltip: t('callBack'),
              onPressed: otherId.isEmpty
                  ? null
                  : () => CallService.instance.startCall(
                        context: context,
                        callType: video ? CallType.video : CallType.audio,
                        phone: otherPhone,
                        calleeId: otherId,
                        displayName: otherName,
                        photoUrl: otherPhotoUrl,
                      ),
              icon: Icon(
                video ? Icons.videocam_rounded : Icons.call_rounded,
                color: _blue,
                size: 23,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pwen 3: selekte kontak la — anrejistre yo + kontak telefon yo.
class _ContactPickerPage extends StatefulWidget {
  const _ContactPickerPage({required this.dark});
  final bool dark;

  @override
  State<_ContactPickerPage> createState() => _ContactPickerPageState();
}

class _ContactPickerPageState extends State<_ContactPickerPage> {
  String _query = '';

  /// Seleksyon miltip la: telefòn -> kontak (lòd seleksyon an
  /// rete, rechèch la pa efase sa ki deja koche).
  final Map<String,
          ({String name, String phone, String? photoUrl, String? profileId})>
      _selected = {};

  @override
  void initState() {
    super.initState();
    PhoneContactsService.instance.init();
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bar,
        foregroundColor: p.fg,
        elevation: 0,
        title: Text(
          t('sendContact'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Container(
              decoration: BoxDecoration(
                color: p.field,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                onChanged: (value) => setState(() => _query = value),
                style: TextStyle(color: p.fg, fontSize: 15.5),
                decoration: InputDecoration(
                  hintText: t('searchHint'),
                  hintStyle: TextStyle(color: p.sub, fontSize: 15.5),
                  prefixIcon: Icon(Icons.search_rounded, color: p.sub),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: AuthService.instance.contactsStream(),
              builder: (context, snapshot) {
                return ValueListenableBuilder<PhoneContactsState>(
                  valueListenable: PhoneContactsService.instance.state,
                  builder: (context, phoneState, _) {
                    final byPhone = <String,
                        ({
                      String name,
                      String phone,
                      String? photoUrl,
                      String? profileId
                    })>{};
                    for (final c in snapshot.data ?? const []) {
                      final phone = c['contact_phone']?.toString() ?? '';
                      if (phone.isEmpty) continue;
                      byPhone[phone] = (
                        name: c['contact_name']?.toString() ?? phone,
                        phone: phone,
                        photoUrl: c['photo_url']?.toString(),
                        profileId: c['profile_id']?.toString(),
                      );
                    }
                    for (final e in phoneState.entries) {
                      byPhone.putIfAbsent(
                        e.phone,
                        () => (
                          name: e.name,
                          phone: e.phone,
                          photoUrl: e.photoUrl,
                          profileId: e.profileId,
                        ),
                      );
                    }
                    final q = _query.trim().toLowerCase();
                    final items = byPhone.values
                        .where((e) =>
                            q.isEmpty ||
                            e.name.toLowerCase().contains(q) ||
                            e.phone.contains(q))
                        .toList()
                      ..sort((a, b) =>
                          a.name.toLowerCase().compareTo(b.name.toLowerCase()));
                    if (items.isEmpty) {
                      return Center(
                        child: Text(t('noContacts'),
                            style: TextStyle(color: p.sub, fontSize: 15)),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.only(bottom: 24),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final item = items[i];
                        final checked = _selected.containsKey(item.phone);
                        void toggle() => setState(() {
                              if (checked) {
                                _selected.remove(item.phone);
                              } else {
                                _selected[item.phone] = item;
                              }
                            });
                        return ListTile(
                          leading: PersonAvatar(
                            name: item.name,
                            radius: 23,
                            photoUrl: item.photoUrl,
                          ),
                          title: Text(
                            item.name,
                            style: TextStyle(
                              color: p.fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle:
                              Text(item.phone, style: TextStyle(color: p.sub)),
                          trailing: Checkbox(
                            value: checked,
                            activeColor: const Color(0xFF2563EB),
                            onChanged: (_) => toggle(),
                          ),
                          onTap: toggle,
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('contact-send-multi'),
                  onPressed: _selected.isEmpty
                      ? null
                      : () => safePop(context, _selected.values.toList()),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(
                    '${t('send')} (${_selected.length})',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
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
