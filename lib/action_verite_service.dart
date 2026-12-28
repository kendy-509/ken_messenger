import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:supabase_flutter/supabase_flutter.dart';

import 'action_verite_logic.dart';

/// Action ou Vérité (11yèm jwèt, 1-a-1): eta a sou sèvè a,
/// tiraj wou a sou sèvè a (RPC), toude telefòn wè menm segman an.
/// Medya Action an se 1-vue: URL la pa janm nan vi maske a, li
/// soti sèlman nan RPC ouvèti atomik la, yon sèl fwa.

class ActionVeriteMedia {
  const ActionVeriteMedia({
    required this.id,
    required this.kind,
    required this.mine,
    required this.durationMs,
    required this.opened,
    required this.viewed,
  });

  final String id;

  /// 'photo' | 'video'
  final String kind;
  final bool mine;
  final int durationMs;
  final bool opened;
  final bool viewed;

  factory ActionVeriteMedia.fromJson(Map<String, dynamic> j) =>
      ActionVeriteMedia(
        id: (j['id'] ?? '').toString(),
        kind: (j['kind'] ?? 'photo').toString(),
        mine: j['mine'] == true,
        durationMs: (j['duration_ms'] as num?)?.toInt() ?? 0,
        opened: j['opened'] == true,
        viewed: j['viewed'] == true,
      );
}

class ActionVeriteState {
  const ActionVeriteState({
    required this.phase,
    required this.myTurn,
    required this.segment,
    required this.spinSeq,
    required this.promptText,
    required this.lastWasAction,
    required this.round,
    required this.lastPromptText,
    required this.lastAnswer,
    required this.lastAnswerByMe,
    required this.lastPassedByMe,
    required this.pendingMedia,
  });

  /// 'spin' | 'prompt' | 'verite' | 'action' | 'await_view'
  /// Apre tiraj la, se LÒT jwè a (Jwè B) ki ekri kesyon/defi
  /// a nan faz 'prompt' la — sèvè a pa poze kesyon otomatik.
  final String phase;
  final bool myTurn;

  /// Segman tiraj aktyèl la (0..7), null anvan tiraj la.
  final int? segment;

  /// Nimewo tiraj la: chak nouvo valè = wou a vire yon fwa,
  /// sou toude ekran, jous menm segman an.
  final int spinSeq;

  /// Kesyon/defi Jwè B a ekri a (max 250 karaktè). Null nan
  /// faz prompt la anvan li ekri l.
  final String? promptText;
  final bool lastWasAction;
  final int round;

  /// Dènye rezilta Vérité a (kat rezilta nan jwèt la; repons lan
  /// parèt nan diskisyon an tou, mesaj sèvè a mete a).
  final String? lastPromptText;
  final String? lastAnswer;
  final bool lastAnswerByMe;
  final bool lastPassedByMe;
  final ActionVeriteMedia? pendingMedia;

  bool get isAction =>
      segment != null && ActionVeriteLogic.isActionSegment(segment!);

  factory ActionVeriteState.fromJson(Map<String, dynamic> j) {
    final media = j['pending_media'];
    return ActionVeriteState(
      phase: (j['phase'] ?? 'spin').toString(),
      myTurn: j['my_turn'] == true,
      segment: (j['segment'] as num?)?.toInt(),
      spinSeq: (j['spin_seq'] as num?)?.toInt() ?? 0,
      promptText: j['prompt_text']?.toString(),
      lastWasAction: j['last_was_action'] == true,
      round: (j['round'] as num?)?.toInt() ?? 1,
      lastPromptText: j['last_prompt_text']?.toString(),
      lastAnswer: j['last_answer']?.toString(),
      lastAnswerByMe: j['last_answer_by_me'] == true,
      lastPassedByMe: j['last_passed_by_me'] == true,
      pendingMedia: media is Map
          ? ActionVeriteMedia.fromJson(Map<String, dynamic>.from(media))
          : null,
    );
  }
}

/// Lide lokal pou bouton « Lide » a SÈLMAN: defo a se Jwè B
/// ki ekri pwòp kesyon/defi pa l. Lis la sèvi sèlman si li
/// bloke — li peze Lide, yon lide ranpli chan an, li ka
/// modifye l anvan li voye l. Pwòp, amizan, respektab.
class ActionVeriteIdeas {
  ActionVeriteIdeas._();

  static String randomIdea({required bool action, required String lang}) {
    final list = action
        ? (lang == 'ht' ? _actionHt : _actionFr)
        : (lang == 'ht' ? _veriteHt : _veriteFr);
    return list[math.Random().nextInt(list.length)];
  }

