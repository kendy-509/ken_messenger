import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'game_service.dart';

/// Jwèt Kat: 52 kat, 6 chak, moun ki leve plis kat genyen
/// (26-26 egalite). Depoze / Bati /
/// Manje menm valè oswa sòm. Kat nan men prive (do sèlman lòt bò),
/// tout valide sou sèvè a, an tan reyèl san reta, zewo demo/local.

int katCardValue(String card) {
  final rank = card.substring(0, card.length - 1);
  switch (rank) {
    case 'A':
      return 1;
    case 'J':
      return 11;
    case 'Q':
      return 12;
    case 'K':
      return 13;
    default:
      return int.parse(rank);
  }
}

String katCardRank(String card) => card.substring(0, card.length - 1);
String katCardSuit(String card) => card[card.length - 1];
bool katCardRed(String card) =>
    katCardSuit(card) == 'H' || katCardSuit(card) == 'D';

/// Èske valè yo ka separe an gwoup ki chak egal sib la? (Manje)
bool katCanPartition(List<int> values, int target) {
  if (values.isEmpty) return true;
  final rest = values.sublist(1);
  final n = rest.length;
  for (var mask = 0; mask < (1 << n); mask++) {
    var sum = values.first;
    final remaining = <int>[];
    for (var i = 0; i < n; i++) {
      if ((mask >> i) & 1 == 1) {
        sum += rest[i];
      } else {
        remaining.add(rest[i]);
      }
    }
    if (sum == target && katCanPartition(remaining, target)) return true;
  }
  return false;
}

class KatGroup {
  const KatGroup({
    required this.cards,
    required this.value,
    required this.isBuild,
    required this.ownerId,
  });

  final List<String> cards;
  final int value;
  final bool isBuild;
  final String? ownerId;

  factory KatGroup.fromJson(Map<String, dynamic> json) => KatGroup(
        cards: (json['cards'] as List).map((e) => e.toString()).toList(),
        value: (json['value'] as num).toInt(),
        isBuild: json['build'] == true,
        ownerId: json['owner']?.toString(),
      );
}

class KatState {
  const KatState({
    required this.groups,
    required this.pileX,
    required this.pileO,
    required this.handX,
    required this.handO,
    required this.deckCount,
    required this.matchX,
    required this.matchO,
    required this.men,
    required this.lastAction,
    required this.turnId,
  });

  final List<KatGroup> groups;
  final int pileX;
  final int pileO;
  final int handX;
  final int handO;
  final int deckCount;
  final int matchX;
  final int matchO;
  final int men;
  final Map<String, dynamic>? lastAction;

  /// Tou a, nan menm eta tab la: li rive nan menm evènman realtime
  /// ak tab la, kidonk tou a pa janm rete kole sou yon telefòn
  /// pandan lòt la ap tann (bug « À son tour » toude bò a).
  final String? turnId;

  int get tableCards =>
      groups.fold(0, (sum, g) => sum + g.cards.length);

  factory KatState.fromRow(Map<String, dynamic> row) => KatState(
        groups: ((row['table_groups'] as List?) ?? const [])
            .map((e) => KatGroup.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        pileX: (row['pile_x'] as num?)?.toInt() ?? 0,
        pileO: (row['pile_o'] as num?)?.toInt() ?? 0,
        handX: (row['hand_x'] as num?)?.toInt() ?? 0,
        handO: (row['hand_o'] as num?)?.toInt() ?? 0,
        deckCount: (row['deck_count'] as num?)?.toInt() ?? 0,
        matchX: (row['match_x'] as num?)?.toInt() ?? 0,
        matchO: (row['match_o'] as num?)?.toInt() ?? 0,
        men: (row['men'] as num?)?.toInt() ?? 1,
        lastAction: row['last_action'] is Map
            ? Map<String, dynamic>.from(row['last_action'] as Map)
            : null,
        turnId: row['turn_id']?.toString(),
      );
}

class KatService {
  KatService._();
  static final KatService instance = KatService._();

  SupabaseClient get _client => Supabase.instance.client;
  String? get myId => _client.auth.currentUser?.id;

  // Yon sèl feed pa sesyon: eta piblik + men prive mwen, done
  // realtime dirèk nan payload la, san SELECT anplis apre chak kou.
  static final Map<String, _KatFeed> _feeds = {};

  Stream<(KatState?, List<String>)> stream(String sessionId) {
    final uid = myId ?? '';
    var feed = _feeds[sessionId];
    // Feed ansyen kont lan pa janm sèvi pou nouvo kont lan.
    if (feed != null && feed._myId != uid) {
      feed.dispose();
      _feeds.remove(sessionId);
      feed = null;
    }
    feed ??= _KatFeed(sessionId, _client, uid);
    _feeds[sessionId] = feed;
    return feed.stream;
  }

  static void clearAllFeeds() {
    for (final feed in _feeds.values.toList()) {
      feed.dispose();
    }
    _feeds.clear();
  }

