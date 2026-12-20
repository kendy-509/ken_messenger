import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_service.dart';
import 'config.dart';
import 'offline_cache.dart';

/// Kontak telefòn lan nan Ken Messenger, jan WhatsApp:
/// nimewo ki anrejistre nan kontak telefòn ou a epi ki sou
/// Ken Messenger parèt nan lis la, ou ka ekri yo nòmalman
/// san w pa anrejistre yo anvan. Sa ki pa sou Ken Messenger
/// yo parèt anba ak bouton Envite.
///
/// Règ vi prive (pwopozisyon Kendy, 2026-12-20):
/// - Kontak telefòn yo PA JANM ekri nan tab `contacts` sèvè a
///   otomatikman: statut yo rete pou kontak ANREJISTRE yo sèlman.
///   Se bouton Ajouter nan diskisyon an ki anrejistre yon kontak.
/// - Nimewo yo pa anrejistre sou sèvè a: match la fèt an memwa
///   (RPC pwoteje, rate-limit), rezilta a rete nan kach lokal
///   kont lan sèlman pou afichaj enstantane offline san flash.
/// - Refize pèmisyon an pa kase app la: lis anrejistre yo rete
///   jan yo ye a.

enum PhoneContactsPermission { unknown, granted, denied, permanentlyDenied }

class PhoneContactEntry {
  const PhoneContactEntry({
    required this.name,
    required this.phone,
    this.profileId,
    this.photoUrl,
    this.onKen = false,
  });

  /// Non ki anrejistre nan kontak telefòn ou a.
  final String name;

  /// Nimewo normalize (+509...).
  final String phone;
  final String? profileId;
  final String? photoUrl;

  /// Èske nimewo a gen kont Ken Messenger (dènye match sèvè a).
  final bool onKen;

  PhoneContactEntry copyWith({
    String? profileId,
    String? photoUrl,
    bool? onKen,
  }) =>
      PhoneContactEntry(
        name: name,
        phone: phone,
        profileId: profileId ?? this.profileId,
        photoUrl: photoUrl ?? this.photoUrl,
        onKen: onKen ?? this.onKen,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'phone': phone,
        if (profileId != null) 'profile_id': profileId,
        if (photoUrl != null) 'photo_url': photoUrl,
        'on_ken': onKen,
      };

  factory PhoneContactEntry.fromJson(Map<String, dynamic> json) =>
      PhoneContactEntry(
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
        profileId: json['profile_id']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        onKen: json['on_ken'] == true,
      );
}

class PhoneContactsState {
  const PhoneContactsState({
    this.permission = PhoneContactsPermission.unknown,
    this.entries = const [],
    this.syncing = false,
    this.loaded = false,
  });

  final PhoneContactsPermission permission;
  final List<PhoneContactEntry> entries;
  final bool syncing;

  /// Kach lokal la fin li (afichaj enstantane, san flash).
  final bool loaded;

  PhoneContactsState copyWith({
    PhoneContactsPermission? permission,
    List<PhoneContactEntry>? entries,
    bool? syncing,
    bool? loaded,
  }) =>
      PhoneContactsState(
        permission: permission ?? this.permission,
        entries: entries ?? this.entries,
        syncing: syncing ?? this.syncing,
        loaded: loaded ?? this.loaded,
      );
}

/// Normalize + retire doublon kontak telefòn brit yo:
/// menm nimewo a parèt yon sèl fwa (premye non ki pa vid la),
/// pwòp nimewo mèt kont lan retire, nimewo twò kout yo retire.
/// Plizyè nimewo pou menm kontak la = plizyè liy, jan WhatsApp.
List<PhoneContactEntry> dedupePhoneContacts(
  List<Map<String, dynamic>> raw, {
  String? myPhone,
}) {
  final mine = myPhone == null ? '' : KmConfig.normalizePhone(myPhone);
  final byPhone = <String, PhoneContactEntry>{};
  for (final row in raw) {
    final number = row['number']?.toString() ?? '';
    final phone = KmConfig.normalizePhone(number);
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 7) continue;
    if (mine.isNotEmpty && phone == mine) continue;
    final name = (row['name']?.toString() ?? '').trim();
    final existing = byPhone[phone];
    if (existing == null) {
      byPhone[phone] = PhoneContactEntry(
        name: name.isEmpty ? phone : name,
        phone: phone,
      );
    } else if (existing.name == existing.phone && name.isNotEmpty) {
      byPhone[phone] = PhoneContactEntry(name: name, phone: phone);
    }
  }
  final list = byPhone.values.toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return list;
}

