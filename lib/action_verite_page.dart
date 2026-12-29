import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:video_player/video_player.dart';

import 'action_verite_logic.dart';
import 'action_verite_service.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'camera_capture.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'ken_avatar.dart';
import 'ken_log.dart';
import 'nav.dart';
import 'video_compress_service.dart';

/// Action ou Vérité: wou 8 segman (5 Vérité / 3 Action gaye), tiraj
/// sou sèvè a, animasyon 3 segonn dous, altènans strik, bouton
/// Passe toujou la. Vérité/Action tèks = kat rezilta isit la
/// sèlman (pa nan chat). Action = tèks oswa foto/videyo 1-vue,
/// fullscreen FLAG_SECURE, efase apre gade a.
const _blue = Color(0xFF2F7CF6);
const _coral = Color(0xFFFF5A5F);
const _violet = Color(0xFF7C5CFC);

class ActionVeriteTable extends StatefulWidget {
  const ActionVeriteTable({
    super.key,
    required this.dark,
    required this.session,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
  });

  final bool dark;
  final GameSession session;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  @override
  State<ActionVeriteTable> createState() => _ActionVeriteTableState();
}

class _ActionVeriteTableState extends State<ActionVeriteTable>
    with SingleTickerProviderStateMixin {
  ActionVeriteState? _state;
  bool _busy = false;
  final _controller = TextEditingController();
  StreamSubscription<GameSession?>? _sessionSub;
  StreamSubscription<Map<String, dynamic>?>? _profileSub;
  String _lastSig = '';
  String _stateSig = '';
  bool _refreshing = false;
  bool _refreshQueued = false;
  String? _profileName;
  String? _profilePhotoUrl;

  late final AnimationController _wheel;
  double _rotation = 0;
  double _fromRotation = 0;
  double _toRotation = 0;
  int _lastSpinSeq = -1;
  int _lastSegmentUnderArrow = 0;
  bool _resultGlow = false;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;
  String get _myDisplayName {
    final n = (_profileName ?? '').trim();
    if (n.isNotEmpty) return n;
    return widget.myName.isEmpty ? t('you') : widget.myName;
  }

  String? get _myPhoto =>
      (_profilePhotoUrl != null && _profilePhotoUrl!.isNotEmpty)
          ? _profilePhotoUrl
          : widget.myPhotoUrl;

  @override
  void initState() {
    super.initState();
    _wheel = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..addListener(_onWheelTick);
    _refresh();
    _profileSub = AuthService.instance.myProfileStream().listen((profile) {
      if (!mounted || profile == null) return;
      final name = (profile['display_name'] as String?)?.trim() ?? '';
      final photo = profile['photo_url'] as String?;
      if (name == _profileName && photo == _profilePhotoUrl) return;
      setState(() {
        _profileName = name;
        _profilePhotoUrl = photo;
      });
    });
    _sessionSub = GameService.instance
        .sessionStream(widget.session.conversationId)
        .listen((s) {
      if (s == null || s.id != widget.session.id) return;
      final sig = '${s.status}|${s.updatedAt}';
      if (sig != _lastSig) {
        _lastSig = sig;
        _refresh();
      }
    });
  }

  @override
  void dispose() {
    _sessionSub?.cancel();
    _profileSub?.cancel();
    _controller.dispose();
    _wheel.dispose();
    super.dispose();
  }

  void _onWheelTick() {
    final eased = Curves.easeOutCubic.transform(_wheel.value);
    _rotation = _fromRotation + (_toRotation - _fromRotation) * eased;
    final seg = ActionVeriteLogic.segmentUnderArrow(_rotation);
    if (seg != _lastSegmentUnderArrow) {
      _lastSegmentUnderArrow = seg;
      HapticFeedback.selectionClick();
    }
    if (mounted) setState(() {});
  }

  void _applyState(ActionVeriteState st) {
    final sig =
        '${st.phase}|${st.myTurn}|${st.segment}|${st.spinSeq}|${st.promptText}|${st.lastAnswer}|${st.lastPassedByMe}|${st.lastPassedPrompt}|${st.pendingMedia?.id}|${st.pendingMedia?.opened}|${st.pendingMedia?.viewed}';
    if (sig == _stateSig) return;
    _stateSig = sig;
    // Nouvo tiraj sèvè a: wou a vire 3 segonn jous segman an,
    // sou toude ekran. Premye chajman: wou a chita dirèk sou
    // segman an, san animasyon (pa gen fo tiraj lè w re-louvri).
    if (st.segment != null && st.spinSeq != _lastSpinSeq) {
      final firstLoad = _lastSpinSeq < 0;
      _lastSpinSeq = st.spinSeq;
      if (firstLoad) {
        _rotation = ActionVeriteLogic.targetRotation(
            currentRotation: 0, segment: st.segment!, fullTurns: 0);
        _resultGlow = true;
      } else {
        _fromRotation = _rotation;
        _toRotation = ActionVeriteLogic.targetRotation(
            currentRotation: _rotation, segment: st.segment!);
        _resultGlow = false;
        _wheel.forward(from: 0).whenComplete(() {
          if (mounted) setState(() => _resultGlow = true);
        });
      }
    }
    if (st.phase == 'spin') _controller.clear();
    setState(() => _state = st);
  }

  /// SnackBar flotant: li pa janm koupe anba 3 bouton Android
  /// yo, maj anba a respekte SafeArea/viewPadding telefòn lan.
  void _showSnack(String message) {
    if (!mounted) return;
    final bottom = MediaQuery.viewPaddingOf(context).bottom;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: EdgeInsets.fromLTRB(16, 0, 16, bottom + 16),
      ),
    );
  }

  /// Vrè erè a pa kache pandan tès: kòd + mesaj RPC a log epi
  /// parèt klè (mesaj sèvè nou yo se kle san done sansib).
  String _errorText(Object e) {
    if (e is PostgrestException) {
      final detail =
          [e.code ?? '', e.message].where((s) => s.isNotEmpty).join(' ');
      logError('action-verite-rpc', e, detail: detail);
      return detail.isEmpty ? t('error') : '${t('error')} [$detail]';
    }
    if (e is ActionVeriteUploadException) {
      logError('action-verite-upload', e, detail: e.toString());
      return '${t('error')} [${e.toString()}]';
    }
    if (e is StateError && e.message == 'action_verite_video_too_long') {
      return t('avVideoTooLong');
    }
    if (e is StateError && e.message == 'action_verite_video_too_large') {
      return t('avVideoTooLarge');
    }
    logError('action-verite', e, detail: '$e');
    return '${t('error')} [$e]';
  }

  Future<void> _refresh() async {
    if (_refreshing) {
      _refreshQueued = true;
      return;
    }
    _refreshing = true;
    try {
      final st = await ActionVeriteService.instance.view(widget.session.id);
      if (mounted) _applyState(st);
    } catch (e) {
      logError('action-verite-view', e,
          detail: e is PostgrestException ? '${e.code} ${e.message}' : null);
    } finally {
      _refreshing = false;
      if (_refreshQueued && mounted) {
        _refreshQueued = false;
        _refresh();
      }
    }
  }

  Future<void> _run(Future<ActionVeriteState> Function() action) async {
    if (_busy) return;
    GameFx.play();
    setState(() => _busy = true);
    try {
      final st = await action();
      if (mounted) {
        _controller.clear();
        _applyState(st);
      }
    } catch (e) {
      _showSnack(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---- Action: foto / videyo 1-vue, upload anndan jwèt la ----
  Future<void> _capture({required bool video}) async {
    if (_busy) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: Text(t('avCamera')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: Text(t('avGallery')),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    if (source == ImageSource.camera &&
        !await CameraCapture.ensurePermission(context)) {
      return;
    }
    if (!mounted) return;
    final picker = ImagePicker();
    final XFile? picked;
    if (video) {
      picked = await picker.pickVideo(
        source: source,
        maxDuration:
            source == ImageSource.camera ? const Duration(seconds: 5) : null,
      );
    } else {
      picked = await picker.pickImage(
        source: source,
        imageQuality: 82,
        maxWidth: 1440,
      );
    }
    if (picked == null || !mounted) return;
    var durationMs = 0;
    if (video) {
      final probe = VideoPlayerController.file(File(picked.path));
      try {
        await probe.initialize();
        durationMs = probe.value.duration.inMilliseconds;
      } catch (_) {
        durationMs = 0;
      } finally {
        await probe.dispose();
      }
      if (durationMs <= 0) {
        _showSnack(t('avVideoTooLong'));
        return;
      }
    }
    var trimStartMs = 0;
    var segmentMs = durationMs;
    final sourceDurationMs = durationMs;
    if (video && durationMs > 5000) {
      final chosen = await _showTrimSheet(durationMs);
      if (chosen == null || !mounted) return;
      trimStartMs = chosen;
      segmentMs = 5000;
      durationMs = 5000;
    }
    final pickedFile = File(picked.path);
    var ext = picked.path.split('.').last.toLowerCase();
    final mime = (picked.mimeType ?? '').toLowerCase();
    if (!ext.contains(RegExp(r'^[a-z0-9]+$')) || ext.length > 5) {
      ext = switch (mime) {
        'image/png' => 'png',
        'image/webp' => 'webp',
        'image/heic' => 'heic',
        'video/quicktime' => 'mov',
        'video/webm' => 'webm',
        'video/mp4' => 'mp4',
        _ => video ? 'mp4' : 'jpg',
      };
    }
    // Voye a ale dirèkteman, san gwo aperçu. Videyo a konprese
    // anvan upload la (720p, 1,4 Mbps: ~1 MB pou 5 s): yon
    // videyo kamera 5 s san konpresyon ka peze ~32 MB epi
    // sèvè a refize l (limit 25 MB).
    await _run(() async {
      var uploadFile = pickedFile;
      var uploadExt = ext;
      if (video) {
        final compressed = await KenVideoCompressor.compressTrim(
          sourcePath: pickedFile.path,
          outputPath: '${pickedFile.path}.av-cmp.mp4',
          startMs: trimStartMs,
          segmentMs: segmentMs,
          sourceDurationMs: sourceDurationMs,
        );
        uploadFile = File(compressed.path);
        if (compressed.compressed) uploadExt = 'mp4';
        if (!ActionVeriteLogic.videoBytesAllowed(
            await uploadFile.length())) {
          throw StateError('action_verite_video_too_large');
        }
      }
      final ref = await ActionVeriteService.instance.uploadActionMedia(
        sessionId: widget.session.id,
        kind: video ? 'video' : 'photo',
        file: uploadFile,
        extension: uploadExt,
        durationMs: durationMs,
      );
      return ActionVeriteService.instance.submitMedia(
        sessionId: widget.session.id,
        kind: video ? 'video' : 'photo',
        mediaRef: ref,
        durationMs: durationMs,
      );
    });
  }


  /// Fèy koupe 5 segond pou videyo galeri > 5 s: chwazi kòmansman
  /// an ak slider a, pati a koupe VRÈMAN nan konpresyon an.
  Future<int?> _showTrimSheet(int totalMs) {
    var start = 0.0;
    final maxStart = (totalMs - 5000).toDouble();
    return showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(t('trimVideoAv'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text(
                    '${(start / 1000).toStringAsFixed(1)}s - ${((start + 5000) / 1000).toStringAsFixed(1)}s / ${(totalMs / 1000).toStringAsFixed(1)}s'),
                Slider(
                  value: start,
                  min: 0,
                  max: maxStart,
                  onChanged: (v) => setSheet(() => start = v),
                ),
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(start.round()),
                  child: Text(t('avSend')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openPendingMedia(ActionVeriteMedia media) async {
    if (_busy || media.mine) return;
    setState(() => _busy = true);
    try {
      final ref = await ActionVeriteService.instance.openMedia(media.id);
      if (!mounted) return;
      if (ref == null) {
        _showSnack(t('avViewed'));
        await _refresh();
        return;
      }
      final url =
          await ActionVeriteService.instance.signedMediaUrl(ref, media.id);
      if (!mounted) return;
      if (url == null) {
        // URL la pa soti: viewed_at make kanmenm pou tou a pa
        // bloke, epi objè a efase (cleanup sèvè a kouvri rès la).
        final delRef = await ActionVeriteService.instance.markViewed(media.id);
        await ActionVeriteService.instance
            .deleteMediaObject(delRef ?? ref, media.id);
        await _refresh();
        return;
      }
      await _AvSecureScreen.set(true);
      try {
        if (mounted) {
          await safePush(
            context,
            MaterialPageRoute<void>(
              builder: (_) => _AvMediaViewerPage(
                url: url,
                kind: media.kind,
                onClose: () async {
                  final delRef =
                      await ActionVeriteService.instance.markViewed(media.id);
                  await ActionVeriteService.instance
                      .deleteMediaObject(delRef ?? ref, media.id);
                },
              ),
            ),
          );
        }
      } finally {
        await _AvSecureScreen.set(false);
      }
      await _refresh();
    } catch (e) {
      _showSnack(_errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = _state;
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              KenAvatar(radius: 19, photoUrl: _myPhoto),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_myDisplayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _fg)),
              ),
              const Icon(Icons.casino_rounded, color: _violet, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(widget.otherName,
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _fg)),
              ),
              const SizedBox(width: 8),
              LiveGamePhotoBuilder(
                session: widget.session,
                fallbackUrl: widget.otherPhotoUrl,
                builder: (photo) => KenAvatar(radius: 19, photoUrl: photo),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Center(child: _wheelWidget(st)),
          const SizedBox(height: 10),
          if (st == null)
            const SizedBox(height: 150)
          else ...[
            if (st.lastPassedPrompt != null &&
                st.lastPassedPrompt!.isNotEmpty) ...[
              _passedCard(st),
              const SizedBox(height: 10),
            ],
            _phaseCard(st),
            if (st.lastAnswer != null && st.phase == 'spin') ...[
              const SizedBox(height: 10),
              _lastResultCard(st),
            ],
          ],
        ],
      ),
    );
  }

  Widget _wheelWidget(ActionVeriteState? st) {
    final size = math.min(MediaQuery.sizeOf(context).width - 72, 292.0);
    final glowColor = (st?.isAction ?? false) ? _coral : _blue;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: _resultGlow && st?.segment != null
            ? [
                BoxShadow(
                  color: glowColor.withValues(alpha: 0.45),
                  blurRadius: 34,
                  spreadRadius: 2,
                ),
              ]
            : [
                BoxShadow(
                  color: _violet.withValues(alpha: 0.22),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
      ),
      child: SizedBox(
        width: size,
        height: size + 18,
        child: Stack(
          alignment: Alignment.topCenter,
          children: [
            Positioned(
              top: 14,
              child: Transform.rotate(
                angle: _rotation,
                child: CustomPaint(
                  size: Size(size, size),
                  painter: _WheelPainter(
                    veriteLabel: t('avVerite'),
                    actionLabel: t('avAction'),
                    showStar: false,
                    hubDiameterFactor:
                        ActionVeriteLogic.hubDiameterFactor,
                  ),
                ),
              ),
            ),
            // Sant blan an: dyamèt size*0.32 (gade lojik la).
            // Bwat tèks la size*0.24 sèlman, FittedBox dirèk sou
            // bwat la + textScaler fèmen: TOURNER ak VIRE rete
            // 100% anndan won blan an sou tout telefòn, menm si
            // polis sistèm telefòn lan gwo.
            Positioned(
              top: 14 + size / 2 - size * 0.06,
              left: size / 2 -
                  size * ActionVeriteLogic.spinLabelMaxWidthFactor / 2,
              width: size * ActionVeriteLogic.spinLabelMaxWidthFactor,
              height: size * 0.12,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  t('avSpin').split(' ').first.toUpperCase(),
                  maxLines: 1,
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    color: _violet,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
            // Flèch anlè a: li pa vire, wou a vire anba l.
            // ~26px vizib, rebò blan + lonbraj, pwòp tankou yon
            // vrè wou jwèt pwofesyonèl, san defòme sou lòt telefòn.
            const Stack(
              alignment: Alignment.topCenter,
              children: [
                Icon(Icons.arrow_drop_down_rounded,
                    size: 44, color: Colors.white),
                Padding(
                  padding: EdgeInsets.only(top: 4),
                  child: Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 36,
                    color: Color(0xFFFFC94D),
                    shadows: [
                      Shadow(
                          color: Color(0x33000000),
                          blurRadius: 4,
                          offset: Offset(0, 2)),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _shell({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: _violet.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _passButton() {
    return TextButton(
      onPressed: _busy
          ? null
          : () =>
              _run(() => ActionVeriteService.instance.pass(widget.session.id)),
      style: TextButton.styleFrom(
          foregroundColor: _fg.withValues(alpha: 0.65),
          minimumSize: const Size(0, 44)),
      child: Text(t('avPass'),
          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _phaseCard(ActionVeriteState st) {
    switch (st.phase) {
      case 'prompt':
        return _promptCard(st);
      case 'verite':
        return _veriteCard(st);
      case 'action':
        return _actionCard(st);
      case 'await_view':
        return _awaitViewCard(st);
      default:
        return _spinCard(st);
    }
  }

  Widget _spinCard(ActionVeriteState st) {
    final spinning = _wheel.isAnimating;
    return _shell(
      child: Column(
        children: [
          Text(
            spinning
                ? t('avSpinning')
                : st.myTurn
                    ? t('avYourTurnSpin')
                    : '${widget.otherName} ${t('avOtherTurnSpin')}',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: _fg),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (st.myTurn) _passButton(),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: (_busy || !st.myTurn || spinning)
                    ? null
                    : () => _run(() =>
                        ActionVeriteService.instance.spin(widget.session.id)),
                icon: const Icon(Icons.casino_rounded, size: 19),
                label: Text(t('avSpin'),
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _violet,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Faz prompt: Jwè B (lòt moun nan) ekri pwòp kesyon Vérité
  /// oswa defi Action pa l (max 250). Bouton Lide a opsyonèl,
  /// sèlman si l bloke: li ranpli chan an ak yon lide lokal.
  Widget _promptCard(ActionVeriteState st) {
    final isAction = st.isAction;
    return _shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: (isAction ? _coral : _blue).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(isAction ? t('avAction') : t('avVerite'),
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: isAction ? _coral : _blue)),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            st.myTurn
                ? (isAction ? t('avWriteChallenge') : t('avWriteQuestion'))
                : '${widget.otherName} ${t('avWritingPrompt')}',
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w800, color: _fg),
          ),
          if (st.myTurn) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLength: 250,
              maxLines: 3,
              minLines: 1,
              style: TextStyle(color: _fg, fontSize: 15),
              decoration: InputDecoration(
                hintText: isAction ? t('avChallengeHint') : t('avQuestionHint'),
                counterText: '',
                filled: true,
                fillColor: _fg.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _passButton(),
                TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () {
                          final idea = ActionVeriteIdeas.randomIdea(
                            action: isAction,
                            lang: AppSettings.instance.language.value,
                          );
                          setState(() => _controller.text = idea);
                        },
                  icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
                  label: Text(t('avIdea'),
                      style: const TextStyle(
                          fontSize: 14.5, fontWeight: FontWeight.w700)),
                  style: TextButton.styleFrom(
                      foregroundColor: _violet, minimumSize: const Size(0, 44)),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final text = _controller.text.trim();
                          if (text.isEmpty) return;
                          _run(() => ActionVeriteService.instance
                              .prompt(widget.session.id, text));
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isAction ? _coral : _blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(t('avSend'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _veriteCard(ActionVeriteState st) {
    return _shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: _blue.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(t('avVerite'),
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w900, color: _blue)),
            ),
          ),
          const SizedBox(height: 10),
          Text(st.promptText ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: _fg)),
          const SizedBox(height: 12),
          if (st.myTurn) ...[
            TextField(
              controller: _controller,
              maxLength: 500,
              maxLines: 2,
              minLines: 1,
              style: TextStyle(color: _fg, fontSize: 15),
              decoration: InputDecoration(
                hintText: t('avAnswerHint'),
                counterText: '',
                filled: true,
                fillColor: _fg.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _passButton(),
                const Spacer(),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final text = _controller.text.trim();
                          if (text.isEmpty) return;
                          _run(() => ActionVeriteService.instance
                              .answer(widget.session.id, text));
                        },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 22),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text(t('avSend'),
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ] else
            Center(
              child: Text('${widget.otherName} ${t('kesyonThinking')}',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: _fg.withValues(alpha: 0.75))),
            ),
        ],
      ),
    );
  }

  Widget _actionCard(ActionVeriteState st) {
    Widget circle(IconData icon, String label, VoidCallback onTap) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: _coral,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _busy ? null : onTap,
              child: SizedBox(
                width: 58,
                height: 58,
                child: Icon(icon, color: Colors.white, size: 27),
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(label,
              style: TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w700, color: _fg)),
        ],
      );
    }

    return _shell(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: _coral.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(t('avAction'),
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w900, color: _coral)),
          ),
          const SizedBox(height: 10),
          if (st.promptText != null) ...[
            Text(st.promptText!,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 17,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: _fg)),
            const SizedBox(height: 8),
          ],
          if (!st.myTurn)
            Text(
              '${widget.otherName} ${t('kesyonThinking')}',
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: _fg),
            ),
          if (st.myTurn) ...[
            const SizedBox(height: 12),
            TextField(
              controller: _controller,
              maxLength: 500,
              maxLines: 2,
              minLines: 1,
              style: TextStyle(color: _fg, fontSize: 15),
              decoration: InputDecoration(
                hintText: t('avActionAnswerHint'),
                counterText: '',
                filled: true,
                fillColor: _fg.withValues(alpha: 0.06),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _busy
                    ? null
                    : () {
                        final text = _controller.text.trim();
                        if (text.isEmpty) return;
                        _run(() => ActionVeriteService.instance
                            .answer(widget.session.id, text));
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: _coral,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
                child: Text(t('avSend'),
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                circle(Icons.photo_camera_rounded, t('avPhoto'),
                    () => _capture(video: false)),
                const SizedBox(width: 34),
                circle(Icons.videocam_rounded, t('avVideo'),
                    () => _capture(video: true)),
              ],
            ),
            const SizedBox(height: 6),
            _passButton(),
          ],
        ],
      ),
    );
  }

  Widget _awaitViewCard(ActionVeriteState st) {
    final media = st.pendingMedia;
    return _shell(
      child: Column(
        children: [
          if (media == null || media.mine) ...[
            const Icon(Icons.visibility_rounded, color: _coral, size: 30),
            const SizedBox(height: 8),
            Text('${widget.otherName} ${t('avWaitingView')}',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: _fg)),
          ] else ...[
            // Ti sèk/bul « 1 vue » reseptè a: klike ouvri fullscreen.
            Semantics(
              button: true,
              label: t('avTapToView'),
              child: GestureDetector(
                onTap: () => _openPendingMedia(media),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_coral, _violet]),
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                        alignment: Alignment.center,
                        child: const Text('1',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w900)),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(t('avOneView'),
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16.5,
                                  fontWeight: FontWeight.w900)),
                          Text(t('avTapToView'),
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.9),
                                  fontSize: 12.5)),
                        ],
                      ),
                      const SizedBox(width: 10),
                      Icon(
                          media.kind == 'video'
                              ? Icons.videocam_rounded
                              : Icons.image_rounded,
                          color: Colors.white,
                          size: 24),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            _passButton(),
          ],
        ],
      ),
    );
  }

  Widget _passedCard(ActionVeriteState st) {
    final name = st.lastPassedByMe ? _myDisplayName : widget.otherName;
    return _shell(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.close_rounded, color: _coral, size: 22),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('✕ $name ${t('avPassedQuestion')}',
                    style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: _fg)),
                const SizedBox(height: 3),
                Text(st.lastPassedPrompt!,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _fg.withValues(alpha: 0.75),
                        decoration: TextDecoration.lineThrough)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _lastResultCard(ActionVeriteState st) {
    return _shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(t('avLastResult'),
              style: const TextStyle(
                  fontSize: 12.5, fontWeight: FontWeight.w900, color: _blue)),
          if (st.lastPromptText != null) ...[
            const SizedBox(height: 4),
            Text(st.lastPromptText!,
                style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _fg.withValues(alpha: 0.8))),
          ],
          const SizedBox(height: 4),
          Text(
              '${st.lastAnswerByMe ? _myDisplayName : widget.otherName} : ${st.lastAnswer}',
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w600, color: _fg)),
        ],
      ),
    );
  }
}

