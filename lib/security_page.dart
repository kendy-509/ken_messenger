import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'nav.dart';
import 'offline_cache.dart';
import 'security_service.dart';
import 'welcome_page.dart';

const _blue = Color(0xFF2F7CF6);

/// Monte dousman (Motion): kat yo antre youn apre lòt.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 110),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - value)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Pwen PIN yo + klavye chif: 6 pwen ki ranpli an animasyon,
/// shake si PIN la pa bon. San spinner, san klavye sistèm.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.dark,
    required this.onComplete,
    this.shakeSignal = 0,
    this.enabled = true,
  });

  final bool dark;
  final ValueChanged<String> onComplete;
  final int shakeSignal;
  final bool enabled;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad>
    with SingleTickerProviderStateMixin {
  String _pin = '';
  late final AnimationController _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  @override
  void didUpdateWidget(PinPad old) {
    super.didUpdateWidget(old);
    if (widget.shakeSignal != old.shakeSignal) {
      _pin = '';
      _shake.forward(from: 0);
      HapticFeedback.heavyImpact();
    }
  }

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  void _press(String digit) {
    if (!widget.enabled || _pin.length >= 6) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += digit);
    if (_pin.length == 6) {
      final pin = _pin;
      Future<void>.delayed(const Duration(milliseconds: 160), () {
        if (mounted) widget.onComplete(pin);
      });
    }
  }

  void _erase() {
    if (!widget.enabled || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.dark ? Colors.white : const Color(0xFF111114);
    final sub = widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) {
            final t = _shake.value;
            final dx = t == 0 ? 0.0 : (1 - t) * 14 * (t * 6 % 2 < 1 ? 1 : -1);
            return Transform.translate(offset: Offset(dx, 0), child: child);
          },
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 6; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutBack,
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: i < _pin.length ? 16 : 13,
                  height: i < _pin.length ? 16 : 13,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: i < _pin.length ? _blue : Colors.transparent,
                    border: Border.all(
                      color: i < _pin.length ? _blue : sub,
                      width: 1.6,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 30),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          ['', '0', '<'],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final key in row)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: key.isEmpty
                        ? const SizedBox(width: 72, height: 72)
                        : _PadKey(
                            dark: widget.dark,
                            fg: fg,
                            label: key == '<' ? null : key,
                            onTap: key == '<'
                                ? _erase
                                : () => _press(key),
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _PadKey extends StatefulWidget {
  const _PadKey({
    required this.dark,
    required this.fg,
    required this.label,
    required this.onTap,
  });
  final bool dark;
  final Color fg;
  final String? label;
  final VoidCallback onTap;

  @override
  State<_PadKey> createState() => _PadKeyState();
}

class _PadKeyState extends State<_PadKey> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _down = true),
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.88 : 1,
        duration: Duration(milliseconds: _down ? 90 : 320),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: Material(
          color: widget.dark
              ? const Color(0xFF1C1C21)
              : const Color(0xFFF2F2F5),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onTap,
            child: SizedBox(
              width: 72,
              height: 72,
              child: Center(
                child: widget.label == null
                    ? Icon(
                        Icons.backspace_outlined,
                        color: widget.fg,
                        size: 26,
                      )
                    : Text(
                        widget.label!,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w700,
                          color: widget.fg,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Ekran PIN nouvo aparèy la (gate login lan).
class PinVerifyPage extends StatefulWidget {
  const PinVerifyPage({super.key, required this.onVerified});
  final VoidCallback onVerified;

  @override
  State<PinVerifyPage> createState() => _PinVerifyPageState();
}

class _PinVerifyPageState extends State<PinVerifyPage> {
  int _shake = 0;
  bool _busy = false;
  String? _error;

  Future<void> _submit(String pin) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final t = AppSettings.instance.t;
    try {
      final result = await SecurityService.instance.verifyPin(pin);
      if (!mounted) return;
      switch (result['status']) {
        case 'ok':
          HapticFeedback.mediumImpact();
          widget.onVerified();
        case 'locked':
          setState(() {
            _shake++;
            _error = t('twoStepLocked')
                .replaceAll('{n}', '${result['minutes'] ?? 15}');
          });
        default:
          setState(() {
            _shake++;
            _error = t('twoStepWrongPin')
                .replaceAll('{n}', '${result['remaining'] ?? 0}');
          });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _shake++;
        _error = t('securityCheckFailed');
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final dark = AppSettings.instance.dark.value;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const SizedBox(height: 36),
              _Rise(
                index: 0,
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: const BoxDecoration(
                    color: _blue,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: Colors.white,
                    size: 36,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              _Rise(
                index: 1,
                child: Text(
                  t('twoStepVerifyTitle'),
                  style: TextStyle(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _Rise(
                index: 2,
                child: Text(
                  t('twoStepVerifySubtitle'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.5, height: 1.4, color: sub),
                ),
              ),
              const SizedBox(height: 26),
              _Rise(
                index: 3,
                child: PinPad(
                  dark: dark,
                  shakeSignal: _shake,
                  enabled: !_busy,
                  onComplete: _submit,
                ),
              ),
              SizedBox(
                height: 44,
                child: _error == null
                    ? null
                    : Center(
                        child: Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Color(0xFFE5484D),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final done = await safePush<bool>(
                          context,
                          MaterialPageRoute<bool>(
                            builder: (_) => PinResetPage(dark: dark),
                          ),
                        );
                        if (done == true && mounted) widget.onVerified();
                      },
                child: Text(
                  t('pinForgot'),
                  style: const TextStyle(
                    color: _blue,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

/// PIN bliye: kesyon sekirite + modpas => nouvo PIN.
/// Tout verite sou sèvè a; esè yo limite (5 = bloke 15 minit).
class PinResetPage extends StatefulWidget {
  const PinResetPage({super.key, required this.dark});
  final bool dark;

  @override
  State<PinResetPage> createState() => _PinResetPageState();
}

class _PinResetPageState extends State<PinResetPage> {
  final _answer = TextEditingController();
  final _password = TextEditingController();
  String? _question;
  bool _loaded = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final q = await SecurityService.instance.myRecoveryQuestion();
      if (!mounted) return;
      setState(() {
        _question = q;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _continue() async {
    final t = AppSettings.instance.t;
    if (_busy || _answer.text.trim().isEmpty || _password.text.isEmpty) {
      return;
    }
    final pin = await safePush<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => _PinSetupPage(dark: widget.dark),
      ),
    );
    if (pin == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await SecurityService.instance.resetPin(
        answer: _answer.text,
        password: _password.text,
        newPin: pin,
      );
      if (!mounted) return;
      switch (result['status']) {
        case 'ok':
          HapticFeedback.mediumImpact();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(t('pinResetDone')),
              behavior: SnackBarBehavior.floating,
            ),
          );
          safePop(context, true);
        case 'locked':
          setState(
            () => _error = t('twoStepLocked')
                .replaceAll('{n}', '${result['minutes'] ?? 15}'),
          );
        case 'wrong_password':
          setState(() => _error = t('twoStepWrongPassword'));
        case 'too_simple':
          setState(() => _error = t('twoStepPinTooSimple'));
        case 'no_question':
          setState(() => _error = t('pinResetNoQuestion'));
        default:
          setState(
            () => _error = t('pinResetWrongAnswer')
                .replaceAll('{n}', '${result['remaining'] ?? 0}'),
          );
      }
    } catch (_) {
      if (mounted) setState(() => _error = t('securityCheckFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final card = dark ? const Color(0xFF17171C) : const Color(0xFFF7F7F9);
    final canContinue = _loaded &&
        _question != null &&
        !_busy &&
        _answer.text.trim().isNotEmpty &&
        _password.text.isNotEmpty;
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(
          t('pinResetTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _Rise(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: _blue,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.pin_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          t('pinResetTitle'),
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t('pinResetSubtitle'),
                    style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (_loaded && _question == null)
            _Rise(
              index: 1,
              child: Text(
                t('pinResetNoQuestion'),
                style: TextStyle(fontSize: 14.5, height: 1.45, color: fg),
              ),
            )
          else ...[
            _Rise(
              index: 1,
              child: Text(
                _question ?? '',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
            const SizedBox(height: 14),
            _Rise(
              index: 2,
              child: TextField(
                controller: _answer,
                autofocus: true,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: t('pinResetAnswer'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _Rise(
              index: 3,
              child: TextField(
                controller: _password,
                obscureText: true,
                textInputAction: TextInputAction.done,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _continue(),
                decoration: InputDecoration(
                  labelText: t('password'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 14),
              Text(
                _error!,
                style: const TextStyle(
                  color: Color(0xFFE5484D),
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
            const SizedBox(height: 22),
            _Rise(
              index: 4,
              child: FilledButton(
                onPressed: canContinue ? _continue : null,
                style: FilledButton.styleFrom(
                  backgroundColor: _blue,
                  minimumSize: const Size.fromHeight(54),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                ),
                child: Text(
                  t('pinResetContinue'),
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
    );
  }
}

/// Paj sekirite nan pwofil la: PIN + aparèy konfyans, Motion.
class SecurityPage extends StatefulWidget {
  const SecurityPage({super.key, required this.dark});
  final bool dark;

  @override
  State<SecurityPage> createState() => _SecurityPageState();
}

class _SecurityPageState extends State<SecurityPage> {
  List<Map<String, dynamic>> _devices = const [];
  List<Map<String, dynamic>> _history = const [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await SecurityService.instance.status();
      final devices = await SecurityService.instance.listDevices();
      var history = const <Map<String, dynamic>>[];
      try {
        history = await SecurityService.instance.listSessionHistory();
      } catch (_) {
        // SQL istorik la poko kouri: seksyon an rete vid, paj la
        // mache nòmalman.
      }
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _history = history;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<String?> _askPassword() async {
    final t = AppSettings.instance.t;
    final controller = TextEditingController();
    final result = await safeShowDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('twoStepPasswordConfirm')),
        content: TextField(
          controller: controller,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: t('password')),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext),
            child: Text(t('cancel')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, controller.text),
            child: Text(t('save')),
          ),
        ],
      ),
    );
    controller.dispose();
    return (result == null || result.isEmpty) ? null : result;
  }

  Future<void> _setupPin() async {
    final t = AppSettings.instance.t;
    final pin = await safePush<String>(
      context,
      MaterialPageRoute<String>(
        builder: (_) => _PinSetupPage(dark: widget.dark),
      ),
    );
    if (pin == null || !mounted) return;
    final password = await _askPassword();
    if (password == null || !mounted) return;
    try {
      final status = await SecurityService.instance.setPin(pin, password);
      if (!mounted) return;
      switch (status) {
        case 'ok':
          _snack(t('twoStepEnabledMsg'));
          await _load();
        case 'too_simple':
          _snack(t('twoStepPinTooSimple'));
        case 'wrong_password':
          _snack(t('twoStepWrongPassword'));
        default:
          _snack(t('error'));
      }
    } catch (_) {
      if (mounted) _snack(t('error'));
    }
  }

  Future<void> _disablePin() async {
    final t = AppSettings.instance.t;
    final password = await _askPassword();
    if (password == null || !mounted) return;
    try {
      final status = await SecurityService.instance.disablePin(password);
      if (!mounted) return;
      _snack(
        status == 'ok'
            ? t('twoStepDisabledMsg')
            : status == 'wrong_password'
                ? t('twoStepWrongPassword')
                : t('error'),
      );
      if (status == 'ok') await _load();
    } catch (_) {
      if (mounted) _snack(t('error'));
    }
  }

  Future<void> _revoke(Map<String, dynamic> device) async {
    final t = AppSettings.instance.t;
    try {
      await SecurityService.instance.revokeDevice('${device['id']}');
      if (!mounted) return;
      _snack(t('saved'));
      await _load();
    } catch (_) {
      if (mounted) _snack(t('error'));
    }
  }

  Future<void> _revokeOthers() async {
    final t = AppSettings.instance.t;
    try {
      await SecurityService.instance.revokeOtherDevices();
      if (!mounted) return;
      _snack(t('saved'));
      await _load();
    } catch (_) {
      if (mounted) _snack(t('error'));
    }
  }

  /// Klike sou yon aparèy étrange: detay + Révoquer (si aktif)
  /// + Retirer de l'historique ak konfimasyon.
  Future<void> _historyDetail(Map<String, dynamic> row) async {
    final t = AppSettings.instance.t;
    final active = row['disconnected_at'] == null;
    final action = await safeShowDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          '${row['label'] ?? row['platform'] ?? ''} '
          '#${row['device_code'] ?? ''}',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t('unknownDevice')),
            const SizedBox(height: 8),
            Text(
              t('firstConnectedAt').replaceAll(
                '{n}',
                formatSessionDate(
                  '${row['first_connected_at'] ?? row['connected_at'] ?? ''}',
                ),
              ),
            ),
            Text(
              t('lastConnectedAt').replaceAll(
                '{n}',
                formatSessionDate('${row['connected_at'] ?? ''}'),
              ),
            ),
            Text(
              active
                  ? t('currentSession')
                  : t('disconnectedAt').replaceAll(
                      '{n}',
                      formatSessionDate('${row['disconnected_at']}'),
                    ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext),
            child: Text(t('cancel')),
          ),
          if (active)
            TextButton(
              onPressed: () => safePop(dialogContext, 'revoke'),
              child: Text(
                t('revokeDevice'),
                style: const TextStyle(color: Color(0xFFE5484D)),
              ),
            ),
          TextButton(
            onPressed: () => safePop(dialogContext, 'remove'),
            child: Text(
              t('removeFromHistory'),
              style: const TextStyle(color: Color(0xFFE5484D)),
            ),
          ),
        ],
      ),
    );
    if (action == null || !mounted) return;
    if (action == 'revoke') {
      await _revoke({'id': row['device_id']});
      return;
    }
    // Retirer: konfimasyon anvan, apre sèvè a retire liy lan
    // epi revoke sesyon aktif aparèy la touswit.
    final confirmed = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t('removeFromHistory')),
        content: Text(t('removeFromHistoryConfirm')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          TextButton(
            onPressed: () => safePop(dialogContext, true),
            child: Text(
              t('removeFromHistory'),
              style: const TextStyle(color: Color(0xFFE5484D)),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final result = await SecurityService.instance
          .deleteSessionHistory('${row['device_id']}');
      if (!mounted) return;
      _snack(
        result['status'] == 'ok'
            ? t('removeFromHistoryDone')
            : t('error'),
      );
      await _load();
    } catch (_) {
      if (mounted) _snack(t('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final card = dark ? const Color(0xFF17171C) : const Color(0xFFF7F7F9);
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(
          t('twoStepTitle'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _Rise(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: _blue,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shield_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          t('twoStepTitle'),
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                      ValueListenableBuilder<bool>(
                        valueListenable:
                            SecurityService.instance.pinEnabledNotifier,
                        builder: (context, on, _) => Switch(
                          value: on,
                          activeThumbColor: _blue,
                          onChanged: (_) => on ? _disablePin() : _setupPin(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    t('twoStepSubtitle'),
                    style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable:
                        SecurityService.instance.pinEnabledNotifier,
                    builder: (context, on, _) => on
                        ? Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: TextButton.icon(
                              onPressed: _setupPin,
                              icon: const Icon(Icons.pin_rounded, size: 19),
                              label: Text(t('twoStepChangePin')),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 26),
          _Rise(
            index: 1,
            child: Text(
              t('trustedDevices'),
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
          const SizedBox(height: 6),
          _Rise(
            index: 2,
            child: Text(
              t('trustedDevicesSub'),
              style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
            ),
          ),
          const SizedBox(height: 14),
          if (_loaded)
            for (var i = 0; i < _devices.length; i++)
              _Rise(
                index: 3 + i,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      color: card,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.phone_android_rounded,
                          color: fg,
                          size: 26,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_devices[i]['label'] ?? _devices[i]['platform'] ?? ''}'
                                '${_devices[i]['id'] == SecurityService.instance.deviceId ? ' · ${t('thisDevice')}' : ''}',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: fg,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                t('lastActive').replaceAll(
                                  '{n}',
                                  '${_devices[i]['last_seen_at'] ?? ''}'
                                      .split('.')
                                      .first
                                      .replaceAll('T', ' '),
                                ),
                                style: TextStyle(fontSize: 12.5, color: sub),
                              ),
                            ],
                          ),
                        ),
                        if (_devices[i]['id'] !=
                            SecurityService.instance.deviceId)
                          IconButton(
                            onPressed: () => _revoke(_devices[i]),
                            icon: const Icon(
                              Icons.logout_rounded,
                              color: Color(0xFFE5484D),
                            ),
                            tooltip: t('revokeDevice'),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 26),
          Text(
            t('sessionHistory'),
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            t('sessionHistorySub'),
            style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
          ),
          const SizedBox(height: 14),
          if (_loaded && _history.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 18,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_rounded,
                    color: Color(0xFF2F7CF6),
                    size: 26,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      t('sessionHistoryEmpty'),
                      style: TextStyle(fontSize: 13.5, height: 1.4, color: sub),
                    ),
                  ),
                ],
              ),
            ),
          for (var i = 0; i < _history.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                onTap: () => _historyDetail(_history[i]),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: card,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.phone_android_rounded,
                        color: _history[i]['disconnected_at'] == null
                            ? const Color(0xFFE5484D)
                            : sub,
                        size: 26,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${_history[i]['label'] ?? _history[i]['platform'] ?? ''}'
                                    ' #${_history[i]['device_code'] ?? ''}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: fg,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE5484D)
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    t('unknownDevice'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFFE5484D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t('firstConnectedAt').replaceAll(
                                '{n}',
                                formatSessionDate(
                                  '${_history[i]['first_connected_at'] ?? _history[i]['connected_at'] ?? ''}',
                                ),
                              ),
                              style: TextStyle(fontSize: 12.5, color: sub),
                            ),
                            Text(
                              t('lastConnectedAt').replaceAll(
                                '{n}',
                                formatSessionDate(
                                  '${_history[i]['connected_at'] ?? ''}',
                                ),
                              ),
                              style: TextStyle(fontSize: 12.5, color: sub),
                            ),
                            Text(
                              _history[i]['disconnected_at'] == null
                                  ? t('currentSession')
                                  : t('disconnectedAt').replaceAll(
                                      '{n}',
                                      formatSessionDate(
                                        '${_history[i]['disconnected_at']}',
                                      ),
                                    ),
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _history[i]['disconnected_at'] == null
                                    ? const Color(0xFFE5484D)
                                    : sub,
                                fontWeight:
                                    _history[i]['disconnected_at'] == null
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: sub),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 30),
          _Rise(
            index: 7,
            child: Container(
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(20),
              ),
              child: ListTile(
                leading: const Icon(
                  Icons.delete_forever_rounded,
                  color: Color(0xFFE5484D),
                ),
                title: Text(
                  t('deleteAccount'),
                  style: const TextStyle(
                    color: Color(0xFFE5484D),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(t('deleteAccountSubtitle')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => safePush(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => DeleteAccountPage(dark: dark),
                  ),
                ),
              ),
            ),
          ),
          if (_devices.length > 1)
            _Rise(
              index: 6,
              child: TextButton.icon(
                onPressed: _revokeOthers,
                icon: const Icon(
                  Icons.devices_other_rounded,
                  color: Color(0xFFE5484D),
                ),
                label: Text(
                  t('revokeOtherDevices'),
                  style: const TextStyle(color: Color(0xFFE5484D)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PinSetupPage extends StatefulWidget {
  const _PinSetupPage({required this.dark});
  final bool dark;

  @override
  State<_PinSetupPage> createState() => _PinSetupPageState();
}

class _PinSetupPageState extends State<_PinSetupPage> {
  String? _first;
  int _shake = 0;
  String? _error;

  void _complete(String pin) {
    final t = AppSettings.instance.t;
    if (_first == null) {
      setState(() {
        _first = pin;
        _error = null;
      });
      return;
    }
    if (pin != _first) {
      setState(() {
        _first = null;
        _shake++;
        _error = t('twoStepPinMismatch');
      });
      return;
    }
    safePop(context, pin);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final fg = widget.dark ? Colors.white : const Color(0xFF111114);
    return Scaffold(
      backgroundColor: widget.dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(),
              Text(
                _first == null
                    ? t('twoStepCreatePin')
                    : t('twoStepConfirmPin'),
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
              const SizedBox(height: 30),
              PinPad(
                key: ValueKey(_first == null ? 'first' : 'confirm'),
                dark: widget.dark,
                shakeSignal: _shake,
                onComplete: _complete,
              ),
              SizedBox(
                height: 44,
                child: _error == null
                    ? null
                    : Center(
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: Color(0xFFE5484D),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}


/// Efase kont lan: avètisman klè, modpas obligatwa,
/// konfimasyon, efasman sou sèvè a, dekoneksyon touswit.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, required this.dark});
  final bool dark;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _password = TextEditingController();
  final _pin = TextEditingController();
  bool _busy = false;
  String? _error;

  bool get _pinRequired => SecurityService.instance.pinEnabled;
  bool get _ready =>
      _password.text.isNotEmpty &&
      (!_pinRequired || _pin.text.length == 6);

  @override
  void dispose() {
    _password.dispose();
    _pin.dispose();
    super.dispose();
  }

  String _statusError(Map<String, dynamic> result) {
    final t = AppSettings.instance.t;
    final remaining = '${result['remaining'] ?? ''}';
    switch (result['status']) {
      case 'wrong_password':
        return t('deleteAccountWrongPassword').replaceAll('{n}', remaining);
      case 'wrong_pin':
        return t('twoStepWrongPin').replaceAll('{n}', remaining);
      case 'needs_pin':
        return t('deleteAccountPin');
      case 'locked':
        return t('twoStepLocked')
            .replaceAll('{n}', '${result['minutes'] ?? 15}');
      default:
        return t('error');
    }
  }

  Future<void> _delete() async {
    final t = AppSettings.instance.t;
    if (_busy || !_ready) return;
    // 1) Verifye modpas (+ PIN si aktive) sou sèvè a ANVAN
    // dialog final la: move modpas = erè klè touswit, anyen
    // pa siprime. Limit: 5 move esè = blokaj 15 minit.
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final check = await SecurityService.instance.verifyDeleteCredentials(
        _password.text,
        pin: _pinRequired ? _pin.text : null,
      );
      if (!mounted) return;
      if (check['status'] != 'ok') {
        setState(() => _error = _statusError(check));
        return;
      }
    } catch (_) {
      if (mounted) setState(() => _error = t('securityCheckFailed'));
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    // 2) Modpas la bon: dialog konfimasyon final la.
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('deleteAccountConfirmTitle')),
        content: Text(t('deleteAccountConfirmBody')),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFE5484D),
            ),
            onPressed: () => safePop(dialogContext, true),
            child: Text(t('deleteAccount')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await SecurityService.instance.deleteAccount(
        _password.text,
        pin: _pinRequired ? _pin.text : null,
      );
      if (!mounted) return;
      if (result['status'] != 'ok') {
        setState(() => _error = _statusError(result));
        return;
      }
      HapticFeedback.heavyImpact();
      SecurityService.instance.stopWatching();
      // Kont efase: okenn foto/kach pa rete sou telefòn lan.
      await ChatService.instance.clearAccountCache();
      final uid = AuthService.instance.currentUser?.id;
      if (uid != null) await OfflineCache.instance.clear(uid);
      await AuthService.instance.signOutLocal();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('deleteAccountDone')),
          behavior: SnackBarBehavior.floating,
        ),
      );
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute<void>(builder: (_) => const WelcomePage()),
        (_) => false,
      );
    } catch (_) {
      if (mounted) setState(() => _error = t('securityCheckFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final card = dark ? const Color(0xFF17171C) : const Color(0xFFF7F7F9);
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(
          t('deleteAccount'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _Rise(
            index: 0,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE5484D),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.delete_forever_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          t('deleteAccount'),
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: fg,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    t('deleteAccountWarning'),
                    style: TextStyle(fontSize: 14, height: 1.45, color: sub),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _Rise(
            index: 1,
            child: TextField(
              controller: _password,
              obscureText: true,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _delete(),
              decoration: InputDecoration(
                labelText: t('deleteAccountPassword'),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ),
          if (_pinRequired) ...[
            const SizedBox(height: 14),
            TextField(
              controller: _pin,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _delete(),
              decoration: InputDecoration(
                labelText: t('deleteAccountPin'),
                counterText: '',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 14),
            Text(
              _error!,
              style: const TextStyle(
                color: Color(0xFFE5484D),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 22),
          _Rise(
            index: 2,
            child: FilledButton(
              onPressed: _busy || !_ready ? null : _delete,
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFE5484D),
                minimumSize: const Size.fromHeight(54),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: Text(
                t('deleteAccount'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Dat/lè sesyon an nan lè lokal telefòn lan: jj/mm/aaaa hh:mm.
String formatSessionDate(String iso) {
  final parsed = DateTime.tryParse(iso);
  if (parsed == null) return iso;
  final local = parsed.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.day)}/${two(local.month)}/${local.year} '
      '${two(local.hour)}:${two(local.minute)}';
}
