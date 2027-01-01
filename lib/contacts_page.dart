import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'admin_service.dart';
import 'admin_widgets.dart';
import 'app_settings.dart';
import 'auth_service.dart';
import 'call_models.dart';
import 'call_service.dart';
import 'call_tone_player.dart';
import 'cached_image.dart';
import 'ken_avatar.dart';
import 'vag3_service.dart';
import 'vag3_widgets.dart';
import 'skeleton.dart';
import 'chat_page.dart';
import 'chat_service.dart';
import 'contact_display.dart';
import 'country_picker.dart';
import 'ken_features.dart';
import 'nav.dart';
import 'offline_cache.dart';
import 'phone_contacts_service.dart';
import 'qr_profile_page.dart';
import 'ui_polish.dart';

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

Color darkDivider(bool dark) => dark
    ? Colors.white.withValues(alpha: 0.07)
    : Colors.black.withValues(alpha: 0.06);

const _shareChannel = MethodChannel('ken_messenger/share');

/// Envite yon nimewo ki pa sou Ken Messenger sou WhatsApp:
/// foto piblisite a + mesaj la (non moun ki envite a, lyen an)
/// ak nimewo a kòm destinataire (jid): WhatsApp louvri dirèk
/// diskisyon moun sa a si diskisyon an deja egziste, san lis
/// pou chwazi ankò. Si nimewo a pa sou WhatsApp, WhatsApp
/// menm ap di l. Si pataj foto a pa pase, nou tonbe sou lyen
/// wa.me a ak menm mesaj la.
Future<void> inviteOnWhatsApp(BuildContext context, String phone) async {
  final t = AppSettings.instance.t;
  var inviterName = '';
  try {
    final profile = await AuthService.instance
        .myProfileStream()
        .first
        .timeout(const Duration(seconds: 3));
    inviterName = (profile?['display_name'] as String?)?.trim() ?? '';
  } catch (_) {
    // Non an pa bloke envitasyon an.
  }
  final message = inviteMessage(t('inviteText'), inviterName);
  var shared = false;
  try {
    final data =
        await rootBundle.load('assets/images/invite_ken_messenger.jpg');
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/invite_ken_messenger.jpg');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    shared = await _shareChannel.invokeMethod<bool>('shareImage', {
          'path': file.path,
          'text': message,
          'phone': phone,
        }) ??
        false;
  } catch (_) {
    shared = false;
  }
  if (shared) return;
  final uri = whatsAppInviteUri(phone: phone, message: message);
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('error'))));
  }
}

/// Konfimasyon + sipresyon yon kontak anrejistre, sou sèvè a.
Future<bool> confirmDeleteContact(
  BuildContext context, {
  required bool dark,
  required String name,
  required String phone,
}) async {
  final t = AppSettings.instance.t;
  final p = _Palette(dark);
  final confirmed = await safeShowDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: p.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        t('deleteContact'),
        style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
      ),
      content: Text(
        '${t('deleteContactConfirm')}\n$name · $phone',
        style: TextStyle(color: p.sub, height: 1.35),
      ),
      actions: [
        TextButton(
          onPressed: () => safePop(dialogContext, false),
          child: Text(t('cancel'), style: TextStyle(color: p.fg)),
        ),
        FilledButton(
          onPressed: () => safePop(dialogContext, true),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFE5484D),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
          child: Text(t('deleteContact')),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  try {
    await AuthService.instance.deleteContact(phone: phone);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('contactDeleted'))));
    }
    return true;
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('error'))));
    }
    return false;
  }
}

/// Ti chan pwofesyonèl anba antèt chat la lè moun lan pa anrejistre,
/// jan WhatsApp: foto + nimewo klikab (info), Ajouter / Ne pas enregistrer.
class UnsavedContactBanner extends StatelessWidget {
  const UnsavedContactBanner({
    super.key,
    required this.dark,
    required this.phone,
    this.photoUrl,
    required this.onProfileTap,
    required this.onAdd,
    required this.onDismiss,
  });

  final bool dark;
  final String phone;
  final String? photoUrl;
  final VoidCallback onProfileTap;
  final VoidCallback onAdd;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 12, 14, 2),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.06)
              : Colors.black.withValues(alpha: 0.05),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          GestureDetector(
            onTap: onProfileTap,
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                PersonAvatar(
                  name: phone,
                  radius: 24,
                  photoUrl: photoUrl,
                  openOnTap: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        phone,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.fg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t('unsavedContact'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 13.5, color: p.sub),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: p.sub, size: 24),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: OutlinedButton(
                    onPressed: onDismiss,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.fg,
                      side: BorderSide(
                        color: dark
                            ? Colors.white.withValues(alpha: 0.16)
                            : Colors.black.withValues(alpha: 0.12),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(23),
                      ),
                    ),
                    child: Text(
                      t('dontSave'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    onPressed: onAdd,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.black,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(23),
                      ),
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
                    label: Text(
                      t('addContact'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Louvri diskisyon an ak moun sa a. Si kont lan poko konnen,
/// chèche l sou sèvè a pa nimewo a anvan.
bool _openingChat = false;

/// Louvri diskisyon an ak moun sa a. Gad la kouvri ouvèti a sèlman
/// (pa tout tan chat la louvri): apati pwofil la, « Message » mache.
/// Erè yo parèt kòm mesaj, pa erè async an silans.
Future<void> openChat(
  BuildContext context, {
  required bool dark,
  required String name,
  required String phone,
  String? photoUrl,
  String? otherId,
}) async {
  if (_openingChat) return;
  _openingChat = true;
  try {
    var id = otherId;
    var displayPhone = phone;
    var displayPhoto = photoUrl;
    if (id == null || id.isEmpty) {
      final profile = await AuthService.instance.findProfileByPhone(phone);
      if (!context.mounted) return;
      if (profile == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('notFound'))),
        );
        return;
      }
      id = profile['id'] as String?;
      displayPhone = (profile['phone'] as String?) ?? phone;
      displayPhoto ??= profile['photo_url'] as String?;
    }
    if (id == null || id.isEmpty || !context.mounted) return;
    final resolvedName = await AuthService.instance.resolveContactNameAsync(
      phone: displayPhone,
      profileId: id,
    );
    if (!context.mounted) return;
    final navigator = Navigator.of(context);
    final sourceRoute = ModalRoute.of(context);
    // Gad la lage anvan push la: chat la louvri, bouton Message
    // apati pwofil la pa bloke ankò. safePush pwoteje kont doub
    // peze (menm chat la pa louvri 2 fwa depi menm paj la).
    _openingChat = false;
    await safePushNavigator<void>(
      navigator,
      MaterialPageRoute<void>(
        builder: (_) => ChatPage(
          dark: dark,
          otherId: id!,
          name: resolvedName,
          phone: displayPhone,
          photoUrl: displayPhoto,
        ),
      ),
      guardKey: 'chat-$id',
      sourceRoute: sourceRoute,
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(AppSettings.instance.t('error'))));
    }
  } finally {
    _openingChat = false;
  }
}

/// Foto an sèk ki pa flache: foto a si genyen, sinon silwèt moun
/// nan ([KenAvatar]) — pa janm lèt inisyal ankò (2026-12-26).
/// Lis diskisyon, header chat, ti avatar bò bul, kontak, pwofil,
/// apèl: tout pase isit la.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({
    super.key,
    required this.name,
    required this.radius,
    this.photoUrl,
    this.openOnTap = false,
    this.showPersonIcon = false,
    this.dark,
    this.userId,
  });

  /// Non an rete pou ouvèti foto a; li pa janm parèt kòm lèt.
  final String name;
  final double radius;
  final String? photoUrl;

  /// Foto pwofil klikab epi ouvrab an gran plan (zoum ak men).
  final bool openOnTap;

  /// Ansyen drapo « ikòn moun olye inisyal » la: silwèt la se
  /// defo a kounya pou tout moun, drapo a rete pou konpatibilite.
  final bool showPersonIcon;

  /// Mòd nwa a; null = swiv reglaj app la.
  final bool? dark;

  /// Pwen 9: id moun lan pou slide foto triptych + intro vokal
  /// nan Akèy lè w klike foto a.
  final String? userId;

  @override
  Widget build(BuildContext context) {
    final avatar = KenAvatar(radius: radius, photoUrl: photoUrl, dark: dark);
    if (!openOnTap || photoUrl == null || photoUrl!.isEmpty) return avatar;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => safePush(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              FullPhotoPage(
                  dark: true, name: name, photoUrl: photoUrl!, userId: userId),
        ),
      ),
      child: avatar,
    );
  }
}

/// Fade dou anlè yon lis: premye [height] px yo pase de transparan
/// a opak, rès lis la rete opak nèt (gradient la rete kole anlè
/// viewport la, li pa defile ak kontni an). ShaderMask pa bloke
/// ni manyen ni scroll la; wotè a rete piti pou premye kat la
/// pa janm envizib lè lis la anwo nèt.
class ListTopFade extends StatelessWidget {
  const ListTopFade({super.key, required this.height, required this.child});

