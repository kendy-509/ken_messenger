import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ken_log.dart';

/// Vag 4 — Pati B (fichye sèvis sèlman, entegrasyon an apa):
///  B2 Mesaj ephémère (conversation_settings.disappearing_duration_sec)
///  B1 Vitès lekti vokal (1× / 1,5× / 2×)
///  B4 Son notifikasyon pa kontak (chanèl Android pa son)
///  #18 Mòd rezo fèb (priyorite tèks/vokal, aperçu videyo,
///      konpresyon lejè)
///
/// Prefs lokal yo (son pa kontak, rezo fèb, vitès vokal) rete nan
/// yon fichye JSON nan dosye dokiman app la ([Vag4Prefs]) — se
/// preferans aparèy la, pa done sèvè. Mesaj ephémère a li menm
/// rete sou sèvè a: toude patisipan yo wè menm reglaj la.
///
/// UI a nan vag4_widgets.dart. Tèks nouvo yo an fransè sèlman
/// (menm règ ak Vag 3), san kle app_settings pou kounya a.

// ---------------------------------------------------------------------
// Prefs lokal JSON (documents/ken_vag4_prefs.json)
// ---------------------------------------------------------------------

/// Ti depo prefs lokal Vag 4 la: yon sèl fichye JSON, ekriti
/// atomik (tmp + rename), ekriti yo pase youn apre lòt.
/// Fichye koronpi / absan = prefs vid, pa janm crash.
class Vag4Prefs {
  Vag4Prefs._();
  static final Vag4Prefs instance = Vag4Prefs._();

  static const String fileName = 'ken_vag4_prefs.json';

  /// Dosye a pou tès yo; null = dosye dokiman app la.
  Directory? overrideDirectory;

  Map<String, dynamic>? _cache;
  Future<Map<String, dynamic>>? _loading;
  Future<void> _writeChain = Future<void>.value();

  Future<File> _file() async {
    final dir = overrideDirectory ?? await getApplicationDocumentsDirectory();
    return File('${dir.path}/$fileName');
  }

  /// Li tout prefs yo (cache apre premye lekti a).
  Future<Map<String, dynamic>> load() {
    final cached = _cache;
    if (cached != null) return Future.value(cached);
    final loading = _loading;
    if (loading != null) return loading;
    final future = () async {
      var data = <String, dynamic>{};
      try {
        final file = await _file();
        if (await file.exists()) {
          final decoded = jsonDecode(await file.readAsString());
          if (decoded is Map) data = Map<String, dynamic>.from(decoded);
        }
      } catch (error) {
        logError('vag4PrefsLoad', error);
      }
      _cache = data;
      _loading = null;
      return data;
    }();
    _loading = future;
    return future;
  }

  /// Valè aktyèl la nan cache la (null si poko chaje).
  Object? peek(String key) => _cache?[key];

  /// Mete yon kle ajou epi sove fichye a. [value] null = retire kle a.
  Future<void> set(String key, Object? value) {
    final run = _writeChain.then((_) async {
      final data = await load();
      if (value == null) {
        data.remove(key);
      } else {
        data[key] = value;
      }
      await _persist(data);
    });
    _writeChain = run.catchError((_) {});
    return run;
  }

  Future<void> _persist(Map<String, dynamic> data) async {
    try {
      final file = await _file();
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(jsonEncode(data), flush: true);
      await tmp.rename(file.path);
    } catch (error) {
      logError('vag4PrefsSave', error);
    }
  }

  /// Dekoneksyon / efase kont: prefs aparèy la efase nèt.
  Future<void> clearAll() {
    final run = _writeChain.then((_) async {
      _cache = <String, dynamic>{};
      try {
        final file = await _file();
        if (await file.exists()) await file.delete();
        final tmp = File('${file.path}.tmp');
        if (await tmp.exists()) await tmp.delete();
      } catch (error) {
        logError('vag4PrefsClear', error);
      }
    });
    _writeChain = run.catchError((_) {});
    return run;
  }

