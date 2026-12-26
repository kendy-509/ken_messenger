import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

/// Katapilt Kay anndan Ken Messenger: menm konsepsyon Kendy te
/// apwouve a (landscape, tan reyèl san tou pa tou, vize dous ak
/// liy pwentiye, boulet rapid, destriksyon blok pa blok), men
/// 1v1 an tan reyèl sèlman — okenn bot, okenn local. Apre
/// envitasyon an aksepte, antre dirèk nan batay la san lobby.
/// Sèvè a valide chak tir (RPC katapilt_shoot: minisyon, rechaj
/// 0,95 s, ang/fòs, trajectoire, domaj, viktwa), RLS patisipan
/// sèlman, envitasyon/revanj/kite pase pa game_sessions jan
/// Morpion an fè l.
class KatapiltRules {
  KatapiltRules._();

  // Menm mezi ak konsepsyon an: sèn 1280x720.
  static const double sceneW = 1280;
  static const double sceneH = 720;
  static const double gravity = 864;
  static const double groundY = 690;
  static const double blockW = 34;
  static const double blockH = 31;
  static const double platformTop = 578;
  static const double slabTop = platformTop - 7 * blockH;
  static const List<String> layout = [
    'B...B',
    'SSSSS',
    'WnWnW',
    'WWWWW',
    'nWWWn',
    'WWWWW',
    'SWdWS',
    'SSSSS',
  ];
  static const Map<String, double> blockHp = {
    'B': 56,
    'S': 72,
    'W': 42,
    'n': 32,
    'd': 44,
  };
  static const double reloadSeconds = 0.95;
  static const double pullMax = 212;
  static const double powerScale = 5.07;
  static const int startNormal = 24;
  static const int startFire = 3;
  static const int startBoom = 2;
  static const int startShield = 2;
  static const double shieldSeconds = 7;

  /// Blok yo nan lòd layout la (sèlman sa ki egziste).
  static List<KatapiltBlockDef> get blocks {
    final out = <KatapiltBlockDef>[];
    for (var row = 0; row < layout.length; row++) {
      final line = layout[row];
      for (var col = 0; col < line.length; col++) {
        final ch = line[col];
        if (ch == '.') continue;
        out.add(
          KatapiltBlockDef(col: col, row: row, type: ch, maxHp: blockHp[ch]!),
        );
      }
    }
    return out;
  }

  static double get totalHp => blocks.fold(0.0, (sum, b) => sum + b.maxHp);

  static double towerCx(bool left) => left ? 185 : sceneW - 185;

  /// Pozisyon blok [b] nan sèn nan pou bò [left] la.
  static ({double x, double y}) blockPos(KatapiltBlockDef b, bool left) {
    final cx = towerCx(left);
    return (
      x: cx - 2.5 * blockW + b.col * blockW,
      y: platformTop - (8 - b.row) * blockH,
    );
  }

  static ({double x, double y}) launchOrigin(bool left) {
    final facing = left ? 1 : -1;
    return (x: towerCx(left) + facing * 36, y: slabTop - 66);
  }

  /// Vitès apati ang (degre) + fòs (0..100), menm jan ak
  /// konsepsyon an: vitès maksimòm = pullMax * powerScale.
  static ({double vx, double vy}) velocity(
    bool left,
    double angleDeg,
    double powerPct,
  ) {
    final facing = left ? 1 : -1;
    final speed = (powerPct.clamp(0, 100) / 100) * pullMax * powerScale;
    final ang = angleDeg.clamp(6, 82) * math.pi / 180;
    return (vx: math.cos(ang) * speed * facing, vy: -math.sin(ang) * speed);
  }