  /// Wotè zòn fade la an px (pa egzanp 20 anlè Discussions,
  /// 16 anlè lis mesaj diskisyon an).
  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (rect) => const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black],
      ).createShader(Rect.fromLTWH(rect.left, rect.top, rect.width, height)),
      child: child,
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
    this.calleeId,
    this.subtitle,
    this.subtitleDeleted = false,
    this.subtitleMasked = false,
    this.trailingTime,
    this.badgeCount = 0,
    this.onTileTap,
    this.onTileLongPress,
    this.pinned = false,
    this.onQuickSave,
    this.isAdmin = false,
    this.grouped = false,
    this.compactActions = false,
    this.discussionRow = false,
    this.heroTag,
    this.tickState,
    this.auraId,
  });

  final bool dark;
  final String name;
  final String phone;
  final String? photoUrl;
  final String? calleeId;

  /// Dènye mesaj la (lis diskisyon Akèy la) oswa aksyon an
  /// (« Envoyer un message » san diskisyon). Lè li bay, se li ki
  /// parèt, nimewo a pa janm reparèt anba l. Fallback nimewo a
  /// sèlman lè li null/vid: lis kontak/rechèch la, kote nimewo a
  /// nòmal anba non an.
  final String? subtitle;

  /// Aperçu mesaj siprime: ti ikon diskre + tèks italik dous,
  /// menm style pwòp ak bul diskisyon an, an ti fòm.
  final bool subtitleDeleted;

  /// Aperçu kache jous premye senkronizasyon sèvè a nan sesyon an:
  /// si lòt moun lan te efase pandan app la fèmen, ansyen kontni an
  /// pa janm flache devan je moun lan. Menm wotè, okenn sote.
  final bool subtitleMasked;
  final String? trailingTime;
  final int badgeCount;
  final VoidCallback? onTileTap;
  final VoidCallback? onTileLongPress;
  final bool pinned;
  final VoidCallback? onQuickSave;

  /// Moun lan se admin vre sou sèvè a: badj + tit Admin bò non an.
  final bool isAdmin;
  final bool grouped;
  final bool compactActions;

  /// Ranje Discussions (Akèy): tape ranje a louvri chat la, kidonk
  /// bouton Chat la redundan — li retire, sèlman apèl diskre a
  /// rete adwat, epi non/aperçu a respire. Lis kontak/rechèch la
  /// kenbe toude bouton yo jan yo te ye a.
  final bool discussionRow;

  /// Tag Hero avatar la (Akèy -> Chat -> Apèl), opt-in sèlman
  /// pou pa janm gen 2 menm tag nan yon sèl ekran.
  final String? heroTag;

  /// Coches dènye mesaj pa mwen an sou Akèy la (✓ gri voye,
  /// ✓✓ gri resevwa, ✓✓ ble li), menm lojik ak chat la.
  /// Null = dènye mesaj la pa pou mwen, pa gen coches.
  final TickState? tickState;

  /// Bag Aura 2px sou avatar Discussions la (si aura chwazi).
  final String? auraId;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final t = AppSettings.instance.t;
    final cleanName = name.trim().isEmpty ? phone : name.trim();
    final isSameAsPhone = cleanName == phone.trim();
    final effectiveSubtitle = (subtitle != null && subtitle!.isNotEmpty)
        ? subtitle!
        : (isSameAsPhone ? t('unsavedContact') : phone);
    return GestureDetector(
      onLongPress: onTileLongPress,
      onTap: onTileTap ??
          () => safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => PersonProfilePage(
                    dark: dark,
                    name: cleanName,
                    phone: phone,
                    photoUrl: photoUrl,
                    calleeId: calleeId,
                  ),
                ),
              ),
      child: Container(
        margin: EdgeInsets.only(bottom: grouped ? 0 : 10),
        padding: EdgeInsets.symmetric(
          horizontal: 14,
          vertical: discussionRow ? 15 : 12,
        ),
        decoration: BoxDecoration(
          color: grouped ? Colors.transparent : p.card,
          borderRadius: BorderRadius.circular(grouped ? 0 : 22),
          border: grouped
              ? null
              : Border.all(
                  color: dark
                      ? Colors.white.withValues(alpha: 0.05)
                      : Colors.black.withValues(alpha: 0.045),
                ),
          boxShadow: grouped || dark
              ? null
              : [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Row(
          children: [
            GestureDetector(
              onTap: () => safePush(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => PersonProfilePage(
                    dark: dark,
                    name: cleanName,
                    phone: phone,
                    photoUrl: photoUrl,
                    calleeId: calleeId,
                  ),
                ),
              ),
              child: KenAuraRing(
                colors: kenAuraColors[auraId],
                width: 2,
                child: heroTag == null
                    ? PersonAvatar(
                        name: cleanName,
                        radius: 27,
                        photoUrl: photoUrl,
                        openOnTap: true,
                        showPersonIcon: isSameAsPhone,
                        userId: calleeId,
                      )
                    : Hero(
                        tag: heroTag!,
                        child: PersonAvatar(
                          name: cleanName,
                          radius: 27,
                          photoUrl: photoUrl,
                          openOnTap: true,
                          showPersonIcon: isSameAsPhone,
                          userId: calleeId,
                        ),
                      ),
              ),
            ),
            SizedBox(width: discussionRow ? 16 : 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: AdminNameRow(
                          name: cleanName,
                          isAdmin: isAdmin,
                          style: TextStyle(
                            fontFamily: 'Roboto',
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: p.fg,
                          ),
                        ),
                      ),
                      if (discussionRow && pinned) ...[
                        const SizedBox(width: 6),
                        const Icon(
                          Icons.push_pin_rounded,
                          size: 15,
                          color: KenDesign.accent,
                        ),
                      ],
                      if (discussionRow && trailingTime != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          trailingTime!,
                          style: TextStyle(
                            fontFamily: KenDesign.sans,
                            fontSize: 12,
                            fontWeight: badgeCount > 0
                                ? FontWeight.w700
                                : FontWeight.normal,
                            color: badgeCount > 0 ? KenDesign.accent : p.sub,
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: discussionRow ? 5 : 2),
                  if (subtitleMasked)
                    Container(
                      width: 118,
                      height: 12,
                      margin: const EdgeInsets.only(top: 3, bottom: 2),
                      decoration: BoxDecoration(
                        color: p.sub.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    )
                  else if (subtitleDeleted)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.block_rounded,
                          size: 14,
                          color: p.sub.withValues(alpha: 0.85),
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            effectiveSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: 13.5,
                              height: 1.25,
                              fontStyle: FontStyle.italic,
                              color: p.sub,
                            ),
                          ),
                        ),
                      ],
                    )
                  else
                    Row(
                      children: [
                        if (discussionRow && tickState != null) ...[
                          _DiscussionTicks(
                            state: tickState!,
                            grey: p.sub,
                          ),
                          const SizedBox(width: 4),
                        ],
                        Expanded(
                          child: Text(
                            effectiveSubtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: KenDesign.sans,
                              fontSize: discussionRow ? 14 : 13.5,
                              height: 1.25,
                              fontWeight: badgeCount > 0
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                              color: badgeCount > 0 ? p.fg : p.sub,
                            ),
                          ),
                        ),
                        if (discussionRow)
                          AnimatedSwitcher(
                            duration: kenMotionDuration(context, 200),
                            switchInCurve: Curves.easeOutBack,
                            transitionBuilder: (child, animation) =>
                                ScaleTransition(
                              scale: animation,
                              child: FadeTransition(
                                opacity: animation,
                                child: child,
                              ),
                            ),
                            child: badgeCount > 0
                                ? Container(
                                    key: ValueKey('unread-$badgeCount'),
                                    margin: const EdgeInsets.only(left: 8),
                                    constraints: const BoxConstraints(
                                      minWidth: 23,
                                      minHeight: 23,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      gradient: KenDesign.accentGradient,
                                      shape: BoxShape.circle,
                                      boxShadow: [
                                        BoxShadow(
                                          color: KenDesign.accent
                                              .withValues(alpha: 0.45),
                                          blurRadius: 10,
                                          offset: const Offset(0, 3),
                                        ),
                                      ],
                                    ),
                                    child: Center(
                                      child: Text(
                                        badgeCount > 99 ? '99+' : '$badgeCount',
                                        style: const TextStyle(
                                          fontFamily: KenDesign.sans,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('unread-0'),
                                  ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            if (!discussionRow && (trailingTime != null || badgeCount > 0)) ...[
              const SizedBox(width: 8),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (pinned)
                    const Icon(
                      Icons.push_pin_rounded,
                      size: 15,
                      color: KenDesign.accent,
                    ),
                  if (trailingTime != null)
                    Text(
                      trailingTime!,
                      style: TextStyle(
                        fontFamily: KenDesign.sans,
                        fontSize: 12,
                        fontWeight: badgeCount > 0
                            ? FontWeight.w700
                            : FontWeight.normal,
                        color: badgeCount > 0 ? KenDesign.accent : p.sub,
                      ),
                    ),
                  if (badgeCount > 0) ...[
                    const SizedBox(height: 4),
                    Container(
                      constraints: const BoxConstraints(
                        minWidth: 23,
                        minHeight: 23,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        gradient: KenDesign.accentGradient,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: KenDesign.accent.withValues(alpha: 0.45),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          badgeCount > 99 ? '99+' : '$badgeCount',
                          style: const TextStyle(
                            fontFamily: KenDesign.sans,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(width: 10),
            ],
            if (onQuickSave != null) ...[
              _RoundIcon(
                dark: dark,
                icon: Icons.person_add_alt_1_outlined,
                tooltip: t('newContact'),
                size: compactActions ? 38 : 42,
                onTap: onQuickSave!,
              ),
              const SizedBox(width: 8),
            ],
            if (!discussionRow) ...[
              _RoundIcon(
                dark: dark,
                icon: Icons.chat_bubble_rounded,
                tooltip: t('message'),
                size: compactActions ? 38 : 42,
                onTap: () => openChat(
                  context,
                  dark: dark,
                  name: cleanName,
                  phone: phone,
                  photoUrl: photoUrl,
                  otherId: calleeId,
                ),
              ),
              const SizedBox(width: 8),
            ],
            // Apèl la: diskre nan Discussions (san sèk blan, vèt
            // apèl la sèlman), bouton won nòmal lòt kote.
            if (discussionRow)
              KenPressScale(
                scale: 0.96,
                durationMs: 120,
                child: IconButton(
                key: const ValueKey('discussion-call'),
                onPressed: () => CallService.instance.startCall(
                  context: context,
                  callType: CallType.audio,
                  phone: phone,
                  calleeId: calleeId,
                  displayName: cleanName,
                  photoUrl: photoUrl,
                ),
                tooltip: t('call'),
                icon: const Icon(
                  Icons.call_rounded,
                  size: 21,
                  color: KenDesign.callGreen,
                ),
                constraints: const BoxConstraints.tightFor(
                  width: 38,
                  height: 38,
                ),
                  padding: EdgeInsets.zero,
                ),
              )
            else
              _RoundIcon(
                dark: dark,
                icon: Icons.call_rounded,
                tooltip: t('call'),
                size: compactActions ? 38 : 42,
                onTap: () => CallService.instance.startCall(
                  context: context,
                  callType: CallType.audio,
                  phone: phone,
                  calleeId: calleeId,
                  displayName: cleanName,
                  photoUrl: photoUrl,
                ),
              ),
          ],
        ),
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
    this.size = 42,
  });

  final bool dark;
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Material(
      color: dark ? const Color(0xFF232329) : Colors.white,
      shape: const CircleBorder(),
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Icon(icon, size: size * 0.48, color: p.fg),
        constraints: BoxConstraints.tightFor(width: size, height: size),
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

/// Kat eksplikasyon anvan pèmisyon kontak telefòn lan:
/// anlè, anba ba rechèch la, gwosè nòmal pwofesyonèl,
/// fraz la rete egzakteman. Lè moun lan otorize, kat la
/// disparèt epi lis kontak telefòn yo parèt.
class PhoneContactsCard extends StatelessWidget {
  const PhoneContactsCard(
      {super.key, required this.dark, required this.permission});
  final bool dark;
  final PhoneContactsPermission permission;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    final denied = permission == PhoneContactsPermission.permanentlyDenied;
    return Container(
      margin: const EdgeInsets.only(top: 10, bottom: 6),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.045),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: dark
                      ? const Color(0xFF2F7CF6).withValues(alpha: 0.18)
                      : const Color(0xFFE8F1FE),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.contacts_outlined,
                  size: 24,
                  color: Color(0xFF2F7CF6),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t('phoneContactsTitle'),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: p.fg,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      denied ? t('contactsDeniedText') : t('phoneContactsText'),
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: p.fg.withValues(alpha: 0.72),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: denied
                ? () => PhoneContactsService.instance.openSettings()
                : () => PhoneContactsService.instance.requestPermission(),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.black,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(23),
              ),
            ),
            child: Text(
              denied ? t('openPhoneSettings') : t('allowContacts'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Yon kontak telefòn ki pa sou Ken Messenger: non + nimewo,
/// bouton Envite bò li (envitasyon WhatsApp ki deja la a).
class _InviteTile extends StatelessWidget {
  const _InviteTile(
      {required this.dark, required this.entry, this.grouped = false});
  final bool dark;
  final PhoneContactEntry entry;
  final bool grouped;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    return Container(
      margin: EdgeInsets.only(bottom: grouped ? 0 : 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: grouped ? Colors.transparent : p.card,
        borderRadius: BorderRadius.circular(grouped ? 0 : 22),
        border: grouped
            ? null
            : Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.05)
                    : Colors.black.withValues(alpha: 0.045),
              ),
      ),
      child: Row(
        children: [
          PersonAvatar(name: entry.name, radius: 27),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: p.fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  entry.phone,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13.5, color: p.sub),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () => inviteOnWhatsApp(context, entry.phone),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF2F7CF6),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(22),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: Text(
              t('inviteAction'),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Kat blan rasanble pou yon seksyon kontak: yon sèl kat, ti liy
/// separasyon fen ant moun yo (pa gwo kat separe pa kontak).
class _GroupedContactsCard extends StatelessWidget {
  const _GroupedContactsCard(
      {super.key, required this.dark, required this.children});
  final bool dark;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Divider(
          height: 1,
          thickness: 0.6,
          indent: 82,
          endIndent: 16,
          color: darkDivider(dark),
        ));
      }
      rows.add(children[i]);
    }
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: dark ? p.card : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: dark
              ? Colors.white.withValues(alpha: 0.05)
              : Colors.black.withValues(alpha: 0.045),
        ),
        boxShadow: dark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: Column(children: rows),
      ),
    );
  }
}

class _StickySectionHeader extends SliverPersistentHeaderDelegate {
  const _StickySectionHeader({required this.dark, required this.text});
  final bool dark;
  final String text;

  @override
  double get minExtent => 44;
  @override
  double get maxExtent => 44;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlaps) {
    final p = _Palette(dark);
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          color: p.bg.withValues(alpha: 0.88),
          padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
          alignment: Alignment.bottomLeft,
          child: Text(
            text,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: p.sub,
              letterSpacing: 0.2,
            ),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickySectionHeader oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.text != text;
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
  final _scroll = ScrollController();
  // Stream lan kreye yon sèl fwa, pa chak build.
  Timer? _debounce;
  List<Map<String, dynamic>> _serverResults = const [];
  String _query = '';
  int _searchSeq = 0;
  late final Stream<List<Map<String, dynamic>>> _contactsStream =
      AuthService.instance.contactsStream();

  @override
  void initState() {
    super.initState();
    // Kontak telefòn yo: kach enstantane, pèmisyon verifye san
    // mande l (eksplikasyon anvan), senkronizasyon background
    // si pèmisyon an deja akòde.
    PhoneContactsService.instance.init();
    // #5: chaje kof la pou moun chat kache yo pa parèt nan
    // Rechercher a (yon peze ta relouvri chat kache a).
    VaultService.instance.load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() => _query = value.trim());
    _debounce?.cancel();
    final seq = ++_searchSeq;
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 3) {
      setState(() {
        _serverResults = const [];
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final results = await AuthService.instance.searchProfilesByPrefix(
          value,
        );
        // Repons ansyen an pa kouvri rezilta nouvo a.
        if (mounted && seq == _searchSeq) {
          setState(() => _serverResults = results);
        }
      } catch (_) {
        if (mounted && seq == _searchSeq) {
          setState(() => _serverResults = const []);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppSettings.instance.t('noConnection')),
            ),
          );
        }
      }
    });
  }

  /// Kenbe yon kontak nan lis la: modifye non an oswa siprime l.
  void _showContactOptions({required String name, required String phone}) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    safeShowModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(26),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ListTile(
                      leading: Icon(Icons.edit_outlined, color: p.fg),
                      title: Text(
                        t('editContactAction'),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: p.fg,
                        ),
                      ),
                      subtitle: Text(name, style: TextStyle(color: p.sub)),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        safePush(
                          context,
                          MaterialPageRoute<void>(
                            builder: (_) => NewContactPage(
                              dark: widget.dark,
                              initialPhone: phone,
                              initialName: name,
                              popOnSave: true,
                              editing: true,
                            ),
                          ),
                        );
                      },
                    ),
                    Divider(
                      height: 1,
                      indent: 20,
                      endIndent: 20,
                      color: darkDivider(widget.dark),
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.delete_outline_rounded,
                        color: Color(0xFFE5484D),
                      ),
                      title: Text(
                        t('deleteContact'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE5484D),
                        ),
                      ),
                      subtitle: Text(phone, style: TextStyle(color: p.sub)),
                      onTap: () {
                        if (!safePop(sheetContext)) return;
                        confirmDeleteContact(
                          context,
                          dark: widget.dark,
                          name: name,
                          phone: phone,
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: FilledButton(
                  onPressed: () => safePop(sheetContext),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.black,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(27),
                    ),
                  ),
                  child: Text(
                    t('cancel'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
        // Flèch retou pwoteje: doub peze pa fèmen paj anba a.
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: p.fg),
        ),
        title: Text(
          t('contacts'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
        actions: [
          ValueListenableBuilder<PhoneContactsState>(
            valueListenable: PhoneContactsService.instance.state,
            builder: (context, phoneState, _) {
              if (phoneState.permission != PhoneContactsPermission.granted) {
                return const SizedBox.shrink();
              }
              return IconButton(
                onPressed: phoneState.syncing
                    ? null
                    : () => PhoneContactsService.instance.sync(),
                tooltip: t('refreshContacts'),
                icon: Icon(Icons.sync_rounded, color: p.fg),
              );
            },
          ),
          IconButton(
            onPressed: () => safePush(
              context,
              MaterialPageRoute<void>(
                builder: (_) => QrProfilePage(dark: widget.dark, initialTab: 1),
              ),
            ),
            tooltip: t('scanQr'),
            icon: Icon(Icons.qr_code_scanner_rounded, color: p.fg),
          ),
          IconButton(
            onPressed: () => safePush(
              context,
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
                suffixIcon: null,
                filled: true,
                fillColor: p.field,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(26),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 15,
                ),
              ),
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<Set<String>>(
              valueListenable: VaultService.instance.hiddenOtherIds,
              builder: (context, hiddenOthers, _) =>
                  StreamBuilder<List<Map<String, dynamic>>>(
                stream: _contactsStream,
                builder: (context, snapshot) {
                  // #5: moun chat kache yo deyò Rechercher a nèt
                  // (kontak anrejistre, rezilta sèvè, kontak
                  // telefòn sou Ken Messenger).
                  final contacts = (snapshot.data ?? const [])
                      .where(
                        (c) => !hiddenOthers.contains(c['profile_id']),
                      )
                      .toList();
                  final filtered = q.isEmpty
                      ? contacts
                      : contacts.where((c) {
                          final name = (c['contact_name'] as String? ?? '')
                              .toLowerCase();
                          final phone = c['contact_phone'] as String? ?? '';
                          return name.contains(q) ||
                              (digits.isNotEmpty &&
                                  phone.replaceAll('+', '').contains(digits));
                        }).toList();
                  final contactPhones =
                      contacts.map((c) => c['contact_phone']).toSet();
                  final serverOnly = _serverResults
                      .where(
                        (r) =>
                            !contactPhones.contains(r['phone']) &&
                            !hiddenOthers.contains(r['id']),
                      )
                      .toList();
                  final sectionLabel = filtered.isEmpty
                      ? t('myContacts')
                      : '${t('myContacts')} (${filtered.length})';
                  final railNames = <String>[
                    for (final c in filtered)
                      (c['contact_name'] as String?) ?? '',
                    for (final e
                        in PhoneContactsService.instance.state.value.entries)
                      e.name,
                  ]..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
                  final railLetters = <String>{
                    for (final name in railNames)
                      if (name.trim().isNotEmpty)
                        name.trim().characters.first.toUpperCase(),
                  }.toList()
                    ..sort();
                  Widget groupedSliver(List<Widget> children) => SliverPadding(
                        padding: const EdgeInsets.fromLTRB(20, 2, 34, 4),
                        sliver: SliverToBoxAdapter(
                          child: KenFadeSlideSwitcher(
                            child: _GroupedContactsCard(
                              key: ValueKey(
                                  'group-${children.length}-${children.hashCode}'),
                              dark: widget.dark,
                              children: children,
                            ),
                          ),
                        ),
                      );
                  return Stack(
                    children: [
                      CustomScrollView(
                        controller: _scroll,
                        slivers: [
                          if (q.isEmpty)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 34, 0),
                              sliver: SliverToBoxAdapter(
                                child:
                                    ValueListenableBuilder<PhoneContactsState>(
                                  valueListenable:
                                      PhoneContactsService.instance.state,
                                  builder: (context, phoneState, _) {
                                    if (!phoneState.loaded ||
                                        phoneState.permission ==
                                            PhoneContactsPermission.granted) {
                                      return const SizedBox.shrink();
                                    }
                                    return PhoneContactsCard(
                                      dark: widget.dark,
                                      permission: phoneState.permission,
                                    );
                                  },
                                ),
                              ),
                            ),
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: _StickySectionHeader(
                              dark: widget.dark,
                              text: sectionLabel,
                            ),
                          ),
                          if (snapshot.connectionState ==
                                  ConnectionState.waiting &&
                              contacts.isEmpty)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(20, 2, 34, 4),
                              sliver: SliverToBoxAdapter(
                                child: SkeletonRows(dark: widget.dark),
                              ),
                            )
                          else if (filtered.isEmpty)
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(20, 2, 34, 4),
                              sliver: SliverToBoxAdapter(
                                child: Container(
                                  margin: const EdgeInsets.only(top: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 24,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.card,
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Column(
                                    children: [
                                      Icon(
                                        Icons.contacts_outlined,
                                        size: 38,
                                        color: p.sub,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        q.isEmpty
                                            ? t('noContacts')
                                            : t('noResults'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontFamily: 'Roboto',
                                            fontSize: 15,
                                            color: p.sub),
                                      ),
                                      if (q.isEmpty) ...[
                                        const SizedBox(height: 14),
                                        FilledButton.icon(
                                          onPressed: () => safePush(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) => NewContactPage(
                                                  dark: widget.dark),
                                            ),
                                          ),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Colors.black,
                                            foregroundColor: Colors.white,
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(24),
                                            ),
                                          ),
                                          icon: const Icon(
                                            Icons.person_add_alt_1_rounded,
                                            size: 18,
                                          ),
                                          label: Text(t('newContact')),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            )
                          else
                            groupedSliver([
                              for (final c in filtered)
                                PersonTile(
                                  dark: widget.dark,
                                  grouped: true,
                                  compactActions: true,
                                  name: (c['contact_name'] as String?) ?? '',
                                  phone: (c['contact_phone'] as String?) ?? '',
                                  photoUrl: c['photo_url'] as String?,
                                  calleeId: c['profile_id'] as String?,
                                  onTileLongPress: () => _showContactOptions(
                                    name: (c['contact_name'] as String?) ?? '',
                                    phone:
                                        (c['contact_phone'] as String?) ?? '',
                                  ),
                                ),
                            ]),
                          if (serverOnly.isNotEmpty) ...[
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: _StickySectionHeader(
                                dark: widget.dark,
                                text: t('results'),
                              ),
                            ),
                            groupedSliver([
                              for (final r in serverOnly)
                                PersonTile(
                                  dark: widget.dark,
                                  grouped: true,
                                  compactActions: true,
                                  name: (r['phone'] as String?) ?? '',
                                  phone: (r['phone'] as String?) ?? '',
                                  photoUrl: r['photo_url'] as String?,
                                  calleeId: r['id'] as String?,
                                  onQuickSave: () => safePush(
                                    context,
                                    MaterialPageRoute<void>(
                                      builder: (_) => NewContactPage(
                                        dark: widget.dark,
                                        initialPhone:
                                            (r['phone'] as String?) ?? '',
                                      ),
                                    ),
                                  ),
                                ),
                            ]),
                          ],
                          ValueListenableBuilder<PhoneContactsState>(
                            valueListenable:
                                PhoneContactsService.instance.state,
                            builder: (context, phoneState, _) {
                              if (!phoneState.loaded ||
                                  phoneState.permission !=
                                      PhoneContactsPermission.granted) {
                                return const SliverToBoxAdapter(
                                    child: SizedBox.shrink());
                              }
                              final savedPhones = contacts
                                  .map((c) =>
                                      c['contact_phone']?.toString() ?? '')
                                  .where((phone) => phone.isNotEmpty)
                                  .toSet();
                              final visible = filterPhoneContacts(
                                phoneState.entries,
                                _query,
                              )
                                  .where(
                                    (e) => !hiddenOthers.contains(e.profileId),
                                  )
                                  .toList();
                              final sections =
                                  splitPhoneContacts(visible, savedPhones);
                              return SliverMainAxisGroup(
                                slivers: [
                                  if (sections.onKen.isNotEmpty) ...[
                                    SliverPersistentHeader(
                                      pinned: true,
                                      delegate: _StickySectionHeader(
                                        dark: widget.dark,
                                        text:
                                            '${t('onKenMessenger')} (${sections.onKen.length})',
                                      ),
                                    ),
                                    groupedSliver([
                                      for (final entry in sections.onKen)
                                        PersonTile(
                                          dark: widget.dark,
                                          grouped: true,
                                          compactActions: true,
                                          name: entry.name,
                                          phone: entry.phone,
                                          photoUrl: entry.photoUrl,
                                          calleeId: entry.profileId,
                                          onQuickSave: () => safePush(
                                            context,
                                            MaterialPageRoute<void>(
                                              builder: (_) => NewContactPage(
                                                dark: widget.dark,
                                                initialPhone: entry.phone,
                                                initialName: entry.name,
                                              ),
                                            ),
                                          ),
                                        ),
                                    ]),
                                  ],
                                  if (sections.invite.isNotEmpty) ...[
                                    SliverPersistentHeader(
                                      pinned: true,
                                      delegate: _StickySectionHeader(
                                        dark: widget.dark,
                                        text:
                                            '${t('inviteOnKenMessenger')} (${sections.invite.length})',
                                      ),
                                    ),
                                    groupedSliver([
                                      for (final entry in sections.invite)
                                        KenPressScale(
                                          child: _InviteTile(
                                            dark: widget.dark,
                                            entry: entry,
                                            grouped: true,
                                          ),
                                        ),
                                    ]),
                                  ],
                                ],
                              );
                            },
                          ),
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height:
                                  110 + MediaQuery.paddingOf(context).bottom,
                            ),
                          ),
                        ],
                      ),
                      if (railLetters.length > 3)
                        Positioned(
                          right: 3,
                          top: 70,
                          bottom: 110,
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (final letter in railLetters)
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap: () {
                                      HapticFeedback.selectionClick();
                                      if (!_scroll.hasClients ||
                                          railNames.isEmpty) {
                                        return;
                                      }
                                      final index = railNames.indexWhere(
                                        (name) =>
                                            name.trim().isNotEmpty &&
                                            name
                                                    .trim()
                                                    .characters
                                                    .first
                                                    .toUpperCase() ==
                                                letter,
                                      );
                                      if (index < 0) return;
                                      final max =
                                          _scroll.position.maxScrollExtent;
                                      _scroll.animateTo(
                                        max * index / railNames.length,
                                        duration:
                                            kenMotionDuration(context, 220),
                                        curve: Curves.easeOutCubic,
                                      );
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 5, vertical: 1.5),
                                      child: Text(
                                        letter,
                                        style: TextStyle(
                                          fontFamily: 'Roboto',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: const Color(0xFF2F7CF6),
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
            ),
          ),
        ],
      ),
    );
  }
}