  /// Tès sèlman: bliye cache la (fichye a rete).
  @visibleForTesting
  void resetCacheForTest() {
    _cache = null;
    _loading = null;
  }
}

// ---------------------------------------------------------------------
// B2 — Mesaj ephémère
// ---------------------------------------------------------------------

/// Chwa sheet ephémère a: [durationSec] null = Désactivé.
/// (Sheet la retounen null nèt si yo fèmen l san chwazi.)
class EphemeralChoice {
  const EphemeralChoice(this.durationSec);
  final int? durationSec;
}

/// Lojik pi B2 a, testab san sèvè.
class EphemeralLogic {
  static const int daySec = 24 * 60 * 60; // 86400
  static const int weekSec = 7 * daySec; // 604800

  /// Sèlman 24 h ak 7 j yo valab; tout lòt valè (null, 0, ansyen
  /// valè sèvè) = Désactivé.
  static int? normalizeDurationSec(Object? raw) {
    final sec = raw is num ? raw.toInt() : int.tryParse('${raw ?? ''}');
    if (sec == daySec || sec == weekSec) return sec;
    return null;
  }

  /// Etikèt reglaj la: « Désactivé », « 24 heures », « 7 jours ».
  static String durationLabel(int? durationSec) {
    switch (normalizeDurationSec(durationSec)) {
      case daySec:
        return '24 heures';
      case weekSec:
        return '7 jours';
      default:
        return 'Désactivé';
    }
  }

  /// Dat ekspirasyon yon mesaj voye [createdAt] ak reglaj
  /// [durationSec] la. Null si ephémère a dezaktive.
  static DateTime? expiresAtFor({
    required DateTime createdAt,
    required int? durationSec,
  }) {
    final sec = normalizeDurationSec(durationSec);
    if (sec == null) return null;
    return createdAt.add(Duration(seconds: sec));
  }

  static bool isExpired(DateTime? expiresAt, [DateTime? now]) =>
      expiresAt != null && !expiresAt.isAfter(now ?? DateTime.now());

  /// Etikèt tan ki rete a, an fransè:
  /// « Expire dans 6 j 4 h », « Expire dans 23 h 10 min »,
  /// « Expire dans 45 min », « Expire dans moins d'une minute »,
  /// « Expiré ». Vid si [expiresAt] null.
  static String remainingLabel(DateTime? expiresAt, [DateTime? now]) {
    if (expiresAt == null) return '';
    final diff = expiresAt.difference(now ?? DateTime.now());
    if (diff <= Duration.zero) return 'Expiré';
    if (diff.inDays >= 1) {
      final hours = diff.inHours % 24;
      return hours == 0
          ? 'Expire dans ${diff.inDays} j'
          : 'Expire dans ${diff.inDays} j $hours h';
    }
    if (diff.inHours >= 1) {
      final minutes = diff.inMinutes % 60;
      return minutes == 0
          ? 'Expire dans ${diff.inHours} h'
          : 'Expire dans ${diff.inHours} h $minutes min';
    }
    if (diff.inMinutes >= 1) return 'Expire dans ${diff.inMinutes} min';
    return "Expire dans moins d'une minute";
  }

  /// Vèsyon kout pou ti pil sou bul la: « 6 j », « 23 h »,
  /// « 45 min », « <1 min », « Expiré ».
  static String remainingShortLabel(DateTime? expiresAt, [DateTime? now]) {
    if (expiresAt == null) return '';
    final diff = expiresAt.difference(now ?? DateTime.now());
    if (diff <= Duration.zero) return 'Expiré';
    if (diff.inDays >= 1) return '${diff.inDays} j';
    if (diff.inHours >= 1) return '${diff.inHours} h';
    if (diff.inMinutes >= 1) return '${diff.inMinutes} min';
    return '<1 min';
  }
}

