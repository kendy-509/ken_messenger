import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Navigasyon pwoteje kont doub peze (VAG A).
///
/// Kòz ekran nwa a: yon bouton fè pop() pandan animasyon fèmti a
/// (~320 ms), dezyèm peze a fèmen paj anba a tou; si paj anba a se
/// rasin lan, Navigator a rete vid. [safePop] verifye route la
/// toujou aktyèl anvan l fèmen l: apre premye peze a, route la pa
/// aktyèl ankò, dezyèm peze a inyore. [safePush] ak vèsyon
/// showDialog/sheet yo anpeche menm paj/dialog la louvri 2 fwa
/// depi menm paj la pandan premye a toujou louvri.
///
/// Tout pop/push/dialog/sheet nan app la pase isit la. Sèl
/// eksepsyon yo: paj apèl la (gad _callPageOpen pa l, pa touche)
/// ak pushAndRemoveUntil login/enskripsyon/dekoneksyon yo.

/// Kle navigasyon an kou yo: (Navigator, route sous la, etikèt).
final Set<Object> _openNavigations = <Object>{};

/// Fèmen route aktyèl la yon sèl fwa. Retounen true si pop la fèt,
/// false si l inyore (route la deja ap fèmen, oswa se rasin lan).
/// Bouton ki fè "pop epi aksyon" dwe fè aksyon an sèlman si true.
bool safePop<T>(BuildContext context, [T? result]) {
  if (!context.mounted) return false;
  final route = ModalRoute.of(context);
  if (route == null || !route.isCurrent) return false;
  final navigator = Navigator.of(context);
  if (!navigator.canPop()) return false;
  navigator.pop(result);
  return true;
}

/// Louvri yon paj, men pa 2 fwa depi menm paj la ak menm
/// [guardKey] a pandan premye a toujou louvri. San [guardKey],
/// yon sèl push alafwa depi yon paj (dezyèm lan inyore jous
/// premye paj la fèmen). Retounen rezilta paj la, oswa null si
/// push la inyore.
Future<T?> safePush<T>(
  BuildContext context,
  Route<T> route, {
  Object? guardKey,
}) {
  if (!context.mounted) return Future<T?>.value(null);
  return safePushNavigator<T>(
    Navigator.of(context),
    route,
    guardKey: guardKey,
    sourceRoute: ModalRoute.of(context),
  );
}

/// Menm jan ak [safePush], men ak Navigator a dirèkteman (lè
/// context la se dialog k ap fèmen an epi nou kenbe Navigator a).
Future<T?> safePushNavigator<T>(
  NavigatorState navigator,
  Route<T> route, {
  Object? guardKey,
  Route<dynamic>? sourceRoute,
}) {
  final key = (navigator, sourceRoute, guardKey ?? 'push');
  if (!_openNavigations.add(key)) return Future<T?>.value(null);
  return navigator.push<T>(route).whenComplete(() {
    _openNavigations.remove(key);
  });
}

Future<T?> _guarded<T>(
  BuildContext context,
  Object label,
  Future<T?> Function() open, {
  bool isRetry = false,
}) async {
  if (!context.mounted) return null;
  final key = (Navigator.of(context), ModalRoute.of(context), label);
  if (!_openNavigations.add(key)) {
    // Bouton mò: yon aksyon ki fèmen yon fèy/dialog epi louvri
    // yon lòt menm etikèt la touswit (Transférer, Supprimer...)
    // te vale an silans, paske gad la rete kenbe jous animasyon
    // fèmti a fini. Nou re-eseye yon sèl fwa apre animasyon an:
    // si premye a toujou louvri (doub peze), dezyèm lan rete
    // inyore; si l te ap fèmen, nouvo a louvri nòmalman.
    if (isRetry) return null;
    await Future<void>.delayed(const Duration(milliseconds: 450));
    if (!context.mounted) return null;
    return _guarded<T>(context, label, open, isRetry: true);
  }
  try {
    return await open();
  } finally {
    _openNavigations.remove(key);
  }
}

/// showDialog pwoteje: doub peze pa anpile 2 dialog menm jan an.
Future<T?> safeShowDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool barrierDismissible = true,
  Object? guardKey,
}) {
  return _guarded<T>(
    context,
    guardKey ?? 'dialog',
    () => showDialog<T>(
      context: context,
      builder: builder,
      barrierDismissible: barrierDismissible,
    ),
  );
}

/// showModalBottomSheet pwoteje kont doub ouvèti.
Future<T?> safeShowModalBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  Color? backgroundColor,
  bool isScrollControlled = false,
  ShapeBorder? shape,
  Object? guardKey,
  BoxConstraints? constraints,
}) {
  return _guarded<T>(
    context,
    guardKey ?? 'sheet',
    () => showModalBottomSheet<T>(
      context: context,
      builder: builder,
      backgroundColor: backgroundColor,
      isScrollControlled: isScrollControlled,
      shape: shape,
      // Fèy la toujou anndan ekran an, anlè ba navigasyon
      // sistèm lan / tab bar la, janm deyò.
      useSafeArea: true,
      constraints: constraints,
    ),
  );
}

/// showGeneralDialog pwoteje kont doub ouvèti (fèy New Chat,
/// opsyon diskisyon, kreye statut).
Future<T?> safeShowGeneralDialog<T>({
  required BuildContext context,
  required RoutePageBuilder pageBuilder,
  RouteTransitionsBuilder? transitionBuilder,
  bool barrierDismissible = false,
  String? barrierLabel,
  Color barrierColor = const Color(0x80000000),
  Duration transitionDuration = const Duration(milliseconds: 200),
  Object? guardKey,
}) {
  return _guarded<T>(
    context,
    guardKey ?? 'general-dialog',
    () => showGeneralDialog<T>(
      context: context,
      pageBuilder: pageBuilder,
      transitionBuilder: transitionBuilder,
      barrierDismissible: barrierDismissible,
      barrierLabel: barrierLabel,
      barrierColor: barrierColor,
      transitionDuration: transitionDuration,
    ),
  );
}

/// Pwoteksyon paj rasin lan (ShellPage, WelcomePage): yon pop
/// aksidantèl pa janm vide Navigator a (ekran nwa). Retou Android
/// sou rasin lan fèmen app la nòmalman, jan sistèm lan fè l.
class RootPopScope extends StatelessWidget {
  const RootPopScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) SystemNavigator.pop();
      },
      child: child,
    );
  }
}
