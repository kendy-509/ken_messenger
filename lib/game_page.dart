import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'action_verite_page.dart';
import 'app_settings.dart';
import 'ken_avatar.dart';
import 'balon_page.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'kat_page.dart';
import 'katapilt_page.dart';
import 'knife_page.dart';
import 'kesyon_page.dart';
import 'call_service.dart';
import 'game_mic.dart';
import 'ludo_page.dart';
import 'morpion_page.dart';
import 'quiz_page.dart';
import 'vrai_page.dart';
import 'nav.dart';
import 'ui_polish.dart';

/// Jwèt nan diskisyon an: kategori Amis / Couple, Tic-Tac-Toe an
/// tan reyèl ant 2 moun diskisyon an. Envitasyon foto + non +
/// Entrer/Refuser, skor sou sèvè a, revanj, kite onèt.
/// Entèfas ble/nwa pwofesyonèl, X/O desine, liy gayan anime.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7C5CFC);

class _HubGame {
  const _HubGame({
    required this.id,
    required this.section,
    required this.logo,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String id;
  final int section;
  final Widget logo;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
}

class GamePage extends StatefulWidget {
  const GamePage({
    super.key,
    required this.dark,
    required this.conversationId,
    required this.otherId,
    required this.otherName,
    this.otherPhotoUrl,
    this.myName = '',
    this.myPhotoUrl,
  });

  final bool dark;
  final String conversationId;
  final String otherId;
  final String otherName;
  final String? otherPhotoUrl;
  final String myName;
  final String? myPhotoUrl;

  @override
  State<GamePage> createState() => _GamePageState();
}

/// Sèl makè jwèt NOUVO a: se jwèt sa a ki pran badj NOUVO a
/// epi ki parèt yon sèl fwa an kat vedèt anlè a. Lè yon lòt
/// nouvo jwèt vini, chanje id sa a sèlman, tit la pase ba li.
const String _newGameId = 'ken_quiz';

class _GamePageState extends State<GamePage> with WidgetsBindingObserver {
  late final Stream<GameSession?> _stream;
  bool _busy = false;
  int _category = 0; // 0 Amis, 1 Couple
  int _filter =
      0; // 0 Tout, 1 Aksyon, 2 Estrateji, 3 Kat (Koup = tab la sèlman)
  bool _forceHub = false;
  String? _liveSessionId;
  String? _selfLeftId;
  String? _opponentLeftId;
  String? _expiredSessionId;
  String? _voiceSessionId;

  String get _myId => GameService.instance.myId ?? '';
  String Function(String) get t => AppSettings.instance.t;

  Color get _bg =>
      widget.dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9);
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub =>
      widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get _card => widget.dark ? const Color(0xFF17171B) : Colors.white;

  @override
  void initState() {
    super.initState();
    _stream = GameService.instance.sessionStream(widget.conversationId);
    WidgetsBinding.instance.addObserver(this);
    // Vrè apèl antre: vwa jwèt la koupe touswit, apèl la gen
    // priyorite sou mikwo/odyo a.
    CallService.instance.state.addListener(_onCallState);
    // Resinkronizasyon silansye lè paj la louvri, san rafrechi.
    GameService.instance.resync(widget.conversationId);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    CallService.instance.state.removeListener(_onCallState);
    // Kite paj jwèt la: mikwo a fèmen nèt, okenn koneksyon rete.
    GameVoiceService.instance.disconnect();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      GameService.instance.resync(widget.conversationId);
    }
  }

  void _onCallState() {
    if (CallService.instance.state.value.isActive) {
      GameVoiceService.instance.disconnect();
      _voiceSessionId = null;
    }
  }

