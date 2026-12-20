import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sekirite kont lan: PIN 6 chif (vérification deux étapes),
/// aparèy konfyans, yon sèl sesyon alafwa. Tout verite sou
/// sèvè a (RPC security definer, PIN hache bcrypt, janm an klè).
/// Sèl bagay lokal la se kle aparèy la (sekrè o aza, menm
/// kategori ak token sesyon Supabase la) — sèvè a kenbe hash li.
class SecurityService {
  SecurityService._();
  static final SecurityService instance = SecurityService._();

  SupabaseClient get _client => Supabase.instance.client;

  static const Duration _timeout = Duration(seconds: 15);

  String? _deviceKey;
  String? deviceId;
  bool pinEnabled = false;
  final ValueNotifier<bool> pinEnabledNotifier = ValueNotifier<bool>(false);


  // Eta gate la an kach (uid + konfyans + PIN): demaraj la antre
  // enstantane san tann RPC a, verifikasyon sèvè a fèt an
  // background epi li revoke touswit si aparèy la pa konfyans ankò.
  String? gateUid;
  bool gateTrusted = false;
  bool gatePinEnabled = false;

  Future<File> _gateFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/ken_gate_state.json');
  }

  Future<void> loadGateCache() async {
    try {
      final file = await _gateFile();
      if (!await file.exists()) return;
      final data = jsonDecode(await file.readAsString());
      if (data is Map) {
        gateUid = data['uid']?.toString();
        gateTrusted = data['trusted'] == true;
        gatePinEnabled = data['pin_enabled'] == true;
        deviceId = data['device_id']?.toString() ?? deviceId;
        pinEnabled = gatePinEnabled;
        pinEnabledNotifier.value = pinEnabled;
      }
    } catch (_) {}
  }

  Future<void> _saveGateCache({required bool trusted}) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    gateUid = uid;
    gateTrusted = trusted;
    gatePinEnabled = pinEnabled;
    try {
      final file = await _gateFile();
      await file.writeAsString(
        jsonEncode({
          'uid': uid,
          'trusted': trusted,
          'pin_enabled': pinEnabled,
          'device_id': deviceId,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> clearGateCache() async {
    gateUid = null;
    gateTrusted = false;
    gatePinEnabled = false;
    try {
      final file = await _gateFile();
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  RealtimeChannel? _deviceChannel;
  void Function()? onSessionRevoked;

  Future<String> deviceKey() async {
    final cached = _deviceKey;
    if (cached != null) return cached;
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/ken_device_key.txt');
    try {
      final existing = (await file.readAsString()).trim();
      if (existing.length >= 32) return _deviceKey = existing;
    } catch (_) {}
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final key = base64UrlEncode(bytes);
    await file.writeAsString(key, flush: true);
    return _deviceKey = key;
  }

  String get _platform => Platform.operatingSystem;

  String? _deviceLabel;

  /// Vrè non/modèl telefòn lan (pa « Android » jenerik):
  /// non aparèy la si li la, sinon mak + modèl. Sèvè a sove l
  /// nan label aparèy la, mèt kont lan wè l nan lis sesyon yo.
  Future<String> deviceLabel() async {
    final cached = _deviceLabel;
    if (cached != null) return cached;
    var label = Platform.isAndroid ? 'Android' : Platform.operatingSystem;
    if (Platform.isAndroid) {
      try {
        const channel = MethodChannel('ken_messenger/device');
        final info = await channel.invokeMapMethod<String, String>(
          'deviceInfo',
        );
        if (info != null) {
          label = composeDeviceLabel(
            deviceName: info['deviceName'],
            manufacturer: info['manufacturer'],
            model: info['model'],
          );
        }
      } catch (_) {}
    }
    return _deviceLabel = label;
  }

  Map<String, dynamic> _asMap(dynamic result) =>
      result is Map ? Map<String, dynamic>.from(result) : <String, dynamic>{};

  /// Eta sekirite kont lan pou aparèy sa a.
  Future<Map<String, dynamic>> status() async {
    final result = await _client
        .rpc('security_status', params: {'p_device_key': await deviceKey()})
        .timeout(_timeout);
    final map = _asMap(result);
    pinEnabled = map['pin_enabled'] == true;
    pinEnabledNotifier.value = pinEnabled;
    deviceId = map['device_id']?.toString();
    unawaited(_saveGateCache(trusted: map['device_trusted'] == true));
    return map;
  }

  /// Anrejistre aparèy sa a kòm sèl sesyon aktif la (revoke lòt yo).
  /// Retounen 'ok' oswa 'needs_pin'.
  Future<String> registerDevice() async {
    final result = await _client
        .rpc(
          'register_trusted_device',
          params: {
            'p_device_key': await deviceKey(),
            'p_label': await deviceLabel(),
            'p_platform': _platform,
          },
        )
        .timeout(_timeout);
    final map = _asMap(result);
    deviceId = map['device_id']?.toString() ?? deviceId;
    if (map['status'] == 'ok') unawaited(_saveGateCache(trusted: true));
    return map['status']?.toString() ?? 'ok';
  }

  /// Verifye PIN la; sou siksè aparèy la vin konfyans epi lòt
  /// sesyon yo revoke atomikman sou sèvè a.
  Future<Map<String, dynamic>> verifyPin(String pin) async {
    final result = await _client
        .rpc(
          'verify_two_step_pin',
          params: {
            'p_pin': pin,
            'p_device_key': await deviceKey(),
            'p_label': await deviceLabel(),
            'p_platform': _platform,
          },
        )
        .timeout(_timeout);
    final map = _asMap(result);
    deviceId = map['device_id']?.toString() ?? deviceId;
    if (map['status'] == 'ok') unawaited(_saveGateCache(trusted: true));
    return map;
  }

  Future<String> setPin(String pin, String password) async {
    final result = await _client
        .rpc(
          'set_two_step_pin',
          params: {
            'p_pin': pin,
            'p_password': password,
            'p_device_key': await deviceKey(),
          },
        )
        .timeout(_timeout);
    final status = _asMap(result)['status']?.toString() ?? 'error';
    if (status == 'ok') {
      pinEnabled = true;
      pinEnabledNotifier.value = true;
      // Vag 2: gate cache la rete senkronize ak sèvè a.
      unawaited(_saveGateCache(trusted: gateTrusted));
    }
    return status;
  }

  Future<String> disablePin(String password) async {
    final result = await _client
        .rpc('disable_two_step_pin', params: {'p_password': password})
        .timeout(_timeout);
    final status = _asMap(result)['status']?.toString() ?? 'error';
    if (status == 'ok') {
      pinEnabled = false;
      pinEnabledNotifier.value = false;
      unawaited(_saveGateCache(trusted: gateTrusted));
    }
    return status;
  }


  /// Kesyon sekirite kont mwen an (null si m pa t mete youn).
  Future<String?> myRecoveryQuestion() async {
    final result = await _client
        .rpc('get_my_recovery_question')
        .timeout(_timeout);
    final q = result?.toString().trim() ?? '';
    return q.isEmpty ? null : q;
  }

  /// PIN bliye: repons kesyon sekirite + modpas kont lan =>
  /// nouvo PIN, aparèy sa a vin konfyans, lòt sesyon yo revoke.
  Future<Map<String, dynamic>> resetPin({
    required String answer,
    required String password,
    required String newPin,
  }) async {
    final result = await _client
        .rpc(
          'reset_two_step_pin',
          params: {
            'p_answer': answer,
            'p_password': password,
            'p_new_pin': newPin,
            'p_device_key': await deviceKey(),
            'p_label': await deviceLabel(),
            'p_platform': _platform,
          },
        )
        .timeout(_timeout);
    final map = _asMap(result);
    if (map['status'] == 'ok') {
      pinEnabled = true;
      pinEnabledNotifier.value = true;
      deviceId = map['device_id']?.toString() ?? deviceId;
      unawaited(_saveGateCache(trusted: true));
    }
    return map;
  }

  /// Verifye modpas (+ PIN si aktive) ANVAN dialog final
  /// sipresyon an. Retounen map la: status ok / wrong_password /
  /// wrong_pin / needs_pin / locked (+ remaining/minutes).
  /// Limit sèvè: 5 move esè = blokaj 15 minit.
  Future<Map<String, dynamic>> verifyDeleteCredentials(
    String password, {
    String? pin,
  }) async {
    final result = await _client
        .rpc(
          'verify_delete_password',
          params: {'p_password': password, 'p_pin': pin},
        )
        .timeout(_timeout);
    return _asMap(result);
  }

  /// Efase kont lan definitivman sou sèvè a (modpas obligatwa,
  /// PIN obligatwa si vérification deux étapes aktive).
  /// Retounen map la: status ok / wrong_password / wrong_pin /
  /// needs_pin / locked.
  Future<Map<String, dynamic>> deleteAccount(
    String password, {
    String? pin,
  }) async {
    final result = await _client
        .rpc(
          'delete_my_account',
          params: {'p_password': password, 'p_pin': pin},
        )
        .timeout(_timeout);
    return _asMap(result);
  }

  /// Istorik sesyon pwòp kont mwen an: modèl telefòn, lè
  /// koneksyon, lè dekoneksyon. Sèl mèt kont lan wè l (sèvè a
  /// filtre sou auth.uid()).
  Future<List<Map<String, dynamic>>> listSessionHistory() async {
    final rows = await _client
        .rpc('list_my_session_history', params: {'p_limit': 30})
        .timeout(_timeout) as List<dynamic>;
    return rows
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList(growable: false);
  }

  Future<List<Map<String, dynamic>>> listDevices() async {
    final rows = await _client
        .rpc('list_my_devices')
        .timeout(_timeout) as List<dynamic>;
    return rows
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList(growable: false);
  }

  Future<void> revokeDevice(String id) async {
    await _client
        .rpc('revoke_device', params: {'p_device_id': id})
        .timeout(_timeout);
  }

  Future<void> revokeOtherDevices() async {
    await _client
        .rpc(
          'revoke_other_devices',
          params: {'p_device_key': await deviceKey()},
        )
        .timeout(_timeout);
  }

  Future<void> touch() async {
    try {
      await _client
          .rpc('touch_device', params: {'p_device_key': await deviceKey()})
          .timeout(_timeout);
      // Ansyen aparèy ki te anrejistre kòm « Android » jenerik:
      // mete vrè modèl la ajou sou sèvè a.
      await _client
          .rpc(
            'update_device_label',
            params: {
              'p_device_key': await deviceKey(),
              'p_label': await deviceLabel(),
            },
          )
          .timeout(_timeout);
    } catch (_) {}
  }

  /// Koute pwòp liy aparèy mwen an: si yon lòt telefòn konekte
  /// sou kont lan (oswa revoke manyèl), sesyon sa a fèmen touswit.
  void watchRevocation() {
    final uid = _client.auth.currentUser?.id;
    final myDevice = deviceId;
    if (uid == null || myDevice == null) return;
    _deviceChannel?.unsubscribe();
    _deviceChannel = _client
        .channel('my-device-$myDevice')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'user_devices',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'id',
            value: myDevice,
          ),
          callback: (payload) {
            if (payload.newRecord['revoked_at'] != null) {
              onSessionRevoked?.call();
            }
          },
        )
        .subscribe();
  }

  void stopWatching() {
    _deviceChannel?.unsubscribe();
    _deviceChannel = null;
  }
}

/// Konpoze non aparèy la: non telefòn lan an premye (egzanp
/// « Redmi Note 14 »), sinon mak + modèl (egzanp « Xiaomi
/// 24117RN76G »), sinon « Android ».
String composeDeviceLabel({
  String? deviceName,
  String? manufacturer,
  String? model,
}) {
  final name = deviceName?.trim() ?? '';
  if (name.length >= 2 && name.toLowerCase() != 'android') return name;
  var maker = manufacturer?.trim() ?? '';
  final mod = model?.trim() ?? '';
  if (maker.isNotEmpty && maker != maker.toUpperCase()) {
    maker = maker[0].toUpperCase() + maker.substring(1);
  }
  if (maker.isNotEmpty && mod.isNotEmpty) {
    return mod.toLowerCase().startsWith(maker.toLowerCase())
        ? mod
        : '$maker $mod';
  }
  if (mod.isNotEmpty) return mod;
  if (maker.isNotEmpty) return maker;
  return 'Android';
}
