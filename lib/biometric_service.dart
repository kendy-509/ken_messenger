import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Pwen 3 — biyometrik pou kòf sekrè a, PIN toujou kòm fallback.
///
/// Toggle la OFF pa defò: se moun lan ki aktive l nan kòf la
/// (apre PIN lan + yon otantifikasyon biyometrik ki reyisi).
/// Preferans lan rete lokal sou telefòn lan sèlman, menm dosye
/// prive ak hash PIN kòf la. Biyometrik la pa janm ranplase PIN
/// verifikasyon de etap sèvè a: li debloke kòf lokal la sèlman,
/// epi PIN kòf la rete disponib tout tan (anprent pa rekonèt,
/// nouvo anprent, telefòn san biyometrik...).
enum BiometricAvailability {
  available,
  noneEnrolled,
  noHardware,
  unavailable,
}

BiometricAvailability biometricAvailabilityFromNative(Object? raw) {
  return switch (raw?.toString()) {
    'available' => BiometricAvailability.available,
    'none_enrolled' => BiometricAvailability.noneEnrolled,
    'no_hardware' => BiometricAvailability.noHardware,
    _ => BiometricAvailability.unavailable,
  };
}

class BiometricResult {
  const BiometricResult({
    required this.success,
    this.cancelled = false,
    this.code,
  });

  final bool success;

  /// Moun lan anile oswa chwazi PIN lan: pa yon erè, pa gen
  /// mesaj wouj, PIN lan pran relè a an silans.
  final bool cancelled;
  final int? code;
}

/// Kòd erè BiometricPrompt Android yo ki vle di « anile / PIN ».
/// 10 = USER_CANCELED, 13 = NEGATIVE_BUTTON, 5 = CANCELED.
bool biometricErrorIsCancel(int? code) => code == 5 || code == 10 || code == 13;

class BiometricService {
  BiometricService._();
  static final BiometricService instance = BiometricService._();

  static const MethodChannel _channel =
      MethodChannel('ken_messenger/biometric');

  Future<BiometricAvailability> availability() async {
    try {
      final raw = await _channel.invokeMethod<String>('availability');
      return biometricAvailabilityFromNative(raw);
    } catch (_) {
      return BiometricAvailability.unavailable;
    }
  }

  Future<BiometricResult> authenticate({
    required String title,
    required String subtitle,
    required String negativeButton,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'authenticate',
        {
          'title': title,
          'subtitle': subtitle,
          'negativeButton': negativeButton,
        },
      );
      final status = raw?['status']?.toString();
      final code = (raw?['code'] as num?)?.toInt();
      return BiometricResult(
        success: status == 'success',
        cancelled: status == 'cancelled' || biometricErrorIsCancel(code),
        code: code,
      );
    } catch (_) {
      return const BiometricResult(success: false);
    }
  }
}

/// Preferans toggle biyometrik kòf la: OFF pa defò, lokal sèlman.
class VaultBiometricStore {
  VaultBiometricStore._();

  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  static bool _loaded = false;

  /// Dosye a pou tès yo; null = dosye dokiman app la.
  static Directory? overrideDirectory;

  static Future<File> _file() async {
    final dir = overrideDirectory ?? await getApplicationDocumentsDirectory();
    return File('${dir.path}/ken_vault_biometric.json');
  }

  static Future<bool> load() async {
    if (_loaded) return enabled.value;
    _loaded = true;
    try {
      final file = await _file();
      if (await file.exists()) {
        final data = jsonDecode(await file.readAsString());
        enabled.value = data is Map && data['enabled'] == true;
      }
    } catch (_) {
      enabled.value = false;
    }
    return enabled.value;
  }

  static Future<void> save(bool value) async {
    enabled.value = value;
    _loaded = true;
    try {
      await (await _file()).writeAsString(
        jsonEncode({'enabled': value}),
        flush: true,
      );
    } catch (_) {}
  }

  /// Pou tès yo sèlman: remete eta a jan yon demaraj frèch.
  @visibleForTesting
  static void resetForTest() {
    _loaded = false;
    enabled.value = false;
  }
}
