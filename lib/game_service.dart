import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'push_service.dart';
import 'shared_stream.dart';

/// Jwèt Ken Messenger: tout sou sèvè a an tan reyèl, zewo demo,
/// zewo local, zewo advèsè simule. Tou yo valide sou sèvè a (RPC),
/// skor la sove sou sèvè a, RLS patisipan sèlman.

const ticTacToeLines = <List<int>>[
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

/// Liy gayan an pou yon tablo 'XO.' (9 kaz), oswa null.
List<int>? ticTacToeWinningLine(String board) {
  if (board.length != 9) return null;
  for (final line in ticTacToeLines) {
    final mark = board[line[0]];
    if (mark != '.' && mark == board[line[1]] && mark == board[line[2]]) {
      return line;
    }
  }
  return null;
}

bool ticTacToeIsDraw(String board) =>
    board.length == 9 &&
    !board.contains('.') &&
    ticTacToeWinningLine(board) == null;

class GameSession {
  const GameSession({
    required this.id,
    required this.conversationId,
    required this.game,
    required this.status,
    required this.inviterId,
    required this.inviteeId,
    required this.xPlayerId,
    required this.oPlayerId,
    required this.turnId,
    required this.board,
    required this.winnerId,
    required this.winningLine,
    required this.rematchRequestedBy,
    required this.round,
    required this.scoreX,
    required this.scoreO,
    required this.draws,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String conversationId;
  final String game; // 'tic_tac_toe' | 'kat' | 'balon'
  bool get isKat => game == 'kat';
  bool get isBalon => game == 'balon';
  bool get isKesyon => game == 'kesyon_ke';
  bool get isVrai => game == 'vrai_amour';
  bool get isLudo => game == 'ludo';
  bool get isKnife => game == 'knife_hit';
  bool get isMorpion => game == 'morpion';
  bool get isKatapilt => game == 'katapilt';
  bool get isActionVerite => game == 'action_verite';
  bool get isQuiz => game == 'ken_quiz';
  String get gameName =>
      isKat ? AppSettings.instance.t('gameKat') : (isBalon ? AppSettings.instance.t('gameBalon') : (isKesyon ? AppSettings.instance.t('gameKesyon') : (isVrai ? AppSettings.instance.t('gameVrai') : (isLudo ? AppSettings.instance.t('gameLudo') : (isKnife ? AppSettings.instance.t('gameKnife') : (isMorpion ? AppSettings.instance.t('gameMorpion') : (isKatapilt ? AppSettings.instance.t('gameKatapilt') : (isActionVerite ? AppSettings.instance.t('gameActionVerite') : (isQuiz ? AppSettings.instance.t('gameQuiz') : 'Tic-Tac-Toe')))))))));

  /// 'invited' | 'active' | 'finished' | 'declined' | 'abandoned'
  final String status;
  final String inviterId;
  final String inviteeId;
  final String xPlayerId;
  final String oPlayerId;
  final String? turnId;

  /// 9 kaz: 'X', 'O' oswa '.' (vid).
  final String board;
  final String? winnerId;
  final List<int>? winningLine;
  final String? rematchRequestedBy;
  final int round;
  final int scoreX;
  final int scoreO;
  final int draws;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  /// Envitasyon ki pase 24 èdtan: li ekspire, hub la pa bloke sou li.
  bool get isStaleInvite =>
      isInvited &&
      createdAt != null &&
      DateTime.now().difference(createdAt!) > const Duration(hours: 24);

  /// Sesyon aktif ki abandone depi plis pase 24 èdtan san mouvman.
  bool get isStaleActive =>
      isActive &&
      updatedAt != null &&
      DateTime.now().difference(updatedAt!) > const Duration(hours: 24);

  bool get isInvited => status == 'invited';
  bool get isActive => status == 'active';
  bool get isFinished => status == 'finished';
  bool get isLive => isInvited || isActive;

  String markOf(String userId) => userId == xPlayerId ? 'X' : 'O';
  int scoreOf(String userId) => userId == xPlayerId ? scoreX : scoreO;

  factory GameSession.fromRow(Map<String, dynamic> row) {
    final rawLine = row['winning_line'];
    return GameSession(
      id: row['id'].toString(),
      conversationId: row['conversation_id'].toString(),
      game: (row['game'] ?? 'tic_tac_toe').toString(),
      status: (row['status'] ?? '').toString(),
      inviterId: (row['inviter_id'] ?? '').toString(),
      inviteeId: (row['invitee_id'] ?? '').toString(),
      xPlayerId: (row['x_player_id'] ?? '').toString(),
      oPlayerId: (row['o_player_id'] ?? '').toString(),
      turnId: row['turn_id']?.toString(),
      board: _sanitizeBoard((row['board'] ?? '.........').toString()),
      winnerId: row['winner_id']?.toString(),
      winningLine: rawLine is List
          ? rawLine.map((e) => (e as num).toInt()).toList()
          : null,
      rematchRequestedBy: row['rematch_requested_by']?.toString(),
      round: (row['round'] as num?)?.toInt() ?? 1,
      scoreX: (row['score_x'] as num?)?.toInt() ?? 0,
      scoreO: (row['score_o'] as num?)?.toInt() ?? 0,
      draws: (row['draws'] as num?)?.toInt() ?? 0,
      createdAt: row['created_at'] == null
          ? null
          : DateTime.tryParse(row['created_at'].toString())?.toLocal(),
      updatedAt: row['updated_at'] == null
          ? null
          : DateTime.tryParse(row['updated_at'].toString())?.toLocal(),
    );
  }

  /// Tablo a toujou 9 kaz X/O/. : done kase pa krache paj la.
  static String _sanitizeBoard(String raw) {
    if (raw.length != 9) return '.........';
    return raw.split('').map((c) => 'XO.'.contains(c) ? c : '.').join();
  }
}

class GameService {
  GameService._();
  static final GameService instance = GameService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get myId => _client.auth.currentUser?.id;

  Future<GameSession?> latestSession(String conversationId) async {
    final rows = await _client
        .from('game_sessions')
        .select()
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: false)
        .limit(1)
        .timeout(const Duration(seconds: 15));
    if (rows.isEmpty) return null;
    return GameSession.fromRow(Map<String, dynamic>.from(rows.first));
  }

  // Yon sèl feed pa diskisyon, pataje ant banyè chat la ak paj jwèt
  // la: yon sèl kanal realtime, yon sèl SELECT inisyal. Done realtime
  // yo soti dirèk nan payload la (newRecord), san SELECT anplis apre
  // chak kou — se sa ki te kreye reta ant 2 telefòn yo.
  static final Map<String, _SessionFeed> _feeds = {};

  Stream<GameSession?> sessionStream(String conversationId) {
    final feed = _feeds.putIfAbsent(
      conversationId,
      () => _SessionFeed(conversationId, _client, latestSession),
    );
    return feed.stream;
  }

  void emitLocal(GameSession session) {
    _feeds[session.conversationId]?.emit(session);
  }

  /// Dekoneksyon: tout feed yo fèmen, okenn done ansyen kont rete.
  static void clearAllFeeds() {
    for (final feed in _feeds.values.toList()) {
      feed.dispose();
    }
    _feeds.clear();
    instance._invitesShared?.reset();
  }

  static void _releaseFeed(String conversationId, _SessionFeed feed) {
    if (identical(_feeds[conversationId], feed)) {
      _feeds.remove(conversationId);
    }
    feed.dispose();
  }

  /// Resinkronizasyon silansye: yon sèl SELECT, san rafrechi,
  /// lè paj jwèt la louvri oswa app la retounen devan. Si yon
  /// evènman realtime te pèdi (rezo koupe, app an aryèplan),
  /// tou a korije touswit olye l rete kole « À son tour »
  /// sou toude telefòn yo.
  void resync(String conversationId) {
    _feeds[conversationId]?.refetch();
  }

  Future<GameSession> _rpc(String name, Map<String, dynamic> params) async {
    final result = await _client
        .rpc(name, params: params)
        .timeout(const Duration(seconds: 15));
    final session =
        GameSession.fromRow(Map<String, dynamic>.from(result as Map));
    // Echo lokal imedyat: ekran moun ki aji a mete ajou touswit ak
    // rezilta RPC a, li pa tann evènman realtime la retounen.
    emitLocal(session);
    return session;
  }

  Future<GameSession> invite(String conversationId,
      {String game = 'tic_tac_toe'}) async {
    final session = await _rpc('game_invite',
        {'p_conversation_id': conversationId, 'p_game': game});
    // Push envitasyon an: lòt moun lan resevwa l menm app fèmen.
    PushService.notifyGameInvite(session.id);
    return session;
  }

  // SocketJoin game-invites-home: yon sèl kanal + yon sèl objè
  // stream, cache pa uid. Rebuild akèy la resevwa menm objè a:
  // StreamBuilder pa anile/re-abòne, pa re-join, pa re-SELECT.
  // Dènye moun ki koute a pati -> teardown retire cache la.
  SharedStream<List<GameSession>>? _invitesShared;
  Stream<List<GameSession>>? _invitesStream;
  String? _invitesUid;

  /// Envitasyon jwèt k ap tann mwen (ak revanj yo mande m):
  /// yo parèt nan akèy/Discussions la tankou mesaj, menm si
  /// moun nan pa sou kontak mwen (Kendy 2026-12-26). Realtime
  /// sou game_sessions (RLS patisipan sèlman) + SELECT inisyal.
  Stream<List<GameSession>> pendingInvitesStream() {
    String? me;
    try {
      me = myId;
    } catch (_) {
      me = null;
    }
    if (me == null || me.isEmpty) {
      return Stream<List<GameSession>>.value(const []);
    }
    final cached = _invitesStream;
    if (cached != null && _invitesUid == me) return cached;
    // Chanjman kont: ansyen join lan fèmen anvan nouvo a.
    _invitesShared?.reset();
    late Stream<List<GameSession>> stream;
    final shared = SharedStream<List<GameSession>>(
      () => _pendingInvitesSource(me!),
      onTeardown: () {
        if (identical(_invitesStream, stream)) {
          _invitesStream = null;
          _invitesShared = null;
          _invitesUid = null;
        }
      },
    );
    stream = shared.stream;
    _invitesShared = shared;
    _invitesStream = stream;
    _invitesUid = me;
    return stream;
  }

  Stream<List<GameSession>> _pendingInvitesSource(String me) {
    return Stream.multi((multi) {
      var closed = false;
      Timer? debounce;
      Future<void> fetch() async {
        if (closed) return;
        try {
          final invited = await _client
              .from('game_sessions')
              .select()
              .eq('invitee_id', me)
              .eq('status', 'invited')
              .order('created_at', ascending: false)
              .limit(10)
              .timeout(const Duration(seconds: 15));
          final rematches = await _client
              .from('game_sessions')
              .select()
              .eq('status', 'finished')
              .neq('rematch_requested_by', me)
              .or('inviter_id.eq.$me,invitee_id.eq.$me')
              .order('updated_at', ascending: false)
              .limit(10)
              .timeout(const Duration(seconds: 15));
          if (closed) return;
          final seen = <String>{};
          final out = <GameSession>[];
          for (final row in [...invited, ...rematches]) {
            final session =
                GameSession.fromRow(Map<String, dynamic>.from(row));
            // Duel retire: ansyen envitasyon duel_twati pa parèt.
            if (session.game == 'duel_twati') continue;
            if (session.isInvited && session.isStaleInvite) continue;
            if (session.rematchRequestedBy == null &&
                !session.isInvited) {
              continue;
            }
            if (seen.add(session.id)) out.add(session);
          }
          multi.add(out);
        } catch (_) {
          // Offline: kat la rete jan l ye a, pa ekran erè.
        }
      }

      final channel = _client
          .channel('game-invites-home')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'game_sessions',
            callback: (_) {
              debounce?.cancel();
              debounce = Timer(const Duration(milliseconds: 300), fetch);
            },
          )
          .subscribe();
      fetch();
      multi.onCancel = () {
        closed = true;
        debounce?.cancel();
        unawaited(_client.removeChannel(channel));
      };
    });
  }

  /// Pwofil moun ki envite a (nimewo + foto sèlman): non an
  /// deside pa règ kontak la, pa non piblik la.
  Future<Map<String, dynamic>?> inviterProfile(String userId) async {
    try {
      final row = await _client
          .from('profiles')
          .select('id, phone, photo_url')
          .eq('id', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 15));
      return row == null ? null : Map<String, dynamic>.from(row);
    } catch (_) {
      return null;
    }
  }

  Future<GameSession> respond(String sessionId, bool accept) =>
      _rpc('game_respond', {'p_session_id': sessionId, 'p_accept': accept});

  Future<GameSession> move(String sessionId, int cell) =>
      _rpc('game_move', {'p_session_id': sessionId, 'p_cell': cell});

  Future<GameSession> rematch(String sessionId) async {
    final session = await _rpc('game_rematch', {'p_session_id': sessionId});
    // Demann revanj la se yon envitasyon tou: push bay lòt moun lan.
    if (session.rematchRequestedBy != null &&
        session.rematchRequestedBy == myId) {
      PushService.notifyGameInvite(session.id);
    }
    return session;
  }

  Future<GameSession> leave(String sessionId) =>
      _rpc('game_leave', {'p_session_id': sessionId});
}

