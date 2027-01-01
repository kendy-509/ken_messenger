import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'contacts_page.dart';
import 'nav.dart';
import 'ui_polish.dart';

/// Lyen pwofil prive a: sèlman user_id a ladan l, janm nimewo
/// telefòn lan. Se lyen sa a QR la kode, se li yo kopye/pataje.
String kenMessengerProfileLink(String userId) =>
    'kenmessenger://user/${userId.trim().toLowerCase()}';

/// Parse strik yon kòd eskane: sèlman
/// `kenmessenger://user/<uuid valide>` pase. Tout lòt bagay
/// (lyen https, nimewo telefòn, lòt host, query, segman anplis)
/// retounen null san crash. Retounen user_id a an miniskil.
String? parseKenMessengerProfileLink(String? raw) {
  if (raw == null) return null;
  final value = raw.trim();
  if (value.isEmpty || value.contains(RegExp(r'\s'))) return null;
  try {
    final uri = Uri.tryParse(value);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'kenmessenger') return null;
    if (uri.host.toLowerCase() != 'user') return null;
    if (uri.userInfo.isNotEmpty || uri.hasPort) return null;
    if (uri.hasQuery || uri.hasFragment) return null;
    final segments = uri.pathSegments;
    if (segments.length != 1) return null;
    final id = segments.single;
    if (!isUuid(id)) return null;
    return id.toLowerCase();
  } catch (_) {
    return null;
  }
}

const _blue = Color(0xFF2F7CF6);
const _shareChannel = MethodChannel('ken_messenger/share');

class _Palette {
  const _Palette(this.dark);
  final bool dark;
  // OLED: fon nwa pi + kat 0xFF0A0A0A atravè helper pataje yo.
  Color get bg => kenScaffoldBg(dark);
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get card => kenCardBg(dark);
}

/// Rezilta ouvèti yon lyen pwofil (scanner anndan an oswa
/// deep-link deyò app la): menm kòd la pou toude.
enum OpenKenProfileResult { openedChat, dismissed, ownProfile, notFound, error }

/// Louvri pwofil minimòm [userId] a (san nimewo) epi, si moun
/// lan peze « Envoyer un message », diskisyon an dirèkteman.
/// Pwòp QR ou = [OpenKenProfileResult.ownProfile] san anyen
/// louvri. [myId]/[profileFetcher] se pou tès yo sèlman.
Future<OpenKenProfileResult> openKenProfileLink(
  BuildContext context,
  String userId, {
  required bool dark,
  String? myId,
  Future<Map<String, dynamic>?> Function(String userId)? profileFetcher,
}) async {
  final mine = myId ?? AuthService.instance.cachedMyProfile?['id']?.toString();
  if (mine != null && mine.toLowerCase() == userId.toLowerCase()) {
    return OpenKenProfileResult.ownProfile;
  }
  Map<String, dynamic>? profile;
  try {
    profile = await (profileFetcher ??
        AuthService.instance.findPublicProfileById)(userId);
  } catch (_) {
    return OpenKenProfileResult.error;
  }
  if (profile == null) return OpenKenProfileResult.notFound;
  if (!context.mounted) return OpenKenProfileResult.dismissed;
  final send = await safeShowModalBottomSheet<bool>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _ScannedProfileSheet(dark: dark, profile: profile!),
  );
  if (send != true) return OpenKenProfileResult.dismissed;
  if (!context.mounted) return OpenKenProfileResult.dismissed;
  _openProfileChat(context, profile, dark);
  return OpenKenProfileResult.openedChat;
}

/// Louvri diskisyon an san nimewo: conversationWith pa id a
/// chofe an background, ChatPage resevwa phone vid (non an se
/// display_name piblik la, okenn liy nimewo pa parèt) epi li
/// rezoud menm diskisyon an pa otherId nan _open() li a.
void _openProfileChat(
  BuildContext context,
  Map<String, dynamic> profile,
  bool dark,
) {
  final otherId = profile['id']?.toString() ?? '';
  if (otherId.isEmpty) return;
  final name = (profile['display_name'] as String?)?.trim() ?? '';
  unawaited(
    ChatService.instance
        .conversationWith(otherId)
        .then((_) {}, onError: (_) {}),
  );
  safePush(
    context,
    MaterialPageRoute<void>(
      builder: (_) => ChatPage(
        dark: dark,
        otherId: otherId,
        name: name.isEmpty ? 'Ken Messenger' : name,
        phone: '',
        photoUrl: profile['photo_url'] as String?,
      ),
    ),
  );
}

