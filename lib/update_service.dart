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
/// pubspec.yaml la (1.0.5+6 -> 6).
const int kCurrentBuild = 24;
const String kCurrentVersion = '1.0.16';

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
    this.downloadUrlArm32 = '',
  });

  final int latestBuild;
  final String latestVersion;

  /// Lyen arm64 la (download_url konfig la).
  final String downloadUrl;

  /// Lyen arm32 la: download_url_arm32 konfig la si la, sinon
  /// derive depi lyen arm64 la (KenMessenger.apk ->
  /// KenMessenger-arm32.apk, menm Release la).
  final String downloadUrlArm32;
  final DateTime? releasedAt;

  String get arm32Url {
    if (downloadUrlArm32.trim().isNotEmpty) return downloadUrlArm32.trim();
    final url = downloadUrl.trim();
    if (url.endsWith('KenMessenger.apk')) {
      return url.replaceFirst('KenMessenger.apk', 'KenMessenger-arm32.apk');
    }
    return '';
  }

  UpdateInfo withUrl(String url) => UpdateInfo(
        latestBuild: latestBuild,
        latestVersion: latestVersion,
        downloadUrl: url,
        releasedAt: releasedAt,
        downloadUrlArm32: downloadUrlArm32,
      );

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
        downloadUrlArm32: (row['download_url_arm32'] ?? '').toString(),
        releasedAt: row['released_at'] == null
            ? null
            : DateTime.tryParse(row['released_at'].toString())?.toUtc(),
      );
}