  /// Trajectoire a: pwen yo + premye enpak la (blok/platfòm/lak/
  /// tè/deyò), menm fizik ak sèvè a (pa 1/60, reyon 13).
  static KatapiltTrajectory trajectory(
    bool left,
    double angleDeg,
    double powerPct, {
    List<double>? hpLeft,
    List<double>? hpRight,
  }) {
    final origin = launchOrigin(left);
    final vel = velocity(left, angleDeg, powerPct);
    var x = origin.x;
    var y = origin.y;
    final vx = vel.vx;
    var vy = vel.vy;
    const dt = 1 / 60;
    final pts = <({double x, double y})>[];
    for (var i = 0; i < 340; i++) {
      vy += gravity * dt;
      x += vx * dt;
      y += vy * dt;
      if (i % 2 == 0) pts.add((x: x, y: y));
      final hit = collide(x, y, 13, hpLeft: hpLeft, hpRight: hpRight);
      if (hit != null || x < -80 || x > sceneW + 80 || y > sceneH + 60) {
        return KatapiltTrajectory(
          points: pts,
          hitKind: hit?.kind ?? 'out',
          hitX: hit?.x ?? x,
          hitY: hit?.y ?? y,
          hitLeft: hit?.left,
        );
      }
    }
    return KatapiltTrajectory(
      points: pts,
      hitKind: 'out',
      hitX: x,
      hitY: y,
      hitLeft: null,
    );
  }

  static ({String kind, double x, double y, bool? left})? collide(
    double x,
    double y,
    double r, {
    List<double>? hpLeft,
    List<double>? hpRight,
  }) {
    for (final left in [true, false]) {
      final hp = left ? hpLeft : hpRight;
      final defs = blocks;
      for (var i = 0; i < defs.length; i++) {
        if (hp != null && i < hp.length && hp[i] <= 0) continue;
        final p = blockPos(defs[i], left);
        final nx = x.clamp(p.x, p.x + blockW);
        final ny = y.clamp(p.y, p.y + blockH);
        final dx = x - nx;
        final dy = y - ny;
        if (dx * dx + dy * dy <= r * r) {
          return (kind: 'block', x: nx, y: ny, left: left);
        }
      }
    }
    for (final left in [true, false]) {
      final cx = towerCx(left);
      if (x > cx - 118 &&
          x < cx + 118 &&
          y + r > platformTop &&
          y < platformTop + 64) {
        return (kind: 'platform', x: x, y: platformTop, left: left);
      }
    }
    final lx = (x - 640) / 250;
    final ly = (y - 656) / 27;
    if (lx * lx + ly * ly <= 1 && y > 648) {
      return (kind: 'lake', x: x, y: 656, left: null);
    }
    if (y + r >= groundY) {
      return (kind: 'ground', x: x, y: groundY, left: null);
    }
    return null;
  }

  /// Domaj yon tir fè sou blok yo, menm chif ak konsepsyon an:
  /// reyon 62/84/100, domaj maksimòm 38/50/34.
  static ({double radius, double maxDamage}) damageOf(String kind) {
    return switch (kind) {
      'fire' => (radius: 84, maxDamage: 50),
      'boom' => (radius: 100, maxDamage: 34),
      _ => (radius: 62, maxDamage: 38),
    };
  }

  /// Limit sèvè a (katapilt_shoot): ang 6..82, fòs 5..100.
  /// Kliyan an pa janm voye yon tir deyò limit yo: anvan sa,
  /// vize a te ka desann a 5,73° (0,10 rad) epi sèvè a te
  /// refize tir la an silans (invalid_shot) — boulet la te
  /// vole sou ekran an men kontè/HP pa t janm chanje.
  static ({double angle, double power}) clampShot(
      double angleDeg, double powerPct) {
    return (
      angle: angleDeg.clamp(6, 82).toDouble(),
      power: powerPct.clamp(5, 100).toDouble(),
    );
  }

  /// Kowòdone kanonik sèvè a (X agoch, O adwat) → ekran mwen
  /// (mwen toujou agoch): si m O, sèn nan vire miwa.
  static double screenX(double canonicalX, bool iAmX) =>
      iAmX ? canonicalX : sceneW - canonicalX;
}

class KatapiltBlockDef {
  const KatapiltBlockDef({
    required this.col,
    required this.row,
    required this.type,
    required this.maxHp,
  });
  final int col;
  final int row;
  final String type;
  final double maxHp;
}

class KatapiltTrajectory {
  const KatapiltTrajectory({
    required this.points,
    required this.hitKind,
    required this.hitX,
    required this.hitY,
    required this.hitLeft,
  });
  final List<({double x, double y})> points;
  final String hitKind;
  final double hitX;
  final double hitY;
  final bool? hitLeft;
}

