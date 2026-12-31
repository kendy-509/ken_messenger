import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'cached_image.dart';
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
  Future<void> sendLetter(String conv, String text) =>
      _sendKind(conv, 'letter', {'text': text.trim()});

  Future<void> sendPromise(String conv, String title, String detail) async {
    final row = await _c
        .from('promise_cards')
        .insert({'conversation_id': conv, 'title': title.trim(), 'detail': detail.trim()})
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

  Future<void> addTimelineEvent(String conv, String title, String note) =>
      _c.from('timeline_events').insert({
        'conversation_id': conv,
        'title': title.trim(),
        'note': note.trim(),
        'event_at': DateTime.now().toUtc().toIso8601String(),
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
    final text = kenDecodeBody(body)['text']?.toString() ?? '';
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
          child: Text('💌\n$text',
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
                  onChanged: id.isEmpty
                      ? null
                      : (v) => KenFeatures.instance
                          .setPromiseStatus(id, v ? 'kept' : 'accepted'),
                ),
                if (status == 'pending' && !mine)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () =>
                          KenFeatures.instance.setPromiseStatus(id, 'accepted'),
                      child: const Text('Accepter 🤝'),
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
                  Text('Chargement…',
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
                    onPressed: () async {
                      final label = await _askText(context, 'Ajouter', 'Nouvel élément');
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

Future<String?> _askText(BuildContext context, String title, String hint,
    {int maxLines = 3}) async {
  final ctrl = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLines: maxLines,
        decoration: InputDecoration(hintText: hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Annuler')),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text),
            child: const Text('Envoyer')),
      ],
    ),
  );
  ctrl.dispose();
  return result;
}

void _snack(BuildContext context, String msg) {
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }
}

/// Fèy « Moments & plus » : TOUT opsyon yo vizib nan diskisyon an.
Future<bool> showKenFeaturesSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  var sent = false;
  await safeShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints:
        BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
    builder: (sheetCtx) {
      final fg = dark ? Colors.white : Colors.black87;
      Widget tile(IconData icon, Color color, String title, String sub,
          Future<void> Function() action) {
        return ListTile(
          leading: CircleAvatar(
              backgroundColor: color.withValues(alpha: 0.16),
              child: Icon(icon, color: color)),
          title: Text(title,
              style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
          subtitle: Text(sub),
          onTap: () async {
            try {
              await action();
            } catch (e) {
              if (sheetCtx.mounted) _snack(sheetCtx, 'Erreur : $e');
            }
          },
        );
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Text('✨ Moments & plus',
                  style: TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w800, color: fg)),
              tile(Icons.auto_awesome, const Color(0xFFDB2777),
                  'Gratter pou wè', 'Message secret à gratter', () async {
                final t = await _askText(sheetCtx, 'Gratter pou wè ✨', 'Ton message secret…');
                if (t != null && t.trim().isNotEmpty) {
                  await KenFeatures.instance.sendScratch(conversationId, t);
                  sent = true;
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                }
              }),
              tile(Icons.mail_rounded, const Color(0xFF2563EB),
                  'Lèt ki Respire', 'Lettre dans une enveloppe animée', () async {
                final t = await _askText(sheetCtx, 'Lèt ki Respire 💌', 'Écris ta lettre…', maxLines: 6);
                if (t != null && t.trim().isNotEmpty) {
                  await KenFeatures.instance.sendLetter(conversationId, t);
                  sent = true;
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                }
              }),
              tile(Icons.handshake_rounded, const Color(0xFF22C55E),
                  'Kat Pwomès', 'Promesse partagée à tenir', () async {
                final t = await _askText(sheetCtx, 'Kat Pwomès 🤝', 'Je promets de…', maxLines: 2);
                if (t != null && t.trim().isNotEmpty) {
                  await KenFeatures.instance.sendPromise(conversationId, t, '');
                  sent = true;
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                }
              }),
              tile(Icons.checklist_rounded, const Color(0xFF0EA5E9),
                  'Lis a Koche Live', 'Liste partagée en temps réel', () async {
                final t = await _askText(sheetCtx, 'Lis a Koche ✅',
                    'Titre, puis un élément par ligne', maxLines: 6);
                if (t != null && t.trim().isNotEmpty) {
                  final lines = t.split('\n').where((l) => l.trim().isNotEmpty).toList();
                  await KenFeatures.instance.sendChecklist(
                      conversationId, lines.first, lines.skip(1).toList());
                  sent = true;
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                }
              }),
              tile(Icons.timeline_rounded, const Color(0xFFF59E0B),
                  'Chronologie', 'Vos souvenirs, événement par événement',
                  () async {
                await showKenTimelineSheet(sheetCtx,
                    conversationId: conversationId, dark: dark);
              }),
              tile(Icons.cloud_rounded, const Color(0xFF8B7CF0),
                  'Anbyans 24h', 'Pluie, étoiles ou confettis pendant 24h',
                  () async {
                await showKenAmbianceSheet(sheetCtx,
                    conversationId: conversationId, dark: dark);
              }),
              tile(Icons.cake_rounded, const Color(0xFFF472B6),
                  'Anivèsè', 'Date anniversaire de la discussion', () async {
                final date = await showDatePicker(
                  context: sheetCtx,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (date != null) {
                  await KenFeatures.instance.setAnniversary(conversationId, date);
                  if (sheetCtx.mounted) {
                    _snack(sheetCtx, '🎂 Anivèsè enregistré !');
                    Navigator.pop(sheetCtx);
                  }
                }
              }),
              tile(Icons.star_rounded, const Color(0xFFF5B841),
                  'Moments Or', 'Appui long sur un message → Moment Or',
                  () async {
                _snack(sheetCtx,
                    '⭐ Appui long sur un message, puis « Moment Or »');
              }),
              tile(Icons.pin_drop_rounded, const Color(0xFFEF4444),
                  'Pin sur Photo', 'Appui long sur une photo → Pin', () async {
                _snack(sheetCtx, '📍 Appui long sur une photo, puis « Pin »');
              }),
              const SizedBox(height: 14),
            ],
          ),
        ),
      );
    },
  );
  return sent;
}

