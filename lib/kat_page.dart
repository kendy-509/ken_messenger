import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'kat_service.dart';
import 'skeleton.dart';

/// Tab Kat la: vèt referans la, pi bèl toujou — kat desine,
/// seleksyon lò anime, do kat lòt bò a sèlman, bouton
/// Depoze / Bati / Manje, endikasyon lojik an tan reyèl.
const _gold = Color(0xFFFFC94D);
const _blue = Color(0xFF2F7CF6);

class KatTable extends StatefulWidget {
  const KatTable({
    super.key,
    required this.dark,
    required this.session,
    required this.myId,
    required this.otherId,
    required this.myName,
    required this.otherName,
    this.myPhotoUrl,
    this.otherPhotoUrl,
  });

  final bool dark;
  final GameSession session;
  final String myId;
  final String otherId;
  final String myName;
  final String otherName;
  final String? myPhotoUrl;
  final String? otherPhotoUrl;

  @override
  State<KatTable> createState() => _KatTableState();
}

class _KatTableState extends State<KatTable>
    with WidgetsBindingObserver {
  late final Stream<(KatState?, List<String>)> _stream;
  String? _selectedCard;
  final Set<int> _selectedGroups = {};
  bool _busy = false;
  String _lastHandKey = '';
  String _lastGroupsKey = '';
  String? _turnId;

  String Function(String) get t => AppSettings.instance.t;
  GameSession get s => widget.session;
  // Tou a soti nan eta tab la menm (menm evènman realtime ak
  // tab la); sesyon an se rezèv sèlman anvan premye eta a.
  bool get _myTurn =>
      s.isActive && (_turnId ?? s.turnId) == widget.myId;
  bool get _iAmX => widget.myId == s.xPlayerId;

  @override
  void initState() {
    super.initState();
    _stream = KatService.instance.stream(s.id);
    WidgetsBinding.instance.addObserver(this);
    // Resinkronizasyon silansye lè paj la louvri: si yon evènman
    // te pèdi, tou a korije touswit, san rafrechi.
    KatService.instance.resync(s.id);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      KatService.instance.resync(s.id);
    }
  }

  Future<void> _move(String action, List<String> hand) async {
    final card = _selectedCard;
    if (card == null || _busy || !_myTurn) return;
    GameFx.play(strength: 2);
    setState(() => _busy = true);
    try {
      await KatService.instance.move(
        s.id,
        action,
        card,
        action == 'deposit' ? const [] : _selectedGroups.toList(),
      );
      if (mounted) {
        setState(() {
          _selectedCard = null;
          _selectedGroups.clear();
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<(KatState?, List<String>)>(
      stream: _stream,
      builder: (context, snap) {
        final state = snap.data?.$1;
        final hand = snap.data?.$2 ?? const <String>[];
        // Men an oswa tab la chanje: seleksyon an netwaye, endèks
        // gwoup yo pa janm pwente sou move gwoup.
        final handKey = hand.join(',');
        final groupsKey = state == null
            ? ''
            : state.groups.map((g) => g.cards.join('+')).join('|');
        if (handKey != _lastHandKey || groupsKey != _lastGroupsKey) {
          _lastHandKey = handKey;
          _lastGroupsKey = groupsKey;
          _selectedGroups.removeWhere(
            (i) => state == null || i >= state.groups.length,
          );
          if (_selectedCard != null && !hand.contains(_selectedCard)) {
            _selectedCard = null;
            _selectedGroups.clear();
          }
        }
        if (state?.turnId != null) _turnId = state!.turnId;
        if (state == null) {
          return SkeletonBoard(dark: widget.dark);
        }
        return Column(
          children: [
            _mainLine(state),
            const SizedBox(height: 10),
            _table(state, hand),
          ],
        );
      },
    );
  }

  // ---- Liy Main lan sèlman: Kat, soutit gras lisib, tou a,
  //      skor kat leve yo, Main. Tab la pran plas 2 kat non
  //      anlè yo te pran an, byen santre, san defile initil. ----
  Widget _mainLine(KatState st) {
    final dark = widget.dark;
    final card = dark ? const Color(0xFF17171B) : Colors.white;
    final fg = dark ? Colors.white : const Color(0xFF111114);
    final myPile = _iAmX ? st.pileX : st.pileO;
    final otherPile = _iAmX ? st.pileO : st.pileX;
    return Row(
      children: [
        const Icon(Icons.style_rounded, color: _blue, size: 24),
        const SizedBox(width: 8),
        Text('Kat',
            style: TextStyle(
                fontSize: 20, fontWeight: FontWeight.w900, color: fg)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(t('katSubtitle'),
              maxLines: 2,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                  color: fg)),
        ),
        const SizedBox(width: 8),
        // Skor egzak la: kantite kat chak moun leve (26-26 egalite).
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: _blue.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('$myPile - $otherPile',
              style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: _blue)),
        ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text('${t('katHand')} ${st.men}',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w800, color: fg)),
        ),
      ],
    );
  }

  // ---- Tab vèt la ----
  Widget _table(KatState st, List<String> hand) {
    final otherHandCount = _iAmX ? st.handO : st.handX;
    final otherPile = _iAmX ? st.pileO : st.pileX;
    final myPile = _iAmX ? st.pileX : st.pileO;
    final selected = _selectedCard;
    final selValues = _selectedGroups
        .where((i) => i < st.groups.length)
        .map((i) => st.groups[i].value)
        .toList();
    final canCapture = selected != null &&
        selValues.isNotEmpty &&
        katCanPartition(selValues, katCardValue(selected));
    final buildValue = selected == null || selValues.isEmpty
        ? null
        : katCardValue(selected) + selValues.fold<int>(0, (a, b) => a + b);
    // Bati sou bati posib: pil 11 + kat 2 = pil 13, depi w kenbe
    // kat valè nouvo pil la nan men w pou w manje l apre.
    final canBuild = buildValue != null &&
        buildValue <= 13 &&
        hand.any((c) => c != selected && katCardValue(c) == buildValue);

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E7A4F), Color(0xFF075E3B), Color(0xFF054A2E)],
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF075E3B).withValues(alpha: 0.45),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Lòt moun lan: non, do kat yo, pil li.
          Row(
            children: [
              LiveGamePhotoBuilder(
                session: widget.session,
                fallbackUrl: widget.otherPhotoUrl,
                builder: (photo) => CircleAvatar(
                  radius: 19,
                  backgroundColor: Colors.white.withValues(alpha: 0.22),
                  child: (photo != null && photo.isNotEmpty)
                      ? ClipOval(
                          child: CachedNetImage(
                              url: photo, width: 38, height: 38, cacheWidth: 114))
                      : Text(
                          widget.otherName.trim().isEmpty
                              ? '?'
                              : widget.otherName.trim()[0].toUpperCase(),
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.otherName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.white)),
                    Text('$otherHandCount ${t('katInHand')}',
                        style: const TextStyle(
                            fontSize: 13, color: Colors.white70)),
                  ],
                ),
              ),
              _pileChip(otherPile),
              const SizedBox(width: 10),
              _cardBacks(otherHandCount),
            ],
          ),
          const SizedBox(height: 10),
          // Sou tab la.
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(t('katOnTable'),
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: _gold.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                            color: _gold.withValues(alpha: 0.55)),
                      ),
                      child: Text(
                          '${st.tableCards} ${t('katCardsOnTable')}',
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: _gold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (st.groups.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.4),
                    ),
                    child: Column(
                      children: [
                        Text(t('katTableEmpty'),
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                        const SizedBox(height: 3),
                        Text(t('katTableEmptyHint'),
                            style: const TextStyle(
                                fontSize: 13, color: Colors.white70)),
                      ],
                    ),
                  )
                else
                  Wrap(
                    spacing: 10,
                    runSpacing: 12,
                    children: [
                      for (var i = 0; i < st.groups.length; i++)
                        _tableGroup(st.groups[i], i),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text('${t('katMyCards')} · ${hand.length}',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Colors.white)),
              ),
              _pileChip(myPile),
              const SizedBox(width: 8),
              Text('${st.deckCount} ${t('katDeck')}',
                  style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Colors.white70)),
            ],
          ),
          const SizedBox(height: 8),
          _myHand(hand),
          const SizedBox(height: 10),
          _hintBar(st, hand, canCapture, canBuild, buildValue),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _actionButton(
                  label: selected == null
                      ? t('katDeposit')
                      : '${t('katDeposit')} ${katCardRank(selected)}${_suitSymbol(selected)}',
                  enabled: _myTurn && selected != null && !_busy,
                  bg: Colors.white,
                  fg: const Color(0xFF111114),
                  onTap: () => _move('deposit', hand),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionButton(
                  label: buildValue == null
                      ? t('katBuild')
                      : '${t('katBuild')} $buildValue',
                  enabled: _myTurn && canBuild && !_busy,
                  bg: _blue,
                  fg: Colors.white,
                  onTap: () => _move('build', hand),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _actionButton(
                  label: canCapture
                      ? '${t('katCapture')} +${_selectedGroups.where((i) => i < st.groups.length).fold(0, (sum, i) => sum + st.groups[i].cards.length) + 1}'
                      : t('katCapture'),
                  enabled: _myTurn && canCapture && !_busy,
                  bg: const Color(0xFFF5A623),
                  fg: const Color(0xFF111114),
                  onTap: () => _move('capture', hand),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pileChip(int pile) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.style_rounded, size: 15, color: _gold),
          const SizedBox(width: 5),
          Text('${t('katPile')} · $pile',
              style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
        ],
      ),
    );
  }

  Widget _cardBacks(int count) {
    final shown = math.min(count, 6);
    return SizedBox(
      width: shown == 0 ? 0 : 34 + (shown - 1) * 13,
      height: 48,
      child: Stack(
        children: [
          for (var i = 0; i < shown; i++)
            Positioned(
              left: i * 13.0,
              child: Transform.rotate(
                angle: (i - (shown - 1) / 2) * 0.06,
                child: Container(
                  width: 34,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF3E8BFF), Color(0xFF1D4ED8)],
                    ),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Colors.white, width: 1.6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.30),
                        blurRadius: 6,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Icon(Icons.style_rounded,
                        size: 16, color: Colors.white70),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _suitSymbol(String card) {
    switch (katCardSuit(card)) {
      case 'S':
        return '♠';
      case 'H':
        return '♥';
      case 'D':
        return '♦';
      default:
        return '♣';
    }
  }

  Widget _playingCard(
    String card, {
    required double width,
    bool selected = false,
    bool dimmed = false,
  }) {
    final red = katCardRed(card);
    final color = red ? const Color(0xFFD92D20) : const Color(0xFF111114);
    final height = width * 1.42;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutBack,
      width: width,
      height: height,
      transform: Matrix4.translationValues(0, selected ? -12 : 0, 0),
      decoration: BoxDecoration(
        color: dimmed ? const Color(0xFFE8E8EC) : Colors.white,
        borderRadius: BorderRadius.circular(width * 0.14),
        border: Border.all(
          color: selected ? _gold : Colors.black.withValues(alpha: 0.10),
          width: selected ? 3 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: selected
                ? _gold.withValues(alpha: 0.55)
                : Colors.black.withValues(alpha: 0.28),
            blurRadius: selected ? 16 : 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned(
            top: 4,
            left: 6,
            child: Column(
              children: [
                Text(katCardRank(card),
                    style: TextStyle(
                        fontSize: width * 0.30,
                        fontWeight: FontWeight.w900,
                        color: color,
                        height: 1)),
                Text(_suitSymbol(card),
                    style: TextStyle(
                        fontSize: width * 0.24, color: color, height: 1)),
              ],
            ),
          ),
          Center(
            child: Text(_suitSymbol(card),
                style: TextStyle(fontSize: width * 0.52, color: color)),
          ),
          Positioned(
            bottom: 4,
            right: 6,
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFF111114),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('= ${katCardValue(card)}',
                  style: TextStyle(
                      fontSize: width * 0.20,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
            ),
          ),
          if (selected)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                width: 22,
                height: 22,
                decoration: const BoxDecoration(
                    color: _gold, shape: BoxShape.circle),
                child: const Icon(Icons.check_rounded,
                    size: 15, color: Color(0xFF111114)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tableGroup(KatGroup group, int index) {
    final selected = _selectedGroups.contains(index);
    return Semantics(
      button: _myTurn,
      selected: selected,
      label:
          '${group.cards.map((c) => '${katCardRank(c)}${_suitSymbol(c)}').join(' ')} = ${group.value}',
      child: GestureDetector(
        onTap: _myTurn && !_busy
            ? () => setState(() {
                  if (selected) {
                    _selectedGroups.remove(index);
                  } else {
                    _selectedGroups.add(index);
                  }
                })
            : null,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
          decoration: BoxDecoration(
            color: selected
                ? _gold.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: group.isBuild
                  ? _blue
                  : selected
                      ? _gold
                      : Colors.transparent,
              width: 1.8,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  SizedBox(
                    width: 56 + (group.cards.length - 1) * 22.0,
                    height: 56 * 1.42,
                    child: Stack(
                      children: [
                        for (var i = 0; i < group.cards.length; i++)
                          Positioned(
                            left: i * 22.0,
                            child: _playingCard(group.cards[i],
                                width: 56, selected: selected && i == group.cards.length - 1),
                          ),
                      ],
                    ),
                  ),
                  if (group.isBuild)
                    Positioned(
                      top: -14,
                      right: -4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: _blue,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('${t('katBuild')} ${group.value}',
                            style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w900,
                                color: Colors.white)),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: group.isBuild
                      ? _blue
                      : Colors.black.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  group.cards.length == 1
                      ? '= ${group.value}'
                      : '${group.cards.map(katCardValue).join(' + ')} = ${group.value}',
                  style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: Colors.white),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _myHand(List<String> hand) {
    if (hand.isEmpty) {
      return const SizedBox(height: 30);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = math.min(74.0, constraints.maxWidth / 4.6);
        final overlap = hand.length <= 1
            ? cardWidth
            : math.min(cardWidth * 0.78,
                (constraints.maxWidth - cardWidth) / (hand.length - 1));
        final totalWidth = cardWidth + overlap * (hand.length - 1);
        return SizedBox(
          height: cardWidth * 1.42 + 16,
          child: Center(
            child: SizedBox(
              width: totalWidth,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < hand.length; i++)
                    Positioned(
                      left: i * overlap,
                      bottom: 0,
                      child: Transform.rotate(
                        angle: (i - (hand.length - 1) / 2) * 0.045,
                        child: Semantics(
                          button: _myTurn,
                          selected: _selectedCard == hand[i],
                          label:
                              '${katCardRank(hand[i])}${_suitSymbol(hand[i])}',
                          child: GestureDetector(
                            onTap: _myTurn && !_busy
                                ? () => setState(() {
                                      _selectedCard =
                                          _selectedCard == hand[i]
                                              ? null
                                              : hand[i];
                                    })
                                : null,
                            child: TweenAnimationBuilder<double>(
                              key: ValueKey('hand-${hand[i]}'),
                              tween: Tween(begin: 0, end: 1),
                              duration: Duration(milliseconds: 260 + i * 45),
                              curve: Curves.easeOutBack,
                              builder: (context, v, child) =>
                                  Transform.translate(
                                offset: Offset(0, 26 * (1 - v)),
                                child: Opacity(
                                    opacity: v.clamp(0, 1), child: child),
                              ),
                              child: _playingCard(
                                hand[i],
                                width: cardWidth,
                                selected: _selectedCard == hand[i],
                                dimmed: !_myTurn,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _hintBar(
    KatState st,
    List<String> hand,
    bool canCapture,
    bool canBuild,
    int? buildValue,
  ) {
    final selected = _selectedCard;
    final String text;
    if (s.isFinished || s.status == 'abandoned') {
      text = s.winnerId == null && s.isFinished
          ? '${t('gameDraw')} · ${_iAmX ? st.pileX : st.pileO} - '
              '${_iAmX ? st.pileO : st.pileX}'
          : s.winnerId == widget.myId
              ? t('gameYouWin')
              : t('gameYouLose');
    } else if (!_myTurn) {
      text = t('gameTheirTurn');
    } else if (selected == null) {
      text = t('katChooseCard');
    } else if (canCapture) {
      text =
          '${katCardValue(selected)} ${t('katCanCapture')} (${katCardRank(selected)}${_suitSymbol(selected)})';
    } else if (_selectedGroups.isEmpty) {
      text = st.groups.isEmpty
          ? '${t('katTableEmpty')} — ${t('katDeposit')} ${katCardRank(selected)}${_suitSymbol(selected)}'
          : t('katChooseTable');
    } else if (canBuild) {
      text = '${t('katBuild')} $buildValue';
    } else {
      text = t('katBuildHint');
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        child: Text(
          text,
          key: ValueKey(text),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: canCapture ? const Color(0xFF7CF2B0) : Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _actionButton({
    required String label,
    required bool enabled,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: enabled ? 1 : 0.45,
      child: ElevatedButton(
        onPressed: enabled ? onTap : null,
        style: ElevatedButton.styleFrom(
          backgroundColor: bg,
          foregroundColor: fg,
          disabledBackgroundColor: bg,
          disabledForegroundColor: fg,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 6),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          elevation: enabled ? 4 : 0,
        ),
        child: Text(label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style:
                const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w900)),
      ),
    );
  }
}
