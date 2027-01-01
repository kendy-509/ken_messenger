import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'cached_image.dart';
import 'app_settings.dart';
import 'auth_gate.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'call_page.dart';
import 'call_service.dart';
import 'config.dart';
import 'deep_link_service.dart';
import 'push_service.dart';
import 'security_service.dart';
import 'status_service.dart';
import 'ui_polish.dart';
import 'update_service.dart';
import 'voice_bubble_overlay.dart';
import 'welcome_page.dart';

/// Locale sistèm lan pou MaterialApp la. Flutter pa sipòte kreyòl
/// (ht) nan delegasyon sistèm yo, kidonk ht pase an fransè pou
/// widget sistèm yo sèlman; tèks app la rete kreyòl atravè t().
Locale systemLocaleFor(String language) =>
    Locale(language == 'ht' ? 'fr' : language);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // FCM an paralèl: li pa bloke demaraj la. Si google-services.json
  // poko la, app la demare nòmalman san push.
  final firebaseReady = () async {
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(kenMessengerBackgroundHandler);
    } catch (_) {}
  }();
  await Supabase.initialize(
    url: KmConfig.supabaseUrl,
    publishableKey: KmConfig.supabasePublishableKey,
  );
  // Kach la chaje anvan premye ekran an: diskisyon yo parèt
  // enstantane, san chajman k ap vire. Timeout pou demaraj la
  // pa janm bloke si fichye a ralanti.
  try {
    await Future.wait([
      // Endèks kach foto a an premye: foto pwofil + fond yo
      // jwenn an senkron depi premye frame lan.
      CachedImageCache.preload(),
      ChatService.instance.preloadCache(),
      StatusService.instance.preloadCache(),
      AuthService.instance.preloadProfile(),
      AdminService.instance.preloadBackgrounds(),
      SecurityService.instance.loadGateCache(),
    ]).timeout(const Duration(seconds: 2));
  } catch (_) {}
  // Sesyon ekspire nan demaraj la: eseye rafrechi l; si sèvè a
  // refize l, dekonekte lokalman pou moun lan tonbe sou Welcome
  // olye Akèy ak sesyon mouri. San rezo (timeout), nou kenbe
  // sesyon an: kach la mache, rafrechisman an ap fèt pita.
  // Vag 2: rafrechisman sesyon an an background, li pa bloke
  // premye ekran an ankò (mòd avyon + token ekspire = jous 4s
  // ekran nwa anvan). Kach la parèt touswit; si sèvè a refize
  // sesyon an, dekoneksyon lokal la voye moun lan sou Welcome
  // atravè authChanges. San rezo, sesyon an rete, kach la mache.
  final session = Supabase.instance.client.auth.currentSession;
  if (session != null && session.isExpired) {
    unawaited(() async {
      try {
        await Supabase.instance.client.auth
            .refreshSession()
            .timeout(const Duration(seconds: 4));
      } on TimeoutException {
        // Pa gen rezo: kenbe sesyon an pou kounya a.
      } catch (_) {
        try {
          await Supabase.instance.client.auth
              .signOut(scope: SignOutScope.local);
        } catch (_) {}
      }
    }());
  }
  // Lang kont lan depi demaraj la: app la louvri nan lang moun
  // lan te chwazi a, san flache fransè anvan. San kont = fransè.
  final savedMetadata = Supabase.instance.client.auth.currentUser?.userMetadata;
  final savedLanguage = savedMetadata?['language'];
  if (savedLanguage is String &&
      AppSettings.languageNames.containsKey(savedLanguage)) {
    AppSettings.instance.language.value = savedLanguage;
  }
  // Tèm kont lan depi demaraj la tou (theme_mode/konfo/ore):
  // premye ekran an deja bon koulè a, san flache. San kont =
  // Clair defò a, jan l te ye a.
  if (savedMetadata != null) {
    AppSettings.instance.loadFromSettings(savedMetadata);
  }
  unawaited(firebaseReady);
  runApp(const KenMessengerApp());
}

class KenMessengerApp extends StatefulWidget {
  const KenMessengerApp({super.key});

  @override
  State<KenMessengerApp> createState() => _KenMessengerAppState();
}

class _KenMessengerAppState extends State<KenMessengerApp> {
  StreamSubscription<AuthState>? _authSubscription;
  bool _wasSignedIn = false;