/// Separe kontak telefòn yo an de seksyon, san double kontak
/// anrejistre yo: « Sur Ken Messenger » anwo, « Inviter » anba.
/// Kontak anrejistre yo pa parèt nan okenn seksyon telefòn
/// (yo deja nan « Mes contacts »).
({List<PhoneContactEntry> onKen, List<PhoneContactEntry> invite})
    splitPhoneContacts(
  List<PhoneContactEntry> entries,
  Set<String> savedPhones,
) {
  final saved = savedPhones.map(KmConfig.normalizePhone).toSet();
  final onKen = <PhoneContactEntry>[];
  final invite = <PhoneContactEntry>[];
  for (final entry in entries) {
    if (saved.contains(KmConfig.normalizePhone(entry.phone))) continue;
    (entry.onKen ? onKen : invite).add(entry);
  }
  return (onKen: onKen, invite: invite);
}

/// Rechèch nan kontak telefòn yo (non oswa nimewo), menm jan
/// ak rechèch kontak anrejistre yo.
List<PhoneContactEntry> filterPhoneContacts(
  List<PhoneContactEntry> entries,
  String query,
) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return entries;
  final digits = q.replaceAll(RegExp(r'[^0-9]'), '');
  return entries.where((e) {
    return e.name.toLowerCase().contains(q) ||
        (digits.isNotEmpty && e.phone.replaceAll('+', '').contains(digits));
  }).toList();
}

class PhoneContactsService {
  PhoneContactsService._();
  static final PhoneContactsService instance = PhoneContactsService._();

  static const _channel = MethodChannel('ken_messenger/contacts');

  final ValueNotifier<PhoneContactsState> state =
      ValueNotifier<PhoneContactsState>(const PhoneContactsState());

  String? _uid;
  bool _observerReady = false;
  Timer? _changeDebounce;
  Future<void>? _syncing;

