import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:image_picker/image_picker.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'r2_media_service.dart';
import 'chat_service.dart';
import 'ken_motion.dart';
import 'nav.dart';

/// Fonksyon « Moments » Ken Messenger (gwo travay 2026-12-31):
/// Gratter pou wè, Lèt ki Respire, Kat Pwomès, Lis a Koche Live,
/// Pin sur Photo, Moments Or, Chronologie, Anbyans 24h, Anivèsè,
/// Mood Glow, Bio/Aura/Triptyque/Badges. SQL v2 a kouri deja;
/// tout done sou sèvè a, realtime, RLS patisipan sèlman.
class KenFeatures {
  KenFeatures._();
  static final KenFeatures instance = KenFeatures._();
  SupabaseClient get _c => Supabase.instance.client;
  String? get _uid => _c.auth.currentUser?.id;

  Future<void> _sendKind(String conv, String kind, Map<String, dynamic> body,
      {String? mediaUrl}) async {
    await _c.from('messages').insert({
      'conversation_id': conv,
      'sender_id': _uid,
      'kind': kind,
      'body': jsonEncode({'v': 1, ...body}),
      if (mediaUrl != null) 'media_url': mediaUrl,
    });
  }

  Future<void> sendScratch(String conv, String text) =>
      _sendKind(conv, 'scratch', {'text': text.trim()});
  Future<void> sendScratchPhoto(String conv, String caption, List<int> bytes, String ext) async {
    final uid = _uid; if (uid == null) throw StateError('notSignedIn');
    final ref = await R2MediaService.instance.uploadBytes(kind: 'chat',
      key: 'chat/$uid/scratch-${DateTime.now().millisecondsSinceEpoch}.$ext',
      bytes: bytes, contentType: R2MediaService.contentTypeForExtension(ext), conversationId: conv);
    await _sendKind(conv, 'scratch', {'text': caption.trim()}, mediaUrl: ref);
  }
  Future<void> sendLetter(String conv, String text, {String title = '', String template = 'secret'}) =>
      _sendKind(conv, 'letter', {'text': text.trim(), 'title': title.trim(), 'template': template});

  Future<void> sendPromise(String conv, String title, String detail, {DateTime? deadline}) async {
    final row = await _c
        .from('promise_cards')
        .insert({'conversation_id': conv, 'title': title.trim(), 'detail': detail.trim(), if (deadline != null) 'deadline_at': deadline.toUtc().toIso8601String()})
        .select('id')
        .single();
    await _sendKind(conv, 'promise', {'promise_id': row['id'], 'title': title.trim()});
  }

  Future<void> sendChecklist(String conv, String title, List<String> items) async {
    final row = await _c
        .from('checklists')
        .insert({'conversation_id': conv, 'title': title.trim()})
        .select('id')
        .single();
    final id = row['id'];
    for (var i = 0; i < items.length; i++) {
      await _c.from('checklist_items').insert(
          {'checklist_id': id, 'label': items[i].trim(), 'position': i});
    }
    await _sendKind(conv, 'checklist', {'checklist_id': id, 'title': title.trim()});
  }

  Stream<Map<String, dynamic>?> promiseStream(String id) => _c
      .from('promise_cards')
      .stream(primaryKey: ['id'])
      .eq('id', id)
      .map((r) => r.isEmpty ? null : r.first);

  Future<void> setPromiseStatus(String id, String status) async {
    await _c.from('promise_cards').update({
      'status': status,
      if (status == 'accepted') 'accepted_by': _uid,
      if (status == 'accepted')
        'accepted_at': DateTime.now().toUtc().toIso8601String(),
      if (status == 'kept' || status == 'broken' || status == 'cancelled')
        'resolved_by': _uid,
      if (status == 'kept' || status == 'broken' || status == 'cancelled')
        'resolved_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', id);
  }

  Stream<List<Map<String, dynamic>>> checklistItemsStream(String id) => _c
      .from('checklist_items')
      .stream(primaryKey: ['id'])
      .eq('checklist_id', id)
      .order('position');

  Future<void> toggleChecklistItem(String itemId, bool done) async {
    await _c.from('checklist_items').update({
      'is_done': done,
      'done_by': done ? _uid : null,
      'done_at': done ? DateTime.now().toUtc().toIso8601String() : null,
    }).eq('id', itemId);
  }

  Future<void> addChecklistItem(String checklistId, String label, int pos) =>
      _c.from('checklist_items').insert(
          {'checklist_id': checklistId, 'label': label.trim(), 'position': pos});

  Stream<List<Map<String, dynamic>>> pinsStream(String messageId) => _c
      .from('photo_pins')
      .stream(primaryKey: ['id'])
      .eq('message_id', messageId);

  Future<void> addPin(String conv, String messageId, double x, double y, String note) =>
      _c.from('photo_pins').insert({
        'conversation_id': conv,
        'message_id': messageId,
        'x': x.clamp(0, 1),
        'y': y.clamp(0, 1),
        'note': note.trim(),
      });

  Future<void> deletePin(String id) =>
      _c.from('photo_pins').delete().eq('id', id);

  Stream<Set<String>> goldenStream(String conv) => _c
      .from('golden_moments')
      .stream(primaryKey: ['message_id'])
      .eq('conversation_id', conv)
      .map((rows) => rows.map((r) => r['message_id'].toString()).toSet());

  Future<void> toggleGolden(String conv, String messageId, bool on) async {
    if (on) {
      await _c.from('golden_moments').upsert(
          {'message_id': messageId, 'conversation_id': conv});
    } else {
      await _c.from('golden_moments').delete().eq('message_id', messageId);
    }
  }

  Stream<List<Map<String, dynamic>>> timelineStream(String conv) => _c
      .from('timeline_events')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conv)
      .order('event_at', ascending: false);

  Future<void> addTimelineEvent(String conv, String title, String note, {DateTime? at}) =>
      _c.from('timeline_events').insert({
        'conversation_id': conv, 'title': title.trim(), 'note': note.trim(),
        'event_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
      });

  Stream<Map<String, dynamic>?> ambianceStream(String conv) => _c
      .from('conversation_ambiance')
      .stream(primaryKey: ['conversation_id'])
      .eq('conversation_id', conv)
      .map((r) {
        if (r.isEmpty) return null;
        final exp = DateTime.tryParse(r.first['expires_at']?.toString() ?? '');
        if (exp != null && exp.isBefore(DateTime.now().toUtc())) return null;
        return r.first;
      });

  Future<void> setAmbiance(String conv, String? ambianceId) async {
    if (ambianceId == null) {
      await _c.from('conversation_ambiance').delete().eq('conversation_id', conv);
      return;
    }
    await _c.from('conversation_ambiance').upsert({
      'conversation_id': conv,
      'ambiance_id': ambianceId,
      'updated_by': _uid,
      'expires_at':
          DateTime.now().toUtc().add(const Duration(hours: 24)).toIso8601String(),
    });
  }

