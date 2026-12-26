import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

/// Ken Duel Twati: jwèt tir 1v1 an tan reyèl anndan diskisyon
/// an, menm règ Morpion/Katapilt yo — envitasyon, aksepte,
/// antre dirèk nan batay la san lobby, mikwo LiveKit. De twati
/// fas a fas, chak jwè deplase sou twati pa l, li kache dèyè
/// kes/tank/miray, li vize epi li tire. Sèvè a valide chak
/// mouvman ak chak tir (RPC duel_move/duel_shoot: vitès, rechaj
/// 0,55 s, ang, raycast, domaj, manch, viktwa), RLS patisipan
/// sèlman, envitasyon/revanj/kite pase pa game_sessions.
class DuelRules {
  DuelRules._();

  static const double sceneW = 1280;
  static const double sceneH = 720;
  static const double roofTop = 500;
  static const double leftRoofX = 40;
  static const double rightRoofX = 740;
  static const double roofW = 500;
  static const double maxPos = 360;
  static const double playerW = 46;
  static const double playerH = 96;
  static const double crouchH = 58;
  static const double moveSpeed = 330;
  static const double reloadSeconds = 0.55;
  static const int startHp = 100;
  static const int bulletDamage = 34;
  static const int barrelDamage = 50;
  static const double barrelRadius = 150;
  static const int winsNeeded = 4;
  static const double jumpHeight = 118;
  static const double jumpSeconds = 0.68;

  /// Wotè sote a (0 atè, jumpHeight nan pik la), parabòl dous.
  static double jumpOffset(double t) {
    final f = (t / jumpSeconds).clamp(0.0, 1.0).toDouble();
    return jumpHeight * 4 * f * (1 - f);
  }

  static const double minAngle = -35;
  static const double maxAngle = 55;

  static double clampPos(double pos) => pos.clamp(0, maxPos).toDouble();

  /// Sant pèsonaj la nan sèn nan. X toujou agoch, O adwat;
  /// pozisyon an mezire depi bò dèyè twati a vè mitan an.
  static double playerCx(bool x, double pos) =>
      x ? 120 + clampPos(pos) : sceneW - 120 - clampPos(pos);

  static ({double x, double y}) gun(bool x, double pos, {double jump = 0}) {
    final facing = x ? 1 : -1;
    return (
      x: playerCx(x, pos) + facing * 34,
      y: roofTop - 62 - jump.clamp(0, jumpHeight).toDouble()
    );
  }

  /// Pwoteksyon yo sou chak twati (kes, miray, tank dlo),
  /// an rektang sèn. Bò dwat la se miwa bò goch la.
  static List<({double x, double y, double w, double h, String kind})> covers(
      bool left) {
    final base = <({double x, double y, double w, double h, String kind})>[
      (x: 150, y: 338, w: 116, h: 72, kind: 'tank'),
      (x: 270, y: 408, w: 84, h: 92, kind: 'crate'),
      (x: 392, y: 388, w: 34, h: 112, kind: 'wall'),
    ];
    if (left) return base;
    return base
        .map((c) => (
              x: sceneW - c.x - c.w,
              y: c.y,
              w: c.w,
              h: c.h,
              kind: c.kind,
            ))
        .toList();
  }

  /// Barik gaz la sou chak twati, bò mitan an.
  static ({double x, double y}) barrel(bool left) =>
      left ? (x: 512, y: roofTop - 30) : (x: sceneW - 512, y: roofTop - 30);

  static bool _inRect(
          double px, double py, double x, double y, double w, double h) =>
      px >= x && px <= x + w && py >= y && py <= y + h;

  /// Raycast yon bal: premye enpak la (pwoteksyon, barik,
  /// pèsonaj, twati, deyò) ak domaj li fè sou chak bò.
  /// Menm kalkil ak sèvè a (pa 6 px, bal dwat rapid).
  static DuelHit raycast({
    required bool byX,
    required double angleDeg,
    required double posX,
    required double posO,
    required bool barrelX,
    required bool barrelO,
    bool crouchX = false,
    bool crouchO = false,
    double jumpX = 0,
    double jumpO = 0,
  }) {
    final fromPos = byX ? posX : posO;
    final origin = gun(byX, fromPos, jump: byX ? jumpX : jumpO);
    final facing = byX ? 1 : -1;
    final ang = angleDeg.clamp(minAngle, maxAngle) * math.pi / 180;
    final dx = math.cos(ang) * facing;
    final dy = -math.sin(ang);
    var px = origin.x;
    var py = origin.y;
    for (var i = 0; i < 260; i++) {
      px += dx * 6;
      py += dy * 6;
      // Barik yo (eksplozyon: domaj sou tou de bò yo selon distans).
      for (final left in [true, false]) {
        final alive = left ? barrelX : barrelO;
        if (!alive) continue;
        final b = barrel(left);
        final ddx = px - b.x;
        final ddy = py - b.y;
        if (ddx * ddx + ddy * ddy <= 30 * 30) {
          int dmg(bool xSide) {
            final cx = playerCx(xSide, xSide ? posX : posO);
            final dist = math
                .sqrt(math.pow(cx - b.x, 2) + math.pow(roofTop - 48 - b.y, 2));
            if (dist >= barrelRadius) return 0;
            return (barrelDamage * (1 - dist / barrelRadius)).round();
          }

          return DuelHit(
            kind: 'barrel',
            x: b.x,
            y: b.y,
            damageX: dmg(true),
            damageO: dmg(false),
            barrelLeft: left,
          );
        }
      }
      // Pèsonaj advèsè a (pa pwòp pèsonaj tirè a).
      final targetX = !byX;
      final tcx = playerCx(targetX, targetX ? posX : posO);
      final targetH = (targetX ? crouchX : crouchO) ? crouchH : playerH;
      final targetJump =
          (targetX ? jumpX : jumpO).clamp(0, jumpHeight).toDouble();
      if (_inRect(px, py, tcx - playerW / 2, roofTop - targetJump - targetH,
          playerW, targetH)) {
        return DuelHit(
          kind: 'player',
          x: px,
          y: py,
          damageX: targetX ? bulletDamage : 0,
          damageO: targetX ? 0 : bulletDamage,
        );
      }
      // Pwoteksyon yo toude bò.
      for (final left in [true, false]) {
        for (final c in covers(left)) {
          if (_inRect(px, py, c.x, c.y, c.w, c.h)) {
            return DuelHit(kind: c.kind, x: px, y: py);
          }
        }
      }
      // Twati yo ak deyò sèn nan.
      final onRoof = (px >= leftRoofX && px <= leftRoofX + roofW) ||
          (px >= rightRoofX && px <= rightRoofX + roofW);
      if (onRoof && py >= roofTop) {
        return DuelHit(kind: 'roof', x: px, y: roofTop);
      }
      if (px < -20 || px > sceneW + 20 || py < -60 || py > sceneH + 20) {
        return DuelHit(kind: 'out', x: px, y: py);
      }
    }
    return DuelHit(kind: 'out', x: px, y: py);
  }
}

