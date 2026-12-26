import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_settings.dart';

import 'nav.dart';
import 'ui_polish.dart';
import 'vag4_service.dart';

/// Vag 4 — Pati B, UI fransè pwòp (menm stil sheet ak Vag 3):
///  B2 sheet « Messages éphémères » + pil tan ki rete
///  B1 pil vitès vokal 1× / 1,5× / 2×
///  B4 sheet « Son de notification » pa kontak
///  #18 switch « Réseau faible » + kat aperçu videyo (Charger)
///
/// Tout sheet yo pase nan safeShowModalBottomSheet/safePop
/// (nav.dart) kont doub peze, jan tout app la ye a.

const Color _accent = Color(0xFF22C55E);

/// Kad sheet komen an: fon blan/sonm, kwen won, manch anlè.
class _Vag4Sheet extends StatelessWidget {
  const _Vag4Sheet({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.children,
    this.originalSoundStyle = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final List<Widget> children;

  /// Style orijinal sheet son an (referans Kendy 2026-12-26):
  /// sheet nwa, tèks serif, maj sou kote yo, pa kole anba.
  final bool originalSoundStyle;

  @override
  Widget build(BuildContext context) {
    final dark = originalSoundStyle ||
        Theme.of(context).brightness == Brightness.dark;
    final sub = originalSoundStyle
        ? const Color(0xFFC9C9CE)
        : (dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93));
    final font = originalSoundStyle ? 'serif' : null;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, originalSoundStyle ? 28 : 14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          decoration: BoxDecoration(
            color: originalSoundStyle
                ? const Color(0xFF111114)
                : (dark ? const Color(0xFF17171B) : Colors.white),
            borderRadius: BorderRadius.circular(26),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: sub.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(children: [
                  Icon(icon, color: _accent, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                          fontFamily: font,
                          fontSize: originalSoundStyle ? 20 : 18,
                          fontWeight: FontWeight.w800,
                          color: originalSoundStyle ? Colors.white : null),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(subtitle,
                    style: TextStyle(
                        fontFamily: font,
                        fontSize: originalSoundStyle ? 14.5 : 13.5,
                        height: 1.35,
                        color: sub)),
                const SizedBox(height: 10),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Yon liy chwa nan sheet yo: ikon, tit, soutit, koche si chwazi.
class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    this.originalSoundStyle = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback? onTap;
  final bool originalSoundStyle;

  @override
  Widget build(BuildContext context) {
    final dark = originalSoundStyle ||
        Theme.of(context).brightness == Brightness.dark;
    final sub = originalSoundStyle
        ? const Color(0xFFC9C9CE)
        : (dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93));
    final font = originalSoundStyle ? 'serif' : null;
    return KenPressScale(
      child: Material(
        color: selected
            ? (originalSoundStyle
                ? const Color(0xFF0E3B22)
                : _accent.withValues(alpha: dark ? 0.18 : 0.10))
            : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
                horizontal: 12, vertical: originalSoundStyle ? 14 : 12),
            child: Row(children: [
              Icon(icon,
                  size: 24,
                  color: selected
                      ? _accent
                      : (originalSoundStyle
                          ? const Color(0xFFB9B9C0)
                          : sub)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontFamily: font,
                        fontSize: originalSoundStyle ? 16.5 : 15.5,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: originalSoundStyle ? Colors.white : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: TextStyle(
                            fontFamily: font,
                            fontSize: originalSoundStyle ? 13.5 : 12.5,
                            color: sub)),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded,
                    color: _accent, size: 24),
            ]),
          ),
        ),
      ),
    );
  }
}

void _showError(BuildContext context) {
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(AppSettings.instance.t('error'))),
  );
}

/// Etikèt son an nan lang aktif la (id yo rete menm jan, lojik
/// son pa kontak la pa touche).
(String, String) _soundLabels(String soundId) {
  final t = AppSettings.instance.t;
  return switch (soundId) {
    'ken_marimba' => (t('soundKenMarimba'), t('soundKenMarimbaSub')),
    'ken_kristal' => (t('soundKenKristal'), t('soundKenKristalSub')),
    ContactSoundLogic.silentId => (t('soundSilent'), t('soundSilentSub')),
    _ => (t('soundDefault'), t('soundDefaultSub')),
  };
}