/// New Contact: ekri non + nimewo, sove sou sèvè a, apre ikon mesaj + apèl.
class NewContactPage extends StatefulWidget {
  const NewContactPage({
    super.key,
    required this.dark,
    this.initialPhone,
    this.initialName,
    this.popOnSave = false,
    this.editing = false,
  });
  final bool dark;
  final String? initialPhone;
  final String? initialName;
  final bool popOnSave;

  /// Modifye yon kontak ki egziste: nimewo a pa chanjab (sinon
  /// doublon), sèlman non an.
  final bool editing;

  @override
  State<NewContactPage> createState() => _NewContactPageState();
}

class _NewContactPageState extends State<NewContactPage> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Country _country = kCountries.first;
  bool _saving = false;
  Map<String, dynamic>? _saved;

  // Verifikasyon nimewo a sou sèvè a anvan anrejistre, jan WhatsApp:
  // si nimewo a gen kont, pwofil li monte; sinon, envitasyon WhatsApp.
  Timer? _checkDebounce;
  bool _checking = false;
  String? _checkedPhone;
  Map<String, dynamic>? _foundProfile;

  String get _fullPhone => smartContactPhone(_country.code, _phone.text);

  bool get _phoneComplete =>
      _phone.text.replaceAll(RegExp(r'[^0-9]'), '').length >= 8;

  void _scheduleCheck() {
    _checkDebounce?.cancel();
    if (!_phoneComplete) {
      setState(() {
        _checking = false;
        _checkedPhone = null;
        _foundProfile = null;
      });
      return;
    }
    _checkDebounce = Timer(
      const Duration(milliseconds: 450),
      () => _checkNumber(),
    );
  }

  Future<void> _checkNumber() async {
    if (!_phoneComplete) return;
    final full = _fullPhone;
    setState(() => _checking = true);
    try {
      final profile = await AuthService.instance.findProfileByPhone(full);
      if (!mounted || full != _fullPhone) return;
      setState(() {
        _checkedPhone = full;
        _foundProfile = profile;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _checkedPhone = null;
          _foundProfile = null;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppSettings.instance.t('noConnection'))),
        );
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  void initState() {
    super.initState();
    final initialName = widget.initialName?.trim() ?? '';
    if (initialName.isNotEmpty) {
      _name.text = initialName;
    }
    final rawPhone = widget.initialPhone?.trim() ?? '';
    if (rawPhone.isNotEmpty) {
      final sortedCodes = List<Country>.from(kCountries)
        ..sort((a, b) => b.code.length.compareTo(a.code.length));
      Country? matched;
      for (final c in sortedCodes) {
        if (rawPhone.startsWith(c.code)) {
          matched = c;
          break;
        }
      }
      if (matched != null) {
        _country = matched;
        _phone.text = rawPhone.substring(matched.code.length);
      } else {
        _phone.text = rawPhone;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) => _scheduleCheck());
    }
  }

  @override
  void dispose() {
    _checkDebounce?.cancel();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final t = AppSettings.instance.t;
    final digits = _phone.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (_name.text.trim().isEmpty || digits.length < 6) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('fillFields'))));
      return;
    }
    setState(() => _saving = true);
    try {
      final full = _fullPhone;
      // Rechèch sou sèvè a ANVAN anrejistre: si nimewo a pa sou
      // Ken Messenger, nou pa anrejistre l kòm si l te la — envitasyon.
      final profile = await AuthService.instance.findProfileByPhone(full);
      if (!mounted) return;
      setState(() {
        _checkedPhone = full;
        _foundProfile = profile;
      });
      if (profile == null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('notFound'))));
        return;
      }
      await AuthService.instance.saveContact(name: _name.text, phone: full);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('contactSaved'))));
      if (widget.popOnSave) {
        safePop(context, true);
        return;
      }
      setState(() {
        _saved = {
          'name': _name.text.trim(),
          'phone': full,
          'photo_url': profile['photo_url'] as String?,
          'profile_id': profile['id'] as String?,
        };
      });
    } catch (e) {
      if (mounted) {
        final own = e.toString().contains('ownNumber');
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(t(own ? 'ownNumber' : 'error'))));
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

  /// Rezilta verifikasyon an: pwofil la monte si kont lan egziste,
  /// sinon mesaj + bouton envitasyon WhatsApp dirèk sou nimewo a.
  Widget _buildCheckResult(String Function(String) t, _Palette p) {
    if (_checking) {
      return Padding(
        padding: const EdgeInsets.only(top: 18),
        child: Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2.2),
            ),
            const SizedBox(width: 12),
            Text(
              t('checkingNumber'),
              style: TextStyle(fontSize: 14.5, color: p.sub),
            ),
          ],
        ),
      );
    }
    if (_checkedPhone == null || _checkedPhone != _fullPhone) {
      return const SizedBox.shrink();
    }
    final profile = _foundProfile;
    if (profile != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 18),
        child: PersonTile(
          dark: widget.dark,
          name: (_checkedPhone ?? ''),
          phone: _checkedPhone ?? '',
          photoUrl: profile['photo_url'] as String?,
          calleeId: profile['id'] as String?,
          subtitle: t('found'),
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: darkDivider(widget.dark)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(name: _checkedPhone ?? '', radius: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _checkedPhone ?? '',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: p.fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      t('notFound'),
                      style: TextStyle(fontSize: 13.5, color: p.sub),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: () => inviteOnWhatsApp(context, _checkedPhone!),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(25),
                ),
              ),
              icon: const Icon(Icons.send_rounded, size: 18),
              label: Text(
                t('inviteWhatsApp'),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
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
        // Flèch retou pwoteje: doub peze pa fèmen paj anba a.
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: p.fg),
        ),
        title: Text(
          t('newContact'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              style: TextStyle(color: p.fg, fontSize: 16.5),
              decoration: _decoration(p, t('name'), Icons.person_outline),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                CountryCodeButton(
                  country: _country,
                  onChanged: widget.editing
                      ? (_) {}
                      : (c) {
                          setState(() => _country = c);
                          _scheduleCheck();
                        },
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _phone,
                    readOnly: widget.editing,
                    onChanged: (_) => _scheduleCheck(),
                    keyboardType: TextInputType.phone,
                    style: TextStyle(
                        color: p.fg, fontSize: 16.5, fontFamily: 'Roboto'),
                    decoration:
                        _decoration(p, t('phone'), Icons.phone_outlined),
                  ),
                ),
              ],
            ),
            _buildCheckResult(t, p),
            const SizedBox(height: 22),
            KenPressScale(
              child: SizedBox(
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
            ),
            const SizedBox(height: 22),
            // Kat eksplikasyon: sa k pase vre lè w anrejistre yon
            // kontak (verifikasyon sèvè a, pwofil la, envitasyon an).
            Container(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              decoration: BoxDecoration(
                color: p.card,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('newContactInfoTitle'),
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: p.fg,
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final (icon, key) in [
                    (Icons.search_rounded, 'newContactInfoCheck'),
                    (Icons.person_outline_rounded, 'newContactInfoFound'),
                    (Icons.send_rounded, 'newContactInfoInvite'),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(icon, size: 19, color: const Color(0xFF2F7CF6)),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Text(
                              t(key),
                              style: TextStyle(
                                fontSize: 13.5,
                                height: 1.35,
                                fontFamily: 'Roboto',
                                color: p.sub,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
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
                calleeId: _saved!['profile_id'] as String?,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Pwofil an gran plan: klike sou yon kontak/moun louvri pwofil li,
/// foto an gwo, non, nimewo, ikon mesaj + apèl, flèch pou soti.

/// Kolòn pwofil kontak B a dwe mande: menm kolòn idantite ak
/// pwofil A a (bio, aura, triptyque, anivèsè san ane), san
/// chanje RLS. Pwofil A a pase pa `select()` nan myProfileStream.
const kenContactProfileColumns =
    'id, display_name, phone, photo_url, bio, aura_id, '
    'triptych_urls, birthday_day, birthday_month, privacy_hide_online, '
    'intro_audio_url, intro_audio_duration_ms';

/// Jou ki rete anvan anivèsè a (0 = jodi a), san ane. 29 fevriye
/// tonbe 28 fevriye ane ki pa bisektil. Null si dat la envalid.
int? kenBirthdayDaysUntil(int? day, int? month, {DateTime? now}) {
  if (day == null || month == null) return null;
  if (day < 1 || day > 31 || month < 1 || month > 12) return null;
  final today = now ?? DateTime.now();
  DateTime candidate(int year) {
    var d = day;
    while (d > 28 && DateTime(year, month, d).month != month) {
      d--;
    }
    return DateTime(year, month, d);
  }

  final base = DateTime(today.year, today.month, today.day);
  var next = candidate(today.year);
  if (next.isBefore(base)) next = candidate(today.year + 1);
  return next.difference(base).inDays;
}

String _kenTr(String fr, String ht, String en, String es) =>
    switch (AppSettings.instance.language.value) {
      'ht' => ht,
      'en' => en,
      'es' => es,
      _ => fr,
    };

/// Kat Idantite pataje A (pwòp pwofil) ak B (pwofil kontak):
/// menm kat blan awondi radius 28 anlè a pou toude. Carousel
/// PageView si 2-3 foto triptych (slide, pwen, tap Hero plen
/// ekran apati KenPhotoCarousel), 1 foto = avatar nòmal san
/// doublon foto. Bag Aura lumineux toutotou avatar/foto a ak
/// non fransè aura a (Or, Rose, Émeraude…), pa janm ID brut.
/// Bio anba non an anndan kat la, kache si vid. Anivèsè
/// 🎂 jou/mwa san ane an liy diskrè; a 3 jou ou mwens, badj
/// 🎂 Bientôt + bouton Envoyer une lettre si [onSendLetter] la.
class KenIdentityCard extends StatelessWidget {
  const KenIdentityCard({
    super.key,
    required this.dark,
    required this.name,
    this.subtitle,
    this.photoUrl,
    this.profile,
    this.userId,
    this.headerActions,
    this.extraBelowName,
    this.onSendLetter,
  });

  final bool dark;
  final String name;
  final String? subtitle;
  final String? photoUrl;
  final Map<String, dynamic>? profile;
  final String? userId;
  final Widget? headerActions;
  final Widget? extraBelowName;
  final VoidCallback? onSendLetter;

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    final bio = (profile?['bio']?.toString() ?? '').trim();
    final auraId = profile?['aura_id']?.toString();
    final auraColors = kenAuraColors[auraId];
    final triptych = ((profile?['triptych_urls'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((u) => u.isNotEmpty)
        .take(3)
        .toList();
    final bDay = (profile?['birthday_day'] as num?)?.toInt();
    final bMonth = (profile?['birthday_month'] as num?)?.toInt();
    final daysUntil = kenBirthdayDaysUntil(bDay, bMonth);
    final soon = daysUntil != null && daysUntil <= 3;
    final meta = <String>[
      if (daysUntil != null)
        AppSettings.instance.language.value == 'en'
            ? '🎂 ${kenMonthName(bMonth!, AppSettings.instance.language.value)} $bDay'
            : '🎂 $bDay ${kenMonthName(bMonth!, AppSettings.instance.language.value)}',
      if (auraColors != null) 'Aura ${kenAuraLabel(auraId)}',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF17171B) : Colors.white,
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: dark ? 0.35 : 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          if (headerActions != null)
            Align(alignment: Alignment.centerRight, child: headerActions),
          // Avatar WON 110px: PageView anndan sèk la si 2-3 foto,
          // sinon avatar nòmal la; bag Aura 2.8px ki respire.
          if (triptych.isNotEmpty)
            KenRoundPhotoCarousel(
                urls: triptych, dark: dark, name: name, auraColors: auraColors)
          else
            GestureDetector(
              onTap: photoUrl == null || photoUrl!.isEmpty
                  ? null
                  : () => safePush(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => FullPhotoPage(
                            dark: dark,
                            name: name,
                            photoUrl: photoUrl!,
                          ),
                        ),
                      ),
              child: KenAuraRing(
                colors: auraColors,
                child: PersonAvatar(name: name, radius: 55, photoUrl: photoUrl),
              ),
            ),
          const SizedBox(height: 12),
          LiveAdminNameRow(
            userId: userId,
            name: name,
            alignment: MainAxisAlignment.center,
            badgeSize: 22,
            showTitle: false,
            style: TextStyle(
              fontFamily: 'serif',
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: p.fg,
            ),
          ),
          ValueListenableBuilder<Set<String>>(
            valueListenable: AdminService.instance.adminIdsNotifier,
            builder: (context, adminIds, _) =>
                userId != null && adminIds.contains(userId)
                    ? Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          t('founderAdmin'),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            // Ble pwofesyonèl: diferan ak lòt tèks yo,
                            // vizib pou Kendy ak tout moun, tout tèm.
                            color: Color(0xFF1D6FF2),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
          ),
          if (bio.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              bio,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 15,
                  height: 1.35,
                  fontWeight: FontWeight.w500,
                  color: p.fg),
            ),
          ],
          if (meta.isNotEmpty || soon) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (meta.isNotEmpty)
                  Text(meta.join('  •  '),
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: p.sub)),
                if (soon)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF472B6)
                          .withValues(alpha: dark ? 0.28 : 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '🎂 ${_kenTr('Bientôt', 'Byento', 'Soon', 'Pronto')}',
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: p.fg),
                    ),
                  ),
              ],
            ),
          ],
          // Rekonpans prestige 5/5 badj (lokal, san nouvo tab):
          // parèt menm san meta/anivèsè, klikab -> fèy Badges la.
          if (userId != null && userId!.isNotEmpty)
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: KenFeatures.instance.badgesStream(userId!),
              builder: (context, snap) {
                final owned = (snap.data ?? const [])
                    .map((r) => r['badge_id'].toString())
                    .toSet();
                const all = {
                  'premier_moment', 'lettre', 'promesse_tenue',
                  'streak_7', 'moment_or'
                };
                if (!owned.containsAll(all)) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: GestureDetector(
                    onTap: () => showKenBadgesSheet(
                      context,
                      dark: dark,
                      profile: {...?profile, 'id': userId},
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [
                          Color(0xFFF5B841),
                          Color(0xFFF59E0B)
                        ]),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: const Text('⭐ 5/5',
                          style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white)),
                    ),
                  ),
                );
              },
            ),
          if (extraBelowName != null) extraBelowName!,
          if (subtitle != null && subtitle!.isNotEmpty) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: subtitle!));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                      content: Text(_kenTr(
                          'Copié', 'Kopye', 'Copied', 'Copiado'))));
                }
              },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.phone_outlined, size: 14, color: p.sub),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Roboto',
                          color: p.sub)),
                ),
              ]),
            ),
          ],
          if (soon && onSendLetter != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: onSendLetter,
              icon: const Icon(Icons.mail_rounded, size: 18),
              label: Text(
                _kenTr('Envoyer une lettre', 'Voye yon lèt', 'Send a letter',
                    'Enviar una carta'),
                style:
                    const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFDB2777),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999)),
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PersonProfilePage extends StatefulWidget {
  const PersonProfilePage({
    super.key,
    required this.dark,
    required this.name,
    required this.phone,
    this.photoUrl,
    this.calleeId,
  });

  final bool dark;
  final String name;
  final String phone;
  final String? photoUrl;
  final String? calleeId;

  @override
  State<PersonProfilePage> createState() => _PersonProfilePageState();
}

