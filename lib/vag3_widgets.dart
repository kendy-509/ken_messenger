import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:audioplayers/audioplayers.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'nav.dart';
import 'r2_media_service.dart';
import 'vag3_service.dart';

String _t(String k) => AppSettings.instance.t(k);
String _fmtLeft(Duration d) {
  if (d.inHours >= 1) return '${d.inHours} h ${d.inMinutes % 60} min';
  if (d.inMinutes >= 1) return '${d.inMinutes} min';
  return '${d.inSeconds} s';
}

// ---------- #16 Mwen Rive Byen ----------

Future<bool?> showSafeCheckinSheet(
  BuildContext context, {
  required String conversationId,
}) {
  final labelCtrl = TextEditingController();
  final customCtrl = TextEditingController();
  int minutes = 20;
  return safeShowModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setState) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            0,
            18,
            14 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF17171B)
                  : Colors.white,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.shield_rounded,
                      color: Color(0xFF22C55E), size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_t('safeTitle'),
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(_t('safeSub'),
                    style: const TextStyle(fontSize: 13.5, height: 1.35)),
                const SizedBox(height: 14),
                TextField(
                  controller: labelCtrl,
                  maxLength: Vag3Logic.maxLabel,
                  decoration: InputDecoration(
                    hintText: _t('safeLabelHint'),
                    counterText: '',
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final m in [10, 20, 30, 60])
                    ChoiceChip(
                      label: Text(m == 60 ? '1 h' : '$m min'),
                      selected: minutes == m,
                      onSelected: (_) => setState(() => minutes = m),
                    ),
                ]),
                const SizedBox(height: 12),
                TextField(
                  controller: customCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    hintText: _t('safeCustomHint'),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  onChanged: (v) {
                    final n = int.tryParse(v.trim());
                    if (n != null && n >= 1 && n <= 1440) {
                      setState(() => minutes = n);
                    }
                  },
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF22C55E),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(26)),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_t('safeStart')),
                    onPressed: () async {
                      try {
                        await SafeCheckinService.instance.start(
                          conversationId: conversationId,
                          label: labelCtrl.text,
                          deadlineAt:
                              DateTime.now().add(Duration(minutes: minutes)),
                        );
                        if (sheetContext.mounted) {
                          safePop(sheetContext, true);
                        }
                      } catch (_) {
                        if (sheetContext.mounted) {
                          ScaffoldMessenger.of(sheetContext).showSnackBar(
                              SnackBar(content: Text(_t('error'))));
                        }
                      }
                    },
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

/// Banyè trajè aktif anlè chat la (toude bò).
class SafeCheckinBanner extends StatefulWidget {
  const SafeCheckinBanner({super.key, required this.conversationId});
  final String conversationId;
  @override
  State<SafeCheckinBanner> createState() => _SafeCheckinBannerState();
}

class _SafeCheckinBannerState extends State<SafeCheckinBanner> {
  Timer? _tick;
  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<SafeCheckin>>(
      stream:
          SafeCheckinService.instance.watchConversation(widget.conversationId),
      builder: (context, snap) {
        final list = snap.data ?? const <SafeCheckin>[];
        if (list.isEmpty) return const SizedBox.shrink();
        final c = list.first;
        final mine = c.senderId == SafeCheckinService.instance.myId;
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: const Color(0xFF22C55E).withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(children: [
            const Icon(Icons.shield_rounded,
                color: Color(0xFF16A34A), size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${_t('safeInProgress')} · ${_fmtLeft(c.remaining())}'
                '${c.label.isEmpty ? '' : ' · ${c.label}'}',
                style: const TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700),
              ),
            ),
            if (mine) ...[
              TextButton(
                onPressed: () => SafeCheckinService.instance.cancel(c.id),
                child: Text(_t('cancel')),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF22C55E)),
                onPressed: () => SafeCheckinService.instance.arrived(c.id),
                child: Text(_t('safeArrived')),
              ),
            ],
          ]),
        );
      },
    );
  }
}

/// Kat mesaj safe_checkin / safe_alert nan chat la.
class SafeMessageCard extends StatelessWidget {
  const SafeMessageCard({
    super.key,
    required this.body,
    required this.isAlert,
    required this.otherPhone,
  });
  final String body;
  final bool isAlert;
  final String otherPhone;
  @override
  Widget build(BuildContext context) {
    final data = Vag3Logic.decodeSafeBody(body) ?? const {};
    final label = '${data['label'] ?? ''}';
    final lat = (data['lat'] as num?)?.toDouble();
    final lng = (data['lng'] as num?)?.toDouble();
    final color = isAlert ? const Color(0xFFDC2626) : const Color(0xFF16A34A);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(isAlert ? Icons.warning_rounded : Icons.shield_rounded,
                color: color, size: 22),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isAlert ? _t('safeAlertTitle') : _t('safeInProgress'),
                style: TextStyle(
                    fontWeight: FontWeight.w800, color: color, fontSize: 15),
              ),
            ),
          ]),
          if (label.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(fontSize: 13.5)),
          ],
          if (lat != null && lng != null) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.map_rounded, size: 18),
                label: Text(_t('openMaps')),
                onPressed: () => launchUrl(
                  Uri.parse('geo:$lat,$lng?q=$lat,$lng'),
                  mode: LaunchMode.externalApplication,
                ),
              ),
              if (isAlert && otherPhone.isNotEmpty)
                OutlinedButton.icon(
                  icon: const Icon(Icons.call_rounded, size: 18),
                  label: Text(_t('call')),
                  onPressed: () => launchUrl(Uri.parse('tel:$otherPhone')),
                ),
            ]),
          ],
        ],
      ),
    );
  }
}

