import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'ken_log.dart';

/// Vag 2 #8 — Tèm Chat Pataje: yon tèm koulè pou TOUT diskisyon an,
/// toude telefòn wè menm tèm lan an tan reyèl.
///
/// Sèvè (SQL kowòdonatè a): `public.conversation_themes`
/// (conversation_id uuid PK, theme_id text, updated_by uuid,
/// updated_at timestamptz), RLS patisipan yo sèlman
/// (user_low/user_high nan `conversations`), realtime aktive sou tab la.
///
/// Mesaj sistèm « [Non] a changé le thème en X »: okenn kind sistèm
/// pa t egziste nan chat_service.dart (kind yo: text, photo, video,
/// voice, contact, document, missed_call, location, live_location),
/// kidonk nouvo kind = [themeMessageKind] ('theme'), body = theme_id
/// a sèlman (egz. 'emeraude'). Kowòdonatè a dwe:
///  1. pèmèt kind 'theme' la nan nenpòt check constraint / trigger
///     sou `messages` (limit videyo 15 s / vokal yo pa dwe touche l);
///  2. rann li nan chat_page kòm ti pil sistèm santre (pa bul):
///     [themeChangedLabel] bay tèks la nan lang moun k ap gade a,
///     non an soti nan sender_id mesaj la;
///  3. bay aperçu lis diskisyon an pou kind 'theme' la
///     (egz. menm [themeChangedLabel] la), sinon aperçu a ka parèt
///     vid oswa ak theme_id brit la;
///  4. deside push la: rekòmandasyon = pa voye push pou kind 'theme'
///     (chanjman tèm pa yon mesaj), oswa tèks jenerik si li vle.
/// Si insert mesaj la echwe (constraint poko mete ajou), tèm lan
/// chanje kanmenm via realtime la — mesaj sistèm lan se anons la,
/// pa sous verite a.

/// Kind mesaj sistèm chanjman tèm lan (nouvo, gade dokiman anwo a).
const String themeMessageKind = 'theme';

/// Id tèm pa defò a (pa gen liy sou sèvè a = tèm sa a).
const String defaultThemeId = 'default';

/// Yon tèm diskisyon pre-fèt: koulè fon (gradient), bul yo, aksan.
class ChatTheme {
  const ChatTheme({
    required this.id,
    required this.nameKey,
    required this.fallbackName,
    required this.backgroundColors,
    required this.bubbleMine,
    required this.bubbleOther,
    required this.accent,
    required this.textOnMine,
    required this.textOnOther,
    this.darkBackgroundColors,
    this.isDarkBackground = false,
  });

  /// Id ki sove sou sèvè a (conversation_themes.theme_id).
  final String id;

  /// Kle tradiksyon AppSettings pou non an (kowòdonatè a ajoute yo).
  final String nameKey;

  /// Non fransè a si kle a poko nan app_settings.dart.
  final String fallbackName;

  /// Koulè gradient fon diskisyon an (omwen 2, anwo → anba).
  final List<Color> backgroundColors;

  /// Gradient fon an nan mòd sombre app la (sèlman tèm pa defò a
  /// chanje ak mòd app la; lòt tèm yo rete jan yo ye a toupatou).
  final List<Color>? darkBackgroundColors;

  /// Bul pwòp mesaj mwen yo.
  final Color bubbleMine;

  /// Bul mesaj lòt moun lan.
  final Color bubbleOther;

  /// Koulè aksan (tik li, bouton, seleksyon nan picker a...).
  final Color accent;

  /// Koulè tèks sou bul pa m yo.
  final Color textOnMine;

  /// Koulè tèks sou bul lòt moun lan.
  final Color textOnOther;

  /// True si fon an fonse (kowòdonatè a ka adapte tèks dat/pil
  /// sistèm yo an blan sou tèm sa yo).
  final bool isDarkBackground;

  /// Gradient fon an selon mòd sombre app la.
  List<Color> backgroundFor({required bool dark}) =>
      dark ? (darkBackgroundColors ?? backgroundColors) : backgroundColors;

  /// Non tèm lan nan lang aktyèl la; si kle a poko ajoute,
  /// non fransè a parèt (pa janm kle brit la sou ekran an).
  String name(String Function(String) t) {
    final translated = t(nameKey);
    return translated == nameKey ? fallbackName : translated;
  }
}

