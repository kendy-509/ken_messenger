import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';

/// Kesyon kè: eta a sou sèvè a, repons yo sekrè jous revelasyon.
/// Kliyan an resevwa sèlman vi maske RPC a (kesyon_view): repons
/// patnè a pa janm vwayaje sou telefòn ou anvan toude fin reponn.
class KesyonState {
  const KesyonState({
    required this.phase,
    required this.level,
    required this.myLevel,
    required this.otherLevel,
    required this.question,
    required this.index,
    required this.total,
    required this.myAnswer,
    required this.otherAnswered,
    required this.otherAnswer,
    required this.myPassed,
    required this.otherPassed,
    required this.together,
    required this.passed,
    required this.part,
    required this.iChoose,
  });

  /// 'level' | 'question' | 'reveal' | 'done'
  final String phase;
  final String? level;
  final String? myLevel;
  final String? otherLevel;
  final String? question;
  final int index; // 0-based
  final int total;
  final String? myAnswer;
  final bool otherAnswered;
  final String? otherAnswer; // sèlman nan faz reveal/done
  final bool myPassed;
  final bool otherPassed;
  final int together; // kesyon toude reponn
  final int passed;

  /// Pati aktyèl la: 1 oswa 2 (5 kesyon chak, egal).
  final int part;

  /// Èske se tou pa m pou m chwazi nivo pati sa a?
  /// Sèvè a tire osò ki moun kòmanse; lòt la chwazi pati 2 a.
  final bool iChoose;

  bool get iAnswered => myAnswer != null || myPassed;

  factory KesyonState.fromJson(Map<String, dynamic> j) => KesyonState(
        phase: (j['phase'] ?? 'level').toString(),
        level: j['level']?.toString(),
        myLevel: j['my_level']?.toString(),
        otherLevel: j['other_level']?.toString(),
        question: j['question']?.toString(),
        index: (j['idx'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 10,
        myAnswer: j['my_answer']?.toString(),
        otherAnswered: j['other_answered'] == true,
        otherAnswer: j['other_answer']?.toString(),
        myPassed: j['my_passed'] == true,
        otherPassed: j['other_passed'] == true,
        together: (j['together'] as num?)?.toInt() ?? 0,
        passed: (j['passed'] as num?)?.toInt() ?? 0,
        part: (j['part'] as num?)?.toInt() ?? 1,
        // Ansyen sèvè san v2: toude ka chwazi (konpòtman anvan an).
        iChoose: j['i_choose'] == null ? true : j['i_choose'] == true,
      );
}

class KesyonService {
  KesyonService._();
  static final KesyonService instance = KesyonService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<KesyonState> _rpc(String name, Map<String, dynamic> params) async {
    // Kesyon an vini nan lang app la (SQL lang-chan). Si SQL la
    // poko kouri sou sèvè a, nou reeseye san p_lang: jwèt la
    // kontinye an fransè olye li kraze.
    try {
      final result = await _client
          .rpc(name, params: {
            ...params,
            'p_lang': AppSettings.instance.language.value,
          })
          .timeout(const Duration(seconds: 15));
      return KesyonState.fromJson(Map<String, dynamic>.from(result as Map));
    } on TimeoutException {
      // Rezo ralanti: pa reeseye, sa ta double tann lan.
      rethrow;
    } catch (_) {
      final result = await _client
          .rpc(name, params: params)
          .timeout(const Duration(seconds: 15));
      return KesyonState.fromJson(Map<String, dynamic>.from(result as Map));
    }
  }

  Future<KesyonState> view(String sessionId) =>
      _rpc('kesyon_view', {'p_session_id': sessionId});

  Future<KesyonState> chooseLevel(String sessionId, String level) =>
      _rpc('kesyon_level', {'p_session_id': sessionId, 'p_level': level});

  Future<KesyonState> answer(String sessionId, String text) =>
      _rpc('kesyon_answer', {'p_session_id': sessionId, 'p_answer': text});

  Future<KesyonState> pass(String sessionId) =>
      _rpc('kesyon_pass', {'p_session_id': sessionId});

  Future<KesyonState> next(String sessionId) =>
      _rpc('kesyon_next', {'p_session_id': sessionId});
}