  static const List<String> _veriteFr = <String>[
    'Quel est ton plus beau souvenir avec moi ?',
    'Qu\'est-ce qui te fait sourire chez moi à chaque fois ?',
    'Si on partait en voyage demain, où irait-on ?',
    'Quelle chanson te fait penser à nous ?',
    'Quel compliment de ma part t\'a le plus touché ?',
    'Qu\'est-ce que tu aimes le plus dans nos discussions ?',
    'Quel petit geste de ma part te rend heureux ou heureuse ?',
    'Quelle qualité chez moi admires-tu le plus ?',
    'Qu\'aimerais-tu qu\'on fasse plus souvent ensemble ?',
    'Quel rêve aimerais-tu réaliser avec moi un jour ?',
    'Quel souvenir d\'enfance aimerais-tu me raconter ?',
    'Si tu pouvais m\'offrir un cadeau sans limite, ce serait quoi ?',
  ];

  static const List<String> _veriteHt = <String>[
    'Ki pi bèl souvni ou gen avè m ?',
    'Ki sa ki fè w souri lakay mwen chak fwa ?',
    'Si nou ta pati an vwayaj demen, ki kote nou ta ale ?',
    'Ki mizik ki fè w panse ak nou ?',
    'Ki konpliman mwen te ba ou ki touche w plis ?',
    'Ki sa ou renmen plis nan diskisyon nou yo ?',
    'Ki ti jès mwen fè ki rann ou kontan ?',
    'Ki kalite lakay mwen ou admire plis ?',
    'Ki sa ou ta renmen nou fè ansanm pi souvan ?',
    'Ki rèv ou ta renmen reyalize avè m yon jou ?',
    'Ki souvni anfans ou ta renmen rakonte m ?',
    'Si ou te ka ban m yon kado san limit, kisa l ta ye ?',
  ];

  static const List<String> _actionFr = <String>[
    'Fais-moi ton plus beau sourire en photo !',
    'Chante le refrain de ta chanson préférée en vidéo (5 s).',
    'Montre-moi en photo l\'objet que tu gardes toujours près de toi.',
    'Fais une grimace drôle en photo, sans rire !',
    'Danse 5 secondes sur ta musique préférée en vidéo.',
    'Montre-moi ton endroit préféré chez toi en photo.',
    'Dis « je t\'apprécie » dans 3 langues en vidéo.',
    'Fais semblant d\'être un présentateur météo en vidéo (5 s).',
    'Photo de ta plus belle tenue du moment !',
    'Imite ton animal préféré en vidéo (5 s).',
    'Montre-moi en photo ce que tu manges ou bois là, maintenant.',
    'Fais un cœur avec tes mains en photo.',
  ];

  static const List<String> _actionHt = <String>[
    'Fè pi bèl souri ou an foto pou mwen !',
    'Chante refren mizik ou pi renmen an videyo (5 s).',
    'Montre m an foto bagay ou toujou kenbe bò kote w la.',
    'Fè yon grimès komik an foto, san w pa ri !',
    'Danse 5 segond sou mizik ou pi renmen an videyo.',
    'Montre m kote ou pi renmen lakay ou an foto.',
    'Di « mwen apresye w » nan 3 lang an videyo.',
    'Fè tankou w se prezantatè meteo an videyo (5 s).',
    'Foto pi bèl rad ou mete kounya a !',
    'Imite bèt ou pi renmen an videyo (5 s).',
    'Montre m an foto sa w ap manje oswa bwè kounya a.',
    'Fè yon kè ak men w an foto.',
  ];
}

class ActionVeriteService {
  ActionVeriteService._();
  static final ActionVeriteService instance = ActionVeriteService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get myId => _client.auth.currentUser?.id;

  Future<ActionVeriteState> _rpc(
      String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    return ActionVeriteState.fromJson(Map<String, dynamic>.from(result as Map));
  }

  Future<ActionVeriteState> view(String sessionId) =>
      _rpc('action_verite_view', {'p_session_id': sessionId});

  /// Tiraj sou sèvè a: sèlman jwè tou a, sèlman nan faz spin.
  Future<ActionVeriteState> spin(String sessionId) =>
      _rpc('action_verite_spin', {'p_session_id': sessionId});

  /// Jwè B ekri pwòp kesyon Vérité / defi Action pa l
  /// (max 250 karaktè, verifye sèvè tou).
  Future<ActionVeriteState> prompt(String sessionId, String text) =>
      _rpc('action_verite_prompt', {
        'p_session_id': sessionId,
        'p_prompt': text,
      });

  Future<ActionVeriteState> answer(String sessionId, String text) =>
      _rpc('action_verite_answer', {
        'p_session_id': sessionId,
        'p_answer': text,
      });

  /// Passe: toujou disponib pou moun ki dwe aji a (spin, Vérité,
  /// Action) ak pou reseptè medya 1-vue a (li sote gade a).
  Future<ActionVeriteState> pass(String sessionId) async {
    final result = await _client.rpc('action_verite_pass', params: {
      'p_session_id': sessionId
    }).timeout(const Duration(seconds: 15));
    final map = Map<String, dynamic>.from(result as Map);
    // Passe sou medya 1-vue a: sèvè a retounen referans la pou
    // nou efase objè R2 a touswit (cleanup la kouvri echèk la).
    final deletedRef = map['deleted_media_ref']?.toString();
    if (deletedRef != null && deletedRef.isNotEmpty) {
      unawaited(deleteMediaObject(deletedRef, ''));
    }
    return ActionVeriteState.fromJson(map);
  }

