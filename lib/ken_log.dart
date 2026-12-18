import 'package:flutter/foundation.dart';

/// Tras erè background yo (push, jwèt, statut): kontèks + tip
/// erè sèlman, janm nimewo/telefòn/token nan log la.
void logError(String context, Object error) {
  if (kDebugMode) {
    debugPrint('[KenMessenger] $context: ${error.runtimeType}');
  }
}
