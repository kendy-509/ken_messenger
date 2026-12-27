import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'ken_avatar.dart';
import 'salon_service.dart';
import 'ui_polish.dart';

/// Chwa zanmi pou salon yo (vokal 1–9, tèks 1–19, ajoute manm):
/// ba rechèch, KenAvatar silwèt (pa janm lèt), sèk ble
/// seleksyone a. Tèm nwa futurist menm jan ak voice_room_page.
const Color salonBg = Color(0xFF0B0B0D);
const Color salonCard = Color(0xFF17171B);
const Color salonBlue = Color(0xFF2563EB);

String salonT(String key) => AppSettings.instance.t(key);

void salonSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
  );
}

class SalonFriendPicker extends StatefulWidget {
  const SalonFriendPicker({
    super.key,
    required this.friends,
    required this.selected,
    required this.maxSelected,
    required this.onChanged,
    this.excludedIds = const {},
    this.loading = false,
    this.errorText,
    this.onRetry,
  });

  final List<SalonFriend> friends;
  final Set<String> selected;
  final int maxSelected;
  final ValueChanged<Set<String>> onChanged;

  /// Moun ki deja manm (pa parèt nan lis la).
  final Set<String> excludedIds;
  final bool loading;
  final String? errorText;
  final VoidCallback? onRetry;

  @override
  State<SalonFriendPicker> createState() => _SalonFriendPickerState();
}

class _SalonFriendPickerState extends State<SalonFriendPicker> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<SalonFriend> get _visible {
    final q = _query.trim().toLowerCase();
    return [
      for (final f in widget.friends)
        if (!widget.excludedIds.contains(f.id) &&
            (q.isEmpty ||
                f.name.toLowerCase().contains(q) ||
                f.phone.toLowerCase().contains(q)))
          f,
    ];
  }

  void _toggle(SalonFriend friend) {
    final next = {...widget.selected};
    if (next.contains(friend.id)) {
      next.remove(friend.id);
    } else {
      if (next.length >= widget.maxSelected) return;
      next.add(friend.id);
    }
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            style: const TextStyle(
                fontFamily: KenDesign.sans, color: Colors.white),
            decoration: InputDecoration(
              hintText: salonT('salonSearchFriends'),
              hintStyle: const TextStyle(color: Colors.white38),
              prefixIcon: const Icon(Icons.search_rounded,
                  color: Colors.white38, size: 21),
              filled: true,
              fillColor: salonCard,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
        ),
        Expanded(
          child: widget.loading
              ? const Center(
                  child: CircularProgressIndicator(color: KenDesign.accent))
              : visible.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.errorText ??
                                  (_query.trim().isNotEmpty
                                      ? salonT('noResults')
                                      : salonT('salonNoFriends')),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            if (widget.errorText != null &&
                                widget.onRetry != null) ...[
                              const SizedBox(height: 16),
                              OutlinedButton(
                                onPressed: widget.onRetry,
                                child: Text(salonT('retry')),
                              ),
                            ],
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, i) {
                        final friend = visible[i];
                        final chosen = widget.selected.contains(friend.id);
                        final full = !chosen &&
                            widget.selected.length >= widget.maxSelected;
                        return ListTile(
                          enabled: !full,
                          leading: KenAvatar(
                            radius: 22,
                            photoUrl: friend.photoUrl,
                            dark: true,
                          ),
                          title: Text(
                            friend.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: KenDesign.sans,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: friend.name == friend.phone
                              ? null
                              : Text(
                                  friend.phone,
                                  style: const TextStyle(color: Colors.white54),
                                ),
                          trailing: AnimatedContainer(
                            duration: kenMotionDuration(context, 180),
                            curve: Curves.easeOutBack,
                            width: 27,
                            height: 27,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: chosen ? salonBlue : Colors.transparent,
                              border: Border.all(
                                color: chosen ? salonBlue : Colors.white38,
                                width: 1.8,
                              ),
                            ),
                            child: chosen
                                ? const Icon(Icons.check_rounded,
                                    size: 17, color: Colors.white)
                                : null,
                          ),
                          onTap: full ? null : () => _toggle(friend),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