  Future<void> setAnniversary(String conv, DateTime date) =>
      _c.from('conversation_anniversaries').upsert({
        'conversation_id': conv,
        'anniversary_date':
            '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'set_by': _uid,
      });

  Future<void> setGlow(String glow) async {
    final uid = _uid;
    if (uid == null) return;
    await _c.from('user_vibes').update({'glow': glow}).eq('user_id', uid);
  }

  Future<void> updateProfile(Map<String, dynamic> values) async {
    final uid = _uid;
    if (uid == null) return;
    await _c.from('profiles').update(values).eq('id', uid);
  }

  Stream<List<Map<String, dynamic>>> badgesStream(String userId) => _c
      .from('user_badges')
      .stream(primaryKey: ['user_id', 'badge_id'])
      .eq('user_id', userId);
}

Map<String, dynamic> kenDecodeBody(String body) {
  try {
    final m = jsonDecode(body);
    if (m is Map) return m.cast<String, dynamic>();
  } catch (_) {}
  return {'text': body};
}

/// Aperçu lis Discussions pou nouvo kind yo (pa janm JSON brit).
String? kenKindPreview(String kind, String body) {
  final m = kenDecodeBody(body);
  switch (kind) {
    case 'scratch':
      return '✨ Gratter pou wè';
    case 'letter':
      return '💌 Lèt ki Respire';
    case 'promise':
      return '🤝 Pwomès : ${m['title'] ?? ''}';
    case 'checklist':
      return '✅ Lis : ${m['title'] ?? ''}';
  }
  return null;
}

const _cardW = 250.0;

class KenScratchCard extends StatelessWidget {
  const KenScratchCard({super.key, required this.body, required this.mine});
  final String body;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final text = kenDecodeBody(body)['text']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: ScratchReveal(
        hint: 'Gratter pou wè ✨',
        child: Container(
          width: _cardW,
          constraints: const BoxConstraints(minHeight: 110),
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
                colors: [Color(0xFF7C3AED), Color(0xFFDB2777)]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Center(
            child: Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white, fontSize: 17, fontWeight: FontWeight.w600)),
          ),
        ),
      ),
    );
  }
}

class KenLetterCard extends StatelessWidget {
  const KenLetterCard({super.key, required this.body, required this.mine});
  final String body;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body); final text = m['text']?.toString() ?? ''; final title = m['title']?.toString() ?? '';
    return BreathingLetter(
      width: _cardW,
      height: 170,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(14),
        ),
        child: SingleChildScrollView(
          child: Text(title.isEmpty ? '💌\n$text' : '💌 $title\n\n$text',
              style: const TextStyle(
                  color: Color(0xFF44403C), fontSize: 16, height: 1.45)),
        ),
      ),
    );
  }
}

class KenPromiseCard extends StatelessWidget {
  const KenPromiseCard({super.key, required this.body, required this.mine});
  final String body;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body);
    final id = m['promise_id']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: StreamBuilder<Map<String, dynamic>?>(
        stream: id.isEmpty ? null : KenFeatures.instance.promiseStream(id),
        builder: (context, snap) {
          final row = snap.data;
          final title = row?['title']?.toString() ?? m['title']?.toString() ?? 'Pwomès';
          final detail = row?['detail']?.toString() ?? '';
          final status = row?['status']?.toString() ?? 'pending';
          final kept = status == 'kept';
          const labels = {
            'pending': 'En attente',
            'accepted': 'Acceptée 🤝',
            'kept': 'Tenue ✅',
            'broken': 'Brisée 💔',
            'cancelled': 'Annulée',
          };
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFF14532D) : Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFF22C55E), width: 1.4),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('🤝 Kat Pwomès',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: mine ? Colors.white70 : Colors.black54)),
                PromiseCardCheck(
                  title: title,
                  subtitle: detail.isEmpty ? labels[status] : '$detail\n${labels[status]}',
                  checked: kept,
                  onChanged: (id.isEmpty || status == 'pending' || status == 'cancelled') ? null : (v) => KenFeatures.instance.setPromiseStatus(id, v ? 'kept' : 'accepted'),
                ),
                if (id.isNotEmpty && status != 'kept' && status != 'cancelled')
                  Wrap(spacing: 6, children: [
                    if (status == 'pending')
                      FilledButton.tonal(onPressed: () => KenFeatures.instance.setPromiseStatus(id, 'accepted'), child: const Text('Accepter 🤝')),
                    if (status == 'accepted')
                      FilledButton(onPressed: () => KenFeatures.instance.setPromiseStatus(id, 'kept'), child: const Text('Marquer tenue ✅')),
                    TextButton(onPressed: () => KenFeatures.instance.setPromiseStatus(id, 'cancelled'), child: const Text('Annuler')),
                  ]),
              ],
            ),
          );
        },
      ),
    );
  }
}