  @override
  void initState() {
    super.initState();
    _wasSignedIn = Supabase.instance.client.auth.currentSession != null;
    // Deep-link QR a: branche kanal natif la apre premye frame
    // lan; lyen an tann login + pòt PIN lan anvan l louvri.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        DeepLinkService.instance.init(navigatorKey: CallService.navigatorKey),
      );
    });
    // Sesyon ekspire oswa dekoneksyon lòt kote: efase tout paj
    // ki anlè yo (chat, admin...) epi retounen Welcome, olye
    // kite yo ak yon sesyon mouri. Sèlman sou tranzisyon
    // konekte -> dekonekte, pou nou pa entèwonp login lan.
    _authSubscription = AuthService.instance.authChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.tokenRefreshed) {
        _wasSignedIn = true;
        // Lang kont ki fèk konekte a, touswit, pou tout app la.
        final lang = AuthService.instance.settings['language'];
        if (lang is String && AppSettings.languageNames.containsKey(lang)) {
          AppSettings.instance.language.value = lang;
        }
        if (state.event == AuthChangeEvent.signedIn) {
          // Tèm kont lan nan login lan sèlman (pa sou chak
          // tokenRefreshed, pou l pa defèt yon chanjman an kou).
          AppSettings.instance.loadFromSettings(AuthService.instance.settings);
        }
        // Lyen QR ki t ap tann login lan ka louvri kounya a
        // (apre pòt PIN lan, sèvis la verifye l li menm).
        DeepLinkService.instance.notifySignedIn();
        return;
      }
      if (state.event == AuthChangeEvent.signedOut && _wasSignedIn) {
        _wasSignedIn = false;
        // Dekoneksyon: retounen fransè + Clair defò a, timer
        // Orè a anile, lyen QR an atant la efase.
        AppSettings.instance.language.value = 'fr';
        AppSettings.instance.resetTheme();
        DeepLinkService.instance.clearPending();
        final navigator = CallService.navigatorKey.currentState;
        navigator?.pushAndRemoveUntil(
          MaterialPageRoute<void>(builder: (_) => const WelcomePage()),
          (_) => false,
        );
      }
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Lang lan nan rasin lan: chanjman lang rebati TOUT app la
    // (tout paj, menm sa ki deja louvri nan pil la), pa sèlman
    // onglet yo. Locale sistèm lan swiv lang app la tou.
    return ValueListenableBuilder<String>(
      valueListenable: AppSettings.instance.language,
      builder: (context, language, _) => ListenableBuilder(
        // Chwa tèm lan + gwosè Konfò a + bool derive a nan
        // rasin lan: ThemeData ak textScaler a swiv touswit,
        // menm OLED -> Sombre kote bool la pa chanje.
        listenable: Listenable.merge([
          AppSettings.instance.choice,
          AppSettings.instance.konfoSize,
          AppSettings.instance.dark,
        ]),
        builder: (context, _) {
          final dark = AppSettings.instance.dark.value;
          final textFactor = AppSettings.instance.textScaleFactor;
          return MaterialApp(
            title: 'Ken Messenger',
            // Flutter pa sipòte kreyòl (ht) nan delegasyon sistèm yo:
            // si locale sistèm lan ta ht, MaterialLocalizations pa chaje
            // epi ekran an vin gri. Kidonk ht pase an fransè pou widget
            // sistèm yo sèlman; tout tèks app la rete kreyòl atravè t().
            locale: systemLocaleFor(language),
            supportedLocales: const [
              Locale('fr'),
              Locale('en'),
              Locale('es'),
            ],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            navigatorKey: CallService.navigatorKey,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return Stack(
                children: [
                  UpdateGate(
                    navigatorKey: CallService.navigatorKey,
                    child: MediaQuery(
                      data: media.copyWith(
                        textScaler: TextScaler.linear(
                          media.textScaler.scale(1) * textFactor,
                        ),
                      ),
                      child: child ?? const SizedBox.shrink(),
                    ),
                  ),
                  // Pwen 2: ti bul apèl la anlè tout paj yo.
                  const CallBubbleOverlay(),
                  // Pwen 1: ti bul voice anlè a, X anba.
                  const VoiceBubbleOverlay(),
                ],
              );
            },
            debugShowCheckedModeBanner: false,
            // ThemeData a swiv chwa a: dialog/picker sistèm yo pa
            // rete dark an Clair ankò, OLED bay fon nwa pi a.
            theme: ThemeData(
              useMaterial3: true,
              scaffoldBackgroundColor: kenScaffoldBg(dark),
              colorScheme: ColorScheme.fromSeed(
                seedColor: const Color(0xFF8B7CF0),
                brightness: dark ? Brightness.dark : Brightness.light,
              ),
            ),
            home: StreamBuilder<AuthState>(
              stream: AuthService.instance.authChanges,
              builder: (context, snapshot) {
                final session = Supabase.instance.client.auth.currentSession;
                if (session != null) return const AuthGate();
                return const WelcomePage();
              },
            ),
          );
        },
      ),
    );
  }
}