/// Paj QR pwofil prive a: 2 tab, « Mon QR » (QR pa m, san nimewo)
/// ak « Scanner » (eskane QR yon lòt moun, louvri pwofil minimòm
/// li, epi diskisyon an dirèkteman san janm montre nimewo l).
class QrProfilePage extends StatefulWidget {
  const QrProfilePage({super.key, required this.dark, this.initialTab = 0});

  final bool dark;

  /// 0 = Mon QR, 1 = Scanner.
  final int initialTab;

  @override
  State<QrProfilePage> createState() => _QrProfilePageState();
}

class _QrProfilePageState extends State<QrProfilePage> {
  late int _tab = widget.initialTab == 1 ? 1 : 0;

  // Stream pataje a kreye yon sèl fwa, pa nan build().
  late final Stream<Map<String, dynamic>?> _profileStream =
      AuthService.instance.myProfileStream();

  MobileScannerController? _scanner;
  bool _handlingScan = false;
  String? _scanMessage;
  String? _lastInvalidValue;
  DateTime? _lastInvalidAt;

  @override
  void initState() {
    super.initState();
    if (_tab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startScanner());
    }
  }

  @override
  void dispose() {
    final scanner = _scanner;
    _scanner = null;
    if (scanner != null) unawaited(scanner.dispose());
    super.dispose();
  }

  MobileScannerController _ensureScanner() {
    return _scanner ??= MobileScannerController(
      autoStart: false,
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.normal,
      detectionTimeoutMs: 400,
    );
  }

  Future<void> _startScanner() async {
    if (!mounted || _tab != 1) return;
    final scanner = _ensureScanner();
    if (scanner.value.isRunning || scanner.value.isStarting) return;
    try {
      await scanner.start();
    } catch (_) {
      // Erè a (pèmisyon refize, kamera endisponib) parèt nan
      // errorBuilder MobileScanner la, ak bouton paramèt/re-eseye.
    }
  }

  Future<void> _stopScanner() async {
    final scanner = _scanner;
    if (scanner == null) return;
    if (!scanner.value.isRunning && !scanner.value.isStarting) return;
    try {
      await scanner.stop();
    } catch (_) {}
  }

  void _selectTab(int tab) {
    if (tab == _tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _tab = tab;
      _scanMessage = null;
    });
    if (tab == 1) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _startScanner());
    } else {
      unawaited(_stopScanner());
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        ),
      );
  }

  Future<void> _copyLink(String link) async {
    await Clipboard.setData(ClipboardData(text: link));
    HapticFeedback.selectionClick();
    _snack(AppSettings.instance.t('linkCopied'));
  }

  /// Pataje imaj QR la + lyen an pa menm kanal ak envitasyon
  /// kontak yo (shareImage: path/text/phone, phone vid = pa gen
  /// destinataire fòse). Si pataj la pa pase (WhatsApp pa la),
  /// nou tonbe sou kopye lyen an.
  Future<void> _shareLink(String link) async {
    final t = AppSettings.instance.t;
    var shared = false;
    try {
      const size = 1024.0;
      const inset = 72.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, size, size),
        Paint()..color = Colors.white,
      );
      canvas.save();
      canvas.translate(inset, inset);
      QrPainter(
        data: link,
        version: QrVersions.auto,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
        gapless: true,
      ).paint(canvas, const Size(size - inset * 2, size - inset * 2));
      canvas.restore();
      final image = await recorder.endRecording().toImage(
            size.toInt(),
            size.toInt(),
          );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes != null) {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/ken_messenger_qr.png');
        await file.writeAsBytes(bytes.buffer.asUint8List(), flush: true);
        shared = await _shareChannel.invokeMethod<bool>('shareImage', {
              'path': file.path,
              'text': '${t('qrHint')}\n$link',
              'phone': '',
            }) ??
            false;
      }
    } catch (_) {
      shared = false;
    }
    if (!shared) await _copyLink(link);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handlingScan || _tab != 1) return;
    String? raw;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value != null && value.trim().isNotEmpty) {
        raw = value;
        break;
      }
    }
    if (raw == null) return;
    final userId = parseKenMessengerProfileLink(raw);
    if (userId == null) {
      // Kòd etranje: mesaj poli, eskanè a kontinye. Menm kòd la
      // pa vibre/afiche an bouk pandan kamera a rete sou li.
      final now = DateTime.now();
      final repeated = _lastInvalidValue == raw &&
          _lastInvalidAt != null &&
          now.difference(_lastInvalidAt!) < const Duration(seconds: 3);
      _lastInvalidValue = raw;
      _lastInvalidAt = now;
      if (repeated) return;
      HapticFeedback.lightImpact();
      setState(() => _scanMessage = AppSettings.instance.t('qrInvalid'));
      return;
    }
    unawaited(_handleValidScan(userId));
  }

  Future<void> _handleValidScan(String userId) async {
    final t = AppSettings.instance.t;
    _handlingScan = true;
    HapticFeedback.mediumImpact();
    await _stopScanner();
    if (!mounted) return;
    final result = await openKenProfileLink(context, userId, dark: widget.dark);
    _handlingScan = false;
    if (!mounted) return;
    switch (result) {
      case OpenKenProfileResult.openedChat:
        setState(() => _scanMessage = null);
      case OpenKenProfileResult.ownProfile:
        // Pwòp QR mwen: retounen sou tab Mon QR la, san diskisyon
        // ak mwen menm.
        _selectTab(0);
      case OpenKenProfileResult.notFound:
        setState(() => _scanMessage = t('qrUserNotFound'));
        unawaited(_startScanner());
      case OpenKenProfileResult.error:
        setState(() => _scanMessage = t('error'));
        unawaited(_startScanner());
      case OpenKenProfileResult.dismissed:
        setState(() => _scanMessage = null);
        unawaited(_startScanner());
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _Palette(widget.dark);
    final t = AppSettings.instance.t;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Ba estati: ikon NWA nan Clair, blan nan Sombre/OLED.
      value: kenSystemUiStyle(dark: widget.dark),
      child: Scaffold(
        backgroundColor: p.bg,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => safePop(context),
                      icon: Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: p.fg,
                        size: 22,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        t('qrProfile'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: p.fg,
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 10, 22, 6),
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: widget.dark ? 0.35 : 0.06,
                        ),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Row(
                    children: [
                      _TabButton(
                        label: t('myQr'),
                        icon: Icons.qr_code_2_rounded,
                        selected: _tab == 0,
                        palette: p,
                        onTap: () => _selectTab(0),
                      ),
                      _TabButton(
                        label: t('scanQr'),
                        icon: Icons.qr_code_scanner_rounded,
                        selected: _tab == 1,
                        palette: p,
                        onTap: () => _selectTab(1),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: const Offset(0, 0.04),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: _tab == 0
                      ? KeyedSubtree(
                          key: const ValueKey('my-qr'),
                          child: _buildMyQr(p),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('scanner'),
                          child: _buildScanner(p),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMyQr(_Palette p) {
    final t = AppSettings.instance.t;
    return StreamBuilder<Map<String, dynamic>?>(
      stream: _profileStream,
      initialData: AuthService.instance.cachedMyProfile,
      builder: (context, snapshot) {
        final profile = snapshot.data ?? AuthService.instance.cachedMyProfile;
        final userId = profile?['id']?.toString() ?? '';
        if (userId.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.qr_code_2_rounded, size: 56, color: p.sub),
                  const SizedBox(height: 14),
                  Text(
                    t('notSignedIn'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                      color: p.sub,
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        final name = (profile?['display_name'] as String?)?.trim() ?? '';
        final photo = profile?['photo_url'] as String?;
        final link = kenMessengerProfileLink(userId);
        final qrSize = (MediaQuery.sizeOf(context).width - 140).clamp(
          200.0,
          280.0,
        );
        return ListView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(
                      alpha: widget.dark ? 0.35 : 0.06,
                    ),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                children: [
                  PersonAvatar(
                    name: name.isEmpty ? 'Ken Messenger' : name,
                    radius: 36,
                    photoUrl: photo,
                    openOnTap: true,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    name.isEmpty ? 'Ken Messenger' : name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.black.withValues(alpha: 0.06),
                      ),
                    ),
                    child: QrImageView(
                      data: link,
                      size: qrSize,
                      padding: EdgeInsets.zero,
                      backgroundColor: Colors.white,
                      version: QrVersions.auto,
                      errorCorrectionLevel: QrErrorCorrectLevel.M,
                      gapless: true,
                      eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square,
                        color: Color(0xFF111114),
                      ),
                      dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: Color(0xFF111114),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    t('qrHint'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                      color: p.sub,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => unawaited(_copyLink(link)),
                    icon: const Icon(Icons.link_rounded, size: 20),
                    label: Text(
                      t('copyLink'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.fg,
                      side: BorderSide(color: p.fg.withValues(alpha: 0.18)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => unawaited(_shareLink(link)),
                    icon: const Icon(Icons.share_rounded, size: 20),
                    label: Text(
                      t('shareLink'),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: _blue,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildScanner(_Palette p) {
    final t = AppSettings.instance.t;
    final scanner = _ensureScanner();
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 32),
      child: Column(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(28),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  MobileScanner(
                    controller: scanner,
                    fit: BoxFit.cover,
                    onDetect: _onDetect,
                    placeholderBuilder: (_) => const ColoredBox(
                      color: Colors.black,
                      child: Center(
                        child: Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 56,
                          color: Colors.white38,
                        ),
                      ),
                    ),
                    errorBuilder: (context, error) =>
                        _buildScannerError(p, error),
                  ),
                  // Kad kwen klere a, sou kamera a.
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _ScanFramePainter(),
                      size: Size.infinite,
                    ),
                  ),
                  Positioned(
                    top: 14,
                    right: 14,
                    child: ValueListenableBuilder<MobileScannerState>(
                      valueListenable: scanner,
                      builder: (context, state, _) {
                        final torchOn = state.torchState == TorchState.on;
                        final unavailable =
                            state.torchState == TorchState.unavailable;
                        return Material(
                          color: Colors.black.withValues(alpha: 0.45),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: t('flash'),
                            onPressed: unavailable
                                ? null
                                : () {
                                    HapticFeedback.selectionClick();
                                    unawaited(
                                      scanner.toggleTorch().catchError((_) {}),
                                    );
                                  },
                            icon: Icon(
                              torchOn
                                  ? Icons.flash_on_rounded
                                  : Icons.flash_off_rounded,
                              color: torchOn ? _blue : Colors.white,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  if (_scanMessage != null)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: 16,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.72),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Text(
                          _scanMessage!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            t('scanHint'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: p.sub,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildScannerError(_Palette p, MobileScannerException error) {
    final t = AppSettings.instance.t;
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: p.card,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: _blue.withValues(alpha: widget.dark ? 0.22 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.photo_camera_outlined,
                  size: 34,
                  color: _blue,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                denied ? t('qrCameraDenied') : t('error'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.5,
                  height: 1.35,
                  fontWeight: FontWeight.w700,
                  color: p.fg,
                ),
              ),
              const SizedBox(height: 20),
              if (denied) ...[
                FilledButton(
                  onPressed: () {
                    HapticFeedback.selectionClick();
                    unawaited(openAppSettings());
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 14,
                    ),
                  ),
                  child: Text(
                    t('openSettingsAction'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              OutlinedButton(
                onPressed: () {
                  HapticFeedback.selectionClick();
                  unawaited(() async {
                    await _stopScanner();
                    await _startScanner();
                  }());
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: p.fg,
                  side: BorderSide(color: p.fg.withValues(alpha: 0.18)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 14,
                  ),
                ),
                child: Text(
                  t('retry'),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final _Palette palette;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 11),
          decoration: BoxDecoration(
            color: selected ? _blue : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 19,
                color: selected ? Colors.white : palette.sub,
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : palette.sub,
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

/// Kad eskanè a: vwal nwa ak yon twou won, 4 kwen ble klere.
class _ScanFramePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = (size.shortestSide * 0.72).clamp(180.0, 320.0);
    final rect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: side,
      height: side,
    );
    final hole = RRect.fromRectAndRadius(rect, const Radius.circular(28));
    final dim = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(hole)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(dim, Paint()..color = Colors.black.withValues(alpha: 0.45));

    final corner = Paint()
      ..color = _blue
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const len = 34.0;
    const r = 28.0;
    // Chak kwen: liy orizontal + ak won + liy vètikal.
    final corners = <Path>[
      Path()
        ..moveTo(rect.left, rect.top + r + len)
        ..lineTo(rect.left, rect.top + r)
        ..arcToPoint(
          Offset(rect.left + r, rect.top),
          radius: const Radius.circular(r),
        )
        ..lineTo(rect.left + r + len, rect.top),
      Path()
        ..moveTo(rect.right - r - len, rect.top)
        ..lineTo(rect.right - r, rect.top)
        ..arcToPoint(
          Offset(rect.right, rect.top + r),
          radius: const Radius.circular(r),
        )
        ..lineTo(rect.right, rect.top + r + len),
      Path()
        ..moveTo(rect.right, rect.bottom - r - len)
        ..lineTo(rect.right, rect.bottom - r)
        ..arcToPoint(
          Offset(rect.right - r, rect.bottom),
          radius: const Radius.circular(r),
        )
        ..lineTo(rect.right - r - len, rect.bottom),
      Path()
        ..moveTo(rect.left + r + len, rect.bottom)
        ..lineTo(rect.left + r, rect.bottom)
        ..arcToPoint(
          Offset(rect.left, rect.bottom - r),
          radius: const Radius.circular(r),
        )
        ..lineTo(rect.left, rect.bottom - r - len),
    ];
    for (final path in corners) {
      canvas.drawPath(path, corner);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Fèy pwofil minimòm apre yon eskanè valab: avatar, non,
/// En ligne/Hors ligne, bouton mesaj. Zewo nimewo.
class _ScannedProfileSheet extends StatelessWidget {
  const _ScannedProfileSheet({required this.dark, required this.profile});

  final bool dark;
  final Map<String, dynamic> profile;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    final otherId = profile['id']?.toString() ?? '';
    final name = (profile['display_name'] as String?)?.trim() ?? '';
    final photo = profile['photo_url'] as String?;
    final hideOnline = profile['privacy_hide_online'] == true;
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 5,
            decoration: BoxDecoration(
              color: p.sub.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 16),
          // Menm Kat Idantite A/B la (san nimewo): bio, Bag Aura,
          // carousel triptych, anivèsè parèt si sèvè a voye yo.
          KenIdentityCard(
            dark: dark,
            name: name.isEmpty ? 'Ken Messenger' : name,
            photoUrl: photo,
            profile: profile,
            userId: otherId.isEmpty ? null : otherId,
          ),
          const SizedBox(height: 8),
          StreamBuilder<Set<String>>(
            stream: ChatService.instance.onlineStream,
            builder: (context, snapshot) {
              final online = !hideOnline &&
                  (snapshot.data ?? const <String>{}).contains(otherId);
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: online
                          ? const Color(0xFF22C55E)
                          : p.sub.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    online ? t('onlineNow') : t('offlineNow'),
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: online ? const Color(0xFF22C55E) : p.sub,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                HapticFeedback.mediumImpact();
                safePop(context, true);
              },
              icon: const Icon(Icons.chat_bubble_rounded, size: 20),
              label: Text(
                t('sendMessageAction'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: _blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(999),
                ),
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