/// Feed sesyon yon diskisyon: SELECT inisyal yon sèl fwa, apre sa
/// chak chanjman soti dirèk nan payload realtime la (newRecord),
/// san SELECT anplis. Dedoublon: menm eta a pa emèt 2 fwa (echo RPC
/// lokal la + evènman realtime la bay menm sesyon an).
class _SessionFeed {
  _SessionFeed(this.conversationId, this._client, this._loadLatest);

  final String conversationId;
  final SupabaseClient _client;
  final Future<GameSession?> Function(String) _loadLatest;

  final StreamController<GameSession?> _controller =
      StreamController<GameSession?>.broadcast();
  GameSession? _current;
  String? _signature;
  bool _started = false;
  bool _hasValue = false;
  int _listeners = 0;
  RealtimeChannel? _channel;
  bool _disposed = false;

  Stream<GameSession?> get stream => Stream.multi((multi) {
        _listeners++;
        _start();
        if (_hasValue) multi.add(_current);
        final sub = _controller.stream.listen(multi.add);
        multi.onCancel = () async {
          await sub.cancel();
          _listeners--;
          // Dènye paj la fèmen: kanal la fèmen, feed la disparèt.
          if (_listeners <= 0 && !_disposed) {
            GameService._releaseFeed(conversationId, this);
          }
        };
      });

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(_client.removeChannel(channel));
    }
    unawaited(_controller.close());
  }

  static String _sig(GameSession? s) => s == null
      ? 'null'
      : '${s.id}|${s.game}|${s.status}|${s.board}|${s.turnId}|${s.winnerId}|'
          '${s.winningLine}|${s.rematchRequestedBy}|${s.round}|'
          '${s.scoreX}|${s.scoreO}|${s.draws}|${s.xPlayerId}|${s.updatedAt}';

  void emit(GameSession? session) {
    final sig = _sig(session);
    if (_hasValue && sig == _signature) return;
    _current = session;
    _signature = sig;
    _hasValue = true;
    if (!_controller.isClosed) _controller.add(session);
  }

  bool _refetching = false;
  bool _refetchAgain = false;

  Future<void> refetch() async {
    if (_disposed) return;
    if (_refetching) {
      _refetchAgain = true;
      return;
    }
    _refetching = true;
    final before = _current;
    try {
      final session = await _loadLatest(conversationId);
      // Pa kouvri yon eta ki pi resan ki rive pandan SELECT la.
      if (!_disposed && identical(_current, before)) emit(session);
    } catch (_) {
    } finally {
      _refetching = false;
      if (_refetchAgain && !_disposed) {
        _refetchAgain = false;
        unawaited(refetch());
      }
    }
  }

  void _start() {
    if (_started) return;
    _started = true;
    unawaited(refetch());
    _channel = _client
        .channel('ken-game-$conversationId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'game_sessions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'conversation_id',
            value: conversationId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            final session = GameSession.fromRow(
              Map<String, dynamic>.from(record),
            );
            // Yon update sou yon ansyen sesyon pa dwe kouvri sesyon
            // aktyèl la; yon nouvo envitasyon (insert) toujou pase.
            final current = _current;
            if (current != null &&
                session.id != current.id &&
                payload.eventType != PostgresChangeEvent.insert) {
              return;
            }
            emit(session);
          },
        )
        .subscribe((status, [error]) {
          // Kanal la re-konekte apre yon koupe: resinkronize pou
          // evènman ki te pèdi yo, san rafrechi manyèl.
          if (status == RealtimeSubscribeStatus.subscribed &&
              _hasValue) {
            unawaited(refetch());
          }
        });
  }
}