// ---------------------------------------------------------------------
// B2 — Sheet mesaj ephémère + pil tan ki rete
// ---------------------------------------------------------------------

/// Louvri sheet « Messages éphémères » la: Désactivé / 24 heures /
/// 7 jours. Tap = sove sou sèvè a pou toude patisipan yo epi
/// fèmen. Retounen [EphemeralChoice] la (durationSec null =
/// Désactivé), oswa null si yo fèmen sheet la san chwazi.
///
/// [currentDurationSec]: reglaj aktyèl la si chat_page deja
/// konnen l; sinon sheet la li l sou sèvè a anvan l louvri.
Future<EphemeralChoice?> showEphemeralSheet(
  BuildContext context, {
  required String conversationId,
  int? currentDurationSec,
}) async {
  final current = currentDurationSec ??
      await EphemeralService.instance.fetchDurationSec(conversationId);
  if (!context.mounted) return null;
  return safeShowModalBottomSheet<EphemeralChoice>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    guardKey: 'vag4-ephemeral-sheet',
    builder: (sheetContext) {
      var busy = false;
      return StatefulBuilder(
        builder: (context, setState) {
          Future<void> choose(int? durationSec) async {
            if (busy) return;
            if (durationSec == current) {
              safePop(sheetContext, EphemeralChoice(durationSec));
              return;
            }
            setState(() => busy = true);
            try {
              await EphemeralService.instance
                  .setDurationSec(conversationId, durationSec);
              if (sheetContext.mounted) {
                safePop(sheetContext, EphemeralChoice(durationSec));
              }
            } catch (_) {
              if (sheetContext.mounted) {
                setState(() => busy = false);
                _showError(sheetContext);
              }
            }
          }

          return _Vag4Sheet(
            icon: Icons.timer_outlined,
            title: 'Messages éphémères',
            subtitle: 'Les nouveaux messages disparaîtront automatiquement '
                'après le délai choisi, pour vous deux.',
            children: [
              _ChoiceRow(
                icon: Icons.timer_off_outlined,
                title: 'Désactivé',
                subtitle: 'Les messages restent dans la discussion',
                selected: current == null,
                onTap: busy ? null : () => unawaited(choose(null)),
              ),
              _ChoiceRow(
                icon: Icons.schedule_rounded,
                title: '24 heures',
                subtitle: 'Disparaissent après un jour',
                selected: current == EphemeralLogic.daySec,
                onTap: busy
                    ? null
                    : () => unawaited(choose(EphemeralLogic.daySec)),
              ),
              _ChoiceRow(
                icon: Icons.date_range_rounded,
                title: '7 jours',
                subtitle: 'Disparaissent après une semaine',
                selected: current == EphemeralLogic.weekSec,
                onTap: busy
                    ? null
                    : () => unawaited(choose(EphemeralLogic.weekSec)),
              ),
            ],
          );
        },
      );
    },
  );
}

/// Ti pil « ⏱ 23 h » sou yon bul ephémère. Kache si [expiresAt]
/// null; « Expiré » an gri si delè a pase (sòf si [showExpired]
/// false, lè sa a li kache tou).
class EphemeralRemainingChip extends StatelessWidget {
  const EphemeralRemainingChip({
    super.key,
    required this.expiresAt,
    this.showExpired = true,
    this.now,
  });

  final DateTime? expiresAt;
  final bool showExpired;

  /// Lè a pou tès yo; null = kounya a.
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final label = EphemeralLogic.remainingShortLabel(expiresAt, now);
    if (label.isEmpty) return const SizedBox.shrink();
    final expired = EphemeralLogic.isExpired(expiresAt, now);
    if (expired && !showExpired) return const SizedBox.shrink();
    final color = expired ? const Color(0xFF8A8A93) : _accent;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.timer_outlined, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: color,
          ),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------