class KenChecklistCard extends StatelessWidget {
  const KenChecklistCard({super.key, required this.body, required this.mine});
  final String body;
  final bool mine;
  @override
  Widget build(BuildContext context) {
    final m = kenDecodeBody(body);
    final id = m['checklist_id']?.toString() ?? '';
    return SizedBox(
      width: _cardW,
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: id.isEmpty ? null : KenFeatures.instance.checklistItemsStream(id),
        builder: (context, snap) {
          final rows = snap.data ?? const [];
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: mine ? const Color(0xFF1E3A8A) : Colors.white,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('✅ ${m['title'] ?? 'Lis a Koche'}',
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: mine ? Colors.white : Colors.black87)),
                const SizedBox(height: 6),
                if (rows.isEmpty)
                  Text(snap.connectionState == ConnectionState.waiting ? 'Chargement…' : 'Aucun élément — ajoute le premier ✨',
                      style: TextStyle(color: mine ? Colors.white70 : Colors.black54))
                else
                  LiveChecklist(
                    items: rows
                        .map((r) => KenChecklistItem(r['label'].toString(),
                            done: r['is_done'] == true))
                        .toList(),
                    onToggle: (i, done) => KenFeatures.instance
                        .toggleChecklistItem(rows[i]['id'].toString(), done),
                  ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: id.isEmpty ? null : () async {
                      final label = await _askText(context, 'Ajouter', 'Nouvel élément', dark: Theme.of(context).brightness == Brightness.dark);
                      if (label != null && label.trim().isNotEmpty) {
                        await KenFeatures.instance
                            .addChecklistItem(id, label, rows.length);
                      }
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Ajouter'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

// ---------- Refonte UI/UX Travay C (2026-12-31) ----------
// Fèy blan awondi radius 28 an Clair, fonse pwòp an Sombre/OLED,
// tit serif, ikòn won pastel, zewo dyalòg nwa fòse an Clair.
Color _bg(bool dark) => dark ? const Color(0xFF17171B) : Colors.white;
Color _fg(bool dark) => dark ? Colors.white : const Color(0xFF111114);
Color _sub(bool dark) => dark ? Colors.white70 : const Color(0xFF5A5A63);
const _blue = Color(0xFF2563EB);
String get _lang => AppSettings.instance.language.value;
String _tr(String fr, String ht, [String? en, String? es]) => switch (_lang) {
      'ht' => ht, 'en' => en ?? fr, 'es' => es ?? fr, _ => fr };

Future<T?> _sheet<T>(BuildContext context, bool dark, WidgetBuilder builder) =>
    safeShowModalBottomSheet<T>(
      context: context, isScrollControlled: true,
      backgroundColor: _bg(dark),
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      builder: builder);

Widget _handle(bool dark) => Center(child: Container(width: 42, height: 4.5,
    margin: const EdgeInsets.only(top: 10, bottom: 14),
    decoration: BoxDecoration(color: _sub(dark).withValues(alpha: .35),
        borderRadius: BorderRadius.circular(99))));
Widget _sheetTitle(String t, bool dark, [String? sub]) => Column(
    crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(t, style: TextStyle(fontFamily: 'serif', fontSize: 21,
          fontWeight: FontWeight.w800, color: _fg(dark))),
      if (sub != null) Padding(padding: const EdgeInsets.only(top: 4),
          child: Text(sub, style: TextStyle(color: _sub(dark), fontSize: 13.5))),
      const SizedBox(height: 14)]);

InputDecoration _dec(String hint, bool dark) => InputDecoration(
    hintText: hint, hintStyle: TextStyle(color: _sub(dark)),
    filled: true, fillColor: dark ? const Color(0xFF232329) : const Color(0xFFF2F2F5),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide.none),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: _blue, width: 1.5)));

Widget _field(TextEditingController c, String hint, bool dark,
        {int maxLines = 1, int? maxLength, bool autofocus = false}) =>
    Padding(padding: const EdgeInsets.only(bottom: 12),
      child: TextField(controller: c, maxLines: maxLines, maxLength: maxLength,
        autofocus: autofocus,
        style: TextStyle(color: _fg(dark), fontSize: 15.5),
        decoration: _dec(hint, dark)));

Widget _primary(String label, VoidCallback? onTap) => SizedBox(height: 52,
    child: FilledButton(onPressed: onTap,
      style: FilledButton.styleFrom(backgroundColor: _blue,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5))));

Widget _cascade(int i, Widget child) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 260 + i * 45), curve: Curves.easeOutCubic,
    builder: (_, v, c) => Opacity(opacity: v,
        child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
    child: child);

void _snack(BuildContext context, String msg) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating));
  }
}

Future<String?> _askText(BuildContext context, String title, String hint,
    {int maxLines = 3, bool dark = false}) async {
  final ctrl = TextEditingController();
  final r = await _sheet<String>(context, dark, (ctx) => SafeArea(top: false,
    child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
        MediaQuery.viewInsetsOf(ctx).bottom + 20),
      child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _handle(dark), _sheetTitle(title, dark),
          _field(ctrl, hint, dark, maxLines: maxLines, autofocus: true),
          _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'),
              () => Navigator.pop(ctx, ctrl.text)),
        ]))));
  ctrl.dispose();
  return r;
}

/// Wheels jou + mwa (san ane), validation 30 jou / 29 fevriye.
Future<({int day, int month})?> _pickDayMonth(BuildContext context, bool dark,
    {int? day, int? month, bool allowClear = false}) {
  var d = day ?? 1, m = month ?? 1;
  const monthsFr = ['Janvier','Février','Mars','Avril','Mai','Juin','Juillet',
    'Août','Septembre','Octobre','Novembre','Décembre'];
  const monthsHt = ['Janvye','Fevriye','Mas','Avril','Me','Jen','Jiyè',
    'Out','Septanm','Oktòb','Novanm','Desanm'];
  int maxDay(int mm) => mm == 2 ? 29 : ([4,6,9,11].contains(mm) ? 30 : 31);
  return _sheet<({int day, int month})>(context, dark, (ctx) =>
    StatefulBuilder(builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark),
            _sheetTitle('🎂 ${_tr('Anniversaire', 'Anivèsè', 'Birthday', 'Cumpleaños')}', dark,
                _tr('Jour et mois seulement, sans année', 'Jou ak mwa sèlman, san ane')),
            Row(children: [
              Expanded(child: DropdownButtonFormField<int>(
                initialValue: d, dropdownColor: _bg(dark),
                style: TextStyle(color: _fg(dark)),
                decoration: _dec(_tr('Jour', 'Jou', 'Day', 'Día'), dark),
                items: [for (var i = 1; i <= maxDay(m); i++)
                  DropdownMenuItem(value: i, child: Text('$i'))],
                onChanged: (v) => setLocal(() => d = v ?? d))),
              const SizedBox(width: 12),
              Expanded(child: DropdownButtonFormField<int>(
                initialValue: m, dropdownColor: _bg(dark),
                style: TextStyle(color: _fg(dark)),
                decoration: _dec(_tr('Mois', 'Mwa', 'Month', 'Mes'), dark),
                items: [for (var i = 1; i <= 12; i++)
                  DropdownMenuItem(value: i,
                      child: Text(_lang == 'ht' ? monthsHt[i-1] : monthsFr[i-1]))],
                onChanged: (v) => setLocal(() { m = v ?? m;
                    if (d > maxDay(m)) d = maxDay(m); }))),
            ]),
            const SizedBox(height: 16),
            _primary(_tr('Enregistrer', 'Anrejistre', 'Save', 'Guardar'),
                () => Navigator.pop(ctx, (day: d, month: m))),
            if (allowClear)
              TextButton(onPressed: () => Navigator.pop(ctx, (day: 0, month: 0)),
                  child: Text(_tr('Effacer', 'Efase', 'Clear', 'Borrar'))),
          ])))));
}