class _PersonProfilePageState extends State<PersonProfilePage> {
  bool get dark => widget.dark;
  String get name => widget.name;
  String get phone => widget.phone;
  String? get photoUrl => widget.photoUrl;
  String? get calleeId => widget.calleeId;

  /// Pwofil B a chaje depi sèvè a ak menm kolòn idantite ak A
  /// (bio/aura/triptych/anivèsè). Kat la parèt touswit ak done
  /// yo te pase yo; repons sèvè a ranpli l san flash.
  Map<String, dynamic>? _fetched;

  @override
  void initState() {
    super.initState();
    AuthService.instance.profileUpdateNotifier
        .addListener(_onRealtimeProfileRow);
    _loadProfile();
  }

  @override
  void dispose() {
    AuthService.instance.profileUpdateNotifier
        .removeListener(_onRealtimeProfileRow);
    super.dispose();
  }

  /// Ranje realtime B a fizyone nan _fetched + kach
  /// contact_profiles la lè l rive: yon lòt evènman (C chanje)
  /// pa fè kat B a retounen sou ansyen valè a. Menm realtime
  /// la, san refresh manyèl.
  void _onRealtimeProfileRow() {
    final row = AuthService.instance.profileUpdateNotifier.value;
    if (row == null || calleeId == null) return;
    if (row['id']?.toString() != calleeId) return;
    final merged = kenMergeProfileKeepKnown(
        _fetched, Map<String, dynamic>.from(row));
    _warmContactProfile(merged);
    unawaited(_persistContactProfile(merged));
    if (mounted) setState(() => _fetched = merged);
  }

