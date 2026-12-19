import 'package:supabase_flutter/supabase_flutter.dart';

/// Ken Ludo: Ludo klasik 2 jwè, 4 pyon chak, nan Amis epi Couple.
/// Dez la soti SOU SÈVÈ a (RPC ludo_roll), sèvè a verifye tou,
/// mouvman legal, kaptire, kaz sekirite, blòk, fini egzak, gayan.
/// Kliyan an gen menm règ yo an fonksyon pi pou tès ak afichaj
/// (pyon legal yo limen), men se sèvè a ki deside tout bagay.
/// 0 local, 0 demo: eta a sou sèvè a, realtime toude telefòn.
///
/// Pwogrè yon pyon: -1 = baz, 0 = kaz depa, 1..50 = wout prensipal,
/// 51..55 = kolòn lakay, 56 = fini lakay (egzakteman).
class LudoRules {
  LudoRules._();

  static const int base = -1;
  static const int finished = 56;
  static const int trackLength = 52;

  /// Dekalaj kaz depa sou wout la: X anwo agòch (0), O anba adwat (26).
  static int offsetOf(bool isX) => isX ? 0 : 26;

  /// Kaz sekirite yo (absoli sou wout la): 4 depa yo + 4 zetwal yo.
  static const Set<int> safeCells = {0, 8, 13, 21, 26, 34, 39, 47};

  /// Pozisyon absoli sou wout la, oswa null si pyon an pa sou wout la.
  static int? absoluteCell(bool isX, int progress) {
    if (progress < 0 || progress > 50) return null;
    return (offsetOf(isX) + progress) % trackLength;
  }

  static bool isSafe(bool isX, int progress) {
    final cell = absoluteCell(isX, progress);
    return cell != null && safeCells.contains(cell);
  }

  /// Konbyen pyon [pawns] ki sou kaz absoli [cell] la.
  static int _countOn(List<int> pawns, bool isX, int cell) {
    var n = 0;
    for (final p in pawns) {
      if (absoluteCell(isX, p) == cell) n++;
    }
    return n;
  }

  /// Èske pyon [pawn] jwè a ka bouje ak dez [dice]?
  /// [mine]/[theirs]: pwogrè 4 pyon chak bò.
  static bool canMove({
    required List<int> mine,
    required List<int> theirs,
    required bool iAmX,
    required int pawn,
    required int dice,
  }) {
    if (pawn < 0 || pawn > 3 || dice < 1 || dice > 6) return false;
    final from = mine[pawn];
    if (from == finished) return false;
    if (from == base) {
      if (dice != 6) return false;
      // Soti sou kaz depa a: blòk advèsè sou depa a bloke soti a.
      final start = offsetOf(iAmX);
      return _countOn(theirs, !iAmX, start) < 2;
    }
    final to = from + dice;
    if (to > finished) return false; // fini egzakteman sèlman
    // Blòk advèsè (2+ pyon menm koulè) pa ka pase ni tonbe sou li.
    for (var step = from + 1; step <= to; step++) {
      final cell = absoluteCell(iAmX, step);
      if (cell != null && _countOn(theirs, !iAmX, cell) >= 2) return false;
    }
    return true;
  }

  /// Lis pyon legal yo pou dez la.
  static List<int> legalPawns({
    required List<int> mine,
    required List<int> theirs,
    required bool iAmX,
    required int dice,
  }) => [
    for (var i = 0; i < 4; i++)
      if (canMove(mine: mine, theirs: theirs, iAmX: iAmX, pawn: i, dice: dice))
        i,
  ];

