import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'quiz_service.dart';

/// Panel admin Questions (sèl Kendy, is_admin sou sèvè a):
/// lis tout kesyon Vrai Amour / Questions du cœur / Ken Quiz
/// yo, rechèch, ajoute, modifye, dezaktive, efase. Chak
/// chanjman ale sou sèvè a touswit, san nouvo build.
const _blue = Color(0xFF2F7CF6);
const _green = Color(0xFF16A34A);
const _red = Color(0xFFD92D20);
const _amber = Color(0xFFF59E0B);

class AdminQuestion {
  const AdminQuestion({
    required this.id,
    required this.game,
    required this.category,
    required this.questionFr,
    required this.questionHt,
    required this.answersFr,
    required this.answersHt,
    required this.correctIndex,
    required this.active,
  });

  final int id;
  final String game; // 'vrai_amour' | 'kesyon_ke' | 'ken_quiz'
  final String? category;
  final String questionFr;
  final String? questionHt;
  final List<String> answersFr;
  final List<String> answersHt;
  final int? correctIndex;
  final bool active;

  factory AdminQuestion.fromJson(Map<String, dynamic> j) => AdminQuestion(
        id: (j['id'] as num?)?.toInt() ?? 0,
        game: (j['game'] ?? '').toString(),
        category: j['category']?.toString(),
        questionFr: (j['question_fr'] ?? '').toString(),
        questionHt: j['question_ht']?.toString(),
        answersFr: (j['answers_fr'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        answersHt: (j['answers_ht'] as List? ?? const [])
            .map((e) => e.toString())
            .toList(),
        correctIndex: (j['correct_index'] as num?)?.toInt(),
        active: j['active'] != false,
      );
}

class AdminQuestionsService {
  AdminQuestionsService._();
  static final AdminQuestionsService instance = AdminQuestionsService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<List<AdminQuestion>> list(String game, {String search = ''}) async {
    final result = await _client.rpc('admin_questions_list', params: {
      'p_game': game,
      'p_search': search,
      'p_limit': 500,
    }).timeout(const Duration(seconds: 20));
    return (result as List? ?? const [])
        .map((e) => AdminQuestion.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> save({
    required String game,
    int? id,
    String? category,
    required String questionFr,
    String? questionHt,
    required List<String> answersFr,
    required List<String> answersHt,
    int? correctIndex,
  }) async {
    await _client.rpc('admin_question_save', params: {
      'p_game': game,
      'p_id': id,
      'p_category': category,
      'p_question_fr': questionFr,
      'p_question_ht': questionHt,
      'p_answers_fr': answersFr,
      'p_answers_ht': answersHt,
      'p_correct_index': correctIndex,
    }).timeout(const Duration(seconds: 20));
  }

  Future<void> setActive(String game, int id, bool active) async {
    await _client.rpc('admin_question_set_active', params: {
      'p_game': game,
      'p_id': id,
      'p_active': active,
    }).timeout(const Duration(seconds: 20));
  }

  Future<void> delete(String game, int id) async {
    await _client.rpc('admin_question_delete', params: {
      'p_game': game,
      'p_id': id,
    }).timeout(const Duration(seconds: 20));
  }
}

class AdminQuestionsTab extends StatefulWidget {
  const AdminQuestionsTab({super.key, required this.dark});

  final bool dark;

  @override
  State<AdminQuestionsTab> createState() => _AdminQuestionsTabState();
}

class _AdminQuestionsTabState extends State<AdminQuestionsTab> {
  static const _games = ['vrai_amour', 'kesyon_ke', 'ken_quiz'];
  int _gameIndex = 2; // Ken Quiz an premye: se nouvo a.
  List<AdminQuestion> _items = const [];
  bool _loading = true;
  bool _failed = false;
  final _search = TextEditingController();
  Timer? _debounce;
  String? _categoryFilter;
  // Kesyon modifye/ajoute nan sesyon sa a: badge + an premye.
  final Set<String> _recentTexts = {};
  String? _highlightText;
  bool _recentsOnly = false;
  final _listScroll = ScrollController();

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;
  Color get _field =>
      widget.dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);
  String get _game => _games[_gameIndex];

  List<String> get _filterCategories => switch (_game) {
        'ken_quiz' => quizCategoryKeys.keys.toList(),
        'kesyon_ke' => const ['dous', 'konplis', 'pikan'],
        _ => const [],
      };

  List<AdminQuestion> get _visible {
    var list = _categoryFilter == null
        ? List<AdminQuestion>.of(_items)
        : _items.where((q) => q.category == _categoryFilter).toList();
    if (_recentsOnly) {
      list = list.where((q) => _recentTexts.contains(q.questionFr)).toList();
    }
    // Resan yo an premye, apre lòd sèvè a rete.
    list.sort((a, b) {
      final ra = _recentTexts.contains(a.questionFr) ? 0 : 1;
      final rb = _recentTexts.contains(b.questionFr) ? 0 : 1;
      return ra.compareTo(rb);
    });
    return list;
  }

  String _filterLabel(String c) {
    if (_game == 'ken_quiz') {
      final key = quizCategoryKeys[c];
      return key == null ? c : t(key);
    }
    return switch (c) {
      'dous' => t('quizLevelDous'),
      'konplis' => t('quizLevelKonplis'),
      'pikan' => t('quizLevelPikan'),
      _ => c,
    };
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _listScroll.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final items = await AdminQuestionsService.instance
          .list(_game, search: _search.text.trim());
      if (mounted) {
        setState(() {
          _items = items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
    }
  }

  String _gameLabel(String game) => switch (game) {
        'vrai_amour' => t('gameVrai'),
        'kesyon_ke' => t('gameKesyon'),
        _ => t('gameQuiz'),
      };

  String _categoryLabel(AdminQuestion q) {
    final c = q.category;
    if (c == null || c.isEmpty) return '';
    if (q.game == 'ken_quiz') {
      final key = quizCategoryKeys[c];
      return key == null ? c : t(key);
    }
    return switch (c) {
      'dous' => t('quizLevelDous'),
      'konplis' => t('quizLevelKonplis'),
      'pikan' => t('quizLevelPikan'),
      _ => c,
    };
  }

  Future<void> _edit(AdminQuestion? existing) async {
    final saved = await showModalBottomSheet<AdminQuestion>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuestionEditSheet(
        dark: widget.dark,
        game: _game,
        existing: existing,
      ),
    );
    if (saved != null) {
      // Laboratwa: kesyon nouvo/modifye a parèt an premye pou
      // konfime touswit, apre aperçu jan jwè a ap wè l.
      _categoryFilter = null;
      _recentsOnly = false;
      _search.clear();
      _recentTexts.add(saved.questionFr);
      _highlightText = saved.questionFr;
      await _load();
      if (mounted) {
        // Lis la defile sou kesyon modifye a (li an premye).
        if (_listScroll.hasClients) {
          _listScroll.animateTo(0,
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOut);
        }
        _preview(saved, savedNote: true);
      }
    }
  }

  void _preview(AdminQuestion q, {bool savedNote = false}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _QuestionPreviewSheet(
        dark: widget.dark,
        question: q,
        categoryLabel: _categoryLabel(q),
        savedNote: savedNote,
      ),
    );
  }

  Future<void> _duplicate(AdminQuestion q) async {
    try {
      await AdminQuestionsService.instance.save(
        game: q.game,
        category: q.category,
        questionFr: q.questionFr,
        questionHt: q.questionHt,
        answersFr: q.answersFr,
        answersHt: q.answersHt,
        correctIndex: q.correctIndex,
      );
      _recentTexts.add(q.questionFr);
      _highlightText = q.questionFr;
      await _load();
      if (_listScroll.hasClients) {
        _listScroll.animateTo(0,
            duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }

  Future<void> _confirmDelete(AdminQuestion q) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t('adminQuestionDeleteTitle')),
        content: Text(q.questionFr),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(t('delete'), style: const TextStyle(color: _red)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AdminQuestionsService.instance.delete(q.game, q.id);
      _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 10),
          child: Row(
            children: [
              for (var i = 0; i < _games.length; i++) ...[
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      setState(() {
                        _gameIndex = i;
                        _categoryFilter = null;
                      });
                      _load();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _gameIndex == i ? _blue : _card,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _gameLabel(_games[i]),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: _gameIndex == i ? Colors.white : _fg,
                        ),
                      ),
                    ),
                  ),
                ),
                if (i < _games.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 450), _load);
                  },
                  decoration: InputDecoration(
                    hintText: t('adminQuestionSearch'),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    filled: true,
                    fillColor: _field,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: () => _edit(null),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 19),
                  label: Text(t('adminQuestionAdd'),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
        if (_filterCategories.isNotEmpty || _recentTexts.isNotEmpty)
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
              children: [
                if (_recentTexts.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _recentsOnly = !_recentsOnly),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: _recentsOnly ? _green : _card,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '★ ${t('adminQuestionRecents')}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _recentsOnly ? Colors.white : _fg,
                          ),
                        ),
                      ),
                    ),
                  ),
                for (final c in <String?>[null, ..._filterCategories])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GestureDetector(
                      onTap: () => setState(() => _categoryFilter = c),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 13, vertical: 7),
                        decoration: BoxDecoration(
                          color: _categoryFilter == c ? _blue : _card,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          c == null
                              ? t('adminQuestionAllCategories')
                              : _filterLabel(c),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: _categoryFilter == c ? Colors.white : _fg,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 8),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '${_visible.length} ${t('adminQuestionsCount')} · '
              '${t('adminQuestionsInstant')}',
              style: TextStyle(fontSize: 12.5, color: _sub),
            ),
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _failed
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(t('adminQuestionsSqlMissing'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _sub)),
                            const SizedBox(height: 14),
                            ElevatedButton(
                              onPressed: _load,
                              child: Text(t('retry')),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _visible.isEmpty
                      ? Center(
                          child: Text(t('adminQuestionsEmpty'),
                              style: TextStyle(color: _sub)))
                      : ListView.separated(
                          controller: _listScroll,
                          padding: const EdgeInsets.fromLTRB(22, 2, 22, 24),
                          itemCount: _visible.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, i) {
                            final q = _visible[i];
                            final highlighted = q.questionFr == _highlightText;
                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: _card,
                                borderRadius: BorderRadius.circular(18),
                                border: highlighted
                                    ? Border.all(color: _green, width: 2)
                                    : null,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      if (_categoryLabel(q).isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color:
                                                _blue.withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(_categoryLabel(q),
                                              style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w800,
                                                  color: _blue)),
                                        ),
                                      if (_recentTexts
                                          .contains(q.questionFr)) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 9, vertical: 3),
                                          decoration: BoxDecoration(
                                            color: _green,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                              '★ ${t('adminQuestionModified')}',
                                              style: const TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w900,
                                                  color: Colors.white)),
                                        ),
                                      ],
                                      const Spacer(),
                                      Text(
                                        q.active
                                            ? t('adminQuestionActive')
                                            : t('adminQuestionInactive'),
                                        style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: q.active ? _green : _amber),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(q.questionFr,
                                      style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: _fg)),
                                  if (q.answersFr.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      [
                                        for (var a = 0;
                                            a < q.answersFr.length;
                                            a++)
                                          '${q.correctIndex == a ? '✓ ' : ''}${q.answersFr[a]}'
                                      ].join(' · '),
                                      style: TextStyle(
                                          fontSize: 12.5, color: _sub),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      _actionButton(
                                        label: t('adminQuestionEdit'),
                                        color: _blue,
                                        onTap: () => _edit(q),
                                      ),
                                      const SizedBox(width: 8),
                                      _actionButton(
                                        label: q.active
                                            ? t('adminQuestionDisable')
                                            : t('adminQuestionEnable'),
                                        color: _amber,
                                        onTap: () async {
                                          try {
                                            await AdminQuestionsService.instance
                                                .setActive(
                                                    q.game, q.id, !q.active);
                                            _load();
                                          } catch (_) {
                                            if (mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(SnackBar(
                                                      content:
                                                          Text(t('error'))));
                                            }
                                          }
                                        },
                                      ),
                                      const SizedBox(width: 8),
                                      _actionButton(
                                        label: t('delete'),
                                        color: _red,
                                        onTap: () => _confirmDelete(q),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      _actionButton(
                                        label: t('adminQuestionTest'),
                                        color: _green,
                                        onTap: () => _preview(q),
                                      ),
                                      const SizedBox(width: 8),
                                      _actionButton(
                                        label: t('adminQuestionDuplicate'),
                                        color: _blue,
                                        onTap: () => _duplicate(q),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: Material(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 9),
            alignment: Alignment.center,
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800, color: color)),
          ),
        ),
      ),
    );
  }
}

