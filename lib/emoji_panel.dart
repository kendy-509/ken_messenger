import 'package:flutter/material.dart';

/// Panèl emoji lejè anndan chat la (1.0.8+11): griy Flutter pi,
/// okenn pake, kategori + Récents (memwa sesyon an sèlman).
class EmojiPanel extends StatefulWidget {
  const EmojiPanel({
    super.key,
    required this.dark,
    required this.onPick,
    required this.onBackspace,
  });

  final bool dark;
  final ValueChanged<String> onPick;
  final VoidCallback onBackspace;

  static final List<String> recents = <String>[];

  static void remember(String emoji) {
    recents.remove(emoji);
    recents.insert(0, emoji);
    if (recents.length > 24) recents.removeRange(24, recents.length);
  }

  @override
  State<EmojiPanel> createState() => _EmojiPanelState();
}

const Map<String, List<String>> _categories = {
  'Émotions': [
    '😀',
    '😂',
    '🤣',
    '😊',
    '😍',
    '🥰',
    '😘',
    '😎',
    '🤔',
    '😴',
    '🥳',
    '😢',
    '😭',
    '😡',
    '🤯',
    '🥺',
    '😱',
    '🙄',
    '😏',
    '🤗',
    '🫡',
    '🤫',
    '🫠',
    '😇',
  ],
  'Amour': [
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '💔',
    '💕',
    '💞',
    '💓',
    '💗',
    '💖',
    '💘',
    '💝',
    '😻',
    '💋',
    '🌹',
    '🥀',
    '💌',
    '🫶',
    '💑',
    '👩‍❤️‍👨',
  ],
  'Fête & Fun': [
    '🎉',
    '🎊',
    '🥳',
    '🎂',
    '🎁',
    '🎈',
    '✨',
    '⭐',
    '🌟',
    '🔥',
    '💯',
    '🏆',
    '🎵',
    '🎶',
    '⚽',
    '🏀',
    '🎮',
    '🍕',
    '🍔',
    '🍟',
    '☕',
    '🍺',
    '🥂',
    '🍾',
  ],
  'Gestes': [
    '👍',
    '👎',
    '👏',
    '🙏',
    '💪',
    '✌️',
    '🤞',
    '👌',
    '🤙',
    '👋',
    '🖐️',
    '✋',
    '🤚',
    '🫰',
    '🤝',
    '👊',
    '✊',
    '☝️',
    '👇',
    '👆',
    '👉',
    '👈',
    '🫵',
    '💅',
  ],
  'Objets': [
    '📱',
    '💻',
    '⌚',
    '📷',
    '🎧',
    '🚗',
    '✈️',
    '🏠',
    '💰',
    '💎',
    '🔑',
    '📌',
    '📍',
    '⏰',
    '📅',
    '✉️',
    '📦',
    '🛒',
    '💡',
    '🔒',
    '🔓',
    '⚡',
    '🌈',
    '☀️',
  ],
};

class _EmojiPanelState extends State<EmojiPanel> {
  String _category = 'Émotions';

  @override
  Widget build(BuildContext context) {
    final dark = widget.dark;
    final fg = dark ? Colors.white : Colors.black87;
    final recents = EmojiPanel.recents;
    final names = <String>[
      if (recents.isNotEmpty) 'Récents',
      ..._categories.keys,
    ];
    final emojis = _category == 'Récents'
        ? recents
        : (_categories[_category] ?? const <String>[]);
    return Container(
      height: 264,
      color: dark ? const Color(0xFF12151D) : Colors.white,
      child: Column(
        children: [
          SizedBox(
            height: 44,
            child: Row(
              children: [
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    children: [
                      for (final name in names)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 7),
                          child: ChoiceChip(
                            label: Text(name),
                            selected: _category == name,
                            showCheckmark: false,
                            onSelected: (_) => setState(() => _category = name),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: widget.onBackspace,
                  icon: Icon(Icons.backspace_outlined, color: fg),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 8),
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
                    child: Text(emoji, style: const TextStyle(fontSize: 27)),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Mete [emoji] nan [controller] kote kisè a ye a.
void insertEmojiAtCursor(TextEditingController controller, String emoji) {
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