// B1 — Pil vitès vokal
// ---------------------------------------------------------------------

/// Pil vitès lekti vokal la: « 1× » → « 1,5× » → « 2× » → « 1× ».
/// Kontwole: chat_page kenbe [speed] la, [onTap] rele
/// VoiceSpeedService.cycle() epi aplike vitès la sou player a.
class VoiceSpeedPill extends StatelessWidget {
  const VoiceSpeedPill({
    super.key,
    required this.speed,
    required this.onTap,
  });

  final double speed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final active = VoiceSpeedLogic.normalize(speed) != 1.0;
    final fg =
        active ? Colors.white : (dark ? Colors.white : const Color(0xFF111114));
    return Semantics(
      button: true,
      label: 'Vitesse de lecture ${VoiceSpeedLogic.label(speed)}',
      child: Material(
        color: active
            ? _accent
            : (dark ? const Color(0xFF232329) : const Color(0xFFF1F1F5)),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              VoiceSpeedLogic.label(speed),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------
// B4 — Sheet son notifikasyon pa kontak
// ---------------------------------------------------------------------

IconData _soundIcon(String soundId) {
  switch (soundId) {
    case 'ken_marimba':
      return Icons.piano_outlined;
    case 'ken_kristal':
      return Icons.diamond_outlined;
    case ContactSoundLogic.silentId:
      return Icons.notifications_off_outlined;
    default:
      return Icons.notifications_rounded;
  }
}

/// Louvri sheet « Son de notification » pou yon kontak:
/// 4 opsyon sèlman, Par défaut, Marimba, Kristal,
/// Silencieux an dènye, menm fòm sheet orijinal la.
/// Tap = sove nan prefs lokal yo + kreye chanèl Android la,
/// epi fèmen. Retounen id son chwazi a, oswa null si fèmen
/// san chwazi.
Future<String?> showContactSoundSheet(
  BuildContext context, {
  required String contactId,
  String contactName = '',
}) async {
  await ContactSoundService.instance.load();
  if (!context.mounted) return null;
  final current = ContactSoundService.instance.soundIdFor(contactId);
  return safeShowModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    guardKey: 'vag4-contact-sound-sheet',
    builder: (sheetContext) {
      var busy = false;
      return StatefulBuilder(
        builder: (context, setState) {
          Future<void> choose(String soundId) async {
            if (busy) return;
            setState(() => busy = true);
            try {
              // Preview touswit: moun lan tande son li chwazi a
              // (pa defò ladan l), apre chwa a sove epi sheet la
              // fèmen. Silencieux pa jwe anyen.
              unawaited(ContactSoundService.instance.preview(soundId));
              await ContactSoundService.instance.setSound(contactId, soundId);
              if (sheetContext.mounted) safePop(sheetContext, soundId);
            } catch (_) {
              if (sheetContext.mounted) {
                setState(() => busy = false);
                _showError(sheetContext);
              }
            }
          }

          final t = AppSettings.instance.t;
          return _Vag4Sheet(
            originalSoundStyle: true,
            icon: Icons.notifications_rounded,
            title: t('soundTitle'),
            subtitle: contactName.isEmpty
                ? t('soundChooseThis')
                : t('soundChoose').replaceAll('{name}', contactName),
            children: [
              for (final option in ContactSoundLogic.options)
                _ChoiceRow(
                  originalSoundStyle: true,
                  icon: _soundIcon(option.id),
                  title: _soundLabels(option.id).$1,
                  subtitle: _soundLabels(option.id).$2,
                  selected: current == option.id,
                  onTap: busy ? null : () => unawaited(choose(option.id)),
                ),
            ],
          );
        },
      );
    },
  );
}

/// Liy paramèt « Son de notification » pou paj diskisyon/settings:
/// montre son aktyèl kontak la, tap louvri sheet la.
class ContactSoundTile extends StatefulWidget {
  const ContactSoundTile({
    super.key,
    required this.contactId,
    this.contactName = '',
  });

  final String contactId;
  final String contactName;

  @override
  State<ContactSoundTile> createState() => _ContactSoundTileState();
}

class _ContactSoundTileState extends State<ContactSoundTile> {
  @override
  void initState() {
    super.initState();
    unawaited(ContactSoundService.instance.load().then((_) {
      if (mounted) setState(() {});
    }));
  }

  @override
  Widget build(BuildContext context) {
    final option = ContactSoundService.instance.soundFor(widget.contactId);
    return ListTile(
      leading: Icon(_soundIcon(option.id)),
      title: Text(AppSettings.instance.t('soundTitle')),
      subtitle: Text(_soundLabels(option.id).$1),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () async {
        final chosen = await showContactSoundSheet(
          context,
          contactId: widget.contactId,
          contactName: widget.contactName,
        );
        if (chosen != null && mounted) setState(() {});
      },
    );
  }
}

// ---------------------------------------------------------------------
// #18 — Switch rezo fèb + kat aperçu videyo
// ---------------------------------------------------------------------

/// Liy paramèt « Réseau faible » pou settings: switch la sove
/// nan prefs lokal yo touswit.
class WeakNetworkSwitchTile extends StatefulWidget {
  const WeakNetworkSwitchTile({super.key, required this.dark});

  /// Menm drapo tèm ak rès Paramètres yo (pa Theme brightness,
  /// ki ka diferan epi fè tèks la blan sou kat blan an Clair).
  final bool dark;

  @override
  State<WeakNetworkSwitchTile> createState() => _WeakNetworkSwitchTileState();
}

class _WeakNetworkSwitchTileState extends State<WeakNetworkSwitchTile> {
  @override
  void initState() {
    super.initState();
    unawaited(WeakNetworkService.instance.load());
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: WeakNetworkService.instance.enabled,
      builder: (context, enabled, _) {
        final dark = widget.dark;
        final fg = dark ? Colors.white : const Color(0xFF111114);
        return SwitchListTile(
          secondary: Icon(Icons.signal_cellular_alt_rounded, color: fg),
          title: Text(
            AppSettings.instance.t('weakNetwork'),
            style: TextStyle(
                fontFamily: 'Roboto', color: fg, fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            AppSettings.instance.t('weakNetworkSubtitle'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Roboto',
              color: dark ? Colors.white : const Color(0xFF2B2B30),
              fontWeight: FontWeight.w600,
            ),
          ),
          value: enabled,
          activeThumbColor: _accent,
          onChanged: (value) {
            HapticFeedback.lightImpact();
            unawaited(WeakNetworkService.instance.setEnabled(value));
          },
        );
      },
    );
  }
}

/// Kat aperçu videyo nan mòd rezo fèb: ikon, gwosè fichye a,
/// bouton « Charger ». [onLoad] null = bouton an dezaktive
/// (egz. pandan chajman an ap fèt, pase [loading] true).
class WeakVideoPreviewCard extends StatelessWidget {
  const WeakVideoPreviewCard({
    super.key,
    required this.sizeBytes,
    required this.onLoad,
    this.durationLabel = '',
    this.loading = false,
  });

  /// Gwosè videyo a an byte; null = enkoni.
  final int? sizeBytes;

  /// « 0:15 » si chat_page konnen dire a.
  final String durationLabel;
  final VoidCallback? onLoad;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final sub = dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
    final size = WeakNetworkLogic.formatBytes(sizeBytes);
    return Container(
      constraints: const BoxConstraints(maxWidth: 280),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: dark ? const Color(0xFF1B1B20) : const Color(0xFFF1F1F5),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: _accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.videocam_rounded, color: _accent, size: 26),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Vidéo',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Text(
                durationLabel.isEmpty ? size : '$durationLabel · $size',
                style: TextStyle(fontSize: 12.5, color: sub),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          icon: loading
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.download_rounded, size: 18),
          label: Text(loading ? 'Chargement…' : 'Charger'),
          onPressed: loading ? null : onLoad,
        ),
      ]),
    );
  }
}
