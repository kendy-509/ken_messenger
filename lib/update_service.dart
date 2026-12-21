import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'ken_log.dart';

/// Mise à jour anndan APK a: APK a konnen otomatikman lè gen
/// nouvo vèsyon (konfigirasyon sou sèvè a, chanjab san build),
/// konsepsyon ekstraòdinè, chwa klikab « Mettre à jour » /
/// « Plus tard », apre 3 jou li vin obligatwa. Tèks la nan lang
/// APK a (4 lang). Silansye si pa gen mise à jour oswa lyen vid.
///
/// [kCurrentBuild] dwe toujou menm ak nimewo apre + nan
/// pubspec.yaml la (1.0.3+4 -> 4).
const int kCurrentBuild = 4;
const String kCurrentVersion = '1.0.3';

/// Lyen mise à jour valab: http/https ak yon host reyèl sèlman.
/// Yon lyen move pa janm parèt kòm « Téléchargé » (vag 3).
bool isValidUpdateUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  if (uri.scheme != 'https' && uri.scheme != 'http') return false;
  return uri.host.isNotEmpty;
}

enum UpdateDecision { none, optional, mandatory }

class UpdateInfo {
  const UpdateInfo({
    required this.latestBuild,
    required this.latestVersion,
    required this.downloadUrl,
    required this.releasedAt,
  });

  final int latestBuild;
  final String latestVersion;
  final String downloadUrl;
  final DateTime? releasedAt;

  /// Desizyon an: anyen si vèsyon an pa pi nouvo oswa lyen an
  /// vid; obligatwa apre 3 jou depi soti a; sinon opsyonèl.
  UpdateDecision decide(DateTime now) {
    if (latestBuild <= kCurrentBuild || downloadUrl.trim().isEmpty) {
      return UpdateDecision.none;
    }
    final released = releasedAt;
    if (released != null &&
        now.isAfter(released.add(const Duration(days: 3)))) {
      return UpdateDecision.mandatory;
    }
    return UpdateDecision.optional;
  }

  factory UpdateInfo.fromRow(Map<String, dynamic> row) => UpdateInfo(
        latestBuild: (row['latest_build'] as num?)?.toInt() ?? 0,
        latestVersion: (row['latest_version'] ?? '').toString(),
        downloadUrl: (row['download_url'] ?? '').toString(),
        releasedAt: row['released_at'] == null
            ? null
            : DateTime.tryParse(row['released_at'].toString())?.toUtc(),
      );
}

/// Pwogrè telechajman mise à jour a anndan APK a: fraksyon
/// 0..1 (null si sèvè a pa bay gwosè a), oktè resevwa/total,
/// chemen fichye a lè li fini.
class UpdateDownloadEvent {
  const UpdateDownloadEvent({
    required this.receivedBytes,
    required this.totalBytes,
    this.filePath,
  });

  final int receivedBytes;
  final int totalBytes;
  final String? filePath;

