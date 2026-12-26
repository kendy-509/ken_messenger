import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'emoji_3d.dart';
import 'ken_emoji_catalog.dart';

/// **Ken Emoji** — panèl emoji 3D Ken Messenger la (2026-12-26):
/// Emoji 3D modèn nan tout kategori Unicode yo (figi/emotion,
/// moun/jès, bèt/nati, manje, vwayaj, aktivite, objè, senbòl,
/// drapo), resan yo an premye, san rechèch (Kendy 2026-12-26). Sous foto yo: Microsoft
/// Fluent Emoji, lisans MIT (avi a nan assets/ken_emoji/).
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.dark,
    required this.onPick,
    required this.onBackspace,
    this.onClose,
  });

  final bool dark;
  final ValueChanged<String> onPick;
  final VoidCallback onBackspace;

  /// Fèmen panèl la (ti X la). Peze chan mesaj la fèmen l tou.
  final VoidCallback? onClose;

  static final List<String> recents = <String>[];

  static void remember(String emoji) {
    recents.remove(emoji);
    recents.insert(0, emoji);
    if (recents.length > 32) recents.removeRange(32, recents.length);
  }

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

/// Tit kategori yo nan 4 lang app la.
const Map<String, Map<String, String>> _categoryTitles = {
  'fr': {
    'recents': 'Récents',
    'Smileys & Emotion': 'Émotions',
    'People & Body': 'Gestes & personnes',
    'Animals & Nature': 'Animaux & nature',
    'Food & Drink': 'Nourriture',
    'Travel & Places': 'Voyage & lieux',
    'Activities': 'Activités',
    'Objects': 'Objets',
    'Symbols': 'Symboles',
    'Flags': 'Drapeaux',
  },
  'ht': {
    'recents': 'Resan',
    'Smileys & Emotion': 'Emosyon',
    'People & Body': 'Jès & moun',
    'Animals & Nature': 'Bèt & nati',
    'Food & Drink': 'Manje',
    'Travel & Places': 'Vwayaj & kote',
    'Activities': 'Aktivite',
    'Objects': 'Objè',
    'Symbols': 'Senbòl',
    'Flags': 'Drapo',
  },
  'en': {
    'recents': 'Recent',
    'Smileys & Emotion': 'Emotions',
    'People & Body': 'People & gestures',
    'Animals & Nature': 'Animals & nature',
    'Food & Drink': 'Food & drink',
    'Travel & Places': 'Travel & places',
    'Activities': 'Activities',
    'Objects': 'Objects',
    'Symbols': 'Symbols',
    'Flags': 'Flags',
  },
  'es': {
    'recents': 'Recientes',
    'Smileys & Emotion': 'Emociones',
    'People & Body': 'Gestos y personas',
    'Animals & Nature': 'Animales y naturaleza',
    'Food & Drink': 'Comida',
    'Travel & Places': 'Viajes y lugares',
    'Activities': 'Actividades',
    'Objects': 'Objetos',
    'Symbols': 'Símbolos',
    'Flags': 'Banderas',
  },
};

class _EmojiPanelState extends State<EmojiPanel> {
  int _page = 0;
  late final PageController _pageController;

  // Kategori yo fiks pandan panèl la ouvè: chwazi yon emoji pa
  // deplase paj yo anba dwèt moun nan.
  late final List<String> _names;