/// 8 tèm pre-fèt yo, nan lòd picker a montre yo.
const List<ChatTheme> chatThemes = [
  ChatTheme(
    id: defaultThemeId,
    nameKey: 'themeDefault',
    fallbackName: 'Par défaut',
    // Menm koulè ak app la kounya a: fon gri trè klè, bul nwa/blan,
    // aksan ble. Nan mòd sombre, fon an vin nwa jan app la ye a.
    backgroundColors: [Color(0xFFF7F7F9), Color(0xFFF1F1F5)],
    darkBackgroundColors: [Color(0xFF0B0B0D), Color(0xFF101014)],
    bubbleMine: Color(0xFF111114),
    bubbleOther: Colors.white,
    accent: Color(0xFF2F7CF6),
    textOnMine: Colors.white,
    textOnOther: Color(0xFF111114),
  ),
  ChatTheme(
    id: 'noir',
    nameKey: 'themeNoir',
    fallbackName: 'Noir Classic',
    backgroundColors: [Color(0xFF050506), Color(0xFF141417)],
    bubbleMine: Color(0xFF2F7CF6),
    bubbleOther: Color(0xFF232329),
    accent: Color(0xFF2F7CF6),
    textOnMine: Colors.white,
    textOnOther: Colors.white,
    isDarkBackground: true,
  ),
  ChatTheme(
    id: 'bleu_nuit',
    nameKey: 'themeBleuNuit',
    fallbackName: 'Bleu Nuit',
    backgroundColors: [Color(0xFF0A1F44), Color(0xFF123A7A)],
    bubbleMine: Color(0xFF2F7CF6),
    bubbleOther: Color(0xFF1B2F57),
    accent: Color(0xFF6FB1FF),
    textOnMine: Colors.white,
    textOnOther: Colors.white,
    isDarkBackground: true,
  ),
  ChatTheme(
    id: 'coucher',
    nameKey: 'themeCoucher',
    fallbackName: 'Coucher de Soleil',
    backgroundColors: [Color(0xFFFF9A56), Color(0xFFFF5E7A)],
    bubbleMine: Color(0xFF7A1E3C),
    bubbleOther: Colors.white,
    accent: Color(0xFFFF5E7A),
    textOnMine: Colors.white,
    textOnOther: Color(0xFF3D1220),
  ),
  ChatTheme(
    id: 'emeraude',
    nameKey: 'themeEmeraude',
    fallbackName: 'Émeraude',
    backgroundColors: [Color(0xFF06382B), Color(0xFF0B6B4F)],
    bubbleMine: Color(0xFF10B981),
    bubbleOther: Color(0xFF0E4D3A),
    accent: Color(0xFF34D399),
    textOnMine: Colors.white,
    textOnOther: Colors.white,
    isDarkBackground: true,
  ),
  ChatTheme(
    id: 'lavande',
    nameKey: 'themeLavande',
    fallbackName: 'Lavande',
    backgroundColors: [Color(0xFFE9E4FF), Color(0xFFD6C9FF)],
    bubbleMine: Color(0xFF7C5CFC),
    bubbleOther: Colors.white,
    accent: Color(0xFF7C5CFC),
    textOnMine: Colors.white,
    textOnOther: Color(0xFF2A1E5C),
  ),
  ChatTheme(
    id: 'rose',
    nameKey: 'themeRose',
    fallbackName: 'Rose Koup',
    backgroundColors: [Color(0xFFFFE3EE), Color(0xFFFFC7DC)],
    bubbleMine: Color(0xFFE5488C),
    bubbleOther: Colors.white,
    accent: Color(0xFFE5488C),
    textOnMine: Colors.white,
    textOnOther: Color(0xFF57122F),
  ),
  ChatTheme(
    id: 'minuit_gold',
    nameKey: 'themeMinuitGold',
    fallbackName: 'Minuit Gold',
    backgroundColors: [Color(0xFF0B0B12), Color(0xFF1E1A2E)],
    bubbleMine: Color(0xFFC9A227),
    bubbleOther: Color(0xFF262238),
    accent: Color(0xFFE3C565),
    textOnMine: Color(0xFF1A1405),
    textOnOther: Colors.white,
    isDarkBackground: true,
  ),
];

/// Tèm lan apati id li; id enkoni/null/vid = tèm pa defò a
/// (lojik pi, pa janm krache sou yon ansyen id sèvè).
ChatTheme themeById(String? id) {
  for (final theme in chatThemes) {
    if (theme.id == id) return theme;
  }
  return chatThemes.first;
}

/// True si id a se youn nan 8 tèm yo.
bool isKnownThemeId(String? id) => chatThemes.any((t) => t.id == id);

/// Body mesaj sistèm 'theme' la: theme_id a sèlman.
String encodeThemeMessage(String themeId) => themeById(themeId).id;

/// Li body yon mesaj 'theme': retounen theme_id a, oswa null si
/// body a pa yon tèm nou konnen (ansyen mesaj / done sal).
String? decodeThemeMessage(String body) {
  final id = body.trim();
  return isKnownThemeId(id) ? id : null;
}

