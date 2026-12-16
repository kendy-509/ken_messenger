import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_service.dart';
import 'config.dart';
import 'contact_display.dart';
import 'push_service.dart';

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

  void _updateContactNameIndexes(
    String uid,
    List<Map<String, dynamic>> contacts,
  ) {
    _cachedContactsUserId = uid;
    _contactsLoaded = true;
    _cachedContacts = contacts;
    _cachedNamesByPhone
      ..clear()
      ..addAll(indexContactNamesByPhone(contacts));
    _cachedNamesByProfileId
      ..clear()
      ..addAll(indexContactNamesByProfileId(contacts));
    contactNamesNotifier.value = Map<String, String>.unmodifiable(
      _cachedNamesByPhone,
    );
  }

  String? savedContactNameFor({
    required String phone,
    String? profileId,
  }) {
    final uid = _tryUserId();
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
  String resolveCachedDisplayName({
    required String phone,
    String? profileId,
  }) {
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

  /// Charge la table `contacts` (numéro normalisé -> nom enregistré) depuis Supabase.
  Future<Map<String, String>> loadContactNamesByPhone() async {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      return const {};
    }
    if (user == null) return const {};
    try {
      final rows = await _client
          .from('contacts')
          .select('contact_name, contact_phone')
          .eq('owner_id', user.id);
      final map = indexContactNamesByPhone(
        rows.map((e) => Map<String, dynamic>.from(e as Map)),
      );
      _cachedContactsUserId = user.id;
      _contactsLoaded = true;
      _cachedNamesByPhone
        ..clear()
        ..addAll(map);
      contactNamesNotifier.value = Map<String, String>.unmodifiable(map);
      return map;
    } catch (_) {
      return _cachedContactsUserId == user.id
          ? Map<String, String>.unmodifiable(_cachedNamesByPhone)
          : const {};
    }
  }

  Future<void> signIn({required String phone, required String password}) async {
    await _client.auth.signInWithPassword(
      email: KmConfig.emailFromPhone(KmConfig.normalizePhone(phone)),
      password: password,
    );
  }

  Future<void> signUp({
    required String name,
    required String phone,
    required String password,
  }) async {
    final normalized = KmConfig.normalizePhone(phone);
    final response = await _client.auth.signUp(
      email: KmConfig.emailFromPhone(normalized),
      password: password,
      data: {'display_name': name.trim(), 'phone': normalized},
    );
    final user = response.user;
    if (user == null) {
      throw const AuthException('Inscription impossible. Réessayez.');
    }
    // Pwofil la sou sèvè a: foto, non, nimewo sèlman (pa gen bio).
    await _client.from('profiles').upsert({
      'id': user.id,
      'display_name': name.trim(),
      'phone': normalized,
    });
  }

  Future<void> signOut() async {
    await PushService.instance.unregister();
    _cachedProfileUserId = null;
    _cachedProfile = null;
    _cachedContactsUserId = null;
    _contactsLoaded = false;
    _cachedContacts = null;
    _cachedNamesByPhone.clear();
    _cachedNamesByProfileId.clear();
    contactNamesNotifier.value = const {};
    await _client.auth.signOut();
  }

  /// Pwofil an tan reyèl depi sèvè a (realtime, san reta).
  /// Kach la parèt anvan, apre kouran sèvè a mete l ajou.
  Stream<Map<String, dynamic>?> myProfileStream() async* {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      yield null;
      return;
    }
    if (user == null) {
      yield null;
      return;
    }
    final uid = user.id;
    if (_cachedProfileUserId == uid && _cachedProfile != null) {
      yield _cachedProfile;
    }
    yield* _client
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', uid)
        .map((rows) {
          final profile = rows.isEmpty ? null : rows.first;
          if (profile != null) {
            _cachedProfileUserId = uid;
            _cachedProfile = profile;
          }
          return profile;
        });
  }

  /// Chanje non an sou sèvè a.
  Future<void> updateName(String name) async {
    final user = currentUser;
    if (user == null) return;
    await _client
        .from('profiles')
        .update({'display_name': name.trim()}).eq('id', user.id);
  }

  /// Monte nouvo foto pwofil la sou sèvè a (bucket avatars).
  Future<void> uploadAvatar(List<int> bytes, String extension) async {
    final user = currentUser;
    if (user == null) return;
    final path = '${user.id}/avatar.$extension';
    await _client.storage.from('avatars').uploadBinary(
          path,
          Uint8List.fromList(bytes),
          fileOptions: const FileOptions(upsert: true),
        );
    final url = _client.storage.from('avatars').getPublicUrl(path);
    await _client.from('profiles').update({
      'photo_url': '$url?v=${DateTime.now().millisecondsSinceEpoch}'
    }).eq('id', user.id);
  }

  /// Chanje modpas la sou sèvè a.
  Future<void> changePassword(String password) =>
      _client.auth.updateUser(UserAttributes(password: password));

  /// Paramèt (lang, tèm, notifikasyon) sou sèvè a, nan metadata kont lan.
  Map<String, dynamic> get settings {
    try {
      return Map<String, dynamic>.from(currentUser?.userMetadata ?? {});
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSettings(Map<String, dynamic> values) async {
    final merged = {...settings, ...values};
    await _client.auth.updateUser(UserAttributes(data: merged));
  }

  /// Chèche yon kont Ken Messenger pa nimewo, sou sèvè a.
  Future<Map<String, dynamic>?> findProfileByPhone(String phone) async {
    final normalized = KmConfig.normalizePhone(phone);
    final rows = await _client
        .from('profiles')
        .select()
        .eq('phone', normalized)
        .limit(1);
    if (rows.isEmpty) return null;
    return Map<String, dynamic>.from(rows.first);
  }

  /// Kontak sove yo, an tan reyèl depi sèvè a (tab contacts).
  /// Chak kontak anrichi ak foto pwofil la si nimewo a gen kont.
  Stream<List<Map<String, dynamic>>> contactsStream() async* {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      yield const [];
      return;
    }
    if (user == null) {
      yield const [];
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
          final contacts = rows.map(Map<String, dynamic>.from).toList();
          if (contacts.isEmpty) {
            _updateContactNameIndexes(uid, const []);
            return contacts;
          }
          try {
            final phones =
                contacts.map((c) => c['contact_phone'] as String).toList();
            final profiles = await _client
                .from('profiles')
                .select('id, phone, photo_url')
                .inFilter('phone', phones);
            final byPhone = {
              for (final p in profiles) p['phone'] as String: p,
            };
            final adminIds = await AdminService.instance.loadAdminIds();
            for (final c in contacts) {
              final p = byPhone[c['contact_phone']];
              if (p != null) {
                c['profile_id'] = p['id'];
                c['photo_url'] = p['photo_url'];
                c['is_admin'] = adminIds.contains(p['id'].toString());
              }
            }
          } catch (_) {
            // Foto a pa bloke lis la.
          }
          _updateContactNameIndexes(uid, contacts);
          return contacts;
        });
  }

  /// Sove yon kontak sou sèvè a (non + nimewo konplè), san doublon.
  Future<void> saveContact({
    required String name,
    required String phone,
  }) async {
    final user = currentUser;
    if (user == null) throw const AuthException('Non connecté.');
    final cleanName = name.trim();
    final normalizedPhone = KmConfig.normalizePhone(phone);
    await _client.from('contacts').upsert(
      {
        'owner_id': user.id,
        'contact_name': cleanName,
        'contact_phone': normalizedPhone,
      },
      onConflict: 'owner_id,contact_phone',
    );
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
      updated.sort((a, b) => ((a['contact_name'] as String?) ?? '')
          .toLowerCase()
          .compareTo(((b['contact_name'] as String?) ?? '').toLowerCase()));
      _cachedContacts = updated;
    }
    contactNamesNotifier.value = Map<String, String>.unmodifiable(
      _cachedNamesByPhone,
    );
  }

  /// Siprime yon kontak anrejistre sou sèvè a (lis kontak yo / pwofil la).
  /// Diskisyon an rete; sèlman non anrejistre a disparèt, nimewo a reparèt.
  Future<void> deleteContact({required String phone}) async {
    final user = currentUser;
    if (user == null) throw const AuthException('Non connecté.');
    final normalizedPhone = KmConfig.normalizePhone(phone);
    await _client
        .from('contacts')
        .delete()
        .eq('owner_id', user.id)
        .eq('contact_phone', normalizedPhone);
    _cachedNamesByPhone.remove(normalizedPhone);
    for (final c in _cachedContacts ?? const <Map<String, dynamic>>[]) {
      if (c['contact_phone']?.toString() == normalizedPhone) {
        final pid = c['profile_id']?.toString();
        if (pid != null && pid.isNotEmpty) _cachedNamesByProfileId.remove(pid);
      }
    }
    if (_cachedContacts != null) {
      _cachedContacts = _cachedContacts!
          .where((c) => c['contact_phone']?.toString() != normalizedPhone)
          .toList();
    }
    contactNamesNotifier.value = Map<String, String>.unmodifiable(
      _cachedNamesByPhone,
    );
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
          .limit(20);
      for (final row in rows) {
        final profile = Map<String, dynamic>.from(row);
        found[profile['phone'] as String] = profile;
      }
    }
    final myPhone = settings['phone'] as String?;
    found.remove(myPhone);
    final list = found.values.toList()
      ..sort((a, b) => ((a['phone'] as String?) ?? '')
          .compareTo((b['phone'] as String?) ?? ''));
    return list;
  }

  static String friendlyError(Object error) {
    final message = error.toString().toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'Numéro ou mot de passe incorrect.';
    }
    if (message.contains('already registered') ||
        message.contains('already exists')) {
      return 'Ce numéro a déjà un compte. Connectez-vous.';
    }
    if (message.contains('password')) {
      return 'Mot de passe trop court (6 caractères minimum).';
    }
    if (message.contains('socket') || message.contains('network')) {
      return 'Pas de connexion internet. Réessayez.';
    }
    return 'Une erreur est survenue. Réessayez.';
  }
}