/// Dat konplè wheels (échéance / souvenir), ane kounya..+5.
Future<DateTime?> _pickDateWheels(BuildContext context, bool dark, String title) {
  final now = DateTime.now();
  var d = now.day, m = now.month, y = now.year;
  int maxDay(int mm, int yy) => DateTime(yy, mm + 1, 0).day;
  return _sheet<DateTime>(context, dark, (ctx) =>
    StatefulBuilder(builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark), _sheetTitle(title, dark),
            Row(children: [
              for (final (vals, cur, set) in <(List<int>, int, void Function(int))>[
                ([for (var i = 1; i <= maxDay(m, y); i++) i], d, (v) => d = v),
                ([for (var i = 1; i <= 12; i++) i], m, (v) => m = v),
                ([for (var i = now.year - 5; i <= now.year + 5; i++) i], y, (v) => y = v),
              ]) ...[
                Expanded(child: DropdownButtonFormField<int>(
                  initialValue: cur, dropdownColor: _bg(dark),
                  style: TextStyle(color: _fg(dark)), decoration: _dec('', dark),
                  items: [for (final v in vals) DropdownMenuItem(value: v, child: Text('$v'))],
                  onChanged: (v) => setLocal(() { set(v ?? cur);
                      if (d > maxDay(m, y)) d = maxDay(m, y); }))),
                const SizedBox(width: 8),
              ],
            ]),
            const SizedBox(height: 16),
            _primary(_tr('Enregistrer', 'Anrejistre', 'Save', 'Guardar'),
                () => Navigator.pop(ctx, DateTime(y, m, d))),
          ])))));
}

Widget _tile(bool dark, int i, IconData icon, Color color, String title,
    String sub, VoidCallback onTap) => _cascade(i, ListTile(
      leading: CircleAvatar(backgroundColor: color.withValues(alpha: .16),
          child: Icon(icon, color: color)),
      title: Text(title, style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
      subtitle: Text(sub, style: TextStyle(color: _sub(dark))),
      trailing: Icon(Icons.chevron_right, color: _sub(dark)), onTap: onTap));

/// Fèy « Moments & plus » lisib + vrais formulaires A↔B.
Future<bool> showKenFeaturesSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  var sent = false;
  Future<void> run(BuildContext ctx, Future<void> Function() f) async {
    try { await f(); sent = true;
      if (ctx.mounted) Navigator.pop(ctx);
    } catch (e) { if (ctx.mounted) _snack(ctx, 'Erreur : $e'); }
  }
  await _sheet<void>(context, dark, (sheetCtx) => SafeArea(top: false,
    child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      _handle(dark),
      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Align(alignment: Alignment.centerLeft,
              child: _sheetTitle('✨ Moments & plus', dark,
                  _tr('Des moments à vivre à deux', 'Moman pou viv a de')))),
      _tile(dark, 0, Icons.auto_awesome, const Color(0xFFDB2777), 'Gratter pou wè',
          _tr('Texte ou photo secrète à gratter', 'Tèks oswa foto sekrè pou grate'),
          () async {
            final r = await _scratchForm(sheetCtx, dark);
            if (r != null && sheetCtx.mounted) {
              await run(sheetCtx, () async {
                if (r.bytes != null) {
                  await KenFeatures.instance.sendScratchPhoto(
                      conversationId, r.text, r.bytes!, r.ext);
                } else {
                  await KenFeatures.instance.sendScratch(conversationId, r.text);
                }});
            }}),
      _tile(dark, 1, Icons.mail_rounded, const Color(0xFF2563EB), 'Lèt ki Respire',
          _tr('Lettre dans une enveloppe animée', 'Lèt nan anvlòp anime'),
          () async {
            final r = await _letterForm(sheetCtx, dark);
            if (r != null && sheetCtx.mounted) {
              await run(sheetCtx, () => KenFeatures.instance.sendLetter(
                  conversationId, r.text, title: r.title, template: r.template));
            }}),
      _tile(dark, 2, Icons.handshake_rounded, const Color(0xFF22C55E), 'Kat Pwomès',
          _tr('Promesse partagée à tenir', 'Pwomès pataje pou kenbe'),
          () async {
            final r = await _promiseForm(sheetCtx, dark);
            if (r != null && sheetCtx.mounted) {
              await run(sheetCtx, () => KenFeatures.instance.sendPromise(
                  conversationId, r.title, r.detail, deadline: r.deadline));
            }}),
      _tile(dark, 3, Icons.checklist_rounded, const Color(0xFF0EA5E9),
          'Lis a Koche Live', _tr('Liste partagée en temps réel', 'Lis pataje an tan reyèl'),
          () async {
            final r = await _checklistForm(sheetCtx, dark);
            if (r != null && sheetCtx.mounted) {
              await run(sheetCtx, () => KenFeatures.instance
                  .sendChecklist(conversationId, r.title, r.items));
            }}),
      _tile(dark, 4, Icons.timeline_rounded, const Color(0xFFF59E0B), 'Chronologie',
          _tr('Vos souvenirs, événement par événement', 'Souvenir nou yo'),
          () => showKenTimelineSheet(sheetCtx, conversationId: conversationId, dark: dark)),
      _tile(dark, 5, Icons.cloud_rounded, const Color(0xFF8B7CF0), 'Anbyans 24h',
          _tr('Pluie, étoiles ou confettis pendant 24h', 'Lapli, zetwal oswa konfeti 24h'),
          () => showKenAmbianceSheet(sheetCtx, conversationId: conversationId, dark: dark)),
      _tile(dark, 6, Icons.cake_rounded, const Color(0xFFF472B6), 'Anivèsè',
          _tr('Date anniversaire de la discussion', 'Dat anivèsè diskisyon an'),
          () async {
            final r = await _pickDayMonth(sheetCtx, dark);
            if (r != null && sheetCtx.mounted) {
              await run(sheetCtx, () => KenFeatures.instance.setAnniversary(
                  conversationId, DateTime(2000, r.month, r.day)));
              if (sheetCtx.mounted) _snack(sheetCtx, '🎂 Anivèsè enregistré !');
            }}),
      _tile(dark, 7, Icons.star_rounded, const Color(0xFFF5B841), 'Moments Or',
          _tr('Appui long sur un message → Moment Or', 'Peze lontan sou mesaj → Moment Or'),
          () => _snack(sheetCtx, '⭐ Appui long sur un message, puis « Moment Or »')),
      _tile(dark, 8, Icons.pin_drop_rounded, const Color(0xFFEF4444), 'Pin sur Photo',
          _tr('Appui long sur une photo → Pin', 'Peze lontan sou foto → Pin'),
          () => _snack(sheetCtx, '📍 Appui long sur une photo, puis « Pin »')),
      const SizedBox(height: 16),
    ]))));
  return sent;
}

