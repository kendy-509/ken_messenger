import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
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

  String get _label =>
      Platform.isAndroid ? 'Android' : Platform.operatingSystem;
  String get _platform => Platform.operatingSystem;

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
            'p_label': _label,
            'p_platform': _platform,
          },
        )
        .timeout(_timeout);
    final map = _asMap(result);
    deviceId = map['device_id']?.toString() ?? deviceId;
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
            'p_label': _label,
            'p_platform': _platform,
          },
        )
        .timeout(_timeout);
    final map = _asMap(result);
    deviceId = map['device_id']?.toString() ?? deviceId;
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
    }
    return status;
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
