import 'dart:async';

import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'auth_service.dart';
import 'country_picker.dart';

/// New Chat + New Contact: lis zanmi pwofesyonèl, rechèch, konpoze nimewo.
/// Tout sou sèvè Supabase la: 0 local, 0 demo.

class _Palette {
  const _Palette(this.dark);
  final bool dark;
  Color get bg => dark ? const Color(0xFF0B0B0D) : Colors.white;
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get card => dark ? const Color(0xFF17171B) : const Color(0xFFF6F6F8);
  Color get field => dark ? const Color(0xFF1C1C20) : const Color(0xFFF1F1F4);
}

void _soon(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(AppSettings.instance.t('soon'))),
  );
}

/// Foto an sèk ki pa flache: imaj la rete nan kach memwa a epi
/// li parèt touswit, san lèt la parèt anvan l.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.radius,
    this.photoUrl,
  });

  final String name;
  final double radius;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: const Color(0xFF8B7CF0),
      child: photoUrl != null
          ? ClipOval(
              child: Image.network(
                photoUrl!,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => Text(
                  (name.trim().isEmpty ? 'K' : name.trim())
                      .characters
                      .first
                      .toUpperCase(),
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: radius * 0.72,
                  ),
                ),
              ),
            )
          : Text(
              (name.trim().isEmpty ? 'K' : name.trim())
                  .characters
                  .first
                  .toUpperCase(),
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: radius * 0.72,
              ),
            ),
    );
  }
}

/// Yon moun nan lis la: foto an sèk, non, nimewo, ikon mesaj + apèl.
class PersonTile extends StatelessWidget {
  const PersonTile({
    super.key,
    required this.dark,
    required this.name,
    required this.phone,
    this.photoUrl,
  });

  final bool dark;
  final String name;
  final String phone;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          PersonAvatar(name: name, radius: 27, photoUrl: photoUrl),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w700,
                    color: p.fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(phone, style: TextStyle(fontSize: 14, color: p.sub)),
              ],
            ),
          ),
          _RoundIcon(
            dark: dark,
            icon: Icons.chat_bubble_rounded,
            tooltip: t('message'),
            onTap: () => _soon(context),
          ),
          const SizedBox(width: 8),
          _RoundIcon(
            dark: dark,
            icon: Icons.call_rounded,
            tooltip: t('call'),
            onTap: () => _soon(context),
          ),
        ],
      ),
    );
  }
}

class _RoundIcon extends StatelessWidget {
  const _RoundIcon({
    required this.dark,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Material(
      color: dark ? const Color(0xFF232329) : Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Icon(icon, size: 20, color: p.fg),
        constraints: const BoxConstraints.tightFor(width: 42, height: 42),
        padding: EdgeInsets.zero,
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.dark, required this.text});
  final bool dark;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 12),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w800,
          color: _Palette(dark).sub,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

/// New Chat: lis zanmi yo, rechèch anndan chan an, konpoze nimewo
/// epi moun ki nimewo yo kòmanse konsa parèt (vrè nimewo yo).
class NewChatPage extends StatefulWidget {
  const NewChatPage({super.key, required this.dark});
  final bool dark;

