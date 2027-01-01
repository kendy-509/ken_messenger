import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'cached_image.dart';
import 'call_models.dart';
import 'call_service.dart';
import 'camera_capture.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'emoji_panel.dart';
import 'ken_avatar.dart';
import 'ken_emoji_catalog.dart';
import 'link_text.dart';
import 'location_message.dart';
import 'location_picker_page.dart';
import 'nav.dart';
import 'r2_media_service.dart';
import 'report_sheet.dart';
import 'salon_friend_picker.dart';
import 'salon_service.dart';
import 'ui_polish.dart';
import 'voice_player_service.dart';

/// Salon tèks 20 max (Pati B): vre chat gwoup — konpozè
/// [+] [Ekri... 😊] [Mikwo] san kamera ekstra, meni + (foto
/// kamera, videyo kamera, galri, videyo 15 s, kontak, dokiman
/// — san lokalizasyon, Kendy retire l nan Salon Tèks sèlman),
/// Ken Emoji 3D inline, vokal, reply, reyaksyon,
/// non koulè diferan anlè bul la + KenAvatar, mesaj sistèm,
/// Muet pa salon, pwofil manm (ekri prive / rele), admin
/// (foto/non, ajoute/retire manm 20 max), Kite.
const Color _bg = salonBg;
const Color _card = salonCard;
const Color _bubbleOther = Color(0xFF1E1E24);
const Color _bubbleMine = Color(0xFF2563EB);

/// Koulè non manm yo (menm moun = menm koulè tout tan).
const List<Color> salonNameColors = [
  Color(0xFF53BDEB),
  Color(0xFF25D366),
  Color(0xFFFFA726),
  Color(0xFFEC407A),
  Color(0xFFAB7DF8),
  Color(0xFFFFCA28),
  Color(0xFF4DD0E1),
  Color(0xFFFF8A65),
  Color(0xFF9CCC65),
  Color(0xFFF06292),
];

Color salonNameColor(String userId) =>
    salonNameColors[SalonLogic.colorIndexFor(userId, salonNameColors.length)];

String _fmt(String key, Map<String, String> values) {
  var text = salonT(key);
  values.forEach((k, v) => text = text.replaceAll('{$k}', v));
  return text;
}

Widget salonPhotoAvatar(String? photoUrl, double radius) {
  if (photoUrl != null && photoUrl.isNotEmpty) {
    return KenAvatar(radius: radius, photoUrl: photoUrl, dark: true);
  }
  return Container(
    width: radius * 2,
    height: radius * 2,
    decoration: const BoxDecoration(
      color: Color(0xFF26262E),
      shape: BoxShape.circle,
    ),
    child:
        Icon(Icons.groups_rounded, color: Colors.white54, size: radius * 1.1),
  );
}