Future<void> showKenTimelineSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  await safeShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints:
        BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Expanded(
                  child: Text('🕰️ Chronologie',
                      style:
                          TextStyle(fontSize: 19, fontWeight: FontWeight.w800))),
              IconButton(
                icon: const Icon(Icons.add_circle, size: 30),
                onPressed: () async {
                  final t = await _askText(
                      sheetCtx, 'Nouveau souvenir', 'Titre du souvenir', maxLines: 2);
                  if (t != null && t.trim().isNotEmpty) {
                    await KenFeatures.instance
                        .addTimelineEvent(conversationId, t, '');
                  }
                },
              ),
            ]),
            Flexible(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: KenFeatures.instance.timelineStream(conversationId),
                builder: (context, snap) {
                  final rows = snap.data ?? const [];
                  if (rows.isEmpty) {
                    return const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                          'Aucun souvenir pour le moment.\nAppuie sur + pour ajouter le premier ✨',
                          textAlign: TextAlign.center),
                    );
                  }
                  return ListView.builder(
                    shrinkWrap: true,
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      final d = DateTime.tryParse(r['event_at']?.toString() ?? '');
                      return ChronologyGlow(
                        glowOnMount: i == 0,
                        child: ListTile(
                          leading: const Icon(Icons.star_rounded,
                              color: Color(0xFFF5B841)),
                          title: Text(r['title'].toString()),
                          subtitle: Text(d == null
                              ? ''
                              : '${d.day}/${d.month}/${d.year}'),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> showKenAmbianceSheet(BuildContext context,
    {required String conversationId, required bool dark}) async {
  const options = <(String?, String, String)>[
    ('pluie', '🌧️ Pluie', 'Pluie douce'),
    ('nuit_etoilee', '✨ Étoiles', 'Nuit étoilée'),
    ('fete', '🎉 Confettis', 'Fête'),
    ('golden_hour', '🌅 Golden Hour', 'Lumière dorée'),
    ('rose', '🌸 Rose', 'Pétales roses'),
    ('neige', '❄️ Neige', 'Neige douce'),
    ('ocean', '🌊 Océan', 'Vagues'),
    ('foret', '🌿 Forêt', 'Feuilles'),
    (null, '🚫 Aucune', 'Retirer l’ambiance'),
  ];
  await safeShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('🌦️ Anbyans 24h',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            ),
            for (final (id, title, sub) in options)
              ListTile(
                title: Text(title),
                subtitle: Text(sub),
                onTap: () async {
                  await KenFeatures.instance.setAmbiance(conversationId, id);
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
              ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
  );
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
  await safeShowModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints:
        BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
    builder: (sheetCtx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('📍 Pin sur Photo',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const Text('Touche la photo pour poser un pin'),
            const SizedBox(height: 12),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: KenFeatures.instance.pinsStream(message.id),
              builder: (context, snap) {
                final pins = snap.data ?? const [];
                return LayoutBuilder(builder: (context, cons) {
                  final w = cons.maxWidth;
                  const h = 320.0;
                  return GestureDetector(
                    onTapDown: (details) async {
                      final note = await _askText(
                          sheetCtx, '📍 Pin', 'Ton commentaire…', maxLines: 2);
                      if (note == null) return;
                      await KenFeatures.instance.addPin(
                        message.conversationId,
                        message.id,
                        details.localPosition.dx / w,
                        details.localPosition.dy / h,
                        note,
                      );
                    },
                    child: SizedBox(
                      width: w,
                      height: h,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: message.mediaUrl == null
                                  ? const ColoredBox(color: Colors.black12)
                                  : CachedNetImage(
                                      url: message.mediaUrl!,
                                      fit: BoxFit.cover),
                            ),
                          ),
                          for (final p in pins)
                            Positioned(
                              left: ((p['x'] as num?)?.toDouble() ?? 0) * w - 22,
                              top: ((p['y'] as num?)?.toDouble() ?? 0) * h - 22,
                              child: PhotoPin(
                                child: Text(p['note']?.toString() ?? '📍'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  );
                });
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    ),
  );
}

/// Seksyon « ✨ Mon univers » nan Profil: Bio, Bag Aura, Triptyque,
/// Anivèsè pèsonèl, Badges, Mood Glow, mòd tèm yo. Tout vizib.
class KenUniverseSection extends StatelessWidget {
  const KenUniverseSection({super.key, required this.dark, required this.profile});
  final bool dark;
  final Map<String, dynamic>? profile;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : Colors.black87;
    final card = dark ? const Color(0xFF17171B) : Colors.white;
    final bio = profile?['bio']?.toString() ?? '';
    final aura = profile?['aura_id']?.toString();
    final triptych = (profile?['triptych_urls'] as List?)?.cast<dynamic>() ?? const [];
    final bDay = profile?['birthday_day'];
    final bMonth = profile?['birthday_month'];
    final uid = profile?['id']?.toString() ?? '';
    const auraColors = <String, List<Color>>{
      'gold': [Color(0xFFF5B841), Color(0xFFF59E0B)],
      'rose': [Color(0xFFF472B6), Color(0xFFDB2777)],
      'violet': [Color(0xFF8B7CF0), Color(0xFF7C3AED)],
      'bleu': [Color(0xFF60A5FA), Color(0xFF2563EB)],
      'emeraude': [Color(0xFF34D399), Color(0xFF059669)],
      'corail': [Color(0xFFFB7185), Color(0xFFF97316)],
      'arc_en_ciel': [Color(0xFFF5B841), Color(0xFFF472B6)],
    };
    Widget row(IconData icon, Color color, String title, String sub,
        VoidCallback onTap) {
      return ListTile(
        leading: CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.16),
            child: Icon(icon, color: color)),
        title: Text(title,
            style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
        subtitle: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: Icon(Icons.chevron_right, color: fg.withValues(alpha: 0.4)),
        onTap: onTap,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
          child: Text('✨ Mon univers',
              style: TextStyle(
                  fontSize: 17, fontWeight: FontWeight.w800, color: fg)),
        ),
        Container(
          decoration: BoxDecoration(
              color: card, borderRadius: BorderRadius.circular(24)),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
            children: [
              if (bio.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 4),
                  child: BioFadeSlide(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(bio,
                          style: TextStyle(color: fg, fontSize: 15.5)),
                    ),
                  ),
                ),
              row(Icons.edit_note_rounded, const Color(0xFF2563EB), 'Bio',
                  bio.isEmpty ? 'Ajouter une bio' : bio, () async {
                final t = await _askText(context, 'Bio', 'Dis quelque chose de toi…',
                    maxLines: 3);
                if (t != null) {
                  await KenFeatures.instance
                      .updateProfile({'bio': t.trim().isEmpty ? null : t.trim()});
                }
              }),
              row(Icons.circle_outlined, const Color(0xFFF5B841), 'Bag Aura',
                  aura ?? 'Choisir ton aura', () async {
                final choice = await showDialog<String>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: const Text('✨ Bag Aura'),
                    children: [
                      for (final e in auraColors.entries)
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, e.key),
                          child: Row(children: [
                            AuraRing(
                                size: 34,
                                colors: e.value,
                                child: const Icon(Icons.person, size: 18)),
                            const SizedBox(width: 12),
                            Text(e.key),
                          ]),
                        ),
                    ],
                  ),
                );
                if (choice != null) {
                  await KenFeatures.instance.updateProfile({'aura_id': choice});
                }
              }),
              row(Icons.photo_library_rounded, const Color(0xFFDB2777),
                  'Triptyque', '${triptych.length}/3 photos', () async {
                final photo = profile?['photo_url']?.toString();
                if (photo == null || photo.isEmpty) {
                  _snack(context, 'Ajoute d’abord une photo de profil');
                  return;
                }
                final next = [...triptych.map((e) => e.toString()), photo];
                await KenFeatures.instance.updateProfile({
                  'triptych_urls': next.length > 3 ? next.sublist(next.length - 3) : next
                });
                if (context.mounted) _snack(context, '🖼️ Triptyque mis à jour');
              }),
              if (triptych.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Row(
                    children: [
                      for (final url in triptych.take(3))
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: CachedNetImage(
                                  url: url.toString(),
                                  height: 92,
                                  fit: BoxFit.cover),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              row(Icons.cake_rounded, const Color(0xFFF472B6), 'Anivèsè',
                  bDay == null ? 'Jour et mois de naissance' : '$bDay/$bMonth',
                  () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime(2000, (bMonth as num?)?.toInt() ?? 1,
                      (bDay as num?)?.toInt() ?? 1),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2000, 12, 31),
                );
                if (date != null) {
                  await KenFeatures.instance.updateProfile({
                    'birthday_day': date.day,
                    'birthday_month': date.month,
                  });
                }
              }),
              row(Icons.emoji_events_rounded, const Color(0xFFF59E0B),
                  'Badges', 'Ta collection', () {
                showDialog<void>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    title: const Text('🏆 Badges'),
                    content: StreamBuilder<List<Map<String, dynamic>>>(
                      stream: uid.isEmpty
                          ? null
                          : KenFeatures.instance.badgesStream(uid),
                      builder: (context, snap) {
                        final rows = snap.data ?? const [];
                        if (rows.isEmpty) {
                          return const Text(
                              'Aucun badge pour le moment.\nIls arriveront avec tes moments ✨');
                        }
                        return Wrap(
                          spacing: 8,
                          children: [
                            for (final r in rows)
                              Chip(label: Text('🏅 ${r['badge_id']}')),
                          ],
                        );
                      },
                    ),
                    actions: [
                      TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Fermer')),
                    ],
                  ),
                );
              }),
              row(Icons.blur_on_rounded, const Color(0xFF8B7CF0), 'Mood Glow',
                  'Halo Or / Rose / Bleu sur ton vibe', () async {
                final choice = await showDialog<String>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: const Text('✨ Mood Glow'),
                    children: [
                      for (final (id, label, mood) in const [
                        ('or', 'Or', KenMood.or),
                        ('rose', 'Rose', KenMood.rose),
                        ('bleu', 'Bleu', KenMood.bleu),
                      ])
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, id),
                          child: Row(children: [
                            MoodGlow(
                                mood: mood,
                                child: const Icon(Icons.circle, size: 26)),
                            const SizedBox(width: 12),
                            Text(label),
                          ]),
                        ),
                    ],
                  ),
                );
                if (choice != null) {
                  try {
                    await KenFeatures.instance.setGlow(choice);
                    if (context.mounted) _snack(context, '✨ Mood Glow : $choice');
                  } catch (_) {
                    if (context.mounted) {
                      _snack(context, 'Mets d’abord un vibe 24h, puis le glow');
                    }
                  }
                }
              }),
              row(Icons.dark_mode_rounded, const Color(0xFF111827),
                  'Mòd Prè / Konfò Je / OLED / Orè',
                  'Modes de thème doux pour les yeux', () async {
                final choice = await showDialog<KenThemeMode>(
                  context: context,
                  builder: (ctx) => SimpleDialog(
                    title: const Text('🌙 Modes de thème'),
                    children: [
                      for (final (mode, label) in const [
                        (KenThemeMode.pre, '🌌 Mòd Prè Telefòn'),
                        (KenThemeMode.konfoJe, '👁️ Konfò Je'),
                        (KenThemeMode.oled, '⬛ OLED'),
                        (KenThemeMode.ore, '🌅 Orè Otomatik'),
                      ])
                        SimpleDialogOption(
                          onPressed: () => Navigator.pop(ctx, mode),
                          child: KenThemeTransition(
                            mode: mode,
                            padding: const EdgeInsets.all(12),
                            borderRadius: BorderRadius.circular(14),
                            child: Text(label),
                          ),
                        ),
                    ],
                  ),
                );
                if (choice != null && context.mounted) {
                  _snack(context,
                      '🌙 Mode choisi — Clair/Sombre reste dans Préférences');
                }
              }),
            ],
            ),
          ),
        ),
      ],
    );
  }
}
