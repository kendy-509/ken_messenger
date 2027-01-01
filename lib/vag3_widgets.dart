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
import 'biometric_service.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'nav.dart';
import 'r2_media_service.dart';
import 'ui_polish.dart';
import 'vag3_service.dart';

String _t(String k) => AppSettings.instance.t(k);
String _fmtLeft(Duration d) {
  if (d.inHours >= 1) return '${d.inHours} h ${d.inMinutes % 60} min';
  if (d.inMinutes >= 1) return '${d.inMinutes} min';
  return '${d.inSeconds} s';
}

/// #16: tèks trajè a toujou nwa/fonse epi gra sou fond klè,
/// blan gra sou fond fonse — toude bò (moun k ap vwayaje a ak
/// kontak la), nan banyè a, kat la ak sheet la. Pa janm tèks
/// gri fèb sou fond vèt/klè a.
Color _safeFg(bool dark) => dark ? Colors.white : const Color(0xFF111114);
Color _safeSub(bool dark) =>
    dark ? const Color(0xFFE7E7EC) : const Color(0xFF2B2B30);

// ---------- #16 Mwen Rive Byen ----------

Future<bool?> showSafeCheckinSheet(
  BuildContext context, {
  required String conversationId,
}) {
  final labelCtrl = TextEditingController();
  final customCtrl = TextEditingController();
  int minutes = 20;
  bool busy = false;
  return safeShowModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setState) {
        final dark = Theme.of(context).brightness == Brightness.dark;
        final fg = _safeFg(dark);
        final sub = _safeSub(dark);

        Future<void> doStart(bool shareLocation) async {
          if (busy) return;
          setState(() => busy = true);
          try {
            await SafeCheckinService.instance.start(
              conversationId: conversationId,
              label: labelCtrl.text,
              deadlineAt: DateTime.now().add(Duration(minutes: minutes)),
              shareLocation: shareLocation,
            );
            if (sheetContext.mounted) safePop(sheetContext, true);
          } catch (_) {
            if (sheetContext.mounted) {
              setState(() => busy = false);
              ScaffoldMessenger.of(sheetContext).showSnackBar(
                SnackBar(content: Text(_t('error'))),
              );
            }
          }
        }

        // #16: pèmisyon pozisyon an mande klè ANVAN start la:
        // eksplikasyon anvan demann sistèm lan, mesaj klè si
        // refize oswa GPS fèmen, san crash — epi chwa pou
        // kòmanse san pozisyon an rete la.
        Future<void> askThenStart() async {
          if (busy) return;
          final service = SafeCheckinService.instance;
          final status = await service.checkLocation();
          if (!sheetContext.mounted) return;
          if (status == SafeLocationStatus.ok) {
            await doStart(true);
            return;
          }
          final choice = await safeShowDialog<String>(
            context: sheetContext,
            guardKey: 'safe-location',
            builder: (dialogContext) => AlertDialog(
              title: Text(
                status == SafeLocationStatus.gpsOff
                    ? _t('gpsOff')
                    : 'Partager votre position ?',
                style: TextStyle(
                  color: _safeFg(
                    Theme.of(dialogContext).brightness == Brightness.dark,
                  ),
                  fontWeight: FontWeight.w800,
                ),
              ),
              content: Text(
                status == SafeLocationStatus.gpsOff
                    ? 'Activez le GPS pour partager votre position '
                        'pendant le trajet, ou démarrez sans position.'
                    : 'Votre contact verra votre dernière position '
                        'seulement si l’alerte se déclenche. '
                        'Autorisez la localisation pour l’activer.',
                style: const TextStyle(
                  fontSize: 14.5,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => safePop(dialogContext, 'cancel'),
                  child: Text(_t('cancel')),
                ),
                TextButton(
                  onPressed: () => safePop(dialogContext, 'without'),
                  child: const Text('Sans position'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => safePop(
                    dialogContext,
                    status == SafeLocationStatus.gpsOff
                        ? 'gpsSettings'
                        : 'authorize',
                  ),
                  child: Text(
                    status == SafeLocationStatus.gpsOff
                        ? _t('openLocationSettings')
                        : 'Autoriser',
                  ),
                ),
              ],
            ),
          );
          if (!sheetContext.mounted) return;
          switch (choice) {
            case 'without':
              await doStart(false);
            case 'gpsSettings':
              await service.openLocationSettings();
            case 'authorize':
              final result = await service.requestLocation();
              if (!sheetContext.mounted) return;
              if (result == SafeLocationStatus.ok) {
                await doStart(true);
              } else {
                // Refize / GPS fèmen: mesaj klè, pa crash, epi
                // trajè a ka toujou kòmanse san pozisyon.
                final retry = await safeShowDialog<String>(
                  context: sheetContext,
                  guardKey: 'safe-location-refused',
                  builder: (dialogContext) => AlertDialog(
                    title: Text(
                      result == SafeLocationStatus.gpsOff
                          ? _t('gpsOff')
                          : _t('safePositionNotShared'),
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    content: Text(
                      result == SafeLocationStatus.gpsOff
                          ? _t('safeGpsOffAlert')
                          : _t('locationPermissionDenied'),
                      style: const TextStyle(
                        fontSize: 14.5,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => safePop(dialogContext, 'cancel'),
                        child: Text(_t('cancel')),
                      ),
                      if (result == SafeLocationStatus.deniedForever)
                        TextButton(
                          onPressed: () =>
                              safePop(dialogContext, 'appSettings'),
                          child: Text(_t('openPhoneSettings')),
                        ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF16A34A),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () => safePop(dialogContext, 'without'),
                        child: Text(_t('safeStartWithoutLocation')),
                      ),
                    ],
                  ),
                );
                if (!sheetContext.mounted) return;
                if (retry == 'without') {
                  await doStart(false);
                } else if (retry == 'appSettings') {
                  await service.openAppSettings();
                }
              }
            default:
              break;
          }
        }

        return SafeArea(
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
                color: dark ? const Color(0xFF17171B) : Colors.white,
                borderRadius: BorderRadius.circular(26),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.82,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        const Icon(Icons.shield_rounded,
                            color: Color(0xFF16A34A), size: 28),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _t('safeTitle'),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: fg,
                            ),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                        _t('safeSub'),
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: sub,
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: labelCtrl,
                        maxLength: Vag3Logic.maxLabel,
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                        cursorColor: fg,
                        decoration: InputDecoration(
                          hintText: _t('safeLabelHint'),
                          hintStyle: TextStyle(
                            color: sub,
                            fontWeight: FontWeight.w600,
                          ),
                          counterText: '',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final m in [10, 20, 30, 60])
                          ChoiceChip(
                            label: Text(m == 60 ? '1 h' : '$m min'),
                            labelStyle: TextStyle(
                              color: minutes == m ? Colors.white : fg,
                              fontWeight: FontWeight.w800,
                            ),
                            selectedColor: const Color(0xFF16A34A),
                            backgroundColor: dark
                                ? const Color(0xFF232329)
                                : const Color(0xFFF1F1F4),
                            selected: minutes == m,
                            onSelected: (_) => setState(() => minutes = m),
                          ),
                      ]),
                      const SizedBox(height: 12),
                      // Minit lib: moun lan ekri kantite li vle a
                      // (1 a 1440), chip yo se rakousi sèlman.
                      TextField(
                        controller: customCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly
                        ],
                        style: TextStyle(
                          color: fg,
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                        ),
                        cursorColor: fg,
                        decoration: InputDecoration(
                          hintText: _t('safeCustomHint'),
                          hintStyle: TextStyle(
                            color: sub,
                            fontWeight: FontWeight.w600,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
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
                            backgroundColor: const Color(0xFF16A34A),
                            foregroundColor: Colors.white,
                            textStyle: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w800,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(26),
                            ),
                          ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: Text(_t('safeStart')),
                          onPressed: busy ? null : askThenStart,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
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
  // Stream lan kreye yon sèl fwa (pa nan build): tick 20s la
  // rebuild banyè a san re-join safe_checkins.
  late Stream<List<SafeCheckin>> _stream;

  @override
  void initState() {
    super.initState();
    _stream =
        SafeCheckinService.instance.watchConversation(widget.conversationId);
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(SafeCheckinBanner old) {
    super.didUpdateWidget(old);
    if (old.conversationId != widget.conversationId) {
      _stream =
          SafeCheckinService.instance.watchConversation(widget.conversationId);
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    // Fond solid (pa transparan sou wallpaper a): tèks nwa gra
    // sou vèt klè, blan gra sou vèt fonse — lizib toude bò.
    final fg = dark ? Colors.white : const Color(0xFF052E16);
    return StreamBuilder<List<SafeCheckin>>(
      stream: _stream,
      builder: (context, snap) {
        final list = snap.data ?? const <SafeCheckin>[];
        if (list.isEmpty) return const SizedBox.shrink();
        final c = list.first;
        final mine = c.senderId == SafeCheckinService.instance.myId;
        return Container(
          margin: const EdgeInsets.fromLTRB(14, 6, 14, 2),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: dark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                Icons.shield_rounded,
                color: dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D),
                size: 22,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 260),
                child: Text(
                  '${_t('safeInProgress')} · ${_fmtLeft(c.remaining())}'
                  '${c.label.isEmpty ? '' : ' · ${c.label}'}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              if (mine) ...[
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: fg,
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onPressed: () => SafeCheckinService.instance.cancel(c.id),
                  child: Text(_t('cancel')),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  onPressed: () => SafeCheckinService.instance.arrived(c.id),
                  child: Text(_t('safeArrived')),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Kat mesaj safe_checkin / safe_alert nan chat la.
/// Alèt la se yon kat swen dou (anb klè, kè, Appeler + Localiser),
/// pa yon gwo kat wouj ki fè moun pè: kontak la dwe pran nouvèl
/// moun lan, pa panike.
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = _safeFg(dark);
    final bg = isAlert
        ? (dark ? const Color(0xFF3A2A10) : const Color(0xFFFFF7E0))
        : (dark ? const Color(0xFF14532D) : const Color(0xFFDCFCE7));
    final accent = isAlert
        ? (dark ? const Color(0xFFFBBF24) : const Color(0xFFB45309))
        : (dark ? const Color(0xFF86EFAC) : const Color(0xFF15803D));
    final hasPosition = lat != null && lng != null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(
              isAlert ? Icons.favorite_rounded : Icons.shield_rounded,
              color: accent,
              size: 22,
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                isAlert ? _t('safeAlertTitle') : _t('safeInProgress'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: fg,
                  fontSize: 15,
                ),
              ),
            ),
          ]),
          if (isAlert) ...[
            const SizedBox(height: 4),
            Text(
              'Votre contact n’a pas confirmé son arrivée. '
              'Prenez de ses nouvelles.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: _safeSub(dark),
              ),
            ),
          ],
          if (label.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _safeSub(dark),
              ),
            ),
          ],
          if (isAlert || hasPosition) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (isAlert && otherPhone.isNotEmpty)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF16A34A),
                    foregroundColor: Colors.white,
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.call_rounded, size: 18),
                  label: const Text('Appeler'),
                  onPressed: () => launchUrl(Uri.parse('tel:$otherPhone')),
                ),
              if (hasPosition)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: fg,
                    side: BorderSide(color: accent, width: 1.4),
                    textStyle: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.location_on_rounded, size: 18),
                  label: const Text('Localiser'),
                  onPressed: () => launchUrl(
                    Uri.parse('geo:$lat,$lng?q=$lat,$lng'),
                    mode: LaunchMode.externalApplication,
                  ),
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
/// Pa janm an klè, pa sou sèvè. Pwen 3: biyometrik la (toggle
/// OFF pa defò, biometric_service.dart) debloke kòf la tou,
/// PIN lan rete fallback la tout tan.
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

