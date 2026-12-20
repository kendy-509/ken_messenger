import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

/// Knife Hit: wou bwa k ap vire ak 8 kawòt, chak moun 8 kouto
/// sèlman, delè 1 minit, Expert + Rapide fiks (san opsyon nivo).
/// Sèvè a valide tout bagay: lanse a, touche kawòt (+10),
/// kouto kont kouto (defèt imedyat), score, gayan. Kliyan an gen
/// menm règ yo an fonksyon pi pou tès ak animasyon, men se sèvè a
/// ki deside. 0 local, 0 demo, realtime toude telefòn.
///
/// Ang yo an radian, nan repè wou a (0 = adwat, sans zegwi mont
/// paske y desann sou ekran). Kawòt yo fikse nan repè wou a;
/// kouto plante yo vire ak wou a.
class KnifeRules {
  KnifeRules._();

  static const int carrots = 8;
  static const int knivesEach = 8;
  static const int carrotPoints = 10;
  static const int durationSeconds = 60;

  /// Vitès Rapide fiks la (radian pa segonn), jan konsepsyon an.
  static const double wheelSpeed = 1.32;

  /// Tan vòl kouto a (segonn): kouto yo lwen wou a, lanse a
  /// pran tan li, presizyon an pa twò fasil.
  static const double flightSeconds = 0.30;

  /// Papòt touche: kawòt la, epi kouto kont kouto a.
  static const double carrotThreshold = 0.16;
  static const double clashThreshold = 0.12;

  /// Ang kawòt [i] nan repè wou a (8 kawòt egalman espase).
  static double carrotAngle(int i) => i * math.pi / 4 + math.pi / 8;

  /// Diferans angilè absoli ant de ang, ant 0 ak pi.
  static double angleDiff(double a, double b) {
    var d = (a - b) % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    if (d < -math.pi) d += 2 * math.pi;
    return d.abs();
  }

  /// Ang wou a nan moman [at] si li kòmanse a [startedAt] ak
  /// ang inisyal [startAngle].
  static double wheelAngleAt({
    required double startAngle,
    required DateTime startedAt,
    required DateTime at,
  }) {
    final seconds = at.difference(startedAt).inMilliseconds / 1000.0;
    return startAngle + wheelSpeed * seconds;
  }

  /// Rezilta yon lanse: [entryAngle] se pwen antre a sou ekran
  /// (pi/2 anba pou X, -pi/2 anlè pou O), [wheelAngle] ang wou a
  /// nan moman enpak la, [carrotsLeft] kawòt ki rete yo,
  /// [planted] ang kouto plante yo nan repè wou a.
  static KnifeThrowResult resolveThrow({
    required double entryAngle,
    required double wheelAngle,
    required List<bool> carrotsLeft,
    required List<double> planted,
  }) {
    final hit = entryAngle - wheelAngle;
    // Kouto kont kouto an premye: depi lam yo touche, defèt.
    for (final p in planted) {
      if (angleDiff(hit, p) <= clashThreshold) {
        return KnifeThrowResult(
          kind: KnifeThrowKind.clash,
          angle: hit,
          carrotIndex: null,
        );
      }
    }
    for (var i = 0; i < carrots; i++) {
      if (i < carrotsLeft.length &&
          carrotsLeft[i] &&
          angleDiff(hit, carrotAngle(i)) <= carrotThreshold) {
        return KnifeThrowResult(
          kind: KnifeThrowKind.carrot,
          angle: hit,
          carrotIndex: i,
        );
      }
    }
    return KnifeThrowResult(
      kind: KnifeThrowKind.planted,
      angle: hit,
      carrotIndex: null,
    );
  }

  /// Gayan an lè pati a fini nòmalman: pi gwo score a, oswa
  /// null si egalite.
  static bool? winnerIsX(int scoreX, int scoreO) =>
      scoreX == scoreO ? null : scoreX > scoreO;
}

enum KnifeThrowKind { planted, carrot, clash }

class KnifeThrowResult {
  const KnifeThrowResult({
    required this.kind,
    required this.angle,
    required this.carrotIndex,
  });

  final KnifeThrowKind kind;

  /// Ang enpak la nan repè wou a.
  final double angle;
  final int? carrotIndex;
}

/// Eta Knife Hit la jan sèvè a voye l (RPC knife_view/ready/throw).
class KnifeState {
  const KnifeState({
    required this.phase,
    required this.iAmX,
    required this.myTurn,
    required this.readyX,
    required this.readyO,
    required this.carrotsLeft,
    required this.knivesX,
    required this.knivesO,
    required this.scoreX,
    required this.scoreO,
    required this.thrownX,
    required this.thrownO,
    required this.startAngle,
    required this.startedAt,
    required this.deadline,
    required this.serverNow,
    required this.lastEvent,
    required this.lastAngle,
    required this.lastByX,
    required this.lastCarrot,
    required this.seq,
    required this.winnerIsMe,
    required this.finishedGame,
  });

  /// 'menu' | 'active' | 'done'
  final String phase;
  final bool iAmX;
  final bool myTurn;
  final bool readyX;
  final bool readyO;
  final List<bool> carrotsLeft;

  /// Ang kouto plante yo nan repè wou a, chak bò.
  final List<double> knivesX;
  final List<double> knivesO;
  final int scoreX;
  final int scoreO;
  final int thrownX;
  final int thrownO;
  final double startAngle;
  final DateTime? startedAt;
  final DateTime? deadline;

  /// Lè sèvè a nan moman vi a: kliyan an korije revèy li sou li
  /// pou wou a vire menm jan sou toude telefòn yo.
  final DateTime serverNow;

