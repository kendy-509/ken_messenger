import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'ken_emoji_catalog.dart';
import 'vag3_service.dart';
import 'vag4_service.dart';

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
  final data = message.data.map((k, v) => MapEntry(k, v?.toString() ?? ''));
  if (data['type'] != 'call') return;
  try {
    await PushService.showIncomingCallNotification(data);
  } catch (_) {}
}

class PushService {
  PushService._();
  static final PushService instance = PushService._();

  // Chanèl vèsyone: son siyati Ken Messenger la (res/raw).
  // Ansyen 'ken_messages' la rete kreye anba a pou push sèvè
  // a ki poko mete ajou a (send-push dwe lonje sou v2 a pou
  // background la jwe son Ken an tou).
  static const String messagesChannelId = 'ken_messages_v2';
  static const String legacyMessagesChannelId = 'ken_messages';
  // Nouvo chanèl: son yon chanèl Android pa ka chanje apre kreyasyon l,
  // ansyen 'ken_calls' la te kreye san son ringtone (son mesaj par defo).
  static const String callsChannelId = 'ken_calls_v2';
  static const String ringtoneUri = 'content://settings/system/ringtone';
  static const int incomingCallNotificationId = 9001;

  /// Pil diskisyon ki louvri yo: pa montre notifikasyon pou sa ki
  /// anlè a. Louvri A, apre B anlè l, retounen nan A: A rete aktif.
  static final List<String> _activeStack = [];

  static String? get activeConversationId =>
      _activeStack.isEmpty ? null : _activeStack.last;

  static void pushActiveConversation(String? conversationId) {
    if (conversationId == null || conversationId.isEmpty) return;
    _activeStack.remove(conversationId);
    _activeStack.add(conversationId);
  }

  static void removeActiveConversation(String? conversationId) {
    if (conversationId == null) return;
    _activeStack.remove(conversationId);
  }

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _listenersAttached = false;
  bool _initializing = false;
  String? _token;
  String? _savedTokenKey;
  String? _lastTapKey;
  DateTime? _lastTapAt;

  void Function(Map<String, String> data)? _onOpenChat;
  void Function(Map<String, String> data)? _onOpenCall;

  /// Push mesaj/envitasyon resevwa (foreground oswa tap): ChatService
  /// branche isit la pou l rafrechi rezime yo touswit. Push la ak
  /// entèfas la se 2 chemen apa: si kanal realtime la mouri an
  /// silans, aperçu a rete ansyen pandan notifikasyon an rive
  /// (Build #68). Filè sekirite a: push la deklanche refresh la.
  static void Function(Map<String, String> data)? onPushReceived;

  SupabaseClient get _client => Supabase.instance.client;

