import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'ken_avatar.dart';
import 'nav.dart';
import 'report_sheet.dart';
import 'salon_friend_picker.dart';
import 'salon_service.dart';
import 'ui_polish.dart';
import 'voice_room_service.dart';

/// Salon vokal 10 max (Pati B): lis la (onglet Vokal nan
/// SalonsPage), kreyasyon 1 a 9 zanmi + kreyatè, paj salon an
/// (antre / mute / Kite, sèk lumineux sou moun k ap pale).
/// Avatar yo se KenAvatar silwèt toupatou — pa janm lèt.
/// Prezans lan se heartbeat la (< 45 s): 0 aktif = kat kalm
/// gri, san badj Actif, san ba son; badj la sèlman si >= 1.
const Color _bg = salonBg;
const Color _card = salonCard;
const Color _accent = KenDesign.callGreen;
const Color _danger = KenDesign.danger;

String _fmt(String key, Map<String, String> values) {
  var text = salonT(key);
  values.forEach((k, v) => text = text.replaceAll('{$k}', v));
  return text;
}

/// Kreye yon salon vokal epi louvri l. Retounen true si yon
/// salon kreye (lis la dwe rafrechi).
Future<bool> createVoiceRoomFlow(BuildContext context) async {
  final created = await safePush<VoiceRoomSummary>(
    context,
    MaterialPageRoute(builder: (_) => const _CreateVoiceRoomPage()),
    guardKey: 'create-voice-room',
  );
  if (created == null || !context.mounted) return false;
  await safePush(
    context,
    MaterialPageRoute(builder: (_) => VoiceRoomPage(summary: created)),
    guardKey: 'voice-room-${created.room.id}',
  );
  return true;
}

/// Dyalòg « Kite définitivement » a: Anile / bouton wouj
/// Kite définitivement. Retounen true si itilizatè a konfime.
Future<bool?> showSalonLeaveForeverDialog(BuildContext context) {
  return safeShowDialog<bool>(
    context: context,
    guardKey: 'salon-leave-forever',
    builder: (ctx) => AlertDialog(
      backgroundColor: _card,
      title: Text(
        salonT('salonLeaveForeverTitle'),
        style: const TextStyle(color: Colors.white),
      ),
      content: Text(
        salonT('salonLeaveForeverText'),
        style: const TextStyle(color: Colors.white70),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(salonT('cancel')),
        ),
        FilledButton(
          key: const ValueKey('salon-leave-forever-confirm'),
          onPressed: () => Navigator.of(ctx).pop(true),
          style: FilledButton.styleFrom(
            backgroundColor: _danger,
            foregroundColor: Colors.white,
          ),
          child: Text(salonT('salonLeaveForever')),
        ),
      ],
    ),
  );
}

/// Lis salon vokal yo, san Scaffold (onglet SalonsPage la).
class VoiceRoomsList extends StatefulWidget {
  const VoiceRoomsList({super.key});

  @override
  State<VoiceRoomsList> createState() => VoiceRoomsListState();
}

class VoiceRoomsListState extends State<VoiceRoomsList> {
  List<VoiceRoomSummary> _rooms = const [];
  bool _loading = true;
  String? _error;