/// B2: reglaj ephémère yon diskisyon sou sèvè a
/// (`conversation_settings.disappearing_duration_sec`, RLS
/// patisipan yo sèlman — SQL la se travay kowòdonatè a).
/// Sèlman 2 kolòn yo ekri (conversation_id + duration): si tab
/// la gen updated_by/updated_at ak defò, yo ranpli pou kont yo.
class EphemeralService {
  EphemeralService._();
  static final EphemeralService instance = EphemeralService._();

  SupabaseClient get _client => Supabase.instance.client;

  /// Dènye reglaj nou konnen pa diskisyon (sheet la louvri sou
  /// bon valè a touswit, san tann rezo a).
  final Map<String, int?> _known = {};

  int? knownDurationSec(String conversationId) => _known[conversationId];

  /// Li reglaj aktyèl la. Pa gen liy / erè rezo = Désactivé
  /// (diskisyon an pa janm bloke sou reglaj sa a).
  Future<int?> fetchDurationSec(String conversationId) async {
    try {
      final row = await _client
          .from('conversation_settings')
          .select('disappearing_duration_sec')
          .eq('conversation_id', conversationId)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
      final sec = EphemeralLogic.normalizeDurationSec(
          row?['disappearing_duration_sec']);
      _known[conversationId] = sec;
      return sec;
    } catch (error) {
      logError('ephemeralFetch', error);
      return _known[conversationId];
    }
  }

  /// Stream reglaj la: valè sèvè a an premye, apre realtime la
  /// pouse chak chanjman (pa m oswa lòt moun lan). Menm modèl
  /// ak ChatThemeService.themeIdStream.
  Stream<int?> watchDurationSec(String conversationId) {
    late StreamController<int?> controller;
    RealtimeChannel? channel;
    var closed = false;
    int? last;
    var emitted = false;

    void emit(int? sec) {
      if (closed) return;
      final normalized = EphemeralLogic.normalizeDurationSec(sec);
      _known[conversationId] = normalized;
      if (emitted && normalized == last) return;
      emitted = true;
      last = normalized;
      controller.add(normalized);
    }

    controller = StreamController<int?>(
      onListen: () async {
        emit(await fetchDurationSec(conversationId));
        if (closed) return;
        try {
          channel = _client.channel(
            'ken-ephemeral-$conversationId-'
            '${DateTime.now().microsecondsSinceEpoch}',
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversation_settings',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                emit(null);
              } else {
                emit(EphemeralLogic.normalizeDurationSec(
                    payload.newRecord['disappearing_duration_sec']));
              }
            },
          );
          channel!.subscribe();
        } catch (error) {
          logError('ephemeralRealtime', error);
        }
      },
      onCancel: () async {
        closed = true;
        final ch = channel;
        channel = null;
        if (ch != null) {
          try {
            await _client.removeChannel(ch);
          } catch (error) {
            logError('ephemeralRealtimeClose', error);
          }
        }
      },
    );
    return controller.stream;
  }

  /// Chanje reglaj la pou toude patisipan yo. [durationSec] null
  /// (oswa valè envalid) = Désactivé, ekri null sou sèvè a.
  /// Voye erè si ekriti a echwe (sheet la montre l).
  Future<void> setDurationSec(String conversationId, int? durationSec) async {
    if (_client.auth.currentUser == null) {
      throw StateError('not_signed_in');
    }
    final sec = EphemeralLogic.normalizeDurationSec(durationSec);
    await _client.from('conversation_settings').upsert(
      {
        'conversation_id': conversationId,
        'disappearing_duration_sec': sec,
      },
      onConflict: 'conversation_id',
    ).timeout(const Duration(seconds: 15));
    _known[conversationId] = sec;
  }

  /// Rakousi entegrasyon chat_page: dat ekspirasyon pou yon
  /// nouvo mesaj nan diskisyon an (ak dènye reglaj nou konnen an).
  DateTime? expiresAtForNewMessage(String conversationId,
          {DateTime? createdAt}) =>
      EphemeralLogic.expiresAtFor(
        createdAt: createdAt ?? DateTime.now(),
        durationSec: _known[conversationId],
      );
}

