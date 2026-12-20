import 'dart:async';

/// Yon sèl abònman sèvè pataje pa plizyè ekran: premye moun k ap
/// koute a kreye channel/requête la, lòt yo resevwa menm done yo
/// (ak dènye valè a touswit, san flash), dènye moun ki pati a
/// fèmen abònman an. Sa retire stream double yo (Akèy + Achive,
/// ranje statut + viewer, pwofil x2, kontak x3...).
class SharedStream<T> {
  SharedStream(this._create, {this.onTeardown});

  final Stream<T> Function() _create;
  final void Function()? onTeardown;

  StreamController<T>? _controller;
  StreamSubscription<T>? _subscription;
  T? _latest;
  bool _hasLatest = false;
  int _listeners = 0;

  bool get hasLatest => _hasLatest;
  T? get latest => _latest;

  Stream<T> get stream {
    return Stream<T>.multi((multi) {
      _listeners++;
      if (_hasLatest && !multi.isClosed) multi.add(_latest as T);
      final sub = _ensure().stream.listen(
        (value) {
          if (!multi.isClosed) multi.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (!multi.isClosed) multi.addError(error, stack);
        },
      );
      multi.onCancel = () async {
        await sub.cancel();
        _listeners--;
        if (_listeners <= 0) _teardown();
      };
      // isBroadcast: menm objè kouran an ka re-koute apre anilasyon
      // (chanje onglet/ekran epi retounen) san « already listened to ».
    }, isBroadcast: true);
  }

  StreamController<T> _ensure() {
    final existing = _controller;
    if (existing != null) return existing;
    final controller = StreamController<T>.broadcast();
    _controller = controller;
    _subscription = _create().listen(
      (value) {
        _latest = value;
        _hasLatest = true;
        if (!controller.isClosed) controller.add(value);
      },
      onError: (Object error, StackTrace stack) {
        if (!controller.isClosed) controller.addError(error, stack);
      },
    );
    return controller;
  }

  void _teardown() {
    final sub = _subscription;
    _subscription = null;
    if (sub != null) unawaited(sub.cancel());
    final controller = _controller;
    _controller = null;
    if (controller != null) unawaited(controller.close());
    _latest = null;
    _hasLatest = false;
    _listeners = 0;
    onTeardown?.call();
  }

  /// Pouse yon nouvo valè bay abòne yo san demonte abònman an
  /// (chanjman non/foto pwofil: ekran yo mete ajou an dirèk,
  /// okenn re-kreyasyon channel/requête).
  void push(T value) {
    _latest = value;
    _hasLatest = true;
    final controller = _controller;
    if (controller != null && !controller.isClosed) controller.add(value);
  }

  /// Dekoneksyon / chanjman kont: fèmen epi bliye dènye valè a.
  void reset() => _teardown();
}