// ---------- #5 Kof Chat Sekre ----------

/// PIN kof la: hash sha256+salt nan dosye prive app la sèlman.
/// Pa janm an klè, pa sou sèvè. (Pa gen biyometrik pou kounya:
/// limit onèt, okenn nouvo pake lou.)
class VaultPin {
  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ken_vault_pin.json');
  }

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt:$pin')).toString();

  static Future<bool> isSet() async => (await _file()).exists();

  static Future<void> setPin(String pin) async {
    final salt = List.generate(16, (_) => Random.secure().nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    await (await _file())
        .writeAsString(jsonEncode({'salt': salt, 'hash': _hash(salt, pin)}));
  }

  static Future<bool> verify(String pin) async {
    try {
      final data = jsonDecode(await (await _file()).readAsString())
          as Map<String, dynamic>;
      return _hash('${data['salt']}', pin) == data['hash'];
    } catch (_) {
      return false;
    }
  }
}

class VaultPage extends StatefulWidget {
  const VaultPage({super.key, required this.dark});
  final bool dark;
  @override
  State<VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<VaultPage> with WidgetsBindingObserver {
  static const _secureChannel = MethodChannel('ken_messenger/secure');
  bool _unlocked = false;
  bool _blurred = false;
  bool? _pinSet;
  final _pinCtrl = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_secure(true));
    VaultPin.isSet().then((v) {
      if (mounted) setState(() => _pinSet = v);
    });
    unawaited(VaultService.instance.load());
  }

  Future<void> _secure(bool on) async {
    try {
      await _secureChannel.invokeMethod<void>('setSecure', {'secure': on});
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (mounted) {
      setState(() => _blurred = state != AppLifecycleState.resumed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_secure(false));
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4) {
      setState(() => _error = _t('vaultPinShort'));
      return;
    }
    if (_pinSet == false) {
      await VaultPin.setPin(pin);
      if (mounted) {
        setState(() {
          _pinSet = true;
          _unlocked = true;
          _error = null;
        });
      }
      return;
    }
    final ok = await VaultPin.verify(pin);
    if (!mounted) return;
    setState(() {
      _unlocked = ok;
      _error = ok ? null : _t('vaultPinWrong');
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    Widget body;
    if (!_unlocked) {
      body = Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lock_rounded, size: 54),
            const SizedBox(height: 14),
            Text(
              _pinSet == false ? _t('vaultCreatePin') : _t('vaultEnterPin'),
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: fg),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _pinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 8,
              textAlign: TextAlign.center,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'PIN',
                errorText: _error,
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: _submit,
                child: Text(_t('vaultOpen')),
              ),
            ),
          ],
        ),
      );
    } else {
      body = StreamBuilder<List<ConversationSummary>>(
        stream: ChatService.instance.summariesStream(),
        builder: (context, snap) {
          return ValueListenableBuilder<Set<String>>(
            valueListenable: VaultService.instance.hiddenIds,
            builder: (context, hidden, _) {
              final list = (snap.data ?? const <ConversationSummary>[])
                  .where((s) => hidden.contains(s.conversationId) && !s.deleted)
                  .toList();
              if (list.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_t('vaultEmpty'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: fg)),
                  ),
                );
              }
              return ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final s = list[i];
                  return ListTile(
                    leading: const CircleAvatar(
                        child: Icon(Icons.lock_rounded, size: 20)),
                    title: Text(s.otherName,
                        style:
                            TextStyle(color: fg, fontWeight: FontWeight.w700)),
                    subtitle: Text(s.otherPhone),
                    trailing: IconButton(
                      icon: const Icon(Icons.lock_open_rounded),
                      tooltip: _t('vaultRemove'),
                      onPressed: () =>
                          VaultService.instance.unhide(s.conversationId),
                    ),
                    onTap: () => safePush(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ChatPage(
                          dark: dark,
                          otherId: s.otherId,
                          name: s.otherName,
                          phone: s.otherPhone,
                          photoUrl: s.otherPhotoUrl,
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      );
    }
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0E0E11) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        title: Text(_t('vaultTitle'),
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: Stack(fit: StackFit.expand, children: [
        body,
        if (_blurred)
          BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: const ColoredBox(color: Color(0x66000000)),
          ),
      ]),
    );
  }
}