  double? get fraction =>
      totalBytes > 0 ? (receivedBytes / totalBytes).clamp(0.0, 1.0) : null;
}

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

  static const MethodChannel _installChannel =
      MethodChannel('ken_messenger/install');

  /// Telechaje nouvo APK a ANNDAN app la, ak pwogrè reyèl oktè
  /// pa oktè pou animasyon pousantaj la. Anile abònman an =
  /// telechajman an kanpe, fichye pasyèl la efase.
  Stream<UpdateDownloadEvent> download(UpdateInfo info) {
    late StreamController<UpdateDownloadEvent> controller;
    HttpClient? client;
    IOSink? sink;
    File? file;
    var cancelled = false;
    controller = StreamController<UpdateDownloadEvent>(
      onListen: () async {
        try {
          final dir = await getTemporaryDirectory();
          file = File('${dir.path}/KenMessenger-update.apk');
          if (await file!.exists()) await file!.delete();
          client = HttpClient();
          final request = await client!.getUrl(Uri.parse(info.downloadUrl));
          request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
          final response = await request.close();
          if (response.statusCode != 200) {
            throw HttpException('HTTP ${response.statusCode}');
          }
          final total = response.contentLength;
          var received = 0;
          sink = file!.openWrite();
          await for (final chunk in response) {
            if (cancelled) return;
            received += chunk.length;
            sink!.add(chunk);
            controller.add(UpdateDownloadEvent(
              receivedBytes: received,
              totalBytes: total,
            ));
          }
          await sink!.flush();
          await sink!.close();
          sink = null;
          if (cancelled) return;
          if (received == 0 || (total > 0 && received != total)) {
            throw const HttpException('Telechajman enkonplè');
          }
          controller.add(UpdateDownloadEvent(
            receivedBytes: received,
            totalBytes: total > 0 ? total : received,
            filePath: file!.path,
          ));
          await controller.close();
        } catch (e) {
          if (!cancelled) {
            logError('updateDownload', e);
            controller.addError(e);
            await controller.close();
          }
        } finally {
          client?.close(force: true);
        }
      },
      onCancel: () async {
        cancelled = true;
        client?.close(force: true);
        try {
          await sink?.close();
        } catch (_) {}
        try {
          if (file != null && await file!.exists()) await file!.delete();
        } catch (_) {}
      },
    );
    return controller.stream;
  }

  /// Louvri enstalatè Android la sou APK telechaje a. Retounen
  /// 'ok' si enstalatè a louvri, 'permission' si moun lan dwe
  /// otorize enstalasyon an anvan (ekran paramèt la louvri).
  Future<String> installApk(String path) async {
    final result = await _installChannel.invokeMethod<String>('installApk', {
      'path': path,
    });
    return result ?? 'error';
  }

  /// Li konfigirasyon an sou sèvè a. Erè/rezo = silansye, null.
  Future<UpdateInfo?> check() async {
    try {
      final rows = await Supabase.instance.client
          .from('app_update_config')
          .select()
          .limit(1)
          .timeout(const Duration(seconds: 10));
      if (rows.isEmpty) return null;
      return UpdateInfo.fromRow(Map<String, dynamic>.from(rows.first));
    } catch (e) {
      // Erè rezo/timeout: tras la rete, tchek peryodik la ap
      // re-eseye pou kont li, moun lan pa bezwen relouvri app la.
      logError('updateCheck', e);
      return null;
    }
  }
}

/// Veye mise à jour a nan rasin app la: tcheke lè app la louvri
/// epi lè li retounen devan, montre dialog ekstraòdinè a nan
/// lang APK a. « Plus tard » fèmen l pou sesyon an; apre 3 jou
/// obligatwa, pa gen « Plus tard », pa ka fèmen l san mete ajou.
class UpdateGate extends StatefulWidget {
  const UpdateGate({
    super.key,
    required this.child,
    this.navigatorKey,
    this.checkOverride,
    this.downloadOverride,
    this.installOverride,
    this.checkInterval = const Duration(minutes: 5),
    this.enableRealtime = true,
  });

  final Widget child;

  /// Kle Navigator MaterialApp la. UpdateGate la chita nan
  /// `builder` a, ANLÈ Navigator a: kontèks pa l la pa ka
  /// montre dialog (Flutter pa jwenn Navigator anlè l, erè
  /// silansye, dialog la pa janm parèt). Se kontèks Navigator
  /// a ki montre dialog la.
  final GlobalKey<NavigatorState>? navigatorKey;

  /// Tès sèlman: ranplase lekti sèvè a.
  final Future<UpdateInfo?> Function()? checkOverride;

  /// Tès sèlman: ranplase telechajman/enstalasyon an.
  final Stream<UpdateDownloadEvent> Function(UpdateInfo info)? downloadOverride;
  final Future<String> Function(String path)? installOverride;

  /// Tchek peryodik pandan app la devan: dialog la parèt san
  /// fèmen-relouvri lè konfigirasyon an chanje sou sèvè a.
  final Duration checkInterval;