// ---------------------------------------------------------------------
// B1 — Vitès lekti vokal
// ---------------------------------------------------------------------

/// Lojik pi B1 a: sik 1× → 1,5× → 2× → 1×.
class VoiceSpeedLogic {
  static const List<double> speeds = [1.0, 1.5, 2.0];

  /// Nenpòt valè (ansyen prefs, erè) retounen sou vitès ki pi
  /// pre a nan lis la.
  static double normalize(double? speed) {
    if (speed == null || speed.isNaN) return 1.0;
    var best = speeds.first;
    for (final s in speeds) {
      if ((s - speed).abs() < (best - speed).abs()) best = s;
    }
    return best;
  }

  /// Pwochen vitès nan sik la.
  static double next(double current) {
    final index = speeds.indexOf(normalize(current));
    return speeds[(index + 1) % speeds.length];
  }

  /// Etikèt pil la, an fransè: « 1× », « 1,5× », « 2× ».
  static String label(double speed) {
    switch (normalize(speed)) {
      case 1.5:
        return '1,5×';
      case 2.0:
        return '2×';
      default:
        return '1×';
    }
  }
}

/// B1: vitès lekti vokal aktyèl la (yon sèl pou tout app la,
/// sove nan prefs lokal yo). Entegrasyon: lè pil la peze,
/// [cycle] bay nouvo vitès la, chat_page aplike l sou player a
/// ak [applyTo] (oswa player.setPlaybackRate dirèkteman).
/// Anrejistreman mikwo a pa touche: se lekti sèlman.
class VoiceSpeedService {
  VoiceSpeedService._();
  static final VoiceSpeedService instance = VoiceSpeedService._();

  static const String _prefsKey = 'voice_speed';

  final ValueNotifier<double> speed = ValueNotifier<double>(1.0);
  bool _loaded = false;

  Future<double> load() async {
    if (_loaded) return speed.value;
    _loaded = true;
    final prefs = await Vag4Prefs.instance.load();
    final raw = prefs[_prefsKey];
    speed.value = VoiceSpeedLogic.normalize(raw is num ? raw.toDouble() : null);
    return speed.value;
  }

  /// Avanse nan sik la, sove, retounen nouvo vitès la.
  Future<double> cycle() async {
    final next = VoiceSpeedLogic.next(speed.value);
    speed.value = next;
    await Vag4Prefs.instance.set(_prefsKey, next);
    return next;
  }

  Future<void> setSpeed(double value) async {
    final normalized = VoiceSpeedLogic.normalize(value);
    speed.value = normalized;
    await Vag4Prefs.instance.set(_prefsKey, normalized);
  }

  /// Aplike vitès aktyèl la sou yon player audioplayers.
  Future<void> applyTo(AudioPlayer player) async {
    try {
      await player.setPlaybackRate(speed.value);
    } catch (error) {
      logError('voiceSpeedApply', error);
    }
  }
}

// ---------------------------------------------------------------------
// B4 — Son notifikasyon pa kontak
// ---------------------------------------------------------------------

/// Yon chwa son notifikasyon. Chak son gen pwòp chanèl Android
/// li (son yon chanèl pa ka chanje apre kreyasyon l, kidonk yon
/// chanèl pa son = chanjman an pran efè touswit).
///
/// Limit onèt: repo a pa gen fichye son (res/raw) epi Pati B a
/// pa kreye lòt fichye, kidonk son yo soti nan URI sistèm
/// Android yo + modèl vibrasyon diferan. Lè fichye son yo
/// pare, se [soundUri] chak opsyon ki chanje, anyen lòt.
class ContactSoundOption {
  const ContactSoundOption({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.channelId,
    required this.channelName,
    required this.soundUri,
    required this.playSound,
    required this.vibrationPattern,
  });

