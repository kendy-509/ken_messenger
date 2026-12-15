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
    final user = currentUser;
    if (user == null) return Stream.value(null);
    return _client
        .from('profiles')
        .stream(primaryKey: ['id'])
        .eq('id', user.id)
        .map((rows) => rows.isEmpty ? null : rows.first);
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
