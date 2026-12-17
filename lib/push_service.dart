import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Notifikasyon Firebase (FCM) Ken Messenger: mesaj + apèl lè app la
/// fèmen/background, ak son. Token an sou sèvè a (tab push_tokens),
/// voye a pase pa Edge Function send-push la. Okenn sekrè nan APK a:
/// google-services.json se konfigirasyon piblik Firebase la sèlman.
@pragma('vm:entry-point')
Future<void> kenMessengerBackgroundHandler(RemoteMessage message) async {
  // Apèl entrant: push la se data-only (pa gen notification payload),
  // kidonk se nou ki montre notifikasyon apèl la isit la: son ringtone
  // telefòn lan, full-screen intent pou reveye ekran an epi louvri app
  // la (ekran apèl la + sonri an bouk la pran relè a anndan app la).
  // Mesaj yo rete notification payload, sistèm lan montre yo.
  try {
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
  } catch (_) {}
  final data =
      message.data.map((k, v) => MapEntry(k, v?.toString() ?? ''));
  if (data['type'] != 'call') return;
  try {
    await PushService.showIncomingCallNotification(data);
  } catch (_) {}
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  static const String messagesChannelId = 'ken_messages';
  // Nouvo chanèl: son yon chanèl Android pa ka chanje apre kreyasyon l,
  // ansyen 'ken_calls' la te kreye san son ringtone (son mesaj par defo).
  static const String callsChannelId = 'ken_calls_v2';
  static const String ringtoneUri = 'content://settings/system/ringtone';
  static const int incomingCallNotificationId = 9001;

  /// Diskisyon ki louvri kounya a: pa montre notifikasyon pou li menm.
  static String? activeConversationId;

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  String? _token;

  void Function(Map<String, String> data)? _onOpenChat;
  void Function(Map<String, String> data)? _onOpenCall;

  SupabaseClient get _client => Supabase.instance.client;

  /// Kòmanse FCM apre login: pèmisyon, kanal son yo, token sou sèvè a.
  /// Si google-services.json poko la, li echwe an silans, app la kontinye.
  Future<void> init({
    required void Function(Map<String, String> data) onOpenChat,
    required void Function(Map<String, String> data) onOpenCall,
  }) async {
    _onOpenChat = onOpenChat;
    _onOpenCall = onOpenCall;
    if (_initialized) {
      await _registerToken();
      return;
    }
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (_) {
      return;
    }
    try {
      FirebaseMessaging.onBackgroundMessage(kenMessengerBackgroundHandler);
      await _initLocalNotifications();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
      FirebaseMessaging.onMessage.listen(_onForegroundMessage);
      FirebaseMessaging.onMessageOpenedApp.listen(
        (message) => _handleTap(_stringData(message.data)),
      );
      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        // Tann premye ekran an monte anvan navigasyon an.
        Timer(const Duration(milliseconds: 600),
            () => _handleTap(_stringData(initial.data)));
      }
      messaging.onTokenRefresh.listen((token) => _saveToken(token));
      _initialized = true;
      await _registerToken();
    } catch (_) {
      // FCM pa dwe janm bloke app la.
    }
  }

  Future<void> _initLocalNotifications() async {
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _local.initialize(
      settings: const InitializationSettings(android: androidInit),
      onDidReceiveNotificationResponse: (response) {
        final payload = response.payload;
        if (payload == null || payload.isEmpty) return;
        try {
          final decoded = jsonDecode(payload) as Map<String, dynamic>;
          _handleTap(
            decoded.map((k, v) => MapEntry(k, v?.toString() ?? '')),
          );
        } catch (_) {}
      },
    );
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        messagesChannelId,
        'Messages',
        description: 'Nouveaux messages Ken Messenger',
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        callsChannelId,
        'Appels',
        description: 'Appels entrants Ken Messenger',
        importance: Importance.max,
        playSound: true,
        sound: UriAndroidNotificationSound(ringtoneUri),
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      ),
    );
  }

  /// Montre notifikasyon apèl entrant la (background isolate la tou):
  /// ringtone telefòn lan, full-screen, kategori apèl, li rete jous
  /// yo peze l / app la louvri / 60 segond pase.
  static Future<void> showIncomingCallNotification(
    Map<String, String> data,
  ) async {
    final local = FlutterLocalNotificationsPlugin();
    await local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    final android = local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        callsChannelId,
        'Appels',
        description: 'Appels entrants Ken Messenger',
        importance: Importance.max,
        playSound: true,
        sound: UriAndroidNotificationSound(ringtoneUri),
        enableVibration: true,
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      ),
    );
    await local.show(
      id: incomingCallNotificationId,
      title: (data['title'] ?? '').isEmpty ? 'Ken Messenger' : data['title'],
      body: (data['body'] ?? '').isEmpty
          ? 'Appel entrant'
          : data['body'],
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          callsChannelId,
          'Appels',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.call,
          fullScreenIntent: true,
          ongoing: true,
          autoCancel: true,
          timeoutAfter: 60000,
          playSound: true,
          sound: UriAndroidNotificationSound(ringtoneUri),
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
          visibility: NotificationVisibility.public,
        ),
      ),
      payload: jsonEncode(data),
    );
  }

  Future<void> cancelIncomingCallNotification() async {
    try {
      await _local.cancel(id: incomingCallNotificationId);
    } catch (_) {}
  }

  Map<String, String> _stringData(Map<String, dynamic> data) =>
      data.map((k, v) => MapEntry(k, v?.toString() ?? ''));

  void _handleTap(Map<String, String> data) {
    if (data['type'] == 'call') {
      unawaited(cancelIncomingCallNotification());
      _onOpenCall?.call(data);
    } else if (data['type'] == 'message' || data['type'] == 'game_invite') {
      // Envitasyon jwèt: louvri diskisyon an, banyè Entrer/Refuser la la.
      _onOpenChat?.call(data);
    }
  }

  Future<void> _onForegroundMessage(RemoteMessage message) async {
    final data = _stringData(message.data);
    // Apèl entrant app louvri: ekran apèl la + sonri a deja la.
    if (data['type'] == 'call') {
      unawaited(cancelIncomingCallNotification());
      return;
    }
    if ((data['type'] == 'message' || data['type'] == 'game_invite') &&
        data['conversation_id'] != null &&
        data['conversation_id'] == activeConversationId) {
      // Diskisyon an deja louvri: banyè envitasyon an parèt anndan.
      return;
    }
    final notification = message.notification;
    if (notification == null) return;
    try {
      await _local.show(
        id: message.messageId.hashCode,
        title: notification.title,
        body: notification.body,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            messagesChannelId,
            'Messages',
            importance: Importance.high,
            priority: Priority.high,
            playSound: true,
            enableVibration: true,
          ),
        ),
        payload: jsonEncode(data),
      );
    } catch (_) {}
  }

  Future<void> _registerToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) await _saveToken(token);
    } catch (_) {}
  }

  Future<void> _saveToken(String token) async {
    _token = token;
    final user = _client.auth.currentUser;
    if (user == null) return;
    try {
      await _client.from('push_tokens').upsert(
        {
          'user_id': user.id,
          'token': token,
          'platform': defaultTargetPlatform.name,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        onConflict: 'user_id,token',
      );
    } catch (_) {}
  }

  /// Dekoneksyon: retire token telefòn sa a sou sèvè a anvan signOut.
  Future<void> unregister() async {
    final user = _client.auth.currentUser;
    final token = _token;
    if (user == null || token == null) return;
    try {
      await _client
          .from('push_tokens')
          .delete()
          .eq('user_id', user.id)
          .eq('token', token);
    } catch (_) {}
  }

  /// Mande sèvè a voye push mesaj la bay lòt moun lan (Edge Function).
  static void notifyMessage(String messageId) {
    unawaited(_invoke({'type': 'message', 'message_id': messageId}));
  }

  /// Mande sèvè a voye push envitasyon jwèt la (menm app fèmen).
  static void notifyGameInvite(String sessionId) {
    unawaited(_invoke({'type': 'game_invite', 'session_id': sessionId}));
  }

  /// Mande sèvè a voye push apèl entrant la bay moun y ap rele a.
  static void notifyCall(String callId) {
    unawaited(_invoke({'type': 'call', 'call_id': callId}));
  }

  static Future<void> _invoke(Map<String, String> body) async {
    try {
      await Supabase.instance.client.functions.invoke(
        'send-push',
        body: body,
      );
    } catch (_) {
      // Push la pa dwe janm kraze voye mesaj/apèl la.
    }
  }
}