Future<({String text, List<int>? bytes, String ext})?> _scratchForm(
    BuildContext context, bool dark) {
  final ctrl = TextEditingController();
  List<int>? bytes; var ext = 'jpg'; var photo = false;
  return _sheet(context, dark, (ctx) => StatefulBuilder(
    builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
          MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark),
            _sheetTitle('✨ Gratter pou wè', dark,
                _tr('Aperçu avant envoi, voile à gratter chez l’autre',
                    'Aperçu anvan voye, lòt la grate l')),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, icon: const Icon(Icons.text_fields),
                    label: Text(_tr('Texte secret', 'Tèks sekrè'))),
                ButtonSegment(value: true, icon: const Icon(Icons.photo_rounded),
                    label: Text(_tr('Photo secrète', 'Foto sekrè'))),
              ],
              selected: {photo},
              onSelectionChanged: (s) => setLocal(() => photo = s.first)),
            const SizedBox(height: 14),
            if (photo) ...[
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await ImagePicker().pickImage(
                      source: ImageSource.gallery, maxWidth: 1200, imageQuality: 85);
                  if (picked == null) return;
                  bytes = await picked.readAsBytes();
                  ext = picked.path.split('.').last.toLowerCase() == 'png' ? 'png' : 'jpg';
                  setLocal(() {});
                },
                icon: const Icon(Icons.photo_library_rounded),
                label: Text(bytes == null
                    ? _tr('Choisir la photo', 'Chwazi foto a')
                    : _tr('Photo choisie ✓ — changer', 'Foto chwazi ✓ — chanje'))),
              const SizedBox(height: 12),
            ],
            _field(ctrl, photo
                ? _tr('Légende (optionnel)', 'Lejand (opsyonèl)')
                : _tr('Ton message secret…', 'Mesaj sekrè w la…'), dark, maxLines: 3),
            // Aperçu A
            ScratchReveal(hint: 'Gratter pou wè ✨',
              child: Container(width: double.infinity, height: 90,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                      colors: [Color(0xFF7C3AED), Color(0xFFDB2777)])),
                child: Center(child: Text(photo ? '🖼️' : '✨',
                    style: const TextStyle(fontSize: 28))))),
            const SizedBox(height: 14),
            _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
              if (photo && bytes == null) { _snack(ctx, 'Choisis une photo'); return; }
              if (!photo && ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx, (text: ctrl.text, bytes: photo ? bytes : null, ext: ext));
            }),
          ])))));
}

Future<({String title, String text, String template})?> _letterForm(
    BuildContext context, bool dark) {
  final title = TextEditingController(), text = TextEditingController();
  var template = 'secret';
  const models = [('anniversaire', '🎂 Anniversaire'), ('desole', '🙏 Désolé'),
    ('felicitations', '🎉 Félicitations'), ('secret', '🤫 Secret')];
  return _sheet(context, dark, (ctx) => StatefulBuilder(
    builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
          MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark), _sheetTitle('💌 Lèt ki Respire', dark),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (id, label) in models)
                ChoiceChip(label: Text(label), selected: template == id,
                    selectedColor: _blue.withValues(alpha: .18),
                    labelStyle: TextStyle(color: _fg(dark)),
                    onSelected: (_) => setLocal(() => template = id)),
            ]),
            const SizedBox(height: 14),
            _field(title, _tr('Titre', 'Tit', 'Title', 'Título'), dark),
            _field(text, _tr('Écris ta lettre…', 'Ekri lèt ou a…'), dark, maxLines: 6),
            _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
              if (text.text.trim().isEmpty) return;
              Navigator.pop(ctx, (title: title.text, text: text.text, template: template));
            }),
          ]))))));
}

Future<({String title, String detail, DateTime? deadline})?> _promiseForm(
    BuildContext context, bool dark) {
  final title = TextEditingController(), detail = TextEditingController();
  DateTime? deadline;
  return _sheet(context, dark, (ctx) => StatefulBuilder(
    builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
          MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark), _sheetTitle('🤝 Kat Pwomès', dark),
            _field(title, _tr('Titre / Promesse', 'Tit / Pwomès'), dark, autofocus: true),
            _field(detail, _tr('Détails (optionnel)', 'Detay (opsyonèl)'), dark, maxLines: 3),
            OutlinedButton.icon(
              onPressed: () async {
                final d = await _pickDateWheels(ctx, dark, '📅 Échéance');
                if (d != null) setLocal(() => deadline = d);
              },
              icon: const Icon(Icons.calendar_month_rounded),
              label: Text(deadline == null
                  ? _tr('Échéance (optionnel)', 'Dat limit (opsyonèl)')
                  : '${deadline!.day}/${deadline!.month}/${deadline!.year}')),
            const SizedBox(height: 14),
            _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
              if (title.text.trim().isEmpty) return;
              Navigator.pop(ctx, (title: title.text, detail: detail.text, deadline: deadline));
            }),
          ])))));
}

Future<({String title, List<String> items})?> _checklistForm(
    BuildContext context, bool dark) {
  final title = TextEditingController();
  final items = [TextEditingController(), TextEditingController()];
  return _sheet(context, dark, (ctx) => StatefulBuilder(
    builder: (ctx, setLocal) => SafeArea(top: false,
      child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
          MediaQuery.viewInsetsOf(ctx).bottom + 20),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark), _sheetTitle('✅ Lis a Koche Live', dark),
            _field(title, _tr('Titre', 'Tit', 'Title', 'Título'), dark, autofocus: true),
            for (var i = 0; i < items.length; i++)
              Row(children: [
                Expanded(child: _field(items[i],
                    '${_tr('Élément', 'Eleman')} ${i + 1}', dark)),
                IconButton(
                  icon: Icon(Icons.remove_circle_outline, color: _sub(dark)),
                  onPressed: items.length <= 1 ? null
                      : () => setLocal(() => items.removeAt(i).dispose())),
              ]),
            TextButton.icon(
              onPressed: () => setLocal(() => items.add(TextEditingController())),
              icon: const Icon(Icons.add), label: Text(
                  _tr('+ Ajouter un élément', '+ Ajoute yon eleman'))),
            const SizedBox(height: 8),
            _primary(_tr('Envoyer', 'Voye', 'Send', 'Enviar'), () {
              final list = items.map((c) => c.text.trim())
                  .where((t) => t.isNotEmpty).toList();
              if (title.text.trim().isEmpty || list.isEmpty) return;
              Navigator.pop(ctx, (title: title.text, items: list));
            }),
          ]))))));
}