  /// Warm foto + triptych yon pwofil B an permanent: offline,
  /// kat la parèt ak foto li yo, san re-telechaje.
  void _warmContactProfile(Map<String, dynamic> row) {
    final photo = row['photo_url']?.toString();
    if (photo != null && photo.isNotEmpty) {
      CachedImageCache.warm(photo, permanent: true);
    }
    final triptych = row['triptych_urls'];
    if (triptych is List) {
      for (final url in triptych) {
        final u = url?.toString();
        if (u != null && u.isNotEmpty) {
          CachedImageCache.warm(u, permanent: true);
        }
      }
    }
  }

  String? get _cacheOwnerId {
    try {
      return AuthService.instance.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  /// Sove ranje pwofil B a nan kach offline la, kle
  /// `contact_profiles` = {id: ranje}, san efase lòt yo
  /// (maks 200, pi ansyen yo soti an premye).
  Future<void> _persistContactProfile(Map<String, dynamic> row) async {
    final owner = _cacheOwnerId;
    final rowId = row['id']?.toString();
    if (owner == null || rowId == null || rowId.isEmpty) return;
    try {
      final data = await OfflineCache.instance.load(owner);
      final existing = data?['contact_profiles'];
      final profiles = <String, dynamic>{
        if (existing is Map)
          for (final e in existing.entries) e.key.toString(): e.value,
      };
      profiles.remove(rowId);
      profiles[rowId] = row;
      while (profiles.length > 200) {
        profiles.remove(profiles.keys.first);
      }
      await OfflineCache.instance
          .saveMerged(owner, {'contact_profiles': profiles});
    } catch (_) {}
  }

  Future<void> _loadProfile() async {
    final id = calleeId;
    final byPhone = (id == null || id.isEmpty) && phone.trim().isNotEmpty;
    if ((id == null || id.isEmpty) && !byPhone) return;
    // Kach offline an premye: kat B a parèt touswit ak dènye
    // done konnen yo (bio/aura/triptych/anivèsè/intro), menm
    // san rezo. Sèvè a ranplase l apre, san flash.
    final owner = _cacheOwnerId;
    if (owner != null) {
      try {
        final data = await OfflineCache.instance.load(owner);
        final profiles = data?['contact_profiles'];
        Map<String, dynamic>? cached;
        if (profiles is Map) {
          final direct = byPhone ? null : profiles[id];
          if (direct is Map) {
            cached = Map<String, dynamic>.from(direct);
          } else if (byPhone) {
            for (final value in profiles.values) {
              if (value is Map &&
                  value['phone']?.toString().trim() == phone.trim()) {
                cached = Map<String, dynamic>.from(value);
                break;
              }
            }
          }
        }
        if (cached != null && mounted && _fetched == null) {
          _warmContactProfile(cached);
          setState(() => _fetched = cached);
        }
      } catch (_) {}
    }
    // Si kolòn nouvo yo poko sou sèvè a (SQL poko kouri), nou
    // re-eseye san yo olye nou montre yon erè: kat la rete ak
    // non/foto/nimewo, bio/aura/anivèsè parèt lè SQL la kouri.
    for (final columns in const [
      kenContactProfileColumns,
      'id, display_name, phone, photo_url, privacy_hide_online',
      'id, display_name, phone, photo_url',
    ]) {
      try {
        final query = Supabase.instance.client.from('profiles').select(columns);
        final rows = await (byPhone
                ? query.eq('phone', phone.trim())
                : query.eq('id', id!))
            .limit(1)
            .timeout(const Duration(seconds: 15));
        if (rows.isEmpty) return;
        // Fòm fallback la (kolòn manke) pa efase bio/aura
        // kach la te konnen yo; fòm konplè a ranplase tout.
        final row = kenMergeProfileKeepKnown(
            _fetched, Map<String, dynamic>.from(rows.first));
        // Sèvè a se verite a: li ranplase kach la, li sove
        // ranje a pou offline, epi foto/triptych yo warm
        // an permanent.
        _warmContactProfile(row);
        unawaited(_persistContactProfile(row));
        if (!mounted) return;
        setState(() => _fetched = row);
        return;
      } catch (_) {
        // Kolòn manke oswa rezo tonbe: eseye fòm ki pi senp la.
        // Offline nèt: kach la rete parèt, okenn erè.
      }
    }
  }

  /// Fèy Envoyer une lettre (anivèsè B a pwòch): vrè lèt sou
  /// sèvè a nan diskisyon an, pa yon bouton dekorasyon.
  Future<void> _sendLetter(String displayName) async {
    final otherId = calleeId ?? _fetched?['id']?.toString();
    if (otherId == null || otherId.isEmpty) return;
    final controller = TextEditingController();
    var sending = false;
    final sent = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: dark ? const Color(0xFF17171B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setLocal) => SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
                22, 18, 22, MediaQuery.viewInsetsOf(sheetContext).bottom + 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '💌 ${_kenTr('Envoyer une lettre', 'Voye yon lèt', 'Send a letter', 'Enviar una carta')}',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: _Palette(dark).fg,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '🎂 $displayName',
                  style: TextStyle(color: _Palette(dark).sub, fontSize: 14),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: controller,
                  autofocus: true,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 1000,
                  style: TextStyle(color: _Palette(dark).fg, fontSize: 16),
                  decoration: InputDecoration(
                    hintText: _kenTr('Écris ta lettre…', 'Ekri lèt ou a…',
                        'Write your letter…', 'Escribe tu carta…'),
                    hintStyle: TextStyle(color: _Palette(dark).sub),
                    filled: true,
                    fillColor: _Palette(dark).field,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: sending
                      ? null
                      : () async {
                          final text = controller.text.trim();
                          if (text.isEmpty) return;
                          setLocal(() => sending = true);
                          try {
                            final conv = await ChatService.instance
                                .conversationWith(otherId);
                            await KenFeatures.instance.sendLetter(conv, text);
                            if (sheetContext.mounted) {
                              Navigator.of(sheetContext).pop(true);
                            }
                          } catch (_) {
                            if (sheetContext.mounted) {
                              setLocal(() => sending = false);
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(
                                    content:
                                        Text(AppSettings.instance.t('error'))),
                              );
                            }
                          }
                        },
                  icon: const Icon(Icons.send_rounded, size: 19),
                  label: Text(
                    _kenTr('Envoyer', 'Voye', 'Send', 'Enviar'),
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFDB2777),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(999),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_kenTr('💌 Lettre envoyée !', '💌 Lèt la voye !',
              '💌 Letter sent!', '💌 ¡Carta enviada!')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(dark);
    return ValueListenableBuilder<Map<String, dynamic>?>(
      valueListenable: AuthService.instance.profileUpdateNotifier,
      builder: (context, profileRow, __) {
        // Foto piblik la an dirèk: si moun sa a chanje foto li,
        // paj sa a montre nouvo a enstantaneman.
        final liveRow = (profileRow != null &&
                calleeId != null &&
                profileRow['id']?.toString() == calleeId)
            ? profileRow
            : null;
        // Done sèvè B a (bio/aura/triptych/anivèsè) + mizajou
        // realtime la anwo l: menm kat idantite ak pwofil A a.
        final contactProfile = <String, dynamic>{
          ...?_fetched,
          ...?liveRow,
        };
        final livePhoto = contactProfile['photo_url']?.toString() ?? photoUrl;
        return ValueListenableBuilder<Map<String, String>>(
          valueListenable: AuthService.instance.contactNamesNotifier,
          builder: (context, _, __) {
            final savedName = AuthService.instance.savedContactNameFor(
              phone: phone,
              profileId: calleeId,
            );
            final bool hasSaved = isSavedContactName(savedName);
            final String displayName;
            if (hasSaved) {
              displayName = savedName!.trim();
            } else if (calleeId == null && name.trim().isNotEmpty) {
              displayName = name.trim();
            } else {
              displayName = AuthService.instance.resolveCachedDisplayName(
                phone: phone,
                profileId: calleeId,
              );
            }
            final subtitle =
                displayName == phone.trim() ? t('unsavedContact') : phone;
            void openEdit() => safePush(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => NewContactPage(
                      dark: dark,
                      initialPhone: phone,
                      initialName: hasSaved ? displayName : null,
                      popOnSave: true,
                      editing: hasSaved,
                    ),
                  ),
                );
            return AnnotatedRegion<SystemUiOverlayStyle>(
              // Ba estati: ikon NWA nan Clair, blan nan Sombre/OLED
              // (pa janm blan sou blan).
              value: kenSystemUiStyle(dark: dark),
              child: Scaffold(
              backgroundColor: p.bg,
              appBar: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                  systemOverlayStyle: kenSystemUiStyle(dark: dark),
                foregroundColor: p.fg,
                leading: IconButton(
                  onPressed: () => safePop(context),
                  icon: Icon(Icons.arrow_back_rounded, color: p.fg, size: 26),
                ),
                title: Text(
                  t('profile'),
                  style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
                ),
                actions: [
                  // Modifier anlè, jan Kendy mande a.
                  Padding(
                    padding: const EdgeInsets.only(right: 14),
                    child: _BounceTap(
                      child: Material(
                        color: p.card,
                        shape: const CircleBorder(),
                        child: IconButton(
                          onPressed: openEdit,
                          tooltip: hasSaved
                              ? t('editContactAction')
                              : t('saveContactAction'),
                          icon: Icon(
                            hasSaved
                                ? Icons.edit_outlined
                                : Icons.person_add_alt_1_outlined,
                            color: p.fg,
                            size: 20,
                          ),
                          constraints: const BoxConstraints.tightFor(
                            width: 40,
                            height: 40,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              body: SafeArea(
                top: false,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  children: [
                      // Kat Idantite pataje A/B: carousel/aura/bio/
                      // anivèsè, menm jan ak pwòp pwofil la.
                    _Rise(
                      index: 0,
                        child: KenIdentityCard(
                                            dark: dark,
                                            name: displayName,
                          subtitle: subtitle,
                                            photoUrl: livePhoto,
                          profile: contactProfile,
                          userId: calleeId ?? contactProfile['id']?.toString(),
                          extraBelowName: calleeId != null
                              ? IntroPill(userId: calleeId!)
                              : null,
                          onSendLetter:
                              (calleeId != null || contactProfile['id'] != null)
                                  ? () => _sendLetter(displayName)
                                  : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // Aksyon yo gwoupe nan yon sèl kat.
                    _Rise(
                      index: 1,
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ProfileAction(
                                dark: dark,
                                icon: Icons.chat_bubble_rounded,
                                label: t('message'),
                                color: const Color(0xFF8B7CF0),
                                onTap: () => openChat(
                                  context,
                                  dark: dark,
                                  name: displayName,
                                  phone: phone,
                                  photoUrl: livePhoto,
                                  otherId: calleeId,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _ProfileAction(
                                dark: dark,
                                icon: Icons.call_rounded,
                                label: t('call'),
                                color: const Color(0xFF22C55E),
                                onTap: () => CallService.instance.startCall(
                                  context: context,
                                  callType: CallType.audio,
                                  phone: phone,
                                  calleeId: calleeId,
                                  displayName: displayName,
                                  photoUrl: livePhoto,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _ProfileAction(
                                dark: dark,
                                icon: Icons.videocam_rounded,
                                label: t('video'),
                                color: const Color(0xFF2F7CF6),
                                onTap: () => CallService.instance.startCall(
                                  context: context,
                                  callType: CallType.video,
                                  phone: phone,
                                  calleeId: calleeId,
                                  displayName: displayName,
                                  photoUrl: livePhoto,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Modifier le nom: kreyon AppBar la sifi (pa doublon);
                    // ranje a rete sèlman pou anrejistre yon nouvo kontak.
                    if (!hasSaved) ...[
                    const SizedBox(height: 14),
                    _Rise(
                      index: 2,
                      child: Container(
                        decoration: BoxDecoration(
                          color: p.card,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: _OptionRow(
                          dark: dark,
                          icon: hasSaved
                              ? Icons.edit_outlined
                              : Icons.person_add_alt_1_outlined,
                          label: hasSaved
                              ? t('editContactAction')
                              : t('saveContactAction'),
                          color: const Color(0xFF2F7CF6),
                          onTap: openEdit,
                        ),
                      ),
                    ),
                    ],
                    if (hasSaved ||
                        (calleeId != null &&
                            calleeId != AdminService.instance.myId)) ...[
                      const SizedBox(height: 16),
                      // Ti mo diskrè sèlman (lòd Kendy 2026-12-26):
                      // pa gwo tit « Zòn Danje » ankò.
                      Padding(
                        padding: const EdgeInsets.only(left: 4, bottom: 8),
                        child: Text(
                          t('contactOptionsLabel'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            fontFamily: 'Roboto',
                            color: p.fg.withValues(alpha: 0.45),
                          ),
                        ),
                      ),
                      _Rise(
                        index: 3,
                        child: Container(
                          decoration: BoxDecoration(
                            color: p.card,
                            borderRadius: BorderRadius.circular(28),
                          ),
                          child: Column(
                            children: [
                              if (hasSaved)
                                _OptionRow(
                                  dark: dark,
                                  icon: Icons.delete_outline_rounded,
                                  label: t('deleteContact'),
                                  color: const Color(0xFFE5484D),
                                  onTap: () async {
                                      final deleted =
                                          await confirmDeleteContact(
                                      context,
                                      dark: dark,
                                      name: displayName,
                                      phone: phone,
                                    );
                                    if (deleted && context.mounted) {
                                      safePop(context);
                                    }
                                  },
                                ),
                              if (hasSaved &&
                                  calleeId != null &&
                                  calleeId != AdminService.instance.myId)
                                Divider(
                                  height: 1,
                                  indent: 68,
                                  color: darkDivider(dark),
                                ),
                              if (calleeId != null &&
                                  calleeId != AdminService.instance.myId)
                                _OptionRow(
                                  dark: dark,
                                  icon: Icons.flag_outlined,
                                  label: t('report'),
                                  color: const Color(0xFFE5484D),
                                  onTap: () =>
                                      _reportPerson(context, calleeId!),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              ),
            );
          },
        );
      },
    );
  }

  /// Siyale yon moun bay admin lan: rapò a ale sou sèvè a, admin lan
  /// wè rapò a sèlman, pa mesaj prive yo.
  static bool _reporting = false;

  Future<void> _reportPerson(BuildContext context, String reportedId) async {
    if (_reporting) return;
    _reporting = true;
    try {
      await _reportPersonImpl(context, reportedId);
    } finally {
      _reporting = false;
    }
  }

  Future<void> _reportPersonImpl(
    BuildContext context,
    String reportedId,
  ) async {
    final t = AppSettings.instance.t;
    final controller = TextEditingController();
    final reason = await safeShowDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('report')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(hintText: t('reportReason')),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(context),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(context, controller.text.trim()),
            child: Text(t('report')),
          ),
        ],
      ),
    );
    // Controller a dispose apre animasyon fèmti dialog la.
    Future<void>.delayed(const Duration(milliseconds: 300), controller.dispose);
    if (reason == null || reason.isEmpty || !context.mounted) return;
    try {
      await AdminService.instance.reportUser(
        reportedId: reportedId,
        reason: reason,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('reportSent'))));
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(t('error'))));
      }
    }
  }
}

/// Foto pwofil an gran plan, lè moun lan peze foto a.

/// Pwen 9: foto Akèy yo slide menm jan ak kontak/profil la.
/// Triptych 2-3 foto = slide + endis 1/2 oswa 1/3; sinon foto
/// prensipal la sèlman, san doublon.
List<String> kenHomePhotoUrls(String photoUrl, List<String> triptych) {
  final clean = [
    for (final u in triptych)
      if (u.trim().isNotEmpty) u.trim(),
  ].toSet().toList();
  if (clean.length >= 2) return clean.take(3).toList();
  return [photoUrl];
}

/// Slide foto plen ekran Akèy la: endis anlè adwat, intro
/// vokal la anba agoch bò foto a, menm koulè/fòm pil la,
/// vizib nòmal, li pa deranje foto a, peze pou jwe.
class KenHomePhotoView extends StatefulWidget {
  const KenHomePhotoView({
    super.key,
    required this.name,
    required this.urls,
    this.introUserId,
    this.imageBuilder,
    this.introPreview = false,
  });
  final String name;
  final List<String> urls;
  final String? introUserId;
  final Widget Function(String url)? imageBuilder;

  /// Preview laboratwa sèlman: pil intro a parèt jan l ye a
  /// (menm koulè vyolèt fonse, menm fòm) san sèvè.
  final bool introPreview;
  @override
  State<KenHomePhotoView> createState() => _KenHomePhotoViewState();
}

class _KenHomePhotoViewState extends State<KenHomePhotoView> {
  int _index = 0;
  @override
  Widget build(BuildContext context) {
    final urls = widget.urls;
    // Pil Intro a byen chita pi wo toujou: anwo ba navigasyon
    // telefòn lan (SafeArea anba) ak gwo espas pwòp, pa janm
    // koupe sou kwen ekran an, san deranje foto a.
    final bottomInset = MediaQuery.paddingOf(context).bottom + 72;
    return Stack(
      fit: StackFit.expand,
      children: [
        PageView.builder(
          itemCount: urls.length,
          onPageChanged: (i) => setState(() => _index = i),
          itemBuilder: (context, i) => Center(
            child: InteractiveViewer(
              child: widget.imageBuilder?.call(urls[i]) ??
                  CachedNetImage(
                    url: urls[i],
                    fit: BoxFit.contain,
                    cacheWidth: 1080,
                    permanent: true,
                    errorWidget: PersonAvatar(name: widget.name, radius: 72),
                  ),
            ),
          ),
        ),
        if (urls.length > 1)
          Positioned(
            top: 14,
            right: 16,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text('${_index + 1}/${urls.length}',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w800)),
            ),
          ),
        if (widget.introPreview)
          Positioned(
            left: 16,
            bottom: bottomInset,
            child: const Material(
              color: Color(0xFF2E1065),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.all(Radius.circular(999)),
                side: BorderSide(color: Color(0xFF7C3AED)),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.play_arrow_rounded,
                      size: 18, color: Colors.white),
                  SizedBox(width: 6),
                  Text('0:04 · Intro',
                      style: TextStyle(
                          fontWeight: FontWeight.w800, color: Colors.white)),
                ]),
              ),
            ),
          )
        else if (widget.introUserId != null &&
            widget.introUserId!.isNotEmpty)
          Positioned(
            left: 16,
            bottom: bottomInset,
            child: IntroPill(userId: widget.introUserId!),
          ),
      ],
    );
  }
}

class FullPhotoPage extends StatefulWidget {
  const FullPhotoPage({
    super.key,
    required this.dark,
    required this.name,
    required this.photoUrl,
    this.userId,
  });

  final bool dark;
  final String name;
  final String photoUrl;
  final String? userId;

  @override
  State<FullPhotoPage> createState() => _FullPhotoPageState();
}

class _FullPhotoPageState extends State<FullPhotoPage> {
  List<String> _triptych = const [];

  @override
  void initState() {
    super.initState();
    _loadTriptych();
  }

  Future<void> _loadTriptych() async {
    final id = widget.userId;
    if (id == null || id.isEmpty) return;
    try {
      final row = await Supabase.instance.client
          .from('profiles')
          .select('triptych_urls')
          .eq('id', id)
          .maybeSingle()
          .timeout(const Duration(seconds: 10));
      final list = row?['triptych_urls'];
      if (!mounted || list is! List) return;
      setState(() =>
          _triptych = list.map((e) => e.toString()).toList());
    } catch (_) {
      // Foto prensipal la rete parèt nòmal, san erè vizib.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: Colors.white,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: const Icon(Icons.arrow_back_rounded, size: 26),
        ),
        title: Text(widget.name,
            style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: KenHomePhotoView(
        name: widget.name,
        urls: kenHomePhotoUrls(widget.photoUrl, _triptych),
        introUserId: widget.userId,
      ),
    );
  }
}

/// Antre Motion: kat yo monte dousman youn apre lòt.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 420 + index * 110),
      curve: Curves.easeOutCubic,
      builder: (context, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - v)),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Ti rebondi lè w peze, menm jan ak tab bar la.
class _BounceTap extends StatefulWidget {
  const _BounceTap({required this.child});
  final Widget child;

  @override
  State<_BounceTap> createState() => _BounceTapState();
}

class _BounceTapState extends State<_BounceTap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    lowerBound: 0.88,
    upperBound: 1,
    value: 1,
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _c.animateTo(
        0.88,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
      ),
      onPointerUp: (_) => _c.animateTo(1, curve: Curves.elasticOut),
      onPointerCancel: (_) => _c.animateTo(1, curve: Curves.elasticOut),
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, child) =>
            Transform.scale(scale: _c.value, child: child),
        child: widget.child,
      ),
    );
  }
}

/// Yon liy opsyon pwòp nan lis la.
class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.dark,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: p.sub, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.dark,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final bool dark;
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(dark);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _BounceTap(
          child: Material(
            color: color,
            shape: const CircleBorder(),
            child: IconButton(
              onPressed: onTap,
              icon: Icon(icon, color: Colors.white, size: 23),
              constraints: const BoxConstraints.tightFor(width: 52, height: 52),
              padding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: p.fg,
          ),
        ),
      ],
    );
  }
}

/// Composer un numéro: paj klavye a, menm jan ak modèl demo a men pi bèl,
/// opsyon yo pi anlè. Nimewo a chèche kont lan sou sèvè a.
class DialerPage extends StatefulWidget {
  const DialerPage({super.key, required this.dark});
  final bool dark;