  /// Id ki sove nan prefs yo: 'defaut', 2 son modèn Ken yo
  /// ('ken_marimba', 'ken_kristal'), 'silencieux'.
  /// Ansyen id yo tonbe sou 'defaut'.
  final String id;
  final String label;
  final String subtitle;

  /// Chanèl Android opsyon sa a (yon pa son).
  final String channelId;

  /// Non chanèl la nan paramèt Android yo. Pou 'defaut' se
  /// « Messages », menm non push_service deja bay ken_messages.
  final String channelName;

  /// URI son sistèm lan; null = son pa defò chanèl la / silans.
  final String? soundUri;
  final bool playSound;

  /// Modèl vibrasyon an (ms); vid = pa gen vibrasyon.
  final List<int> vibrationPattern;
}

/// Lojik pi B4 a + katalòg son yo.
class ContactSoundLogic {
  static const String defaultId = 'defaut';
  static const String silentId = 'silencieux';

  static const String _notificationUri =
      'content://settings/system/notification_sound';

  /// Son siyati Ken Messenger la (res/raw/ken_notification.wav,
  /// de nòt pwòp « Ken! », ~22 KB).
  static const String kenSoundUri =
      'android.resource://com.kendy.ken_messenger/raw/ken_notification';

  /// 2 son modèn Ken yo (res/raw/ken_sound_*.wav): chak koupe
  /// kout a 1,3 segond ak fondu soti dous, pou yo pa dire twòp
  /// ni depase limit la sou telefòn lan.
  static const String kenMarimbaUri =
      'android.resource://com.kendy.ken_messenger/raw/ken_sound_marimba';
  static const String kenKristalUri =
      'android.resource://com.kendy.ken_messenger/raw/ken_sound_kristal';

  /// 4 opsyon sèlman, nan lòd sheet la: Pa defò (son siyati
  /// Ken an) + Marimba + Kristal + Silansye an dènye, nan
  /// menm fòm bottom sheet orijinal la.
  static const List<ContactSoundOption> options = [
    ContactSoundOption(
      id: defaultId,
      label: 'Par défaut',
      subtitle: 'Le son habituel de Ken Messenger',
      // Chanèl vèsyone: son yon chanèl Android pa ka chanje
      // apre kreyasyon l, ansyen 'ken_messages' la te kreye ak
      // son sistèm lan. Nouvo chanèl la pote son Ken an.
      channelId: 'ken_messages_v2',
      channelName: 'Messages',
      soundUri: kenSoundUri,
      playSound: true,
      vibrationPattern: [0, 250, 250, 250],
    ),
    ContactSoundOption(
      id: 'ken_marimba',
      label: 'Ken Marimba',
      subtitle: 'Marimba twopikal kout',
      channelId: 'ken_sound_ken_marimba',
      channelName: 'Ken Messenger · Marimba',
      soundUri: kenMarimbaUri,
      playSound: true,
      vibrationPattern: [0, 150, 100, 150],
    ),
    ContactSoundOption(
      id: 'ken_kristal',
      label: 'Ken Kristal',
      subtitle: 'Klòch vè klè kout',
      channelId: 'ken_sound_ken_kristal',
      channelName: 'Ken Messenger · Kristal',
      soundUri: kenKristalUri,
      playSound: true,
      vibrationPattern: [0, 120],
    ),
    ContactSoundOption(
      id: silentId,
      label: 'Silencieux',
      subtitle: 'Aucun son, aucune vibration',
      channelId: 'ken_sound_silencieux',
      channelName: 'Ken Messenger · Silencieux',
      soundUri: null,
      playSound: false,
      vibrationPattern: [],
    ),
  ];

  /// Opsyon apati id li; id enkoni/null = Par défaut.
  static ContactSoundOption optionById(String? id) {
    for (final option in options) {
      if (option.id == id) return option;
    }
    return options.first;
  }

  static bool isKnownId(String? id) => options.any((o) => o.id == id);

