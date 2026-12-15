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

  Future<void> signOut() => _client.auth.signOut();

  /// Pwofil an tan reyèl depi sèvè a (realtime, san reta).
  Stream<Map<String, dynamic>?> myProfileStream() {
    User? user;
    try {
      user = currentUser;
    } catch (_) {
      return Stream.value(null);
    }
    if (user == null) return Stream.value(null);
    return _client
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', user.id)
        .map((rows) => rows.isEmpty ? null : rows.first);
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
    await _client
        .from('profiles')
        .update({'photo_url': '$url?v=${DateTime.now().millisecondsSinceEpoch}'})
        .eq('id', user.id);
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
