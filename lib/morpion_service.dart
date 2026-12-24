import 'package:supabase_flutter/supabase_flutter.dart';

/// Morpion 5: tab 10x10, X kont O, premye ki aliyen 5 genyen
/// (orizantal, vètikal, dyagonal). 1v1 an tan reyèl sèlman —
/// okenn bot, okenn demo, okenn local. Sèvè a valide chak kou
/// (RPC morpion_move), RLS patisipan sèlman, envitasyon/revanj/
/// kite pase pa game_sessions jan lòt jwèt yo fè l.
class MorpionRules {
  MorpionRules._();

  static const int size = 10;
  static const int cells = size * size;
  static const int winLength = 5;
  static const String emptyBoard =
      '....................................................................................................';

  /// Liy gayan 5 kaz ki pase nan [cell] pou [mark], oswa null.
  /// Menm règ la sou sèvè a (SQL morpion_move) — kliyan an sèvi
  /// ak li pou tès ak afichaj, se sèvè a ki deside.
  static List<int>? winningLineThrough(String board, int cell, String mark) {
    if (board.length != cells || cell < 0 || cell >= cells) return null;
    if (board[cell] != mark) return null;
    final row = cell ~/ size;
    final col = cell % size;
    const dirs = [
      [0, 1],
      [1, 0],
      [1, 1],
      [1, -1],
    ];
    for (final d in dirs) {
      final line = <int>[cell];
      for (final sign in [1, -1]) {
        var r = row + d[0] * sign;
        var c = col + d[1] * sign;
        while (r >= 0 &&
            r < size &&
            c >= 0 &&
            c < size &&
            board[r * size + c] == mark) {
          line.add(r * size + c);
          r += d[0] * sign;
          c += d[1] * sign;
        }
      }
      if (line.length >= winLength) {
        line.sort();
        // Kenbe 5 kaz kontini ki gen [cell] ladan yo.
        final idx = line.indexOf(cell);
        var start = idx - (winLength - 1);
        if (start < 0) start = 0;
        if (start + winLength > line.length) {
          start = line.length - winLength;
        }
        return line.sublist(start, start + winLength);
      }
    }
    return null;
  }

  static bool isDraw(String board) =>
      board.length == cells && !board.contains('.');
}

/// Eta Morpion an jan sèvè a voye l (RPC morpion_view/move).
class MorpionState {
  const MorpionState({
    required this.board,
    required this.winningLine,
    required this.lastCell,
    required this.seq,
    required this.status,
    required this.turnId,
    required this.winnerId,
  });

  final String board;
  final List<int>? winningLine;
  final int? lastCell;
  final int seq;
  final String status;
  final String? turnId;
  final String? winnerId;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  int countOf(String mark) => mark.allMatches(board).length;

  factory MorpionState.fromJson(Map<String, dynamic> json) {
    final rawBoard = (json['board'] ?? '').toString();
    final board = rawBoard.length == MorpionRules.cells
        ? rawBoard
            .split('')
            .map((c) => 'XO.'.contains(c) ? c : '.')
            .join()
        : MorpionRules.emptyBoard;
    final rawLine = json['winning_line'];
    return MorpionState(
      board: board,
      winningLine: rawLine is List
          ? rawLine.map((e) => (e as num).toInt()).toList()
          : null,
      lastCell: (json['last_cell'] as num?)?.toInt(),
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '').toString(),
      turnId: json['turn_id']?.toString(),
      winnerId: json['winner_id']?.toString(),
    );
  }
}

class MorpionService {
  MorpionService._();
  static final MorpionService instance = MorpionService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<MorpionState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return MorpionState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<MorpionState> view(String sessionId) =>
      _rpc('morpion_view', {'p_session_id': sessionId});

  Future<MorpionState> move(String sessionId, int cell) =>
      _rpc('morpion_move', {'p_session_id': sessionId, 'p_cell': cell});
}