  @override
  void initState() {
    super.initState();
    // Resan yo an premye lè yo egziste, tankou egzanp Kendy a.
    _names = <String>[
      if (EmojiPanel.recents.isNotEmpty) 'recents',
      ...kenEmojiCategories.keys,
    ];
    _pageController = PageController(initialPage: _page);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  static const Map<String, IconData> _categoryIcons = {
    'recents': Icons.history_rounded,
    'Smileys & Emotion': Icons.sentiment_satisfied_alt_rounded,
    'People & Body': Icons.people_alt_rounded,
    'Animals & Nature': Icons.pets_rounded,
    'Food & Drink': Icons.restaurant_rounded,
    'Travel & Places': Icons.flight_rounded,
    'Activities': Icons.sports_soccer_rounded,
    'Objects': Icons.lightbulb_outline_rounded,
    'Symbols': Icons.tag_rounded,
    'Flags': Icons.flag_rounded,
  };

  String _title(String key) {
    final lang = AppSettings.instance.language.value;
    return _categoryTitles[lang]?[key] ?? _categoryTitles['fr']![key] ?? key;
  }

  List<String> _emojisFor(String category) {
    if (category == 'recents') return EmojiPanel.recents;
    return [
      for (final e in kenEmojiCategories[category] ?? const <KenEmojiEntry>[])
        e.emoji,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final names = _names;
    if (_page >= names.length) _page = names.length - 1;
    // Panèl la pa kouvri twòp bagay nan chat la (Kendy): wotè
    // tankou klavye a, 34% ekran an maksimòm, diskisyon an rete vizib.
    final screenH = MediaQuery.sizeOf(context).height;
    // Ti tab bar anba a monte yon ti kras (Kendy 2026-12-26): espas
    // konfò anba li = wotè ba navigasyon telefòn lan + 12, pou li
    // pa kole nan tèt anba ekran an ni sou ba navigasyon an. Wotè
    // panèl la grandi menm kantite a pou griy la pa pèdi plas.
    // Li dirèkteman nan View la: Scaffold la retire padding anba a
    // nan MediaQuery a, men ba navigasyon an rete la vre.
    final view = View.of(context);
    final navBottom = view.viewPadding.bottom / view.devicePixelRatio;
    final tabBarBottomSpace = navBottom + 12;
    return Container(
      height: (screenH * 0.34 > 260 ? 260 : screenH * 0.34) + navBottom + 4,
      color: dark ? const Color(0xFF12151D) : Colors.white,
      child: Column(
        children: [
          // Ti etikèt diskrè sèlman, pa antèt, pa X (Kendy).
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Ken Emoji',
                style: TextStyle(
                  // Lisib epi fonse (Kendy), toujou piti epi diskrè.
                  color: dark ? Colors.white : const Color(0xFF1A1D26),
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ),
          // Glise monte/desann nan griy la pou wè lòt emoji yo pase;
          // glise agoch/adwat pou chanje kategori a (chan an).
          Expanded(
            child: PageView.builder(
              key: const ValueKey('ken-emoji-pages'),
              controller: _pageController,
              itemCount: names.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, page) {
                final emojis = _emojisFor(names[page]);
                return GridView.builder(
                  key: ValueKey('ken-emoji-grid-${names[page]}'),
                  padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 8,
                    mainAxisSpacing: 2,
                    crossAxisSpacing: 2,
                  ),
                  itemCount: emojis.length,
                  itemBuilder: (context, i) {
                    final emoji = emojis[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        EmojiPanel.remember(emoji);
                        widget.onPick(emoji);
                        setState(() {});
                      },
                      child: Center(
                        child: KenEmoji3D(emoji, size: 38),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          // Ba kategori          // Kategori yo nan yon ti chan/ba apa anba a: tab bar fiks,
          // li pa deranje griy la ni kouvri emoji yo.
          Container(
            key: const ValueKey('ken-emoji-tabbar'),
            height: 46,
            margin: EdgeInsets.fromLTRB(10, 2, 10, tabBarBottomSpace),
            decoration: BoxDecoration(
              color: dark ? const Color(0xFF1D212E) : const Color(0xFFF1F3F8),
              borderRadius: BorderRadius.circular(23),
              border: Border.all(
                color: dark ? const Color(0xFF232837) : const Color(0xFFE6E9F2),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (final name in names)
                  IconButton(
                    key: ValueKey('ken-emoji-cat-$name'),
                    tooltip: _title(name),
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints.tightFor(width: 38, height: 44),
                    style: IconButton.styleFrom(
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      minimumSize: const Size(38, 40),
                      backgroundColor: _page == names.indexOf(name)
                          ? const Color(0xFF2F7CF6).withValues(alpha: 0.16)
                          : Colors.transparent,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                    onPressed: () => _pageController.animateToPage(
                      names.indexOf(name),
                      duration: const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                    ),
                    icon: Icon(
                      _categoryIcons[name] ?? Icons.emoji_emotions_rounded,
                      size: 23,
                      color: _page == names.indexOf(name)
                          ? const Color(0xFF2F7CF6)
                          : (dark ? Colors.white54 : Colors.black45),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}


/// Kontwolè chan mesaj la: token Ken Emoji yo (PUA, gade
/// ken_emoji_catalog.dart) parèt kòm foto 3D 21px anndan chan an,
/// pa janm kare vid ni kòd brit — menm sou telefòn ki pa gen glyph
/// emoji a nan font li. Tèks la rete token anndan chan an sèlman;
/// [plainText] bay emoji estanda yo pou voye/brouillon an.
class KenEmojiTextEditingController extends TextEditingController {
  KenEmojiTextEditingController({super.text});

  /// Tèks la ak emoji estanda (token yo dekode).
  String get plainText => decodeKenEmojiTokens(text);

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final composing = withComposing && value.composing.isValid
        ? value.composing
        : TextRange.empty;
    final children = <InlineSpan>[];
    final buffer = StringBuffer();
    var bufferStart = 0;

    void flush(int end) {
      if (buffer.isEmpty) return;
      final segment = buffer.toString();
      buffer.clear();
      // Souliye pati composing lan (klavye a), tankou defo a.
      if (composing.isValid &&
          composing.start < end &&
          composing.end > bufferStart) {
        final from = (composing.start - bufferStart).clamp(0, segment.length);
        final to = (composing.end - bufferStart).clamp(0, segment.length);
        if (from > 0) {
          children
              .add(TextSpan(text: segment.substring(0, from), style: style));
        }
        if (to > from) {
          children.add(TextSpan(
            text: segment.substring(from, to),
            style: (style ?? const TextStyle())
                .copyWith(decoration: TextDecoration.underline),
          ));
        }
        if (to < segment.length) {
          children
              .add(TextSpan(text: segment.substring(to), style: style));
        }
      } else {
        children.add(TextSpan(text: segment, style: style));
      }
    }

    for (var i = 0; i < text.length; i++) {
      final entry = kenEmojiEntryForToken(text[i]);
      if (entry == null) {
        if (buffer.isEmpty) bufferStart = i;
        buffer.write(text[i]);
        continue;
      }
      flush(i);
      children.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Image.asset(
          entry.asset,
          width: 21,
          height: 21,
          fit: BoxFit.contain,
          cacheWidth: 96,
          filterQuality: FilterQuality.medium,
          // Si foto a ta manke, emoji estanda a parèt, pa token an.
          errorBuilder: (context, error, stack) =>
              Text(entry.emoji, style: style),
        ),
      ));
    }
    flush(text.length);
    return TextSpan(style: style, children: children);
  }
}

/// Mete [emoji] nan [controller] kote kisè a ye a. Nan chan mesaj
/// la ([KenEmojiTextEditingController]) emoji katalòg la antre kòm
/// token 1 karaktè pou l parèt an 3D; lòt chan yo resevwa emoji
/// estanda a jan anvan.
void insertEmojiAtCursor(TextEditingController controller, String emoji) {
  if (controller is KenEmojiTextEditingController) {
    emoji = kenEmojiTokenFor(emoji) ?? emoji;
  }
  final value = controller.value;
  final start =
      value.selection.start < 0 ? value.text.length : value.selection.start;
  final end = value.selection.end < 0 ? value.text.length : value.selection.end;
  final next = value.text.replaceRange(start, end, emoji);
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: start + emoji.length),
  );
}

/// Efase dènye grapheme la (emoji konplè, pa mwatye l).
void deleteLastGrapheme(TextEditingController controller) {
  final value = controller.value;
  var end = value.selection.end < 0 ? value.text.length : value.selection.end;
  final start = value.selection.start < 0 ? end : value.selection.start;
  if (start != end) {
    final next = value.text.replaceRange(start, end, '');
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start),
    );
    return;
  }
  if (end == 0) return;
  // Rekile sou sekans ZWJ / varyasyon / koulè po / drapo.
  var cut = end;
  while (cut > 0) {
    final before = value.text.substring(0, cut);
    final runes = before.runes.toList();
    final last = runes.last;
    cut -= String.fromCharCode(last).length;
    if (last == 0x200D ||
        last == 0xFE0F ||
        (last >= 0x1F3FB && last <= 0x1F3FF)) {
      continue;
    }
    // Si anvan an se ZWJ, kontinye efase pati anvan an tou.
    if (cut > 0 && value.text.substring(0, cut).runes.last == 0x200D) {
      cut -= 1;
      continue;
    }
    break;
  }
  final next = value.text.replaceRange(cut, end, '');
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: cut),
  );
}