/// Yon tir sèvè a valide: kliyan an anime l an tan reyèl.
class KatapiltShot {
  const KatapiltShot({
    required this.seq,
    required this.byX,
    required this.kind,
    required this.angle,
    required this.power,
    this.hitX,
    this.hitY,
  });
  final int seq;
  final bool byX;
  final String kind; // normal | fire | boom
  final double angle;
  final double power;

  /// Pwen enpak sèvè a kalkile a, kowòdone kanonik (X agoch).
  /// Null si SQL koreksyon an poko kouri: kliyan an kalkile
  /// enpak la lokalman jan l te ye a.
  final double? hitX;
  final double? hitY;

  factory KatapiltShot.fromJson(Map<String, dynamic> json) {
    return KatapiltShot(
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      byX: json['by_x'] == true,
      kind: (json['kind'] ?? 'normal').toString(),
      angle: (json['angle'] as num?)?.toDouble() ?? 42,
      power: (json['power'] as num?)?.toDouble() ?? 75,
      hitX: (json['hit_x'] as num?)?.toDouble(),
      hitY: (json['hit_y'] as num?)?.toDouble(),
    );
  }
}

/// Eta Katapilt la jan sèvè a voye l (RPC katapilt_view/shoot/shield).
class KatapiltState {
  const KatapiltState({
    required this.hpX,
    required this.hpO,
    required this.ammoX,
    required this.ammoO,
    required this.shieldX,
    required this.shieldO,
    required this.shieldUntilX,
    required this.shieldUntilO,
    required this.lastShot,
    required this.seq,
    required this.status,
    required this.winnerId,
    this.restartRequestedBy,
  });

  /// HP chak blok, menm lòd ak KatapiltRules.blocks.
  final List<double> hpX;
  final List<double> hpO;

  /// {normal, fire, boom} ki rete.
  final Map<String, int> ammoX;
  final Map<String, int> ammoO;
  final int shieldX;
  final int shieldO;
  final DateTime? shieldUntilX;
  final DateTime? shieldUntilO;
  final KatapiltShot? lastShot;
  final int seq;
  final String status;
  final String? winnerId;

  /// Ki moun ki mande Rekòmanse (sèvè a deside; lòt la aksepte/refize).
  final String? restartRequestedBy;

  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';

  double hpPct(bool x) {
    final hp = x ? hpX : hpO;
    final alive = hp.fold(0.0, (s, v) => s + math.max(0, v));
    return (alive / KatapiltRules.totalHp * 100).clamp(0, 100);
  }

  bool shieldActive(bool x) {
    final until = x ? shieldUntilX : shieldUntilO;
    return until != null && until.isAfter(DateTime.now());
  }

  static List<double> _hpList(Object? raw) {
    final defs = KatapiltRules.blocks;
    if (raw is List && raw.length == defs.length) {
      return raw.map((e) => (e as num).toDouble()).toList();
    }
    return defs.map((b) => b.maxHp).toList();
  }

  static Map<String, int> _ammo(Object? raw) {
    final map = raw is Map ? Map<String, dynamic>.from(raw) : const {};
    return {
      'normal': (map['normal'] as num?)?.toInt() ?? KatapiltRules.startNormal,
      'fire': (map['fire'] as num?)?.toInt() ?? KatapiltRules.startFire,
      'boom': (map['boom'] as num?)?.toInt() ?? KatapiltRules.startBoom,
    };
  }

  factory KatapiltState.fromJson(Map<String, dynamic> json) {
    final rawShot = json['last_shot'];
    return KatapiltState(
      hpX: _hpList(json['hp_x']),
      hpO: _hpList(json['hp_o']),
      ammoX: _ammo(json['ammo_x']),
      ammoO: _ammo(json['ammo_o']),
      shieldX: (json['shield_x'] as num?)?.toInt() ?? KatapiltRules.startShield,
      shieldO: (json['shield_o'] as num?)?.toInt() ?? KatapiltRules.startShield,
      shieldUntilX: json['shield_until_x'] == null
          ? null
          : DateTime.tryParse(json['shield_until_x'].toString())?.toLocal(),
      shieldUntilO: json['shield_until_o'] == null
          ? null
          : DateTime.tryParse(json['shield_until_o'].toString())?.toLocal(),
      lastShot: rawShot is Map
          ? KatapiltShot.fromJson(Map<String, dynamic>.from(rawShot))
          : null,
      seq: (json['seq'] as num?)?.toInt() ?? 0,
      status: (json['status'] ?? '').toString(),
      winnerId: json['winner_id']?.toString(),
      restartRequestedBy: json['restart_requested_by']?.toString(),
    );
  }

