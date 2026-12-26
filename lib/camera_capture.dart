import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'app_settings.dart';

/// Bouton Kamera (Kendy 2026-12-26): pran foto/videyo dirèk,
/// san pase galeri. Pèmisyon kamera a mande sèlman lè moun lan
/// peze bouton an; refi bay mesaj klè nan lang aktif la epi
/// anyen pa kraze. CAMERA deja nan manifest la.
class CameraCapture {
  CameraCapture._();

  /// Pou tès yo sèlman: ranplase demann pèmisyon an.
  @visibleForTesting
  static Future<bool> Function()? permissionOverride;

  /// True si kamera a ka louvri. Refi = mesaj klè + false.
  static Future<bool> ensurePermission(BuildContext context) async {
    final t = AppSettings.instance.t;
    final messenger = ScaffoldMessenger.of(context);
    bool granted;
    if (permissionOverride != null) {
      granted = await permissionOverride!();
    } else {
      try {
        final status = await Permission.camera.request();
        granted = status.isGranted || status.isLimited;
      } catch (_) {
        // Platfòm san pèmisyon kamera (intent kamera a jere l):
        // kite ImagePicker eseye, refi a ap parèt kòm anilasyon.
        granted = true;
      }
    }
    if (!granted) {
      messenger.showSnackBar(
        SnackBar(content: Text(t('cameraPermissionDenied'))),
      );
    }
    return granted;
  }
}
