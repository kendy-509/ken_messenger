import 'dart:async';
import 'dart:io';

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
import 'call_models.dart';
import 'call_service.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'game_page.dart';
import 'game_service.dart';
import 'push_service.dart';
import 'contact_display.dart';
import 'status_page.dart' show StatusViewerPage;
import 'status_service.dart';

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
  Color get otherBubble => dark ? const Color(0xFF232329) : Colors.white;
  Color get otherText => dark ? Colors.white : const Color(0xFF111114);
}

String formatChatTime(DateTime time) {
  final h = time.hour.toString().padLeft(2, '0');
  final m = time.minute.toString().padLeft(2, '0');
  return '$h:$m';
}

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

class _ChatPageState extends State<ChatPage> {
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  String? _conversationId;
  Stream<List<ChatMessage>>? _messagesStream;
  Stream<GameSession?>? _gameStream;
  String? _gameStreamConvId;
  ChatPresence? _presence;
  Timer? _typingTimer;
  ChatMessage? _replyTo;
  bool _hasText = false;
  bool _loading = true;
  bool _failed = false;
  String _wallpaper = 'default';
  bool _blockedByMe = false;
  bool _hasLock = false;
  bool _unlocked = true;
  String? _lastBottomMessageId;
  bool _didInitialScroll = false;
  bool _markingRead = false;
  bool _bannerDismissed = false;
  String? _otherPublicName;
  String? _otherPhotoUrl;

  String get _myId => ChatService.instance.myId ?? '';

  void _onContactsChanged() {
    if (mounted) setState(() {});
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
    unawaited(AuthService.instance.loadContactNamesByPhone());
    _composer.addListener(_onComposerChanged);
    PushService.activeConversationId = _conversationId;
    // Si la discussion est déjà en cache et connue comme non verrouillée,
    // on affiche immédiatement les messages existants (0 flash, 0 écran vide).
    AdminService.instance.loadAdminIds();
    if (widget.support && widget.conversationId != null) {
      _conversationId = widget.conversationId;
      PushService.activeConversationId = _conversationId;
      _messagesStream =
          ChatService.instance.messagesStream(widget.conversationId!);
      _hasLock = false;
      _unlocked = true;
      _loading = false;
    }
    final cachedConvId = widget.support
        ? null
        : ChatService.instance.cachedConversationId(widget.otherId);
    if (cachedConvId != null) {
      final cachedLock = ChatService.instance.cachedHasLock(cachedConvId);
      final cachedMsgs = ChatService.instance.cachedMessages(cachedConvId);
      if (cachedLock == false && cachedMsgs != null) {
        _conversationId = cachedConvId;
        PushService.activeConversationId = cachedConvId;
        _messagesStream = ChatService.instance.messagesStream(cachedConvId);
        _wallpaper =
            ChatService.instance.cachedWallpaper(cachedConvId) ?? 'default';
        _blockedByMe =
            ChatService.instance.cachedBlocked(widget.otherId) ?? false;
        _hasLock = false;
        _unlocked = true;
        _loading = false;
      }
    }
    _open();
  }

