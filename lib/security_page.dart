import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';
import 'nav.dart';
import 'security_service.dart';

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
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            children: [
              const Spacer(),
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
              const Spacer(),
            ],
          ),
        ),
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
      if (!mounted) return;
      setState(() {
        _devices = devices;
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