  /// True depi yon kach (oswa yon repons sèvè) deja montre:
  /// yon echèk rezo apre sa pa ranplase lis la ak yon erè.
  bool _hasCache = false;
  bool _networkLoaded = false;
  RealtimeChannel? _channel;
  Timer? _debounce;
  Timer? _presenceTick;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCacheFirst());
    _channel = VoiceRoomService.instance.watchRooms(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), _load);
    });
    // Prezans heartbeat la ekspire san evènman realtime:
    // re-li lis la chak 20 s pou fantòm yo disparèt.
    _presenceTick = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _presenceTick?.cancel();
    unawaited(VoiceRoomService.instance.unwatch(_channel));
    super.dispose();
  }

  Future<void> reload() => _load();

  /// Cache-first: si kach la egziste, lis la parèt touswit
  /// san spinner; rezo a rafrechi an background epi li
  /// ranplase l lè l rive. San kach, spinner a rete jan l te
  /// ye a jous premye repons lan.
  Future<void> _loadCacheFirst() async {
    final cached = await VoiceRoomService.instance.cachedRooms();
    if (!mounted) return;
    if (cached != null && !_networkLoaded) {
      setState(() {
        _rooms = cached;
        _loading = false;
        _error = null;
        _hasCache = true;
      });
      SalonService.instance.vocalActive.value =
          cached.any((r) => r.activeCount >= 1);
    }
    await _load();
  }

  Future<void> _load() async {
    try {
      final rooms = await VoiceRoomService.instance.myRooms();
      if (!mounted) return;
      _networkLoaded = true;
      setState(() {
        _rooms = rooms;
        _loading = false;
        _error = null;
        _hasCache = true;
      });
      SalonService.instance.vocalActive.value =
          rooms.any((r) => r.activeCount >= 1);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Lis kach la rete afiche offline: erè a sèlman si
        // nou pa janm gen anyen pou montre.
        if (!_hasCache && _rooms.isEmpty) {
          _error = salonT('salonVocalLoadFailed');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
          child: CircularProgressIndicator(color: KenDesign.accent));
    }
    if (_error != null && _rooms.isEmpty) {
      return _empty(_error!, retry: true);
    }
    if (_rooms.isEmpty) return _empty(salonT('salonVocalEmpty'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _rooms.length,
        itemBuilder: (context, i) => _roomCard(_rooms[i]),
      ),
    );
  }

  Widget _empty(String text, {bool retry = false}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.headset_mic_rounded,
                color: Colors.white38, size: 56),
            const SizedBox(height: 16),
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 16),
            ),
            if (retry) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _load,
                child: Text(salonT('retry')),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Kite définitivement: dyalòg, RPC a, kat la disparèt
  /// touswit epi lis la rafrechi.
  Future<void> _confirmLeaveForever(VoiceRoomSummary summary) async {
    final ok = await showSalonLeaveForeverDialog(context);
    if (ok != true || !mounted) return;
    try {
      await VoiceRoomService.instance.leaveForever(summary.room.id);
      if (!mounted) return;
      setState(() {
        _rooms = [
          for (final r in _rooms)
            if (r.room.id != summary.room.id) r,
        ];
      });
      SalonService.instance.refresh();
      await _load();
    } on VoiceRoomException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } catch (_) {
      if (mounted) salonSnack(context, salonT('salonLeaveForeverFailed'));
    }
  }

  Future<void> _open(VoiceRoomSummary summary) async {
    await safePush(
      context,
      MaterialPageRoute(builder: (_) => VoiceRoomPage(summary: summary)),
      guardKey: 'voice-room-${summary.room.id}',
    );
    await _load();
  }

  /// Kat 1 liy: non an + « 1 actif · 3 / 10 ». Badj Actif ak
  /// ba son an sèlman si gen moun aktif vre (>= 1 heartbeat).
  Widget _roomCard(VoiceRoomSummary summary) {
    final active = summary.activeCount;
    final live = active >= 1;
    return Card(
      color: _card,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _open(summary),
        onLongPress: () => _confirmLeaveForever(summary),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              if (live)
                const KenEqualizer(size: 40)
              else
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFF26262E),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.headset_mic_rounded,
                      color: Colors.white38, size: 21),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      summary.room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KenDesign.title(
                        size: 17,
                        color: live ? Colors.white : Colors.white70,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _fmt('salonActiveMembers', {
                        'active': '$active',
                        'members': '${summary.memberCount}',
                      }),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: KenDesign.sans,
                        fontSize: 13,
                        color: live ? _accent : Colors.white38,
                        fontWeight: live ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              for (final m in summary.members.take(2))
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Opacity(
                    opacity: m.isPresent ? 1 : 0.45,
                    child:
                        KenAvatar(radius: 15, photoUrl: m.photoUrl, dark: true),
                  ),
                ),
              if (live) ...[
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    salonT('salonActive'),
                    style: const TextStyle(
                      fontFamily: KenDesign.sans,
                      color: _accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              FilledButton(
                key: const ValueKey('room-join'),
                onPressed: () => _open(summary),
                style: FilledButton.styleFrom(
                  backgroundColor: live ? _accent : const Color(0xFF26262E),
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                child: Text(
                  salonT('salonJoin'),
                  style: const TextStyle(
                    fontFamily: KenDesign.sans,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              PopupMenuButton<String>(
                key: const ValueKey('salon-voice-menu'),
                color: _card,
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_vert_rounded,
                    color: Colors.white54, size: 20),
                onSelected: (value) {
                  if (value == 'leave-forever') {
                    _confirmLeaveForever(summary);
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'leave-forever',
                    child: Row(
                      children: [
                        const Icon(Icons.logout_rounded,
                            color: _danger, size: 19),
                        const SizedBox(width: 10),
                        Text(
                          salonT('salonLeaveForever'),
                          style: const TextStyle(
                            fontFamily: KenDesign.sans,
                            color: _danger,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ansyen paj lis la (konpatibilite): SalonsPage ranplase l.
class VoiceRoomsPage extends StatefulWidget {
  const VoiceRoomsPage({super.key});

  @override
  State<VoiceRoomsPage> createState() => _VoiceRoomsPageState();
}

class _VoiceRoomsPageState extends State<VoiceRoomsPage> {
  final GlobalKey<VoiceRoomsListState> _listKey = GlobalKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(salonT('salonVocalTitle'),
            style: KenDesign.title(size: 21, color: Colors.white)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KenDesign.accent,
        foregroundColor: Colors.white,
        onPressed: () async {
          if (await createVoiceRoomFlow(context)) {
            await _listKey.currentState?.reload();
          }
        },
        icon: const Icon(Icons.add),
        label: Text(salonT('salonCreate')),
      ),
      body: VoiceRoomsList(key: _listKey),
    );
  }
}

/// Kreyasyon: non salon an + chwazi 1 a 9 zanmi (10 max).
class _CreateVoiceRoomPage extends StatefulWidget {
  const _CreateVoiceRoomPage();

  @override
  State<_CreateVoiceRoomPage> createState() => _CreateVoiceRoomPageState();
}

class _CreateVoiceRoomPageState extends State<_CreateVoiceRoomPage> {
  final TextEditingController _name = TextEditingController();
  Set<String> _selected = {};
  List<SalonFriend> _friends = const [];
  bool _loading = true;
  bool _creating = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadFriends();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadFriends() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final friends = await SalonService.instance.loadFriends();
    if (!mounted) return;
    setState(() {
      _friends = friends;
      _loading = false;
      _loadError = friends.isEmpty ? salonT('salonNoFriends') : null;
    });
  }

  bool get _canCreate =>
      !_creating &&
      VoiceRoomLogic.cleanName(_name.text).isNotEmpty &&
      VoiceRoomLogic.validFriendCount(_selected.length);

  Future<void> _submit() async {
    setState(() => _creating = true);
    try {
      final summary = await VoiceRoomService.instance.createRoom(
        name: _name.text,
        friendIds: _selected.toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(summary);
    } on VoiceRoomException catch (e) {
      if (!mounted) return;
      setState(() => _creating = false);
      salonSnack(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      salonSnack(context, salonT('salonCreateFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(salonT('salonNewVocal'),
            style: KenDesign.title(size: 20, color: Colors.white)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _name,
              maxLength: VoiceRoomLogic.maxName,
              style: const TextStyle(
                  fontFamily: KenDesign.sans, color: Colors.white),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: salonT('salonNameHint'),
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: _card,
                counterStyle: const TextStyle(color: Colors.white38),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _fmt('salonChooseFriendsVocal', {
                  'count': '${_selected.length}',
                }),
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          ),
          Expanded(
            child: SalonFriendPicker(
              friends: _friends,
              selected: _selected,
              maxSelected: VoiceRoomLogic.maxFriends,
              loading: _loading,
              errorText: _loadError,
              onRetry: _loadFriends,
              onChanged: (next) => setState(() => _selected = next),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: KenDesign.accent,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF26262E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: _canCreate ? _submit : null,
                  child: _creating
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Text(
                          salonT('salonCreateRoom'),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paj salon an: antre, mute, Kite; sèk lumineux sou moun k ap pale.
class VoiceRoomPage extends StatefulWidget {
  const VoiceRoomPage({super.key, required this.summary});
  final VoiceRoomSummary summary;

  @override
  State<VoiceRoomPage> createState() => _VoiceRoomPageState();
}

class _VoiceRoomPageState extends State<VoiceRoomPage> {
  bool _busy = false;
  late VoiceRoomSummary _summary;
  Timer? _refreshTick;
  RealtimeChannel? _channel;
  Timer? _debounce;

  VoiceRoomService get _service => VoiceRoomService.instance;
  bool get _isHost => _summary.room.createdBy == _service.myId;

  @override
  void initState() {
    super.initState();
    _summary = widget.summary;
    _channel = _service.watchRooms(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), _refreshSummary);
    });
    _refreshTick =
        Timer.periodic(const Duration(seconds: 20), (_) => _refreshSummary());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _refreshTick?.cancel();
    unawaited(_service.unwatch(_channel));
    super.dispose();
  }

  Future<void> _refreshSummary() async {
    try {
      final rooms = await _service.myRooms();
      if (!mounted) return;
      for (final r in rooms) {
        if (r.room.id == widget.summary.room.id) {
          setState(() => _summary = r);
          return;
        }
      }
    } catch (_) {}
  }

  Future<void> _join() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) salonSnack(context, salonT('salonMicPermission'));
        return;
      }
      await _service.join(_summary.room.id);
      await _refreshSummary();
    } on VoiceRoomException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } catch (_) {
      if (mounted) salonSnack(context, salonT('salonJoinFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Kite: soti pwòp (LiveKit + prezans DB retire imedyatman),
  /// sinon senp retou. Re-antre a mache apre.
  Future<void> _quit() async {
    final session = _service.session.value;
    final inThisRoom = session.roomId == _summary.room.id &&
        (session.connected || session.connecting);
    if (inThisRoom) {
      await _leave();
    } else if (mounted) {
      safePop(context);
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _service.leave();
    if (!mounted) return;
    setState(() => _busy = false);
    safePop(context);
  }

  Future<void> _endRoom() async {
    final ok = await safeShowDialog<bool>(
      context: context,
      guardKey: 'end-voice-room',
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(
          salonT('salonEndTitle'),
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          salonT('salonEndText'),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(salonT('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              salonT('salonEnd'),
              style: const TextStyle(color: _danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _service.endRoom(_summary.room.id);
      if (mounted) safePop(context);
    } on VoiceRoomException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } catch (_) {
      if (mounted) salonSnack(context, salonT('salonEndFailed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _summary;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(summary.room.name,
            style: KenDesign.title(size: 20, color: Colors.white)),
        actions: [
          if (_isHost)
            IconButton(
              tooltip: salonT('salonEndTitle'),
              onPressed: _endRoom,
              icon: const Icon(Icons.close_rounded),
            ),
          PopupMenuButton<String>(
            key: const ValueKey('voice-room-menu'),
            color: _card,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'report') {
                showReportSheet(
                  context,
                  title: salonT('reportSalonReason'),
                  salonId: summary.room.id,
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'report',
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined, color: _danger, size: 20),
                    const SizedBox(width: 10),
                    Text(salonT('reportSalon'),
                        style: const TextStyle(color: _danger)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ValueListenableBuilder<VoiceRoomSession>(
        valueListenable: _service.session,
        builder: (context, session, _) {
          final inThisRoom = session.roomId == summary.room.id;
          final connected = inThisRoom && session.connected;
          final connecting = inThisRoom && session.connecting;
          final active = summary.activeCount;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (connected || connecting || active >= 1)
                      KenEqualizer(size: 34, active: connected || connecting)
                    else
                      const Icon(Icons.headset_mic_rounded,
                          color: Colors.white38, size: 26),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        connected
                            ? salonT('salonYouAreIn')
                            : connecting
                                ? salonT('salonConnecting')
                                : _fmt('salonActiveMembers', {
                                    'active': '$active',
                                    'members': '${summary.memberCount}',
                                  }),
                        style: const TextStyle(
                          fontFamily: KenDesign.sans,
                          color: Colors.white60,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 24,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.82,
                  ),
                  itemCount: summary.members.length,
                  itemBuilder: (context, i) {
                    final member = summary.members[i];
                    final speaking = connected &&
                        session.speakingIds.contains(member.userId);
                    final present = connected
                        ? session.presentIds.contains(member.userId)
                        : member.isPresent;
                    final muted =
                        connected && session.mutedIds.contains(member.userId);
                    return _memberTile(
                      member,
                      speaking: speaking,
                      present: present,
                      muted: muted,
                    );
                  },
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: connected
                      ? Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 52,
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(
                                      color: Colors.white24,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: () => _service.toggleMute(),
                                  icon: Icon(
                                    session.micMuted
                                        ? Icons.mic_off_rounded
                                        : Icons.mic_rounded,
                                  ),
                                  label: Text(
                                    session.micMuted
                                        ? salonT('salonUnmuteMic')
                                        : salonT('salonMuteMic'),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: SizedBox(
                                height: 56,
                                child: ElevatedButton.icon(
                                  key: const ValueKey('room-quitter'),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _danger,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                  ),
                                  onPressed: _busy ? null : _quit,
                                  icon: const Icon(
                                    Icons.call_end_rounded,
                                    size: 22,
                                  ),
                                  label: Text(
                                    salonT('salonLeave'),
                                    style: const TextStyle(
                                      fontFamily: KenDesign.sans,
                                      fontSize: 16.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: SizedBox(
                                height: 56,
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _accent,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed:
                                      (_busy || connecting) ? null : _join,
                                  icon: connecting
                                      ? const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Icon(Icons.mic_rounded),
                                  label: Text(
                                    connecting
                                        ? salonT('salonConnecting')
                                        : salonT('salonJoin'),
                                    style: const TextStyle(
                                      fontFamily: KenDesign.sans,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              height: 56,
                              child: OutlinedButton.icon(
                                key: const ValueKey('room-quitter'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _danger,
                                  side: const BorderSide(
                                    color: _danger,
                                    width: 1.6,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                  ),
                                ),
                                onPressed: _busy ? null : _quit,
                                icon: const Icon(
                                  Icons.call_end_rounded,
                                  size: 21,
                                ),
                                label: Text(
                                  salonT('salonLeave'),
                                  style: const TextStyle(
                                    fontFamily: KenDesign.sans,
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _memberTile(
    VoiceRoomMember member, {
    required bool speaking,
    required bool present,
    required bool muted,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: kenMotionDuration(context, 200),
          curve: Curves.easeOutBack,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: speaking ? _accent : Colors.transparent,
              width: 3,
            ),
            boxShadow: speaking
                ? [
                    BoxShadow(
                      color: _accent.withValues(alpha: 0.65),
                      blurRadius: 18,
                      spreadRadius: 3,
                    ),
                  ]
                : const [],
          ),
          child: Opacity(
            opacity: present ? 1 : 0.45,
            child: KenAvatar(radius: 34, photoUrl: member.photoUrl, dark: true),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                member.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: KenDesign.sans,
                  color: speaking ? _accent : Colors.white,
                  fontWeight: speaking ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
            if (muted) ...[
              const SizedBox(width: 4),
              const Icon(
                Icons.mic_off_rounded,
                size: 14,
                color: Colors.white54,
              ),
            ],
          ],
        ),
        if (member.isHost)
          Text(
            salonT('salonCreator'),
            style: const TextStyle(color: Colors.white38, fontSize: 11),
          ),
      ],
    );
  }
}