  static void _releaseFeed(String sessionId, _KatFeed feed) {
    if (identical(_feeds[sessionId], feed)) _feeds.remove(sessionId);
    feed.dispose();
  }

  /// Resinkronizasyon silansye: yon sèl SELECT, san rafrechi,
  /// lè paj la louvri oswa app la retounen devan. Si yon evènman
  /// realtime te pèdi (rezo koupe, app an aryèplan), eta a korije
  /// touswit olye tou a rete kole.
  void resync(String sessionId) {
    _feeds[sessionId]?.refetch();
  }

  Future<void> move(
    String sessionId,
    String action,
    String card,
    List<int> groups,
  ) async {
    final result = await _client
        .rpc('kat_move', params: {
          'p_session_id': sessionId,
          'p_action': action,
          'p_card': card,
          'p_groups': groups,
        })
        .timeout(const Duration(seconds: 15));
    final map = Map<String, dynamic>.from(result as Map);
    // Echo lokal imedyat: ekran mwen mete ajou touswit.
    final feed = _feeds[sessionId];
    if (feed != null) {
      feed.emit(
        KatState.fromRow(Map<String, dynamic>.from(map['state'] as Map)),
        (map['hand'] as List).map((e) => e.toString()).toList(),
      );
    }
    // Sesyon an (tou/gayan) mete ajou nan feed jwèt la tou.
    GameService.instance.emitLocal(
      GameSession.fromRow(Map<String, dynamic>.from(map['session'] as Map)),
    );
  }
}

class _KatFeed {
  _KatFeed(this.sessionId, this._client, this._myId);

  final String sessionId;
  final SupabaseClient _client;
  final String _myId;

  final StreamController<(KatState?, List<String>)> _controller =
      StreamController<(KatState?, List<String>)>.broadcast();
  KatState? _state;
  List<String> _hand = const [];
  bool _started = false;
  bool _hasValue = false;
  int _listeners = 0;
  RealtimeChannel? _channel;
  bool _disposed = false;

  Stream<(KatState?, List<String>)> get stream => Stream.multi((multi) {
        _listeners++;
        _start();
        if (_hasValue) multi.add((_state, _hand));
        final sub = _controller.stream.listen(multi.add);
        multi.onCancel = () async {
          await sub.cancel();
          _listeners--;
          if (_listeners <= 0 && !_disposed) {
            KatService._releaseFeed(sessionId, this);
          }
        };
      });

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final channel = _channel;
    _channel = null;
    if (channel != null) unawaited(_client.removeChannel(channel));
    unawaited(_controller.close());
  }

  void emit(KatState? state, List<String> hand) {
    _state = state;
    _hand = hand;
    _hasValue = true;
    if (!_controller.isClosed) _controller.add((state, hand));
  }

  void _emitCurrent() => emit(_state, _hand);

  bool _refetching = false;
  bool _refetchAgain = false;

  /// Yon sèl SELECT eta + men, emèt si eta a chanje. Pa janm
  /// kouvri yon eta ki pi resan ki rive pandan SELECT la:
  /// nou konpare updated_at pa disponib isit la, kidonk nou
  /// sèlman emèt lè kontni an diferan de sa nou genyen an epi
  /// okenn evènman realtime pa rive pandan apèl la.
  Future<void> refetch() async {
    if (_disposed) return;
    if (_refetching) {
      _refetchAgain = true;
      return;
    }
    _refetching = true;
    final before = _state;
    final beforeHand = _hand;
    try {
      final results = await Future.wait<List<dynamic>>([
        _client
            .from('kat_state')
            .select()
            .eq('session_id', sessionId)
            .limit(1),
        _client
            .from('kat_hands')
            .select()
            .eq('session_id', sessionId)
            .eq('user_id', _myId)
            .limit(1),
      ]).timeout(const Duration(seconds: 15));
      if (_disposed) return;
      final stateRows = results[0];
      final handRows = results[1];
      // Ni eta a ni men an pa retounen an aryè sou realtime la.
      if (identical(_state, before) && stateRows.isNotEmpty) {
        _state =
            KatState.fromRow(Map<String, dynamic>.from(stateRows.first as Map));
      }
      if (identical(_hand, beforeHand) && handRows.isNotEmpty) {
        _hand = (((handRows.first as Map)['cards'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList();
      }
      _emitCurrent();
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
        .channel('ken-kat-$sessionId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'kat_state',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'session_id',
            value: sessionId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            _state =
                KatState.fromRow(Map<String, dynamic>.from(record));
            _emitCurrent();
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'kat_hands',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'session_id',
            value: sessionId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            // RLS: sèlman men pa mwen rive isit la.
            if (record['user_id']?.toString() != _myId) return;
            _hand = ((record['cards'] as List?) ?? const [])
                .map((e) => e.toString())
                .toList();
            _emitCurrent();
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