  /// Aplike yon mouvman legal: retounen nouvo pwogrè toude bò,
  /// si gen kaptire, si pyon an fini, si jwè a genyen.
  static LudoMoveResult applyMove({
    required List<int> mine,
    required List<int> theirs,
    required bool iAmX,
    required int pawn,
    required int dice,
  }) {
    final newMine = List<int>.from(mine);
    final newTheirs = List<int>.from(theirs);
    final from = mine[pawn];
    final to = from == base ? 0 : from + dice;
    newMine[pawn] = to;
    var captured = false;
    final cell = absoluteCell(iAmX, to);
    if (cell != null && !safeCells.contains(cell)) {
      for (var i = 0; i < 4; i++) {
        if (absoluteCell(!iAmX, newTheirs[i]) == cell) {
          newTheirs[i] = base;
          captured = true;
        }
      }
    }
    final pawnFinished = to == finished;
    final won = newMine.every((p) => p == finished);
    return LudoMoveResult(
      mine: newMine,
      theirs: newTheirs,
      captured: captured,
      pawnFinished: pawnFinished,
      won: won,
      // Tou anplis: dez 6, kaptire, oswa pyon fini (pa si pati a fini).
      extraTurn: !won && (dice == 6 || captured || pawnFinished),
    );
  }
}

class LudoMoveResult {
  const LudoMoveResult({
    required this.mine,
    required this.theirs,
    required this.captured,
    required this.pawnFinished,
    required this.won,
    required this.extraTurn,
  });

  final List<int> mine;
  final List<int> theirs;
  final bool captured;
  final bool pawnFinished;
  final bool won;
  final bool extraTurn;
}

/// Eta Ludo a jan sèvè a voye l (RPC ludo_view/roll/move).
class LudoState {
  const LudoState({
    required this.pawnsX,
    required this.pawnsO,
    required this.dice,
    required this.phase,
    required this.iAmX,
    required this.myTurn,
    required this.legal,
    required this.lastEvent,
    required this.lastDice,
    required this.seq,
    required this.winnerIsMe,
    required this.finishedGame,
  });

  final List<int> pawnsX;
  final List<int> pawnsO;

  /// Dez k ap tann mouvman an (phase 'move'), oswa null.
  final int? dice;

  /// 'roll' | 'move' | 'done'
  final String phase;
  final bool iAmX;
  final bool myTurn;

  /// Pwon legal mwen yo (sèlman lè se tou mwen epi phase 'move').
  final List<int> legal;

  /// Dènye evènman: 'start','rolled','moved','captured','extra',
  /// 'no_move','three_six','pawn_home','won','' (anyen).
  final String lastEvent;

  /// Dènye dez ki te woule a (pou afichaj toude bò).
  final int? lastDice;

  /// Nimewo sekans mouvman an (animasyon + dedoublon).
  final int seq;
  final bool? winnerIsMe;
  final bool finishedGame;

  List<int> get myPawns => iAmX ? pawnsX : pawnsO;
  List<int> get otherPawns => iAmX ? pawnsO : pawnsX;
  int get myHome => myPawns.where((p) => p == LudoRules.finished).length;
  int get otherHome => otherPawns.where((p) => p == LudoRules.finished).length;

  static List<int> _pawns(dynamic raw) {
    final list = (raw as List? ?? const [])
        .map((e) => (e as num).toInt())
        .toList();
    while (list.length < 4) {
      list.add(LudoRules.base);
    }
    return list.take(4).toList();
  }

  factory LudoState.fromJson(Map<String, dynamic> j) => LudoState(
    pawnsX: _pawns(j['pawns_x']),
    pawnsO: _pawns(j['pawns_o']),
    dice: (j['dice'] as num?)?.toInt(),
    phase: (j['phase'] ?? 'roll').toString(),
    iAmX: j['i_am_x'] == true,
    myTurn: j['my_turn'] == true,
    legal: (j['legal'] as List? ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
    lastEvent: (j['last_event'] ?? '').toString(),
    lastDice: (j['last_dice'] as num?)?.toInt(),
    seq: (j['seq'] as num?)?.toInt() ?? 0,
    winnerIsMe: j['winner_is_me'] as bool?,
    finishedGame: j['finished'] == true,
  );
}

class LudoService {
  LudoService._();
  static final LudoService instance = LudoService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<LudoState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return LudoState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<LudoState> view(String sessionId) =>
      _rpc('ludo_view', {'p_session_id': sessionId});

  /// Dez la woule SOU SÈVÈ a: telefòn lan pa janm chwazi chif la.
  Future<LudoState> roll(String sessionId) =>
      _rpc('ludo_roll', {'p_session_id': sessionId});

  Future<LudoState> move(String sessionId, int pawn) =>
      _rpc('ludo_move', {'p_session_id': sessionId, 'p_pawn': pawn});
}