  @override
  State<DialerPage> createState() => _DialerPageState();
}

class _DialerPageState extends State<DialerPage> {
  String _number = '';
  Map<String, dynamic>? _found;
  String? _foundForNumber;
  bool _searching = false;
  Timer? _debounce;
  int _searchSeq = 0;

  static const _keys = [
    ('1', ''),
    ('2', 'ABC'),
    ('3', 'DEF'),
    ('4', 'GHI'),
    ('5', 'JKL'),
    ('6', 'MNO'),
    ('7', 'PQRS'),
    ('8', 'TUV'),
    ('9', 'WXYZ'),
    ('+', ''),
    ('0', ''),
    ('⌫', ''),
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _setNumber(String value) {
    setState(() {
      _number = value;
      // Ansyen rezilta a pa rete aktif pandan w ap tape: mesaj/apèl
      // pa janm ale bay move moun lan.
      _found = null;
      _foundForNumber = null;
    });
    _scheduleSearch();
  }

  void _press(String key) {
    if (key == '⌫') {
      _backspace();
      return;
    }
    if (_number.length >= 16) return;
    // Ti son DTMF lejè chak touche (san asset/package).
    unawaited(DtmfTonePlayer.instance.playKey(key));
    _setNumber(_number + key);
  }

  void _backspace() {
    if (_number.isEmpty) return;
    _setNumber(_number.substring(0, _number.length - 1));
  }

  void _scheduleSearch() {
    _debounce?.cancel();
    final seq = ++_searchSeq;
    final searchedNumber = _number;
    final digits = searchedNumber.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 8) {
      setState(() {
        _found = null;
        _foundForNumber = null;
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (mounted) setState(() => _searching = true);
      try {
        final results = await Future.wait<dynamic>([
          AuthService.instance.findProfileByPhone(searchedNumber),
          AuthService.instance.loadContactNamesByPhone(),
        ]);
        final profile = results[0] as Map<String, dynamic>?;
        if (mounted && seq == _searchSeq && _number == searchedNumber) {
          setState(() {
            _found = profile;
            _foundForNumber = searchedNumber;
          });
        }
      } catch (_) {
        if (mounted && seq == _searchSeq) {
          setState(() {
            _found = null;
            _foundForNumber = null;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppSettings.instance.t('noConnection')),
            ),
          );
        }
      } finally {
        if (mounted && seq == _searchSeq) {
          setState(() => _searching = false);
        }
      }
    });
  }