  /// Desann minisyon an touswit sou ekran an lè m tire, anvan
  /// repons sèvè a: kontè a pa rete 24/3/2 pandan boulet la
  /// nan lè a. Eta sèvè a ranplase l lè l rive; si RPC a
  /// echwe, yon refresh remete vrè chif sèvè a.
  KatapiltState withAmmoSpent(bool x, String kind) {
    Map<String, int> spent(Map<String, int> ammo) => {
          for (final e in ammo.entries)
            e.key: e.key == kind && e.value > 0 ? e.value - 1 : e.value,
        };
    return KatapiltState(
      hpX: hpX,
      hpO: hpO,
      ammoX: x ? spent(ammoX) : ammoX,
      ammoO: x ? ammoO : spent(ammoO),
      shieldX: shieldX,
      shieldO: shieldO,
      shieldUntilX: shieldUntilX,
      shieldUntilO: shieldUntilO,
      lastShot: lastShot,
      seq: seq,
      status: status,
      winnerId: winnerId,
      restartRequestedBy: restartRequestedBy,
    );
  }

  KatapiltState withRestartRequest(String? by) => KatapiltState(
        hpX: hpX,
        hpO: hpO,
        ammoX: ammoX,
        ammoO: ammoO,
        shieldX: shieldX,
        shieldO: shieldO,
        shieldUntilX: shieldUntilX,
        shieldUntilO: shieldUntilO,
        lastShot: lastShot,
        seq: seq,
        status: status,
        winnerId: winnerId,
        restartRequestedBy: by,
      );

  /// Eta kòmansman an (tès widget sèlman, okenn apèl sèvè).
  factory KatapiltState.fresh() {
    final defs = KatapiltRules.blocks;
    return KatapiltState(
      hpX: defs.map((b) => b.maxHp).toList(),
      hpO: defs.map((b) => b.maxHp).toList(),
      ammoX: const {'normal': 24, 'fire': 3, 'boom': 2},
      ammoO: const {'normal': 24, 'fire': 3, 'boom': 2},
      shieldX: 2,
      shieldO: 2,
      shieldUntilX: null,
      shieldUntilO: null,
      lastShot: null,
      seq: 1,
      status: 'active',
      winnerId: null,
    );
  }
}

class KatapiltService {
  KatapiltService._();
  static final KatapiltService instance = KatapiltService._();

  SupabaseClient get _client => Supabase.instance.client;

  Future<KatapiltState> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return KatapiltState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<KatapiltState> view(String sessionId) =>
      _rpc('katapilt_view', {'p_session_id': sessionId});

  Future<KatapiltState> shoot(
    String sessionId,
    String kind,
    double angle,
    double power,
  ) {
    // Pa janm voye ang/fòs deyò limit sèvè a (invalid_shot).
    final shot = KatapiltRules.clampShot(angle, power);
    return _rpc('katapilt_shoot', {
      'p_session_id': sessionId,
      'p_kind': kind,
      'p_angle': shot.angle,
      'p_power': shot.power,
    });
  }

  Future<KatapiltState> shield(String sessionId) =>
      _rpc('katapilt_shield', {'p_session_id': sessionId});

  /// Mande Rekòmanse: anyen pa reset jous lòt jwè a aksepte.
  Future<KatapiltState> restartRequest(String sessionId) =>
      _rpc('katapilt_restart_request', {'p_session_id': sessionId});

  /// Reponn demann Rekòmanse lòt la: aksepte = reset sèvè,
  /// refize = anyen pa chanje.
  Future<KatapiltState> restartRespond(String sessionId, bool accept) => _rpc(
      'katapilt_restart_respond',
      {'p_session_id': sessionId, 'p_accept': accept});
}