/// Tèks pil sistèm lan: « [Non] a changé le thème en X » nan lang
/// moun k ap gade a. Kle 'themeChangedBy' la gen {name} ak {theme};
/// si kle a poko ajoute, fraz fransè a parèt jan li ye a.
String themeChangedLabel({
  required String name,
  required String themeId,
  required String Function(String) t,
}) {
  final themeName = themeById(themeId).name(t);
  final template = t('themeChangedBy');
  if (template == 'themeChangedBy') {
    return '$name a changé le thème en $themeName';
  }
  return template.replaceAll('{name}', name).replaceAll('{theme}', themeName);
}

String _newUuid() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int start, int end) => bytes
      .sublist(start, end)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-'
      '${hex(10, 16)}';
}

/// Sèvis tèm pataje a (singleton): li tèm yon diskisyon an tan
/// reyèl, chanje l pou toude patisipan yo.
class ChatThemeService {
  ChatThemeService._();
  static final ChatThemeService instance = ChatThemeService._();

  SupabaseClient get _client => Supabase.instance.client;

  /// Dènye theme_id nou konnen pa diskisyon (pou picker a louvri
  /// sou bon tèm lan touswit, san tann rezo a).
  final Map<String, String> _known = {};

  /// Dènye tèm nou konnen pou diskisyon an ('default' si nou
  /// poko janm li l).
  String knownThemeId(String conversationId) =>
      _known[conversationId] ?? defaultThemeId;

  /// Stream theme_id diskisyon an: premye valè a soti nan fetch
  /// sèvè a, apre sa realtime la pouse chak chanjman (pa m oswa
  /// lòt moun lan). Pa gen liy sou sèvè a = 'default'. Lè stream
  /// lan anile, kanal realtime la netwaye nèt.
  ///
  /// Erè rezo / tab poko kreye: stream lan bay 'default' epi li
  /// rete louvri — diskisyon an pa janm bloke sou yon tèm.
  Stream<String> themeIdStream(String conversationId) {
    late StreamController<String> controller;
    RealtimeChannel? channel;
    var closed = false;
    String? last;

    void emit(String? themeId) {
      if (closed) return;
      final id = themeById(themeId).id;
      _known[conversationId] = id;
      if (id == last) return;
      last = id;
      controller.add(id);
    }

    controller = StreamController<String>(
      onListen: () async {
        // 1) Valè aktyèl la sou sèvè a.
        try {
          final row = await _client
              .from('conversation_themes')
              .select('theme_id')
              .eq('conversation_id', conversationId)
              .maybeSingle()
              .timeout(const Duration(seconds: 15));
          emit(row?['theme_id']?.toString());
        } catch (error) {
          logError('themeFetch', error);
          emit(defaultThemeId);
        }
        if (closed) return;
        // 2) Realtime: chak insert/update/delete sou liy diskisyon an.
        try {
          channel = _client.channel(
            'ken-theme-$conversationId-'
            '${DateTime.now().microsecondsSinceEpoch}',
          );
          channel!.onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'conversation_themes',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'conversation_id',
              value: conversationId,
            ),
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                emit(defaultThemeId);
              } else {
                emit(payload.newRecord['theme_id']?.toString());
              }
            },
          );
          channel!.subscribe();
        } catch (error) {
          logError('themeRealtime', error);
        }
      },
      onCancel: () async {
        closed = true;
        final ch = channel;
        channel = null;
        if (ch != null) {
          try {
            await _client.removeChannel(ch);
          } catch (error) {
            logError('themeRealtimeClose', error);
          }
        }
      },
    );
    return controller.stream;
  }

  /// Menm stream lan, men ak objè [ChatTheme] la pare pou UI a.
  Stream<ChatTheme> themeStream(String conversationId) =>
      themeIdStream(conversationId).map(themeById);

  /// Chanje tèm diskisyon an pou toude moun yo: upsert liy
  /// `conversation_themes` la, apre mesaj sistèm kind 'theme' la
  /// (body = theme_id) pou pil « [Non] a changé le thème en X » la
  /// parèt nan diskisyon an toude bò.
  ///
  /// Voye erè si upsert la echwe (tèm lan pa chanje). Si sèlman
  /// mesaj sistèm lan echwe, tèm lan chanje kanmenm via realtime
  /// la epi metòd la pa voye erè (anons la manke, se tout).
  /// [announce] = false: chanje tèm lan san mesaj sistèm.
  Future<void> setTheme(
    String conversationId,
    String themeId, {
    bool announce = true,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) {
      throw AuthException(AppSettings.instance.t('notSignedIn'));
    }
    final theme = themeById(themeId);
    await _client.from('conversation_themes').upsert(
      {
        'conversation_id': conversationId,
        'theme_id': theme.id,
        'updated_by': uid,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      onConflict: 'conversation_id',
    ).timeout(const Duration(seconds: 15));
    _known[conversationId] = theme.id;
    if (!announce) return;
    try {
      await _client.from('messages').insert({
        'id': _newUuid(),
        'conversation_id': conversationId,
        'sender_id': uid,
        'kind': themeMessageKind,
        'body': encodeThemeMessage(theme.id),
      }).timeout(const Duration(seconds: 15));
    } catch (error) {
      // Tèm lan deja chanje; sèlman anons la manke (egz. constraint
      // kind la poko mete ajou sou sèvè a).
      logError('themeSystemMessage', error);
    }
  }
}