  /// URI son preview a lè moun chwazi opsyon an nan sheet la:
  /// pa defò = son siyati Ken Messenger la, silencieux = null
  /// (pa gen preview), lòt yo = URI son pa yo a.
  static String? previewUriFor(String? id) {
    final option = optionById(id);
    if (!option.playSound) return null;
    return option.soundUri ?? _notificationUri;
  }

  /// Netwaye kat prefs yo: sèlman id nou konnen yo rete,
  /// 'defaut' pa bezwen sove (se absans la ki vle di defò).
  static Map<String, String> sanitize(Map<dynamic, dynamic>? raw) {
    final clean = <String, String>{};
    if (raw == null) return clean;
    raw.forEach((key, value) {
      final contactId = '$key';
      final soundId = '$value';
      if (contactId.isNotEmpty && isKnownId(soundId) && soundId != defaultId) {
        clean[contactId] = soundId;
      }
    });
    return clean;
  }
}

/// B4: son notifikasyon pa kontak, sove nan prefs lokal yo
/// (kle 'contact_sounds': {contactId: soundId}).
///
/// Entegrasyon push_service: anvan `show()` foreground la,
/// `await ContactSoundService.instance.notificationDetailsFor(senderId)`
/// bay NotificationDetails ak bon chanèl la; app fèmen, se
/// chanèl la ki deside son an — menm jan ak ken_messages la,
/// push sèvè a dwe lonje sou chanèl kontak la pou l mache
/// app fèmen (limit pou kowòdonatè a, gade rapò a).
class ContactSoundService {
  ContactSoundService._();
  static final ContactSoundService instance = ContactSoundService._();

  static const String _prefsKey = 'contact_sounds';

  final FlutterLocalNotificationsPlugin _local =
      FlutterLocalNotificationsPlugin();
  Map<String, String> _byContact = {};
  bool _loaded = false;
  bool _channelsReady = false;

