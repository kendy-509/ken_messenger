import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'r2_media_service.dart';

/// Vag 3 (1.0.9+12) — #16 Mwen Rive Byen, #5 Kof Chat Sekre,
/// #3 Mini Odyo Intro. San #12 (Kendy retire l).
/// SQL: sql-vag3.txt apa repo a. R2/workflow/LiveKit pa touche.

const String safeCheckinKind = 'safe_checkin';
const String safeAlertKind = 'safe_alert';

class SafeCheckin {
  const SafeCheckin({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.label,
    required this.deadlineAt,
    required this.status,
    this.lastLat,
    this.lastLng,
  });
  final String id;
  final String conversationId;
  final String senderId;
  final String label;
  final DateTime deadlineAt;
  final String status; // active|arrived|alerted|cancelled
  final double? lastLat;
  final double? lastLng;
  bool get isActive => status == 'active';
  Duration remaining([DateTime? now]) {
    final d = deadlineAt.difference(now ?? DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  static SafeCheckin? fromRow(Map<String, dynamic> r) {
    final deadline = DateTime.tryParse('${r['deadline_at'] ?? ''}');
    if (deadline == null) return null;
    return SafeCheckin(
      id: '${r['id']}',
      conversationId: '${r['conversation_id']}',
      senderId: '${r['sender_id']}',
      label: '${r['label'] ?? ''}',
      deadlineAt: deadline.toLocal(),
      status: '${r['status'] ?? 'active'}',
      lastLat: (r['last_lat'] as num?)?.toDouble(),
      lastLng: (r['last_lng'] as num?)?.toDouble(),
    );
  }
}

/// Lojik pi, testab.
class Vag3Logic {
  static const int maxLabel = 60;
  static const int maxIntroMs = 5000;
  static String cleanLabel(String s) {
    final v = s.trim();
    return v.length <= maxLabel ? v : v.substring(0, maxLabel);
  }

  static bool validDeadline(DateTime d, [DateTime? now]) =>
      d.isAfter((now ?? DateTime.now()).add(const Duration(seconds: 30)));
  static int clampIntroMs(int ms) =>
      ms < 1 ? 1 : (ms > maxIntroMs ? maxIntroMs : ms);
  static String encodeSafeBody(SafeCheckin c) => jsonEncode({
        'v': 1,
        'checkinId': c.id,
        'label': c.label,
        'deadlineAt': c.deadlineAt.toUtc().toIso8601String(),
        if (c.lastLat != null) 'lat': c.lastLat,
        if (c.lastLng != null) 'lng': c.lastLng,
      });
  static Map<String, dynamic>? decodeSafeBody(String body) {
    try {
      final v = jsonDecode(body);
      return v is Map<String, dynamic> ? v : null;
    } catch (_) {
      return null;
    }
  }
}

class SafeCheckinService {
  SafeCheckinService._();
  static final SafeCheckinService instance = SafeCheckinService._();
  SupabaseClient get _client => Supabase.instance.client;
  String? get myId => _client.auth.currentUser?.id;
  StreamSubscription<Position>? _gpsSub;
  String? _gpsCheckinId;
  DateTime _lastGpsSent = DateTime.fromMillisecondsSinceEpoch(0);

  Stream<List<SafeCheckin>> watchConversation(String conversationId) {
    return _client
        .from('safe_checkins')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .map((rows) => rows
            .map(SafeCheckin.fromRow)
            .whereType<SafeCheckin>()
            .where((c) => c.isActive)
            .toList());
  }

  Future<SafeCheckin> start({
    required String conversationId,
    required String label,
    required DateTime deadlineAt,
  }) async {
    final uid = myId;
    if (uid == null) throw StateError('not_signed_in');
    if (!Vag3Logic.validDeadline(deadlineAt)) {
      throw StateError('deadline_past');
    }
    final row = await _client
        .from('safe_checkins')
        .insert({
          'conversation_id': conversationId,
          'sender_id': uid,
          'label': Vag3Logic.cleanLabel(label),
          'deadline_at': deadlineAt.toUtc().toIso8601String(),
          'status': 'active',
        })
        .select()
        .single();
    final checkin = SafeCheckin.fromRow(row)!;
    // Kat vizib nan chat la pou B (kind safe_checkin).
    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': uid,
      'kind': safeCheckinKind,
      'body': Vag3Logic.encodeSafeBody(checkin),
    });
    unawaited(_startGps(checkin));
    return checkin;
  }