  /// Tès sèlman: koupe abònman realtime la.
  final bool enableRealtime;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate> with WidgetsBindingObserver {
  bool _checking = false;
  bool _shownThisSession = false;
  Timer? _timer;
  RealtimeChannel? _channel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    _timer = Timer.periodic(widget.checkInterval, (_) => _check());
    if (widget.enableRealtime) _subscribeRealtime();
  }

  /// Realtime sou konfigirasyon an: depi admin lan pibliye nouvo
  /// vèsyon an, dialog la parèt touswit sou telefòn ki louvri
  /// yo. Si tab la pa nan piblikasyon realtime la, tchek
  /// peryodik la rete garanti a, okenn kraze.
  void _subscribeRealtime() {
    try {
      _channel = Supabase.instance.client
          .channel('app-update-config')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'app_update_config',
            callback: (_) => _check(),
          )
          .subscribe((status, error) {
        if (error != null) logError('updateRealtime', error);
      });
    } catch (e) {
      logError('updateRealtime', e);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    final channel = _channel;
    if (channel != null) {
      Supabase.instance.client.removeChannel(channel);
    }
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _check();
  }

  Future<void> _check() async {
    if (_checking || _shownThisSession) return;
    _checking = true;
    try {
      final info = await (widget.checkOverride?.call() ??
          UpdateService.instance.check());
      if (!mounted || info == null) return;
      final decision = info.decide(DateTime.now().toUtc());
      if (decision == UpdateDecision.none) return;
      // _shownThisSession make SÈLMAN lè dialog la parèt vre
      // (anndan _showDialog): yon echèk pa bloke sesyon an,
      // tchek peryodik/realtime la ap re-eseye.
      await _showDialog(info, decision == UpdateDecision.mandatory);
    } catch (e) {
      logError('updateGate', e);
    } finally {
      _checking = false;
    }
  }