Future<void> showKenTimelineSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  await _sheet<void>(context, dark, (sheetCtx) => SafeArea(top: false,
    child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          _handle(dark),
          Row(children: [
            Expanded(child: _sheetTitle('🕰️ Chronologie', dark)),
            IconButton(icon: const Icon(Icons.add_circle, size: 30, color: _blue),
              onPressed: () async {
                final title = TextEditingController(), note = TextEditingController();
                DateTime? at;
                final ok = await _sheet<bool>(sheetCtx, dark, (ctx) =>
                  StatefulBuilder(builder: (ctx, setLocal) => SafeArea(top: false,
                    child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
                        MediaQuery.viewInsetsOf(ctx).bottom + 20),
                      child: Column(mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          _handle(dark), _sheetTitle('✨ Nouveau souvenir', dark),
                          _field(title, 'Titre du souvenir', dark, autofocus: true),
                          _field(note, 'Note (optionnel)', dark, maxLines: 2),
                          OutlinedButton.icon(
                            onPressed: () async {
                              final d = await _pickDateWheels(ctx, dark, '📅 Date');
                              if (d != null) setLocal(() => at = d);
                            },
                            icon: const Icon(Icons.calendar_month_rounded),
                            label: Text(at == null ? 'Date (aujourd’hui)'
                                : '${at!.day}/${at!.month}/${at!.year}')),
                          const SizedBox(height: 14),
                          _primary('Ajouter', () {
                            if (title.text.trim().isEmpty) return;
                            Navigator.pop(ctx, true);
                          }),
                        ])))));
                if (ok == true) {
                  await KenFeatures.instance.addTimelineEvent(
                      conversationId, title.text, note.text, at: at);
                }
              }),
          ]),
          Flexible(child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: KenFeatures.instance.timelineStream(conversationId),
            builder: (context, snap) {
              final rows = snap.data ?? const [];
              if (rows.isEmpty) {
                return Padding(padding: const EdgeInsets.all(24),
                  child: Text('Aucun souvenir pour le moment.\nAppuie sur + pour ajouter le premier ✨',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _sub(dark))));
              }
              return ListView.builder(shrinkWrap: true, itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final d = DateTime.tryParse(r['event_at']?.toString() ?? '');
                  return ChronologyGlow(glowOnMount: i == 0,
                    child: ListTile(
                      leading: const Icon(Icons.star_rounded, color: Color(0xFFF5B841)),
                      title: Text(r['title'].toString(),
                          style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w600)),
                      subtitle: Text([
                        if (d != null) '${d.day}/${d.month}/${d.year}',
                        if ((r['note']?.toString() ?? '').isNotEmpty) r['note'].toString(),
                      ].join(' • '), style: TextStyle(color: _sub(dark))),
                    ));
                });
            })),
        ]))));
}

Future<void> showKenAmbianceSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  const options = <(String?, String, String, List<Color>)>[
    ('pluie', '🌧️ Pluie', 'Pluie douce', [Color(0xFF3B82F6), Color(0xFF1E3A8A)]),
    ('nuit_etoilee', '✨ Étoiles', 'Nuit étoilée', [Color(0xFF312E81), Color(0xFF0F172A)]),
    ('fete', '🎉 Confettis', 'Fête', [Color(0xFFDB2777), Color(0xFFF59E0B)]),
    ('golden_hour', '🌅 Golden Hour', 'Lumière dorée', [Color(0xFFF59E0B), Color(0xFFDB2777)]),
    ('rose', '🌸 Rose', 'Pétales roses', [Color(0xFFF9A8D4), Color(0xFFDB2777)]),
    ('neige', '❄️ Neige', 'Neige douce', [Color(0xFFBAE6FD), Color(0xFF60A5FA)]),
    ('ocean', '🌊 Océan', 'Vagues', [Color(0xFF06B6D4), Color(0xFF1D4ED8)]),
    ('foret', '🌿 Forêt', 'Feuilles', [Color(0xFF34D399), Color(0xFF065F46)]),
    (null, '🚫 Retirer', 'Retirer l’ambiance', [Color(0xFF9CA3AF), Color(0xFF4B5563)]),
  ];
  await _sheet<void>(context, dark, (sheetCtx) => SafeArea(top: false,
    child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      _handle(dark),
      Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Align(alignment: Alignment.centerLeft,
              child: _sheetTitle('🌦️ Anbyans 24h', dark))),
      for (var i = 0; i < options.length; i++)
        _cascade(i, ListTile(
          leading: Container(width: 48, height: 48,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(14),
                gradient: LinearGradient(colors: options[i].$4)),
            child: Center(child: Text(options[i].$2.split(' ').first,
                style: const TextStyle(fontSize: 20)))),
          title: Text(options[i].$2,
              style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
          subtitle: Text(options[i].$3, style: TextStyle(color: _sub(dark))),
          onTap: () async {
            await KenFeatures.instance.setAmbiance(conversationId, options[i].$1);
            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
          })),
      const SizedBox(height: 16),
    ]))));
}

/// Overlay anbyans 24h sou diskisyon an (pa bloke touche yo).
class KenAmbianceOverlay extends StatelessWidget {
  const KenAmbianceOverlay({super.key, required this.conversationId});
  final String conversationId;
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Map<String, dynamic>?>(
      stream: KenFeatures.instance.ambianceStream(conversationId),
      builder: (context, snap) {
        final id = snap.data?['ambiance_id']?.toString();
        if (id == null) return const SizedBox.shrink();
        final ambiance = switch (id) {
          'pluie' || 'ocean' || 'neige' => KenAmbiance.pluie,
          'fete' || 'rose' => KenAmbiance.confettis,
          _ => KenAmbiance.etoiles,
        };
        return IgnorePointer(child: Ambiance24h(ambiance: ambiance));
      },
    );
  }
}

/// Pin sou foto: tape foto a pou mete pin, wè pin lòt moun yo.
Future<void> showKenPhotoPins(BuildContext context,
    {required ChatMessage message, required bool dark}) async {
  await _sheet<void>(context, dark, (sheetCtx) => SafeArea(top: false,
    child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        _handle(dark),
        _sheetTitle('📍 Pin sur Photo', dark, 'Touche la photo pour poser un pin'),
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: KenFeatures.instance.pinsStream(message.id),
          builder: (context, snap) {
            final pins = snap.data ?? const [];
            return LayoutBuilder(builder: (context, cons) {
              final w = cons.maxWidth; const h = 320.0;
              return GestureDetector(
                onTapDown: (details) async {
                  final note = await _askText(sheetCtx, '📍 Pin',
                      'Ton commentaire…', maxLines: 2, dark: dark);
                  if (note == null) return;
                  await KenFeatures.instance.addPin(message.conversationId,
                      message.id, details.localPosition.dx / w,
                      details.localPosition.dy / h, note);
                },
                child: SizedBox(width: w, height: h, child: Stack(children: [
                  Positioned.fill(child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: message.mediaUrl == null
                          ? const ColoredBox(color: Colors.black12)
                          : CachedNetImage(url: message.mediaUrl!, fit: BoxFit.cover))),
                  for (final p in pins)
                    Positioned(
                      left: ((p['x'] as num?)?.toDouble() ?? 0) * w - 22,
                      top: ((p['y'] as num?)?.toDouble() ?? 0) * h - 22,
                      child: PhotoPin(child: Text(p['note']?.toString() ?? '📍'))),
                ])));
            });
          }),
      ]))));
}