  String _resolvedFoundName() {
    final phone = (_found?['phone'] as String?) ?? _number;
    final id = _found?['id'] as String?;
    return AuthService.instance.resolveCachedDisplayName(
      phone: phone,
      profileId: id,
    );
  }

  void _action() {
    final t = AppSettings.instance.t;
    if (_found == null || _foundForNumber != _number) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('notFound'))));
      return;
    }
    openChat(
      context,
      dark: widget.dark,
      name: _resolvedFoundName(),
      phone: (_found!['phone'] as String?) ?? _number,
      photoUrl: _found!['photo_url'] as String?,
      otherId: _found!['id'] as String?,
    );
  }

  void _startDialerCall(CallType callType) {
    final t = AppSettings.instance.t;
    if (_found == null || _foundForNumber != _number) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t('notFound'))));
      return;
    }
    CallService.instance.startCall(
      context: context,
      callType: callType,
      phone: (_found!['phone'] as String?) ?? _number,
      calleeId: _found!['id'] as String?,
      displayName: _resolvedFoundName(),
      photoUrl: _found!['photo_url'] as String?,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = AppSettings.instance.t;
    final p = _Palette(widget.dark);
    final digits = _number.replaceAll(RegExp(r'[^0-9]'), '');
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: p.fg,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: p.fg, size: 26),
        ),
        title: Text(
          t('compose'),
          style: TextStyle(fontWeight: FontWeight.w800, color: p.fg),
        ),
      ),
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            22,
            6,
            22,
            16 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              // Blòk la desann yon ti kras vètikalman: li pa kole
              // anlè ankò ak gwo vid anba a, epi li pa kole anba
              // nèt non plis. Espas la swiv wotè ekran an, epi
              // paj la rete defilabl si klavye a louvri.
              SizedBox(
                height: (MediaQuery.sizeOf(context).height * 0.12)
                    .clamp(24.0, 120.0),
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 10),
                decoration: BoxDecoration(
                  color: p.field,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.dialpad_rounded, color: p.sub, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          t('phone'),
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: p.sub,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      height: 36,
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            _number.isEmpty ? '—' : _number,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              fontFamily: 'Roboto',
                              color: _number.isEmpty ? p.sub : p.fg,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 20,
                child: _number.isEmpty
                    ? const SizedBox.shrink()
                    : Center(
                        child: _searching
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              )
                            : _found != null
                                ? Text(
                                    '${t('found')} : ${_resolvedFoundName()}',
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF22C55E),
                                    ),
                                  )
                                : digits.length >= 8
                                    ? Text(
                                        t('notFound'),
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                            fontSize: 14, color: p.sub),
                                      )
                                    : const SizedBox.shrink(),
                      ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var row = 0; row < 4; row++)
                    SizedBox(
                      height: 68,
                      child: Row(
                        children: [
                          for (var col = 0; col < 3; col++)
                            Expanded(
                              child: _DialKey(
                                dark: widget.dark,
                                digit: _keys[row * 3 + col].$1,
                                letters: _keys[row * 3 + col].$2,
                                onTap: () => _press(_keys[row * 3 + col].$1),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              // Yerachi klè: Apèl se aksyon prensipal la (vèt,
              // plen lajè); Videyo ak Mesaj segondè, pi lejè.
              _DialButton(
                label: t('call'),
                icon: Icons.call_rounded,
                color: const Color(0xFF22C55E),
                height: 58,
                onTap: () => _startDialerCall(CallType.audio),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _DialButton(
                      label: t('video'),
                      icon: Icons.videocam_rounded,
                      color: const Color(0xFF2F7CF6)
                          .withValues(alpha: widget.dark ? 0.22 : 0.12),
                      foreground: const Color(0xFF2F7CF6),
                      height: 50,
                      onTap: () => _startDialerCall(CallType.video),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _DialButton(
                      label: t('message'),
                      icon: Icons.chat_bubble_rounded,
                      color: p.field,
                      foreground: p.fg,
                      height: 50,
                      onTap: _action,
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

class _DialButton extends StatefulWidget {
  const _DialButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.foreground = Colors.white,
    this.height = 56,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color foreground;
  final double height;
  final VoidCallback onTap;

  @override
  State<_DialButton> createState() => _DialButtonState();
}

class _DialButtonState extends State<_DialButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => setState(() => _pressed = true),
      onPointerUp: (_) => setState(() => _pressed = false),
      onPointerCancel: (_) => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed && kenMotionEnabled(context) ? 0.97 : 1,
        duration: kenMotionDuration(context, 200),
        curve: Curves.easeOutCubic,
        child: SizedBox(
          width: double.infinity,
          height: widget.height,
          child: FilledButton.icon(
            onPressed: widget.onTap,
            onHover: (_) {},
            style: FilledButton.styleFrom(
              backgroundColor: widget.color,
              foregroundColor: widget.foreground,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ).copyWith(
              overlayColor: WidgetStatePropertyAll(
                widget.foreground.withValues(alpha: 0.14),
              ),
            ),
            icon: Icon(widget.icon, size: 20),
            label: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DialKey extends StatefulWidget {
  const _DialKey({
    required this.dark,
    required this.digit,
    required this.letters,
    required this.onTap,
  });

  final bool dark;
  final String digit;
  final String letters;
  final VoidCallback onTap;

  @override
  State<_DialKey> createState() => _DialKeyState();
}

class _DialKeyState extends State<_DialKey> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = _Palette(widget.dark);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: widget.onTap,
        onTapDown: (_) {
          HapticFeedback.selectionClick();
          setState(() => _pressed = true);
        },
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        borderRadius: BorderRadius.circular(24),
        splashColor: p.fg.withValues(alpha: 0.08),
        highlightColor: p.fg.withValues(alpha: 0.05),
        child: AnimatedScale(
          scale: _pressed && kenMotionEnabled(context) ? 0.92 : 1,
          duration: kenMotionDuration(context, 200),
          curve: Curves.easeOutCubic,
          child: AnimatedContainer(
            duration: kenMotionDuration(context, 200),
            margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: _pressed ? p.field : Colors.transparent,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.digit == '⌫')
                  Icon(Icons.backspace_outlined, size: 30, color: p.fg)
                else
                  Text(
                    widget.digit,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Roboto',
                      color: p.fg,
                    ),
                  ),
                if (widget.letters.isNotEmpty)
                  Text(
                    widget.letters,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Roboto',
                      color: p.sub,
                      letterSpacing: 2.4,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Coches 14px sou ranje Discussions la, menm lojik onèt ak
/// chat la: revèy an atant, ✓ gri voye, ✓✓ gri resevwa,
/// ✓✓ ble li, ! wouj echwe. Wotè liy lan pa chanje.
class _DiscussionTicks extends StatelessWidget {
  const _DiscussionTicks({required this.state, required this.grey});

  final TickState state;
  final Color grey;

  @override
  Widget build(BuildContext context) {
    if (state == TickState.failed) {
      return const Icon(
        Icons.error_rounded,
        size: 14,
        color: Color(0xFFE5484D),
      );
    }
    if (state == TickState.pending) {
      return Icon(Icons.schedule_rounded, size: 14, color: grey);
    }
    final color = state == TickState.read ? const Color(0xFF2F7CF6) : grey;
    if (state == TickState.sent) {
      return Icon(Icons.check_rounded, size: 14, color: color);
    }
    return SizedBox(
      width: 20,
      height: 14,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            child: Icon(Icons.check_rounded, size: 14, color: color),
          ),
          Positioned(
            left: 6,
            child: Icon(Icons.check_rounded, size: 14, color: color),
          ),
        ],
      ),
    );
  }
}
