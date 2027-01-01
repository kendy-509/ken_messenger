import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'app_settings.dart';
import 'balon_service.dart';
import 'config.dart';
import 'contact_display.dart';
import 'game_service.dart';
import 'cached_image.dart';
import 'kat_service.dart';
import 'offline_cache.dart';
import 'push_service.dart';
import 'security_service.dart';
import 'shared_stream.dart';
import 'r2_media_service.dart';

/// Sèvis otantifikasyon reyèl Supabase: nimewo + modpas.
/// Okenn OTP, okenn demo, okenn done lokal: tout pase pa sèvè a.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  User? get currentUser => _client.auth.currentUser;
  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

  /// Notifier réactif des noms de contacts enregistrés (numéro normalisé -> nom).
  final ValueNotifier<Map<String, String>> contactNamesNotifier =
      ValueNotifier<Map<String, String>>(const {});

  /// Mizajou pwofil piblik an dirèk (foto/non): tout ekran
  /// (Akèy, statut, diskisyon) resevwa l enstantaneman.
  final ValueNotifier<Map<String, dynamic>?> profileUpdateNotifier =
      ValueNotifier<Map<String, dynamic>?>(null);
  RealtimeChannel? _profilesChannel;
  String? _profilesChannelUid;
  final StreamController<List<Map<String, dynamic>>> _contactsController =
      StreamController<List<Map<String, dynamic>>>.broadcast();

  String? _tryUserId() {
    try {
      return _client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? _cachedProfileUserId;
  Map<String, dynamic>? _cachedProfile;
  String? _cachedContactsUserId;
  bool _contactsLoaded = false;
  List<Map<String, dynamic>>? _cachedContacts;
  final Map<String, String> _cachedNamesByPhone = {};
  final Map<String, String> _cachedNamesByProfileId = {};
  Future<Map<String, String>>? _contactsLoading;
  String? _contactsLoadingUid;
  final Map<String, (DateTime, Map<String, dynamic>)> _profileByPhoneCache = {};

  /// Notifye sèlman si map la chanje vre: yon nouvo map idantik
  /// pa dwe reveye refresh Akèy la ni rebuild chat la.
  void _publishContactNames() {
    final next = Map<String, String>.unmodifiable(_cachedNamesByPhone);
    final current = contactNamesNotifier.value;
    if (current.length == next.length &&
        next.entries.every((e) => current[e.key] == e.value)) {
      return;
    }
    contactNamesNotifier.value = next;
  }

  /// Pwofil mwen an nan kach la (si l deja chaje): statut/repons
  /// pa bezwen yon requête anplis pou non/foto mwen.
  Map<String, dynamic>? get cachedMyProfile =>
      _cachedProfileUserId == _tryUserId() ? _cachedProfile : null;

  void _updateContactNameIndexes(
    String uid,
    List<Map<String, dynamic>> contacts, {
    bool cacheContacts = true,
  }) {
    _cachedContactsUserId = uid;
    _contactsLoaded = true;
    final byPhone = indexContactNamesByPhone(contacts);
    _cachedNamesByPhone
      ..clear()
      ..addAll(byPhone);
    // Endèks profileId a rebati nèt chak fwa (C22): yon kontak
    // siprime pa rete parèt ak non an. Lè ranje yo pa gen
    // profile_id (loadContactNamesByPhone), nou derive l apati
    // kontak anrichi yo ki nan kach la, filtre sou nouvo lis la.
    var byProfileId = indexContactNamesByProfileId(contacts);
    if (byProfileId.isEmpty && _cachedContacts != null) {
      byProfileId = {};
      for (final c in _cachedContacts!) {
        final phone = c['contact_phone']?.toString() ?? '';
        final pid = c['profile_id']?.toString() ?? '';
        final name = byPhone[phone] ?? byPhone[KmConfig.normalizePhone(phone)];
        if (pid.isNotEmpty && name != null && name.isNotEmpty) {
          byProfileId[pid] = name;
        }
      }
    }
    _cachedNamesByProfileId
      ..clear()
      ..addAll(byProfileId);
    if (cacheContacts) {
      _cachedContacts = contacts;
      unawaited(
        OfflineCache.instance.saveMerged(uid, {'contacts': contacts}),
      );
      if (!_contactsController.isClosed) {
        _contactsController.add(contacts);
      }
    }
    _publishContactNames();
  }

  /// Pouse lis kontak aktyèl la bay tout ekran yo + kach offline
  /// lan touswit, san tann realtime la. San sa, siprime/sove yon
  /// kontak te chanje kach memwa a sèlman: lis la pa t rafrechi
  /// si evènman realtime la pa rive, epi kontak siprime a te ka
  /// reparèt apati kach offline lan apre redemaraj.
  void _emitCachedContacts(String uid) {
    final contacts = _cachedContacts;
    if (contacts == null) return;
    unawaited(OfflineCache.instance.saveMerged(uid, {'contacts': contacts}));
    if (!_contactsController.isClosed) {
      _contactsController.add(List<Map<String, dynamic>>.from(contacts));
    }
  }

  /// Id itilizatè fo pou tès sèlman: li pèmèt foto/tès UI yo montre
  /// eta kontak ANREJISTRE a san yon kont reyèl. Li toujou null nan
  /// app la; se sèlman [debugSeedSavedContactForTest] ki mete l.
  String? _testUserId;

  /// Tès sèlman: simen yon kontak anrejistre fo nan kach la, menm jan
  /// sèvè a ta chaje l, pou ekran Pwofil kontak la montre eta
  /// anrejistre a (Modifye non an / Siprime / Siyale).
  @visibleForTesting
  void debugSeedSavedContactForTest({
    required String phone,
    required String name,
    String? profileId,
  }) {
    _testUserId = 'test-user';
    _cachedContactsUserId = 'test-user';
    _cachedNamesByPhone[phone] = name;
    final normalized = KmConfig.normalizePhone(phone);
    if (normalized.isNotEmpty) _cachedNamesByPhone[normalized] = name;
    final id = profileId?.trim() ?? '';
    if (id.isNotEmpty) _cachedNamesByProfileId[id] = name;
    _publishContactNames();
  }

  /// Tès sèlman: retire kontak fo [debugSeedSavedContactForTest] la.
  @visibleForTesting
  void debugClearSavedContactsForTest() {
    _testUserId = null;
    _cachedContactsUserId = null;
    _cachedNamesByPhone.clear();
    _cachedNamesByProfileId.clear();
    _publishContactNames();
  }

  String? savedContactNameFor({required String phone, String? profileId}) {
    final uid = _tryUserId() ?? _testUserId;
    if (uid == null || _cachedContactsUserId != uid) return null;
    final cleanPhone = phone.trim();
    final byPhone = cleanPhone.isEmpty ? null : _cachedNamesByPhone[cleanPhone];
    if (byPhone != null && byPhone.isNotEmpty) return byPhone;
    if (cleanPhone.isNotEmpty) {
      final norm = KmConfig.normalizePhone(cleanPhone);
      final byNorm = _cachedNamesByPhone[norm];
      if (byNorm != null && byNorm.isNotEmpty) return byNorm;
    }
    final id = profileId?.trim() ?? '';
    if (id.isNotEmpty) {
      final byId = _cachedNamesByProfileId[id];
      if (byId != null && byId.isNotEmpty) return byId;
    }
    return null;
  }

  /// Résout le nom à afficher depuis le cache des contacts enregistrés :
  /// - Contact enregistré : son nom enregistré.
  /// - Non enregistré : toujours son numéro (jamais son display_name public).
  String resolveCachedDisplayName({required String phone, String? profileId}) {
    return resolveContactDisplayName(
      savedContactName: savedContactNameFor(phone: phone, profileId: profileId),
      phone: phone,
    );
  }

  /// Résout le nom d'affichage depuis la base (charge `contacts` si le cache
  /// n'est pas encore prêt). Retourne toujours le numéro pour un non-enregistré.
  Future<String> resolveContactNameAsync({
    required String phone,
    String? profileId,
  }) async {
    final uid = _tryUserId();
    if (uid == null) return resolveContactDisplayName(phone: phone);
    if (_cachedContactsUserId != uid || !_contactsLoaded) {
      await loadContactNamesByPhone();
    }
    return resolveCachedDisplayName(phone: phone, profileId: profileId);
  }

  /// Charge la table `contacts` (numéro normalisé -> nom enregistré)
  /// depuis Supabase. Gad kach: si l deja chaje pou kont sa a, oswa
  /// yon chajman ap kouri, retounen kach la san requête epi san
  /// notifye — contactsStream (realtime) kenbe l ajou apre sa.
  Future<Map<String, String>> loadContactNamesByPhone({bool force = false}) {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      return Future.value(const {});
    }
    if (user == null) return Future.value(const {});
    final uid = user.id;
    if (!force && _cachedContactsUserId == uid && _contactsLoaded) {
      return Future.value(
        Map<String, String>.unmodifiable(_cachedNamesByPhone),
      );
    }
    final inFlight = _contactsLoading;
    if (inFlight != null && _contactsLoadingUid == uid) return inFlight;
    _contactsLoadingUid = uid;
    return _contactsLoading = () async {
      try {
        final rows = await _client
            .from('contacts')
            .select('contact_name, contact_phone')
            .eq('owner_id', uid)
            .timeout(const Duration(seconds: 15));
        final contacts = rows
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        // Ranje pasyèl yo pa dwe ekraze kach kontak anrichi a.
        _updateContactNameIndexes(uid, contacts, cacheContacts: false);
        return Map<String, String>.unmodifiable(_cachedNamesByPhone);
      } catch (_) {
        return _cachedContactsUserId == uid
            ? Map<String, String>.unmodifiable(_cachedNamesByPhone)
            : const <String, String>{};
      } finally {
        if (_contactsLoadingUid == uid) {
          _contactsLoading = null;
          _contactsLoadingUid = null;
        }
      }
    }();
  }

  /// Kesyon sekirite pou rekiperasyon modpas la (san OTP).
  /// Moun lan chwazi yon kesyon nan enskripsyon an, repons lan
  /// hashe sou sèvè a (SQL vag A). PWOPOZE pou Kendy konfime.
  /// Kle tradiksyon kesyon sekirite yo: se kle a ki sove sou
  /// sèvè a, tèks la parèt nan lang app la. Ansyen kont yo te
  /// sove tèks fransè a: [recoveryQuestionLabel] rekonèt li.
  static const List<String> recoveryQuestions = [
    'recoveryQ1',
    'recoveryQ2',
    'recoveryQ3',
    'recoveryQ4',
    'recoveryQ5',
    'recoveryQ6',
  ];

  static const Map<String, String> _legacyRecoveryQuestions = {
    'Quel est le nom de votre première école ?': 'recoveryQ1',
    'Dans quelle ville êtes-vous né(e) ?': 'recoveryQ2',
    'Quel est le prénom de votre mère ?': 'recoveryQ3',
    'Quel est le nom de votre meilleur ami d\'enfance ?': 'recoveryQ4',
    'Quel est votre plat préféré ?': 'recoveryQ5',
    'Quel est le nom de votre premier animal ?': 'recoveryQ6',
  };

  static String recoveryQuestionLabel(String stored) {
    final key = _legacyRecoveryQuestions[stored] ?? stored;
    return recoveryQuestions.contains(key)
        ? AppSettings.instance.t(key)
        : stored;
  }

  static const Duration _authTimeout = Duration(seconds: 20);

  Future<void> signIn({required String phone, required String password}) async {
    await _client.auth
        .signInWithPassword(
          email: KmConfig.emailFromPhone(KmConfig.normalizePhone(phone)),
          password: password,
        )
        .timeout(_authTimeout);
    // Reparasyon: si pwofil la manke (enskripsyon ki te koupe
    // nan mitan), nou kreye l an silans apati metadata kont lan.
    await ensureProfile();
  }

  Future<void> signUp({
    required String name,
    required String phone,
    required String password,
    String? recoveryQuestion,
    String? recoveryAnswer,
  }) async {
    final normalized = KmConfig.normalizePhone(phone);
    final response = await _client.auth
        .signUp(
          email: KmConfig.emailFromPhone(normalized),
          password: password,
          data: {'display_name': name.trim(), 'phone': normalized},
        )
        .timeout(_authTimeout);
    final user = response.user;
    if (user == null) {
      throw AuthException(AppSettings.instance.t('registerFailed'));
    }
    if (response.session == null) {
      // Konfimasyon email aktive sou sèvè a: pa gen sesyon, nou
      // pa ka kreye pwofil la. Mesaj klè olye erè jenerik.
      throw AuthException(
        AppSettings.instance.t('accountCreatedBlocked'),
        code: 'email_not_confirmed',
      );
    }
    // Pwofil la: trigger sèvè a kreye l nan menm tranzaksyon ak
    // kont lan (SQL vag A); upsert sa a se filet sekirite si
    // trigger a poko deplwaye. Foto, non, nimewo sèlman (pa bio).
    final profileRows = await _client
        .from('profiles')
        .upsert({
          'id': user.id,
          'display_name': name.trim(),
          'phone': normalized,
        })
        .select()
        .timeout(const Duration(seconds: 15));
    if (profileRows.isEmpty) {
      throw AuthException(AppSettings.instance.t('registerFailed'));
    }
    // Kesyon sekirite a: si l echwe (SQL poko deplwaye), kont lan
    // kreye kanmenm; moun lan ka mete l nan Profil > Mot de passe.
    final question = recoveryQuestion?.trim() ?? '';
    final answer = recoveryAnswer?.trim() ?? '';
    if (question.isNotEmpty && answer.isNotEmpty) {
      try {
        await setRecoveryQuestion(question: question, answer: answer);
      } catch (_) {}
    }
  }

  /// Verifye pwofil la egziste sou sèvè a; si l manke oswa non/
  /// nimewo a vid, repare l apati metadata kont lan. Pa janm
  /// bloke login lan: si reparasyon an echwe, pwochen login lan
  /// re-eseye.
  Future<void> ensureProfile() async {
    final user = currentUser;
    if (user == null) return;
    try {
      final rows = await _client
          .from('profiles')
          .select('id, display_name, phone')
          .eq('id', user.id)
          .limit(1)
          .timeout(const Duration(seconds: 10));
      final meta = user.userMetadata ?? const {};
      final metaName = (meta['display_name'] as String?)?.trim() ?? '';
      var metaPhone = (meta['phone'] as String?)?.trim() ?? '';
      if (metaPhone.isEmpty) {
        // Email sekrè a se chif nimewo a: +chif yo.
        final emailDigits = (user.email ?? '')
            .split('@')
            .first
            .replaceAll(RegExp(r'[^0-9]'), '');
        if (emailDigits.isNotEmpty) metaPhone = '+$emailDigits';
      }
      if (rows.isEmpty) {
        if (metaPhone.isEmpty) return;
        await _client
            .from('profiles')
            .upsert({
              'id': user.id,
              'display_name': metaName.isEmpty ? 'Ken Messenger' : metaName,
              'phone': KmConfig.normalizePhone(metaPhone),
            })
            .timeout(const Duration(seconds: 10));
        return;
      }
      final profile = Map<String, dynamic>.from(rows.first);
      final name = (profile['display_name'] as String?)?.trim() ?? '';
      final phone = (profile['phone'] as String?)?.trim() ?? '';
      final patch = <String, dynamic>{};
      if ((name.isEmpty || name == 'Ken Messenger') && metaName.isNotEmpty) {
        patch['display_name'] = metaName;
      }
      if (phone.isEmpty && metaPhone.isNotEmpty) {
        patch['phone'] = KmConfig.normalizePhone(metaPhone);
      }
      if (patch.isNotEmpty) {
        await _client
            .from('profiles')
            .update(patch)
            .eq('id', user.id)
            .timeout(const Duration(seconds: 10));
      }
    } catch (_) {
      // Reparasyon an pa bloke antre a.
    }
  }

  /// Mete/chaje kesyon sekirite rekiperasyon an (repons hashe
  /// sou sèvè a, janm an klè).
  Future<void> setRecoveryQuestion({
    required String question,
    required String answer,
  }) async {
    await _client
        .rpc(
          'set_password_recovery',
          params: {'p_question': question.trim(), 'p_answer': answer},
        )
        .timeout(const Duration(seconds: 15));
  }

  /// Kesyon sekirite kont nimewo sa a, oswa null si l pa mete
  /// kesyon / kont lan pa egziste.
  Future<String?> recoveryQuestionForPhone(String phone) async {
    final result = await _client
        .rpc(
          'get_password_recovery_question',
          params: {'p_phone': KmConfig.normalizePhone(phone)},
        )
        .timeout(const Duration(seconds: 15));
    final question = result?.toString().trim() ?? '';
    return question.isEmpty ? null : question;
  }

  /// Reyinisyalize modpas la ak repons kesyon sekirite a.
  /// Retounen true si l reyisi; false si repons lan pa bon oswa
  /// kont lan bloke tanporèman apre twòp esè.
  Future<bool> resetPasswordWithRecovery({
    required String phone,
    required String answer,
    required String newPassword,
  }) async {
    final result = await _client
        .rpc(
          'reset_password_with_recovery',
          params: {
            'p_phone': KmConfig.normalizePhone(phone),
            'p_answer': answer,
            'p_new_password': newPassword,
          },
        )
        .timeout(_authTimeout);
    return result == true;
  }

  /// Dekoneksyon lokal sèlman (sesyon revoke depi lòt aparèy):
  /// pa janm global, sinon li ta kicke nouvo aparèy la tou.
  Future<void> signOutLocal() => _signOut(localOnly: true);

  Future<void> signOut() => _signOut(localOnly: false);

  Future<void> _signOut({required bool localOnly}) async {
    // Retire token push la anvan (ak timeout: rezo pann pa dwe
    // bloke dekoneksyon an).
    try {
      await PushService.instance.unregister().timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {}
    // Dekoneksyon volontè: make lè a nan istorik sesyon an
    // (menm liy aparèy la, pa nouvo liy). SQL v2 poko kouri =
    // echèk silansye, dekoneksyon an kontinye nòmalman.
    if (!localOnly) {
      try {
        await SecurityService.instance
            .markDisconnect()
            .timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    SecurityService.instance.stopWatching();
    unawaited(SecurityService.instance.clearGateCache());
    GameService.clearAllFeeds();
    KatService.clearAllFeeds();
    BalonService.clearAllFeeds();
    _cachedProfileUserId = null;
    _cachedProfile = null;
    _cachedContactsUserId = null;
    _contactsLoaded = false;
    _cachedContacts = null;
    _cachedNamesByPhone.clear();
    _cachedNamesByProfileId.clear();
    _contactsLoading = null;
    _contactsLoadingUid = null;
    _profileByPhoneCache.clear();
    // Kanal pwofil piblik la fèmen nan dekoneksyon: ansyen kont
    // lan pa resevwa evènman ankò, okenn fwit ant kont yo.
    final profilesChannel = _profilesChannel;
    _profilesChannel = null;
    _profilesChannelUid = null;
    if (profilesChannel != null) {
      unawaited(_client.removeChannel(profilesChannel));
    }
    profileUpdateNotifier.value = null;
    _profileShared?.reset();
    _profileShared = null;
    _profileSharedUid = null;
    _contactsShared?.reset();
    _contactsShared = null;
    _contactsSharedUid = null;
    contactNamesNotifier.value = const {};
    try {
      if (localOnly) {
        await _client.auth
            .signOut(scope: SignOutScope.local)
            .timeout(const Duration(seconds: 10));
      } else {
        await _client.auth.signOut().timeout(const Duration(seconds: 10));
      }
    } catch (_) {
      // Sèvè a pa reponn: dekoneksyon lokal la fèt kanmenm,
      // sesyon an efase sou telefòn lan.
      try {
        await _client.auth.signOut(scope: SignOutScope.local);
      } catch (_) {}
    }
  }

  SharedStream<Map<String, dynamic>?>? _profileShared;
  String? _profileSharedUid;

  /// Pwofil an tan reyèl depi sèvè a (realtime, san reta).
  /// Yon sèl abònman pataje (sèk statut + tab Profil): kreye l nan
  /// build() pa janm re-lanse yon SELECT ni yon channel ankò.
  /// Kach la parèt anvan, apre kouran sèvè a mete l ajou.

  /// Demaraj enstantane: pwofil la (non, nimewo, foto) soti nan
  /// kach senkronize a anvan premye ekran an, foto a prechaje
  /// depi disk la. Sèvè a rete verite a: stream lan ranplase l.
  /// Demare kanal pwofil piblik la depi sesyon an aktif (pa
  /// tann paj Kontak la): chanjman foto/non nenpòt moun rive
  /// enstantaneman sou tout ekran yo.
  void startProfilesRealtime() {
    final uid = _tryUserId();
    if (uid != null) _ensureProfilesRealtime(uid);
  }

  Future<void> preloadProfile() async {
    final uid = _tryUserId();
    if (uid == null) return;
    _ensureProfilesRealtime(uid);
    try {
      final data = await OfflineCache.instance.load(uid);
      final profile = data?['my_profile'];
      final profileId = profile is Map ? profile['id']?.toString() : null;
      if (profile is Map && (profileId == null || profileId == uid)) {
        _cachedProfileUserId = uid;
        _cachedProfile = Map<String, dynamic>.from(profile);
        final photo = _cachedProfile?['photo_url']?.toString();
        if (photo != null && photo.isNotEmpty) {
          await CachedImageCache.warmDecoded(photo);
        }
      }
      // Kontak anrejistre yo soti nan kach la tou: offline,
      // non/foto yo rete, okenn « Ajouter le contact » fo.
      final savedContacts = data?['contacts'];
      if (savedContacts is List && savedContacts.isNotEmpty) {
        final contacts = [
          for (final r in savedContacts)
            if (r is Map) Map<String, dynamic>.from(r),
        ];
        if (contacts.isNotEmpty) {
          _updateContactNameIndexes(uid, contacts);
          for (final c in contacts) {
            unawaited(CachedImageCache.warmDecoded(c['photo_url']?.toString()));
          }
        }
      }
    } catch (_) {}
  }

  /// Yon repons sèvè ki retounen san foto/non (vid, pasyèl,
  /// oswa foto a poko senkronize) pa janm efase foto/non konnen
  /// an nan kach la: foto pwofil la rete parèt, li pa vin « K ».
  Map<String, dynamic> _mergeKnownProfile(
    String uid,
    Map<String, dynamic> incoming,
  ) =>
      kenMergeProfileKeepKnown(
          _cachedProfileUserId == uid ? _cachedProfile : null, incoming);

  void _persistProfile(String uid, Map<String, dynamic> profile) {
    unawaited(
      OfflineCache.instance.saveMerged(uid, {'my_profile': profile}),
    );
    final photo = profile['photo_url']?.toString();
    if (photo != null && photo.isNotEmpty) {
      CachedImageCache.warm(photo, permanent: true);
    }
    // Foto triptych yo permanent tou: carousel pwòp pwofil la
    // parèt offline, san re-telechaje.
    final triptych = profile['triptych_urls'];
    if (triptych is List) {
      for (final url in triptych) {
        final u = url?.toString();
        if (u != null && u.isNotEmpty) {
          CachedImageCache.warm(u, permanent: true);
        }
      }
    }
  }

  /// Optimis konplè A: yon modifikasyon pwofil ki fenk antre
  /// nan file a parèt touswit nan pwòp Profil la (stream +
  /// notifier + kach disk ansanm, menm modèl ak uploadAvatar),
  /// menm offline. Eko realtime sèvè a konfime l apre san flash
  /// ni retou ansyen. Motè kach/realtime la pa touche.
  void applyOptimisticProfile(Map<String, dynamic> values) {
    final uid = _tryUserId();
    if (uid == null || values.isEmpty) return;
    if (_cachedProfileUserId != uid || _cachedProfile == null) return;
    _cachedProfile = {..._cachedProfile!, ...values};
    _persistProfile(uid, _cachedProfile!);
    _profileShared?.push(_cachedProfile);
    profileUpdateNotifier.value = Map<String, dynamic>.from(_cachedProfile!);
  }

  /// Refi pwouve apre optimis la: remete vrè pwofil anvan an
  /// (chip la / bag la retounen sou vrè valè sèvè a, pa fo eta).
  void revertOptimisticProfile(Map<String, dynamic>? previous) {
    final uid = _tryUserId();
    if (uid == null || previous == null) return;
    if (previous['id']?.toString() != uid) return;
    _cachedProfileUserId = uid;
    _cachedProfile = Map<String, dynamic>.from(previous);
    _persistProfile(uid, _cachedProfile!);
    _profileShared?.push(_cachedProfile);
    profileUpdateNotifier.value = Map<String, dynamic>.from(_cachedProfile!);
  }

  Stream<Map<String, dynamic>?> myProfileStream() {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      return Stream.value(null);
    }
    if (user == null) return Stream.value(null);
    final uid = user.id;
    if (_profileShared == null || _profileSharedUid != uid) {
      _profileShared?.reset();
      _profileSharedUid = uid;
      _profileShared = SharedStream<Map<String, dynamic>?>(() async* {
        // Kach disk la ANVAN sèvè a: si preload demaraj la poko
        // fini (gwo fichye kach), nou tann li isit la olye nou
        // montre lèt « K » a pandan requête sèvè a ap tann
        // timeout offline (15 segond).
        if (_cachedProfileUserId != uid || _cachedProfile == null) {
          await preloadProfile();
        }
        if (_cachedProfileUserId == uid && _cachedProfile != null) {
          yield _cachedProfile;
        }
        // Yon emisyon vid/erè stream lan pa janm efase pwofil
        // konnen an (foto a pa vin lèt « K » an silans): requête
        // dirèk an premye, stream realtime la apre, kach la rete.
        try {
          final rows = await _client
              .from('profiles')
              .select()
              .eq('id', uid)
              .limit(1)
              .timeout(const Duration(seconds: 15));
          if (rows.isNotEmpty) {
            final profile = _mergeKnownProfile(
              uid,
              Map<String, dynamic>.from(rows.first),
            );
            _cachedProfileUserId = uid;
            _cachedProfile = profile;
            _persistProfile(uid, profile);
            yield profile;
          }
        } catch (_) {
          if (_cachedProfileUserId == uid && _cachedProfile != null) {
            yield _cachedProfile;
          }
        }
        try {
          yield* _client
              .from('profiles')
              .stream(primaryKey: ['id'])
              .eq('id', uid)
              .map((rows) {
                if (rows.isEmpty) {
                  return _cachedProfileUserId == uid
                      ? _cachedProfile
                      : null;
                }
                final profile = _mergeKnownProfile(uid, rows.first);
                _cachedProfileUserId = uid;
                _cachedProfile = profile;
                _persistProfile(uid, profile);
                return profile;
              });
        } catch (_) {
          if (_cachedProfileUserId == uid && _cachedProfile != null) {
            yield _cachedProfile;
          }
        }
      });
    }
    return _profileShared!.stream;
  }

  /// Chanje non an sou sèvè a.
  Future<void> updateName(String name) async {
    final user = currentUser;
    if (user == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final rows = await _client
        .from('profiles')
        .update({'display_name': name.trim()})
        .eq('id', user.id)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('profileNotFound'));
    // Pouse pwofil sèvè a san kondisyon, menm si kach la te vid.
    _cachedProfileUserId = user.id;
    _cachedProfile = Map<String, dynamic>.from(rows.first);
    _persistProfile(user.id, _cachedProfile!);
    _profileShared?.push(_cachedProfile);
    profileUpdateNotifier.value = Map<String, dynamic>.from(_cachedProfile!);
  }

  /// Monte nouvo foto pwofil la sou sèvè a (bucket avatars).
  Future<void> uploadAvatar(List<int> bytes, String extension) async {
    final user = currentUser;
    if (user == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final path = '${user.id}/avatar.$extension';
    final url = await R2MediaService.instance.uploadBytes(
      kind: 'avatar',
      key: 'avatar/$path',
      bytes: bytes,
      contentType: R2MediaService.contentTypeForExtension(extension),
      timeout: const Duration(seconds: 60),
    );
    final photoUrl = '$url?v=${DateTime.now().millisecondsSinceEpoch}';
    final rows = await _client
        .from('profiles')
        .update({'photo_url': photoUrl})
        .eq('id', user.id)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('profileNotFound'));
    // Mèt kont lan wè nouvo foto a menm moman an: bytes yo deja
    // nan men nou, ekri yo nan kach la san tann telechajman.
    await CachedImageCache.storeBytes(photoUrl, bytes, permanent: true);
    _cachedProfileUserId = user.id;
    _cachedProfile = Map<String, dynamic>.from(rows.first);
    _persistProfile(user.id, _cachedProfile!);
    _profileShared?.push(_cachedProfile);
    profileUpdateNotifier.value = Map<String, dynamic>.from(_cachedProfile!);
  }

  /// Chanje modpas la sou sèvè a.
  Future<void> changePassword(String password) => _client.auth
      .updateUser(UserAttributes(password: password))
      .timeout(const Duration(seconds: 15));

  /// Paramèt (lang, tèm, notifikasyon) sou sèvè a, nan metadata kont lan.
  Map<String, dynamic> get settings {
    try {
      return Map<String, dynamic>.from(currentUser?.userMetadata ?? {});
    } catch (_) {
      return {};
    }
  }

  Future<void> _settingsQueue = Future<void>.value();

  /// Ekriti paramèt yo an seri: de chanjman rapid pa efase youn lòt
  /// (chak ekriti li metadata aktyèl la apre presedan an fini).
  Future<void> saveSettings(Map<String, dynamic> values) {
    final run = _settingsQueue.then((_) async {
      final merged = {...settings, ...values};
      await _client.auth
          .updateUser(UserAttributes(data: merged))
          .timeout(const Duration(seconds: 15));
    });
    _settingsQueue = run.catchError((_) {});
    return run;
  }

  /// Pwen 8: vi prive a sove sou sèvè a (metadata kont lan +
  /// kolòn profiles yo pa RPC a, pou lòt moun yo wè règ la).
  Future<void> savePrivacy(Map<String, dynamic> values) async {
    await saveSettings(values);
    try {
      await _client.rpc('set_privacy_settings', params: {
        'p_hide_online': settings['privacy_hide_online'] == true,
        'p_hide_last_seen': settings['privacy_hide_last_seen'] == true,
        'p_read_receipts': settings['privacy_read_receipts'] != false,
        'p_photo_visibility':
            settings['privacy_photo']?.toString() ?? 'everyone',
      }).timeout(const Duration(seconds: 15));
    } catch (_) {
      // SQL poko kouri: metadata a rete sous la pou kliyan an.
    }
  }

  /// Chèche yon kont Ken Messenger pa nimewo, sou sèvè a.
  /// Kach kout (5 minit) pa nimewo: ouvèti chat/dialer repete yo
  /// pa re-requête menm pwofil la; foto/non an rafrechi apre delè a.
  Future<Map<String, dynamic>?> findProfileByPhone(String phone) async {
    final normalized = KmConfig.normalizePhone(phone);
    final cached = _profileByPhoneCache[normalized];
    if (cached != null &&
        DateTime.now().difference(cached.$1) < const Duration(minutes: 5)) {
      return Map<String, dynamic>.from(cached.$2);
    }
    final rows = await _client
        .from('profiles')
        .select()
        .eq('phone', normalized)
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) return null;
    final profile = Map<String, dynamic>.from(rows.first);
    _profileByPhoneCache[normalized] = (DateTime.now(), profile);
    return Map<String, dynamic>.from(profile);
  }

  /// Pwofil piblik yon moun pa id li (QR prive a): sèlman id,
  /// non, foto ak règ « kache an liy » la. Nimewo telefòn lan
  /// pa janm mande ni retounen isit la. Null = kont lan pa
  /// egziste; erè rezo/sèvè a monte bay moun k ap rele a.
  Future<Map<String, dynamic>?> findPublicProfileById(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) return null;
    List<Map<String, dynamic>> rows;
    try {
      rows = await _client
          .from('profiles')
          .select(
            'id, display_name, photo_url, privacy_hide_online, '
            'bio, aura_id, triptych_urls, birthday_day, birthday_month',
          )
          .eq('id', id)
          .limit(1)
          .timeout(const Duration(seconds: 15));
    } catch (_) {
      // Kolòn privacy_hide_online lan ka poko egziste si SQL vi
      // prive a poko kouri: nou re-eseye san li olye nou di
      // pwofil la pa egziste. Si se rezo a ki tonbe, dezyèm
      // requête la ap echwe tou epi erè a monte.
      try {
        rows = await _client
            .from('profiles')
            .select('id, display_name, photo_url, privacy_hide_online')
            .eq('id', id)
            .limit(1)
            .timeout(const Duration(seconds: 15));
      } catch (_) {
        rows = await _client
            .from('profiles')
            .select('id, display_name, photo_url')
            .eq('id', id)
            .limit(1)
            .timeout(const Duration(seconds: 15));
      }
    }
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  /// Kontak sove yo, an tan reyèl depi sèvè a (tab contacts).
  /// Chak kontak anrichi ak foto pwofil la si nimewo a gen kont.
  SharedStream<List<Map<String, dynamic>>>? _contactsShared;
  String? _contactsSharedUid;

  /// Yon sèl abònman kontak pataje (Akèy + paj Kontak + maske
  /// statut): kreye l nan build() pa re-lanse SELECT/channel ankò.
  Stream<List<Map<String, dynamic>>> contactsStream() {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      return Stream.value(_cachedContacts ?? const []);
    }
    if (user == null) return Stream.value(_cachedContacts ?? const []);
    final uid = user.id;
    _ensureProfilesRealtime(uid);
    if (_contactsShared == null || _contactsSharedUid != uid) {
      _contactsShared?.reset();
      _contactsSharedUid = uid;
      _contactsShared = SharedStream<List<Map<String, dynamic>>>(
        _contactsStreamSource,
      );
    }
    // Kach la an premye, apre stream sèvè a + mizajou pwofil
    // piblik an dirèk yo (foto a chanje enstantaneman).
    return Stream.multi((multi) {
      if (_cachedContactsUserId == uid && _cachedContacts != null) {
        multi.add(_cachedContacts!);
      }
      final sub1 = _contactsShared!.stream.listen(
        (v) { if (!multi.isClosed) multi.add(v); },
        onError: (Object e, StackTrace s) {
          // Offline: kach la rete, okenn lis vid fo.
          if (!multi.isClosed && _cachedContacts != null) {
            multi.add(_cachedContacts!);
          }
        },
      );
      final sub2 = _contactsController.stream.listen(
        (v) { if (!multi.isClosed) multi.add(v); },
      );
      multi.onCancel = () async {
        await sub1.cancel();
        await sub2.cancel();
      };
    }, isBroadcast: true);
  }

  /// Kanal pwofil piblik la: nenpòt moun chanje foto/non li,
  /// tout lòt moun wè l enstantaneman (kontak + notifier).
  void _ensureProfilesRealtime(String uid) {
    if (_profilesChannel != null && _profilesChannelUid == uid) return;
    final old = _profilesChannel;
    if (old != null) unawaited(_client.removeChannel(old));
    _profilesChannelUid = uid;
    final channel = _client.channel('ken-profiles-public-$uid');
    _profilesChannel = channel;
    channel.onPostgresChanges(
      event: PostgresChangeEvent.update,
      schema: 'public',
      table: 'profiles',
      callback: (payload) {
        final row = Map<String, dynamic>.from(payload.newRecord);
        if (row.isEmpty) return;
        profileUpdateNotifier.value = row;
        // Kach pa nimewo a (5 minit) pa janm kenbe ansyen
        // foto/non an: mizajou realtime la ranplase l touswit.
        final rowPhone = row['phone']?.toString();
        if (rowPhone != null && rowPhone.isNotEmpty) {
          _profileByPhoneCache[KmConfig.normalizePhone(rowPhone)] =
              (DateTime.now(), Map<String, dynamic>.from(row));
        }
        final photo = row['photo_url']?.toString();
        if (photo != null && photo.isNotEmpty) {
          CachedImageCache.warm(photo, permanent: true);
        }
        if (_cachedContactsUserId == uid && _cachedContacts != null) {
          final next = applyProfilePhotoToContacts(_cachedContacts!, row);
          _updateContactNameIndexes(uid, next);
        }
        if (row['id']?.toString() == uid) {
          _cachedProfileUserId = uid;
          _cachedProfile = {...?_cachedProfile, ...row};
          _persistProfile(uid, _cachedProfile!);
          _profileShared?.push(_cachedProfile);
        }
      },
    );
    channel.subscribe();
  }

  Stream<List<Map<String, dynamic>>> _contactsStreamSource() async* {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      yield _cachedContacts ?? const [];
      return;
    }
    if (user == null) {
      yield _cachedContacts ?? const [];
      return;
    }
    final uid = user.id;
    if (_cachedContactsUserId == uid && _cachedContacts != null) {
      yield _cachedContacts!;
    }
    yield* _client
        .from('contacts')
        .stream(primaryKey: ['id'])
        .eq('owner_id', uid)
        .order('contact_name')
        .asyncMap((rows) async {
          var contacts = rows.map(Map<String, dynamic>.from).toList();
          // Repons vid offline pa efase kontak konnen yo.
          if (contacts.isEmpty &&
              _cachedContactsUserId == uid &&
              (_cachedContacts?.isNotEmpty ?? false)) {
            return _cachedContacts!;
          }
          if (contacts.isEmpty) {
            _updateContactNameIndexes(uid, const []);
            return contacts;
          }
          try {
            final phones = contacts
                .map((c) => c['contact_phone'] as String)
                .toList();
            final profiles = await _client
                .from('profiles')
                .select('id, phone, photo_url')
                .inFilter('phone', phones)
                .timeout(const Duration(seconds: 6));
            final byPhone = {for (final p in profiles) p['phone'] as String: p};
            unawaited(AdminService.instance.loadAdminIds());
            final adminIds = AdminService.instance.adminIdsNotifier.value;
            for (final c in contacts) {
              final p = byPhone[c['contact_phone']];
              if (p != null) {
                c['profile_id'] = p['id'];
                c['photo_url'] = p['photo_url'];
                c['is_admin'] = adminIds.contains(p['id'].toString());
              }
            }
          } catch (_) {
            // Offline: foto konnen yo rete apati kach la.
            final known = {
              for (final c in _cachedContacts ?? const <Map<String, dynamic>>[])
                c['contact_phone']?.toString(): c,
            };
            contacts = [
              for (final c in contacts)
                {
                  ...?known[c['contact_phone']?.toString()],
                  ...c,
                  if (known[c['contact_phone']?.toString()]?['photo_url'] !=
                      null)
                    'photo_url':
                        known[c['contact_phone']?.toString()]!['photo_url'],
                  if (known[c['contact_phone']?.toString()]?['profile_id'] !=
                      null)
                    'profile_id':
                        known[c['contact_phone']?.toString()]!['profile_id'],
                },
            ];
          }
          _updateContactNameIndexes(uid, contacts);
          return contacts;
        })
        .handleError((Object _) {
          // Erè stream offline: kach la rete sous afichaj la.
        });
  }

  /// Sove yon kontak sou sèvè a (non + nimewo konplè), san doublon.
  Future<void> saveContact({
    required String name,
    required String phone,
  }) async {
    final user = currentUser;
    if (user == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final cleanName = name.trim();
    final normalizedPhone = KmConfig.normalizePhone(phone);
    final myPhone = KmConfig.normalizePhone(
      (settings['phone']?.toString()) ?? '',
    );
    if (normalizedPhone.isEmpty ||
        (myPhone.isNotEmpty && normalizedPhone == myPhone)) {
      throw const AuthException('ownNumber');
    }
    final rows = await _client
        .from('contacts')
        .upsert({
          'owner_id': user.id,
          'contact_name': cleanName,
          'contact_phone': normalizedPhone,
        }, onConflict: 'owner_id,contact_phone')
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) throw StateError(AppSettings.instance.t('contactNotSaved'));
    // Met à jour immédiatement les index en mémoire pour répercussion instantanée.
    _cachedContactsUserId = user.id;
    _contactsLoaded = true;
    _cachedNamesByPhone[normalizedPhone] = cleanName;
    if (_cachedContacts != null) {
      final updated = List<Map<String, dynamic>>.from(_cachedContacts!);
      final idx = updated.indexWhere(
        (c) => c['contact_phone']?.toString() == normalizedPhone,
      );
      if (idx >= 0) {
        updated[idx] = {...updated[idx], 'contact_name': cleanName};
        final pid = updated[idx]['profile_id']?.toString();
        if (pid != null && pid.isNotEmpty) {
          _cachedNamesByProfileId[pid] = cleanName;
        }
      } else {
        updated.add({
          'owner_id': user.id,
          'contact_name': cleanName,
          'contact_phone': normalizedPhone,
        });
      }
      updated.sort(
        (a, b) => ((a['contact_name'] as String?) ?? '')
            .toLowerCase()
            .compareTo(((b['contact_name'] as String?) ?? '').toLowerCase()),
      );
      _cachedContacts = updated;
    } else {
      _cachedContacts = [
        {
          'owner_id': user.id,
          'contact_name': cleanName,
          'contact_phone': normalizedPhone,
        },
      ];
    }
    _publishContactNames();
    _emitCachedContacts(user.id);
  }

  /// Siprime yon kontak anrejistre sou sèvè a (lis kontak yo / pwofil la).
  /// Diskisyon an rete; sèlman non anrejistre a disparèt, nimewo a reparèt.
  Future<void> deleteContact({required String phone}) async {
    final user = currentUser;
    if (user == null) throw AuthException(AppSettings.instance.t('notSignedIn'));
    final normalizedPhone = KmConfig.normalizePhone(phone);
    // Nimewo ki sove a ka gen yon lòt fòma (san +, 8 chif...):
    // efase ak tout varyant yo, sinon okenn liy pa efase epi
    // app la te bay « Suppression refusée par le serveur ».
    final variants = contactPhoneVariants(phone);
    final rows = await _client
        .from('contacts')
        .delete()
        .eq('owner_id', user.id)
        .inFilter('contact_phone', variants)
        .select()
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) {
      // Si kontak la deja pa sou sèvè a (kach ansyen), se pa yon
      // erè: netwaye kach la epi fini. Si l toujou la men
      // efasman an pa pase, se vrè refi sèvè a.
      final existing = await _client
          .from('contacts')
          .select('contact_phone')
          .eq('owner_id', user.id)
          .inFilter('contact_phone', variants)
          .timeout(const Duration(seconds: 15));
      if (existing.isNotEmpty) {
        throw StateError(AppSettings.instance.t('deleteRefused'));
      }
    }
    for (final variant in variants) {
      _cachedNamesByPhone.remove(variant);
    }
    _cachedNamesByPhone.remove(normalizedPhone);
    for (final c in _cachedContacts ?? const <Map<String, dynamic>>[]) {
      if (variants.contains(c['contact_phone']?.toString())) {
        final pid = c['profile_id']?.toString();
        if (pid != null && pid.isNotEmpty) _cachedNamesByProfileId.remove(pid);
      }
    }
    _cachedContacts = (_cachedContacts ?? const <Map<String, dynamic>>[])
        .where((c) => !variants.contains(c['contact_phone']?.toString()))
        .toList();
    _publishContactNames();
    // Lis la dwe disparèt touswit sou ekran an, san tann
    // realtime la, epi kach offline lan pa dwe resisite l.
    _emitCachedContacts(user.id);
  }

  /// Chèche moun ki nimewo yo kòmanse ak sa moun lan konpoze a,
  /// dirèkteman sou sèvè a (vrè nimewo yo sèlman).
  Future<List<Map<String, dynamic>>> searchProfilesByPrefix(
    String composed,
  ) async {
    final digits = composed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 3) return const [];
    final patterns = <String>{'+$digits%'};
    if (!digits.startsWith('509')) patterns.add('+509$digits%');
    final found = <String, Map<String, dynamic>>{};
    for (final pattern in patterns) {
      final rows = await _client
          .from('profiles')
          .select('id, phone, photo_url')
          .ilike('phone', pattern)
          .order('phone')
          .limit(20)
          .timeout(const Duration(seconds: 15));
      for (final row in rows) {
        final profile = Map<String, dynamic>.from(row);
        found[profile['phone'] as String] = profile;
      }
    }
    final myPhone = settings['phone'] as String?;
    found.remove(myPhone);
    final list = found.values.toList()
      ..sort(
        (a, b) => ((a['phone'] as String?) ?? '').compareTo(
          (b['phone'] as String?) ?? '',
        ),
      );
    return list;
  }

  static String friendlyError(Object error) {
    if (error is TimeoutException || error is AuthRetryableFetchException) {
      return AppSettings.instance.t('noConnection');
    }
    if (error is AuthException) {
      final code = error.code ?? '';
      if (code == 'invalid_credentials' ||
          error.message.toLowerCase().contains('invalid login credentials')) {
        return AppSettings.instance.t('wrongCredentials');
      }
      if (code == 'user_already_exists' ||
          code == 'email_exists' ||
          error.message.toLowerCase().contains('already registered') ||
          error.message.toLowerCase().contains('already exists')) {
        return AppSettings.instance.t('numberAlreadyAccount');
      }
      if (code == 'weak_password') {
        return AppSettings.instance.t('passwordTooShort6');
      }
      if (code == 'over_request_rate_limit' ||
          code == 'over_email_send_rate_limit' ||
          error.statusCode == '429') {
        return AppSettings.instance.t('tooManyAttempts');
      }
      if (code == 'email_not_confirmed') {
        return AppSettings.instance.t('signInBlocked');
      }
      if (code == 'user_banned') {
        return AppSettings.instance.t('accountBlockedSupport');
      }
    }
    final message = error.toString().toLowerCase();
    // Rezo an premye: yon erè rezo ka gen mo "password" ladan l
    // san se pa modpas la ki pwoblèm lan.
    if (message.contains('failed host lookup') ||
        message.contains('socketexception') ||
        message.contains('socket') ||
        message.contains('network') ||
        message.contains('connection closed') ||
        message.contains('connection refused') ||
        message.contains('connection reset') ||
        message.contains('clientexception') ||
        message.contains('handshake') ||
        message.contains('timed out') ||
        message.contains('timeout')) {
      return AppSettings.instance.t('noInternetRetry');
    }
    if (message.contains('invalid login credentials')) {
      return AppSettings.instance.t('wrongCredentials');
    }
    if (message.contains('already registered') ||
        message.contains('already exists')) {
      return AppSettings.instance.t('numberAlreadyAccount');
    }
    if (message.contains('weak password') ||
        message.contains('password should be') ||
        message.contains('password is too short')) {
      return AppSettings.instance.t('passwordTooShort6');
    }
    if (message.contains('rate limit') || message.contains('too many')) {
      return AppSettings.instance.t('tooManyAttempts');
    }
    return AppSettings.instance.t('error');
  }
}