/// Fon diskisyon an ak tèm lan: gradient ki anime dousman (400 ms)
/// lè tèm lan chanje, san flash. Mete lis mesaj yo kòm [child].
class ThemedChatBackground extends StatelessWidget {
  const ThemedChatBackground({
    super.key,
    required this.theme,
    required this.child,
    this.dark = false,
  });

  final ChatTheme theme;
  final Widget child;

  /// Mòd sombre app la (sèlman tèm pa defò a reyaji a li).
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: theme.backgroundFor(dark: dark),
        ),
      ),
      child: child,
    );
  }
}

/// Louvri picker tèm lan (bottom sheet, griy 4 kolòn ak preview
/// fon + 2 bul pou chak tèm). Tap sou yon tèm = li aplike touswit
/// pou toude moun yo ([ChatThemeService.setTheme] + mesaj sistèm),
/// sheet la fèmen. Retounen theme_id yo chwazi a, oswa null si yo
/// fèmen sheet la san chwazi / menm tèm lan.
Future<String?> showThemePicker(
  BuildContext context,
  String conversationId,
  String currentId,
) async {
  final t = AppSettings.instance.t;
  final dark = AppSettings.instance.dark.value;
  final sheetBg = dark ? const Color(0xFF141417) : Colors.white;
  final fg = dark ? Colors.white : const Color(0xFF111114);
  final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);

  String label(String key, String fallback) {
    final translated = t(key);
    return translated == key ? fallback : translated;
  }

  final chosen = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.88,
    ),
    backgroundColor: sheetBg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              12,
              20,
              20 + MediaQuery.viewInsetsOf(sheetContext).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sub.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  label('themeChatTitle', 'Thème de la discussion'),
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  label(
                    'themeChatSubtitle',
                    'Le thème change pour vous deux, en temps réel.',
                  ),
                  style: TextStyle(fontSize: 13.5, color: sub),
                ),
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.72,
                  ),
                  itemCount: chatThemes.length,
                  itemBuilder: (context, index) {
                    final theme = chatThemes[index];
                    final selected = theme.id == currentId;
                    return GestureDetector(
                      onTap: () => Navigator.of(sheetContext).pop(theme.id),
                      child: Column(
                        children: [
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: theme.backgroundFor(dark: dark),
                                ),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: selected
                                      ? theme.accent
                                      : sub.withValues(alpha: 0.25),
                                  width: selected ? 2.5 : 1,
                                ),
                              ),
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: 7,
                                    top: 10,
                                    child: _PreviewBubble(
                                      color: theme.bubbleOther,
                                    ),
                                  ),
                                  Positioned(
                                    right: 7,
                                    bottom: 10,
                                    child: _PreviewBubble(
                                      color: theme.bubbleMine,
                                    ),
                                  ),
                                  if (selected)
                                    Positioned(
                                      right: 5,
                                      top: 5,
                                      child: Container(
                                        padding: const EdgeInsets.all(2),
                                        decoration: BoxDecoration(
                                          color: theme.accent,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.check_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            // Non kout nan griy la: « Soleil »
                            // olye « Coucher de S... » koupe.
                            theme.id == 'coucher'
                                ? 'Soleil'
                                : theme.name(t),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                              color: fg,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  if (chosen == null || chosen == currentId) return null;
  try {
    await ChatThemeService.instance.setTheme(conversationId, chosen);
  } catch (error) {
    logError('themeSet', error);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            label(
              'themeChangeFailed',
              'Impossible de changer le thème. Réessayez.',
            ),
          ),
        ),
      );
    }
    return null;
  }
  return chosen;
}

/// Ti bul preview nan picker a.
class _PreviewBubble extends StatelessWidget {
  const _PreviewBubble({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 26,
      height: 13,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(7),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
    );
  }
}