// ---------- #3 Mini Odyo Intro ----------

Future<void> showIntroSheet(BuildContext context,
    {required String? currentRef}) {
  return safeShowModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (_) => _IntroSheet(currentRef: currentRef),
  );
}

class _IntroSheet extends StatefulWidget {
  const _IntroSheet({required this.currentRef});
  final String? currentRef;
  @override
  State<_IntroSheet> createState() => _IntroSheetState();
}

class _IntroSheetState extends State<_IntroSheet> {
  AudioRecorder? _recorder;
  final AudioPlayer _player = AudioPlayer();
  bool _recording = false;
  bool _busy = false;
  String? _path;
  int _durationMs = 0;
  Timer? _timer;
  DateTime? _startedAt;

  @override
  void dispose() {
    _timer?.cancel();
    unawaited(_recorder?.dispose() ?? Future<void>.value());
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _toggleRecord() async {
    if (_recording) {
      await _stop();
      return;
    }
    _recorder ??= AudioRecorder();
    if (!await _recorder!.hasPermission()) return;
    final dir = await getTemporaryDirectory();
    _path = '${dir.path}/intro-${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _recorder!.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: _path!,
    );
    _startedAt = DateTime.now();
    setState(() {
      _recording = true;
      _durationMs = 0;
    });
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      final ms = DateTime.now().difference(_startedAt!).inMilliseconds;
      if (mounted) setState(() => _durationMs = ms);
      if (ms >= Vag3Logic.maxIntroMs) unawaited(_stop());
    });
  }

  Future<void> _stop() async {
    _timer?.cancel();
    final path = await _recorder?.stop();
    if (!mounted) return;
    setState(() {
      _recording = false;
      _path = path ?? _path;
      _durationMs = Vag3Logic.clampIntroMs(_durationMs);
    });
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF17171B) : Colors.white,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(_t('introTitle'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(_t('introSub'),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13.5)),
            const SizedBox(height: 18),
            SizedBox(
              width: 76,
              height: 76,
              child: Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                  value: _durationMs / Vag3Logic.maxIntroMs,
                  strokeWidth: 5,
                ),
                IconButton(
                  iconSize: 34,
                  icon:
                      Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
                  onPressed: _busy ? null : _toggleRecord,
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Text('0:0${(_durationMs / 1000).floor()} / 0:05'),
            const SizedBox(height: 16),
            Row(children: [
              if (_path != null && !_recording)
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(_t('introListen')),
                    onPressed: () => _player.play(DeviceFileSource(_path!)),
                  ),
                ),
              if (_path != null && !_recording) const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: (_path == null || _recording || _busy)
                      ? null
                      : () async {
                          setState(() => _busy = true);
                          try {
                            await IntroAudioService.instance
                                .save(File(_path!), _durationMs);
                            if (context.mounted) safePop(context);
                          } catch (_) {
                            if (context.mounted) {
                              setState(() => _busy = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text(_t('error'))));
                            }
                          }
                        },
                  child: Text(_t('save')),
                ),
              ),
            ]),
            if (widget.currentRef != null)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline_rounded),
                label: Text(_t('introDelete')),
                onPressed: _busy
                    ? null
                    : () async {
                        await IntroAudioService.instance
                            .delete(widget.currentRef);
                        if (context.mounted) safePop(context);
                      },
              ),
          ]),
        ),
      ),
    );
  }
}

/// Pil ▶ Intro sou profil vizitè a.
class IntroPill extends StatefulWidget {
  const IntroPill({super.key, required this.userId});
  final String userId;
  @override
  State<IntroPill> createState() => _IntroPillState();
}

class _IntroPillState extends State<IntroPill> {
  final AudioPlayer _player = AudioPlayer();
  bool _playing = false;
  @override
  void dispose() {
    unawaited(_player.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({String? url, int durationMs})>(
      future: IntroAudioService.instance.fetch(widget.userId),
      builder: (context, snap) {
        final ref = snap.data?.url;
        if (ref == null || ref.isEmpty) return const SizedBox.shrink();
        final secs = ((snap.data?.durationMs ?? 0) / 1000).ceil();
        return Padding(
          padding: const EdgeInsets.only(top: 10),
          child: ActionChip(
            avatar: Icon(
                _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 18),
            label: Text('0:0$secs · ${_t('introShort')}'),
            onPressed: () async {
              if (_playing) {
                await _player.pause();
                setState(() => _playing = false);
                return;
              }
              final url = await R2MediaService.instance.resolve(ref);
              if (url == null) return;
              await _player.play(UrlSource(url));
              setState(() => _playing = true);
              _player.onPlayerComplete.first.then((_) {
                if (mounted) setState(() => _playing = false);
              });
            },
          ),
        );
      },
    );
  }
}
