import 'package:flutter/foundation.dart';

/// Tras erè background yo (push, jwèt, statut): kontèks + tip
/// erè sèlman, janm nimewo/telefòn/token nan log la.
void logError(String context, Object error, {String? detail}) {
  if (kDebugMode) {
    final extra = (detail == null || detail.isEmpty) ? '' : ' [$detail]';
    debugPrint('[KenMessenger] $context: ${error.runtimeType}$extra');
  }
}