  Future<ActionVeriteState> submitMedia({
    required String sessionId,
    required String kind,
    required String mediaRef,
    required int durationMs,
  }) =>
      _rpc('action_verite_submit_media', {
        'p_session_id': sessionId,
        'p_kind': kind,
        'p_media_url': mediaRef,
        'p_duration_ms': durationMs,
      });

  /// Louvri medya 1-vue a: reklamasyon atomik sou sèvè a
  /// (opened_at), retounen referans R2 a yon sèl fwa, oswa
  /// null si deja louvri / deja gade.
  Future<String?> openMedia(String mediaId) async {
    final result = await _client.rpc('action_verite_open_media',
        params: {'p_media_id': mediaId}).timeout(const Duration(seconds: 15));
    final ref = result?.toString();
    if (ref == null || ref.isEmpty || ref == 'null') return null;
    return ref;
  }

  /// Fèmen fullscreen / videyo fini: viewed_at atomik, tou a
  /// pase bay reseptè a, retounen referans la pou efase R2 a.
  Future<String?> markViewed(String mediaId) async {
    final result = await _client.rpc('action_verite_mark_viewed',
        params: {'p_media_id': mediaId}).timeout(const Duration(seconds: 15));
    final ref = result?.toString();
    if (ref == null || ref.isEmpty || ref == 'null') return null;
    return ref;
  }

  String _newKey(String extension) {
    final uid = myId ?? 'unknown';
    final rand = math.Random.secure();
    final hex = List<int>.generate(16, (_) => rand.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return 'action_verite/$uid/$hex.$extension';
  }

  /// Upload medya Action an anndan jwèt la, via branch
  /// action_verite r2-media a (gade spec R2 a): sign-put verifye
  /// sesyon an, tou a, kalite a ak dire videyo a (<= 5500 ms)
  /// anvan li siyen. Retounen referans r2:// la.
  Future<String> uploadActionMedia({
    required String sessionId,
    required String kind,
    required File file,
    required String extension,
    required int durationMs,
  }) async {
    if (kind == 'video' &&
        !ActionVeriteLogic.videoDurationAllowed(durationMs)) {
      throw StateError('action_verite_video_too_long');
    }
    final ext = extension.toLowerCase().replaceAll('.', '');
    final contentType = switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'webm' => 'video/webm',
      _ => kind == 'video' ? 'video/mp4' : 'image/jpeg',
    };
    final size = await file.length();
    final key = _newKey(ext.isEmpty ? (kind == 'video' ? 'mp4' : 'jpg') : ext);
    final res = await _client.functions.invoke('r2-media', body: {
      'action': 'sign-put',
      'kind': 'action_verite',
      'key': key,
      'content_type': contentType,
      'size_bytes': size,
      'session_id': sessionId,
      'media_kind': kind,
      'duration_ms': durationMs,
    }).timeout(const Duration(seconds: 20));
    final data = res.data;
    if (res.status != 200 || data is! Map || data['url'] is! String) {
      final msg = data is Map ? (data['error'] ?? res.status) : res.status;
      throw StateError('r2 action_verite sign-put failed: $msg');
    }
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final req = await http.putUrl(Uri.parse(data['url'] as String));
      req.contentLength = size;
      req.headers.set('content-type', contentType);
      req.headers.set('content-length', size.toString());
      await req.addStream(file.openRead());
      final resp = await req.close().timeout(const Duration(seconds: 120));
      await resp.drain<void>();
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw HttpException('R2 PUT failed (${resp.statusCode})');
      }
    } finally {
      http.close(force: true);
    }
    return (data['ref'] as String?) ?? 'r2://$key';
  }

  /// URL siyen pou gade medya 1-vue a: branch r2-media a verifye
  /// opened_at / viewed_at / reseptè a anvan li siyen.
  Future<String?> signedMediaUrl(String ref, String mediaId) async {
    try {
      final res = await _client.functions.invoke('r2-media', body: {
        'action': 'sign-get',
        'ref': ref,
        'action_verite_media_id': mediaId,
      }).timeout(const Duration(seconds: 15));
      final data = res.data;
      if (res.status == 200 && data is Map && data['url'] is String) {
        final url = (data['url'] as String).trim();
        if (url.isNotEmpty) return url;
      }
    } catch (_) {}
    return null;
  }

  /// Efase objè R2 a apre viewed_at (branch la otorize reseptè a
  /// apre viewed, oswa pwopriyetè a). Si koneksyon koupe,
  /// ken-ephemeral-cleanup netwaye rès la (spec R2).
  Future<void> deleteMediaObject(String? ref, String mediaId) async {
    if (ref == null || ref.isEmpty) return;
    try {
      await _client.functions.invoke('r2-media', body: {
        'action': 'delete',
        'ref': ref,
        'action_verite_media_id': mediaId,
      }).timeout(const Duration(seconds: 15));
    } catch (_) {}
  }
}