  Future<void> _run(Future<GameSession> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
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
    return StreamBuilder<GameSession?>(
      stream: _stream,
      builder: (context, snap) {
        final session = snap.data;
        final Widget body;
        var showResult = false;
        // Envitasyon/sesyon ekspire (24 èdtan): hub la libere, epi
        // nou fèmen ansyen sesyon an sou sèvè a yon sèl fwa.
        if (session != null &&
            (session.isStaleInvite || session.isStaleActive) &&
            _expiredSessionId != session.id) {
          _expiredSessionId = session.id;
          unawaited(
            GameService.instance.leave(session.id).catchError((_) => session),
          );
        }
        final liveSession = session != null &&
                session.isLive &&
                !session.isStaleInvite &&
                !session.isStaleActive
            ? session
            : null;
        // Advèsè a kite Katapilt/Ken Quiz: lòt la soti tou
        // otomatikman, mesaj klè, pa rete bloke nan pati a
        // (Kendy 2026-12-29).
        if (session != null &&
            (session.isKatapilt || session.isQuiz) &&
            session.status == 'abandoned' &&
            _liveSessionId == session.id &&
            _selfLeftId != session.id &&
            _opponentLeftId != session.id) {
          _opponentLeftId = session.id;
          _forceHub = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(t('gameOpponentLeft'))),
              );
            }
          });
        }
        if (liveSession != null) {
          if (_liveSessionId != liveSession.id) {
            _liveSessionId = liveSession.id;
            _forceHub = false;
          }
          // Vwa jwèt la konekte an silans, mikwo fèmen defo.
          if (_voiceSessionId != liveSession.id &&
              !CallService.instance.state.value.isActive) {
            _voiceSessionId = liveSession.id;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                GameVoiceService.instance.autoJoin(liveSession.id);
              }
            });
          }
          body = _buildSession(liveSession);
        } else {
          // Apre jwèt la fini: peze ikon jwèt la montre ekran
          // prensipal Jeux la, pa antre dirèk nan ansyen pati a.
          // Rezilta a rete sèlman si pati a fini devan je w, oswa
          // lòt moun lan mande revanj.
          showResult = session != null &&
              !_forceHub &&
              (_liveSessionId == session.id ||
                  (session.isFinished &&
                      session.rematchRequestedBy != null &&
                      session.rematchRequestedBy != _myId));
          body = showResult ? _buildSession(session) : const SizedBox.shrink();
        }
        // Katapilt Kay: antre dirèk nan batay la apre envitasyon
        // an aksepte, landscape plen ekran san lobby (Kendy
        // 2026-12-25). Lobby a se pou APK apa a sèlman.
        final katapiltSession = liveSession ?? (showResult ? session : null);
        if (katapiltSession != null &&
            katapiltSession.isKatapilt &&
            (katapiltSession.isActive || katapiltSession.isFinished)) {
          return KatapiltTable(
            key: ValueKey('katapilt-${katapiltSession.id}'),
            session: katapiltSession,
            myName: widget.myName,
            otherName: widget.otherName,
            onLeave: () => _run(() async {
              _selfLeftId = katapiltSession.id;
              final left = await GameService.instance.leave(katapiltSession.id);
              if (mounted) setState(() => _forceHub = true);
              return left;
            }),
            onOtherGames: () => _run(() async {
              _selfLeftId = katapiltSession.id;
              final left = await GameService.instance.leave(katapiltSession.id);
              if (mounted) setState(() => _forceHub = true);
              return left;
            }),
            onRematch: () =>
                _run(() => GameService.instance.rematch(katapiltSession.id)),
          );
        }
        if (liveSession == null && !showResult) return _buildHubPage();
        return Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _bg,
            elevation: 0,
            scrolledUnderElevation: 0,
            foregroundColor: _fg,
            leading: IconButton(
              onPressed: () => safePop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
            ),
            titleSpacing: 0,
            title: Text(t('games'),
                maxLines: 1,
                style: TextStyle(
                    fontSize: liveSession?.isQuiz == true ? 18 : 20,
                    fontWeight: FontWeight.w800)),
            actions: [
              // Mikwo an tan reyèl nan tout jwèt yo: peze pou
              // pale, peze ankò pou fèmen (signe a chanje).
              if (liveSession != null)
                GameVoiceButton(sessionId: liveSession.id),
              // Bouton Kite anlè bò Jeux la, toujou aksesib
              // pandan pati a ap jwe, san defile anba.
              if (liveSession != null)
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: TextButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _run(() async {
                            // Ken Quiz: moun ki kite a soti tou,
                            // menm modèl Katapilt (Kendy 2026-12-29).
                            if (liveSession.isQuiz) {
                              _selfLeftId = liveSession.id;
                            }
                            final left = await GameService.instance
                                .leave(liveSession.id);
                            if (liveSession.isQuiz && mounted) {
                              setState(() => _forceHub = true);
                            }
                            return left;
                          }),
                    icon: const Icon(Icons.flag_rounded, size: 18),
                    label: Text(t('gameLeave'),
                        style: const TextStyle(
                            fontSize: 14.5, fontWeight: FontWeight.w800)),
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xFFD92D20),
                      backgroundColor:
                          const Color(0xFFD92D20).withValues(alpha: 0.10),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 7),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999)),
                    ),
                  ),
                ),
            ],
          ),
          body: body,
        );
      },
    );
  }

  // ---- Hub Jwèt: header kole + kategori + filtè ----
  Widget _buildHubPage() {
    return Scaffold(
      backgroundColor: _bg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            elevation: 0,
            scrolledUnderElevation: 0,
            backgroundColor: Colors.transparent,
            foregroundColor: _fg,
            toolbarHeight: 58,
            leading: IconButton(
              onPressed: () => safePop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 22),
            ),
            title: Text(t('games'),
                style:
                    const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            flexibleSpace: IgnorePointer(
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                  child: Container(
                    color: _bg.withValues(alpha: widget.dark ? 0.86 : 0.88),
                  ),
                ),
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(154),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 2, 20, 10),
                child: Column(
                  children: [
                    _categoryTabs(),
                    const SizedBox(height: 8),
                    GameFxToggles(dark: widget.dark),
                    const SizedBox(height: 8),
                    _filterChips(),
                  ],
                ),
              ),
            ),
          ),
          SliverSafeArea(
            top: false,
            sliver: SliverPadding(
              padding: EdgeInsets.fromLTRB(
                  20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
              sliver: SliverToBoxAdapter(
                child: KenFadeSlideSwitcher(
                  child: Column(
                    key: ValueKey('hub-$_category-$_filter'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _hubSections(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<_HubGame> _hubGames() {
    _HubGame g(String id, int section, Widget logo, String title,
            String subtitle) =>
        _HubGame(
          id: id,
          section: section,
          logo: logo,
          title: title,
          subtitle: subtitle,
          onTap: () => _run(() =>
              GameService.instance.invite(widget.conversationId, game: id)),
        );
    final all = <_HubGame>[
      // Action ou Vérité: Amis + Couple (seksyon 0 = parèt nan
      // toude kategori yo, yon sèl fwa nan chak).
      g('action_verite', 0, const ActionVeriteLogo(),
          t('gameActionVerite'), t('avSubtitle')),
      g('katapilt', 0, const KatapiltLogo(), t('gameKatapilt'),
          t('katapiltSubtitle')),
      // Ken Quiz Duel: Amis + Couple (seksyon 1, parèt nan toude).
      g('ken_quiz', 1, const QuizLogo(), t('gameQuiz'),
          t('quizSubtitle')),
      g('knife_hit', 0, const KnifeLogo(), t('gameKnife'), t('knifeSubtitle')),
      g('balon', 0, const BalonLogo(), t('gameBalon'), t('balonSubtitle')),
      g('morpion', 1, const MorpionLogo(), t('gameMorpion'),
          t('morpionSubtitle')),
      g('ludo', 1, const LudoLogo(), t('gameLudo'), t('ludoSubtitle')),
      g('tic_tac_toe', 1, const _TicTacToeLogo(), 'Tic-Tac-Toe',
          t('ticTacToeSubtitle')),
      g('kat', 2, const _KatLogo(), t('gameKat'), t('katSubtitle')),
      g('kesyon_ke', 3, const KesyonLogo(), t('gameKesyon'),
          t('kesyonSubtitle')),
      g('vrai_amour', 3, const VraiLogo(), t('gameVrai'), t('vraiSubtitle')),
    ];
    // Zanmi: jwèt koup yo pa parèt ditou (Koup se tab la sèlman,
    // pa yon chip ankò); Koup: tout jwèt yo rete aksesib.
    if (_category == 0) {
      return all.where((game) => game.section != 3).toList();
    }
    return all;
  }

  List<Widget> _hubSections() {
    final games = _hubGames()
        .where((game) => _filter == 0 || game.section == _filter - 1)
        .toList();
    final sectionTitles = [
      t('gameSectionAction'),
      t('gameSectionStrategy'),
      t('gameSectionCards'),
      t('gameSectionCouple'),
    ];
    final children = <Widget>[];
    // Jwèt NOUVO a parèt yon sèl fwa: kat vedèt la anlè a se
    // sèl aparans li, yo retire l nan lis kategori li a.
    final newGame = games.where((g) => g.id == _newGameId).firstOrNull;
    final showFeatured =
        newGame != null && (_filter == 0 || _filter == newGame.section + 1);
    if (showFeatured) {
      children.add(_featuredCard(newGame));
      children.add(const SizedBox(height: 18));
    }
    for (var section = 0; section < 4; section++) {
      final inSection = games
          .where((g) =>
              g.section == section && !(showFeatured && g.id == _newGameId))
          .toList();
      if (inSection.isEmpty) continue;
      children.add(Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 10),
        child: Text(sectionTitles[section],
            style: TextStyle(
                fontSize: 15, fontWeight: FontWeight.w800, color: _fg)),
      ));
      for (final game in inSection) {
        children.add(_gameCard(
          logo: game.logo,
          title: game.title,
          subtitle: game.subtitle,
          enabled: true,
          onTap: game.onTap,
        ));
        children.add(const SizedBox(height: 10));
      }
      children.add(const SizedBox(height: 8));
    }
    return children;
  }

  Widget _featuredCard(_HubGame game) {
    return KenPressScale(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          onTap: _busy ? null : game.onTap,
          borderRadius: BorderRadius.circular(26),
          child: Ink(
            height: 96,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [_blue, _violet],
              ),
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: _blue.withValues(alpha: 0.32),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 58,
                  height: 58,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SizedBox(
                            width: 52,
                            height: 52,
                            child: Center(child: game.logo)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(t('gameFeaturedNew').toUpperCase(),
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8)),
                      ),
                      const SizedBox(height: 4),
                      Text(game.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 19,
                              fontWeight: FontWeight.w900)),
                      Text(game.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.88),
                              fontSize: 13)),
                    ],
                  ),
                ),
                const Icon(Icons.play_circle_fill_rounded,
                    color: Colors.white, size: 36),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryTabs() {
    final labels = [t('gameFriends'), t('gameCouple')];
    final icons = [Icons.people_alt_rounded, Icons.favorite_rounded];
    return Container(
      height: 52,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: kenMotionDuration(context, 240),
                curve: Curves.easeOutCubic,
                left: _category * width,
                top: 0,
                bottom: 0,
                width: width,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_blue, _violet]),
                    borderRadius: BorderRadius.circular(17),
                    boxShadow: [
                      BoxShadow(
                        color: _blue.withValues(alpha: 0.32),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  for (final i in const [0, 1])
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: _category == i,
                        label: labels[i],
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => _category = i);
                          },
                          child: SizedBox(
                            height: 44,
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(icons[i],
                                      size: 20,
                                      color:
                                          _category == i ? Colors.white : _sub),
                                  const SizedBox(width: 8),
                                  Text(labels[i],
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color:
                                            _category == i ? Colors.white : _fg,
                                      )),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _filterChips() {
    final labels = [
      t('gameFilterAll'),
      t('gameFilterAction'),
      t('gameFilterStrategy'),
      t('gameFilterCards'),
    ];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: labels.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final selected = _filter == i;
          return Semantics(
            button: true,
            selected: selected,
            label: labels[i],
            child: GestureDetector(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() => _filter = i);
              },
              child: AnimatedContainer(
                duration: kenMotionDuration(context, 220),
                curve: Curves.easeOutCubic,
                padding:
                    const EdgeInsets.symmetric(horizontal: 15, vertical: 8),
                decoration: BoxDecoration(
                  gradient: selected
                      ? const LinearGradient(colors: [_blue, _violet])
                      : null,
                  color: selected ? null : _card,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: selected
                        ? Colors.transparent
                        : _fg.withValues(alpha: 0.08),
                  ),
                ),
                child: Text(labels[i],
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : _fg,
                    )),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _gameCard({
    required Widget logo,
    required String title,
    required String subtitle,
    required bool enabled,
    required VoidCallback? onTap,
  }) {
    return KenPressScale(
      child: Material(
        color: _card,
        borderRadius: BorderRadius.circular(26),
        child: InkWell(
          onTap: enabled && !_busy ? onTap : null,
          borderRadius: BorderRadius.circular(26),
          child: SizedBox(
            height: 92,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [_blue, _violet],
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                              width: 52,
                              height: 52,
                              child: Center(child: logo)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: 'Roboto',
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: _fg)),
                        const SizedBox(height: 3),
                        Text(subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontFamily: 'Roboto',
                                fontSize: 13.5,
                                color: _sub)),
                      ],
                    ),
                  ),
                  if (enabled)
                    const Icon(Icons.play_circle_fill_rounded,
                        color: _blue, size: 36)
                  else
                    Icon(Icons.lock_rounded, color: _sub, size: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Sesyon: envitasyon / pati / rezilta ----
  Widget _buildSession(GameSession s) {
    final mine = _myId;
    final iAmInviter = s.inviterId == mine;
    // Balon: chan an rete stab san defile pandan w ap jwe
    // (Kendy 2026-12-20). Pa gen ListView: tablo a pran wotè
    // ki rete a, aksyon yo anba, Quitter la partie anlè a rete
    // nòmal jan l ye a.
    // Morpion 5: tab la chita sou tout ekran an san defile
    // (Kendy 2026-12-24), okenn ListView, aksyon yo anba.
    if (s.isMorpion &&
        (s.isActive || s.isFinished || s.status == 'abandoned')) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
        child: Column(
          children: [
            Expanded(
              child: MorpionTable(
                key: ValueKey('morpion-${s.id}'),
                dark: widget.dark,
                session: s,
                myName: widget.myName,
                otherName: widget.otherName,
                myPhotoUrl: widget.myPhotoUrl,
                otherPhotoUrl: widget.otherPhotoUrl,
              ),
            ),
            if (s.status == 'abandoned') ...[
              const SizedBox(height: 10),
              _messageCard(Icons.flag_rounded, t('gameAbandoned')),
            ],
            const SizedBox(height: 10),
            ..._actions(s),
          ],
        ),
      );
    }
    if (s.isBalon && (s.isActive || s.isFinished || s.status == 'abandoned')) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
        child: Column(
          children: [
            Expanded(
              child: BalonTable(
                key: ValueKey('balon-${s.id}'),
                session: s,
                myId: _myId,
                otherId: widget.otherId,
                myName: widget.myName,
                otherName: widget.otherName,
                myPhotoUrl: widget.myPhotoUrl,
                otherPhotoUrl: widget.otherPhotoUrl,
              ),
            ),
            if (s.status == 'abandoned') ...[
              const SizedBox(height: 12),
              _messageCard(Icons.flag_rounded, t('gameAbandoned')),
            ],
            const SizedBox(height: 12),
            ..._actions(s),
          ],
        ),
      );
    }
    // Ken Quiz: ekran fiks, pa defile, pa balansman.
    // Tablo a chita santre epi li retresi dousman sou ti
    // telefòn pou tout bagay parèt nèt: kat score anlè,
    // bouton Question suivante anba, san espas blan vid.
    // Plas tab bar la rezève sèlman lè pati a fini/kite,
    // kote bouton Nouveau / Plus de jeux yo ye
    // (Kendy 2026-12-29).
    if (s.isQuiz &&
        (s.isActive || s.isFinished || s.status == 'abandoned')) {
      final reserveTabBar = !s.isActive;
      return Padding(
        padding: EdgeInsets.fromLTRB(
            20,
            2,
            20,
            (reserveTabBar ? 96 : 14) +
                MediaQuery.paddingOf(context).bottom),
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => FittedBox(
                  fit: BoxFit.contain,
                  alignment: Alignment.center,
                  child: SizedBox(
                    width: constraints.maxWidth,
                    height: 650,
                    child: QuizTable(
                      key: ValueKey('ken-quiz-${s.id}'),
                      dark: widget.dark,
                      session: s,
                      myName: widget.myName,
                      otherName: widget.otherName,
                      myPhotoUrl: widget.myPhotoUrl,
                      otherPhotoUrl: widget.otherPhotoUrl,
                    ),
                  ),
                ),
              ),
            ),
            if (s.status == 'abandoned') ...[
              const SizedBox(height: 12),
              _messageCard(Icons.flag_rounded, t('gameAbandoned')),
            ],
            const SizedBox(height: 12),
            ..._actions(s),
          ],
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
      children: [
        if ((!s.isKat &&
                !s.isBalon &&
                !s.isKesyon &&
                !s.isVrai &&
                !s.isLudo &&
                !s.isKnife &&
                !s.isMorpion &&
                !s.isQuiz &&
                !s.isActionVerite) ||
            s.isInvited) ...[
          _playersHeader(s),
          const SizedBox(height: 10),
        ],
        if (s.isInvited && !iAmInviter) _invitationCard(s),
        if (s.isInvited && iAmInviter) _waitingCard(s),
        if (s.isQuiz &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          QuizTable(
            key: ValueKey('ken-quiz-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isActionVerite &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          ActionVeriteTable(
            key: ValueKey('action-verite-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isKesyon &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          KesyonTable(
            key: ValueKey('kesyon-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isVrai &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          VraiTable(
            key: ValueKey('vrai-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isLudo &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          LudoTable(
            key: ValueKey('ludo-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isKnife &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          KnifeTable(
            key: ValueKey('knife-${s.id}'),
            dark: widget.dark,
            session: s,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isKat &&
            (s.isActive || s.isFinished || s.status == 'abandoned'))
          KatTable(
            key: ValueKey('kat-${s.id}'),
            dark: widget.dark,
            session: s,
            myId: _myId,
            otherId: widget.otherId,
            myName: widget.myName,
            otherName: widget.otherName,
            myPhotoUrl: widget.myPhotoUrl,
            otherPhotoUrl: widget.otherPhotoUrl,
          )
        else if (s.isActive || s.isFinished || s.status == 'abandoned') ...[
          _statusLine(s),
          const SizedBox(height: 8),
          _board(s),
        ],
        if (s.status == 'declined')
          _messageCard(Icons.cancel_rounded, t('gameDeclined')),
        if (s.status == 'abandoned')
          _messageCard(Icons.flag_rounded, t('gameAbandoned')),
        const SizedBox(height: 12),
        ..._actions(s),
      ],
    );
  }

  Widget _avatar(String? url, String name, double size) =>
      KenAvatar(radius: size / 2, photoUrl: url);

  Widget _playersHeader(GameSession s) {
    Widget player({
      required String name,
      required String? photo,
      required String mark,
      required int score,
      required bool isTurn,
    }) {
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: isTurn ? _blue : Colors.transparent,
              width: 2,
            ),
            boxShadow: isTurn
                ? [
                    BoxShadow(
                      color: _blue.withValues(alpha: 0.30),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Column(
            children: [
              _avatar(photo, name, 44),
              const SizedBox(height: 5),
              Text(name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: _fg)),
              const SizedBox(height: 2),
              Text('$mark · $score',
                  style: const TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w700, color: _blue)),
            ],
          ),
        ),
      );
    }

    return Row(
      children: [
        player(
          name: widget.myName.isEmpty ? t('you') : widget.myName,
          photo: widget.myPhotoUrl,
          mark: s.markOf(_myId),
          score: s.scoreOf(_myId),
          isTurn: s.isActive && s.turnId == _myId,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Column(
            children: [
              Text('${s.scoreOf(_myId)} - ${s.scoreOf(widget.otherId)}',
                  style: TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900, color: _fg)),
              Text('${t('gameRound')} ${s.round}',
                  style: TextStyle(fontSize: 12.5, color: _sub)),
            ],
          ),
        ),
        player(
          name: widget.otherName,
          photo: widget.otherPhotoUrl,
          mark: s.markOf(widget.otherId),
          score: s.scoreOf(widget.otherId),
          isTurn: s.isActive && s.turnId == widget.otherId,
        ),
      ],
    );
  }

  Widget _invitationCard(GameSession s) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF111114), Color(0xFF1B2A4A)],
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        children: [
          _avatar(widget.otherPhotoUrl, widget.otherName, 76),
          const SizedBox(height: 14),
          Text(widget.otherName,
              style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white)),
          const SizedBox(height: 4),
          Text('${t('gameInvitesYou')} · ${s.gameName}',
              style: const TextStyle(fontSize: 15, color: Colors.white70)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () =>
                          _run(() => GameService.instance.respond(s.id, false)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white38),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    minimumSize: const Size(0, 46),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(t('gameRefuse'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () =>
                          _run(() => GameService.instance.respond(s.id, true)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _blue,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16)),
                  ),
                  child: Text(t('gameEnter'),
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _waitingCard(GameSession s) {
    return _messageCard(Icons.hourglass_top_rounded, t('gameWaiting'));
  }

  Widget _messageCard(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 26, color: _blue),
          const SizedBox(width: 10),
          Flexible(
            child: Text(text,
                style: TextStyle(
                    fontSize: 16, fontWeight: FontWeight.w700, color: _fg)),
          ),
        ],
      ),
    );
  }

  Widget _statusLine(GameSession s) {
    final String text;
    if (s.isActive) {
      text = s.turnId == _myId ? t('gameYourTurn') : t('gameTheirTurn');
    } else if (s.winnerId == null) {
      text = t('gameDraw');
    } else if (s.winnerId == _myId) {
      text = t('gameYouWin');
    } else {
      text = t('gameYouLose');
    }
    return Center(
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: Text(
          text,
          key: ValueKey(text),
          style:
              TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: _fg),
        ),
      ),
    );
  }

  Widget _board(GameSession s) {
    final myTurn = s.isActive && s.turnId == _myId;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 348),
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF111114), Color(0xFF16233F)],
              ),
              borderRadius: BorderRadius.circular(30),
              boxShadow: [
                BoxShadow(
                  color: _blue.withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = constraints.maxWidth;
                return Stack(
                  children: [
                    GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 3,
                        mainAxisSpacing: 10,
                        crossAxisSpacing: 10,
                      ),
                      itemCount: 9,
                      itemBuilder: (context, i) {
                        final mark = s.board[i];
                        final inLine = s.winningLine?.contains(i) ?? false;
                        return Semantics(
                          button: myTurn && mark == '.',
                          label: mark == '.' ? '${i + 1}' : mark,
                          child: Material(
                            color: inLine
                                ? _blue.withValues(alpha: 0.35)
                                : Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(20),
                            child: InkWell(
                              onTap: myTurn && mark == '.' && !_busy
                                  ? () {
                                      GameFx.play(strength: 2);
                                      _run(() =>
                                          GameService.instance.move(s.id, i));
                                    }
                                  : null,
                              borderRadius: BorderRadius.circular(20),
                              child: Center(
                                child: mark == '.'
                                    ? const SizedBox.shrink()
                                    : TweenAnimationBuilder<double>(
                                        key: ValueKey('${s.round}-$i-$mark'),
                                        tween: Tween(begin: 0, end: 1),
                                        duration:
                                            const Duration(milliseconds: 320),
                                        curve: Curves.easeOutBack,
                                        builder: (context, v, child) =>
                                            Transform.scale(
                                                scale: v, child: child),
                                        child: CustomPaint(
                                          size: Size(side / 5.2, side / 5.2),
                                          painter: _MarkPainter(mark),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    if (s.winningLine != null)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('line-${s.round}-${s.winningLine}'),
                            tween: Tween(begin: 0, end: 1),
                            duration: const Duration(milliseconds: 550),
                            curve: Curves.easeInOut,
                            builder: (context, v, _) => CustomPaint(
                              painter: _WinLinePainter(s.winningLine!, v),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _actions(GameSession s) {
    final widgets = <Widget>[];
    Widget primary(String label, IconData icon, VoidCallback onTap) {
      return SizedBox(
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _busy ? null : onTap,
          icon: Icon(icon, size: 19),
          label: Text(label,
              style:
                  const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );
    }

    // « Plus de jeux »: bèl style lizib nan tout jwèt yo
    // (Kendy 2026-12-20), pa ti tèks gri « Jeux » la ankò.
    Widget moreGames(VoidCallback onTap) {
      return SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.sports_esports_rounded, size: 20),
          label: Text(t('moreGames'),
              style:
                  const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          style: OutlinedButton.styleFrom(
            foregroundColor: _blue,
            backgroundColor: _blue.withValues(alpha: 0.08),
            side: BorderSide(color: _blue.withValues(alpha: 0.45), width: 1.4),
            padding: const EdgeInsets.symmetric(vertical: 14),
            minimumSize: const Size(0, 52),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );
    }

    Widget ghost(String label, VoidCallback onTap) {
      return SizedBox(
        width: double.infinity,
        child: TextButton(
          onPressed: _busy ? null : onTap,
          style: TextButton.styleFrom(foregroundColor: _sub),
          child: Text(label,
              style:
                  const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
        ),
      );
    }

    if (s.isFinished) {
      if (s.rematchRequestedBy == null) {
        widgets.add(primary(t('gameRematch'), Icons.replay_rounded,
            () => _run(() => GameService.instance.rematch(s.id))));
      } else if (s.rematchRequestedBy == _myId) {
        widgets.add(Center(
          child: Text(t('gameRematchWaiting'),
              style: TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: _sub)),
        ));
        widgets.add(ghost(
            t('cancel'), () => _run(() => GameService.instance.leave(s.id))));
      } else {
        widgets.add(Center(
          child: Text('${widget.otherName} ${t('gameRematchInvites')}',
              style: TextStyle(
                  fontSize: 15.5, fontWeight: FontWeight.w700, color: _fg)),
        ));
        widgets.add(const SizedBox(height: 12));
        widgets.add(primary(t('gameEnter'), Icons.play_arrow_rounded,
            () => _run(() => GameService.instance.rematch(s.id))));
        widgets.add(ghost(t('gameRefuse'),
            () => _run(() => GameService.instance.leave(s.id))));
      }
    }
    if (s.status == 'declined' || s.status == 'abandoned') {
      widgets.add(Row(
        children: [
          Expanded(
            flex: 3,
            child: primary(
                t('gameFeaturedNew'),
                Icons.sports_esports_rounded,
                () => _run(() => GameService.instance
                    .invite(widget.conversationId, game: s.game))),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: moreGames(() => setState(() => _forceHub = true)),
          ),
        ],
      ));
    }
    if (s.isFinished) {
      widgets.add(moreGames(() => setState(() => _forceHub = true)));
    }
    // Kite a anlè bò Jeux la kounya, pa anba ankò.
    return widgets;
  }
}

/// X ak O desine: X ble-vyolè, O blan-ble, gwo trait won.
class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark);
  final String mark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.16
      ..strokeCap = StrokeCap.round
      ..color = mark == 'X' ? const Color(0xFF5EA2FF) : Colors.white;
    final inset = size.width * 0.14;
    if (mark == 'X') {
      canvas.drawLine(Offset(inset, inset),
          Offset(size.width - inset, size.height - inset), paint);
      canvas.drawLine(Offset(size.width - inset, inset),
          Offset(inset, size.height - inset), paint);
    } else {
      canvas.drawCircle(
        Offset(size.width / 2, size.height / 2),
        size.width / 2 - inset,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.mark != mark;
}

/// Liy gayan an ki trase l an animasyon sou 3 kaz yo.
class _WinLinePainter extends CustomPainter {
  const _WinLinePainter(this.line, this.progress);
  final List<int> line;
  final double progress;

  Offset _center(int cell, Size size) {
    final cellW = size.width / 3;
    final cellH = size.height / 3;
    return Offset(
      cellW * (cell % 3) + cellW / 2,
      cellH * (cell ~/ 3) + cellH / 2,
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final start = _center(line.first, size);
    final end = _center(line.last, size);
    final current = Offset.lerp(start, end, progress)!;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round
      ..color = const Color(0xFFFFC94D);
    canvas.drawLine(start, current, paint);
  }

  @override
  bool shouldRepaint(_WinLinePainter old) =>
      old.progress != progress || old.line != line;
}

/// Vrè logo Tic-Tac-Toe a: ti tablo 3x3 ak X/O desine.
class _TicTacToeLogo extends StatelessWidget {
  const _TicTacToeLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: const Color(0xFF111114),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
      ),
      child: CustomPaint(painter: _TicTacToeLogoPainter()),
    );
  }
}

class _TicTacToeLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = Colors.white.withValues(alpha: 0.55)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    final cell = size.width / 3;
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(Offset(cell * i, 0), Offset(cell * i, size.height), grid);
      canvas.drawLine(Offset(0, cell * i), Offset(size.width, cell * i), grid);
    }
    final xPaint = Paint()
      ..color = const Color(0xFF5EA2FF)
      ..strokeWidth = 3.4
      ..strokeCap = StrokeCap.round;
    final oPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4;
    void drawX(int cx, int cy) {
      final inset = cell * 0.24;
      canvas.drawLine(Offset(cx * cell + inset, cy * cell + inset),
          Offset((cx + 1) * cell - inset, (cy + 1) * cell - inset), xPaint);
      canvas.drawLine(Offset((cx + 1) * cell - inset, cy * cell + inset),
          Offset(cx * cell + inset, (cy + 1) * cell - inset), xPaint);
    }

    void drawO(int cx, int cy) {
      canvas.drawCircle(
          Offset((cx + 0.5) * cell, (cy + 0.5) * cell), cell * 0.30, oPaint);
    }

    drawX(0, 0);
    drawO(1, 0);
    drawO(0, 1);
    drawX(1, 1);
    drawX(2, 2);
    drawO(2, 1);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Vrè logo Kat la: 3 kat an evantay (A♠, Q♥, K♦) sou fon vèt.
class _KatLogo extends StatelessWidget {
  const _KatLogo();

  @override
  Widget build(BuildContext context) {
    Widget miniCard(String rank, String suit, Color color, double angle) {
      return Transform.rotate(
        angle: angle,
        child: Container(
          width: 30,
          height: 42,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.black.withValues(alpha: 0.12)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.30),
                blurRadius: 5,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(rank,
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      color: color,
                      height: 1)),
              Text(suit,
                  style: TextStyle(fontSize: 15, color: color, height: 1)),
            ],
          ),
        ),
      );
    }

    return SizedBox(
      width: 52,
      height: 48,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
              left: 0,
              child: miniCard('A', '♠', const Color(0xFF111114), -0.28)),
          Positioned(
              right: 0,
              child: miniCard('K', '♦', const Color(0xFFD92D20), 0.28)),
          miniCard('Q', '♥', const Color(0xFFD92D20), 0),
        ],
      ),
    );
  }
}
