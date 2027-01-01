import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'home_badge_logic.dart';
import 'nav.dart';
import 'salon_friend_picker.dart';
import 'salon_service.dart';
import 'salon_text_page.dart';
import 'ui_polish.dart';
import 'voice_room_page.dart';

/// Salons (Pati B): tit « Salons », 2 onglet Vokal | Tèks ak
/// endikatè k ap glise ak resò (spring), tèm nwa futurist menm
/// jan ak voice_room_page. Badj onglet yo: kontè salon tèks
/// poko li + pwen vèt si yon salon vokal aktif.
class SalonsPage extends StatefulWidget {
  const SalonsPage({super.key, this.initialTab = 0});

  /// 0 = Vokal, 1 = Tèks.
  final int initialTab;

  @override
  State<SalonsPage> createState() => _SalonsPageState();
}

class _SalonsPageState extends State<SalonsPage> {
  late int _tab;
  late final PageController _pageController;
  final GlobalKey<VoiceRoomsListState> _vocalKey = GlobalKey();
  final GlobalKey<_SalonTextListState> _textKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 1);
    _pageController = PageController(initialPage: _tab);
    unawaited(SalonService.instance.refresh());
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _selectTab(int tab) async {
    if (tab == _tab) return;
    setState(() => _tab = tab);
    final duration = kenMotionDuration(context, 420);
    if (duration == Duration.zero) {
      // Rezo fèb / animasyon koupe: sote dirèkteman, sinon
      // animateToPage(0) ka kite PageView a sou ansyen paj la
      // pandan onglet la deja montre nouvo a (bug Texte/vocal).
      _pageController.jumpToPage(tab);
      return;
    }
    await _pageController.animateToPage(
      tab,
      duration: duration,
      curve: Curves.easeOutCubic,
    );
    // Si animasyon an te koupe an wout, fòse paj la swiv onglet la.
    if (mounted &&
        _pageController.hasClients &&
        _pageController.page?.round() != _tab) {
      _pageController.jumpToPage(_tab);
    }
  }

  Future<void> _create() async {
    if (_tab == 0) {
      if (await createVoiceRoomFlow(context)) {
        await _vocalKey.currentState?.reload();
        unawaited(SalonService.instance.refresh());
      }
    } else {
      final salon = await safePush<Salon>(
        context,
        MaterialPageRoute(builder: (_) => const CreateSalonTextPage()),
        guardKey: 'create-salon-text',
      );
      if (salon == null || !mounted) return;
      await _textKey.currentState?.reload();
      if (!mounted) return;
      await safePush(
        context,
        MaterialPageRoute(builder: (_) => SalonTextPage(salon: salon)),
        guardKey: 'salon-text-${salon.id}',
      );
      await _textKey.currentState?.reload();
      unawaited(SalonService.instance.refresh());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: salonBg,
      appBar: AppBar(
        backgroundColor: salonBg,
        foregroundColor: Colors.white,
        title: Text(salonT('salonsTitle'),
            style: KenDesign.title(size: 22, color: Colors.white)),
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: KenDesign.accent,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add),
        label:
            Text(_tab == 0 ? salonT('salonCreate') : salonT('salonCreateText')),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
            child: _SalonTabs(
              tab: _tab,
              onSelect: _selectTab,
            ),
          ),
          Expanded(
            child: PageView(
              controller: _pageController,
              onPageChanged: (page) {
                if (page != _tab) setState(() => _tab = page);
              },
              children: [
                VoiceRoomsList(key: _vocalKey),
                _SalonTextList(key: _textKey),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Onglet Vokal | Tèks: endikatè a glise ak yon resò
/// (elasticOut) anba onglet chwazi a.
class _SalonTabs extends StatelessWidget {
  const _SalonTabs({required this.tab, required this.onSelect});
  final int tab;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: salonCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final half = constraints.maxWidth / 2;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: kenMotionDuration(context, 520),
                curve: Curves.elasticOut,
                left: tab == 0 ? 4 : half,
                top: 4,
                bottom: 4,
                width: half - 4,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: KenDesign.accentGradient,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: KenDesign.accent.withValues(alpha: 0.4),
                        blurRadius: 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  Expanded(child: _tabButton(context, 0)),
                  Expanded(child: _tabButton(context, 1)),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _tabButton(BuildContext context, int index) {
    final selected = tab == index;
    final label = index == 0 ? salonT('salonTabVocal') : salonT('salonTabText');
    final icon = index == 0 ? Icons.headset_mic_rounded : Icons.forum_rounded;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => onSelect(index),
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon,
                size: 20, color: selected ? Colors.white : Colors.white54),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontFamily: KenDesign.sans,
                color: selected ? Colors.white : Colors.white54,
                fontSize: 15.5,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
            const SizedBox(width: 7),
            if (index == 0)
              ValueListenableBuilder<bool>(
                valueListenable: SalonService.instance.vocalActive,
                builder: (context, active, _) => active
                    ? Container(
                        width: 9,
                        height: 9,
                        decoration: const BoxDecoration(
                          color: KenDesign.callGreen,
                          shape: BoxShape.circle,
                        ),
                      )
                    : const SizedBox(width: 9),
              )
            else
              ValueListenableBuilder<int>(
                valueListenable: SalonService.instance.textUnreadMessages,
                builder: (context, count, _) => badgeLabel(count) != null
                    ? Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: selected ? Colors.white : KenDesign.accent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          badgeLabel(count)!,
                          style: TextStyle(
                            color: selected ? KenDesign.accent : Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      )
                    : const SizedBox(width: 9),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lis salon tèks yo (onglet Tèks).
class _SalonTextList extends StatefulWidget {
  const _SalonTextList({super.key});

  @override
  State<_SalonTextList> createState() => _SalonTextListState();
}

class _SalonTextListState extends State<_SalonTextList> {
  List<Salon> _salons = const [];
  bool _loading = true;
  String? _error;

  /// True depi yon kach (oswa yon repons sèvè) deja montre:
  /// yon echèk rezo apre sa pa ranplase lis la ak yon erè.
  bool _hasCache = false;
  bool _networkLoaded = false;
  RealtimeChannel? _channel;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    unawaited(_loadCacheFirst());
    _channel = SalonService.instance.watchMySalons(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 400), _load);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    unawaited(SalonService.instance.unwatch(_channel));
    super.dispose();
  }

  Future<void> reload() => _load();

  /// Cache-first: si kach la egziste, lis la parèt touswit
  /// san spinner; rezo a rafrechi an background epi li
  /// ranplase l lè l rive. San kach, spinner a rete jan l te
  /// ye a jous premye repons lan.
  Future<void> _loadCacheFirst() async {
    final cached = await SalonService.instance.cachedSalons();
    if (!mounted) return;
    if (cached != null && !_networkLoaded) {
      setState(() {
        _salons = cached;
        _loading = false;
        _error = null;
        _hasCache = true;
      });
    }
    await _load();
  }

  Future<void> _load() async {
    try {
      final salons = await SalonService.instance.mySalons();
      if (!mounted) return;
      _networkLoaded = true;
      setState(() {
        _salons = salons;
        _loading = false;
        _error = null;
        _hasCache = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        // Lis kach la rete afiche offline: erè a sèlman si
        // nou pa janm gen anyen pou montre.
        if (!_hasCache && _salons.isEmpty) {
          _error = salonT('salonTextLoadFailed');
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
    if (_error != null && _salons.isEmpty) {
      return _empty(_error!, retry: true);
    }
    if (_salons.isEmpty) return _empty(salonT('salonTextListEmpty'));
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: _salons.length,
        itemBuilder: (context, i) => _salonCard(_salons[i]),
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
            const Icon(Icons.forum_rounded, color: Colors.white38, size: 56),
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

  String _timeLabel(DateTime? at) {
    if (at == null) return '';
    final now = DateTime.now();
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    if (sameDay) {
      return '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    }
    return '${at.day.toString().padLeft(2, '0')}/${at.month.toString().padLeft(2, '0')}';
  }

  Widget _salonCard(Salon salon) {
    final unread = salon.unreadCount > 0;
    final preview = salon.lastMessageKind == null
        ? salonT('salonMembersOfMax')
            .replaceAll('{count}', '${salon.memberCount}')
        : SalonLogic.previewFor(salon.lastMessageKind, salon.lastMessageBody);
    return Card(
      color: salonCard,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await safePush(
            context,
            MaterialPageRoute(builder: (_) => SalonTextPage(salon: salon)),
            guardKey: 'salon-text-${salon.id}',
          );
          await _load();
          unawaited(SalonService.instance.refresh());
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              salonPhotoAvatar(salon.photoUrl, 26),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            salon.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style:
                                KenDesign.title(size: 17, color: Colors.white),
                          ),
                        ),
                        if (salon.muted)
                          const Padding(
                            padding: EdgeInsets.only(left: 6),
                            child: Icon(Icons.notifications_off_rounded,
                                size: 16, color: Colors.white38),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          _timeLabel(salon.lastMessageAt),
                          style: TextStyle(
                            fontFamily: KenDesign.sans,
                            fontSize: 12,
                            color:
                                unread ? KenDesign.callGreen : Colors.white38,
                            fontWeight:
                                unread ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: 13.5,
                              color: unread ? Colors.white : Colors.white54,
                              fontWeight:
                                  unread ? FontWeight.w700 : FontWeight.w500,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${salon.memberCount} / ${SalonLogic.maxTextMembers}',
                          style: const TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: 12,
                              color: Colors.white38),
                        ),
                        if (unread) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: KenDesign.callGreen,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              salon.unreadCount > 99
                                  ? '99+'
                                  : '${salon.unreadCount}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