/// Mini-fèy Pwofil yon manm (pati B): klike sou foto/non an
/// nan chat la oswa lis manm yo. Ekri an prive + apèl
/// vokal/videyo louvri diskisyon/apèl 1-a-1 ki egziste yo
/// dirèk (san modifye yo), Voir le profil, Signaler ce
/// compte, epi Retirer du salon sèlman si [canRemove]
/// (kreyatè salon an). [label] = non salon an (kontak
/// anrejistre oswa non pwofil); [privateLabel] = non 1-a-1 a
/// (kontak anrejistre oswa nimewo, règ nòmal la).
void showSalonMemberSheet(
  BuildContext context, {
  required String salonId,
  required String userId,
  required String label,
  required String privateLabel,
  required String phone,
  String? photoUrl,
  bool isAdmin = false,
  bool canRemove = false,
  Future<void> Function()? onRemove,
}) {
  void writePrivate(BuildContext ctx) {
    safePush(
      ctx,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          dark: AppSettings.instance.dark.value,
          otherId: userId,
          name: privateLabel,
          phone: phone,
          photoUrl: photoUrl,
        ),
      ),
      guardKey: 'chat-$userId',
    );
  }

  void call(BuildContext ctx, CallType type) {
    CallService.instance.startCall(
      context: ctx,
      callType: type,
      phone: phone,
      calleeId: userId,
      displayName: privateLabel,
      photoUrl: photoUrl,
    );
  }

  safeShowModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    guardKey: 'salon-member-profile',
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
            18, 0, 18, 14 + MediaQuery.paddingOf(sheetContext).bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.92),
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 14),
              decoration: BoxDecoration(
                color: _card,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  KenAvatar(radius: 38, photoUrl: photoUrl, dark: true),
                  const SizedBox(height: 12),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontFamily: KenDesign.sans,
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  if (phone.isNotEmpty && phone != label)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(phone,
                          style: const TextStyle(color: Colors.white54)),
                    ),
                  if (isAdmin)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(salonT('salonAdmin'),
                          style: const TextStyle(
                              color: salonBlue, fontWeight: FontWeight.w700)),
                    ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: salonBlue,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      onPressed: () {
                        if (!safePop(sheetContext)) return;
                        writePrivate(context);
                      },
                      icon: const Icon(Icons.chat_bubble_rounded, size: 19),
                      label: Text(salonT('salonWritePrivate')),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: KenDesign.callGreen,
                            side: const BorderSide(color: KenDesign.callGreen),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            if (!safePop(sheetContext)) return;
                            call(context, CallType.audio);
                          },
                          icon: const Icon(Icons.call_rounded, size: 19),
                          label: Text(salonT('salonCallVoice')),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          onPressed: () {
                            if (!safePop(sheetContext)) return;
                            call(context, CallType.video);
                          },
                          icon: const Icon(Icons.videocam_rounded, size: 19),
                          label: Text(salonT('salonCallVideo')),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.person_outline_rounded,
                        color: Colors.white),
                    title: Text(salonT('salonViewProfile'),
                        style: const TextStyle(color: Colors.white)),
                    onTap: () {
                      if (!safePop(sheetContext)) return;
                      safePush(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _MemberProfilePage(
                            salonId: salonId,
                            userId: userId,
                            label: label,
                            privateLabel: privateLabel,
                            phone: phone,
                            photoUrl: photoUrl,
                            isAdmin: isAdmin,
                          ),
                        ),
                        guardKey: 'salon-member-page-$userId',
                      );
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.flag_outlined,
                        color: KenDesign.danger),
                    title: Text(salonT('reportAccount'),
                        style: const TextStyle(color: KenDesign.danger)),
                    onTap: () {
                      if (!safePop(sheetContext)) return;
                      showReportSheet(
                        context,
                        title: salonT('reportReason'),
                        reportedUserId: userId,
                        salonId: salonId,
                      );
                    },
                  ),
                  if (canRemove && onRemove != null)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.person_remove_rounded,
                          color: KenDesign.danger),
                      title: Text(salonT('salonRemoveFromSalon'),
                          style: const TextStyle(color: KenDesign.danger)),
                      onTap: () async {
                        if (!safePop(sheetContext)) return;
                        await onRemove();
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Paj pwofil yon manm salon (Voir le profil): foto, non,
/// nimewo, wòl, epi menm aksyon prive/apèl/siyale yo.
class _MemberProfilePage extends StatelessWidget {
  const _MemberProfilePage({
    required this.salonId,
    required this.userId,
    required this.label,
    required this.privateLabel,
    required this.phone,
    this.photoUrl,
    this.isAdmin = false,
  });

  final String salonId;
  final String userId;
  final String label;
  final String privateLabel;
  final String phone;
  final String? photoUrl;
  final bool isAdmin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(salonT('salonViewProfile'),
            style: KenDesign.title(size: 20, color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
        children: [
          Center(child: KenAvatar(radius: 56, photoUrl: photoUrl, dark: true)),
          const SizedBox(height: 16),
          Center(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KenDesign.title(size: 24, color: Colors.white)),
          ),
          if (phone.isNotEmpty && phone != label)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Center(
                child: Text(phone,
                    style:
                        const TextStyle(color: Colors.white54, fontSize: 15)),
              ),
            ),
          if (isAdmin)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: salonBlue.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(salonT('salonAdmin'),
                      style: const TextStyle(
                          color: Color(0xFF7DA7FF),
                          fontWeight: FontWeight.w700)),
                ),
              ),
            ),
          const SizedBox(height: 28),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: salonBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: () => safePush(
                context,
                MaterialPageRoute(
                  builder: (_) => ChatPage(
                    dark: AppSettings.instance.dark.value,
                    otherId: userId,
                    name: privateLabel,
                    phone: phone,
                    photoUrl: photoUrl,
                  ),
                ),
                guardKey: 'chat-$userId',
              ),
              icon: const Icon(Icons.chat_bubble_rounded, size: 19),
              label: Text(salonT('salonWritePrivate')),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: KenDesign.callGreen,
                      side: const BorderSide(color: KenDesign.callGreen),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => CallService.instance.startCall(
                      context: context,
                      callType: CallType.audio,
                      phone: phone,
                      calleeId: userId,
                      displayName: privateLabel,
                      photoUrl: photoUrl,
                    ),
                    icon: const Icon(Icons.call_rounded, size: 19),
                    label: Text(salonT('salonCallVoice')),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white24),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => CallService.instance.startCall(
                      context: context,
                      callType: CallType.video,
                      phone: phone,
                      calleeId: userId,
                      displayName: privateLabel,
                      photoUrl: photoUrl,
                    ),
                    icon: const Icon(Icons.videocam_rounded, size: 19),
                    label: Text(salonT('salonCallVideo')),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ListTile(
              leading: const Icon(Icons.flag_outlined, color: KenDesign.danger),
              title: Text(salonT('reportAccount'),
                  style: const TextStyle(color: KenDesign.danger)),
              onTap: () => showReportSheet(
                context,
                title: salonT('reportReason'),
                reportedUserId: userId,
                salonId: salonId,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kreyasyon salon tèks: non + foto (opsyonèl) + 1 a 19 zanmi.
class CreateSalonTextPage extends StatefulWidget {
  const CreateSalonTextPage({super.key});

  @override
  State<CreateSalonTextPage> createState() => _CreateSalonTextPageState();
}

class _CreateSalonTextPageState extends State<CreateSalonTextPage> {
  final TextEditingController _name = TextEditingController();
  Set<String> _selected = {};
  List<SalonFriend> _friends = const [];
  bool _loading = true;
  bool _creating = false;
  String? _loadError;
  Uint8List? _photoBytes;
  String _photoExtension = 'jpg';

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
      SalonLogic.cleanName(_name.text).isNotEmpty &&
      SalonLogic.validTextFriendCount(_selected.length);

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 800,
    );
    if (picked == null || !mounted) return;
    final bytes = await picked.readAsBytes();
    if (!mounted) return;
    setState(() {
      _photoBytes = bytes;
      _photoExtension = picked.path.split('.').last.toLowerCase();
    });
  }

  Future<void> _submit() async {
    setState(() => _creating = true);
    try {
      var salon = await SalonService.instance.createSalon(
        name: _name.text,
        friendIds: _selected.toList(),
      );
      if (_photoBytes != null) {
        try {
          await SalonService.instance.updateSalon(
            salon.id,
            photoBytes: _photoBytes,
            photoExtension: _photoExtension,
          );
          final salons = await SalonService.instance.mySalons();
          salon =
              salons.firstWhere((s) => s.id == salon.id, orElse: () => salon);
        } catch (_) {
          if (mounted) salonSnack(context, salonT('salonPhotoFailed'));
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(salon);
    } on SalonException catch (e) {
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
        title: Text(salonT('salonNewText'),
            style: KenDesign.title(size: 20, color: Colors.white)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(
                    children: [
                      if (_photoBytes != null)
                        ClipOval(
                          child: Image.memory(_photoBytes!,
                              width: 56, height: 56, fit: BoxFit.cover),
                        )
                      else
                        salonPhotoAvatar(null, 28),
                      const Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: salonBlue,
                          child: Icon(Icons.camera_alt_rounded,
                              size: 12, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _name,
                    maxLength: SalonLogic.maxName,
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
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                _fmt('salonChooseFriendsTextCount', {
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
              maxSelected: SalonLogic.maxTextFriends,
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

/// Paj salon tèks la.
class SalonTextPage extends StatefulWidget {
  const SalonTextPage({super.key, required this.salon});
  final Salon salon;

  @override
  State<SalonTextPage> createState() => _SalonTextPageState();
}

class _SalonTextPageState extends State<SalonTextPage> {
  late Salon _salon;
  List<SalonMember> _members = const [];
  List<SalonMessage> _messages = const [];
  final List<SalonMessage> _local = [];
  final Map<String, Future<void> Function()> _retry = {};
  final Map<String, ({String phone, String? photoUrl, String? displayName})>
      _profiles = {};
  bool _loading = true;
  String? _error;
  final KenEmojiTextEditingController _composer =
      KenEmojiTextEditingController();
  final FocusNode _composerFocus = FocusNode();
  SalonMessage? _replyTo;
  bool _emojiOpen = false;
  bool _hasText = false;
  bool _picking = false;
  RealtimeChannel? _channel;
  Timer? _debounce;

  // Vokal (menm chemen ak chat_page: record, lazy, 120 s max).
  AudioRecorder? _recorder;
  Timer? _recordTimer;
  bool _recording = false;
  bool _recordBusy = false;
  int _recordSeconds = 0;
  DateTime? _recordStartedAt;
  String? _recordPath;

  String? get _myId => SalonService.instance.myId;

  @override
  void initState() {
    super.initState();
    _salon = widget.salon;
    _composer.addListener(() {
      final has = _composer.plainText.trim().isNotEmpty;
      if (has != _hasText && mounted) setState(() => _hasText = has);
    });
    _load();
    _channel = SalonService.instance.watchSalon(_salon.id, () {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 350), _load);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _recordTimer?.cancel();
    unawaited(SalonService.instance.unwatch(_channel));
    final leftover = _recordPath;
    if (leftover != null) {
      unawaited(File(leftover).delete().catchError((_) => File(leftover)));
    }
    _recorder?.dispose();
    _composer.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait<Object>([
        SalonService.instance.messages(_salon.id),
        SalonService.instance
            .members(_salon.id)
            .catchError((_) => const <SalonMember>[]),
      ]);
      if (!mounted) return;
      final messages = results[0] as List<SalonMessage>;
      final members = results[1] as List<SalonMember>;
      setState(() {
        _messages = messages;
        // Dedouble (pwen 13b): lokal ki deja sou sèvè a retire,
        // failed ki pa sou sèvè a rete.
        final serverIds = {for (final m in messages) m.id};
        _local.removeWhere((m) => serverIds.contains(m.id));
        _retry.removeWhere((id, _) => serverIds.contains(id));
        if (members.isNotEmpty) _members = members;
        _loading = false;
        _error = null;
      });
      unawaited(SalonService.instance.markRead(_salon.id));
      unawaited(SalonService.instance.refresh());
      await _loadMissingProfiles(messages);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = salonT('salonLoadFailed');
      });
    }
  }

  Future<void> _loadMissingProfiles(List<SalonMessage> messages) async {
    final known = {for (final m in _members) m.userId};
    final missing = <String>{
      for (final m in messages)
        if (!known.contains(m.senderId) && !_profiles.containsKey(m.senderId))
          m.senderId,
      for (final m in messages)
        if (m.kind == 'contact' &&
            decodeContactCard(m.body)?.profileId != null &&
            !known.contains(decodeContactCard(m.body)!.profileId) &&
            !_profiles.containsKey(decodeContactCard(m.body)!.profileId))
          decodeContactCard(m.body)!.profileId!,
      for (final m in messages)
        if (m.isSystem &&
            SalonLogic.parseSystem(m.body)?.targetId != null &&
            !known.contains(SalonLogic.parseSystem(m.body)!.targetId) &&
            !_profiles.containsKey(SalonLogic.parseSystem(m.body)!.targetId))
          SalonLogic.parseSystem(m.body)!.targetId!,
    };
    for (final id in missing) {
      final profile = await SalonService.instance.profileOf(id);
      if (!mounted) return;
      setState(() => _profiles[id] = profile);
    }
  }

  SalonMember? _memberOf(String userId) {
    for (final m in _members) {
      if (m.userId == userId) return m;
    }
    return null;
  }

  /// Non anndan salon an: kontak anrejistre a si genyen,
  /// sinon non pwofil la, sinon nimewo a — tout manm wè ki
  /// moun k ap pale, pa sèlman admin (pati B).
  String _labelOf(String userId) {
    if (userId == _myId) return salonT('salonYou');
    final member = _memberOf(userId);
    if (member != null && member.salonLabel.isNotEmpty) {
      return member.salonLabel;
    }
    final profile = _profiles[userId];
    if (profile != null) {
      final label = SalonLogic.memberDisplayName(
        savedName: AuthService.instance
            .savedContactNameFor(phone: profile.phone, profileId: userId),
        profileName: profile.displayName,
        phone: profile.phone,
      );
      if (label.isNotEmpty) return label;
    }
    return salonT('salonMember');
  }

  /// Non pou diskisyon/apèl 1-a-1 yo: règ nòmal la rete
  /// (kontak anrejistre oswa nimewo), salon an pa chanje l.
  String _privateLabelOf(String userId) {
    final member = _memberOf(userId);
    if (member != null) return member.label;
    return AuthService.instance.resolveCachedDisplayName(
      phone: _phoneOf(userId),
      profileId: userId,
    );
  }

  String? _photoOf(String userId) =>
      _memberOf(userId)?.photoUrl ?? _profiles[userId]?.photoUrl;

  String _phoneOf(String userId) =>
      _memberOf(userId)?.phone ?? _profiles[userId]?.phone ?? '';

  // ------------------------------------------------------------------
  // Voye mesaj (bul lokal pending/failed + retry)
  // ------------------------------------------------------------------

  Future<void> _send({
    required String kind,
    String body = '',
    List<int>? mediaBytes,
    File? mediaFile,
    String mediaExtension = 'jpg',
    int durationMs = 0,
    String? existingMediaUrl,
    String? localMediaPath,
  }) async {
    final replyTo = _replyTo;
    // Menm UUID lokal + sèvè (pwen 13b), san prefiks local-.
    final localId = SalonService.newId();
    final local = SalonMessage(
      id: localId,
      salonId: _salon.id,
      senderId: _myId ?? '',
      kind: kind,
      body: body,
      mediaUrl: existingMediaUrl,
      durationMs: durationMs,
      replyToId: replyTo?.id,
      createdAt: DateTime.now(),
      pending: true,
      localMediaPath: localMediaPath,
    );
    Future<void> attempt() async {
      await SalonService.instance.sendMessage(
        _salon.id,
        kind: kind,
        body: body,
        mediaBytes: mediaBytes,
        mediaFile: mediaFile,
        mediaExtension: mediaExtension,
        durationMs: durationMs,
        replyToId: replyTo?.id,
        existingMediaUrl: existingMediaUrl,
        messageId: localId,
      );
    }

    setState(() {
      _local.add(local);
      _replyTo = null;
    });
    try {
      await attempt();
      if (!mounted) return;
      setState(() {
        _local.removeWhere((m) => m.id == localId);
        _retry.remove(localId);
      });
      await _load();
    } catch (e) {
      if (!mounted) return;
      final detail = e is SalonException ? e.detail : null;
      setState(() {
        final i = _local.indexWhere((m) => m.id == localId);
        if (i >= 0) {
          _local[i] = _local[i]
              .copyWith(pending: false, failed: true, errorDetail: detail);
        }
        _retry[localId] = () async {
          setState(() {
            final j = _local.indexWhere((m) => m.id == localId);
            if (j >= 0) {
              _local[j] = _local[j].copyWith(
                  pending: true, failed: false, clearErrorDetail: true);
            }
          });
          try {
            await attempt();
            if (!mounted) return;
            setState(() {
              _local.removeWhere((m) => m.id == localId);
              _retry.remove(localId);
            });
            await _load();
          } catch (e2) {
            if (!mounted) return;
            final detail2 = e2 is SalonException ? e2.detail : null;
            setState(() {
              final j = _local.indexWhere((m) => m.id == localId);
              if (j >= 0) {
                _local[j] = _local[j].copyWith(
                    pending: false, failed: true, errorDetail: detail2);
              }
            });
          }
        };
      });
      salonSnack(context, salonT('salonSendFailed'));
    }
  }

  Future<void> _sendText() async {
    final body = _composer.plainText.trim();
    if (body.isEmpty) return;
    _composer.clear();
    await _send(kind: 'text', body: body);
  }

  // ------------------------------------------------------------------
  // Meni + la
  // ------------------------------------------------------------------

  void _showPlusSheet() {
    safeShowModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      guardKey: 'salon-plus',
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
          child: Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(26),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _plusOption(
                    sheetContext,
                    Icons.photo_camera_outlined,
                    const Color(0xFF2563EB),
                    salonT('cameraPhoto'),
                    () => _pickPhoto(camera: true)),
                _plusOption(
                    sheetContext,
                    Icons.videocam_outlined,
                    const Color(0xFF8B7CF0),
                    salonT('cameraVideo'),
                    () => _pickVideo(camera: true)),
                _plusOption(
                    sheetContext,
                    Icons.image_outlined,
                    const Color(0xFF2563EB),
                    salonT('sendPhoto'),
                    () => _pickPhoto()),
                _plusOption(
                    sheetContext,
                    Icons.videocam_outlined,
                    const Color(0xFF8B7CF0),
                    salonT('sendVideo'),
                    () => _pickVideo()),
                _plusOption(
                    sheetContext,
                    Icons.contact_page_outlined,
                    const Color(0xFF22C55E),
                    salonT('sendContact'),
                    _pickContact),
                _plusOption(
                    sheetContext,
                    Icons.description_outlined,
                    const Color(0xFFF59E0B),
                    salonT('sendDocument'),
                    _pickDocument),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _plusOption(BuildContext sheetContext, IconData icon, Color color,
      String title, VoidCallback action) {
    return Material(
      color: Colors.transparent,
      child: ListTile(
        leading: CircleAvatar(
          radius: 21,
          backgroundColor: color.withValues(alpha: 0.16),
          child: Icon(icon, color: color, size: 21),
        ),
        title: Text(title,
            style: const TextStyle(
                fontFamily: KenDesign.sans,
                color: Colors.white,
                fontWeight: FontWeight.w600)),
        onTap: () {
          if (!safePop(sheetContext)) return;
          action();
        },
      ),
    );
  }

  Future<void> _pickPhoto({bool camera = false}) async {
    if (_picking) return;
    _picking = true;
    try {
      final List<XFile> picked;
      if (camera) {
        if (!await CameraCapture.ensurePermission(context)) return;
        final shot = await ImagePicker().pickImage(
          source: ImageSource.camera,
          imageQuality: 82,
          maxWidth: 1440,
        );
        if (shot == null) return;
        picked = [shot];
      } else {
        picked = await ImagePicker().pickMultiImage(
          imageQuality: 82,
          maxWidth: 1440,
        );
      }
      if (picked.isEmpty || !mounted) return;
      final caption = _composer.plainText.trim();
      _composer.clear();
      for (var i = 0; i < picked.length; i++) {
        final file = picked[i];
        await _send(
          kind: 'photo',
          body: i == 0 ? caption : '',
          mediaBytes: await file.readAsBytes(),
          mediaExtension: file.path.split('.').last.toLowerCase(),
          localMediaPath: file.path,
        );
      }
    } catch (_) {
      if (mounted) salonSnack(context, salonT('error'));
    } finally {
      _picking = false;
    }
  }

  Future<void> _pickVideo({bool camera = false}) async {
    if (_picking) return;
    _picking = true;
    try {
      if (camera && !await CameraCapture.ensurePermission(context)) return;
      final picked = await ImagePicker().pickVideo(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxDuration: camera ? const Duration(seconds: 15) : null,
      );
      if (picked == null || !mounted) return;
      // Videyo galri a: 15 s max vre (dire a verifye anvan voye).
      final probe = VideoPlayerController.file(File(picked.path));
      var durationMs = 15000;
      try {
        await probe.initialize();
        durationMs = probe.value.duration.inMilliseconds;
      } catch (_) {}
      await probe.dispose();
      if (durationMs > (SalonLogic.maxVideoSeconds * 1000) + 500) {
        if (mounted) salonSnack(context, salonT('salonVideoTooLong'));
        return;
      }
      final caption = _composer.plainText.trim();
      _composer.clear();
      await _send(
        kind: 'video',
        body: caption,
        mediaFile: File(picked.path),
        mediaExtension: picked.path.split('.').last.toLowerCase(),
        durationMs: durationMs.clamp(0, 15000),
        localMediaPath: picked.path,
      );
    } catch (_) {
      if (mounted) salonSnack(context, salonT('error'));
    } finally {
      _picking = false;
    }
  }

  /// Envoyer un contact: seleksyon miltip (koche), bouton
  /// Envoyer (N), chak kontak voye kòm mesaj contact apa.
  Future<void> _pickContact() async {
    final friends = await SalonService.instance.loadFriends();
    if (!mounted) return;
    final picked = await safeShowModalBottomSheet<List<SalonFriend>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      guardKey: 'salon-contact-picker',
      builder: (sheetContext) {
        final selected = <String, SalonFriend>{};
        return StatefulBuilder(
          builder: (context, setSheetState) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
              child: Container(
                constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(salonT('sendContact'),
                            style: const TextStyle(
                                fontFamily: KenDesign.sans,
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                      ),
                    ),
                    Flexible(
                      child: friends.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(salonT('salonNoFriends'),
                                  style:
                                      const TextStyle(color: Colors.white70)),
                            )
                          : ListView.builder(
                              shrinkWrap: true,
                              itemCount: friends.length,
                              itemBuilder: (context, i) {
                                final f = friends[i];
                                final checked = selected.containsKey(f.id);
                                void toggle() => setSheetState(() {
                                      if (checked) {
                                        selected.remove(f.id);
                                      } else {
                                        selected[f.id] = f;
                                      }
                                    });
                                return Material(
                                  color: Colors.transparent,
                                  child: ListTile(
                                    leading: KenAvatar(
                                        radius: 22,
                                        photoUrl: f.photoUrl,
                                        dark: true),
                                    title: Text(f.name,
                                        style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w600)),
                                    subtitle: f.name == f.phone
                                        ? null
                                        : Text(f.phone,
                                            style: const TextStyle(
                                                color: Colors.white54)),
                                    trailing: Checkbox(
                                      value: checked,
                                      activeColor: salonBlue,
                                      checkColor: Colors.white,
                                      side: const BorderSide(
                                          color: Colors.white54),
                                      onChanged: (_) => toggle(),
                                    ),
                                    onTap: toggle,
                                  ),
                                );
                              },
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      child: SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          key: const ValueKey('salon-contact-send-multi'),
                          onPressed: selected.isEmpty
                              ? null
                              : () => Navigator.of(sheetContext)
                                  .pop(selected.values.toList()),
                          style: FilledButton.styleFrom(
                            backgroundColor: salonBlue,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16)),
                          ),
                          child: Text(
                            '${salonT('send')} (${selected.length})',
                            style: const TextStyle(
                                fontFamily: KenDesign.sans,
                                fontSize: 16,
                                fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    for (final contact in picked) {
      await _send(
        kind: 'contact',
        body: encodeContactCard(
            name: contact.name, phone: contact.phone, profileId: contact.id),
        existingMediaUrl: contact.photoUrl,
      );
      if (!mounted) return;
    }
  }

  Future<void> _pickDocument() async {
    if (_picking) return;
    _picking = true;
    try {
      final result = await FilePicker.platform.pickFiles(withData: true);
      final file = result?.files.singleOrNull;
      if (file == null || !mounted) return;
      final bytes = file.bytes ??
          (file.path == null ? null : await File(file.path!).readAsBytes());
      if (bytes == null) return;
      if (!documentWithinLimit(bytes.length)) {
        if (mounted) salonSnack(context, salonT('documentTooLarge'));
        return;
      }
      await _send(
        kind: 'document',
        body: file.name,
        mediaBytes: bytes,
        mediaExtension: (file.extension ?? 'bin').toLowerCase(),
        durationMs: bytes.length,
        localMediaPath: file.path,
      );
    } catch (_) {
      if (mounted) salonSnack(context, salonT('error'));
    } finally {
      _picking = false;
    }
  }

  // ------------------------------------------------------------------
  // Vokal
  // ------------------------------------------------------------------

  Future<void> _startRecording() async {
    if (_recordBusy || _recording) return;
    _recordBusy = true;
    try {
      _recorder ??= AudioRecorder();
      final allowed = await _recorder!.hasPermission();
      if (!allowed) {
        if (mounted) salonSnack(context, salonT('salonMicPermission'));
        return;
      }
      final dir = await getTemporaryDirectory();
      _recordPath =
          '${dir.path}/salon_voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await _recorder!.start(
        const RecordConfig(encoder: AudioEncoder.aacLc),
        path: _recordPath!,
      );
      if (!mounted) return;
      _recordStartedAt = DateTime.now();
      setState(() {
        _recording = true;
        _recordSeconds = 0;
        _emojiOpen = false;
      });
      _recordTimer?.cancel();
      _recordTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        setState(() => _recordSeconds++);
        if (_recordSeconds >= 120) _stopRecording(send: true);
      });
    } catch (_) {
      if (mounted) {
        setState(() => _recording = false);
        salonSnack(context, salonT('error'));
      }
    } finally {
      _recordBusy = false;
    }
  }

  Future<void> _stopRecording({required bool send}) async {
    if (_recordBusy || !_recording) return;
    _recordBusy = true;
    _recordTimer?.cancel();
    final startedAt = _recordStartedAt;
    _recordStartedAt = null;
    String? path;
    try {
      path = send ? await _recorder?.stop() : null;
      if (!send) await _recorder?.cancel();
    } catch (_) {}
    final filePath = path ?? _recordPath;
    _recordPath = null;
    if (mounted) setState(() => _recording = false);
    try {
      if (send && filePath != null) {
        final elapsedMs = startedAt != null
            ? DateTime.now().difference(startedAt).inMilliseconds
            : _recordSeconds * 1000;
        if (elapsedMs >= 500) {
          final bytes = await File(filePath).readAsBytes();
          await _send(
            kind: 'voice',
            mediaBytes: bytes,
            mediaExtension: 'm4a',
            durationMs: elapsedMs.clamp(1000, 120000),
            localMediaPath: filePath,
          );
        }
      }
    } finally {
      if (filePath != null) {
        unawaited(File(filePath).delete().catchError((_) => File(filePath)));
      }
      _recordBusy = false;
    }
  }

  // ------------------------------------------------------------------
  // Aksyon mesaj / manm
  // ------------------------------------------------------------------

  void _showMessageActions(SalonMessage message) {
    const emojis = ['❤️', '😂', '😮', '😢', '🙏', '👍'];
    safeShowModalBottomSheet<void>(
      context: context,
      // Menm koreksyon ak menu mesaj chat la: san
      // isScrollControlled, Flutter koupe fèy la a 9/16
      // ekran an epi opsyon anba yo soti deyò. Limit 85%
      // + scroll = tout menu a anndan ekran an.
      isScrollControlled: true,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      backgroundColor: Colors.transparent,
      guardKey: 'salon-message-actions',
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(32),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      for (final emoji in emojis)
                        GestureDetector(
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            try {
                              await SalonService.instance
                                  .toggleReaction(message, emoji);
                              await _load();
                            } catch (_) {
                              if (mounted) {
                                salonSnack(context, salonT('error'));
                              }
                            }
                          },
                          child:
                              Text(emoji, style: const TextStyle(fontSize: 28)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  decoration: BoxDecoration(
                    color: _card,
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ListTile(
                        leading:
                            const Icon(Icons.reply_rounded, color: Colors.white),
                        title: Text(salonT('reply'),
                            style: const TextStyle(color: Colors.white)),
                        onTap: () {
                          if (!safePop(sheetContext)) return;
                          setState(() => _replyTo = message);
                          _composerFocus.requestFocus();
                        },
                      ),
                      if (message.kind == 'text' && message.body.isNotEmpty)
                        ListTile(
                          leading:
                              const Icon(Icons.copy_rounded, color: Colors.white),
                          title: Text(salonT('salonCopy'),
                              style: const TextStyle(color: Colors.white)),
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            await Clipboard.setData(
                                ClipboardData(text: message.body));
                          },
                        ),
                      if (message.senderId != _myId)
                        ListTile(
                          leading: const Icon(Icons.flag_outlined,
                              color: KenDesign.danger),
                          title: Text(salonT('reportAccount'),
                              style: const TextStyle(color: KenDesign.danger)),
                          onTap: () {
                            if (!safePop(sheetContext)) return;
                            showReportSheet(
                              context,
                              title: salonT('reportReason'),
                              reportedUserId: message.senderId,
                              salonId: _salon.id,
                              // Mesaj lokal pending/failed poko konfime
                              // sou sèvè a: pa voye id a bay report la.
                              messageId:
                                  (message.pending || message.failed)
                                      ? null
                                      : message.id,
                            );
                          },
                        ),
                      if (message.senderId == _myId && !message.pending)
                        ListTile(
                          leading: const Icon(Icons.delete_outline_rounded,
                              color: KenDesign.danger),
                          title: Text(salonT('deleteForEveryone'),
                              style: const TextStyle(color: KenDesign.danger)),
                          onTap: () async {
                            if (!safePop(sheetContext)) return;
                            try {
                              await SalonService.instance
                                  .deleteMessage(message.id);
                              await _load();
                            } catch (_) {
                              if (mounted) {
                                salonSnack(context, salonT('error'));
                              }
                            }
                          },
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showMemberProfile(
    String userId, {
    String? fallbackName,
    String? fallbackPhone,
    String? fallbackPhoto,
  }) {
    if (userId == _myId) return;
    // Kontak transfere a ka pa manm salon an: non/nimewo/foto
    // kat la sèvi kòm rezèv, sinon fèy la ta montre « Membre »
    // san nimewo epi bouton prive/apèl yo ta kase.
    final knownLabel = _labelOf(userId);
    final label = knownLabel == salonT('salonMember') &&
            fallbackName != null &&
            fallbackName.isNotEmpty
        ? fallbackName
        : knownLabel;
    final knownPhone = _phoneOf(userId);
    final phone = knownPhone.isNotEmpty ? knownPhone : (fallbackPhone ?? '');
    final photo = _photoOf(userId) ?? fallbackPhoto;
    final member = _memberOf(userId);
    final privateLabel = _privateLabelOf(userId);
    showSalonMemberSheet(
      context,
      salonId: _salon.id,
      userId: userId,
      label: label,
      privateLabel: privateLabel.isEmpty ? label : privateLabel,
      phone: phone,
      photoUrl: photo,
      isAdmin: member?.isAdmin == true,
      // Retire: kreyatè salon an sèlman, epi manm vre sèlman
      // (pa yon kontak transfere ki pa nan salon an).
      canRemove: member != null && _salon.createdBy == _myId,
      onRemove: member == null
          ? null
          : () async {
              try {
                await SalonService.instance.removeMember(_salon.id, userId);
                await _load();
              } on SalonException catch (e) {
                if (mounted) salonSnack(context, e.message);
              }
            },
    );
  }

  Future<void> _toggleMute() async {
    final next = !_salon.muted;
    setState(() => _salon = _salon.copyWith(muted: next));
    try {
      await SalonService.instance.setMuted(_salon.id, next);
    } catch (_) {
      if (!mounted) return;
      setState(() => _salon = _salon.copyWith(muted: !next));
      salonSnack(context, salonT('error'));
    }
  }

  Future<void> _openInfo() async {
    final result = await safePush<String>(
      context,
      MaterialPageRoute(
        builder: (_) => SalonInfoPage(salon: _salon, members: _members),
      ),
      guardKey: 'salon-info-${_salon.id}',
    );
    if (!mounted) return;
    if (result == 'left') {
      safePop(context);
      return;
    }
    // Non/foto/manm ka chanje: rafrechi salon an + manm yo.
    try {
      final salons = await SalonService.instance.mySalons();
      if (!mounted) return;
      for (final s in salons) {
        if (s.id == _salon.id) {
          setState(() => _salon = s);
          break;
        }
      }
    } catch (_) {}
    await _load();
  }

  // ------------------------------------------------------------------
  // Build
  // ------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final all = SalonLogic.mergeMessages(_messages, _local);
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        titleSpacing: 0,
        title: InkWell(
          onTap: _openInfo,
          child: Row(
            children: [
              salonPhotoAvatar(_salon.photoUrl, 20),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_salon.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: KenDesign.title(size: 18, color: Colors.white)),
                    Text(
                      _fmt('salonMembersCount', {
                        'count':
                            '${_members.isEmpty ? _salon.memberCount : _members.length}',
                      }),
                      style: const TextStyle(
                          fontFamily: KenDesign.sans,
                          color: Colors.white54,
                          fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: _salon.muted ? salonT('salonUnmute') : salonT('salonMute'),
            onPressed: _toggleMute,
            icon: Icon(_salon.muted
                ? Icons.notifications_off_rounded
                : Icons.notifications_none_rounded),
          ),
          PopupMenuButton<String>(
            key: const ValueKey('salon-text-menu'),
            tooltip: salonT('salonInfo'),
            color: _card,
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) {
              if (value == 'info') {
                _openInfo();
              } else if (value == 'report') {
                showReportSheet(
                  context,
                  title: salonT('reportSalonReason'),
                  salonId: _salon.id,
                );
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem<String>(
                value: 'info',
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded,
                        color: Colors.white, size: 20),
                    const SizedBox(width: 10),
                    Text(salonT('salonInfo'),
                        style: const TextStyle(color: Colors.white)),
                  ],
                ),
              ),
              PopupMenuItem<String>(
                value: 'report',
                child: Row(
                  children: [
                    const Icon(Icons.flag_outlined,
                        color: KenDesign.danger, size: 20),
                    const SizedBox(width: 10),
                    Text(salonT('reportSalon'),
                        style: const TextStyle(color: KenDesign.danger)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(
                    child: CircularProgressIndicator(color: KenDesign.accent))
                : _error != null && all.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(_error!,
                                  textAlign: TextAlign.center,
                                  style:
                                      const TextStyle(color: Colors.white70)),
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: _load,
                                child: Text(salonT('retry')),
                              ),
                            ],
                          ),
                        ),
                      )
                    : all.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(32),
                              child: Text(salonT('salonTextEmpty'),
                                  textAlign: TextAlign.center,
                                  style:
                                      const TextStyle(color: Colors.white54)),
                            ),
                          )
                        : ListView.builder(
                            reverse: true,
                            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                            itemCount: all.length,
                            itemBuilder: (context, i) {
                              final index = all.length - 1 - i;
                              return _messageRow(
                                all[index],
                                startsRun:
                                    SalonLogic.startsSenderRun(all, index),
                              );
                            },
                          ),
          ),
          if (_replyTo != null) _replyBar(),
          _composerBar(),
          if (_emojiOpen && !_recording)
            EmojiPanel(
              dark: true,
              onPick: (emoji) => insertEmojiAtCursor(_composer, emoji),
              onBackspace: () => deleteLastGrapheme(_composer),
              onClose: () => setState(() => _emojiOpen = false),
            ),
        ],
      ),
    );
  }

  Widget _replyBar() {
    final reply = _replyTo!;
    return Container(
      color: _card,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          Container(width: 3, height: 34, color: salonBlue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_labelOf(reply.senderId),
                    style: TextStyle(
                        color: salonNameColor(reply.senderId),
                        fontWeight: FontWeight.w700,
                        fontSize: 13)),
                Text(
                  SalonLogic.previewFor(reply.kind, reply.body),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => setState(() => _replyTo = null),
            icon: const Icon(Icons.close_rounded, color: Colors.white54),
          ),
        ],
      ),
    );
  }

  /// Konpozè a: [+] [Ekri... 😊] [Mikwo/Voye] — san kamera.
  Widget _composerBar() {
    final bottom = _emojiOpen ? 8.0 : 8 + MediaQuery.of(context).padding.bottom;
    return Container(
      color: _bg,
      padding: EdgeInsets.fromLTRB(10, 8, 10, bottom),
      child: _recording
          ? Row(
              children: [
                _circleButton(Icons.delete_outline_rounded, KenDesign.danger,
                    () => _stopRecording(send: false)),
                const SizedBox(width: 10),
                Expanded(
                  child: Container(
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 11,
                          height: 11,
                          decoration: const BoxDecoration(
                            color: KenDesign.danger,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${_recordSeconds ~/ 60}:${(_recordSeconds % 60).toString().padLeft(2, '0')}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(salonT('recording'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white54, fontSize: 14)),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _circleButton(Icons.send_rounded, Colors.white,
                    () => _stopRecording(send: true),
                    filled: true),
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _circleButton(Icons.add_rounded, Colors.white, _showPlusSheet),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 52),
                    decoration: BoxDecoration(
                      color: _card,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _composer,
                            focusNode: _composerFocus,
                            onTap: () {
                              if (_emojiOpen) {
                                setState(() => _emojiOpen = false);
                              }
                            },
                            minLines: 1,
                            maxLines: 3,
                            textAlignVertical: TextAlignVertical.center,
                            keyboardType: TextInputType.multiline,
                            textInputAction: TextInputAction.newline,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(
                                fontSize: 16, color: Colors.white),
                            decoration: InputDecoration(
                              hintText: salonT('writeMessage'),
                              hintMaxLines: 1,
                              hintStyle: const TextStyle(
                                  fontSize: 16, color: Colors.white38),
                              border: InputBorder.none,
                              contentPadding:
                                  const EdgeInsets.fromLTRB(18, 14, 6, 14),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4, right: 4),
                          child: IconButton(
                            onPressed: () {
                              setState(() => _emojiOpen = !_emojiOpen);
                              if (_emojiOpen) {
                                _composerFocus.unfocus();
                              } else {
                                _composerFocus.requestFocus();
                              }
                            },
                            icon: Icon(
                              _emojiOpen
                                  ? Icons.keyboard_rounded
                                  : Icons.sentiment_satisfied_alt_rounded,
                              color: Colors.white54,
                              size: 26,
                            ),
                            constraints: const BoxConstraints.tightFor(
                                width: 44, height: 44),
                            padding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (_hasText)
                  _circleButton(Icons.send_rounded, Colors.white, _sendText,
                      filled: true)
                else
                  _circleButton(
                      Icons.mic_none_rounded, Colors.white, _startRecording),
              ],
            ),
    );
  }

  Widget _circleButton(IconData icon, Color color, VoidCallback? onTap,
      {bool filled = false}) {
    return Material(
      color: filled ? salonBlue : _card,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, size: 25, color: color),
        constraints: const BoxConstraints.tightFor(width: 52, height: 52),
        padding: EdgeInsets.zero,
      ),
    );
  }

  // ------------------------------------------------------------------
  // Bul mesaj yo
  // ------------------------------------------------------------------

  String _systemText(SalonMessage message) {
    final parsed = SalonLogic.parseSystem(message.body);
    if (parsed == null) return salonT('salonPreviewSystem');
    final actor = _labelOf(message.senderId);
    final target = parsed.targetId == null ? '' : _labelOf(parsed.targetId!);
    final key = switch (parsed.event) {
      'created' => 'salonSystemCreated',
      'joined' => 'salonSystemJoined',
      'left' => 'salonSystemLeft',
      'removed' => 'salonSystemRemoved',
      'admin' => 'salonSystemAdmin',
      'renamed' => 'salonSystemRenamed',
      'photo' => 'salonSystemPhoto',
      _ => 'salonPreviewSystem',
    };
    return _fmt(key, {'actor': actor, 'target': target});
  }

  Widget _messageRow(SalonMessage message, {bool startsRun = true}) {
    if (message.isSystem) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              _systemText(message),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white60, fontSize: 12.5),
            ),
          ),
        ),
      );
    }
    final mine = message.senderId == _myId;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.78;
    final bubble = GestureDetector(
      onLongPress: message.pending ? null : () => _showMessageActions(message),
      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: mine ? _bubbleMine : _bubbleOther,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),
            topRight: const Radius.circular(18),
            bottomLeft: Radius.circular(mine ? 18 : 4),
            bottomRight: Radius.circular(mine ? 4 : 18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (message.replyToId != null) _replyQuote(message),
            _messageContent(message, mine),
            const SizedBox(height: 3),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _timeLabel(message.createdAt),
                  style: TextStyle(
                      color: mine ? Colors.white70 : Colors.white38,
                      fontSize: 11),
                ),
                if (message.pending) ...[
                  const SizedBox(width: 5),
                  const Icon(Icons.schedule_rounded,
                      size: 13, color: Colors.white70),
                ],
                if (message.failed) ...[
                  const SizedBox(width: 5),
                  const Icon(Icons.error_rounded,
                      size: 14, color: KenDesign.danger),
                  const SizedBox(width: 4),
                  InkWell(
                    key: const ValueKey('salon-retry-inline'),
                    onTap: _retry[message.id],
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 4, vertical: 2),
                      child: Text(
                        salonT('retry'),
                        style: const TextStyle(
                          fontFamily: KenDesign.sans,
                          color: KenDesign.danger,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (message.failed) ...[
              const SizedBox(height: 2),
              Text(
                salonT('salonSendFailed'),
                style: const TextStyle(
                  fontFamily: KenDesign.sans,
                  color: KenDesign.danger,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (message.errorDetail != null &&
                  message.errorDetail!.isNotEmpty)
                Text(
                  message.errorDetail!,
                  style: TextStyle(
                    fontFamily: KenDesign.sans,
                    color: mine ? Colors.white60 : Colors.white38,
                    fontSize: 10.5,
                  ),
                ),
            ],
          ],
        ),
      ),
    );

    final withReactions = Column(
      crossAxisAlignment:
          mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        bubble,
        if (message.reactions.isNotEmpty) _reactionsRow(message),
      ],
    );

    if (mine) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [Flexible(child: withReactions)],
        ),
      );
    }
    // Idantite ekspeditè a (pati B): foto pwofil + non klè
    // anlè premye bul seri a; bul apre yo rete aliyen anba
    // premye a (menm endantasyon), san repete foto/non an.
    // Klike foto/non an louvri mini-fèy pwofil la.
    return Padding(
      padding: EdgeInsets.only(top: startsRun ? 9 : 3, bottom: 3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (startsRun)
            GestureDetector(
              onTap: () => _showMemberProfile(message.senderId),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    KenAvatar(
                        radius: 16,
                        photoUrl: _photoOf(message.senderId),
                        dark: true),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _labelOf(message.senderId),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: KenDesign.sans,
                          color: salonNameColor(message.senderId),
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 40),
            child: withReactions,
          ),
        ],
      ),
    );
  }

  Widget _reactionsRow(SalonMessage message) {
    final counts = <String, int>{};
    for (final r in message.reactions) {
      counts[r.emoji] = (counts[r.emoji] ?? 0) + 1;
    }
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(
        spacing: 5,
        children: [
          for (final e in counts.entries)
            GestureDetector(
              onTap: () async {
                try {
                  await SalonService.instance.toggleReaction(message, e.key);
                  await _load();
                } catch (_) {}
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white12),
                ),
                child: Text(
                  e.value > 1 ? '${e.key} ${e.value}' : e.key,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _replyQuote(SalonMessage message) {
    SalonMessage? quoted;
    for (final m in SalonLogic.mergeMessages(_messages, _local)) {
      if (m.id == message.replyToId) {
        quoted = m;
        break;
      }
    }
    if (quoted == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(9, 6, 9, 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(10),
        border: Border(
          left: BorderSide(color: salonNameColor(quoted.senderId), width: 3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(_labelOf(quoted.senderId),
              style: TextStyle(
                  color: salonNameColor(quoted.senderId),
                  fontWeight: FontWeight.w700,
                  fontSize: 12.5)),
          Text(SalonLogic.previewFor(quoted.kind, quoted.body),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
  }

  String _timeLabel(DateTime at) {
    final h = at.hour.toString().padLeft(2, '0');
    final m = at.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Widget _messageContent(SalonMessage message, bool mine) {
    if (message.deleted) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.block_rounded, size: 16, color: Colors.white54),
          const SizedBox(width: 6),
          Text(salonT('messageDeleted'),
              style: const TextStyle(
                  color: Colors.white54, fontStyle: FontStyle.italic)),
        ],
      );
    }
    switch (message.kind) {
      case 'photo':
        return _photoContent(message);
      case 'video':
        return _videoContent(message);
      case 'voice':
        return _voiceContent(message, mine);
      case 'contact':
        return _contactContent(message);
      case 'document':
        return _documentContent(message);
      case 'location':
        final payload = decodeLocationPayload(message.body);
        if (payload == null) return _textContent(message);
        return LocationBubble(
          payload: payload,
          isLiveKind: false,
          isMine: mine,
          senderName: mine ? null : _labelOf(message.senderId),
          senderPhotoUrl: mine ? null : _photoOf(message.senderId),
          width: 240,
        );
      default:
        return _textContent(message);
    }
  }

  Widget _textContent(SalonMessage message) {
    return LinkifiedText(
      text: decodeKenEmojiTokens(message.body),
      style: const TextStyle(
          fontFamily: KenDesign.sans, color: Colors.white, fontSize: 15.5),
    );
  }

  Widget _caption(SalonMessage message) {
    if (message.body.trim().isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: _textContent(message),
    );
  }

  Widget _photoContent(SalonMessage message) {
    final local = message.localMediaPath;
    final Widget image;
    if (local != null && File(local).existsSync()) {
      image =
          Image.file(File(local), width: 240, height: 240, fit: BoxFit.cover);
    } else if (message.mediaUrl != null) {
      image = CachedNetImage(
        url: message.mediaUrl!,
        width: 240,
        height: 240,
        fit: BoxFit.cover,
        placeholder: Container(
          width: 240,
          height: 240,
          color: const Color(0xFF26262E),
          child: const Icon(Icons.image_rounded, color: Colors.white38),
        ),
        errorWidget: Container(
          width: 240,
          height: 240,
          color: const Color(0xFF26262E),
          child: const Icon(Icons.broken_image_rounded, color: Colors.white38),
        ),
      );
    } else {
      image = const SizedBox(
          width: 240,
          height: 160,
          child: Icon(Icons.image_rounded, color: Colors.white38));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: message.mediaUrl == null
              ? null
              : () => safePush(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _SalonPhotoPage(url: message.mediaUrl!),
                    ),
                    guardKey: 'salon-photo-${message.id}',
                  ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: image,
          ),
        ),
        _caption(message),
      ],
    );
  }

  Widget _videoContent(SalonMessage message) {
    final seconds = (message.durationMs / 1000).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: message.mediaUrl == null && message.localMediaPath == null
              ? null
              : () => safePush(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _SalonVideoPage(
                        url: message.mediaUrl,
                        localPath: message.localMediaPath,
                      ),
                    ),
                    guardKey: 'salon-video-${message.id}',
                  ),
          child: Container(
            width: 240,
            height: 170,
            decoration: BoxDecoration(
              color: const Color(0xFF101014),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const CircleAvatar(
                  radius: 27,
                  backgroundColor: salonBlue,
                  child: Icon(Icons.play_arrow_rounded,
                      color: Colors.white, size: 30),
                ),
                Positioned(
                  right: 10,
                  bottom: 8,
                  child: Text('0:${seconds.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 12.5)),
                ),
              ],
            ),
          ),
        ),
        _caption(message),
      ],
    );
  }

  Widget _voiceContent(SalonMessage message, bool mine) {
    return ValueListenableBuilder<VoicePlaybackState>(
      valueListenable: VoicePlayerService.instance.state,
      builder: (context, state, _) {
        final isThis = state.messageId == message.id;
        final playing = isThis && state.playing;
        final progress = isThis ? state.progress.clamp(0.0, 1.0) : 0.0;
        final seconds = (message.durationMs / 1000).round();
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: () => VoicePlayerService.instance.toggle(
                messageId: message.id,
                url: message.mediaUrl,
                localPath: message.localMediaPath,
                durationMs: message.durationMs,
                label: _labelOf(message.senderId),
                photoUrl: _photoOf(message.senderId),
              ),
              child: CircleAvatar(
                radius: 21,
                backgroundColor: mine ? Colors.white : salonBlue,
                child: Icon(
                  state.loading && isThis
                      ? Icons.hourglass_top_rounded
                      : playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                  color: mine ? salonBlue : Colors.white,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 130,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(999),
                    backgroundColor: Colors.white24,
                    valueColor:
                        const AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _contactContent(SalonMessage message) {
    final card = decodeContactCard(message.body);
    final name = card?.name ?? salonT('salonPreviewContact');
    final phone = card?.phone ?? '';
    return GestureDetector(
      onTap: card?.profileId == null
          ? null
          : () => _showMemberProfile(
                card!.profileId!,
                fallbackName: card.name,
                fallbackPhone: card.phone,
                fallbackPhoto: message.mediaUrl,
              ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KenAvatar(radius: 22, photoUrl: message.mediaUrl, dark: true),
          const SizedBox(width: 11),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w700)),
                if (phone.isNotEmpty)
                  Text(phone,
                      style:
                          const TextStyle(color: Colors.white60, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _documentContent(SalonMessage message) {
    final sizeKb = (message.durationMs / 1024).round();
    return GestureDetector(
      onTap: () async {
        final url = await R2MediaService.instance.resolve(message.mediaUrl);
        if (url == null || !mounted) return;
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      },
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircleAvatar(
            radius: 21,
            backgroundColor: Color(0xFFF59E0B),
            child:
                Icon(Icons.description_rounded, color: Colors.white, size: 21),
          ),
          const SizedBox(width: 11),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(message.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: Colors.white, fontWeight: FontWeight.w600)),
                if (sizeKb > 0)
                  Text('$sizeKb Ko',
                      style: const TextStyle(
                          color: Colors.white60, fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Enfo salon an: foto/non (admin), manm yo, ajoute/retire
/// (admin, 20 max), Muet, Kite.
class SalonInfoPage extends StatefulWidget {
  const SalonInfoPage({super.key, required this.salon, required this.members});
  final Salon salon;
  final List<SalonMember> members;

  @override
  State<SalonInfoPage> createState() => _SalonInfoPageState();
}

class _SalonInfoPageState extends State<SalonInfoPage> {
  late Salon _salon;
  List<SalonMember> _members = const [];
  bool _busy = false;

  bool get _iAmAdmin => _salon.iAmAdmin;
  String? get _myId => SalonService.instance.myId;

  @override
  void initState() {
    super.initState();
    _salon = widget.salon;
    _members = widget.members;
    _reloadMembers();
  }

  Future<void> _reloadMembers() async {
    try {
      final members = await SalonService.instance.members(_salon.id);
      if (!mounted) return;
      setState(() => _members = members);
    } catch (_) {}
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _salon.name);
    final name = await safeShowDialog<String>(
      context: context,
      guardKey: 'salon-edit-name',
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(salonT('salonEditName'),
            style: const TextStyle(color: Colors.white)),
        content: TextField(
          controller: controller,
          maxLength: SalonLogic.maxName,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: salonT('salonNameHint'),
            hintStyle: const TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(salonT('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text),
            child: Text(salonT('save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || SalonLogic.cleanName(name).isEmpty || !mounted) {
      return;
    }
    setState(() => _busy = true);
    try {
      await SalonService.instance.updateSalon(_salon.id, name: name);
      if (!mounted) return;
      setState(
          () => _salon = _salon.copyWith(name: SalonLogic.cleanName(name)));
    } on SalonException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 82,
      maxWidth: 800,
    );
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await SalonService.instance.updateSalon(
        _salon.id,
        photoBytes: await picked.readAsBytes(),
        photoExtension: picked.path.split('.').last.toLowerCase(),
      );
      final salons = await SalonService.instance.mySalons();
      if (!mounted) return;
      for (final s in salons) {
        if (s.id == _salon.id) setState(() => _salon = s);
      }
    } catch (_) {
      if (mounted) salonSnack(context, salonT('salonPhotoFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addMembers() async {
    if (_members.length >= SalonLogic.maxTextMembers) {
      salonSnack(context, salonT('salonFull'));
      return;
    }
    final friends = await SalonService.instance.loadFriends();
    if (!mounted) return;
    var selected = <String>{};
    final maxAdd = SalonLogic.maxTextMembers - _members.length;
    final confirmed = await safeShowModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _bg,
      guardKey: 'salon-add-members',
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.82,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 4),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      _fmt('salonAddMembersCount', {
                        'count': '${selected.length}',
                        'max': '$maxAdd',
                      }),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                Expanded(
                  child: SalonFriendPicker(
                    friends: friends,
                    selected: selected,
                    maxSelected: maxAdd,
                    excludedIds: {for (final m in _members) m.userId},
                    onChanged: (next) => setSheetState(() => selected = next),
                  ),
                ),
                Padding(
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
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: selected.isEmpty
                          ? null
                          : () => Navigator.of(sheetContext).pop(true),
                      child: Text(salonT('salonAdd')),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true || selected.isEmpty || !mounted) return;
    setState(() => _busy = true);
    try {
      for (final id in selected) {
        await SalonService.instance.addMember(_salon.id, id);
      }
      await _reloadMembers();
    } on SalonException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _removeMember(SalonMember member) async {
    final ok = await safeShowDialog<bool>(
      context: context,
      guardKey: 'salon-remove-member',
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(salonT('salonRemoveTitle'),
            style: const TextStyle(color: Colors.white)),
        content: Text(
          _fmt('salonRemoveText', {'name': member.label}),
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(salonT('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(salonT('salonRemove'),
                style: const TextStyle(color: KenDesign.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SalonService.instance.removeMember(_salon.id, member.userId);
      await _reloadMembers();
    } on SalonException catch (e) {
      if (mounted) salonSnack(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _leave() async {
    final ok = await safeShowDialog<bool>(
      context: context,
      guardKey: 'salon-leave',
      builder: (ctx) => AlertDialog(
        backgroundColor: _card,
        title: Text(salonT('salonLeaveTitle'),
            style: const TextStyle(color: Colors.white)),
        content: Text(salonT('salonLeaveText'),
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(salonT('cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(salonT('salonLeave'),
                style: const TextStyle(color: KenDesign.danger)),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await SalonService.instance.leaveSalon(_salon.id);
      if (!mounted) return;
      Navigator.of(context).pop('left');
    } on SalonException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        salonSnack(context, e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(salonT('salonInfo'),
            style: KenDesign.title(size: 20, color: Colors.white)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          Center(
            child: GestureDetector(
              onTap: _iAmAdmin && !_busy ? _editPhoto : null,
              child: Stack(
                children: [
                  salonPhotoAvatar(_salon.photoUrl, 44),
                  if (_iAmAdmin)
                    const Positioned(
                      right: 0,
                      bottom: 0,
                      child: CircleAvatar(
                        radius: 14,
                        backgroundColor: salonBlue,
                        child: Icon(Icons.camera_alt_rounded,
                            size: 15, color: Colors.white),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(_salon.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: KenDesign.title(size: 22, color: Colors.white)),
                ),
                if (_iAmAdmin)
                  IconButton(
                    onPressed: _busy ? null : _editName,
                    icon: const Icon(Icons.edit_rounded,
                        color: Colors.white54, size: 20),
                  ),
              ],
            ),
          ),
          Center(
            child: Text(
              _fmt('salonMembersOfMax', {
                'count': '${_members.length}',
              }),
              style: const TextStyle(color: Colors.white54),
            ),
          ),
          const SizedBox(height: 22),
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: SwitchListTile(
              value: _salon.muted,
              onChanged: (v) async {
                setState(() => _salon = _salon.copyWith(muted: v));
                try {
                  await SalonService.instance.setMuted(_salon.id, v);
                } catch (_) {
                  if (mounted) {
                    setState(() => _salon = _salon.copyWith(muted: !v));
                  }
                }
              },
              activeThumbColor: salonBlue,
              secondary: Icon(
                _salon.muted
                    ? Icons.notifications_off_rounded
                    : Icons.notifications_none_rounded,
                color: Colors.white,
              ),
              title: Text(salonT('salonMute'),
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w600)),
              subtitle: Text(salonT('salonMuteSub'),
                  style: const TextStyle(color: Colors.white54)),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(salonT('salonMembers'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
              ),
              if (_iAmAdmin)
                TextButton.icon(
                  onPressed: _busy ? null : _addMembers,
                  icon: const Icon(Icons.person_add_rounded, size: 19),
                  label: Text(salonT('salonAdd')),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                for (final member in _members)
                  ListTile(
                    onTap: member.userId == _myId
                        ? null
                        : () => showSalonMemberSheet(
                              context,
                              salonId: _salon.id,
                              userId: member.userId,
                              label: member.salonLabel.isEmpty
                                  ? salonT('salonMember')
                                  : member.salonLabel,
                              privateLabel: member.label.isEmpty
                                  ? member.salonLabel
                                  : member.label,
                              phone: member.phone,
                              photoUrl: member.photoUrl,
                              isAdmin: member.isAdmin,
                              // Retire nan mini-fèy la: kreyatè a sèlman.
                              canRemove: _salon.createdBy == _myId,
                              onRemove: () => _removeMember(member),
                            ),
                    leading: KenAvatar(
                        radius: 21, photoUrl: member.photoUrl, dark: true),
                    title: Text(
                      member.userId == _myId
                          ? salonT('salonYou')
                          : (member.salonLabel.isEmpty
                              ? salonT('salonMember')
                              : member.salonLabel),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: member.userId == _myId
                            ? Colors.white
                            : salonNameColor(member.userId),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: member.phone.isEmpty ||
                            member.phone == member.salonLabel
                        ? null
                        : Text(member.phone,
                            style: const TextStyle(color: Colors.white54)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (member.isAdmin)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: salonBlue.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(salonT('salonAdmin'),
                                style: const TextStyle(
                                    color: Color(0xFF7DA7FF),
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700)),
                          ),
                        if (_iAmAdmin && member.userId != _myId)
                          IconButton(
                            tooltip: salonT('salonRemove'),
                            onPressed:
                                _busy ? null : () => _removeMember(member),
                            icon: const Icon(Icons.person_remove_rounded,
                                color: KenDesign.danger, size: 21),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 52,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: KenDesign.danger,
                side: const BorderSide(color: KenDesign.danger, width: 1.4),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: _busy ? null : _leave,
              icon: const Icon(Icons.logout_rounded),
              label: Text(salonT('salonLeave'),
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
    );
  }
}

class _SalonPhotoPage extends StatelessWidget {
  const _SalonPhotoPage({required this.url});
  final String url;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: InteractiveViewer(
          child: CachedNetImage(url: url, fit: BoxFit.contain),
        ),
      ),
    );
  }
}

class _SalonVideoPage extends StatefulWidget {
  const _SalonVideoPage({this.url, this.localPath});
  final String? url;
  final String? localPath;

  @override
  State<_SalonVideoPage> createState() => _SalonVideoPageState();
}

class _SalonVideoPageState extends State<_SalonVideoPage> {
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final local = widget.localPath;
      VideoPlayerController controller;
      if (local != null && File(local).existsSync()) {
        controller = VideoPlayerController.file(File(local));
      } else {
        final resolved = await R2MediaService.instance.resolve(widget.url);
        if (resolved == null) throw StateError('no url');
        controller = VideoPlayerController.networkUrl(Uri.parse(resolved));
      }
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      await controller.play();
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: _failed
            ? Text(salonT('error'),
                style: const TextStyle(color: Colors.white70))
            : controller == null
                ? const CircularProgressIndicator(color: Colors.white)
                : GestureDetector(
                    onTap: () {
                      setState(() {
                        if (controller.value.isPlaying) {
                          controller.pause();
                        } else {
                          controller.play();
                        }
                      });
                    },
                    child: AspectRatio(
                      aspectRatio: controller.value.aspectRatio == 0
                          ? 16 / 9
                          : controller.value.aspectRatio,
                      child: VideoPlayer(controller),
                    ),
                  ),
      ),
    );
  }
}