  String? get _userId {
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  String? get _myPhone {
    try {
      return AuthService.instance.settings['phone']?.toString();
    } catch (_) {
      return null;
    }
  }

  /// Paj Kontak la louvri: kach lokal la parèt enstantane,
  /// pèmisyon an verifye san mande l (eksplikasyon anvan),
  /// si l deja akòde senkronizasyon an fèt an background.
  Future<void> init() async {
    final uid = _userId;
    if (uid != _uid) {
      _uid = uid;
      state.value = const PhoneContactsState();
    }
    _ensureObserver();
    // Kach la + pèmisyon an an paralèl: lis la parèt enstantane,
    // kat eksplikasyon an pa flache anvan verifikasyon an fini.
    final results = await Future.wait<Object?>([
      if (uid != null && !state.value.loaded)
        _loadCache(uid)
      else
        Future<void>.value(),
      _checkPermission(),
    ]);
    final permission = results[1] as PhoneContactsPermission;
    state.value = state.value.copyWith(permission: permission, loaded: true);
    if (permission == PhoneContactsPermission.granted) {
      unawaited(sync());
    }
  }

  void _ensureObserver() {
    if (_observerReady) return;
    _observerReady = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'contactsChanged') {
        // Kontak telefòn yo chanje: re-senkronize an background,
        // san flash (ansyen lis la rete jous nouvo a pare).
        _changeDebounce?.cancel();
        _changeDebounce = Timer(const Duration(milliseconds: 800), () {
          if (state.value.permission == PhoneContactsPermission.granted) {
            unawaited(sync());
          }
        });
      }
      return null;
    });
  }

  Future<PhoneContactsPermission> _checkPermission() async {
    try {
      final status = await Permission.contacts.status;
      return _mapStatus(status);
    } catch (_) {
      // Platfòm san pèmisyon kontak (tès): app la pa kase.
      return PhoneContactsPermission.unknown;
    }
  }

  PhoneContactsPermission _mapStatus(PermissionStatus status) {
    if (status.isGranted || status.isLimited) {
      return PhoneContactsPermission.granted;
    }
    if (status.isPermanentlyDenied || status.isRestricted) {
      return PhoneContactsPermission.permanentlyDenied;
    }
    if (status.isDenied) return PhoneContactsPermission.denied;
    return PhoneContactsPermission.unknown;
  }

  /// Moun lan peze « Autoriser » apre eksplikasyon an.
  Future<void> requestPermission() async {
    try {
      final status = await Permission.contacts.request();
      final permission = _mapStatus(status);
      state.value = state.value.copyWith(permission: permission);
      if (permission == PhoneContactsPermission.granted) {
        await sync();
      }
    } catch (_) {
      // Refize/erè pa kase app la.
    }
  }

  Future<void> openSettings() async {
    try {
      await openAppSettings();
    } catch (_) {}
  }

  Future<void> _loadCache(String uid) async {
    try {
      final data = await OfflineCache.instance.load(uid);
      final raw = data?['phone_contacts'];
      final entries = <PhoneContactEntry>[];
      if (raw is List) {
        for (final row in raw) {
          if (row is Map) {
            final entry =
                PhoneContactEntry.fromJson(Map<String, dynamic>.from(row));
            if (entry.phone.isNotEmpty) entries.add(entry);
          }
        }
      }
      if (_uid == uid) {
        state.value = state.value.copyWith(entries: entries);
      }
    } catch (_) {
      // Kach koronpi: lis vid, app la pa kase.
    }
  }

  /// Senkronizasyon: li kontak telefòn yo, match sou sèvè a,
  /// mete kach lokal la ajou. Offline: dènye match konnen an
  /// rete, lis la pa disparèt, okenn flash.
  Future<void> sync() {
    final running = _syncing;
    if (running != null) return running;
    final future = _sync();
    _syncing = future.whenComplete(() => _syncing = null);
    return _syncing!;
  }

  Future<void> _sync() async {
    final uid = _userId;
    if (uid == null) return;
    if (uid != _uid) {
      _uid = uid;
      state.value = const PhoneContactsState();
      await _loadCache(uid);
    }
    state.value = state.value.copyWith(syncing: true);
    try {
      final raw = await _readDeviceContacts();
      if (raw == null) return;
      var entries = dedupePhoneContacts(raw, myPhone: _myPhone);
      // Dènye match konnen an rete pandan sèvè a poko reponn
      // (offline san flash): foto/profile_id/on_ken pa pèdi.
      final known = {for (final e in state.value.entries) e.phone: e};
      entries = [
        for (final e in entries)
          if (known[e.phone] != null)
            e.copyWith(
              profileId: known[e.phone]!.profileId,
              photoUrl: known[e.phone]!.photoUrl,
              onKen: known[e.phone]!.onKen,
            )
          else
            e,
      ];
      if (_uid == uid) {
        state.value = state.value.copyWith(entries: entries);
      }
      final matched = await _matchOnServer(
        entries.map((e) => e.phone).toList(),
      );
      if (matched != null) {
        entries = [
          for (final e in entries)
            if (matched[e.phone] != null)
              e.copyWith(
                profileId: matched[e.phone]!['profile_id']?.toString() ??
                    matched[e.phone]!['id']?.toString(),
                photoUrl: matched[e.phone]!['photo_url']?.toString(),
                onKen: true,
              )
            else
              PhoneContactEntry(name: e.name, phone: e.phone),
        ];
        if (_uid == uid) {
          state.value = state.value.copyWith(entries: entries);
        }
      }
      // Kach lokal kont lan sèlman (dekoneksyon efase l nan
      // stripToHomePhotos, li pa rete pou lòt kont).
      await OfflineCache.instance.saveMerged(uid, {
        'phone_contacts': entries.map((e) => e.toJson()).toList(),
      });
    } catch (_) {
      // Senkronizasyon an pa janm kase paj Kontak la.
    } finally {
      if (_uid == uid) {
        state.value = state.value.copyWith(syncing: false);
      }
    }
  }

  Future<List<Map<String, dynamic>>?> _readDeviceContacts() async {
    try {
      final result = await _channel.invokeListMethod<dynamic>('readContacts');
      if (result == null) return null;
      return [
        for (final row in result)
          if (row is Map) Map<String, dynamic>.from(row),
      ];
    } catch (_) {
      return null;
    }
  }

  /// Match sou sèvè a pa RPC pwoteje (rate-limit, repons
  /// minimòm, nimewo yo pa anrejistre). Si SQL la poko kouri,
  /// menm done pwofil piblik yo li dirèkteman pou fonksyon an
  /// mache kanmenm; SQL la rete rekòmande.
  /// Retounen null si sèvè a pa reponn (offline): dènye match
  /// konnen an rete.
  Future<Map<String, Map<String, dynamic>>?> _matchOnServer(
    List<String> phones,
  ) async {
    if (phones.isEmpty) return const {};
    final client = Supabase.instance.client;
    final matched = <String, Map<String, dynamic>>{};
    try {
      for (var i = 0; i < phones.length; i += 500) {
        final chunk = phones.sublist(
          i,
          i + 500 > phones.length ? phones.length : i + 500,
        );
        try {
          final rows = await client.rpc('match_phone_contacts',
              params: {'p_phones': chunk}).timeout(const Duration(seconds: 15));
          for (final row in rows as List) {
            final map = Map<String, dynamic>.from(row as Map);
            final phone = map['phone']?.toString();
            if (phone != null) matched[phone] = map;
          }
        } catch (_) {
          // RPC la poko la (SQL poko kouri): lekti pwofil yo.
          final rows = await client
              .from('profiles')
              .select('id, phone, photo_url')
              .inFilter('phone', chunk)
              .timeout(const Duration(seconds: 15));
          for (final row in rows) {
            final map = Map<String, dynamic>.from(row);
            final phone = map['phone']?.toString();
            if (phone != null) matched[phone] = map;
          }
        }
      }
      return matched;
    } catch (_) {
      return null;
    }
  }
}
