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
    await ChatService.instance
        .preloadCache()
        .timeout(const Duration(seconds: 2));
  } catch (_) {}
  unawaited(firebaseReady);
  runApp(const KenMessengerApp());
}

class KenMessengerApp extends StatelessWidget {
  const KenMessengerApp({super.key});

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
