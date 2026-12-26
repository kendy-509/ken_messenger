import 'dart:async';

import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cached_image.dart';
import 'auth_service.dart';
import 'chat_service.dart';
import 'ui_polish.dart';
import 'voice_room_service.dart';

/// Vag 4 — #14 Salon Vwa: paj lis salon aktif yo + kreyasyon
/// (non + 2 a 5 zanmi chwazi nan kontak diskisyon yo) + paj
/// salon an (antre / mute / soti, sèk lumineux sou moun k ap pale).
/// Tèks nouvo yo an fransè sèlman (règ Vag 3/4).
const Color _bg = Color(0xFF0B0B0D);
const Color _card = Color(0xFF17171B);

/// Vèt sèlman pou salon aktif/apèl, aksan pou aksyon prensipal,
/// wouj sèlman pou danje (Upgrade 10/10 pati C).
const Color _accent = KenDesign.callGreen;
const Color _danger = KenDesign.danger;

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}

Widget _avatar(VoiceRoomMember member, double size) {
  final photo = member.photoUrl;
  final initial = member.label.isEmpty ? '?' : member.label[0].toUpperCase();
  return ClipOval(
    child: SizedBox(
      width: size,
      height: size,
      child: (photo != null && photo.isNotEmpty)
          ? CachedNetImage(
              url: photo,
              width: size,
              height: size,
              placeholder: _initialBox(initial, size),
              errorWidget: _initialBox(initial, size),
            )
          : _initialBox(initial, size),
    ),
  );
}

