import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';

/// Ken Quiz Duel: jwèt entelijan 1-a-1, 10 kesyon, 10 segond
/// pa kesyon, 4 repons. Tout eta a sou sèvè a (RPC quiz_*),
/// bon repons la kache sou sèvè jous revelasyon an, zewo
/// local, zewo demo. Kesyon yo jere depi panel admin la.
class QuizState {
  const QuizState({
    required this.phase,
    required this.index,
    required this.total,
    required this.category,
    required this.question,
    required this.answers,
    required this.secondsLeft,
    required this.durationSeconds,
    required this.myChoice,
    required this.otherAnswered,
    required this.otherChoice,
    required this.correctIndex,
    required this.myPoints,
    required this.otherPoints,
    required this.scoreMine,
    required this.scoreOther,
    required this.correctMine,
    required this.correctOther,
    required this.joker5050Used,
    required this.jokerTimeUsed,
    required this.removedMine,
    required this.winner,
  });

  /// 'question' | 'reveal' | 'done'
  final String phase;
  final int index; // 0-based
  final int total;
  final String category;
  final String? question;
  final List<String> answers;

  /// Tan ki rete sou revèy sèvè a lè vi a te pran (segond).
  final double secondsLeft;
  final int durationSeconds;
  final int? myChoice;
  final bool otherAnswered;

  /// Sèlman nan faz reveal/done.
  final int? otherChoice;
  final int? correctIndex;
  final int myPoints;
  final int otherPoints;
  final int scoreMine;
  final int scoreOther;
  final int correctMine;
  final int correctOther;
  final bool joker5050Used;
  final bool jokerTimeUsed;

  /// Endèks repons joker 50/50 a retire pou mwen (kesyon sa a).
  final List<int> removedMine;

  /// 'mine' | 'other' | 'draw' | null (poko fini)
  final String? winner;

  bool get iAnswered => myChoice != null;
  bool get isReveal => phase == 'reveal' || phase == 'done';

  factory QuizState.fromJson(Map<String, dynamic> j) => QuizState(
        phase: (j['phase'] ?? 'question').toString(),
        index: (j['idx'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 10,
        category: (j['category'] ?? '').toString(),
        question: j['question']?.toString(),
        answers: (j['answers'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        secondsLeft: (j['seconds_left'] as num?)?.toDouble() ?? 0,
        durationSeconds: (j['duration_seconds'] as num?)?.toInt() ?? 10,
        myChoice: (j['my_choice'] as num?)?.toInt(),
        otherAnswered: j['other_answered'] == true,
        otherChoice: (j['other_choice'] as num?)?.toInt(),
        correctIndex: (j['correct_index'] as num?)?.toInt(),
        myPoints: (j['my_points'] as num?)?.toInt() ?? 0,
        otherPoints: (j['other_points'] as num?)?.toInt() ?? 0,
        scoreMine: (j['score_mine'] as num?)?.toInt() ?? 0,
        scoreOther: (j['score_other'] as num?)?.toInt() ?? 0,
        correctMine: (j['correct_mine'] as num?)?.toInt() ?? 0,
        correctOther: (j['correct_other'] as num?)?.toInt() ?? 0,
        joker5050Used: j['joker_5050_mine_used'] == true,
        jokerTimeUsed: j['joker_time_mine_used'] == true,
        removedMine: (j['removed_mine'] as List? ?? const [])
            .map((e) => (e as num).toInt())
            .toList(),
        winner: j['winner']?.toString(),
      );
}

/// Erè kous nòmal ant 2 jwè yo: patnè a deja pase kesyon an
/// (quiz_not_reveal), deja reponn, tan an fini, oswa joker a
/// deja itilize. Se pa vrè erè: kliyan an jis rafrechi vi a
/// an silans, san mesaj « Une erreur est survenue » a.
bool isBenignQuizRace(Object e) {
  final message = e is PostgrestException ? e.message : e.toString();
  const codes = [
    'quiz_not_reveal',
    'quiz_not_question',
    'already_answered',
    'quiz_time_up',
    'joker_already_used',
  ];
  return codes.any(message.contains);
}

class QuizService {
  QuizService._();
  static final QuizService instance = QuizService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<QuizState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client.rpc(name, params: {
      ...params,
      'p_lang': AppSettings.instance.language.value,
    }).timeout(const Duration(seconds: 15));
    return QuizState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<QuizState> view(String sessionId) =>
      _rpc('quiz_view', {'p_session_id': sessionId});

  Future<QuizState> answer(String sessionId, int choice) =>
      _rpc('quiz_answer', {'p_session_id': sessionId, 'p_choice': choice});

  Future<QuizState> next(String sessionId) =>
      _rpc('quiz_next', {'p_session_id': sessionId});

  /// p_kind: '5050' oswa 'time'.
  Future<QuizState> joker(String sessionId, String kind) =>
      _rpc('quiz_joker', {'p_session_id': sessionId, 'p_kind': kind});
}

/// Kategori quiz yo: kle sèvè a -> kle tèks app la.
const quizCategoryKeys = <String, String>{
  'musique': 'quizCatMusique',
  'nourriture': 'quizCatNourriture',
  'maths': 'quizCatMaths',
  'univers': 'quizCatUnivers',
  'religion': 'quizCatReligion',
  'culture': 'quizCatCulture',
  'sentimental': 'quizCatSentimental',
};
