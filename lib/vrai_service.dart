import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';

/// Vrai Amour: yon sèl pakè 500 kesyon aleatwa, san kategori,
/// san repete pandan yon jwèt (sèvè a kenbe sa koup la deja wè
/// jous pakè a fini). Chak tou, youn chwazi yon bwat, lòt la wè
/// chwa a an dirèk. Tout eta a sou sèvè a, 0 local, 0 demo.
class VraiHistoryEntry {
  const VraiHistoryEntry({
    required this.question,
    required this.choice,
    required this.mine,
    required this.passed,
  });

  final String question;
  final String? choice;

  /// Èske se mwen ki te chwazi kesyon sa a?
  final bool mine;
  final bool passed;

  factory VraiHistoryEntry.fromJson(Map<String, dynamic> j) =>
      VraiHistoryEntry(
        question: (j['question'] ?? '').toString(),
        choice: j['choice']?.toString(),
        mine: j['mine'] == true,
        passed: j['passed'] == true,
      );
}

class VraiState {
  const VraiState({
    required this.phase,
    required this.question,
    required this.choices,
    required this.index,
    required this.total,
    required this.iChoose,
    required this.choiceIndex,
    required this.passed,
    required this.answered,
    required this.passedCount,
    required this.history,
  });

  /// 'question' | 'reveal' | 'done'
  final String phase;
  final String? question;
  final List<String> choices;
  final int index; // 0-based
  final int total;

  /// Èske se tou pa m pou m chwazi?
  final bool iChoose;

  /// Bwat chwazi a (vizib sou toude ekran touswit), oswa null.
  final int? choiceIndex;
  final bool passed;
  final int answered;
  final int passedCount;
  final List<VraiHistoryEntry> history;

  factory VraiState.fromJson(Map<String, dynamic> j) => VraiState(
        phase: (j['phase'] ?? 'question').toString(),
        question: j['question']?.toString(),
        choices: (j['choices'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        index: (j['idx'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 10,
        iChoose: j['i_choose'] == true,
        choiceIndex: (j['choice_idx'] as num?)?.toInt(),
        passed: j['passed'] == true,
        answered: (j['answered'] as num?)?.toInt() ?? 0,
        passedCount: (j['passed_count'] as num?)?.toInt() ?? 0,
        history: (j['history'] as List? ?? const [])
            .map((e) =>
                VraiHistoryEntry.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class VraiService {
  VraiService._();
  static final VraiService instance = VraiService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<VraiState> _rpc(String name, Map<String, dynamic> params) async {
    // Kesyon an vini nan lang app la. Si SQL la poko kouri sou
    // sèvè a, erè a monte: jwèt la pa ka kòmanse san SQL la.
    final result = await _client
        .rpc(name, params: {
          ...params,
          'p_lang': AppSettings.instance.language.value,
        })
        .timeout(const Duration(seconds: 15));
    return VraiState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<VraiState> view(String sessionId) =>
      _rpc('vrai_view', {'p_session_id': sessionId});

  Future<VraiState> choose(String sessionId, int choice) =>
      _rpc('vrai_choose', {'p_session_id': sessionId, 'p_choice': choice});

  Future<VraiState> pass(String sessionId) =>
      _rpc('vrai_pass', {'p_session_id': sessionId});

  Future<VraiState> next(String sessionId) =>
      _rpc('vrai_next', {'p_session_id': sessionId});
}
