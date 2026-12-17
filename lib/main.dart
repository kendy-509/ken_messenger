import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'chat_service.dart';
import 'call_service.dart';
import 'config.dart';
import 'home_page.dart';
import 'push_service.dart';
import 'status_service.dart';
import 'welcome_page.dart';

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
      ChatService.instance.preloadCache(),
      StatusService.instance.preloadCache(),
    ]).timeout(const Duration(seconds: 2));
  } catch (_) {}
  // Sesyon ekspire nan demaraj la: eseye rafrechi l; si sèvè a
  // refize l, dekonekte lokalman pou moun lan tonbe sou Welcome
  // olye Akèy ak sesyon mouri. San rezo (timeout), nou kenbe
  // sesyon an: kach la mache, rafrechisman an ap fèt pita.
  final session = Supabase.instance.client.auth.currentSession;
  if (session != null && session.isExpired) {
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
    _wasSignedIn =
        Supabase.instance.client.auth.currentSession != null;
    // Sesyon ekspire oswa dekoneksyon lòt kote: efase tout paj
    // ki anlè yo (chat, admin...) epi retounen Welcome, olye
    // kite yo ak yon sesyon mouri. Sèlman sou tranzisyon
    // konekte -> dekonekte, pou nou pa entèwonp login lan.
    _authSubscription = AuthService.instance.authChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedIn ||
          state.event == AuthChangeEvent.tokenRefreshed) {
        _wasSignedIn = true;
        return;
      }
      if (state.event == AuthChangeEvent.signedOut && _wasSignedIn) {
        _wasSignedIn = false;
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
    return MaterialApp(
      title: 'Ken Messenger',
      navigatorKey: CallService.navigatorKey,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF0B0B0D),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF8B7CF0),
          brightness: Brightness.dark,
        ),
      ),
      home: StreamBuilder<AuthState>(
        stream: AuthService.instance.authChanges,
        builder: (context, snapshot) {
          final session = Supabase.instance.client.auth.currentSession;
          if (session != null) return const HomePage();
          return const WelcomePage();
        },
      ),
    );
  }
}
