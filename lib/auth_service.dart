import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';

/// Sèvis otantifikasyon reyèl Supabase: nimewo + modpas.
/// Okenn OTP, okenn demo, okenn done lokal: tout pase pa sèvè a.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  SupabaseClient get _client => Supabase.instance.client;

  User? get currentUser => _client.auth.currentUser;
  Stream<AuthState> get authChanges => _client.auth.onAuthStateChange;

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
    _cachedProfileUserId = null;
    _cachedProfile = null;
    _cachedContactsUserId = null;
    _cachedContacts = null;
    await _client.auth.signOut();
  }

  /// Dènye pwofil sèvè a voye a, kenbe an memwa pa itilizatè pou foto a pa flache
  /// lè moun lan chanje paj. Sèvè a rete sous verite a.
  String? _cachedProfileUserId;
  Map<String, dynamic>? _cachedProfile;
  String? _cachedContactsUserId;
  List<Map<String, dynamic>>? _cachedContacts;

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
            _cachedContactsUserId = uid;
            _cachedContacts = const [];
            return contacts;
          }
          try {
            final phones =
                contacts.map((c) => c['contact_phone'] as String).toList();
            final profiles = await _client
                .from('profiles')
                .select()
                .inFilter('phone', phones);
            final byPhone = {
              for (final p in profiles) p['phone'] as String: p,
            };
            for (final c in contacts) {
              final p = byPhone[c['contact_phone']];
              if (p != null) {
                c['profile_id'] = p['id'];
                c['photo_url'] = p['photo_url'];
                c['profile_name'] = p['display_name'];
              }
            }
          } catch (_) {
            // Foto a pa bloke lis la.
          }
          _cachedContactsUserId = uid;
          _cachedContacts = contacts;
          return contacts;
        });
  }

  /// Sove yon kontak sou sèvè a (non + nimewo konplè).
  Future<void> saveContact({
    required String name,
    required String phone,
  }) async {
    final user = currentUser;
    if (user == null) throw const AuthException('Non connecté.');
    await _client.from('contacts').upsert(
      {
        'owner_id': user.id,
        'contact_name': name.trim(),
        'contact_phone': KmConfig.normalizePhone(phone),
      },
      onConflict: 'owner_id,contact_phone',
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
          .select()
          .ilike('phone', pattern)
          .order('display_name')
          .limit(20);
      for (final row in rows) {
        final profile = Map<String, dynamic>.from(row);
        found[profile['phone'] as String] = profile;
      }
    }
    final myPhone = settings['phone'] as String?;
    found.remove(myPhone);
    final list = found.values.toList()
      ..sort((a, b) => ((a['display_name'] as String?) ?? '')
          .compareTo((b['display_name'] as String?) ?? ''));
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