  Future<void> _showDialog(UpdateInfo info, bool mandatory) async {
    final t = AppSettings.instance.t;
    // Kontèks Navigator a, pa kontèks UpdateGate la (anlè
    // Navigator a nan builder a, dialog la pa t ka parèt).
    final navContext = widget.navigatorKey?.currentContext;
    if (navContext == null || !navContext.mounted) {
      logError('updateDialog', StateError('Navigator poko pare'));
      return;
    }
    await showDialog<void>(
      context: navContext,
      barrierDismissible: !mandatory,
      builder: (dialogContext) {
        // Dialog la parèt vre: kounya sèlman nou make sesyon an.
        if (!_shownThisSession) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _shownThisSession = true;
          });
        }
        return PopScope(
        canPop: !mandatory,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 420),
          curve: Curves.easeOutBack,
          builder: (context, v, child) => Opacity(
            opacity: v.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.88 + 0.12 * v, child: child),
          ),
          child: Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 24),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2F7CF6),
                      Color(0xFF7C5CFC),
                      Color(0xFF3A1D52)
                    ],
              ),
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF7C5CFC).withValues(alpha: 0.45),
                  blurRadius: 34,
                  offset: const Offset(0, 14),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 78,
                  height: 78,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.45),
                      width: 1.6,
                    ),
                  ),
                  child: const Icon(
                    Icons.system_update_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  t('updateTitle'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                      t('updateBody')
                          .replaceAll('{version}', info.latestVersion),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.88),
                    fontSize: 15,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                // Vèsyon yo klè: ansyen an jòn, nouvo a ble ak
                // mak verifye a, pou moun lan wè ki vèsyon l ap
                // mete a anvan l peze.
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _VersionChip(
                      version: kCurrentVersion,
                      color: const Color(0xFFFFC94D),
                      verified: false,
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(
                        Icons.arrow_forward_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    _VersionChip(
                      version: info.latestVersion,
                      color: const Color(0xFF2F7CF6),
                      verified: true,
                    ),
                  ],
                ),
                if (mandatory) ...[
                  const SizedBox(height: 10),
                  Text(
                    t('updateMandatory'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFFFC94D),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
                const SizedBox(height: 22),
                _UpdateDownloadButton(
                  info: info,
                  mandatory: mandatory,
                      downloadOverride: widget.downloadOverride,
                      installOverride: widget.installOverride,
                  label: t('updateNow'),
                  downloadingLabel: t('updateDownloading'),
                  doneLabel: t('updateDone'),
                  onDone: () {
                    if (!mandatory && dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                ),
                if (!mandatory) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                      child: Text(
                        t('updateLater'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Ti kat vèsyon: ansyen an jòn, nouvo a ble ak mak verifye a.
class _VersionChip extends StatelessWidget {
  const _VersionChip({
    required this.version,
    required this.color,
    required this.verified,
  });

  final String version;
  final Color color;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color, width: 1.6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'v$version',
            style: TextStyle(
              color: color,
              fontSize: 16,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (verified) ...[
            const SizedBox(width: 6),
            Icon(Icons.verified_rounded, color: color, size: 20),
          ],
        ],
      ),
    );
  }
}

/// Bouton mise à jour a: telechajman ANNDAN APK a ak bèl
/// animasyon modèn (ba pwogrè gradyan fluide, pousantaj ki
/// monte dousman, MB telechaje/total), apre enstalatè Android
/// la louvri pou enstalasyon an. Pousantaj la reyèl, oktè pa
/// oktè, okenn fo ba.
class _UpdateDownloadButton extends StatefulWidget {
  const _UpdateDownloadButton({
    required this.info,
    required this.mandatory,
    required this.label,
    required this.downloadingLabel,
    required this.doneLabel,
    required this.onDone,
    this.downloadOverride,
    this.installOverride,
  });

  final UpdateInfo info;
  final bool mandatory;
  final String label;
  final String downloadingLabel;
  final String doneLabel;
  final VoidCallback onDone;
  final Stream<UpdateDownloadEvent> Function(UpdateInfo info)? downloadOverride;
  final Future<String> Function(String path)? installOverride;

  @override
  State<_UpdateDownloadButton> createState() => _UpdateDownloadButtonState();
}

class _UpdateDownloadButtonState extends State<_UpdateDownloadButton>
    with SingleTickerProviderStateMixin {
  StreamSubscription<UpdateDownloadEvent>? _sub;
  double? _fraction;
  int _received = 0;
  int _total = 0;
  String? _filePath;
  bool _downloading = false;
  bool _installing = false;
  bool _done = false;
  bool _error = false;
  bool _needPermission = false;

  // Pousantaj ki parèt la glise dousman vè vre pwogrè a
  // (motion fluide, pa janm sote).
  late final AnimationController _progressAnim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  double _displayFraction = 0;

  void _animateTo(double target) {
    final tween = Tween<double>(begin: _displayFraction, end: target);
    final anim = tween.animate(
      CurvedAnimation(parent: _progressAnim, curve: Curves.easeOutCubic),
    );
    void listener() {
      if (mounted) setState(() => _displayFraction = anim.value);
    }

    anim.addListener(listener);
    _progressAnim.forward(from: 0).whenComplete(() {
      anim.removeListener(listener);
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _progressAnim.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_downloading || _done) return;
    if (_filePath != null) {
      await _install();
      return;
    }
    if (!isValidUpdateUrl(widget.info.downloadUrl)) {
      setState(() => _error = true);
      return;
    }
    setState(() {
      _downloading = true;
      _error = false;
      _needPermission = false;
      _fraction = 0;
      _received = 0;
      _total = 0;
    });
    final stream = widget.downloadOverride?.call(widget.info) ??
        UpdateService.instance.download(widget.info);
    _sub = stream.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          _received = event.receivedBytes;
          _total = event.totalBytes;
          _fraction = event.fraction ?? _fraction;
          if (_fraction != null) _animateTo(_fraction!);
          if (event.filePath != null) _filePath = event.filePath;
        });
        if (event.filePath != null) {
          setState(() {
            _downloading = false;
            _fraction = 1;
          });
          _animateTo(1);
          _install();
    }
      },
      onError: (Object e) {
        logError('updateButton', e);
    if (!mounted) return;
      setState(() {
          _downloading = false;
        _error = true;
      });
      },
    );
    }

  Future<void> _install() async {
    final path = _filePath;
    if (path == null || _installing) return;
    setState(() {
      _installing = true;
      _error = false;
      _needPermission = false;
    });
    var result = 'error';
    try {
      result = await (widget.installOverride?.call(path) ??
          UpdateService.instance.installApk(path));
    } catch (e) {
      logError('updateInstall', e);
    }
    if (!mounted) return;
    setState(() => _installing = false);
    if (result == 'ok') {
      setState(() => _done = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) widget.onDone();
    } else if (result == 'permission') {
      // Ekran paramèt otorizasyon an louvri: moun lan otorize,
      // retounen, peze bouton an ankò, enstalasyon an pati.
      setState(() => _needPermission = true);
    } else {
      setState(() => _error = true);
    }
  }

  void _cancel() {
    _sub?.cancel();
    _sub = null;
    setState(() {
      _downloading = false;
      _fraction = null;
      _received = 0;
      _total = 0;
    });
  }

  String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    return Column(
      children: [
        if (_downloading || _installing || _done) ...[
          // Ba pwogrè modèn: tras dous, ranplisaj gradyan ki
          // glise fluide, pousantaj an gwo ki monte dousman.
          Builder(
            builder: (context) {
              final v = _displayFraction;
              return Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedSwitcher(
              duration: const Duration(milliseconds: 320),
              transitionBuilder: (child, anim) =>
                  ScaleTransition(scale: anim, child: child),
              child: Icon(
                _done
                    ? Icons.check_circle_rounded
                              : Icons.downloading_rounded,
                          key: ValueKey(_done),
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _done ? widget.doneLabel : '${(v * 100).round()}%',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Container(
                    height: 14,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: v.clamp(0.0, 1.0),
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              Color(0xFF38E1C6),
                              Color(0xFF2F7CF6),
                              Color(0xFFB388FF),
                            ],
                          ),
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF38E1C6)
                                  .withValues(alpha: 0.55),
                              blurRadius: 12,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _total > 0
                        ? '${widget.downloadingLabel} '
                            '${_mb(_received)} / ${_mb(_total)} MB'
                        : widget.downloadingLabel,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
              ),
                ],
              );
            },
          ),
          const SizedBox(height: 14),
        ],
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 56,
                child: FilledButton.icon(
                  onPressed:
                      _downloading || _installing || _done ? null : _start,
                  icon: Icon(
                    _done ? Icons.check_circle_rounded : Icons.download_rounded,
                    size: 24,
            ),
            label: Text(
                    _done ? widget.doneLabel : widget.label,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w900,
              ),
            ),
            style: FilledButton.styleFrom(
              backgroundColor:
                  _done ? const Color(0xFF22A06B) : Colors.white,
              foregroundColor:
                  _done ? Colors.white : const Color(0xFF4B2FBF),
              disabledBackgroundColor:
                  _done ? const Color(0xFF22A06B) : Colors.white,
              disabledForegroundColor:
                  _done ? Colors.white : const Color(0xFF4B2FBF),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
            ),
          ),
        ),
            ),
            if (_downloading) ...[
              const SizedBox(width: 10),
              SizedBox(
                width: 56,
                height: 56,
                child: IconButton(
                  onPressed: _cancel,
                  icon: const Icon(Icons.close_rounded),
                  color: Colors.white,
                  style: IconButton.styleFrom(
                    side: BorderSide(
                      color: Colors.white.withValues(alpha: 0.5),
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_needPermission) ...[
          const SizedBox(height: 10),
          Text(
            t('updateInstallPermission'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFFFC94D),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
        if (_error) ...[
          const SizedBox(height: 10),
          Text(
            t('updateError'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Color(0xFFFFC94D),
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ],
    );
  }
}