class _QuestionEditSheet extends StatefulWidget {
  const _QuestionEditSheet({
    required this.dark,
    required this.game,
    required this.existing,
  });

  final bool dark;
  final String game;
  final AdminQuestion? existing;

  @override
  State<_QuestionEditSheet> createState() => _QuestionEditSheetState();
}

class _QuestionEditSheetState extends State<_QuestionEditSheet> {
  late final _questionFr =
      TextEditingController(text: widget.existing?.questionFr ?? '');
  late final _questionHt =
      TextEditingController(text: widget.existing?.questionHt ?? '');
  late final List<TextEditingController> _answersFr;
  late final List<TextEditingController> _answersHt;
  String? _category;
  int _correct = 0;
  bool _busy = false;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;
  Color get _field =>
      widget.dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);

  int get _answerCount => switch (widget.game) {
        'ken_quiz' => 4,
        'vrai_amour' => 5,
        _ => 0,
      };

  List<String> get _categories => switch (widget.game) {
        'ken_quiz' => quizCategoryKeys.keys.toList(),
        'kesyon_ke' => const ['dous', 'konplis', 'pikan'],
        _ => const [],
      };

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _category =
        ex?.category ?? (_categories.isNotEmpty ? _categories.first : null);
    _correct = ex?.correctIndex ?? 0;
    _answersFr = List.generate(
        _answerCount,
        (i) => TextEditingController(
            text:
                ex != null && i < ex.answersFr.length ? ex.answersFr[i] : ''));
    _answersHt = List.generate(
        _answerCount,
        (i) => TextEditingController(
            text:
                ex != null && i < ex.answersHt.length ? ex.answersHt[i] : ''));
  }

  @override
  void dispose() {
    _questionFr.dispose();
    _questionHt.dispose();
    for (final c in [..._answersFr, ..._answersHt]) {
      c.dispose();
    }
    super.dispose();
  }

  String _categoryLabel(String c) {
    if (widget.game == 'ken_quiz') {
      final key = quizCategoryKeys[c];
      return key == null ? c : t(key);
    }
    return switch (c) {
      'dous' => t('quizLevelDous'),
      'konplis' => t('quizLevelKonplis'),
      'pikan' => t('quizLevelPikan'),
      _ => c,
    };
  }

  Future<void> _save() async {
    final qFr = _questionFr.text.trim();
    final aFr = _answersFr.map((c) => c.text.trim()).toList();
    if (qFr.isEmpty || (_answerCount > 0 && aFr.any((a) => a.isEmpty))) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('adminQuestionFillAll'))));
      return;
    }
    setState(() => _busy = true);
    try {
      await AdminQuestionsService.instance.save(
        game: widget.game,
        id: widget.existing?.id,
        category: _category,
        questionFr: qFr,
        questionHt:
            _questionHt.text.trim().isEmpty ? null : _questionHt.text.trim(),
        answersFr: aFr,
        answersHt: _answersHt.map((c) => c.text.trim()).toList(),
        correctIndex: widget.game == 'ken_quiz' ? _correct : null,
      );
      if (mounted) {
        Navigator.pop(
          context,
          AdminQuestion(
            id: widget.existing?.id ?? 0,
            game: widget.game,
            category: _category,
            questionFr: qFr,
            questionHt: _questionHt.text.trim().isEmpty
                ? null
                : _questionHt.text.trim(),
            answersFr: aFr,
            answersHt: _answersHt.map((c) => c.text.trim()).toList(),
            correctIndex: widget.game == 'ken_quiz' ? _correct : null,
            active: widget.existing?.active ?? true,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
        setState(() => _busy = false);
      }
    }
  }

  Widget _fieldBox(TextEditingController controller, String label,
      {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        style: TextStyle(color: _fg),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(color: _sub),
          filled: true,
          fillColor: _field,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD8D8DE),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                widget.existing == null
                    ? t('adminQuestionAdd')
                    : t('adminQuestionEdit'),
                style: TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w900, color: _fg),
              ),
              const SizedBox(height: 16),
              if (_categories.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final c in _categories)
                        GestureDetector(
                          onTap: () => setState(() => _category = c),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: _category == c ? _blue : _field,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(_categoryLabel(c),
                                style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color:
                                        _category == c ? Colors.white : _fg)),
                          ),
                        ),
                    ],
                  ),
                ),
              if (widget.game == 'vrai_amour')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(t('adminQuestionPlaceholderHint'),
                      style: TextStyle(fontSize: 12.5, color: _sub)),
                ),
              _fieldBox(_questionFr, t('adminQuestionFr'), maxLines: 2),
              _fieldBox(_questionHt, t('adminQuestionHt'), maxLines: 2),
              for (var i = 0; i < _answerCount; i++) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.game == 'ken_quiz')
                      Padding(
                        padding: const EdgeInsets.only(top: 6, right: 8),
                        child: GestureDetector(
                          onTap: () => setState(() => _correct = i),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: _correct == i ? _green : _field,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: _correct == i
                                  ? const Icon(Icons.check_rounded,
                                      color: Colors.white, size: 20)
                                  : Text('ABCD'[i],
                                      style: TextStyle(
                                          fontWeight: FontWeight.w900,
                                          color: _fg)),
                            ),
                          ),
                        ),
                      ),
                    Expanded(
                      child: _fieldBox(
                          _answersFr[i], '${t('adminAnswerFr')} ${i + 1}'),
                    ),
                  ],
                ),
                Padding(
                  padding:
                      EdgeInsets.only(left: widget.game == 'ken_quiz' ? 46 : 0),
                  child: _fieldBox(
                      _answersHt[i], '${t('adminAnswerHt')} ${i + 1}'),
                ),
              ],
              if (widget.game == 'ken_quiz')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(t('adminQuestionCorrectHint'),
                      style: TextStyle(fontSize: 12.5, color: _sub)),
                ),
              SizedBox(
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final draft = AdminQuestion(
                      id: widget.existing?.id ?? 0,
                      game: widget.game,
                      category: _category,
                      questionFr: _questionFr.text.trim(),
                      questionHt: _questionHt.text.trim().isEmpty
                          ? null
                          : _questionHt.text.trim(),
                      answersFr: _answersFr.map((c) => c.text.trim()).toList(),
                      answersHt: _answersHt.map((c) => c.text.trim()).toList(),
                      correctIndex: widget.game == 'ken_quiz' ? _correct : null,
                      active: true,
                    );
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      backgroundColor: Colors.transparent,
                      builder: (_) => _QuestionPreviewSheet(
                        dark: widget.dark,
                        question: draft,
                        categoryLabel:
                            _category == null ? '' : _categoryLabel(_category!),
                      ),
                    );
                  },
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(t('adminQuestionTest'),
                      style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 52,
                child: ElevatedButton(
                  onPressed: _busy ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(t('save'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Laboratwa admin: aperçu kesyon an jan jwè a wè l, touswit,
/// san match. Touche yon repons: bon an vin vèt, move a wouj.
class _QuestionPreviewSheet extends StatefulWidget {
  const _QuestionPreviewSheet({
    required this.dark,
    required this.question,
    required this.categoryLabel,
    this.savedNote = false,
  });

  final bool dark;
  final AdminQuestion question;
  final String categoryLabel;
  final bool savedNote;

  @override
  State<_QuestionPreviewSheet> createState() => _QuestionPreviewSheetState();
}

class _QuestionPreviewSheetState extends State<_QuestionPreviewSheet> {
  int? _picked;

  String Function(String) get t => AppSettings.instance.t;
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;
  Color get _field =>
      widget.dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    return Container(
      constraints:
          BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4.5,
                decoration: BoxDecoration(
                  color: const Color(0xFFD8D8DE),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              widget.savedNote
                  ? t('adminQuestionSavedPreview')
                  : t('adminQuestionPreviewHint'),
              style: TextStyle(fontSize: 12.5, color: _sub),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2F7CF6), Color(0xFF7C4DFF)],
                ),
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.categoryLabel.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE91E63),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(widget.categoryLabel,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ),
                  const SizedBox(height: 12),
                  Text(q.questionFr,
                      style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w900,
                          color: Colors.white)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < q.answersFr.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: GestureDetector(
                  onTap: () => setState(() => _picked = i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 14),
                    decoration: BoxDecoration(
                      color: _picked == null
                          ? _field
                          : q.correctIndex == i
                              ? _green.withValues(alpha: 0.18)
                              : _picked == i
                                  ? _red.withValues(alpha: 0.15)
                                  : _field,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _picked != null && q.correctIndex == i
                            ? _green
                            : _picked == i
                                ? _red
                                : Colors.transparent,
                        width: 1.6,
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: _blue.withValues(alpha: 0.14),
                          child: Text(
                            i < 5 ? 'ABCDE'[i] : '${i + 1}',
                            style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: _blue),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(q.answersFr[i],
                              style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: _fg)),
                        ),
                        if (_picked != null && q.correctIndex == i)
                          const Icon(Icons.check_circle_rounded, color: _green),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