Widget _initialBox(String initial, double size) {
  return Container(
    color: const Color(0xFF26262E),
    alignment: Alignment.center,
    child: Text(
      initial,
      style: TextStyle(
        color: Colors.white,
        fontSize: size * 0.42,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// Lis salon vwa aktif mwen manm ladan yo + bouton kreye.
class VoiceRoomsPage extends StatefulWidget {
  const VoiceRoomsPage({super.key});

  @override
  State<VoiceRoomsPage> createState() => _VoiceRoomsPageState();
}

class _VoiceRoomsPageState extends State<VoiceRoomsPage> {
  List<VoiceRoomSummary> _rooms = const [];
  bool _loading = true;
  String? _error;
  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _load();
    _channel = VoiceRoomService.instance.watchRooms(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), _load);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    unawaited(VoiceRoomService.instance.unwatch(_channel));
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rooms = await VoiceRoomService.instance.myRooms();
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Impossible de charger les salons vocaux.';
      });
    }
  }

  Future<void> _create() async {
    final created = await Navigator.of(context).push<VoiceRoomSummary>(
      MaterialPageRoute(builder: (_) => const _CreateVoiceRoomPage()),
    );
    if (created == null || !mounted) return;
    await _load();
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => VoiceRoomPage(summary: created)),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text('Salons vocaux',
            style: KenDesign.title(size: 21, color: Colors.white)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KenDesign.accent,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add),
        label: const Text('Créer un salon'),
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: KenDesign.accent))
          : _error != null
              ? _empty(_error!, retry: true)
              : _rooms.isEmpty
                  ? _empty(
                      'Aucun salon vocal actif.\n'
                      'Créez-en un avec 2 à 5 amis.',
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                        itemCount: _rooms.length,
                        itemBuilder: (context, i) => _roomCard(_rooms[i]),
                      ),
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
            const Icon(Icons.groups_rounded, color: Colors.white38, size: 56),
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
                child: const Text('Réessayer'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _roomCard(VoiceRoomSummary summary) {
    final inside = summary.members.where((m) => m.leftAt == null).length;
    return Card(
      color: _card,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => VoiceRoomPage(summary: summary),
            ),
          );
          await _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const KenEqualizer(size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      summary.room.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KenDesign.title(size: 18, color: Colors.white),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      'Actif',
                      style: TextStyle(
                        fontFamily: KenDesign.sans,
                        color: _accent,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  for (final m in summary.members.take(4))
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: _avatar(m, 34),
                    ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      '${summary.members.length} membres'
                      '${inside > 0 ? ' · $inside dedans' : ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: KenDesign.sans,
                        color: Colors.white60,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Rejoindre sou kat la menm: vèt salon aktif la.
                  FilledButton.icon(
                    key: const ValueKey('room-join'),
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => VoiceRoomPage(summary: summary),
                        ),
                      );
                      await _load();
                    },
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Icon(Icons.mic_rounded, size: 17),
                    label: const Text(
                      'Rejoindre',
                      style: TextStyle(
                        fontFamily: KenDesign.sans,
                        fontWeight: FontWeight.w700,
                      ),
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

/// Kreyasyon: non salon an + chwazi 2 a 5 zanmi (kontak senp:
/// moun mwen deja gen diskisyon avè yo).
class _CreateVoiceRoomPage extends StatefulWidget {
  const _CreateVoiceRoomPage();

  @override
  State<_CreateVoiceRoomPage> createState() => _CreateVoiceRoomPageState();
}

class _CreateVoiceRoomPageState extends State<_CreateVoiceRoomPage> {
  final TextEditingController _name = TextEditingController();
  final Set<String> _selected = {};
  List<ConversationSummary> _contacts = const [];
  bool _loading = true;
  bool _creating = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadContacts();
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _loadContacts() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final myId = VoiceRoomService.instance.myId;
    final byId = <String, ConversationSummary>{};
    Object? firstError;
    // Sous 1: diskisyon yo. Sous 2: kontak anrejistre yo (zanmi
    // san diskisyon dwe parèt tou). Yon sous ki echwe pa efase
    // lòt la; erè a parèt klè sèlman si toude vid.
    try {
      final summaries = await ChatService.instance
          .summariesStream()
          .first
          .timeout(const Duration(seconds: 15));
      for (final s in summaries) {
        if (s.otherId.isEmpty || s.otherId == myId || s.deleted) continue;
        byId[s.otherId] = s;
      }
    } catch (e) {
      firstError = e;
    }
    try {
      final rows = await AuthService.instance
          .contactsStream()
          .first
          .timeout(const Duration(seconds: 15));
      for (final c in rows) {
        final id = '${c['profile_id'] ?? ''}';
        if (id.isEmpty || id == myId || byId.containsKey(id)) continue;
        byId[id] = ConversationSummary(
          conversationId: '',
          otherId: id,
          otherName: '${c['contact_name'] ?? ''}',
          otherPhone: '${c['contact_phone'] ?? ''}',
          otherPhotoUrl: c['photo_url']?.toString(),
          lastMessage: null,
          unreadCount: 0,
          lastMessageAt: DateTime.fromMillisecondsSinceEpoch(0),
        );
      }
    } catch (e) {
      firstError ??= e;
    }
    if (!mounted) return;
    final contacts = byId.values.toList()
      ..sort((a, b) => (a.otherName.isNotEmpty ? a.otherName : a.otherPhone)
          .toLowerCase()
          .compareTo((b.otherName.isNotEmpty ? b.otherName : b.otherPhone)
              .toLowerCase()));
    setState(() {
      _contacts = contacts;
      _loading = false;
      _loadError = contacts.isEmpty && firstError != null
          ? 'Impossible de charger vos amis. Vérifiez la connexion.'
          : null;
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
      _snack(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _creating = false);
      _snack(context, 'Création du salon impossible. Réessayez.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text('Nouveau salon vocal',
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
                hintText: 'Nom du salon',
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
                _contacts.length < 2 && !_loading
                    ? 'Il faut au moins 2 amis pour créer un salon '
                        '(${_contacts.length} disponible'
                        '${_contacts.length > 1 ? 's' : ''}).'
                    : 'Choisissez 2 à 5 amis (${_selected.length} choisi'
                        '${_selected.length > 1 ? 's' : ''})',
                style: const TextStyle(color: Colors.white70),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: KenDesign.accent),
                  )
                : _contacts.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _loadError ??
                                    'Aucun ami disponible pour le moment.\n'
                                        'Ajoutez au moins 2 contacts, puis '
                                        'créez le salon.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70),
                              ),
                              if (_loadError != null) ...[
                                const SizedBox(height: 16),
                                OutlinedButton(
                                  onPressed: _loadContacts,
                                  child: const Text('Réessayer'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: _contacts.length,
                        itemBuilder: (context, i) {
                          final c = _contacts[i];
                          final chosen = _selected.contains(c.otherId);
                          final full = !chosen &&
                              _selected.length >= VoiceRoomLogic.maxFriends;
                          return ListTile(
                            enabled: !full,
                            leading: _avatar(
                              VoiceRoomMember(
                                userId: c.otherId,
                                role: 'member',
                                displayName: c.otherName,
                                phone: c.otherPhone,
                                photoUrl: c.otherPhotoUrl,
                              ),
                              44,
                            ),
                            title: Text(
                              c.otherName.trim().isNotEmpty
                                  ? c.otherName
                                  : c.otherPhone,
                              style: const TextStyle(color: Colors.white),
                            ),
                            subtitle: Text(
                              c.otherPhone,
                              style: const TextStyle(color: Colors.white54),
                            ),
                            trailing: Checkbox(
                              value: chosen,
                              activeColor: KenDesign.accent,
                              checkColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                              onChanged: full
                                  ? null
                                  : (_) => setState(() {
                                        if (chosen) {
                                          _selected.remove(c.otherId);
                                        } else {
                                          _selected.add(c.otherId);
                                        }
                                      }),
                            ),
                            onTap: full
                                ? null
                                : () => setState(() {
                                      if (chosen) {
                                        _selected.remove(c.otherId);
                                      } else {
                                        _selected.add(c.otherId);
                                      }
                                    }),
                          );
                        },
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
                      : const Text(
                          'Créer le salon',
                          style: TextStyle(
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

/// Paj salon an: antre, mute, soti; sèk lumineux sou moun k ap pale.
class VoiceRoomPage extends StatefulWidget {
  const VoiceRoomPage({super.key, required this.summary});
  final VoiceRoomSummary summary;

  @override
  State<VoiceRoomPage> createState() => _VoiceRoomPageState();
}

class _VoiceRoomPageState extends State<VoiceRoomPage> {
  bool _busy = false;

  VoiceRoomService get _service => VoiceRoomService.instance;
  bool get _isHost => widget.summary.room.createdBy == _service.myId;

  Future<void> _join() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final status = await Permission.microphone.request();
      if (!status.isGranted) {
        if (mounted) {
          _snack(
            context,
            'Autorisez le microphone pour parler dans le salon.',
          );
        }
        return;
      }
      await _service.join(widget.summary.room.id);
    } on VoiceRoomException catch (e) {
      if (mounted) _snack(context, e.message);
    } catch (_) {
      if (mounted) {
        _snack(context, 'Impossible d\'entrer dans le salon. Réessayez.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Quitter: soti pwòp nan salon an. Konekte/k ap konekte =
  /// leave() (koupe LiveKit + make prezans deyò), sinon senp retou.
  /// Pati apèl/sonri jele yo pa touche.
  Future<void> _quit() async {
    final session = _service.session.value;
    final inThisRoom = session.roomId == widget.summary.room.id &&
        (session.connected || session.connecting);
    if (inThisRoom) {
      await _leave();
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _leave() async {
    if (_busy) return;
    setState(() => _busy = true);
    await _service.leave();
    if (!mounted) return;
    setState(() => _busy = false);
    Navigator.of(context).pop();
  }

  Future<void> _endRoom() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: const Text(
          'Terminer le salon ?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'Le salon sera fermé pour tous les membres.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              'Terminer',
              style: TextStyle(color: _danger),
            ),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _service.endRoom(widget.summary.room.id);
      if (mounted) Navigator.of(context).pop();
    } on VoiceRoomException catch (e) {
      if (mounted) _snack(context, e.message);
    } catch (_) {
      if (mounted) _snack(context, 'Impossible de fermer le salon.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = widget.summary;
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
              tooltip: 'Terminer le salon',
              onPressed: _endRoom,
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: ValueListenableBuilder<VoiceRoomSession>(
        valueListenable: _service.session,
        builder: (context, session, _) {
          final inThisRoom = session.roomId == summary.room.id;
          final connected = inThisRoom && session.connected;
          final connecting = inThisRoom && session.connecting;
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    KenEqualizer(size: 34, active: connected || connecting),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        connected
                            ? 'Vous êtes dans le salon'
                            : connecting
                                ? 'Connexion au salon…'
                                : '${summary.members.length} membres · '
                                    'salon actif',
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
                        : member.leftAt == null;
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
                                        ? 'Réactiver le micro'
                                        : 'Couper le micro',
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
                                  label: const Text(
                                    'Quitter',
                                    style: TextStyle(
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
                                    connecting ? 'Connexion…' : 'Rejoindre',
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
                                label: const Text(
                                  'Quitter',
                                  style: TextStyle(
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
            child: _avatar(member, 68),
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
          const Text(
            'Créateur',
            style: TextStyle(color: Colors.white38, fontSize: 11),
          ),
      ],
    );
  }
}
