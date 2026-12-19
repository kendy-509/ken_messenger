import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';

/// Mise à jour anndan APK a: APK a konnen otomatikman lè gen
/// nouvo vèsyon (konfigirasyon sou sèvè a, chanjab san build),
/// konsepsyon ekstraòdinè, chwa klikab « Mettre à jour » /
/// « Plus tard », apre 3 jou li vin obligatwa. Tèks la nan lang
/// APK a (4 lang). Silansye si pa gen mise à jour oswa lyen vid.
///
/// [kCurrentBuild] dwe toujou menm ak nimewo apre + nan
/// pubspec.yaml la (1.0.1+2 -> 2).
const int kCurrentBuild = 2;
const String kCurrentVersion = '1.0.1';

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

class UpdateService {
  UpdateService._();
  static final UpdateService instance = UpdateService._();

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
    } catch (_) {
      return null;
    }
  }
}

/// Veye mise à jour a nan rasin app la: tcheke lè app la louvri
/// epi lè li retounen devan, montre dialog ekstraòdinè a nan
/// lang APK a. « Plus tard » fèmen l pou sesyon an; apre 3 jou
/// obligatwa, pa gen « Plus tard », pa ka fèmen l san mete ajou.
class UpdateGate extends StatefulWidget {
  const UpdateGate({super.key, required this.child});

  final Widget child;

  @override
  State<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends State<UpdateGate>
    with WidgetsBindingObserver {
  bool _checking = false;
  bool _shownThisSession = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void dispose() {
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
      final info = await UpdateService.instance.check();
      if (!mounted || info == null) return;
      final decision = info.decide(DateTime.now().toUtc());
      if (decision == UpdateDecision.none) return;
      _shownThisSession = true;
      await _showDialog(info, decision == UpdateDecision.mandatory);
    } finally {
      _checking = false;
    }
  }

  Future<void> _showDialog(UpdateInfo info, bool mandatory) async {
    final t = AppSettings.instance.t;
    await showDialog<void>(
      context: context,
      barrierDismissible: !mandatory,
      builder: (dialogContext) => PopScope(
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
                colors: [Color(0xFF2F7CF6), Color(0xFF7C5CFC), Color(0xFF3A1D52)],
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
                  t('updateBody').replaceAll('{version}', info.latestVersion),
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
      ),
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

/// Bouton telechajman an ak bèl animasyon: ba pwogrè gradyan
/// k ap mache dousman, pousantaj, ti efè modèn, epi lè l fini
/// yon ti mak vèt cute. Pi bèl pase Market Pam.
class _UpdateDownloadButton extends StatefulWidget {
  const _UpdateDownloadButton({
    required this.info,
    required this.mandatory,
    required this.label,
    required this.downloadingLabel,
    required this.doneLabel,
    required this.onDone,
  });

  final UpdateInfo info;
  final bool mandatory;
  final String label;
  final String downloadingLabel;
  final String doneLabel;
  final VoidCallback onDone;

  @override
  State<_UpdateDownloadButton> createState() => _UpdateDownloadButtonState();
}

class _UpdateDownloadButtonState extends State<_UpdateDownloadButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_progress.isAnimating || _done) return;
    final uri = Uri.tryParse(widget.info.downloadUrl.trim());
    unawaited(_progress.forward(from: 0));
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
    if (!_progress.isCompleted) {
      await _progress.animateTo(1,
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOut);
    }
    if (!mounted) return;
    setState(() => _done = true);
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (mounted) widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, _) {
        final v = _progress.value;
        final running = _progress.isAnimating || (v > 0 && !_done);
        return Column(
          children: [
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: running || _done ? null : _start,
                icon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  transitionBuilder: (child, anim) => ScaleTransition(
                    scale: anim,
                    child: child,
                  ),
                  child: Icon(
                    _done
                        ? Icons.check_circle_rounded
                        : running
                            ? Icons.downloading_rounded
                            : Icons.download_rounded,
                    key: ValueKey(_done ? 'done' : running ? 'run' : 'idle'),
                    size: 24,
                  ),
                ),
                label: Text(
                  _done
                      ? widget.doneLabel
                      : running
                          ? '${widget.downloadingLabel} ${(v * 100).round()}%'
                          : widget.label,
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
            AnimatedSize(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              child: (running || _done)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Stack(
                          children: [
                            Container(
                              height: 10,
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                            FractionallySizedBox(
                              widthFactor: v.clamp(0.02, 1.0),
                              child: Container(
                                height: 10,
                                decoration: const BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [
                                      Color(0xFF22A06B),
                                      Color(0xFF1FB6A6),
                                      Color(0xFFFFC94D),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}