// ---------- Profil: carrousel, bio, aura, badges ----------
const kenAuraColors = <String, List<Color>>{
  'gold': [Color(0xFFF5B841), Color(0xFFF59E0B)],
  'rose': [Color(0xFFF472B6), Color(0xFFDB2777)],
  'violet': [Color(0xFF8B7CF0), Color(0xFF7C3AED)],
  'bleu': [Color(0xFF60A5FA), Color(0xFF2563EB)],
  'emeraude': [Color(0xFF34D399), Color(0xFF059669)],
  'corail': [Color(0xFFFB7185), Color(0xFFF97316)],
  'arc_en_ciel': [Color(0xFFF5B841), Color(0xFF34D399)],
};
String kenAuraLabel(String? id) => switch (id) {
      'gold' => _tr('Or', 'Lò', 'Gold', 'Oro'),
      'rose' => 'Rose', 'violet' => 'Violet',
      'bleu' => _tr('Bleu', 'Ble', 'Blue', 'Azul'),
      'emeraude' => _tr('Émeraude', 'Emwòd', 'Emerald', 'Esmeralda'),
      'corail' => _tr('Corail', 'Koray', 'Coral', 'Coral'),
      'arc_en_ciel' => _tr('Arc-en-ciel', 'Lakansyèl', 'Rainbow', 'Arcoíris'),
      _ => _tr('Choisir ton aura', 'Chwazi aura w'),
    };

class KenBioText extends StatelessWidget {
  const KenBioText({super.key, required this.bio, required this.dark});
  final String bio; final bool dark;
  @override
  Widget build(BuildContext context) {
    if (bio.trim().isEmpty) return const SizedBox.shrink();
    return BioFadeSlide(child: Text(bio, textAlign: TextAlign.center,
        style: TextStyle(color: _fg(dark), fontSize: 15.5, height: 1.35)));
  }
}

class KenPhotoCarousel extends StatefulWidget {
  const KenPhotoCarousel({super.key, required this.urls, required this.dark});
  final List<String> urls; final bool dark;
  @override
  State<KenPhotoCarousel> createState() => _KenPhotoCarouselState();
}
class _KenPhotoCarouselState extends State<KenPhotoCarousel> {
  final _ctrl = PageController();
  int _page = 0;
  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final urls = widget.urls.where((u) => u.isNotEmpty).take(3).toList();
    if (urls.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      SizedBox(height: 210, child: PageView.builder(
        controller: _ctrl, itemCount: urls.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (context, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: GestureDetector(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(backgroundColor: Colors.black,
                appBar: AppBar(backgroundColor: Colors.black,
                    foregroundColor: Colors.white),
                body: Center(child: Hero(tag: 'ken-photo-${urls[i]}',
                    child: CachedNetImage(url: urls[i], fit: BoxFit.contain)))))),
            child: Hero(tag: 'ken-photo-${urls[i]}',
              child: ClipRRect(borderRadius: BorderRadius.circular(20),
                  child: CachedNetImage(url: urls[i], fit: BoxFit.cover,
                      width: double.infinity, height: 210))))),
      )),
      if (urls.length > 1)
        Padding(padding: const EdgeInsets.only(top: 8),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 0; i < urls.length; i++)
              AnimatedContainer(duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic, margin: const EdgeInsets.symmetric(horizontal: 3),
                width: i == _page ? 18 : 7, height: 7,
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(99),
                    color: i == _page ? _blue : _sub(widget.dark).withValues(alpha: .4))),
          ])),
    ]);
  }
}

/// Seksyon « ✨ Mon univers » compacte (max 4 liy) + jesyon nan fèy.
class KenUniverseSection extends StatelessWidget {
  const KenUniverseSection({super.key, required this.dark, required this.profile});
  final bool dark;
  final Map<String, dynamic>? profile;

  @override
  Widget build(BuildContext context) {
    final bio = profile?['bio']?.toString() ?? '';
    final triptych = ((profile?['triptych_urls'] as List?) ?? const [])
        .map((e) => e.toString()).toList();
    final bDay = (profile?['birthday_day'] as num?)?.toInt();
    final bMonth = (profile?['birthday_month'] as num?)?.toInt();
    final soon = _birthdaySoon(bDay, bMonth);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
        child: Text('✨ Mon univers', style: TextStyle(fontFamily: 'serif',
            fontSize: 17, fontWeight: FontWeight.w800, color: _fg(dark)))),
      if (triptych.isNotEmpty) ...[
        KenPhotoCarousel(urls: triptych, dark: dark),
        const SizedBox(height: 12),
      ],
      Container(
        decoration: BoxDecoration(color: dark ? const Color(0xFF17171B) : Colors.white,
            borderRadius: BorderRadius.circular(24)),
        child: Material(type: MaterialType.transparency,
          child: Column(children: [
            if (bio.isNotEmpty)
              Padding(padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                  child: KenBioText(bio: bio, dark: dark)),
            ListTile(
              leading: CircleAvatar(backgroundColor: _blue.withValues(alpha: .16),
                  child: const Icon(Icons.auto_awesome_rounded, color: _blue)),
              title: Text(_tr('Gérer mon univers', 'Jere inivè m'),
                  style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
              subtitle: Text('Bio • Aura • Photos • Anivèsè',
                  style: TextStyle(color: _sub(dark))),
              trailing: Icon(Icons.chevron_right, color: _sub(dark)),
              onTap: () => _manageUniverse(context)),
            ListTile(
              leading: CircleAvatar(
                  backgroundColor: const Color(0xFFF59E0B).withValues(alpha: .16),
                  child: const Icon(Icons.emoji_events_rounded, color: Color(0xFFF59E0B))),
              title: Text('Badges',
                  style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
              subtitle: Text(_tr('Ta collection', 'Koleksyon w'),
                  style: TextStyle(color: _sub(dark))),
              trailing: Icon(Icons.chevron_right, color: _sub(dark)),
              onTap: () => _badgesSheet(context)),
            if (soon)
              ListTile(
                leading: const BirthdaySparkle(child: Text('🎂', style: TextStyle(fontSize: 22))),
                title: Text(_tr('Anniversaire bientôt !', 'Anivèsè prèt !'),
                    style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
                subtitle: Text('$bDay/$bMonth', style: TextStyle(color: _sub(dark)))),
          ]))),
    ]);
  }

  bool _birthdaySoon(int? d, int? m) {
    if (d == null || m == null) return false;
    final now = DateTime.now();
    var next = DateTime(now.year, m, d);
    if (next.isBefore(DateTime(now.year, now.month, now.day))) {
      next = DateTime(now.year + 1, m, d);
    }
    return next.difference(DateTime(now.year, now.month, now.day)).inDays <= 3;
  }