/// #5: preferans notifikasyon kof la, estoke LOKAL sou telefòn
/// lan sèlman (menm dosye prive ak PIN la). Defò: mesaj + apèl
/// sonnen, aperçu a kache (diskisyon kache a pa dwe parèt sou
/// ekran blokaj la).
class VaultNotifPrefs {
  const VaultNotifPrefs({
    this.messages = true,
    this.calls = true,
    this.preview = false,
  });
  final bool messages;
  final bool calls;
  final bool preview;

  VaultNotifPrefs copyWith({bool? messages, bool? calls, bool? preview}) =>
      VaultNotifPrefs(
        messages: messages ?? this.messages,
        calls: calls ?? this.calls,
        preview: preview ?? this.preview,
      );

  Map<String, dynamic> toJson() => {
        'messages': messages,
        'calls': calls,
        'preview': preview,
      };

  static VaultNotifPrefs fromJson(Object? raw) {
    if (raw is! Map) return const VaultNotifPrefs();
    return VaultNotifPrefs(
      messages: raw['messages'] != false,
      calls: raw['calls'] != false,
      preview: raw['preview'] == true,
    );
  }
}

class VaultNotifStore {
  static final ValueNotifier<VaultNotifPrefs> prefs =
      ValueNotifier<VaultNotifPrefs>(const VaultNotifPrefs());
  static bool _loaded = false;

