import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'game_service.dart';

/// Jwèt Flèch Pete Balon: toude jwe an menm tan sou menm orè balon
/// an (seed sèvè a), chak pete balon pa l ak flèch la, skor toude
/// bò monte an tan reyèl. Chak pete valide sou sèvè a (RPC):
/// balon an dwe egziste nan orè a, poko pete, nan tan pati a.
/// Skor la onèt, sove sou sèvè a, zewo demo, zewo local.

/// Dire pati a, entèval aparisyon balon, dire lavi yon balon.
/// Menm chif yo nan SQL la (balon_pop valide ak yo).
const balonDurationMs = 60000;
const balonSpawnMs = 650;
const balonLifetimeMs = 4200;
const balonCountdownMs = 3000;

/// Kantite balon nan yon pati.
const balonCount = balonDurationMs ~/ balonSpawnMs + 1;

/// Hash detèministik seed + id balon: menm kalkil nan SQL la
/// (balon_hash), kidonk sèvè a konnen valè chak balon san kliyan
/// an pa ka envante pwen.
int balonHash(int seed, int id) {
  var h = (seed & 0xFFFFFFFF) ^ (((id + 1) * 2654435761) & 0xFFFFFFFF);
  h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF;
  h ^= h >> 16;
  return h & 0xFFFFFFFF;
}

/// Pwen yon balon: lò = 3, nòmal = 1. Pa gen balon 2x ankò
/// (Kendy retire yo): menm kalkil nan SQL la (balon_points).
int balonPoints(int seed, int id) => balonHash(seed, id) % 10 == 0 ? 3 : 1;

/// Pozisyon orizontal balon an (0.08 .. 0.92), menm pou toude bò.
double balonX(int seed, int id) =>
    0.08 + ((balonHash(seed, id) >> 8) % 1000) / 1000 * 0.84;

/// Endèks koulè balon an (lò a separe: pwen 3).
int balonColorIndex(int seed, int id) => (balonHash(seed, id) >> 18) % 6;

/// Faz balanse balon an pandan l ap monte.
double balonSwayPhase(int seed, int id) =>
    ((balonHash(seed, id) >> 24) % 628) / 100;

/// Gayan an dapre pwen yo: 'x', 'o' oswa null (egalite).
String? balonWinnerSide(int pointsX, int pointsO) =>
    pointsX == pointsO ? null : (pointsX > pointsO ? 'x' : 'o');

class BalonState {
  const BalonState({
    required this.seed,
    required this.startsAt,
    required this.endsAt,
    required this.popsX,
    required this.popsO,
    required this.pointsX,
    required this.pointsO,
    required this.poppedX,
    required this.poppedO,
    this.serverOffsetMs = 0,
  });

  final int seed;
  final DateTime startsAt;
  final DateTime endsAt;
  final int popsX;
  final int popsO;
  final int pointsX;
  final int pointsO;
  final List<int> poppedX;
  final List<int> poppedO;

  /// Diferans revèy sèvè - telefòn (ms), mezire sou server_now la:
  /// tout kalkil pati a fèt ak lè sèvè a, pa revèy telefòn lan.
  final int serverOffsetMs;

  DateTime serverNow() =>
      DateTime.now().add(Duration(milliseconds: serverOffsetMs));

  BalonState withOffset(int offsetMs) => BalonState(
        seed: seed,
        startsAt: startsAt,
        endsAt: endsAt,
        popsX: popsX,
        popsO: popsO,
        pointsX: pointsX,
        pointsO: pointsO,
        poppedX: poppedX,
        poppedO: poppedO,
        serverOffsetMs: offsetMs,
      );

  int popsOf(bool isX) => isX ? popsX : popsO;
  int pointsOf(bool isX) => isX ? pointsX : pointsO;
  List<int> poppedOf(bool isX) => isX ? poppedX : poppedO;

