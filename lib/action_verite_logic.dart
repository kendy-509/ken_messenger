import 'dart:math' as math;

/// Lojik pi wou « Action ou Vérité » la (san Flutter, san sèvè):
/// 8 segman egal, 5 Vérité / 3 Action gaye, pa janm kole:
/// Action = [1, 4, 6], Vérité = [0, 2, 3, 5, 7].
/// Tiraj la fèt sou SÈVÈ a (RPC action_verite_spin): kliyan an
/// sèvi ak lojik sa a sèlman pou desine wou a, vire l jous segman
/// sèvè a bay la, epi verifye règ « pa 2 Action kole » a.
class ActionVeriteLogic {
  ActionVeriteLogic._();

  static const int segmentCount = 8;

  /// true = Action, false = Vérité, nan lòd segman yo (0..7).
  static const List<bool> segments = <bool>[
    false, true, false, false, // V A V V
    true, false, true, false, // A V A V
  ];

  static const List<int> actionSegments = <int>[1, 4, 6];
  static const List<int> veriteSegments = <int>[0, 2, 3, 5, 7];

  static bool isActionSegment(int segment) =>
      segment >= 0 && segment < segmentCount && segments[segment];

  static int get veriteCount => segments.where((a) => !a).length;
  static int get actionCount => segments.where((a) => a).length;

  /// Segman sèvè a gen dwa tire, menm règ ak SQL la:
  /// apre Action -> Vérité sèlman (pa 2 Action kole);
  /// apre 3 Vérité kole -> Action sèlman; sinon tout 8 yo.
  static List<int> allowedSegments({
    required bool lastWasAction,
    int veriteStreak = 0,
  }) {
    if (lastWasAction) return List<int>.of(veriteSegments);
    if (veriteStreak >= 3) return List<int>.of(actionSegments);
    return List<int>.generate(segmentCount, (i) => i);
  }

  /// Ang chak segman: 45 degre, segman 0 kòmanse anlè (flèch la)
  /// epi yo vire nan sans zegwi mont lan.
  static const double segmentSweep = 2 * math.pi / segmentCount;

  /// Ang sant segman an (radyan, 0 = anlè, sans zegwi mont).
  static double segmentCenterAngle(int segment) =>
      segment * segmentSweep + segmentSweep / 2;

  /// Segman ki anba flèch anlè a pou yon wotasyon wou bay
  /// (radyan, sans zegwi mont). Sèvi pou HapticFeedback lè
  /// flèch la pase yon segman pandan animasyon an.
  static int segmentUnderArrow(double rotation) {
    final normalized = (-rotation) % (2 * math.pi);
    final idx = (normalized / segmentSweep).floor();
    return idx.clamp(0, segmentCount - 1);
  }

  /// Wotasyon final (radyan) pou flèch anlè a tonbe egzakteman
  /// sou sant segman sib la, apre [fullTurns] tou konplè anplis
  /// depi [currentRotation]. Toujou pi devan (sans zegwi mont),
  /// janm bak, pou animasyon an rete dous epi li pa kanpe sèk.
  static double targetRotation({
    required double currentRotation,
    required int segment,
    int fullTurns = 4,
  }) {
    // Nou vle: segmentUnderArrow(target) == segment, sant la anba
    // flèch la: target ≡ -segmentCenterAngle(segment) (mod 2π).
    final wanted = -segmentCenterAngle(segment);
    var target = wanted;
    final minTarget = currentRotation + fullTurns * 2 * math.pi;
    while (target < minTarget) {
      target += 2 * math.pi;
    }
    return target;
  }

  /// Limit videyo Action an: 5 segond, tolerans 500 ms
  /// (kamera telefòn yo depase yon ti kras). Menm limit la
  /// verifye sou sèvè a (SQL + spec R2).
  static const int maxVideoMs = 5500;

  static bool videoDurationAllowed(int durationMs) =>
      durationMs > 0 && durationMs <= maxVideoMs;

  /// Limit gwosè videyo a sou sèvè a (r2-media): 25 MB. Yon
  /// videyo kamera 5 s ka peze ~32 MB san konpresyon, kidonk
  /// kliyan an konprese l (720p, 1,4 Mbps, ~1 MB pou 5 s)
  /// anvan upload la.
  static const int maxVideoBytes = 25 * 1024 * 1024;

  static bool videoBytesAllowed(int bytes) =>
      bytes > 0 && bytes <= maxVideoBytes;

  /// Won blan mitan wou a: dyamèt li = faktè sa a × gwosè wou
  /// a. Anvan li te 0,17 (reyon radius*0.17) alòske bwat tèks
  /// la te 0,26: TOURNER te soti deyò sou telefòn franse a.
  static const double hubDiameterFactor = 0.32;

  /// Lajè maks bwat TOURNER/VIRE a (faktè × gwosè wou a):
  /// toujou pi piti pase won blan an ak maj chak bò.
  static const double spinLabelMaxWidthFactor = 0.24;
}
