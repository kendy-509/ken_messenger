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

  /// Papòt defèt: kay ki desann a 2% HP oswa anba (2-3 blok
  /// rete) pèdi, menm si HP a poko 0 nèt. San papòt sa a pati
  /// a te rete bloke a 1%: moun nan tonbe touche atè a men
  /// defèt la pa janm deklare (Kendy 2026-12-26). Sèvè a gen
  /// menm papòt la nan katapilt_shoot (SQL koreksyon v2).
  static const double defeatPct = 2.0;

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

  /// Orijin kanonik la: devan katapilt la (bò sant la), epi
  /// [dy] desann li ak wotè kay la lè etaj anlè yo efondre.
  static ({double x, double y}) launchOrigin(bool left, {double dy = 0}) {
    final facing = left ? 1 : -1;
    return (x: towerCx(left) + facing * 36, y: slabTop - 66 + dy);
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
    double originDy = 0,
  }) {
    final origin = launchOrigin(left, dy: originDy);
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
      final hit = collide(x, y, 13, hpLeft: hpLeft, hpRight: hpRight, shooterLeft: left);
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

  /// Kolizyon: boulet la TRAVÈSE moun nan ak katapilt la san
  /// domaj sou yo (Kendy 2026-12-26: yo te sèvi obstak, boulet
  /// yo te frape sou yo olye yo kraze kay la). Sèlman blok
  /// kay ADVÈSÈ a frape; pwòp kay tirè a pa janm bloke tir la.
  static ({String kind, double x, double y, bool? left})? collide(
    double x,
    double y,
    double r, {
    List<double>? hpLeft,
    List<double>? hpRight,
    bool? shooterLeft,
  }) {
    for (final left in [true, false]) {
      if (shooterLeft != null && left == shooterLeft) continue;
      final hp = left ? hpLeft : hpRight;
      final defs = blocks;
      // Blok ki pèdi sipò yo efondre: kolizyon an swiv pozisyon
      // vizyèl yo tonbe a, pa ansyen plas yo nan lè a.
      final rows = hp == null ? null : settledRows(hp);
      for (var i = 0; i < defs.length; i++) {
        if (hp != null && i < hp.length && hp[i] <= 0) continue;
        final base = blockPos(defs[i], left);
        final p = (
          x: base.x,
          y: rows == null
              ? base.y
              : platformTop - (8 - (rows[i] ?? defs[i].row)) * blockH,
        );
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
      if (shooterLeft != null && left == shooterLeft) continue;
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

  /// Domaj yon tir fè sou blok yo. Kendy 2026-12-26: blok
  /// devan yo te vin obstak, boulet la pa t ka kraze sa dèyè
  /// yo (reyon 62 depi fas devan an te rive sou 2 kolòn
  /// sèlman). Kounya sant domaj la PENETRE anndan kay la
  /// (penetration px nan direksyon tir la) epi reyon an pi
  /// gwo: tir la kraze devan AN AK dèyè yo. De boulet nòmal
  /// kraze yon blok (premye a fêlé l, dezyèm nan kraze l);
  /// dife/eksplozyon gen plis puisans (Kendy 2026-12-26).
  /// Menm chif yo nan
  /// SQL katapilt_shoot v3 a.
  static ({double radius, double maxDamage, double penetration}) damageOf(
      String kind) {
    return switch (kind) {
      'fire' => (radius: 100, maxDamage: 65, penetration: 70),
      'boom' => (radius: 120, maxDamage: 48, penetration: 85),
      _ => (radius: 78, maxDamage: 38, penetration: 55),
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

  /// SÈL miwa a: kowòdone kanonik sèvè a (X agoch, O adwat)
  /// → ekran mwen (mwen toujou agoch, advèsè a adwat). TOUT
  /// sa ki gen yon X pase la: startX katapilt la, projectileX,
  /// impactX sèvè a, kolòn blok yo, smokeTrail la. Konsa boulet
  /// la soti devan katapilt mwen an epi frape devan kay
  /// advèsè a anvan, sou toude telefòn yo menm jan.
  static double worldToScreenX(double canonicalX, bool iAmX) =>
      iAmX ? canonicalX : sceneW - canonicalX;

  /// Ansyen non an rete kòm alias (menm miwa a).
  static double screenX(double canonicalX, bool iAmX) =>
      worldToScreenX(canonicalX, iAmX);

  /// X ekran kwen agoch yon blok kanonik: rektang lan vire
  /// miwa tou (sceneW - x - lajè), konsa kolòn devan kay la
  /// rete devan sou ekran O a tou — domaj la pa parèt dèyè.
  static double blockScreenX(
      KatapiltBlockDef b, bool canonicalLeft, bool iAmX) {
    final x = blockPos(b, canonicalLeft).x;
    return iAmX ? x : sceneW - x - blockW;
  }

  /// Orijin tir la sou ekran mwen, apati bò kanonik tirè a.
  static ({double x, double y}) launchScreenOrigin(bool byX, bool iAmX,
      {double dy = 0}) {
    final o = launchOrigin(byX, dy: dy);
    return (x: worldToScreenX(o.x, iAmX), y: o.y);
  }

  /// Kolòn devan an (bò sant la) pou yon kay kanonik.
  static int frontCol(bool canonicalLeft) => canonicalLeft ? 4 : 0;

  /// Efondrèman: ranje vizyèl chak blok vivan apre gravite a.
  /// Nan chak kolòn, blok vivan yo tonbe jous yo chita sou
  /// platfòm lan oswa sou blok anba yo — okenn blok pa rete
  /// pandye nan lè a san sipò. Blok mouri yo bay null.
  static List<int?> settledRows(List<double> hp) {
    final defs = blocks;
    final out = List<int?>.filled(defs.length, null);
    for (var col = 0; col < 5; col++) {
      final alive = <int>[
        for (var i = 0; i < defs.length; i++)
          if (defs[i].col == col && i < hp.length && hp[i] > 0) i,
      ]..sort((a, b) => defs[b].row.compareTo(defs[a].row));
      var row = 7;
      for (final i in alive) {
        out[i] = row;
        row--;
      }
    }
    return out;
  }

  /// Desant vizyèl (dy) chak blok pou rive nan ranje efondre a.
  static List<double> settledDy(List<double> hp) {
    final defs = blocks;
    final rows = settledRows(hp);
    return [
      for (var i = 0; i < defs.length; i++)
        rows[i] == null ? 0 : (rows[i]! - defs[i].row) * blockH,
    ];
  }

  /// Wotè tèt kay la (kolòn mitan yo, kote katapilt/gèrye a
  /// chita): katapilt la ak gèrye a desann ak li lè etaj anlè
  /// yo kraze/efondre. Kay vid = platfòm lan.
  static double towerTopY(List<double> hp) {
    final defs = blocks;
    final rows = settledRows(hp);
    var top = platformTop;
    for (var i = 0; i < defs.length; i++) {
      if (defs[i].col < 1 || defs[i].col > 3 || rows[i] == null) continue;
      final y = platformTop - (8 - rows[i]!) * blockH;
      if (y < top) top = y;
    }
    return top;
  }

  static double towerTopDy(List<double> hp) =>
      (towerTopY(hp) - slabTop).clamp(0, platformTop - slabTop).toDouble();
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

  /// Bò ki pèdi pa papòt la: true = X pèdi, false = O pèdi,
  /// null = poko gen defèt. Bò ki pi ba a sèlman, anba papòt la.
  bool? get defeatSide {
    final px = hpPct(true);
    final po = hpPct(false);
    if (po <= KatapiltRules.defeatPct && po < px) return false;
    if (px <= KatapiltRules.defeatPct && px < po) return true;
    return null;
  }

  /// Fen efikas: sèvè a fini, oswa papòt defèt la rive.
  bool get isEffectivelyFinished => isFinished || defeatSide != null;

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
    // Plafon dirab: Boulet 24, Eksplozyon 2, Dife max 3. Kliyan
    // an te deja kòmanse a 3 toupatou (startFire/fresh/fallback),
    // kidonk yon 4 sou ekran an te ka soti sèlman nan ammo sèvè
    // a voye a, kliyan an te afiche l jan l ye a. Kounya menm si
    // sèvè a voye 4, ekran an pa janm montre plis pase 3.
    int cap(String kind, int start) =>
        ((map[kind] as num?)?.toInt() ?? start).clamp(0, start);
    return {
      'normal': cap('normal', KatapiltRules.startNormal),
      // Dife: valè brit sèvè a rete (ka 4 si inisyalizasyon
      // sèvè a bay 4) pou KatapiltAmmoCap ka retire depase a
      // epi anpeche yon 4yèm tir; afichaj la plafone a 3.
      'fire': ((map['fire'] as num?)?.toInt() ?? KatapiltRules.startFire)
          .clamp(0, 99),
      'boom': cap('boom', KatapiltRules.startBoom),
    };
  }

  factory KatapiltState.fromJson(Map<String, dynamic> json) {
    final rawShot = json['last_shot'];
    return KatapiltState(
      hpX: _hpList(json['hp_x']),
      hpO: _hpList(json['hp_o']),
      ammoX: _ammo(json['ammo_x']),
      ammoO: _ammo(json['ammo_o']),
      shieldX:
          ((json['shield_x'] as num?)?.toInt() ?? KatapiltRules.startShield)
              .clamp(0, KatapiltRules.startShield),
      shieldO:
          ((json['shield_o'] as num?)?.toInt() ?? KatapiltRules.startShield)
              .clamp(0, KatapiltRules.startShield),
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

  KatapiltState copyWith({
    List<double>? hpX,
    List<double>? hpO,
    Map<String, int>? ammoX,
    Map<String, int>? ammoO,
    String? status,
    String? winnerId,
    bool clearWinner = false,
  }) =>
      KatapiltState(
        hpX: hpX ?? this.hpX,
        hpO: hpO ?? this.hpO,
        ammoX: ammoX ?? this.ammoX,
        ammoO: ammoO ?? this.ammoO,
        shieldX: shieldX,
        shieldO: shieldO,
        shieldUntilX: shieldUntilX,
        shieldUntilO: shieldUntilO,
        lastShot: lastShot,
        seq: seq,
        status: status ?? this.status,
        winnerId: clearWinner ? null : (winnerId ?? this.winnerId),
        restartRequestedBy: restartRequestedBy,
      );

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
      ammoX: const {
        'normal': KatapiltRules.startNormal,
        'fire': KatapiltRules.startFire,
        'boom': KatapiltRules.startBoom,
      },
      ammoO: const {
        'normal': KatapiltRules.startNormal,
        'fire': KatapiltRules.startFire,
        'boom': KatapiltRules.startBoom,
      },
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

/// Dife max 3 menm si sèvè a inisyalize a 4: depase a
/// (raw - 3) sonje, kidonk sekans brit 4→3→2→1→0 vin
/// efikas 3→2→1→0→0 sou ekran an — pa gen 4yèm tir Dife.
/// Si raw la remonte (Rekòmanse/reset), depase a rekalkile.
class KatapiltAmmoCap {
  int _excessX = 0;
  int _excessO = 0;
  int? _lastRawX;
  int? _lastRawO;

  int _effective(int raw, bool x) {
    final last = x ? _lastRawX : _lastRawO;
    if (last == null || raw > last) {
      final excess =
          raw > KatapiltRules.startFire ? raw - KatapiltRules.startFire : 0;
      if (x) {
        _excessX = excess;
      } else {
        _excessO = excess;
      }
    }
    if (x) {
      _lastRawX = raw;
    } else {
      _lastRawO = raw;
    }
    final excess = x ? _excessX : _excessO;
    return (raw - excess).clamp(0, KatapiltRules.startFire);
  }

  KatapiltState apply(KatapiltState st) {
    Map<String, int> cap(Map<String, int> ammo, bool x) => {
          ...ammo,
          'fire': _effective(ammo['fire'] ?? KatapiltRules.startFire, x),
        };
    return st.copyWith(ammoX: cap(st.ammoX, true), ammoO: cap(st.ammoO, false));
  }
}

/// pendingImpact: nouvo HP/blok sèvè a rete ANNATANT pandan
/// boulet la nan lè a. Kraze blok + desant HP a fèt sèlman nan
/// t_impact la (eksplozyon/debri/shake/son/HP lerp ansanm),
/// pa lè repons sèvè a rive a. Minisyon/boukliye/demann
/// Rekòmanse yo aplike touswit; sèlman hpX/hpO + fen pati a
/// (status/winner) tann enpak la.
class KatapiltImpactGate {
  KatapiltState? _pending;
  DateTime? _pendingSince;

  bool get hasPending => _pending != null;
  KatapiltState? get pending => _pending;
  DateTime? get pendingSince => _pendingSince;

  static bool _hpDropped(KatapiltState a, KatapiltState b) {
    for (var i = 0; i < a.hpX.length && i < b.hpX.length; i++) {
      if (b.hpX[i] < a.hpX[i] - 0.001) return true;
    }
    for (var i = 0; i < a.hpO.length && i < b.hpO.length; i++) {
      if (b.hpO[i] < a.hpO[i] - 0.001) return true;
    }
    return false;
  }

  static bool _hpRose(KatapiltState a, KatapiltState b) {
    double total(List<double> hp) => hp.fold(0.0, (s, v) => s + v);
    return total(b.hpX) + total(b.hpO) > total(a.hpX) + total(a.hpO) + 0.001;
  }

  /// Ofri yon nouvo eta sèvè. Retounen eta pou AFICHE kounya a
  /// ak si HP a rete annatant. [inFlight] = yon boulet nan lè a.
  ({KatapiltState display, bool held, bool reset}) offer(
    KatapiltState? displayed,
    KatapiltState incoming, {
    required bool inFlight,
  }) {
    // Premye eta a, oswa reset/Rekòmanse (HP remonte): aplike
    // touswit, anyen pa rete annatant.
    if (displayed == null || _hpRose(displayed, incoming)) {
      final reset = displayed != null;
      _pending = null;
      _pendingSince = null;
      return (display: incoming, held: false, reset: reset);
    }
    final damage = _hpDropped(displayed, incoming) ||
        (incoming.isFinished && !displayed.isFinished);
    if (!inFlight || !damage) {
      _pending = null;
      _pendingSince = null;
      return (display: incoming, held: false, reset: false);
    }
    // Boulet la poko frape: kenbe nouvo HP/fen an annatant,
    // afiche rès la (minisyon elatriye) ak ansyen HP a.
    _pending = incoming;
    _pendingSince ??= DateTime.now();
    return (
      display: incoming.copyWith(
        hpX: displayed.hpX,
        hpO: displayed.hpO,
        status: displayed.status,
        winnerId: displayed.winnerId,
        clearWinner: displayed.winnerId == null,
      ),
      held: true,
      reset: false,
    );
  }

  /// t_impact: lage eta annatant la nèt (HP/blok/fen).
  KatapiltState? release() {
    final p = _pending;
    _pending = null;
    _pendingSince = null;
    return p;
  }

  void clear() {
    _pending = null;
    _pendingSince = null;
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

/// Polling adaptatif Katapilt (2026-12-30): realtime la rete
/// wout prensipal la (katapilt_shoot touche
/// game_sessions.updated_at, sessionStream la deklanche yon
/// refresh imedyat). Polling la se sekou: 450 ms pandan
/// echanj aktif la (6 s apre dènye aktivite, oswa boulet nan
/// lè a) pou enpak advèsè a pa rete tann 1,2 s, epi 2,8 s
/// lè pati a kalm pou Egress la pa monte. An aryèplan: poz.
class KatapiltPollPolicy {
  KatapiltPollPolicy._();
  static const Duration tick = Duration(milliseconds: 450);
  static const Duration activeInterval = Duration(milliseconds: 450);
  static const Duration calmInterval = Duration(milliseconds: 2800);
  static const Duration activeWindow = Duration(seconds: 6);

  static bool shouldPoll({
    required Duration sinceLastPoll,
    required Duration sinceActivity,
    required bool inFlight,
    required bool foreground,
    required bool active,
  }) {
    if (!foreground || !active) return false;
    final interval = (inFlight || sinceActivity <= activeWindow)
        ? activeInterval
        : calmInterval;
    return sinceLastPoll >= interval;
  }
}