  /// Chaje prefs yo (yon sèl fwa; apre sa lekti yo senkron).
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = await Vag4Prefs.instance.load();
    final raw = prefs[_prefsKey];
    _byContact = ContactSoundLogic.sanitize(raw is Map ? raw : null);
  }

  /// Id son kontak la ('defaut' si okenn chwa). Rele [load] anvan.
  String soundIdFor(String contactId) =>
      _byContact[contactId] ?? ContactSoundLogic.defaultId;

  ContactSoundOption soundFor(String contactId) =>
      ContactSoundLogic.optionById(soundIdFor(contactId));

  /// Chanèl Android pou notifikasyon kontak sa a.
  String channelIdFor(String contactId) => soundFor(contactId).channelId;

  /// Chwazi son kontak la (defò = retire chwa a). Kreye chanèl
  /// yo tou pou son an pare anvan premye notifikasyon an.
  Future<void> setSound(String contactId, String soundId) async {
    await load();
    final option = ContactSoundLogic.optionById(soundId);
    if (option.id == ContactSoundLogic.defaultId) {
      _byContact.remove(contactId);
    } else {
      _byContact[contactId] = option.id;
    }
    await Vag4Prefs.instance.set(
      _prefsKey,
      _byContact.isEmpty ? null : Map<String, String>.from(_byContact),
    );
    await ensureChannels();
  }

  static const MethodChannel _previewChannel =
      MethodChannel('ken_messenger/notification_sound');

  /// Jwe preview son an touswit lè moun chwazi l nan sheet la
  /// (RingtoneManager natif, maksimòm 1,5 segond, nouvo preview
  /// a kanpe ansyen an).
  /// Silencieux pa jwe anyen. Echèk preview a pa janm bloke
  /// chwa a.
  Future<void> preview(String soundId) async {
    final uri = ContactSoundLogic.previewUriFor(soundId);
    if (uri == null) return;
    try {
      await _previewChannel.invokeMethod<bool>('play', {'uri': uri});
    } catch (error) {
      logError('contactSoundPreview', error);
    }
  }

  /// Kreye tout chanèl son yo (yon pa son, silencieux ladan l,
  /// pa defò a ladan l tou: nouvo chanèl vèsyone
  /// 'ken_messages_v2' a ak son Ken an).
  Future<void> ensureChannels() async {
    if (_channelsReady) return;
    _channelsReady = true;
    try {
      final android = _local.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      for (final option in ContactSoundLogic.options) {
        await android.createNotificationChannel(
          AndroidNotificationChannel(
            option.channelId,
            option.channelName,
            description: 'Notifications ${option.label.toLowerCase()}',
            importance: Importance.high,
            playSound: option.playSound,
            sound: option.soundUri == null
                ? null
                : UriAndroidNotificationSound(option.soundUri!),
            enableVibration: option.vibrationPattern.isNotEmpty,
            vibrationPattern: option.vibrationPattern.isEmpty
                ? null
                : Int64List.fromList(option.vibrationPattern),
          ),
        );
      }
    } catch (error) {
      _channelsReady = false;
      logError('contactSoundChannels', error);
    }
  }

  /// NotificationDetails pare pou push_service `show()` la:
  /// bon chanèl, son ak vibrasyon pou kontak sa a.
  Future<NotificationDetails> notificationDetailsFor(String contactId) async {
    await load();
    await ensureChannels();
    final option = soundFor(contactId);
    return NotificationDetails(
      android: AndroidNotificationDetails(
        option.channelId,
        option.channelName,
        importance: Importance.high,
        priority: Priority.high,
        playSound: option.playSound,
        sound: option.soundUri == null
            ? null
            : UriAndroidNotificationSound(option.soundUri!),
        enableVibration: option.vibrationPattern.isNotEmpty,
        vibrationPattern: option.vibrationPattern.isEmpty
            ? null
            : Int64List.fromList(option.vibrationPattern),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// #18 — Mòd rezo fèb
// ---------------------------------------------------------------------

/// Priyorite voye/chaje nan mòd rezo fèb la.
enum WeakNetworkPriority { high, normal, low }

/// Paramèt konpresyon selon mòd la. Valè nòmal yo = sa
/// KenVideoCompressor deja sèvi a (720p, 1,4 Mbps); valè lejè
/// yo = 480p, 700 kbps pou rezo fèb la.
class WeakCompressionParams {
  const WeakCompressionParams({
    required this.maxShortSide,
    required this.videoBitrate,
    required this.maxFrameRate,
    required this.photoMaxWidth,
    required this.photoQuality,
    required this.alreadyLightBytes,
  });

  /// Kote ki pi kout videyo a (720 nòmal, 480 lejè).
  final int maxShortSide;

  /// Debit videyo sib la an bit/s.
  final int videoBitrate;
  final int maxFrameRate;

  /// Foto: lajè maks + kalite JPEG (0-100).
  final int photoMaxWidth;
  final int photoQuality;

  /// Anba gwosè sa a, videyo a deja lejè: pa konprese.
  final int alreadyLightBytes;
}

/// Lojik pi #18 la, testab san rezo.
class WeakNetworkLogic {
  static const WeakCompressionParams normalParams = WeakCompressionParams(
    maxShortSide: 720,
    videoBitrate: 1400000,
    maxFrameRate: 30,
    photoMaxWidth: 1920,
    photoQuality: 85,
    alreadyLightBytes: 3 * 1024 * 1024,
  );

  static const WeakCompressionParams lightParams = WeakCompressionParams(
    maxShortSide: 480,
    videoBitrate: 700000,
    maxFrameRate: 24,
    photoMaxWidth: 1280,
    photoQuality: 70,
    alreadyLightBytes: 1024 * 1024,
  );

  static WeakCompressionParams paramsFor({required bool weakNetwork}) =>
      weakNetwork ? lightParams : normalParams;

  /// Priyorite pa kind mesaj: tèks + vokal an premye toujou,
  /// foto apre, videyo/dokiman an dènye.
  static WeakNetworkPriority priorityFor(String kind) {
    switch (kind) {
      case 'text':
      case 'voice':
        return WeakNetworkPriority.high;
      case 'photo':
        return WeakNetworkPriority.normal;
      default:
        return WeakNetworkPriority.low;
    }
  }

  /// Ran pou triye yon file voye/chaje (pi piti = an premye):
  /// text 0, voice 1, photo 2, video 3, document 4, lòt 5.
  static int priorityRank(String kind) {
    switch (kind) {
      case 'text':
        return 0;
      case 'voice':
        return 1;
      case 'photo':
        return 2;
      case 'video':
        return 3;
      case 'document':
        return 4;
      default:
        return 5;
    }
  }

  /// Konpare 2 kind pou `List.sort` file a.
  static int compareKinds(String a, String b) =>
      priorityRank(a).compareTo(priorityRank(b));

  /// Èske medya a chaje otomatikman?
  /// - Mòd nòmal: wi, tout bagay.
  /// - Rezo fèb: tèks/vokal wi, ti foto (≤ 300 Ko) wi,
  ///   videyo ak dokiman non (kat aperçu + bouton Charger),
  ///   gwo foto non tou.
  static bool shouldAutoDownload({
    required bool weakNetwork,
    required String kind,
    int? sizeBytes,
  }) {
    if (!weakNetwork) return true;
    switch (kind) {
      case 'text':
      case 'voice':
        return true;
      case 'photo':
        return sizeBytes != null && sizeBytes <= 300 * 1024;
      default:
        return false;
    }
  }

  /// Estimasyon gwosè videyo apre konpresyon (videyo + son AAC
  /// 128 kbps nòmal, 64 kbps lejè).
  static int estimateVideoBytes({
    required int durationMs,
    required bool weakNetwork,
  }) {
    final params = paramsFor(weakNetwork: weakNetwork);
    final audioBitrate = weakNetwork ? 64000 : 128000;
    return ((params.videoBitrate + audioBitrate) * durationMs) ~/ 8000;
  }

  /// Gwosè an fransè: « 850 Ko », « 2,4 Mo », « 1,2 Go ».
  /// Null / ≤ 0 = « Taille inconnue ».
  static String formatBytes(int? bytes) {
    if (bytes == null || bytes <= 0) return 'Taille inconnue';
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} Ko';
    String oneDecimal(double value) =>
        value.toStringAsFixed(1).replaceAll('.', ',');
    if (bytes < 1024 * 1024 * 1024) {
      return '${oneDecimal(bytes / (1024 * 1024))} Mo';
    }
    return '${oneDecimal(bytes / (1024 * 1024 * 1024))} Go';
  }
}

/// #18: switch « Réseau faible » la, sove nan prefs lokal yo.
/// Entegrasyon: chat_page/settings li [enabled] (ValueNotifier),
/// file voye a triye ak [WeakNetworkLogic.compareKinds], aperçu
/// videyo a deside ak [shouldAutoDownload], konpresyon an pran
/// [compressionParams].
class WeakNetworkService {
  WeakNetworkService._();
  static final WeakNetworkService instance = WeakNetworkService._();

  static const String _prefsKey = 'weak_network';

  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);
  bool _loaded = false;

  Future<bool> load() async {
    if (_loaded) return enabled.value;
    _loaded = true;
    final prefs = await Vag4Prefs.instance.load();
    enabled.value = prefs[_prefsKey] == true;
    return enabled.value;
  }

  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    _loaded = true;
    await Vag4Prefs.instance.set(_prefsKey, value ? true : null);
  }

  Future<bool> toggle() async {
    await setEnabled(!enabled.value);
    return enabled.value;
  }

  /// Paramèt konpresyon aktyèl yo selon switch la.
  WeakCompressionParams get compressionParams =>
      WeakNetworkLogic.paramsFor(weakNetwork: enabled.value);

  bool shouldAutoDownload(String kind, {int? sizeBytes}) =>
      WeakNetworkLogic.shouldAutoDownload(
        weakNetwork: enabled.value,
        kind: kind,
        sizeBytes: sizeBytes,
      );
}