/// Rezolisyon ABI otomatik: bouton Mettre à jour la telechaje
/// bon ABI aparèy la pou kont li (arm32 si aparèy la arm32
/// sèlman, sinon arm64; ABI enkoni = arm64 fallback pwòp).
/// Dyalòg la rete senp, yon sèl bouton, okenn chwa pou moun lan.
UpdateInfo resolveUpdateAbi(UpdateInfo info, List<String> abis) {
  final arm32 = info.arm32Url;
  final isArm64 = abis.contains('arm64-v8a');
  final isArm32 = abis.contains('armeabi-v7a') || abis.contains('armeabi');
  if (!isArm64 && isArm32 && arm32.isNotEmpty) {
    return info.withUrl(arm32);
  }
  return info;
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
  static const EventChannel _progressChannel =
      EventChannel('ken_messenger/update_progress');

  // Telechajman an viv nan sèvis la, PA nan dialog la: moun
  // lan ka soti nan dialog la, ale Akèy, minimize app la,
  // telechajman an kontinye (sèvis foreground Android la).
  // Dialog la rebranche sou pwogrè a lè li reparèt.
  final StreamController<UpdateDownloadEvent> _progress =
      StreamController<UpdateDownloadEvent>.broadcast();
  StreamSubscription<UpdateDownloadEvent>? _activeSub;
  UpdateInfo? _downloadingInfo;
  UpdateDownloadEvent? _lastEvent;
  String? _readyFilePath;
  int? _readyBuild;
  String? _readyUrl;

  Stream<UpdateDownloadEvent> get progress async* {
    final last = _lastEvent;
    if (last != null) yield last;
    yield* _progress.stream;
  }

  bool get isDownloading => _activeSub != null;

  /// Fichye pare a sèlman si se menm build LA ak menm URL la:
  /// yon fichye arm64 pare pa janm sèvi pou lyen 32 bits la.
  String? readyFilePathFor(int build, [String? url]) =>
      _readyBuild == build && (url == null || _readyUrl == url)
          ? _readyFilePath
          : null;

  void _emit(UpdateDownloadEvent event) {
    _lastEvent = event;
    if (event.filePath != null) {
      _readyFilePath = event.filePath;
      _readyBuild = _downloadingInfo?.latestBuild;
      _readyUrl = _downloadingInfo?.downloadUrl;
    }
    if (!_progress.isClosed) _progress.add(event);
  }

  void _emitError(Object e) {
    _lastEvent = null;
    if (!_progress.isClosed) _progress.addError(e);
  }

  /// Lanse telechajman an an background. Si li deja ap mache
  /// pou menm vèsyon an, oswa fichye a deja pare, anyen pa
  /// relanse: pwogrè a rete disponib sou [progress].
  void startDownload(
    UpdateInfo info, {
    Stream<UpdateDownloadEvent> Function(UpdateInfo info)? override,
  }) {
    if (readyFilePathFor(info.latestBuild, info.downloadUrl) != null) {
      final last = _lastEvent;
      if (last != null) _emit(last);
      return;
    }
    if (_activeSub != null &&
        _downloadingInfo?.latestBuild == info.latestBuild &&
        _downloadingInfo?.downloadUrl == info.downloadUrl) {
      return;
    }
    // Lòt ABI a mande: ansyen fichye pare a pa sèvi, nouvo
    // telechajman an pati pwòp sou bon URL la.
    consumeReadyFile();
    _activeSub?.cancel();
    _downloadingInfo = info;
    _lastEvent = null;
    final stream = override?.call(info) ?? _downloadNativeOrDart(info);
    _activeSub = stream.listen(
      _emit,
      onError: (Object e) {
        logError('updateDownload', e);
        _activeSub = null;
        _emitError(e);
      },
      onDone: () => _activeSub = null,
    );
  }

  /// Anile telechajman background la nèt (bouton X la sèlman;
  /// soti nan dialog la pa anile anyen).
  Future<void> cancelDownload() async {
    await _activeSub?.cancel();
    _activeSub = null;
    _lastEvent = null;
    try {
      await _installChannel.invokeMethod<void>('cancelDownload');
    } catch (_) {}
  }

  /// Fichye pare a konsome (enstalasyon pase oswa echwe):
  /// pwochen fwa a re-telechaje pwòp.
  void consumeReadyFile() {
    _readyFilePath = null;
    _readyBuild = null;
    _readyUrl = null;
    _lastEvent = null;
  }

  void resetDownloadForTest() {
    _activeSub?.cancel();
    _activeSub = null;
    _downloadingInfo = null;
    consumeReadyFile();
  }

  /// Telechajman natif foreground service la (background vre,
  /// notifikasyon pwogrè); si kanal la pa la (tès/desktop),
  /// tonbe sou telechajman Dart la.
  Stream<UpdateDownloadEvent> _downloadNativeOrDart(UpdateInfo info) async* {
    try {
      final support = await getApplicationSupportDirectory();
      final dir = Directory('${support.path}/updates');
      await dir.create(recursive: true);
      final path = '${dir.path}/KenMessenger-update.apk';
      final started = await _installChannel.invokeMethod<bool>(
        'startDownload',
        {'url': info.downloadUrl, 'path': path},
      );
      if (started != true) throw StateError('sèvis la pa demare');
      await for (final raw in _progressChannel.receiveBroadcastStream()) {
        final map = Map<String, dynamic>.from(raw as Map);
        if (map['error'] != null) {
          throw HttpException(map['error'].toString());
        }
        yield UpdateDownloadEvent(
          receivedBytes: (map['received'] as num?)?.toInt() ?? 0,
          totalBytes: (map['total'] as num?)?.toInt() ?? 0,
          filePath: map['filePath']?.toString(),
        );
        if (map['filePath'] != null) break;
      }
    } on MissingPluginException {
      yield* _downloadDart(info);
    }
  }

  /// Telechajman Dart rezèv la (san sèvis natif la), pwogrè
  /// reyèl oktè pa oktè. Anile abònman an = telechajman an
  /// kanpe, fichye pasyèl la efase.
  Stream<UpdateDownloadEvent> _downloadDart(UpdateInfo info) {
    late StreamController<UpdateDownloadEvent> controller;
    HttpClient? client;
    IOSink? sink;
    File? file;
    var cancelled = false;
    controller = StreamController<UpdateDownloadEvent>(
      onListen: () async {
        try {
          // Dosye sipò a (files/), PA kach tanporè a: Android
          // / MIUI ka efase kach la pandan moun lan nan paramèt
          // otorizasyon an, enstalatè a jwenn fichye a disparèt
          // epi li echwe ak mesaj jenerik la. Files/ pa efase.
          final support = await getApplicationSupportDirectory();
          final dir = Directory('${support.path}/updates');
          await dir.create(recursive: true);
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
          // Entegrite: yon APK se yon ZIP (PK\x03\x04). Si sèvè
          // a voye yon paj erè HTML, enstalatè a ta echwe san
          // eksplikasyon: nou detekte l isit la, re-telechajman
          // an rete posib.
          final head = await file!
              .openRead(0, 4)
              .fold<List<int>>([], (a, b) => a..addAll(b));
          if (head.length < 4 ||
              head[0] != 0x50 ||
              head[1] != 0x4B ||
              head[2] != 0x03 ||
              head[3] != 0x04) {
            await file!.delete();
            throw const HttpException('Fichye telechaje a pa yon APK');
          }
          // Fen ZIP la (EOCD PK\x05\x06) dwe la: san li,
          // telechajman an koupe epi enstalatè Android la di
          // « Un problème est survenu lors de l'analyse du
          // package » (foto Kendy a). Nou detekte l anvan.
          final raf = await file!.open();
          final len = await raf.length();
          final tailLen = len < 65557 ? len : 65557;
          await raf.setPosition(len - tailLen);
          final tail = await raf.read(tailLen);
          await raf.close();
          var eocd = false;
          for (var i = 0; i + 3 < tail.length; i++) {
            if (tail[i] == 0x50 &&
                tail[i + 1] == 0x4B &&
                tail[i + 2] == 0x05 &&
                tail[i + 3] == 0x06) {
              eocd = true;
              break;
            }
          }
          if (!eocd) {
            await file!.delete();
            throw const HttpException('Telechajman an koupe (pa gen fen APK)');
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

  /// Èske otorizasyon enstalasyon an deja bay? San louvri
  /// paramèt yo: sèvi lè moun lan retounen depi paramèt yo
  /// pou enstalasyon an pati pou kont li, san bouk paramèt.
  Future<bool> canInstall() async {
    try {
      return await _installChannel.invokeMethod<bool>('canInstall') ?? false;
    } catch (e) {
      logError('updateCanInstall', e);
      return false;
    }
  }

  /// ABI aparèy la (Build.SUPPORTED_ABIS natif la): deteksyon
  /// otomatik pou bouton prensipal la telechaje bon APK a.
  /// Erè/kanal absan = lis vid, prensipal la rete arm64.
  Future<List<String>> deviceAbis() async {
    try {
      final raw = await _installChannel
          .invokeMethod<List<dynamic>>('deviceAbis')
          .timeout(const Duration(milliseconds: 200));
      return (raw ?? const []).map((e) => e.toString()).toList();
    } catch (e) {
      logError('updateAbis', e);
      return const [];
    }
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
    this.canInstallOverride,
    this.abisOverride,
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
  final Future<bool> Function()? canInstallOverride;

  /// Tès sèlman: ranplase deteksyon ABI aparèy la.
  final Future<List<String>> Function()? abisOverride;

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
  bool _dialogOpen = false;
  UpdateInfo? _lastInfo;
  bool _lastMandatory = false;
  Timer? _timer;
  RealtimeChannel? _channel;
  StreamSubscription<UpdateDownloadEvent>? _progressSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
    _timer = Timer.periodic(widget.checkInterval, (_) => _check());
    if (widget.enableRealtime) _subscribeRealtime();
    // Telechajman background la fini pandan moun lan te soti
    // nan dialog la: dialog la reparèt epi enstalasyon an
    // pati pou kont li (otorizasyon deja bay) oswa li mande
    // otorizasyon an, apre li enstale otomatikman.
    _progressSub = UpdateService.instance.progress.listen(
      (event) {
        if (event.filePath == null || _dialogOpen || !mounted) return;
        final info = _lastInfo;
        if (info == null) return;
        _showDialog(info, _lastMandatory);
      },
      onError: (_) {},
    );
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
    _progressSub?.cancel();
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
      _lastInfo = info;
      _lastMandatory = decision == UpdateDecision.mandatory;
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
    // Deteksyon ABI otomatik: prensipal la bon ABI a, segondè
    // a lòt la anba a kòm ti opsyon.
    final abis = await (widget.abisOverride?.call() ??
        UpdateService.instance.deviceAbis());
    final primary = resolveUpdateAbi(info, abis);
    // Kontèks Navigator a, pa kontèks UpdateGate la (anlè
    // Navigator a nan builder a, dialog la pa t ka parèt).
    final navContext = widget.navigatorKey?.currentContext;
    if (navContext == null || !navContext.mounted) {
      logError('updateDialog', StateError('Navigator poko pare'));
      return;
    }
    _dialogOpen = true;
    try {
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
                // SafeArea: dyalòg la pa janm bare ba navigasyon /
                // tab bar la, menm sou ti ekran.
                insetPadding: EdgeInsets.fromLTRB(
                  24,
                  MediaQuery.viewPaddingOf(dialogContext).top + 16,
                  24,
                  MediaQuery.viewPaddingOf(dialogContext).bottom + 16,
                ),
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
                  child: SingleChildScrollView(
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
                          info: primary,
                          // Lyen sekou 32 bits la sèlman arm32/enkonu:
                          // telefòn arm64 konfime pa dwe enstale 32 bits.
                          arm32Info: abis.contains('arm64-v8a') ||
                                  info.arm32Url.isEmpty
                              ? null
                              : info.withUrl(info.arm32Url),
                          arm32Label: t('updateArm32'),
                          mandatory: mandatory,
                          downloadOverride: widget.downloadOverride,
                          installOverride: widget.installOverride,
                          canInstallOverride: widget.canInstallOverride,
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
                              onPressed: () =>
                                  Navigator.of(dialogContext).pop(),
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
            ),
          );
        },
      );
    } finally {
      _dialogOpen = false;
    }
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
    this.arm32Info,
    this.arm32Label = '',
    required this.mandatory,
    required this.label,
    required this.downloadingLabel,
    required this.doneLabel,
    required this.onDone,
    this.downloadOverride,
    this.installOverride,
    this.canInstallOverride,
  });

  final UpdateInfo info;

  /// Ti lyen sekou 32 bits la anba bouton prensipal la: si
  /// deteksyon an ta twonpe l, moun lan klike l dirèkteman.
  final UpdateInfo? arm32Info;
  final String arm32Label;
  final bool mandatory;
  final String label;
  final String downloadingLabel;
  final String doneLabel;
  final VoidCallback onDone;

  final Stream<UpdateDownloadEvent> Function(UpdateInfo info)? downloadOverride;
  final Future<String> Function(String path)? installOverride;
  final Future<bool> Function()? canInstallOverride;

  @override
  State<_UpdateDownloadButton> createState() => _UpdateDownloadButtonState();
}

class _UpdateDownloadButtonState extends State<_UpdateDownloadButton>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  StreamSubscription<UpdateDownloadEvent>? _sub;
  double? _fraction;
  int _received = 0;
  int _total = 0;
  String? _filePath;
  bool _downloading = false;
  bool _installing = false;
  bool _done = false;
  bool _error = false;
  bool _installError = false;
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
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Rebranche sou telechajman background la: si li te deja
    // ap mache (moun lan te soti nan dialog la), pwogrè a
    // reparèt; si fichye a deja pare, enstalasyon an pati
    // pou kont li.
    final ready = UpdateService.instance
        .readyFilePathFor(widget.info.latestBuild, widget.info.downloadUrl);
    if (ready != null) {
      _filePath = ready;
      _fraction = 1;
      _displayFraction = 1;
      WidgetsBinding.instance.addPostFrameCallback((_) => _install());
    } else if (UpdateService.instance.isDownloading) {
      _downloading = true;
    }
    _sub = UpdateService.instance.progress.listen(
      (event) {
        if (!mounted || _done) return;
        setState(() {
          _received = event.receivedBytes;
          _total = event.totalBytes;
          _fraction = event.fraction ?? _fraction;
          if (_fraction != null) _animateTo(_fraction!);
          if (event.filePath != null) {
            _filePath = event.filePath;
            _downloading = false;
            _fraction = 1;
          } else {
            _downloading = true;
          }
        });
        if (event.filePath != null) {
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
          _filePath = null;
        });
      },
    );
  }

  /// Moun lan retounen depi paramèt otorizasyon an: si li
  /// otorize, enstalasyon an pati pou kont li (pa bezwen
  /// peze ankò); si li pa otorize, mesaj la rete, okenn
  /// bouk paramèt.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !_needPermission) return;
    () async {
      final allowed = await (widget.canInstallOverride?.call() ??
          UpdateService.instance.canInstall());
      if (!mounted || !allowed) return;
      setState(() => _needPermission = false);
      await _install();
    }();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _progressAnim.dispose();
    super.dispose();
  }

  Future<void> _start([UpdateInfo? target]) async {
    if (_downloading || _installing || _done) return;
    final info = target ?? widget.info;
    final ready = UpdateService.instance
        .readyFilePathFor(info.latestBuild, info.downloadUrl);
    if (ready != null) {
      _filePath = ready;
      await _install();
      return;
    }
    if (!isValidUpdateUrl(info.downloadUrl)) {
      setState(() => _error = true);
      return;
    }
    setState(() {
      _downloading = true;
      _error = false;
      _installError = false;
      _needPermission = false;
      _fraction = 0;
      _received = 0;
      _total = 0;
    });
    // Background: soti nan dialog la / minimize app la pa
    // kanpe telechajman an; fini = enstalasyon otomatik.
    UpdateService.instance.startDownload(
      info,
      override: widget.downloadOverride,
    );
  }

  Future<void> _install() async {
    final path = _filePath;
    if (path == null || _installing) return;
    setState(() {
      _installing = true;
      _error = false;
      _installError = false;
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
      UpdateService.instance.consumeReadyFile();
      setState(() => _done = true);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      if (mounted) widget.onDone();
    } else if (result == 'permission') {
      // Ekran paramèt otorizasyon an louvri: moun lan otorize,
      // retounen, peze bouton an ankò, enstalasyon an pati.
      setState(() => _needPermission = true);
    } else {
      // Enstalasyon an echwe (fichye disparèt, enstalatè a
      // refize...): mesaj la di se enstalasyon an, pa lyen
      // an, epi _filePath la efase pou pwochen peze a
      // RE-TELECHAJE olye l re-eseye menm fichye mouri a
      // pou tout tan (se bouk sa a Kendy te tonbe ladan l).
      logError('updateInstallResult', result);
      UpdateService.instance.consumeReadyFile();
      setState(() {
        _installError = true;
        _filePath = null;
        _fraction = null;
        _received = 0;
        _total = 0;
      });
    }
  }

  void _cancel() {
    // X la sèlman anile background la nèt.
    UpdateService.instance.cancelDownload();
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
        if (widget.arm32Info != null &&
            isValidUpdateUrl(widget.arm32Info!.downloadUrl)) ...[
          const SizedBox(height: 6),
          TextButton.icon(
            key: const ValueKey('update-arm32-link'),
            onPressed: _downloading || _installing || _done
                ? null
                : () => _start(widget.arm32Info),
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(
              widget.arm32Label,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                decoration: TextDecoration.underline,
              ),
            ),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white.withValues(alpha: 0.92),
              disabledForegroundColor: Colors.white.withValues(alpha: 0.45),
              minimumSize: const Size(48, 44),
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
          ),
        ],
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
        if (_error || _installError) ...[
          const SizedBox(height: 10),
          Text(
            _installError ? t('updateInstallError') : t('updateError'),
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