  static Future<File> _file() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ken_vault_notif.json');
  }

  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final file = await _file();
      if (await file.exists()) {
        prefs.value = VaultNotifPrefs.fromJson(
          jsonDecode(await file.readAsString()),
        );
      }
    } catch (_) {}
  }

  static Future<void> save(VaultNotifPrefs next) async {
    prefs.value = next;
    try {
      await (await _file()).writeAsString(jsonEncode(next.toJson()));
    } catch (_) {}
  }
}

/// #5: kreye PIN kof la touswit apre yon hide san PIN — sinon
/// chat la kache san okenn kadna. Retounen true si PIN la kreye
/// (oswa te deja la), false si moun lan anile (li ka kreye l
/// pita nan paj kof la menm).
Future<bool> showVaultCreatePinDialog(
  BuildContext context, {
  required bool dark,
}) async {
  if (await VaultPin.isSet()) return true;
  if (!context.mounted) return false;
  final pinCtrl = TextEditingController();
  final confirmCtrl = TextEditingController();
  String? error;
  final fg = _safeFg(dark);
  final result = await safeShowDialog<bool>(
    context: context,
    guardKey: 'vault-create-pin',
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        Widget pinField(TextEditingController ctrl, String hint) => TextField(
              controller: ctrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 8,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                letterSpacing: 6,
              ),
              cursorColor: fg,
              decoration: InputDecoration(
                counterText: '',
                hintText: hint,
                hintStyle: TextStyle(
                  color: _safeSub(dark),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
                filled: true,
                fillColor:
                    dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
            );
        return AlertDialog(
          backgroundColor: dark ? const Color(0xFF17171B) : Colors.white,
          title: Text(
            _t('vaultCreatePin'),
            style: TextStyle(color: fg, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'La discussion est masquée. Créez le PIN du coffre '
                'pour la protéger.',
                style: TextStyle(
                  color: _safeSub(dark),
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              pinField(pinCtrl, 'PIN'),
              const SizedBox(height: 10),
              pinField(confirmCtrl, 'PIN'),
              if (error != null) ...[
                const SizedBox(height: 10),
                Text(
                  error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => safePop(dialogContext, false),
              child: Text(_t('cancel')),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: dark ? Colors.white : Colors.black,
                foregroundColor: dark ? Colors.black : Colors.white,
                textStyle: const TextStyle(fontWeight: FontWeight.w800),
              ),
              onPressed: () async {
                final pin = pinCtrl.text.trim();
                if (pin.length < 4) {
                  setState(() => error = _t('vaultPinShort'));
                  return;
                }
                if (pin != confirmCtrl.text.trim()) {
                  setState(
                    () => error = 'Les deux PIN ne correspondent pas.',
                  );
                  return;
                }
                await VaultPin.setPin(pin);
                if (dialogContext.mounted) safePop(dialogContext, true);
              },
              child: Text(_t('save')),
            ),
          ],
        );
      },
    ),
  );
  pinCtrl.dispose();
  confirmCtrl.dispose();
  return result == true;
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

  // Pwen 3: biyometrik kòf la (OFF pa defò, PIN fallback toujou).
  bool _biometricEnabled = false;
  BiometricAvailability _biometricAvailability =
      BiometricAvailability.unavailable;
  bool _biometricBusy = false;
  bool _biometricAutoTried = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_secure(true));
    VaultPin.isSet().then((v) {
      if (mounted) setState(() => _pinSet = v);
    });
    unawaited(VaultService.instance.load());
    unawaited(VaultNotifStore.load());
    unawaited(_loadBiometric());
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

  Future<void> _loadBiometric() async {
    final enabled = await VaultBiometricStore.load();
    final availability = await BiometricService.instance.availability();
    if (!mounted) return;
    setState(() {
      _biometricEnabled = enabled;
      _biometricAvailability = availability;
    });
    // Toggle ON + PIN deja kreye: pwopoze biyometrik la touswit,
    // PIN lan rete vizib anba a kòm fallback.
    if (enabled &&
        availability == BiometricAvailability.available &&
        !_biometricAutoTried) {
      _biometricAutoTried = true;
      final pinSet = await VaultPin.isSet();
      if (pinSet && mounted && !_unlocked) {
        await _unlockWithBiometric();
      }
    }
  }

  Future<bool> _authenticateBiometric() async {
    if (_biometricBusy) return false;
    setState(() => _biometricBusy = true);
    try {
      final result = await BiometricService.instance.authenticate(
        title: _t('vaultBiometricPromptTitle'),
        subtitle: _t('vaultBiometricPromptSub'),
        negativeButton: _t('vaultUsePin'),
      );
      if (!mounted) return false;
      if (!result.success && !result.cancelled) {
        setState(() => _error = _t('vaultBiometricFailed'));
      }
      return result.success;
    } finally {
      if (mounted) setState(() => _biometricBusy = false);
    }
  }

  Future<void> _unlockWithBiometric() async {
    if (await _authenticateBiometric() && mounted) {
      setState(() {
        _unlocked = true;
        _error = null;
      });
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    if (!value) {
      await VaultBiometricStore.save(false);
      if (mounted) setState(() => _biometricEnabled = false);
      return;
    }
    final availability = await BiometricService.instance.availability();
    if (!mounted) return;
    setState(() => _biometricAvailability = availability);
    if (availability != BiometricAvailability.available) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _t(
              availability == BiometricAvailability.noneEnrolled
                  ? 'vaultBiometricNoneEnrolled'
                  : 'vaultBiometricUnavailable',
            ),
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    // Aktive sèlman apre yon otantifikasyon ki reyisi: toggle la
    // pa janm ON san prèv biyometrik la mache sou telefòn sa a.
    if (await _authenticateBiometric()) {
      await VaultBiometricStore.save(true);
      if (mounted) {
        setState(() {
          _biometricEnabled = true;
          _error = null;
        });
      }
    }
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
            Icon(Icons.lock_rounded, size: 54, color: fg),
            const SizedBox(height: 14),
            Text(
              _pinSet == false ? _t('vaultCreatePin') : _t('vaultEnterPin'),
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: fg),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            // Chif PIN yo: nwa gra sou fond klè, blan gra sou
            // fond fonse — kontras klè toude tèm.
            TextField(
              controller: _pinCtrl,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              maxLength: 8,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: 8,
              ),
              cursorColor: fg,
              decoration: InputDecoration(
                counterText: '',
                hintText: 'PIN',
                hintStyle: TextStyle(
                  color: _safeSub(dark),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                ),
                errorText: _error,
                filled: true,
                fillColor:
                    dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide.none,
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: dark ? Colors.white : Colors.black,
                  foregroundColor: dark ? Colors.black : Colors.white,
                  textStyle: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                onPressed: _submit,
                child: Text(_t('vaultOpen')),
              ),
            ),
            if (_biometricEnabled &&
                _pinSet == true &&
                _biometricAvailability == BiometricAvailability.available) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: _biometricBusy ? null : _unlockWithBiometric,
                  icon: const Icon(Icons.fingerprint_rounded, size: 24),
                  label: Text(_t('vaultBiometric')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: fg,
                    side: BorderSide(color: fg.withValues(alpha: 0.35)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    } else {
      body = Column(
        children: [
          // #5: switch notifikasyon kof la (mesaj / apèl /
          // aperçu), estoke lokal sou telefòn lan.
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 4),
            child: Container(
              decoration: BoxDecoration(
                color: dark ? const Color(0xFF17171B) : const Color(0xFFF6F6F8),
                borderRadius: BorderRadius.circular(22),
              ),
              child: ValueListenableBuilder<VaultNotifPrefs>(
                valueListenable: VaultNotifStore.prefs,
                builder: (context, prefs, _) {
                  Widget tile({
                    required IconData icon,
                    required String title,
                    required String subtitle,
                    required bool value,
                    required ValueChanged<bool> onChanged,
                  }) =>
                      SwitchListTile(
                        secondary: Icon(icon, color: fg),
                        title: Text(
                          title,
                          style: TextStyle(
                            color: fg,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(
                          subtitle,
                          style: TextStyle(
                            color: _safeSub(dark),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        value: value,
                        activeThumbColor: dark ? Colors.black : Colors.white,
                        activeTrackColor: dark ? Colors.white : Colors.black,
                        onChanged: onChanged,
                      );
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      tile(
                        icon: Icons.fingerprint_rounded,
                        title: _t('vaultBiometric'),
                        subtitle: _biometricAvailability ==
                                BiometricAvailability.noneEnrolled
                            ? _t('vaultBiometricNoneEnrolled')
                            : _biometricAvailability ==
                                    BiometricAvailability.available
                                ? _t('vaultBiometricSub')
                                : _t('vaultBiometricUnavailable'),
                        value: _biometricEnabled,
                        onChanged: (v) => unawaited(_toggleBiometric(v)),
                      ),
                      tile(
                        icon: Icons.chat_bubble_rounded,
                        title: _t('vaultNotifMessages'),
                        subtitle: _t('vaultNotifMessagesSub'),
                        value: prefs.messages,
                        onChanged: (v) => VaultNotifStore.save(
                          prefs.copyWith(messages: v),
                        ),
                      ),
                      tile(
                        icon: Icons.call_rounded,
                        title: _t('vaultNotifCalls'),
                        subtitle: _t('vaultNotifCallsSub'),
                        value: prefs.calls,
                        onChanged: (v) => VaultNotifStore.save(
                          prefs.copyWith(calls: v),
                        ),
                      ),
                      tile(
                        icon: Icons.visibility_rounded,
                        title: _t('vaultNotifPreview'),
                        subtitle: _t('vaultNotifPreviewSub'),
                        value: prefs.preview,
                        onChanged: (v) => VaultNotifStore.save(
                          prefs.copyWith(preview: v),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<ConversationSummary>>(
              stream: ChatService.instance.summariesStream(),
              builder: (context, snap) {
                return ValueListenableBuilder<Set<String>>(
                  valueListenable: VaultService.instance.hiddenIds,
                  builder: (context, hidden, _) {
                    final list = (snap.data ?? const <ConversationSummary>[])
                        .where(
                          (s) =>
                              hidden.contains(s.conversationId) && !s.deleted,
                        )
                        .toList();
                    if (list.isEmpty) {
                      return Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _t('vaultEmpty'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      );
                    }
                    return ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final s = list[i];
                        return ListTile(
                          leading: CircleAvatar(
                            backgroundColor: dark
                                ? const Color(0xFF232329)
                                : const Color(0xFFF1F1F4),
                            child: Icon(
                              Icons.lock_rounded,
                              size: 20,
                              color: fg,
                            ),
                          ),
                          title: Text(
                            s.otherName,
                            style: TextStyle(
                              color: fg,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          subtitle: Text(
                            s.otherPhone,
                            style: TextStyle(
                              color: _safeSub(dark),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          trailing: IconButton(
                            icon: Icon(Icons.lock_open_rounded, color: fg),
                            tooltip: _t('vaultRemove'),
                            onPressed: () => VaultService.instance.unhide(
                              s.conversationId,
                              otherId: s.otherId,
                            ),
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
            ),
          ),
        ],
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
    // Tèm reyèl app la (Clair/Sombre), pa ThemeData global la
    // ki toujou dark: sheet la pa nwa lè tèm lan Clair ankò.
    final dark = AppSettings.instance.dark.value;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF72727D);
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
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800, color: fg)),
            const SizedBox(height: 6),
            Text(_t('introSub'),
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13.5, color: sub)),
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
                  color: fg,
                  icon:
                      Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded),
                  onPressed: _busy ? null : _toggleRecord,
                ),
              ]),
            ),
            const SizedBox(height: 8),
            Text('0:0${(_durationMs / 1000).floor()} / 0:05',
                style: TextStyle(color: fg)),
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
                child: KenPressScale(
                  scale: 0.96,
                  durationMs: 120,
                  haptic: !(_path == null || _recording || _busy),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: KenDesign.accent,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: dark
                          ? const Color(0xFF23232A)
                          : const Color(0xFFE2E8F0),
                      disabledForegroundColor: dark
                          ? const Color(0xFF8A8A93)
                          : const Color(0xFF94A3B8),
                    ),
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
          child: Material(
            // Fon vyolèt fonse eksplisit + tèks/ikon BLAN:
            // lizib 100% Clair, Sombre, OLED (pa nwa sou nwa).
            color: const Color(0xFF2E1065),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
              side: const BorderSide(color: Color(0xFF7C3AED)),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: () async {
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
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                      color: Colors.white),
                  const SizedBox(width: 6),
                  Text('0:0$secs · ${_t('introShort')}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: Colors.white)),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