  /// 'start','ready','planted','carrot','clash','time_up','done',''
  final String lastEvent;
  final double? lastAngle;
  final bool? lastByX;
  final int? lastCarrot;
  final int seq;
  final bool? winnerIsMe;
  final bool finishedGame;

  bool get isMenu => phase == 'menu';
  bool get isActive => phase == 'active';
  bool get iAmReady => iAmX ? readyX : readyO;
  bool get otherReady => iAmX ? readyO : readyX;
  int get myScore => iAmX ? scoreX : scoreO;
  int get otherScore => iAmX ? scoreO : scoreX;
  int get myThrown => iAmX ? thrownX : thrownO;
  int get otherThrown => iAmX ? thrownO : thrownX;
  int get myLeft => KnifeRules.knivesEach - myThrown;
  int get otherLeft => KnifeRules.knivesEach - otherThrown;

  /// Gayan reyèl la pou ekran an: lè pati a fini sou score la
  /// (8 kouto fini oswa tan fini), se score la ki deside, pa
  /// winner_id a — foto 2026-12-20: 30 kont 20, ekran an te di
  /// advèsè a genyen. Kouto kont kouto sèlman rete defèt imedyat
  /// sèvè a deside, menm ak plis pwen.
  bool? get effectiveWinnerIsMe {
    if (!finishedGame) return winnerIsMe;
    if (lastEvent == 'clash') return winnerIsMe;
    if (myScore == otherScore) return null;
    return myScore > otherScore;
  }

  List<double> get myKnives => iAmX ? knivesX : knivesO;
  List<double> get otherKnives => iAmX ? knivesO : knivesX;

  static List<double> _angles(dynamic raw) =>
      (raw as List? ?? const []).map((e) => (e as num).toDouble()).toList();

  static DateTime? _time(dynamic raw) =>
      raw == null ? null : DateTime.tryParse(raw.toString())?.toUtc();

  factory KnifeState.fromJson(Map<String, dynamic> j) {
    final carrots =
        (j['carrots_left'] as List? ?? const []).map((e) => e == true).toList();
    while (carrots.length < KnifeRules.carrots) {
      carrots.add(true);
    }
    return KnifeState(
      phase: (j['phase'] ?? 'menu').toString(),
      iAmX: j['i_am_x'] == true,
      myTurn: j['my_turn'] == true,
      readyX: j['ready_x'] == true,
      readyO: j['ready_o'] == true,
      carrotsLeft: carrots.take(KnifeRules.carrots).toList(),
      knivesX: _angles(j['knives_x']),
      knivesO: _angles(j['knives_o']),
      scoreX: (j['score_x'] as num?)?.toInt() ?? 0,
      scoreO: (j['score_o'] as num?)?.toInt() ?? 0,
      thrownX: (j['thrown_x'] as num?)?.toInt() ?? 0,
      thrownO: (j['thrown_o'] as num?)?.toInt() ?? 0,
      startAngle: (j['start_angle'] as num?)?.toDouble() ?? 0,
      startedAt: _time(j['started_at']),
      deadline: _time(j['deadline']),
      serverNow: _time(j['server_now']) ?? DateTime.now().toUtc(),
      lastEvent: (j['last_event'] ?? '').toString(),
      lastAngle: (j['last_angle'] as num?)?.toDouble(),
      lastByX: j['last_by_x'] as bool?,
      lastCarrot: (j['last_carrot'] as num?)?.toInt(),
      seq: (j['seq'] as num?)?.toInt() ?? 0,
      winnerIsMe: j['winner_is_me'] as bool?,
      finishedGame: j['finished'] == true,
    );
  }
}

class KnifeService {
  KnifeService._();
  static final KnifeService instance = KnifeService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<KnifeState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return KnifeState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<KnifeState> view(String sessionId) =>
      _rpc('knife_view', {'p_session_id': sessionId});

  /// Bouton JOUER meni an: lè toude pare, kont a rebou a epi
  /// minit la kòmanse sou sèvè a.
  Future<KnifeState> ready(String sessionId) =>
      _rpc('knife_ready', {'p_session_id': sessionId});

  /// Lanse a: kliyan an voye entansyon an sèlman, sèvè a kalkile
  /// enpak la, kawòt la, kouto-kouto a, score la ak gayan an.
  /// [pressedAtMs] se moman peze a sou revèy sèvè a (kliyan an
  /// deja korije revèy li sou server_now): sèvè a kalkile enpak
  /// la sou moman peze a, pa sou moman demann lan rive a, konsa
  /// kawòt ou vize a se li ou frape. Si SQL la poko kouri, ansyen
  /// apèl la pran relè a pou jwèt la pa janm bloke.
  Future<KnifeState> throwKnife(String sessionId, {int? pressedAtMs}) async {
    try {
      return await _rpc('knife_throw', {
        'p_session_id': sessionId,
        'p_pressed_at_ms': pressedAtMs,
      });
    } on PostgrestException catch (e) {
      // SQL la poko kouri sèlman: lòt erè yo (pa tou ou, elatriye)
      // monte jan yo ye a, san dezyèm apèl initil.
      if (!e.message.contains('p_pressed_at_ms') &&
          !e.message.contains('knife_throw')) {
        rethrow;
      }
      return _rpc('knife_throw', {'p_session_id': sessionId});
    }
  }

  /// Fèmen pati a lè minit la fini (sèvè a verifye lè a vre).
  Future<KnifeState> finish(String sessionId) =>
      _rpc('knife_finish', {'p_session_id': sessionId});
}
