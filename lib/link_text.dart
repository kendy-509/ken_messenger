import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_settings.dart';
import 'ken_emoji_catalog.dart';
import 'nav.dart';

/// Pwen 1 — lyen klikab nan mesaj yo, ak pwoteksyon anti-twompri.
///
/// Sèlman lyen eksplisit `http://`, `https://` ak `www.` yo vin
/// klikab. Chak kandida pase nan [Uri.tryParse], epi se VRÈ host
/// la (pa tèks anvan `@` la) ki deside si lyen an sispèk:
/// host punycode (`xn--...`), adrès IP, userinfo
/// (`https://paypal.com@evil.com`), port dwòl, host entènasyonal
/// oswa raccourcisseur (destinasyon an kache) = avètisman ak vrè
/// host la anvan ouvèti. Kenbe lyen an (long-press) kopye l.
enum LinkSuspicion {
  punycode,
  ipAddress,
  userInfo,
  unusualPort,
  internationalHost,
  shortener,
}

/// Yon lyen detekte nan tèks yon mesaj.
class DetectedLink {
  const DetectedLink({
    required this.start,
    required this.end,
    required this.displayText,
    required this.uri,
    required this.host,
    required this.suspicions,
  });

  /// Pozisyon nan tèks orijinal la (end eksklizif).
  final int start;
  final int end;

  /// Tèks jan moun lan ekri l la (san ponktyasyon final la).
  final String displayText;

  /// URI normalise a (`www.` vin `https://www.`).
  final Uri uri;

  /// Vrè host la, an miniskil, san pwen final la.
  final String host;

  final Set<LinkSuspicion> suspicions;

  bool get suspicious => suspicions.isNotEmpty;
}

const Set<String> _shortenerHosts = {
  'bit.ly',
  'tinyurl.com',
  't.co',
  'goo.gl',
  'ow.ly',
  'is.gd',
  'buff.ly',
  'cutt.ly',
  'rb.gy',
  'shorturl.at',
  'rebrand.ly',
  's.id',
  'v.gd',
};

final RegExp _candidatePattern = RegExp(
  r'(?:https?://|www\.)[^\s<>"'
  "'"
  r'«»]+',
  caseSensitive: false,
);

/// Retire ponktyasyon final ki pa fè pati lyen an (pwen fraz la,
/// parantèz ki fèmen yon fraz, elatriye) san kraze yon URL ki gen
/// parantèz balanse ladan l (egz. Wikipedia).
String _trimCandidate(String raw) {
  var text = raw;
  while (text.isNotEmpty) {
    final last = text[text.length - 1];
    if ('.,!?;:…'.contains(last)) {
      text = text.substring(0, text.length - 1);
      continue;
    }
    const pairs = {')': '(', ']': '[', '}': '{'};
    final opener = pairs[last];
    if (opener != null &&
        text.split(last).length - 1 > text.split(opener).length - 1) {
      text = text.substring(0, text.length - 1);
      continue;
    }
    break;
  }
  return text;
}

bool _isIpv4(String host) {
  final parts = host.split('.');
  if (parts.length != 4) return false;
  for (final part in parts) {
    if (part.isEmpty || part.length > 3) return false;
    final value = int.tryParse(part);
    if (value == null || value < 0 || value > 255) return false;
    if (part.length > 1 && part.startsWith('0')) return false;
  }
  return true;
}

bool _looksLikeIpv4(String host) =>
    RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(host);

/// Valide host la etikèt pa etikèt. Retounen suspicions yo, oswa
/// null si host la pa yon vrè host (lyen an pa klikab ditou).
Set<LinkSuspicion>? _validateHost(String host) {
  if (host.isEmpty || host.length > 253) return null;
  final suspicions = <LinkSuspicion>{};
  if (host.contains(':')) {
    // IPv6 literal: vrè host, men sispèk pou yon mesaj chat.
    return {LinkSuspicion.ipAddress};
  }
  if (_looksLikeIpv4(host)) {
    return _isIpv4(host) ? {LinkSuspicion.ipAddress} : null;
  }
  final labels = host.split('.');
  if (labels.length < 2) return null;
  for (final label in labels) {
    if (label.isEmpty || label.length > 63) return null;
    if (label.startsWith('-') || label.endsWith('-')) return null;
    if (label.contains('_')) return null;
    if (label.startsWith('xn--')) {
      suspicions.add(LinkSuspicion.punycode);
      if (!RegExp(r'^xn--[a-z0-9-]+$').hasMatch(label)) return null;
      continue;
    }
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(label)) {
      // Host Unicode/percent-encode (Uri.tryParse encode l):
      // klikab sèlman apre avètisman, jan homograph yo mande l.
      if (label.contains('%') || label.runes.any((r) => r > 127)) {
        suspicions.add(LinkSuspicion.internationalHost);
        continue;
      }
      return null;
    }
  }
  final tld = labels.last;
  final tldOk = tld.startsWith('xn--') ||
      RegExp(r'^[a-z]{2,}$').hasMatch(tld) ||
      suspicions.contains(LinkSuspicion.internationalHost);
  if (!tldOk) return null;
  return suspicions;
}