/// Wou a: 8 segman pwopòsyonèl, ble Vérité / wouj-koray Action,
/// etikèt yo vire ak segman yo, sant blan ak zetwal.
class _WheelPainter extends CustomPainter {
  const _WheelPainter(
      {required this.veriteLabel,
      required this.actionLabel,
      this.showStar = true,
      this.hubDiameterFactor = 0.17});

  final String veriteLabel;
  final String actionLabel;
  final bool showStar;

  /// Dyamèt won blan an kòm faktè gwosè wou a.
  final double hubDiameterFactor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);
    for (var i = 0; i < ActionVeriteLogic.segmentCount; i++) {
      final isAction = ActionVeriteLogic.isActionSegment(i);
      final paint = Paint()
        ..color =
            isAction ? _coral : (i.isEven ? _blue : const Color(0xFF5EA2FF));
      // Segman 0 kòmanse anlè: -90 degre an kowòdone canvas.
      final start = -math.pi / 2 + i * ActionVeriteLogic.segmentSweep;
      canvas.drawArc(rect, start, ActionVeriteLogic.segmentSweep, true, paint);
      final border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Colors.white;
      canvas.drawArc(rect, start, ActionVeriteLogic.segmentSweep, true, border);
      // Etikèt segman an, li vire ak wou a.
      final mid = start + ActionVeriteLogic.segmentSweep / 2;
      final labelPos = center +
          Offset(math.cos(mid) * radius * 0.68, math.sin(mid) * radius * 0.68);
      final tp = TextPainter(
        text: TextSpan(
          text: isAction ? actionLabel : veriteLabel,
          style: const TextStyle(
              color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w900),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      canvas.save();
      canvas.translate(labelPos.dx, labelPos.dy);
      canvas.rotate(mid + math.pi / 2);
      tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
      canvas.restore();
    }
    final hub = Paint()..color = Colors.white;
    canvas.drawCircle(center, size.width * hubDiameterFactor / 2, hub);
    if (!showStar) return;
    final star = TextPainter(
      text: const TextSpan(
          text: '★',
          style: TextStyle(
              color: _violet, fontSize: 26, fontWeight: FontWeight.w900)),
      textDirection: TextDirection.ltr,
    )..layout();
    star.paint(canvas, center - Offset(star.width / 2, star.height / 2));
  }

  @override
  bool shouldRepaint(_WheelPainter old) =>
      old.veriteLabel != veriteLabel ||
      old.actionLabel != actionLabel ||
      old.showStar != showStar ||
      old.hubDiameterFactor != hubDiameterFactor;
}