  @override
  State<NewChatPage> createState() => _NewChatPageState();
}

class _NewChatPageState extends State<NewChatPage> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _serverResults = const [];
  bool _searching = false;
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _query = value.trim());
    _debounce?.cancel();
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 3) {
      setState(() => _serverResults = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _searching = true);
      try {
        final results =
            await AuthService.instance.searchProfilesByPrefix(value);
        if (mounted) setState(() => _serverResults = results);
      } catch (_) {
        if (mounted) setState(() => _serverResults = const []);
      } finally {
        if (mounted) setState(() => _searching = false);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    final q = _query.toLowerCase();
    final digits = _query.replaceAll(RegExp(r'[^0-9]'), '');
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.fg,
        title: Text(
          t('newChat'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
        actions: [
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NewContactPage(dark: widget.dark),
              ),
            ),
            tooltip: t('newContact'),
            icon: Icon(Icons.person_add_alt_1_rounded, color: p.fg),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
            child: TextField(
              controller: _search,
              onChanged: _onChanged,
              keyboardType: TextInputType.text,
              style: TextStyle(color: p.fg, fontSize: 16),
              decoration: InputDecoration(
                hintText: t('searchHint'),
                hintStyle: TextStyle(color: p.sub, fontSize: 15),
                prefixIcon: Icon(Icons.search_rounded, color: p.sub),
                suffixIcon: _searching
                    ? const Padding(
                        padding: EdgeInsets.all(14),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    : null,
                filled: true,
                fillColor: p.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
              ),
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: AuthService.instance.contactsStream(),
              builder: (context, snapshot) {
                final contacts = snapshot.data ?? const [];
                final filtered = q.isEmpty
                    ? contacts
                    : contacts.where((c) {
                        final name =
                            (c['contact_name'] as String? ?? '').toLowerCase();
                        final phone = c['contact_phone'] as String? ?? '';
                        return name.contains(q) ||
                            (digits.isNotEmpty &&
                                phone.replaceAll('+', '').contains(digits));
                      }).toList();
                final contactPhones =
                    contacts.map((c) => c['contact_phone']).toSet();
                final serverOnly = _serverResults
                    .where((r) => !contactPhones.contains(r['phone']))
                    .toList();
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
                  children: [
                    _SectionTitle(dark: widget.dark, text: t('myContacts')),
                    if (snapshot.connectionState == ConnectionState.waiting &&
                        contacts.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 26),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (filtered.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          q.isEmpty ? t('noContacts') : t('noResults'),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 15, color: p.sub),
                        ),
                      )
                    else
                      for (final c in filtered)
                        PersonTile(
                          dark: widget.dark,
                          name: (c['contact_name'] as String?) ?? '',
                          phone: (c['contact_phone'] as String?) ?? '',
                          photoUrl: c['photo_url'] as String?,
                        ),
                    if (serverOnly.isNotEmpty) ...[
                      _SectionTitle(dark: widget.dark, text: t('results')),
                      for (final r in serverOnly)
                        PersonTile(
                          dark: widget.dark,
                          name: (r['display_name'] as String?) ?? '',
                          phone: (r['phone'] as String?) ?? '',
                          photoUrl: r['photo_url'] as String?,
                        ),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// New Contact: ekri non + nimewo, sove sou sèvè a, apre ikon mesaj + apèl.
class NewContactPage extends StatefulWidget {
  const NewContactPage({super.key, required this.dark});
  final bool dark;

  @override
  State<NewContactPage> createState() => _NewContactPageState();
}

class _NewContactPageState extends State<NewContactPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Country _country = kCountries.first;
  bool _saving = false;
  Map<String, dynamic>? _saved;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final t = AppSettings.instance.t;
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_name.text.trim().isEmpty || digits.length < 6) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('fillFields'))));
      return;
    }
    setState(() => _saving = true);
    try {
      final full = fullPhoneNumber(_country, _phone.text);
      await AuthService.instance.saveContact(name: _name.text, phone: full);
      String? photo;
      try {
        final profile = await AuthService.instance.findProfileByPhone(full);
        photo = profile?['photo_url'] as String?;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _saved = {
          'name': _name.text.trim(),
          'phone': full,
          'photo_url': photo,
        };
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('contactSaved'))));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  InputDecoration _decoration(_Palette p, String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: p.sub),
      prefixIcon: Icon(icon, color: p.sub),
      filled: true,
      fillColor: p.field,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.fg,
        title: Text(
          t('newContact'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 10, 22, 28),
        children: [
          Center(
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: p.field,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.person_rounded, size: 48, color: p.sub),
            ),
          ),
          const SizedBox(height: 26),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.words,
            style: TextStyle(color: p.fg, fontSize: 16.5),
            decoration: _decoration(p, t('name'), Icons.person_outline),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              CountryCodeButton(
                country: _country,
                onChanged: (c) => setState(() => _country = c),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(color: p.fg, fontSize: 16.5),
                  decoration: _decoration(p, t('phone'), Icons.phone_outlined),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          SizedBox(
            height: 56,
            child: FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      t('save'),
                      style: const TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
          if (_saved != null) ...[
            const SizedBox(height: 30),
            _SectionTitle(dark: widget.dark, text: t('contactSaved')),
            PersonTile(
              dark: widget.dark,
              name: _saved!['name'] as String,
              phone: _saved!['phone'] as String,
              photoUrl: _saved!['photo_url'] as String?,
            ),
          ],
        ],
      ),
    );
  }
}