  Future<void> _open() async {
    try {
      final convId = _conversationId ??
          (widget.support
              ? await AdminService.instance.supportConversationId()
              : await ChatService.instance.conversationWith(widget.otherId));
      if (!mounted) return;
      _messagesStream ??= ChatService.instance.messagesStream(convId);

      final results = await Future.wait<dynamic>([
        ChatService.instance.wallpaper(convId),
        ChatService.instance.isBlockedByMe(widget.otherId),
        ChatService.instance.hasLock(convId),
        ChatService.instance.contactBannerDismissed(convId),
        AuthService.instance
            .findProfileByPhone(widget.phone)
            .catchError((_) => null),
      ]);
      if (!mounted) return;

      final wallpaper = results[0] as String;
      // Chan admin lan: pa gen verrouillage, pa gen blokaj pèsonèl,
      // pa gen banyè kontak — se yon chan ofisyèl apa.
      final blocked = widget.support ? false : results[1] as bool;
      final hasLock = widget.support ? false : results[2] as bool;
      final bannerDismissed = widget.support ? true : results[3] as bool;
      final otherProfile = results[4] as Map<String, dynamic>?;

      PushService.activeConversationId = convId;
      setState(() {
        _conversationId = convId;
        _wallpaper = wallpaper;
        _blockedByMe = blocked;
        _hasLock = hasLock;
        _unlocked = !hasLock;
        _bannerDismissed = bannerDismissed;
        _otherPublicName = otherProfile?['display_name']?.toString();
        _otherPhotoUrl = otherProfile?['photo_url']?.toString();
        _loading = false;
      });
      _presence ??= ChatPresence(convId)..start(_myId);
      if (!hasLock) {
        unawaited(ChatService.instance.markRead(convId));
      }
    } catch (_) {
      if (mounted && _conversationId == null) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  @override
  void dispose() {
    if (PushService.activeConversationId == _conversationId) {
      PushService.activeConversationId = null;
    }
    AuthService.instance.contactNamesNotifier
        .removeListener(_onContactsChanged);
    _typingTimer?.cancel();
    _presence?.setTyping(_myId, false);
    _presence?.setRecording(_myId, false);
    _presence?.dispose();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onComposerChanged() {
    final hasText = _composer.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
    _presence?.setTyping(_myId, hasText);
    _typingTimer?.cancel();
    if (hasText) {
      _typingTimer = Timer(const Duration(seconds: 2), () {
        _presence?.setTyping(_myId, false);
      });
    }
  }

  void _scrollToBottom({bool animate = true}) {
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
      SnackBar(
        content: Text(blocked ? t('cannotMessageBlocked') : t('error')),
      ),
    );
  }

  Future<void> _sendText() async {
    final convId = _conversationId;
    final body = _composer.text.trim();
    if (convId == null || body.isEmpty) return;
    final replyTo = _replyTo;
    _composer.clear();
    setState(() => _replyTo = null);
    _presence?.setTyping(_myId, false);
    try {
      await ChatService.instance.sendText(convId, body, replyToId: replyTo?.id);
      _scrollToBottom();
    } catch (e) {
      if (mounted && _composer.text.isEmpty) {
        _composer.text = body;
        _composer.selection = TextSelection.fromPosition(
          TextPosition(offset: _composer.text.length),
        );
        if (replyTo != null) setState(() => _replyTo = replyTo);
      }
      _showError(e);
    }
  }

  Future<void> _pickPhoto() async {
    final convId = _conversationId;
    if (convId == null) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 1440,
    );
    if (picked == null || !mounted) return;
    final replyTo = _replyTo;
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ChatPhotoPage(
          dark: widget.dark,
          file: picked,
          onSend: (caption) async => ChatService.instance.sendPhoto(
            convId,
            bytes: await picked.readAsBytes(),
            extension: picked.path.split('.').last.toLowerCase(),
            caption: caption,
            replyToId: replyTo?.id,
          ),
        ),
      ),
    );
    if (sent == true && mounted) {
      setState(() => _replyTo = null);
      _scrollToBottom();
    }
  }

  Future<void> _pickVideo() async {
    final convId = _conversationId;
    if (convId == null) return;
    final picked = await ImagePicker().pickVideo(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final replyTo = _replyTo;
    final sent = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _ChatVideoPage(
          dark: widget.dark,
          file: picked,
          onSend: (caption, startMs) async => ChatService.instance.sendVideo(
            convId,
            bytes: await picked.readAsBytes(),
            extension: picked.path.split('.').last.toLowerCase(),
            caption: caption,
            startMs: startMs,
            replyToId: replyTo?.id,
          ),
        ),
      ),
    );
    if (sent == true && mounted) {
      setState(() => _replyTo = null);
      _scrollToBottom();
    }
  }

  void _showPlusSheet() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    showModalBottomSheet<void>(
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
                  icon: Icons.image_outlined,
                  color: _blue,
                  title: t('sendPhoto'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickPhoto();
                  },
                ),
                _SheetOption(
                  dark: widget.dark,
                  icon: Icons.videocam_outlined,
                  color: const Color(0xFF8B7CF0),
                  title: t('sendVideo'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickVideo();
                  },
                ),
              ],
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
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                          Navigator.of(sheetContext).pop();
                          try {
                            await ChatService.instance
                                .toggleReaction(message, emoji);
                          } catch (_) {
                            _showError();
                          }
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child:
                              Text(emoji, style: const TextStyle(fontSize: 30)),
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
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.reply_rounded,
                      color: _blue,
                      title: t('reply'),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        setState(() => _replyTo = message);
                      },
                    ),
                    _SheetOption(
                      dark: widget.dark,
                      icon: Icons.delete_outline_rounded,
                      color: const Color(0xFFEF4444),
                      title: t('deleteForMe'),
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        try {
                          await ChatService.instance.deleteForMe(message);
                        } catch (_) {
                          _showError();
                        }
                      },
                    ),
                    if (message.isMine(_myId))
                      _SheetOption(
                        dark: widget.dark,
                        icon: Icons.delete_forever_rounded,
                        color: const Color(0xFFEF4444),
                        title: t('deleteForEveryone'),
                        onTap: () async {
                          Navigator.of(sheetContext).pop();
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: Text(t('deleteForEveryone')),
                              content: Text(t('deleteMessageConfirm')),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: Text(t('no')),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: Text(t('yes')),
                                ),
                              ],
                            ),
                          );
                          if (confirmed != true) return;
                          try {
                            await ChatService.instance
                                .deleteForEveryone(message);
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
    );
  }

  String _replyPreview(ChatMessage message, List<ChatMessage> all) {
    final t = AppSettings.instance.t;
    final target = all.where((m) => m.id == message.replyToId).toList();
    if (target.isEmpty) return '';
    final m = target.first;
    return switch (m.kind) {
      'photo' => m.body.isEmpty ? '📷 ${t('photo')}' : m.body,
      'video' => m.body.isEmpty ? '🎥 ${t('video')}' : m.body,
      'voice' => '🎤 ${t('voiceMessage')}',
      _ => m.body,
    };
  }

  String _composerReplyPreview(ChatMessage message) {
    final t = AppSettings.instance.t;
    return switch (message.kind) {
      'photo' => message.body.isEmpty ? '📷 ${t('photo')}' : message.body,
      'video' => message.body.isEmpty ? '🎥 ${t('video')}' : message.body,
      'voice' => '🎤 ${t('voiceMessage')}',
      _ => message.body,
    };
  }

  void _showChatSettings() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    showModalBottomSheet<void>(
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
                  icon: Icons.wallpaper_rounded,
                  color: _blue,
                  title: t('wallpaper'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _showWallpaperPicker();
                  },
                ),
                if (!widget.support)
                  _SheetOption(
                    dark: widget.dark,
                    icon: Icons.lock_outline_rounded,
                    color: const Color(0xFF8B7CF0),
                    title: _hasLock ? t('changeLock') : t('lockChat'),
                    onTap: () {
                      Navigator.of(sheetContext).pop();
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
                      Navigator.of(sheetContext).pop();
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
                      Navigator.of(sheetContext).pop();
                      if (_blockedByMe) {
                        _unblock();
                      } else {
                        _confirmBlock();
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('block')),
        content: Text(t('blockConfirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t('no')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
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

  void _showWallpaperPicker() {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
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
                          Navigator.of(sheetContext).pop();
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
                              color: _wallpaper == 'preset:${preset.key}'
                                  ? _blue
                                  : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: _wallpaper == 'preset:${preset.key}'
                              ? const Icon(Icons.check_rounded,
                                  color: Colors.white)
                              : null,
                        ),
                      ),
                    GestureDetector(
                      onTap: () async {
                        Navigator.of(sheetContext).pop();
                        final picked = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                          imageQuality: 82,
                          maxWidth: 1440,
                        );
                        if (picked == null) return;
                        try {
                          final url =
                              await ChatService.instance.uploadWallpaperPhoto(
                            await picked.readAsBytes(),
                            picked.path.split('.').last.toLowerCase(),
                          );
                          await _applyWallpaper(url);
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
                        child:
                            Icon(Icons.image_outlined, size: 26, color: p.fg),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(t('wallpaperPhoto'),
                    style: TextStyle(fontSize: 13, color: p.sub)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _applyWallpaper(String value) async {
    final convId = _conversationId;
    if (convId == null) return;
    setState(() => _wallpaper = value);
    try {
      await ChatService.instance.setWallpaper(convId, value);
    } catch (_) {
      _showError();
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
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
          child: const Icon(
            Icons.lock_rounded,
            size: 30,
            color: Colors.white,
          ),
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
    showDialog<void>(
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
                                  Navigator.of(dialogContext).pop();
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
                    onPressed:
                        saving ? null : () => Navigator.of(dialogContext).pop(),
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
    showDialog<void>(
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
                              final ok = await ChatService.instance
                                  .removeLock(convId, secret.text);
                              if (!mounted) return;
                              if (ok) {
                                setState(() => _hasLock = false);
                                if (dialogContext.mounted) {
                                  Navigator.of(dialogContext).pop();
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
                    onPressed:
                        saving ? null : () => Navigator.of(dialogContext).pop(),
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
    try {
      final convId = _conversationId ??
          await ChatService.instance.conversationWith(widget.otherId);
      if (!mounted) return;
      setState(() => _conversationId = convId);
      await Navigator.of(context).push(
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
    }
  }

  /// Banyè envitasyon jwèt la: parèt enstantane nan diskisyon an
  /// lè lòt moun lan envite m, ak Entrer/Refuser.
  Widget _gameInviteBanner(String convId, String Function(String) t, _Palette p) {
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
              const Icon(Icons.sports_esports_rounded,
                  color: Colors.white, size: 26),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  invited
                      ? '$_displayName ${t('gameInvitesYou')} · ${s.isKat ? 'Kat' : 'Tic-Tac-Toe'}'
                      : '$_displayName ${t('gameRematchInvites')}',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700),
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
                child: Text(t('gameRefuse'),
                    style: const TextStyle(color: Colors.white70)),
              ),
              ElevatedButton(
                onPressed: _openGames,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _blue,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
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
    return Scaffold(
      backgroundColor: p.bg,
      resizeToAvoidBottomInset: true,
      appBar: _buildHeader(context, t, p),
      body: !_unlocked && _conversationId != null
          ? _LockScreen(
              dark: widget.dark,
              name: _displayName,
              photoUrl: widget.photoUrl,
              onUnlock: (secret) async {
                final ok = await ChatService.instance
                    .verifyLock(_conversationId!, secret);
                if (ok && mounted) {
                  setState(() => _unlocked = true);
                  ChatService.instance.markRead(_conversationId!);
                }
                return ok;
              },
            )
          : Column(
              children: [
                if (!widget.support && convId != null)
                  _gameInviteBanner(convId, t, p),
                Expanded(
                  child: DecoratedBox(
                    decoration: wallpaperDecoration(_wallpaper, widget.dark),
                    child: _loading
                        // Pa gen chajman k ap vire: mesaj kach yo
                        // parèt enstantane, senkronizasyon an
                        // background. Ka ra (verrouillage poko konnen):
                        // fond la sèlman, san spinner.
                        ? const SizedBox.shrink()
                        : _failed || convId == null
                            ? Center(
                                child: Text(t('error'),
                                    style:
                                        TextStyle(color: p.sub, fontSize: 15)),
                              )
                            : _buildMessages(convId, t, p),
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
    );
  }

  PreferredSizeWidget _buildHeader(
    BuildContext context,
    String Function(String) t,
    _Palette p,
  ) {
    return AppBar(
      backgroundColor: p.bar,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: p.fg,
      leadingWidth: 44,
      leading: IconButton(
        onPressed: () => Navigator.of(context).pop(),
        icon: Icon(Icons.arrow_back_ios_new_rounded, color: p.fg, size: 22),
      ),
      titleSpacing: 0,
      title: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PersonProfilePage(
              dark: widget.dark,
              name: _displayName,
              phone: widget.phone,
              photoUrl: widget.photoUrl,
              calleeId: widget.otherId,
            ),
          ),
        ),
        child: Row(
          children: [
            PersonAvatar(
              name: _displayName,
              radius: 21,
              photoUrl: _otherPhotoUrl ?? widget.photoUrl,
              openOnTap: true,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  LiveAdminNameRow(
                    userId: widget.otherId,
                    name: _displayName,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                  StreamBuilder<({bool typing, bool recording})>(
                    stream: _presence?.stream,
                    builder: (context, presenceSnap) {
                      final presence = presenceSnap.data;
                      return StreamBuilder<Set<String>>(
                        stream: ChatService.instance.onlineStream,
                        builder: (context, onlineSnap) {
                          final online = (onlineSnap.data ?? const <String>{})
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
                                  Text(' · ',
                                      style: TextStyle(
                                          fontSize: 13, color: p.sub)),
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
              icon: const Icon(Icons.sports_esports_rounded,
                  size: 21, color: _blue),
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
              photoUrl: widget.photoUrl,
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
              photoUrl: widget.photoUrl,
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
          border: const Border(
            left: BorderSide(color: _blue, width: 4),
          ),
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

  Widget _buildMessages(
    String convId,
    String Function(String) t,
    _Palette p,
  ) {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messagesStream ??= ChatService.instance.messagesStream(convId),
      builder: (context, snapshot) {
        // Pandan mesaj yo ap chaje, pa montre splash vid la (flash):
        // splash la sèlman lè chajman fini epi vrèman pa gen mesaj.
        if (!snapshot.hasData) return const SizedBox.shrink();
        final messages = snapshot.data ?? const <ChatMessage>[];
        final bottomId = messages.isEmpty ? null : messages.last.id;
        if (!_didInitialScroll || bottomId != _lastBottomMessageId) {
          final animate = _didInitialScroll;
          _didInitialScroll = true;
          _lastBottomMessageId = bottomId;
          _scrollToBottom(animate: animate);
        }
        // Diskisyon an louvri epi debloke: mesaj lòt moun lan li vre (✓✓ ble).
        if (_unlocked &&
            !_markingRead &&
            messages.any((m) => m.senderId != _myId && m.readAt == null)) {
          _markingRead = true;
          unawaited(
            ChatService.instance
                .markRead(convId)
                .whenComplete(() => _markingRead = false),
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
          stream: ChatService.instance.onlineStream,
          builder: (context, onlineSnap) {
            final otherOnline =
                (onlineSnap.data ?? const <String>{}).contains(widget.otherId);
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
                    onProfileTap: () => Navigator.of(context).push(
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
                    onAdd: () => Navigator.of(context).push(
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
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                    itemCount: messages.length,
                    itemBuilder: (context, i) {
                      final message = messages[i];
                      final mine = message.isMine(_myId);
                      final previous = i > 0 ? messages[i - 1] : null;
                      final next =
                          i + 1 < messages.length ? messages[i + 1] : null;
                      final newDay = previous == null ||
                          previous.createdAt.day != message.createdAt.day ||
                          previous.createdAt.month != message.createdAt.month ||
                          previous.createdAt.year != message.createdAt.year;
                      final lastOfGroup =
                          next == null || next.senderId != message.senderId;
                      return Column(
                        children: [
                          if (newDay)
                            _DateChip(
                                dark: widget.dark, date: message.createdAt),
                          ChatBubble(
                            dark: widget.dark,
                            message: message,
                            mine: mine,
                            otherOnline: otherOnline,
                            showAvatar: !mine && lastOfGroup,
                            otherName: _displayName,
                            otherPhotoUrl: widget.photoUrl,
                            replyPreview: _replyPreview(message, messages),
                            onTap: () => _showMessageActions(message),
                            onLongPress: () => _showMessageActions(message),
                          ),
                        ],
                      );
                    },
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

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final bubbleColor = mine ? const Color(0xFF111114) : p.otherBubble;
    final textColor = mine ? Colors.white : p.otherText;
    final metaColor = mine ? Colors.white.withValues(alpha: 0.65) : p.sub;
    final maxWidth = MediaQuery.of(context).size.width * 0.76;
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
                GestureDetector(
                  onTap: message.kind == 'text' ? onTap : null,
                  onLongPress: onLongPress,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    padding: message.kind == 'photo' || message.kind == 'video'
                        ? const EdgeInsets.all(4)
                        : const EdgeInsets.fromLTRB(14, 9, 14, 7),
                    decoration: BoxDecoration(
                      color: bubbleColor,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(22),
                        topRight: const Radius.circular(22),
                        bottomLeft: Radius.circular(mine ? 22 : 6),
                        bottomRight: Radius.circular(mine ? 6 : 22),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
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
                            padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                            decoration: BoxDecoration(
                              color: mine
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
                                color: textColor.withValues(alpha: 0.8),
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
                        _bubbleContent(context, textColor),
                        Padding(
                          padding: EdgeInsets.only(
                            top: 3,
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
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                formatChatTime(message.createdAt),
                                style:
                                    TextStyle(fontSize: 11.5, color: metaColor),
                              ),
                              if (mine) ...[
                                const SizedBox(width: 4),
                                _Ticks(
                                  state: tickState(message,
                                      otherOnline: otherOnline),
                                  metaColor: metaColor,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (message.reactions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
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
                      child: Text(
                        message.reactions.map((r) => r.emoji).join(' '),
                        style: const TextStyle(fontSize: 14),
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

  Widget _bubbleContent(BuildContext context, Color textColor) {
    switch (message.kind) {
      case 'photo':
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => _PhotoViewerPage(url: message.mediaUrl!),
                ),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.network(
                  message.mediaUrl!,
                  width: 240,
                  height: 280,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (context, error, stack) => Container(
                    width: 240,
                    height: 180,
                    color: const Color(0xFFE9E9EE),
                    child: const Icon(Icons.broken_image_outlined,
                        size: 40, color: Color(0xFF8A8A93)),
                  ),
                ),
              ),
            ),
            if (message.body.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 7, 10, 0),
                child: Text(
                  message.body,
                  style: TextStyle(fontSize: 15.5, color: textColor),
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
                child: Text(
                  message.body,
                  style: TextStyle(fontSize: 15.5, color: textColor),
                ),
              ),
          ],
        );
      case 'voice':
        return _VoiceBubble(message: message, mine: mine, dark: dark);
      default:
        return Text(
          message.body,
          style: TextStyle(fontSize: 16, height: 1.25, color: textColor),
        );
    }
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(t('statusExpired'))),
      );
      return;
    }
    final isMine = !mine;
    await Navigator.of(context).push(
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
                            child: Icon(Icons.image_outlined,
                                color: Color(0xFF8A8A93)),
                          )
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              Image.network(
                                mediaUrl,
                                fit: BoxFit.cover,
                                gaplessPlayback: true,
                                errorBuilder: (_, __, ___) => const ColoredBox(
                                  color: Color(0xFFE9E9EE),
                                  child: Icon(Icons.broken_image_outlined,
                                      color: Color(0xFF8A8A93)),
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
                        child: Icon(Icons.text_fields_rounded,
                            color: Colors.white),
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

class _Ticks extends StatelessWidget {
  const _Ticks({required this.state, required this.metaColor});
  final TickState state;
  final Color metaColor;

  @override
  Widget build(BuildContext context) {
    final color = state == TickState.read ? _blue : metaColor;
    if (state == TickState.pending) {
      // An atant san net: ti revèy nan plas tik yo.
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
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 21, color: color),
              ),
              const SizedBox(width: 14),
              Text(
                title,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Chan ekriti modèn jan WhatsApp: + an sèk, bul ekriti ki grandi
/// plizyè liy, mikwo an sèk ki tounen bouton voye pwofesyonèl
/// (flèch ble an sèk) lè gen tèks.
class _ComposerBar extends StatefulWidget {
  const _ComposerBar({
    required this.dark,
    required this.controller,
    required this.hasText,
    required this.onPlus,
    required this.onSend,
    required this.onRecordingChanged,
    required this.onVoiceSend,
  });

  final bool dark;
  final TextEditingController controller;
  final bool hasText;
  final VoidCallback onPlus;
  final VoidCallback onSend;
  final void Function(bool recording) onRecordingChanged;
  final Future<void> Function(List<int> bytes, int durationMs) onVoiceSend;

  @override
  State<_ComposerBar> createState() => _ComposerBarState();
}

class _ComposerBarState extends State<_ComposerBar> {
  AudioRecorder? _recorder;
  Timer? _timer;
  bool _recording = false;
  bool _sendingVoice = false;
  int _seconds = 0;
  DateTime? _recordStartedAt;
  String? _recordPath;

  @override
  void dispose() {
    _timer?.cancel();
    final leftover = _recordPath;
    _recordPath = null;
    if (leftover != null) {
      unawaited(File(leftover).delete().catchError((_) => File(leftover)));
    }
    _recorder?.dispose();
    super.dispose();
  }

  Future<void> _startRecording() async {
    try {
      _recorder ??= AudioRecorder();
      final allowed = await _recorder!.hasPermission();
      if (!allowed) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text(AppSettings.instance.t('callPermissionDenied'))),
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
    }
  }

  Future<void> _cancelRecording() async {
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
    if (!mounted) return;
    setState(() => _recording = false);
    widget.onRecordingChanged(false);
  }

  Future<void> _stopAndSend() async {
    _timer?.cancel();
    final startedAt = _recordStartedAt;
    _recordStartedAt = null;
    String? path;
    try {
      path = await _recorder?.stop();
    } catch (_) {}
    widget.onRecordingChanged(false);
    if (!mounted) return;
    setState(() {
      _recording = false;
      _sendingVoice = true;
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
    return Container(
      color: p.bar,
      padding: EdgeInsets.fromLTRB(
        10,
        8,
        10,
        8 + MediaQuery.of(context).padding.bottom,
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
                    decoration: BoxDecoration(
                      color: p.field,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: TextField(
                      controller: widget.controller,
                      minLines: 1,
                      maxLines: 4,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      style: TextStyle(fontSize: 16, color: p.fg),
                      decoration: InputDecoration(
                        hintText: t('writeMessage'),
                        hintStyle: TextStyle(fontSize: 16, color: p.sub),
                        border: InputBorder.none,
                        contentPadding:
                            const EdgeInsets.fromLTRB(18, 14, 18, 14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: animation,
                    child: child,
                  ),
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
  });

  final ChatMessage message;
  final bool mine;
  final bool dark;

  @override
  State<_VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<_VoiceBubble> {
  static _VoiceBubbleState? _activeBubble;

  final _player = AudioPlayer();
  bool _playing = false;
  double _progress = 0;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _completeSub;

  @override
  void dispose() {
    if (identical(_activeBubble, this)) {
      _activeBubble = null;
    }
    _positionSub?.cancel();
    _completeSub?.cancel();
    _player.dispose();
    super.dispose();
  }

  Future<void> _pauseFromOutside() async {
    try {
      await _player.pause();
    } catch (_) {}
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _toggle() async {
    final url = widget.message.mediaUrl;
    if (url == null) return;
    if (_playing) {
      await _pauseFromOutside();
      if (identical(_activeBubble, this)) _activeBubble = null;
      return;
    }
    final previous = _activeBubble;
    if (previous != null && !identical(previous, this)) {
      unawaited(previous._pauseFromOutside());
    }
    _activeBubble = this;

    _positionSub ??= _player.onPositionChanged.listen((position) {
      final total = widget.message.durationMs;
      if (mounted && total > 0) {
        setState(() {
          _progress =
              (position.inMilliseconds / total).clamp(0.0, 1.0).toDouble();
        });
      }
    });
    _completeSub ??= _player.onPlayerComplete.listen((_) {
      if (identical(_activeBubble, this)) _activeBubble = null;
      if (mounted) {
        setState(() {
          _playing = false;
          _progress = 0;
        });
      }
    });
    try {
      await _player.play(UrlSource(url));
      if (mounted) setState(() => _playing = true);
    } catch (_) {
      if (identical(_activeBubble, this)) _activeBubble = null;
      if (mounted) setState(() => _playing = false);
    }
  }

  String get _durationLabel {
    final seconds = (widget.message.durationMs / 1000).round();
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.mine ? Colors.white : _Palette(widget.dark).otherText;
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
              child: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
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
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: _progress,
                    minHeight: 5,
                    backgroundColor: fg.withValues(alpha: 0.22),
                    valueColor: AlwaysStoppedAnimation<Color>(
                      widget.mine ? Colors.white : _blue,
                    ),
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  _durationLabel,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: fg.withValues(alpha: 0.75),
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

/// Bul videyo: peze pou jwe pati 15 segond lan, peze ankò pou pòz.
class _VideoBubble extends StatefulWidget {
  const _VideoBubble({required this.message});
  final ChatMessage message;

  @override
  State<_VideoBubble> createState() => _VideoBubbleState();
}

class _VideoBubbleState extends State<_VideoBubble> {
  VideoPlayerController? _controller;
  bool _playing = false;
  bool _ready = false;
  bool _initializing = false;

  @override
  void dispose() {
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    super.dispose();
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

  Future<void> _toggle() async {
    final url = widget.message.mediaUrl;
    if (url == null || _initializing) return;
    try {
      if (_controller == null) {
        _initializing = true;
        final controller = VideoPlayerController.networkUrl(Uri.parse(url));
        _controller = controller;
        await controller.initialize();
        await controller
            .seekTo(Duration(milliseconds: widget.message.mediaStartMs));
        controller.addListener(_onTick);
        if (!mounted) return;
        setState(() => _ready = true);
      }
      final controller = _controller!;
      if (_playing) {
        await controller.pause();
        if (mounted) setState(() => _playing = false);
      } else {
        await controller.play();
        if (mounted) setState(() => _playing = true);
      }
    } catch (_) {
      if (mounted) setState(() => _playing = false);
    } finally {
      _initializing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return GestureDetector(
      onTap: _toggle,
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
              else
                const Center(
                  child: Icon(Icons.videocam_rounded,
                      size: 52, color: Colors.white54),
                ),
              if (!_playing)
                Center(
                  child: Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.play_arrow_rounded,
                        size: 34, color: Colors.white),
                  ),
                ),
              Positioned(
                left: 10,
                bottom: 10,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    '0:15',
                    style: TextStyle(fontSize: 12, color: Colors.white),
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

/// Foto an gran plan, tout moun ka louvri l.
class _PhotoViewerPage extends StatelessWidget {
  const _PhotoViewerPage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        elevation: 0,
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
      ),
      body: Center(
        child: InteractiveViewer(
          child: Image.network(url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

/// Aperçu foto anvan voye, ak lejand plizyè liy.
class _ChatPhotoPage extends StatefulWidget {
  const _ChatPhotoPage({
    required this.dark,
    required this.file,
    required this.onSend,
  });

  final bool dark;
  final XFile file;
  final Future<void> Function(String caption) onSend;

  @override
  State<_ChatPhotoPage> createState() => _ChatPhotoPageState();
}

class _ChatPhotoPageState extends State<_ChatPhotoPage> {
  final _caption = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    try {
      await widget.onSend(_caption.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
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
          onPressed: () => Navigator.of(context).pop(false),
          icon: const Icon(Icons.close_rounded, color: Colors.white),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Image.file(File(widget.file.path), fit: BoxFit.contain),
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
                        contentPadding:
                            const EdgeInsets.fromLTRB(18, 14, 18, 14),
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

/// Aperçu videyo ak trim: chwazi pati 15 segond pou voye a.
class _ChatVideoPage extends StatefulWidget {
  const _ChatVideoPage({
    required this.dark,
    required this.file,
    required this.onSend,
  });

  final bool dark;
  final XFile file;
  final Future<void> Function(String caption, int startMs) onSend;

  @override
  State<_ChatVideoPage> createState() => _ChatVideoPageState();
}

class _ChatVideoPageState extends State<_ChatVideoPage> {
  final _caption = TextEditingController();
  VideoPlayerController? _controller;
  int _startMs = 0;
  int _durationMs = 0;
  bool _sending = false;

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
        Navigator.of(context).pop(false);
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
    setState(() => _sending = true);
    try {
      await widget.onSend(_caption.text.trim(), _startMs);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _sending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('error'))),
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
          onPressed: () => Navigator.of(context).pop(false),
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
            child: Center(
              child: ready
                  ? AspectRatio(
                      aspectRatio: controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    )
                  : const CircularProgressIndicator(color: _blue),
            ),
          ),
          if (_durationMs > 15000)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Slider(
                value: _startMs.toDouble(),
                min: 0,
                max: (_durationMs - 15000).toDouble(),
                activeColor: _blue,
                inactiveColor: Colors.white24,
                onChanged: (value) {
                  setState(() {
                    _startMs = clampTrimStartMs(value.round(), _durationMs);
                  });
                  controller?.seekTo(Duration(milliseconds: _startMs));
                },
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
                        contentPadding:
                            const EdgeInsets.fromLTRB(18, 14, 18, 14),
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
  WallpaperPreset('photo1', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)],
      asset: 'assets/images/chat_bg_1.jpg'),
  WallpaperPreset('photo2', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)],
      asset: 'assets/images/chat_bg_2.jpg'),
  WallpaperPreset('photo3', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)],
      asset: 'assets/images/chat_bg_3.jpg'),
  WallpaperPreset('photo4', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)],
      asset: 'assets/images/chat_bg_4.jpg'),
  WallpaperPreset('photo5', [Color(0xFFF7F7F9), Color(0xFFEFF3FB)],
      asset: 'assets/images/chat_bg_5.jpg'),
];

BoxDecoration wallpaperDecoration(String value, bool dark) {
  if (value.startsWith('http')) {
    return BoxDecoration(
      image: DecorationImage(
        image: NetworkImage(value),
        fit: BoxFit.cover,
        colorFilter: ColorFilter.mode(
          Colors.white.withValues(alpha: dark ? 0.08 : 0.22),
          BlendMode.lighten,
        ),
      ),
    );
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
            Text(
              widget.name,
              style: TextStyle(fontSize: 15, color: p.sub),
            ),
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
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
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