/// Logo Action ou Vérité: ti wou ble/koray.
class ActionVeriteLogo extends StatelessWidget {
  const ActionVeriteLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 46,
      height: 46,
      child: CustomPaint(
        painter: _WheelPainter(veriteLabel: 'V', actionLabel: 'A'),
      ),
    );
  }
}

/// FLAG_SECURE pandan medya 1-vue a vizib (menm kanal ak vue
/// unique diskisyon an).
class _AvSecureScreen {
  static const _channel = MethodChannel('ken_messenger/secure');

  static Future<void> set(bool secure) async {
    try {
      await _channel.invokeMethod<void>('setSecure', {'secure': secure});
    } catch (_) {}
  }
}

/// Fullscreen 1-vue: flèch retou ← anlè agoch, videyo a fèmen
/// pou kont li lè l fini. Fèmti a = viewed_at + efase R2
/// (onClose, yon sèl fwa).
class _AvMediaViewerPage extends StatefulWidget {
  const _AvMediaViewerPage({
    required this.url,
    required this.kind,
    required this.onClose,
  });

  final String url;
  final String kind;
  final Future<void> Function() onClose;

  @override
  State<_AvMediaViewerPage> createState() => _AvMediaViewerPageState();
}

class _AvMediaViewerPageState extends State<_AvMediaViewerPage> {
  VideoPlayerController? _video;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    if (widget.kind == 'video') {
      final controller =
          VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _video = controller;
      controller.initialize().then((_) {
        if (!mounted) return;
        setState(() {});
        controller.play();
      }).catchError((_) {});
      controller.addListener(_onVideoTick);
    }
  }

  void _onVideoTick() {
    final c = _video;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.position >= c.value.duration &&
        c.value.duration > Duration.zero) {
      _close();
    }
  }

  Future<void> _close() async {
    if (_closing) return;
    _closing = true;
    await widget.onClose();
    if (mounted) safePop(context);
  }

  @override
  void dispose() {
    _video?.removeListener(_onVideoTick);
    _video?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final video = _video;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            Center(
              child: widget.kind == 'video'
                  ? (video != null && video.value.isInitialized
                      ? AspectRatio(
                          aspectRatio: video.value.aspectRatio,
                          child: VideoPlayer(video),
                        )
                      : const CircularProgressIndicator(color: Colors.white))
                  : Image.network(widget.url, fit: BoxFit.contain),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  onPressed: _close,
                  icon: const Icon(Icons.arrow_back_rounded,
                      color: Colors.white, size: 28),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