class DuelHit {
  const DuelHit({
    required this.kind,
    required this.x,
    required this.y,
    this.damageX = 0,
    this.damageO = 0,
    this.barrelLeft,
  });
  final String kind; // player | barrel | crate | wall | tank | roof | out
  final double x;
  final double y;
  final int damageX;
  final int damageO;
  final bool? barrelLeft;
}

/// Yon tir sèvè a valide: kliyan an anime l an tan reyèl.
class DuelShot {
  const DuelShot({
    required this.seq,
    required this.byX,
    required this.angle,
    required this.fromPos,
    this.fromJump = 0,
  });
  final int seq;
  final bool byX;
  final double angle;
  final double fromPos;
  final double fromJump;

  factory DuelShot.fromJson(Map<String, dynamic> json) => DuelShot(
        seq: (json['seq'] as num?)?.toInt() ?? 0,
        byX: json['by_x'] == true,
        angle: (json['angle'] as num?)?.toDouble() ?? 0,
        fromPos: (json['from_pos'] as num?)?.toDouble() ?? 0,
        fromJump: (json['from_jump'] as num?)?.toDouble() ?? 0,
      );
}

/// Eta Duel la jan sèvè a voye l (RPC duel_view/move/shoot).
class DuelState {
  const DuelState({
    required this.posX,
    required this.posO,
    required this.hpX,
    required this.hpO,
    required this.winsX,
    required this.winsO,
    required this.round,
    required this.barrelX,
    required this.barrelO,
    this.crouchX = false,
    this.crouchO = false,
    this.jumpX = 0,
    this.jumpO = 0,
    required this.lastShot,
    required this.seq,
    required this.status,
    required this.winnerId,
  });

  final double posX;
  final double posO;
  final int hpX;
  final int hpO;
  final int winsX;
  final int winsO;
  final int round;
  final bool barrelX;
  final bool barrelO;
  final bool crouchX;
  final bool crouchO;
  final double jumpX;
  final double jumpO;
  final DuelShot? lastShot;
  final int seq;
  final String status;
  final String? winnerId;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  factory DuelState.fromJson(Map<String, dynamic> json) {
    final rawShot = json['last_shot'];
    return DuelState(
      posX: (json['pos_x'] as num?)?.toDouble() ?? 0,
      posO: (json['pos_o'] as num?)?.toDouble() ?? 0,
      hpX: (json['hp_x'] as num?)?.toInt() ?? DuelRules.startHp,
      hpO: (json['hp_o'] as num?)?.toInt() ?? DuelRules.startHp,
      winsX: (json['wins_x'] as num?)?.toInt() ?? 0,
      winsO: (json['wins_o'] as num?)?.toInt() ?? 0,
      round: (json['round'] as num?)?.toInt() ?? 1,
      barrelX: json['barrel_x'] != false,
      barrelO: json['barrel_o'] != false,
      crouchX: json['crouch_x'] == true,
      crouchO: json['crouch_o'] == true,
      jumpX: (json['jump_x'] as num?)?.toDouble() ?? 0,
      jumpO: (json['jump_o'] as num?)?.toDouble() ?? 0,
      lastShot: rawShot is Map
          ? DuelShot.fromJson(Map<String, dynamic>.from(rawShot))
          : null,
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '').toString(),
      winnerId: json['winner_id']?.toString(),
    );
  }

  /// Eta kòmansman an (tès widget sèlman, okenn apèl sèvè).
  factory DuelState.fresh() => const DuelState(
        posX: 60,
        posO: 60,
        hpX: DuelRules.startHp,
        hpO: DuelRules.startHp,
        winsX: 1,
        winsO: 0,
        round: 2,
        barrelX: true,
        barrelO: true,
        lastShot: null,
        seq: 1,
        status: 'active',
        winnerId: null,
      );
}

class DuelService {
  DuelService._();
  static final DuelService instance = DuelService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<DuelState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return DuelState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<DuelState> view(String sessionId) =>
      _rpc('duel_view', {'p_session_id': sessionId});

  Future<DuelState> move(String sessionId, double pos,
          {bool crouch = false, double jump = 0}) =>
      _rpc('duel_move', {
        'p_session_id': sessionId,
        'p_pos': pos,
        'p_crouch': crouch,
        'p_jump': jump,
      });

  Future<DuelState> shoot(String sessionId, double angle) =>
      _rpc('duel_shoot', {'p_session_id': sessionId, 'p_angle': angle});
}
