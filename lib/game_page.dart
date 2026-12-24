import 'dart:async';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'balon_page.dart';
import 'game_fx.dart';
import 'game_service.dart';
import 'kat_page.dart';
import 'knife_page.dart';
import 'kesyon_page.dart';
import 'call_service.dart';
import 'game_mic.dart';
import 'ludo_page.dart';
import 'morpion_page.dart';
import 'vrai_page.dart';
import 'nav.dart';

/// Jwèt nan diskisyon an: kategori Amis / Couple, Tic-Tac-Toe an
/// tan reyèl ant 2 moun diskisyon an. Envitasyon foto + non +
/// Entrer/Refuser, skor sou sèvè a, revanj, kite onèt.
/// Entèfas ble/nwa pwofesyonèl, X/O desine, liy gayan anime.
const _blue = Color(0xFF2F7CF6);
const _violet = Color(0xFF7C5CFC);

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

class _GamePageState extends State<GamePage>
    with WidgetsBindingObserver {
  late final Stream<GameSession?> _stream;
  bool _busy = false;
  int _category = 0; // 0 Amis, 1 Couple
  bool _forceHub = false;
  String? _liveSessionId;
  String? _expiredSessionId;
  String? _voiceSessionId;

  String get _myId => GameService.instance.myId ?? '';
  String Function(String) get t => AppSettings.instance.t;

  Color get _bg => widget.dark ? const Color(0xFF0B0B0D) : const Color(0xFFF7F7F9);
  Color get _fg => widget.dark ? Colors.white : const Color(0xFF111114);
  Color get _sub => widget.dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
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
          final showResult = session != null &&
              !_forceHub &&
              (_liveSessionId == session.id ||
                  (session.isFinished &&
                      session.rematchRequestedBy != null &&
                      session.rematchRequestedBy != _myId));
          body = showResult ? _buildSession(session) : _buildHub();
        }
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
            title: Text(t('games'),
                style:
                    const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
                        : () => _run(() =>
                            GameService.instance.leave(liveSession.id)),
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

  // ---- Kategori Amis / Couple ----
  Widget _buildHub() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      children: [
        Row(
          children: [
            _categoryTab(0, Icons.people_alt_rounded, t('gameFriends')),
            const SizedBox(width: 12),
            _categoryTab(1, Icons.favorite_rounded, t('gameCouple')),
          ],
        ),
        const SizedBox(height: 10),
        GameFxToggles(dark: widget.dark),
        const SizedBox(height: 10),
        if (_category == 0) ...[
          _gameCard(
            logo: const _TicTacToeLogo(),
            title: 'Tic-Tac-Toe',
            subtitle: '${t('gamePlay')} · ${widget.otherName}',
            enabled: true,
            onTap: () =>
                _run(() => GameService.instance.invite(widget.conversationId)),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const _KatLogo(),
            title: t('gameKat'),
            subtitle: t('katSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'kat')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const BalonLogo(),
            title: t('gameBalon'),
            subtitle: t('balonSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'balon')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const LudoLogo(),
            title: t('gameLudo'),
            subtitle: t('ludoSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'ludo')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const KnifeLogo(),
            title: t('gameKnife'),
            subtitle: t('knifeSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'knife_hit')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const MorpionLogo(),
            title: t('gameMorpion'),
            subtitle: t('morpionSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'morpion')),
          ),
        ]
        else ...[
          _gameCard(
            logo: const KesyonLogo(),
            title: t('gameKesyon'),
            subtitle: t('kesyonSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'kesyon_ke')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const LudoLogo(),
            title: t('gameLudo'),
            subtitle: t('ludoSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'ludo')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const VraiLogo(),
            title: t('gameVrai'),
            subtitle: t('vraiSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'vrai_amour')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const _KatLogo(),
            title: t('gameKat'),
            subtitle: t('katSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'kat')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const _TicTacToeLogo(),
            title: 'Tic-Tac-Toe',
            subtitle: '${t('gamePlay')} · ${widget.otherName}',
            enabled: true,
            onTap: () =>
                _run(() => GameService.instance.invite(widget.conversationId)),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const BalonLogo(),
            title: t('gameBalon'),
            subtitle: t('balonSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'balon')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const KnifeLogo(),
            title: t('gameKnife'),
            subtitle: t('knifeSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'knife_hit')),
          ),
          const SizedBox(height: 10),
          _gameCard(
            logo: const MorpionLogo(),
            title: t('gameMorpion'),
            subtitle: t('morpionSubtitle'),
            enabled: true,
            onTap: () => _run(() => GameService.instance
                .invite(widget.conversationId, game: 'morpion')),
          ),
        ],
      ],
    );
  }

  Widget _categoryTab(int index, IconData icon, String label) {
    final selected = _category == index;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
        onTap: () => setState(() => _category = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            gradient: selected
                ? const LinearGradient(colors: [_blue, _violet])
                : null,
            color: selected ? null : _card,
            borderRadius: BorderRadius.circular(20),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: _blue.withValues(alpha: 0.35),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon,
                  size: 20, color: selected ? Colors.white : _sub),
              const SizedBox(width: 8),
              Text(label,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : _fg,
                  )),
            ],
          ),
        ),
        ),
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
    return Material(
      color: _card,
      borderRadius: BorderRadius.circular(26),
      child: InkWell(
        onTap: enabled && !_busy ? onTap : null,
        borderRadius: BorderRadius.circular(26),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [_blue, _violet],
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Center(child: logo),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: _fg)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: TextStyle(fontSize: 14, color: _sub)),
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
    if (s.isBalon &&
        (s.isActive || s.isFinished || s.status == 'abandoned')) {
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
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 2, 20, 16),
      children: [
        if ((!s.isKat && !s.isBalon && !s.isKesyon && !s.isVrai && !s.isLudo && !s.isKnife && !s.isMorpion) || s.isInvited) ...[
          _playersHeader(s),
          const SizedBox(height: 10),
        ],
        if (s.isInvited && !iAmInviter) _invitationCard(s),
        if (s.isInvited && iAmInviter) _waitingCard(s),
        if (s.isKesyon &&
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

  Widget _avatar(String? url, String name, double size) {
    final has = url != null && url.isNotEmpty;
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: _blue.withValues(alpha: 0.15),
      child: has
          ? ClipOval(child: CachedNetImage(url: url, width: size, height: size, cacheWidth: (size * 3).round()))
          : Text(
              name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
              style: TextStyle(
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.w800,
                  color: _blue),
            ),
    );
  }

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
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: _fg)),
              const SizedBox(height: 2),
              Text('$mark · $score',
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _blue)),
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
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: _fg)),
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
                      : () => _run(
                          () => GameService.instance.respond(s.id, false)),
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
                      : () => _run(
                          () => GameService.instance.respond(s.id, true)),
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
          style: TextStyle(
              fontSize: 19, fontWeight: FontWeight.w900, color: _fg),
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
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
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
              style: const TextStyle(
                  fontSize: 16, fontWeight: FontWeight.w800)),
          style: OutlinedButton.styleFrom(
            foregroundColor: _blue,
            backgroundColor: _blue.withValues(alpha: 0.08),
            side: BorderSide(color: _blue.withValues(alpha: 0.45), width: 1.4),
            padding: const EdgeInsets.symmetric(vertical: 14),
            minimumSize: const Size(0, 52),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14)),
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
        widgets.add(ghost(t('cancel'),
            () => _run(() => GameService.instance.leave(s.id))));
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
                t('gameNew'),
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
      canvas.drawLine(
          Offset(cell * i, 0), Offset(cell * i, size.height), grid);
      canvas.drawLine(
          Offset(0, cell * i), Offset(size.width, cell * i), grid);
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
      canvas.drawCircle(Offset((cx + 0.5) * cell, (cy + 0.5) * cell),
          cell * 0.30, oPaint);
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
