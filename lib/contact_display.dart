import 'config.dart';

/// Utilitaires purs pour l'affichage WhatsApp des contacts :
/// - Un contact enregistré s'affiche avec le nom choisi par l'utilisateur.
/// - Un contact NON enregistré s'affiche toujours avec son NUMÉRO, jamais
///   avec le nom public du profil.
String resolveContactDisplayName({
  String? savedContactName,
  required String phone,
}) {
  final saved = savedContactName?.trim() ?? '';
  if (saved.isNotEmpty) return saved;
  final cleanPhone = phone.trim();
  return cleanPhone.isNotEmpty ? cleanPhone : '';
}

/// Tout fòma yon nimewo kontak ka genyen sou sèvè a: normalize
/// (+509...), san +, oswa 8 chif lokal yo. Efasman an dwe eseye
/// yo tout, sinon okenn liy pa efase epi sèvè a sanble refize.
List<String> contactPhoneVariants(String phone) {
  final trimmed = phone.trim();
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  final variants = <String>{
    if (trimmed.isNotEmpty) trimmed,
    KmConfig.normalizePhone(phone),
    if (digits.isNotEmpty) digits,
    if (digits.isNotEmpty) '+$digits',
    if (digits.length == 11 && digits.startsWith('509')) digits.substring(3),
    if (digits.length == 8) '509$digits',
    if (digits.length == 8) '+509$digits',
  }..remove('');
  return variants.toList();
}

bool isSavedContactName(String? savedContactName) {
  return savedContactName != null && savedContactName.trim().isNotEmpty;
}

/// Indexe les contacts enregistrés par numéro normalisé -> nom enregistré.
Map<String, String> indexContactNamesByPhone(
  Iterable<Map<String, dynamic>> contacts,
) {
  final map = <String, String>{};
  for (final c in contacts) {
    final phone = (c['contact_phone']?.toString() ?? '').trim();
    final name = (c['contact_name']?.toString() ?? '').trim();
    if (phone.isNotEmpty && name.isNotEmpty) {
      map[phone] = name;
      final normalized = KmConfig.normalizePhone(phone);
      if (normalized.isNotEmpty) map[normalized] = name;
    }
  }
  return map;
}

/// Indexe les contacts enregistrés par profile_id -> nom enregistré.
Map<String, String> indexContactNamesByProfileId(
  Iterable<Map<String, dynamic>> contacts,
) {
  final map = <String, String>{};
  for (final c in contacts) {
    final id = (c['profile_id']?.toString() ?? '').trim();
    final name = (c['contact_name']?.toString() ?? '').trim();
    if (id.isNotEmpty && name.isNotEmpty) {
      map[id] = name;
    }
  }
  return map;
}

/// Normalise un numéro saisi ou collé avec un indicatif pays sans jamais
/// dupliquer l'indicatif si l'utilisateur a déjà tapé +509... ou 509...
String smartContactPhone(String countryCode, String rawInput) {
  final trimmed = rawInput.trim();
  final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return countryCode;
  final codeDigits = countryCode.replaceAll(RegExp(r'[^0-9]'), '');

  // Si l'utilisateur colle un numéro international complet (+33..., +1..., +509...)
  if (trimmed.startsWith('+')) {
    return '+$digits';
  }
  // Si les chiffres commencent déjà par l'indicatif sélectionné et ont une longueur complète
  if (codeDigits.isNotEmpty &&
      digits.startsWith(codeDigits) &&
      digits.length >= codeDigits.length + 7) {
    return '+$digits';
  }
  var local = digits;
  if (local.startsWith('0')) {
    local = local.substring(1);
  }
  return '$countryCode$local';
}

/// Mesaj envitasyon an: non moun ki envite a antre nan {name}.
/// Si non an vid, se « Ken Messenger » ki parèt — mesaj la rete klè.
String inviteMessage(String template, String inviterName) {
  final name = inviterName.trim();
  return template.replaceAll(
      '{name}', name.isEmpty ? 'Ken Messenger' : name);
}

/// Destinataire WhatsApp yon nimewo (jid): foto piblisite a +
/// mesaj la ale dirèk nan diskisyon moun sa a si diskisyon an
/// deja egziste sou WhatsApp li. Nimewo vid = null (pataj nòmal).
String? whatsAppJid(String phone) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  return '$digits@s.whatsapp.net';
}

/// Lyen envitasyon WhatsApp dirèk sou nimewo a (wa.me), ak tèks envitasyon an.
Uri whatsAppInviteUri({required String phone, required String message}) {
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  return Uri.https('wa.me', '/$digits', {'text': message});
}

/// Ti chan « Ajouter le contact / Ne pas enregistrer » nan chat la parèt
/// SÈLMAN lè yon nouvo moun pa anrejistre ekri (mesaj resevwa nan men l),
/// epi li poko di non. Depi kontak la anrejistre, chan an pa parèt ankò
/// nan chat la menm.
bool shouldShowContactBanner({
  required bool isSaved,
  required bool dismissed,
  required bool hasIncomingMessage,
}) {
  return !isSaved && !dismissed && hasIncomingMessage;
}

/// Aperçu lis la PA JANM maske (egzijans Kendy 2026-12-19
/// 22:25): ba gri a pa dwe parèt menm pou 1 segond, online
/// kou offline. Aperçu kach la parèt touswit tankou WhatsApp;
/// pwoteksyon mesaj siprime yo rete atravè deleted_ids /
/// deleted_everyone_ids ki transfòme aperçu a an tombstone
/// anvan premye afichaj la, epi senkronizasyon sèvè a korije
/// an background san flash.
bool shouldMaskPreview({required bool synced, required bool refreshFailed}) =>
    false;

/// Mizajou pwofil piblik an dirèk: foto nouvo a antre nan
/// kontak anrejistre a enstantaneman, san tann refresh.
List<Map<String, dynamic>> applyProfilePhotoToContacts(
  List<Map<String, dynamic>> contacts,
  Map<String, dynamic> profile,
) {
  final pid = profile['id']?.toString() ?? '';
  final phone = profile['phone']?.toString() ?? '';
  return [
    for (final c in contacts)
      if ((pid.isNotEmpty && c['profile_id']?.toString() == pid) ||
          (phone.isNotEmpty &&
              KmConfig.normalizePhone(c['contact_phone']?.toString() ?? '') ==
                  KmConfig.normalizePhone(phone)))
        {...c, 'profile_id': pid, 'photo_url': profile['photo_url']}
      else
        c,
  ];
}