/// Detekte tout lyen klikab yo nan [text], nan lòd yo parèt la.
/// Yon kandida ki pa pase [Uri.tryParse] ak yon vrè host
/// http/https rete tèks nòmal (pa klikab, pa kopyab).
List<DetectedLink> detectMessageLinks(String text) {
  final links = <DetectedLink>[];
  for (final match in _candidatePattern.allMatches(text)) {
    final raw = _trimCandidate(match.group(0)!);
    if (raw.isEmpty) continue;
    final isWww = raw.toLowerCase().startsWith('www.');
    final uri = Uri.tryParse(isWww ? 'https://$raw' : raw);
    if (uri == null) continue;
    if (uri.scheme != 'http' && uri.scheme != 'https') continue;
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) continue;
    var host = uri.host.toLowerCase();
    if (host.endsWith('.')) host = host.substring(0, host.length - 1);
    final suspicions = _validateHost(host);
    if (suspicions == null) continue;
    if (uri.userInfo.isNotEmpty) suspicions.add(LinkSuspicion.userInfo);
    if (uri.hasPort &&
        !((uri.scheme == 'https' && uri.port == 443) ||
            (uri.scheme == 'http' && uri.port == 80))) {
      suspicions.add(LinkSuspicion.unusualPort);
    }
    if (_shortenerHosts.contains(host)) {
      suspicions.add(LinkSuspicion.shortener);
    }
    links.add(
      DetectedLink(
        start: match.start,
        end: match.start + raw.length,
        displayText: raw,
        uri: uri,
        host: host,
        suspicions: suspicions,
      ),
    );
  }
  return links;
}

/// Tèks mesaj ak lyen klikab + surlignage rechèch la an menm tan.
///
/// - Tap sou yon lyen nòmal: louvri l deyò app la.
/// - Tap sou yon lyen sispèk: dialog ak VRÈ host la, chwa
///   Anile / Kopye / Louvri kanmenm.
/// - Long-press sou yon lyen: kopye URL normalise a (san louvri
///   aksyon mesaj la).
class LinkifiedText extends StatefulWidget {
  const LinkifiedText({
    super.key,
    required this.text,
    required this.style,
    this.highlight = '',
    this.onOpenLink,
    this.onCopyLink,
  });

  final String text;
  final TextStyle style;

  /// Pawòl rechèch la pou make an jòn (Pwen 6), menm anndan lyen.
  final String highlight;

  /// Pou tès yo: ranplase ouvèti/kopi reyèl la.
  final ValueChanged<DetectedLink>? onOpenLink;
  final ValueChanged<DetectedLink>? onCopyLink;

  @override
  State<LinkifiedText> createState() => _LinkifiedTextState();
}

class _LinkifiedTextState extends State<LinkifiedText> {
  final List<GestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  Color get _linkColor {
    final base = widget.style.color ?? Colors.black;
    return base.computeLuminance() > 0.5
        ? const Color(0xFF8EC5FF)
        : const Color(0xFF1D6FE0);
  }