  Future<void> _manageUniverse(BuildContext context) async {
    final bio = profile?['bio']?.toString() ?? '';
    final aura = profile?['aura_id']?.toString();
    final triptych = ((profile?['triptych_urls'] as List?) ?? const [])
        .map((e) => e.toString()).toList();
    await _sheet<void>(context, dark, (ctx) => SafeArea(top: false,
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        _handle(dark),
        Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Align(alignment: Alignment.centerLeft,
                child: _sheetTitle('✨ Mon univers', dark))),
        _tile(dark, 0, Icons.edit_note_rounded, _blue, 'Bio',
            bio.isEmpty ? _tr('Ajouter une bio', 'Ajoute yon bio') : bio, () async {
              final ctrl = TextEditingController(text: bio);
              final ok = await _sheet<bool>(ctx, dark, (c2) => SafeArea(top: false,
                child: Padding(padding: EdgeInsets.fromLTRB(20, 0, 20,
                    MediaQuery.viewInsetsOf(c2).bottom + 20),
                  child: Column(mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      _handle(dark), _sheetTitle('Bio', dark, '160 caractères max'),
                      _field(ctrl, _tr('Dis quelque chose de toi…', 'Di yon bagay sou ou…'),
                          dark, maxLines: 3, maxLength: 160, autofocus: true),
                      _primary(_tr('Enregistrer', 'Anrejistre'),
                          () => Navigator.pop(c2, true)),
                    ]))));
              if (ok == true) {
                await KenFeatures.instance.updateProfile(
                    {'bio': ctrl.text.trim().isEmpty ? null : ctrl.text.trim()});
                if (ctx.mounted) Navigator.pop(ctx);
              }
            }),
        _tile(dark, 1, Icons.circle_outlined, const Color(0xFFF5B841), 'Bag Aura',
            kenAuraLabel(aura), () async {
              final choice = await _sheet<String>(ctx, dark, (c2) =>
                SafeArea(top: false, child: SingleChildScrollView(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    _handle(dark),
                    Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                        child: Align(alignment: Alignment.centerLeft,
                            child: _sheetTitle('✨ Bag Aura', dark))),
                    for (final e in kenAuraColors.entries)
                      ListTile(
                        leading: Container(width: 40, height: 40,
                          decoration: BoxDecoration(shape: BoxShape.circle,
                              gradient: LinearGradient(colors: e.value)),
                          child: aura == e.key
                              ? const Icon(Icons.check, color: Colors.white) : null),
                        title: Text(kenAuraLabel(e.key),
                            style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
                        onTap: () => Navigator.pop(c2, e.key)),
                    const SizedBox(height: 16),
                  ]))));
              if (choice != null) {
                await KenFeatures.instance.updateProfile({'aura_id': choice});
                if (ctx.mounted) Navigator.pop(ctx);
              }
            }),
        _tile(dark, 2, Icons.photo_library_rounded, const Color(0xFFDB2777),
            _tr('Photos de profil', 'Foto pwofil'), '${triptych.length}/3', () async {
              if (triptych.length >= 3) {
                // Retire dènye a pou ranplase
                await KenFeatures.instance.updateProfile(
                    {'triptych_urls': triptych.sublist(0, 2)});
                if (ctx.mounted) _snack(ctx, 'Photo retirée — ajoute-en une nouvelle');
                return;
              }
              final picked = await ImagePicker().pickImage(
                  source: ImageSource.gallery, maxWidth: 1000, imageQuality: 85);
              if (picked == null) return;
              final bytes = await picked.readAsBytes();
              final ext = picked.path.split('.').last.toLowerCase() == 'png' ? 'png' : 'jpg';
              final uid = profile?['id']?.toString() ?? 'me';
              final ref = await R2MediaService.instance.uploadBytes(kind: 'avatar',
                  key: 'avatar/$uid/triptych-${DateTime.now().millisecondsSinceEpoch}.$ext',
                  bytes: bytes,
                  contentType: R2MediaService.contentTypeForExtension(ext));
              await KenFeatures.instance
                  .updateProfile({'triptych_urls': [...triptych, ref]});
              if (ctx.mounted) Navigator.pop(ctx);
            }),
        _tile(dark, 3, Icons.cake_rounded, const Color(0xFFF472B6), 'Anivèsè',
            profile?['birthday_day'] == null
                ? _tr('Jour et mois de naissance', 'Jou ak mwa nesans')
                : '${profile?['birthday_day']}/${profile?['birthday_month']}', () async {
              final r = await _pickDayMonth(ctx, dark,
                  day: (profile?['birthday_day'] as num?)?.toInt(),
                  month: (profile?['birthday_month'] as num?)?.toInt(),
                  allowClear: true);
              if (r != null) {
                await KenFeatures.instance.updateProfile(r.day == 0
                    ? {'birthday_day': null, 'birthday_month': null}
                    : {'birthday_day': r.day, 'birthday_month': r.month});
                if (ctx.mounted) Navigator.pop(ctx);
              }
            }),
        const SizedBox(height: 16),
      ]))));
  }

  Future<void> _badgesSheet(BuildContext context) async {
    final uid = profile?['id']?.toString() ?? '';
    const catalog = <String, (String, String)>{
      'premier_moment': ('✨ Premier moment', 'Envoyer ton premier Moment'),
      'lettre': ('💌 Lettre', 'Envoyer une Lèt ki Respire'),
      'promesse': ('🤝 Promesse tenue', 'Tenir une Kat Pwomès'),
      'streak_7': ('🔥 7 jours', '7 jours de suite avec un ami'),
      'golden': ('⭐ Moment Or', 'Marquer un Moment Or'),
    };
    await _sheet<void>(context, dark, (ctx) => SafeArea(top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _handle(dark), _sheetTitle('🏆 Badges', dark),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: uid.isEmpty ? null : KenFeatures.instance.badgesStream(uid),
              builder: (context, snap) {
                final owned = (snap.data ?? const [])
                    .map((r) => r['badge_id'].toString()).toSet();
                return Column(children: [
                  for (final e in catalog.entries)
                    ListTile(
                      leading: CircleAvatar(
                          backgroundColor: (owned.contains(e.key)
                                  ? const Color(0xFFF59E0B) : _sub(dark))
                              .withValues(alpha: .18),
                          child: Text(e.value.$1.split(' ').first)),
                      title: Text(e.value.$1,
                          style: TextStyle(color: _fg(dark), fontWeight: FontWeight.w700)),
                      subtitle: Text(e.value.$2, style: TextStyle(color: _sub(dark))),
                      trailing: owned.contains(e.key)
                          ? const Icon(Icons.check_circle, color: Color(0xFF22C55E))
                          : Icon(Icons.lock_outline, color: _sub(dark))),
                ]);
              }),
          ]))));
  }
}