  /// Kòmanse FCM apre login: pèmisyon, kanal son yo, token sou sèvè a.
  /// Si google-services.json poko la, li echwe an silans, app la kontinye.
  Future<void> init({
    required void Function(Map<String, String> data) onOpenChat,
    required void Function(Map<String, String> data) onOpenCall,
  }) async {
    _onOpenChat = onOpenChat;
    _onOpenCall = onOpenCall;
    if (_initialized || _initializing) {
      await _registerToken();
      return;
    }
    _initializing = true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (_) {
      _initializing = false;
      return;
    }
    try {
      FirebaseMessaging.onBackgroundMessage(kenMessengerBackgroundHandler);
      await _initLocalNotifications();
      // Antre nan APK a: badj ikon an soti.
      unawaited(clearMessageNotifications());
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(alert: true, badge: true, sound: true);
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: false,
        sound: false,
      );
      // Listeners yo ajoute yon sèl fwa, menm si yon etap apre yo
      // echwe epi init() rele ankò: pa gen notifikasyon doub.
      if (!_listenersAttached) {
        _listenersAttached = true;
        FirebaseMessaging.onMessage.listen(_onForegroundMessage);
        FirebaseMessaging.onMessageOpenedApp.listen(
          (message) => _handleTap(_stringData(message.data)),
        );
        messaging.onTokenRefresh.listen((token) => _saveToken(token));
      }
      final initial = await messaging.getInitialMessage();
      if (initial != null) {
        // Tann premye ekran an monte anvan navigasyon an.
        Timer(
          const Duration(milliseconds: 600),
          () => _handleTap(_stringData(initial.data)),
        );
      }
      _initialized = true;
      await _registerToken();
    } catch (_) {
      // FCM pa dwe janm bloke app la.
    } finally {
      _initializing = false;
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
          _handleTap(decoded.map((k, v) => MapEntry(k, v?.toString() ?? '')));
        } catch (_) {}
      },
    );
    final android = _local.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        messagesChannelId,
        AppSettings.instance.t('notifMessages'),
        description: AppSettings.instance.t('pushMessagesChannel'),
        importance: Importance.high,
        playSound: true,
        sound: const RawResourceAndroidNotificationSound('ken_notification'),
        enableVibration: true,
      ),
    );
    // Ansyen chanèl la: push sèvè a ki poko mete ajou a toujou
    // lonje sou li background, li rete ak son sistèm lan jous
    // send-push pase sou ken_messages_v2.
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        legacyMessagesChannelId,
        AppSettings.instance.t('notifMessages'),
        description: AppSettings.instance.t('pushMessagesChannel'),
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ),
    );
    await android?.createNotificationChannel(
      AndroidNotificationChannel(
        callsChannelId,
        AppSettings.instance.t('notifCalls'),
        description: AppSettings.instance.t('pushCallsChannel'),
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
      AndroidNotificationChannel(
        callsChannelId,
        AppSettings.instance.t('notifCalls'),
        description: AppSettings.instance.t('pushCallsChannel'),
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
          ? AppSettings.instance.t('incomingCall')
          : data['body'],
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          callsChannelId,
          AppSettings.instance.t('notifCalls'),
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

  /// Badj ikon APK a: sou Android/MIUI badj la konte notifikasyon
  /// aktif yo. Le moun lan antre nan APK a oswa klike sou yon
  /// notifikasyon mesaj, notifikasyon mesaj yo efase = badj la soti.
  /// Selman chan mesaj la touche: notifikasyon apel la pa manyen.
  Future<void> clearMessageNotifications() async {
    try {
      final active = await _local.getActiveNotifications();
      for (final n in active) {
        if ((n.channelId == messagesChannelId ||
                n.channelId == legacyMessagesChannelId) &&
            n.id != null) {
          await _local.cancel(id: n.id!);
        }
      }
    } catch (_) {}
  }

  Future<void> cancelIncomingCallNotification() async {
    try {
      await _local.cancel(id: incomingCallNotificationId);
    } catch (_) {}
  }

  Map<String, String> _stringData(Map<String, dynamic> data) =>
      data.map((k, v) => MapEntry(k, v?.toString() ?? ''));

  void _handleTap(Map<String, String> data) {
    // Doub tap / onMessageOpenedApp + getInitialMessage: yon sèl paj.
    final key =
        '${data['type']}|${data['conversation_id']}|${data['call_id']}|${data['message_id']}';
    final now = DateTime.now();
    if (_lastTapKey == key &&
        _lastTapAt != null &&
        now.difference(_lastTapAt!) < const Duration(seconds: 2)) {
      return;
    }
    _lastTapKey = key;
    _lastTapAt = now;
    if (data['type'] == 'call') {
      unawaited(cancelIncomingCallNotification());
      _onOpenCall?.call(data);
    } else if (data['type'] == 'message' || data['type'] == 'game_invite') {
      // Klike sou notifikasyon an: badj ikon an soti.
      unawaited(clearMessageNotifications());
      // Rafrechi rezime yo anvan navigasyon an: aperçu a ajou
      // menm si kanal realtime la te mouri an silans.
      onPushReceived?.call(data);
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
    if (data['type'] == 'message' || data['type'] == 'game_invite') {
      // Menm si diskisyon an deja louvri oswa pa gen notification
      // payload: rafrechi rezime yo, aperçu a pa janm rete ansyen
      // dèyè notifikasyon an.
      onPushReceived?.call(data);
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
      await VaultService.instance.load();
      final hidden = VaultService.instance.hiddenIds.value
          .contains(data['conversation_id']);
      // Notifikasyon lokal la: emoji estanda, pa token PUA.
      var body = decodeKenEmojiTokens(notification.body ?? '');
      if (hidden) {
        // Prefs kof la (fichye lokal, menm foma ak VaultNotifStore).
        try {
          final dir = await getApplicationDocumentsDirectory();
          final f = File('${dir.path}/ken_vault_notif.json');
          final prefs = await f.exists()
              ? jsonDecode(await f.readAsString()) as Map<String, dynamic>
              : const <String, dynamic>{};
          if (prefs['messages'] == false) return;
          if (prefs['preview'] != true) body = 'Nouveau message';
        } catch (_) {}
      }
      await ContactSoundService.instance.load();
      final senderId = data['sender_id'] ?? data['other_id'] ?? '';
      final details = senderId.isNotEmpty
          ? await ContactSoundService.instance.notificationDetailsFor(senderId)
          : const NotificationDetails(
              android: AndroidNotificationDetails(messagesChannelId, 'Messages',
                  importance: Importance.high,
                  priority: Priority.high,
                  playSound: true,
                  enableVibration: true));
      await _local.show(
        id: message.messageId.hashCode,
        title: notification.title,
        body: body,
        notificationDetails: details,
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
    // Token an monte sou sèvè a sèlman si l chanje (oswa kont lan
    // chanje): demaraj la pa fè yon upsert initil chak fwa.
    final key = '${user.id}:$token';
    if (_savedTokenKey == key) return;
    try {
      // Yon token = yon sèl kont: RPC sèvè a retire liy ansyen kont
      // lan sou telefòn sa a epi anrejistre pa mwen an.
      await _client.rpc(
        'claim_push_token',
        params: {
          'p_token': token,
          'p_platform': defaultTargetPlatform.name,
        },
      ).timeout(const Duration(seconds: 15));
      _savedTokenKey = key;
      return;
    } catch (_) {
      // SQL poko kouri: ansyen chemen an kòm rezèv.
    }
    try {
      await _client
          .from('push_tokens')
          .delete()
          .eq('token', token)
          .neq('user_id', user.id);
    } catch (_) {}
    try {
      await _client.from('push_tokens').upsert({
        'user_id': user.id,
        'token': token,
        'platform': defaultTargetPlatform.name,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'user_id,token').timeout(const Duration(seconds: 15));
      _savedTokenKey = key;
    } catch (_) {}
  }

  /// Dekoneksyon: retire token telefòn sa a sou sèvè a anvan signOut.
  Future<void> unregister() async {
    final user = _client.auth.currentUser;
    final token = _token;
    _savedTokenKey = null;
    if (user == null || token == null) return;
    // Verifye efasman an, re-eseye yon fwa. Si l echwe kanmenm
    // (san net), claim_push_token pwochen kont lan retire liy lan.
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final rows = await _client
            .from('push_tokens')
            .delete()
            .eq('user_id', user.id)
            .eq('token', token)
            .select()
            .timeout(const Duration(seconds: 10));
        if (rows.isNotEmpty) return;
        // 0 liy: deja efase, oswa RLS refize an silans: re-eseye.
        if (attempt == 1) return;
      } catch (_) {
        if (attempt == 1) return;
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    }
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
    // Mesaj/jwèt: yon re-esè apre 2 segond si Edge Function la
    // echwe. Apèl: yon sèl esè (lojik apèl la jele, pa touche).
    final attempts = body['type'] == 'call' ? 1 : 2;
    for (var attempt = 0; attempt < attempts; attempt++) {
      try {
        await Supabase.instance.client.functions
            .invoke('send-push', body: body)
            .timeout(const Duration(seconds: 10));
        return;
      } catch (_) {
        if (attempt + 1 < attempts) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
    }
  }
}