  Future<void> _open(DetectedLink link) async {
    if (widget.onOpenLink != null) {
      widget.onOpenLink!(link);
      return;
    }
    final t = AppSettings.instance.t;
    if (link.suspicious) {
      final choice = await safeShowDialog<String>(
        context: context,
        guardKey: 'suspicious-link',
        builder: (dialogContext) => AlertDialog(
          icon: const Icon(
            Icons.warning_amber_rounded,
            color: Color(0xFFF59E0B),
            size: 34,
          ),
          title: Text(t('linkSuspiciousTitle')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(t('linkSuspiciousBody')),
              const SizedBox(height: 14),
              Text(
                t('linkRealHost').replaceAll('{host}', link.host),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              SelectableText(
                link.uri.toString(),
                style: const TextStyle(fontSize: 13),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => safePop(dialogContext, 'cancel'),
              child: Text(t('cancel')),
            ),
            TextButton(
              onPressed: () => safePop(dialogContext, 'copy'),
              child: Text(t('copyLink')),
            ),
            FilledButton(
              onPressed: () => safePop(dialogContext, 'open'),
              child: Text(t('linkOpenAnyway')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (choice == 'copy') {
        await _copy(link);
        return;
      }
      if (choice != 'open') return;
    }
    var opened = false;
    try {
      opened = await launchUrl(
        link.uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(t('linkOpenFailed')),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _copy(DetectedLink link) async {
    if (widget.onCopyLink != null) {
      widget.onCopyLink!(link);
      return;
    }
    await Clipboard.setData(ClipboardData(text: link.uri.toString()));
    if (!mounted) return;
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppSettings.instance.t('linkCopied')),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  /// Emoji katalòg Ken yo anndan tèks melanje a parèt an foto 3D
  /// (WidgetSpan), pa glyph font telefòn lan: sou telefòn ki pa
  /// gen nouvo emoji yo, bul la pa montre ▯ ankò. Lyen yo rete
  /// klikab (emoji anndan yon lyen rete tèks lyen an).
  List<InlineSpan> _emojiSpans(
    String segment,
    TextStyle baseStyle, {
    GestureRecognizer? recognizer,
  }) {
    if (segment.isEmpty || recognizer != null) {
      return [
        TextSpan(text: segment, style: baseStyle, recognizer: recognizer),
      ];
    }
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final match in kenEmojiPattern.allMatches(segment)) {
      final asset = kenEmojiAssetFor(match.group(0)!);
      if (asset == null) continue;
      if (match.start > cursor) {
        spans.add(TextSpan(
            text: segment.substring(cursor, match.start), style: baseStyle));
      }
      final size = (baseStyle.fontSize ?? 16) * 1.28;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Image.asset(
          asset,
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: 96,
          filterQuality: FilterQuality.medium,
          errorBuilder: (context, error, stack) =>
              Text(match.group(0)!, style: baseStyle),
        ),
      ));
      cursor = match.end;
    }
    if (cursor == 0) {
      return [TextSpan(text: segment, style: baseStyle)];
    }
    if (cursor < segment.length) {
      spans.add(TextSpan(text: segment.substring(cursor), style: baseStyle));
    }
    return spans;
  }

  /// Mete surlignage rechèch la sou yon moso tèks [segment] ki
  /// kòmanse nan pozisyon [offset] nan tèks konplè a.
  List<InlineSpan> _highlightSpans(
    String segment,
    TextStyle baseStyle, {
    GestureRecognizer? recognizer,
  }) {
    final needle = widget.highlight.trim().toLowerCase();
    if (needle.isEmpty || segment.isEmpty) {
      return _emojiSpans(segment, baseStyle, recognizer: recognizer);
    }
    final lower = segment.toLowerCase();
    final spans = <InlineSpan>[];
    var start = 0;
    while (true) {
      final index = lower.indexOf(needle, start);
      if (index < 0) {
        if (start < segment.length) {
          spans.add(TextSpan(
            text: segment.substring(start),
            style: baseStyle,
            recognizer: recognizer,
          ));
        }
        break;
      }
      if (index > start) {
        spans.add(TextSpan(
          text: segment.substring(start, index),
          style: baseStyle,
          recognizer: recognizer,
        ));
      }
      spans.add(TextSpan(
        text: segment.substring(index, index + needle.length),
        style: baseStyle.copyWith(
          backgroundColor: const Color(0xFFFFE082),
          color: const Color(0xFF111114),
          fontWeight: FontWeight.w800,
        ),
        recognizer: recognizer,
      ));
      start = index + needle.length;
    }
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final links = detectMessageLinks(widget.text);
    if (links.isEmpty && widget.highlight.trim().isEmpty) {
      if (!kenEmojiPattern.hasMatch(widget.text)) {
        return Text(widget.text, style: widget.style);
      }
      return Text.rich(
        TextSpan(children: _emojiSpans(widget.text, widget.style)),
        style: widget.style,
      );
    }

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final link in links) {
      if (link.start > cursor) {
        spans.addAll(_highlightSpans(
          widget.text.substring(cursor, link.start),
          widget.style,
        ));
      }
      // Yon sèl span pran yon sèl recognizer: _LinkRecognizer
      // konpoze tap + long-press yo nan menm aren an.
      final linkStyle = widget.style.copyWith(
        color: link.suspicious ? const Color(0xFFF59E0B) : _linkColor,
        decoration: TextDecoration.underline,
        decorationColor: link.suspicious ? const Color(0xFFF59E0B) : _linkColor,
        decorationStyle: link.suspicious
            ? TextDecorationStyle.wavy
            : TextDecorationStyle.solid,
        fontWeight: FontWeight.w600,
      );
      spans.addAll(_highlightSpans(
        link.displayText,
        linkStyle,
        recognizer: _LinkRecognizer(
          onTapLink: () => unawaited(_open(link)),
          onLongPressLink: () => unawaited(_copy(link)),
          register: _recognizers.add,
        ),
      ));
      cursor = link.end;
    }
    if (cursor < widget.text.length) {
      spans.addAll(_highlightSpans(
        widget.text.substring(cursor),
        widget.style,
      ));
    }
    return Text.rich(TextSpan(children: spans), style: widget.style);
  }
}

/// Tap recognizer ki pote long-press la tou: yon span pran yon
/// sèl recognizer, epi semantik RenderParagraph la rekonèt sèlman
/// tip Tap/LongPress yo — sou-klas Tap la pase, long-press la
/// anrejistre nan menm aren an epi li genyen sou long-press bul
/// mesaj la (jès ki pi anndan an).
class _LinkRecognizer extends TapGestureRecognizer {
  _LinkRecognizer({
    required VoidCallback onTapLink,
    required VoidCallback onLongPressLink,
    required void Function(GestureRecognizer) register,
  }) {
    onTap = onTapLink;
    _longPress = LongPressGestureRecognizer()..onLongPress = onLongPressLink;
    register(this);
    register(_longPress);
  }

  late final LongPressGestureRecognizer _longPress;

  @override
  void addPointer(PointerDownEvent event) {
    super.addPointer(event);
    _longPress.addPointer(event);
  }
}