  factory BalonState.fromRow(Map<String, dynamic> row) => BalonState(
    seed: (row['seed'] as num?)?.toInt() ?? 0,
    startsAt: DateTime.parse(row['starts_at'].toString()),
    endsAt: DateTime.parse(row['ends_at'].toString()),
    popsX: (row['pops_x'] as num?)?.toInt() ?? 0,
    popsO: (row['pops_o'] as num?)?.toInt() ?? 0,
    pointsX: (row['points_x'] as num?)?.toInt() ?? 0,
    pointsO: (row['points_o'] as num?)?.toInt() ?? 0,
    poppedX: ((row['popped_x'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
    poppedO: ((row['popped_o'] as List?) ?? const [])
        .map((e) => (e as num).toInt())
        .toList(),
  );
}

class BalonService {
  BalonService._();
  static final BalonService instance = BalonService._();

  SupabaseClient get _client => Supabase.instance.client;

  static final Map<String, _BalonFeed> _feeds = {};

  Stream<BalonState?> stream(String sessionId) {
    final feed = _feeds.putIfAbsent(
      sessionId,
      () => _BalonFeed(sessionId, _client),
    );
    return feed.stream;
  }

  void resync(String sessionId) => _feeds[sessionId]?.refetch();

  static void clearAllFeeds() {
    for (final feed in _feeds.values.toList()) {
      feed.dispose();
    }
    _feeds.clear();
  }

  static void _releaseFeed(String sessionId, _BalonFeed feed) {
    if (identical(_feeds[sessionId], feed)) _feeds.remove(sessionId);
    feed.dispose();
  }

  /// Pete yon balon: sèvè a valide l epi retounen nouvo eta a,
  /// skor mwen monte touswit (echo lokal), skor lòt la rive
  /// an tan reyèl nan payload la.
  Future<BalonState> pop(String sessionId, int balloonId) async {
    try {
      return await _popOnce(sessionId, balloonId);
    } catch (_) {
      // Rezo a ka koupe yon moman: nou re-eseye yon fwa apre
      // 350 ms anvan nou di pete a echwe. Si premye apèl la te
      // pase sou sèvè a men repons lan te pèdi, dezyèm lan ap
      // di deja pete — nou resinkronize epi skor reyèl la parèt.
      await Future<void>.delayed(const Duration(milliseconds: 350));
      try {
        return await _popOnce(sessionId, balloonId);
      } catch (_) {
        final feed = _feeds[sessionId];
        await feed?.refetch();
        final current = feed?._current;
        if (current != null &&
            (current.poppedX.contains(balloonId) ||
                current.poppedO.contains(balloonId))) {
          return current;
        }
        rethrow;
      }
    }
  }

  Future<BalonState> _popOnce(String sessionId, int balloonId) async {
    final result = await _client
        .rpc(
          'balon_pop',
          params: {'p_session_id': sessionId, 'p_balloon_id': balloonId},
        )
        .timeout(const Duration(seconds: 10));
    final state = BalonState.fromRow(Map<String, dynamic>.from(result as Map));
    _feeds[sessionId]?.emit(state);
    return state;
  }

  /// Fini pati a lè tan an fini: sèvè a deside gayan an dapre
  /// pwen yo. Toulede telefòn yo ka rele l, sèvè a fè l yon sèl fwa.
  Future<GameSession> finish(String sessionId) async {
    final result = await _client
        .rpc(
          'balon_finish',
          params: {'p_session_id': sessionId},
        )
        .timeout(const Duration(seconds: 15));
    final session = GameSession.fromRow(
      Map<String, dynamic>.from(result as Map),
    );
    GameService.instance.emitLocal(session);
    return session;
  }
}

/// Feed eta Balon yon sesyon: SELECT inisyal yon sèl fwa, apre sa
/// chak chanjman soti dirèk nan payload realtime la (newRecord),
/// san SELECT anplis — skor lòt la monte an tan reyèl, san reta.
class _BalonFeed {
  _BalonFeed(this.sessionId, this._client);

  final String sessionId;
  final SupabaseClient _client;

  final StreamController<BalonState?> _controller =
      StreamController<BalonState?>.broadcast();
  BalonState? _current;
  String? _signature;
  bool _started = false;
  bool _hasValue = false;
  bool _refetching = false;
  bool _refetchAgain = false;
  int _listeners = 0;
  int _serverOffsetMs = 0;
  RealtimeChannel? _channel;
  bool _disposed = false;

  Stream<BalonState?> get stream => Stream.multi((multi) {
    _listeners++;
    _start();
    if (_hasValue) multi.add(_current);
    final sub = _controller.stream.listen(multi.add);
    multi.onCancel = () async {
      await sub.cancel();
      _listeners--;
      if (_listeners <= 0 && !_disposed) {
        BalonService._releaseFeed(sessionId, this);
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

  static String _sig(BalonState? s) => s == null
      ? 'null'
      : '${s.seed}|${s.startsAt.toIso8601String()}|${s.popsX}|${s.popsO}|'
            '${s.pointsX}|${s.pointsO}|${s.poppedX.length}|${s.poppedO.length}';

  void emit(BalonState? state) {
    if (_disposed) return;
    state = state?.withOffset(_serverOffsetMs);
    final sig = _sig(state);
    if (_hasValue && sig == _signature) return;
    _current = state;
    _signature = sig;
    _hasValue = true;
    if (!_controller.isClosed) _controller.add(state);
  }

  Future<void> refetch() async {
    if (_disposed) return;
    if (_refetching) {
      _refetchAgain = true;
      return;
    }
    _refetching = true;
    final before = _current;
    try {
      Map<String, dynamic>? row;
      try {
        // RPC a retounen eta a + server_now pou mezire offset la.
        final result = await _client
            .rpc('get_balon_state', params: {'p_session_id': sessionId})
            .timeout(const Duration(seconds: 15));
        if (result is Map) {
          row = Map<String, dynamic>.from(result);
          final serverNow = row['server_now']?.toString();
          final parsed =
              serverNow == null ? null : DateTime.tryParse(serverNow);
          if (parsed != null) {
            _serverOffsetMs =
                parsed.toLocal().difference(DateTime.now()).inMilliseconds;
          }
        }
      } catch (_) {
        row = await _client
            .from('balon_state')
            .select()
            .eq('session_id', sessionId)
            .maybeSingle()
            .timeout(const Duration(seconds: 15));
      }
      if (!_disposed && identical(_current, before)) {
        emit(row == null ? null : BalonState.fromRow(row));
      }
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
        .channel('ken-balon-$sessionId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'balon_state',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'session_id',
            value: sessionId,
          ),
          callback: (payload) {
            final record = payload.newRecord;
            if (record.isEmpty) return;
            emit(BalonState.fromRow(Map<String, dynamic>.from(record)));
          },
        )
        .subscribe((status, [error]) {
          if (status == RealtimeSubscribeStatus.subscribed && _hasValue) {
            unawaited(refetch());
          }
        });
  }
}
