/// Konfigirasyon Supabase Ken Messenger.
/// Kendy: mete kle publishable la nan [supabasePublishableKey] anba a
/// (se kle ki kòmanse ak "sb_publishable_" nan Supabase > Settings > API).
class KmConfig {
  static const String supabaseUrl = 'https://ldtrbypsrgwmhqesgrhz.supabase.co';
  static const String supabasePublishableKey =
      'sb_publishable_XpnYpuAKclQILl0RPZHtCA_ma54Cy8B';

  /// Email sekrè anndan sèvè a: nimewo a transfòme an email.
  /// Moun lan wè nimewo li sèlman, pa janm email sa a.
  static String emailFromPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    return '$digits@kenmessenger.app';
  }

  static String normalizePhone(String phone) {
    final trimmed = phone.trim();
    var digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    // Nimewo entènasyonal deja konplè (+1..., +33..., +509...) : konsève l.
    if (trimmed.startsWith('+')) return '+$digits';
    // 8 chif san kòd = Ayiti (+509), jan anvan.
    if (digits.length == 8) digits = '509$digits';
    return '+$digits';
  }
}