  Future<void> _startGps(SafeCheckin checkin) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return;
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        return; // alèt la mache san kowòdone, san crash
      }
      await _gpsSub?.cancel();
      _gpsCheckinId = checkin.id;
      _gpsSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          distanceFilter: 25,
        ),
      ).listen((pos) {
        final now = DateTime.now();
        if (now.difference(_lastGpsSent) < const Duration(seconds: 15)) {
          return;
        }
        _lastGpsSent = now;
        unawaited(_client
            .from('safe_checkins')
            .update({
              'last_lat': pos.latitude,
              'last_lng': pos.longitude,
              'last_location_at': now.toUtc().toIso8601String(),
            })
            .eq('id', checkin.id)
            .eq('status', 'active'));
      }, onError: (_) {});
    } catch (_) {}
  }

  Future<void> _resolve(String id, String status) async {
    if (_gpsCheckinId == id) {
      await _gpsSub?.cancel();
      _gpsSub = null;
      _gpsCheckinId = null;
    }
    await _client
        .from('safe_checkins')
        .update({
          'status': status,
          'resolved_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id)
        .eq('status', 'active');
  }

  Future<void> arrived(String id) => _resolve(id, 'arrived');
  Future<void> cancel(String id) => _resolve(id, 'cancelled');
  Future<void> stopGps() async {
    await _gpsSub?.cancel();
    _gpsSub = null;
    _gpsCheckinId = null;
  }
}

/// #5 Kof: lis chat kache yo sou sèvè (RLS user_id=auth.uid()).
class VaultService {
  VaultService._();
  static final VaultService instance = VaultService._();
  SupabaseClient get _client => Supabase.instance.client;
  final ValueNotifier<Set<String>> hiddenIds =
      ValueNotifier<Set<String>>(<String>{});
  RealtimeChannel? _channel;

  Future<void> load() async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    try {
      final rows = await _client
          .from('hidden_conversations')
          .select('conversation_id')
          .eq('user_id', uid);
      hiddenIds.value = {
        for (final r in rows) '${r['conversation_id']}',
      };
    } catch (_) {}
    _channel ??= _client
        .channel('ken-vault-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'hidden_conversations',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (_) => unawaited(load()),
        )
        .subscribe();
  }

  Future<void> hide(String conversationId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client.from('hidden_conversations').upsert({
      'user_id': uid,
      'conversation_id': conversationId,
    });
    hiddenIds.value = {...hiddenIds.value, conversationId};
  }

  Future<void> unhide(String conversationId) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client
        .from('hidden_conversations')
        .delete()
        .eq('user_id', uid)
        .eq('conversation_id', conversationId);
    hiddenIds.value = {...hiddenIds.value}..remove(conversationId);
  }
}

/// #3 Intro odyo: chemen avatar/ ki deja otorize nan r2-media
/// (kind avatar piblik, audio/mp4 aksepte, limit 5 MB — verifye
/// nan fonksyon an, san modifye l).
class IntroAudioService {
  IntroAudioService._();
  static final IntroAudioService instance = IntroAudioService._();
  SupabaseClient get _client => Supabase.instance.client;

  Future<void> save(File file, int durationMs) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw StateError('not_signed_in');
    final bytes = await file.readAsBytes();
    final ref = await R2MediaService.instance.uploadBytes(
      kind: 'avatar',
      key: 'avatar/$uid/intro-${DateTime.now().millisecondsSinceEpoch}.m4a',
      bytes: bytes,
      contentType: 'audio/mp4',
    );
    await _client.from('profiles').update({
      'intro_audio_url': ref,
      'intro_audio_duration_ms': Vag3Logic.clampIntroMs(durationMs),
    }).eq('id', uid);
  }

  Future<void> delete(String? oldRef) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return;
    await _client.from('profiles').update({
      'intro_audio_url': null,
      'intro_audio_duration_ms': null,
    }).eq('id', uid);
    await R2MediaService.instance.deleteRef(oldRef);
  }

  Future<({String? url, int durationMs})> fetch(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('intro_audio_url, intro_audio_duration_ms')
          .eq('id', userId)
          .maybeSingle();
      return (
        url: row?['intro_audio_url'] as String?,
        durationMs: (row?['intro_audio_duration_ms'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return (url: null, durationMs: 0);
    }
  }
}
