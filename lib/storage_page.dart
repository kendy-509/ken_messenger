import 'package:flutter/material.dart';

import 'app_settings.dart';
import 'cached_image.dart';
import 'chat_service.dart';
import 'nav.dart';
import 'offline_media_cache.dart';
import 'ui_polish.dart';

/// Total kopi lokal medya yo (foto + videyo + vokal) an bytes,
/// pou rapèl espas Akèy la. Kopi lokal sèlman, mesaj tèks yo
/// pa ladan l.
Future<int> kenCacheTotalBytes() async {
  final uid = ChatService.instance.myId ?? '';
  final photo = await CachedImageCache.stats();
  final media = await OfflineMediaCache.instance.stats(uid);
  return photo.bytes +
      (media['video']?.bytes ?? 0) +
      (media['voice']?.bytes ?? 0);
}

/// Paj « Espas ak done » (Pwofil → Préférences): gwosè kopi
/// lokal Foto / Videyo / Vokal yo an Mo, efase pa kategori oswa
/// tout. Se kopi lokal sèlman ki efase: mesaj tèks yo rete, epi
/// medya yo re-telechaje lè yo gade yo ankò (sof ekspire 30 jou).
class StoragePage extends StatefulWidget {
  const StoragePage({super.key, required this.dark});

  final bool dark;

  @override
  State<StoragePage> createState() => _StoragePageState();
}

class _StoragePageState extends State<StoragePage> {
  CacheKindStats _photo = const CacheKindStats(bytes: 0, files: 0);
  CacheKindStats _video = const CacheKindStats(bytes: 0, files: 0);
  CacheKindStats _voice = const CacheKindStats(bytes: 0, files: 0);
  bool _loaded = false;
  bool _busy = false;

  bool get dark => widget.dark;
  Color get fg => dark ? Colors.white : const Color(0xFF111114);
  Color get sub => dark ? const Color(0xFF9A9AA2) : const Color(0xFF8A8A93);
  Color get card => dark ? const Color(0xFF17171B) : Colors.white;

  int get _total => _photo.bytes + _video.bytes + _voice.bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final uid = ChatService.instance.myId ?? '';
    final photo = await CachedImageCache.stats();
    final media = await OfflineMediaCache.instance.stats(uid);
    if (!mounted) return;
    setState(() {
      _photo = CacheKindStats(bytes: photo.bytes, files: photo.files);
      _video = media['video'] ?? const CacheKindStats(bytes: 0, files: 0);
      _voice = media['voice'] ?? const CacheKindStats(bytes: 0, files: 0);
      _loaded = true;
    });
  }

  Future<void> _confirmClear(
      String name, CacheKindStats stats, Future<void> Function() clear) async {
    if (_busy || stats.bytes <= 0) return;
    final t = AppSettings.instance.t;
    final ok = await safeShowDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(t('storageTitle')),
        content: Text(
          t('storageConfirm')
              .replaceAll('{name}', name)
              .replaceAll('{size}', formatCacheSize(stats.bytes)),
        ),
        actions: [
          TextButton(
            onPressed: () => safePop(dialogContext, false),
            child: Text(t('cancel')),
          ),
          FilledButton(
            onPressed: () => safePop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFD64545),
            ),
            child: Text(t('storageClear')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    await clear();
    await _load();
    if (!mounted) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(t('storageDone'))));
  }

  Widget _categoryRow({
    required IconData icon,
    required String label,
    required CacheKindStats stats,
    required Future<void> Function() clear,
  }) {
    final t = AppSettings.instance.t;
    final empty = stats.bytes <= 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: KenDesign.accent.withValues(alpha: dark ? 0.18 : 0.10),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 23, color: KenDesign.accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontFamily: KenDesign.sans,
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${formatCacheSize(stats.bytes)} · '
                  '${t('storageFiles').replaceAll('{n}', '${stats.files}')}',
                  style: TextStyle(fontSize: 13, color: sub),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: empty || _busy
                ? null
                : () => _confirmClear(label, stats, clear),
            child: Text(
              t('storageClear'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: empty ? sub : const Color(0xFFD64545),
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
    final uid = ChatService.instance.myId ?? '';
    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0B0B0D) : Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        foregroundColor: fg,
        leading: IconButton(
          onPressed: () => safePop(context),
          icon: Icon(Icons.arrow_back_rounded, color: fg),
        ),
        title: Text(t('storageTitle'),
            style: KenDesign.title(size: 20, color: fg)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: KenDesign.accentGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.storage_rounded,
                      color: Colors.white, size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _loaded ? formatCacheSize(_total) : '…',
                        style: KenDesign.title(size: 24, color: Colors.white),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        t('storageTotal'),
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(24),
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
                _categoryRow(
                  icon: Icons.image_outlined,
                  label: t('storagePhotos'),
                  stats: _photo,
                  clear: CachedImageCache.clearAll,
                ),
                Divider(
                    height: 1,
                    indent: 76,
                    color: dark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05)),
                _categoryRow(
                  icon: Icons.videocam_outlined,
                  label: t('storageVideos'),
                  stats: _video,
                  clear: () =>
                      OfflineMediaCache.instance.clearKind(uid, 'video'),
                ),
                Divider(
                    height: 1,
                    indent: 76,
                    color: dark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05)),
                _categoryRow(
                  icon: Icons.mic_none_rounded,
                  label: t('storageVoices'),
                  stats: _voice,
                  clear: () =>
                      OfflineMediaCache.instance.clearKind(uid, 'voice'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              t('storageNote'),
              style: TextStyle(fontSize: 13, height: 1.4, color: sub),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 54,
            child: FilledButton(
              onPressed: _total <= 0 || _busy
                  ? null
                  : () => _confirmClear(
                        t('storageTotal'),
                        CacheKindStats(bytes: _total, files: 0),
                        () async {
                          await CachedImageCache.clearAll();
                          await OfflineMediaCache.instance
                              .clearKind(uid, 'video');
                          await OfflineMediaCache.instance
                              .clearKind(uid, 'voice');
                        },
                      ),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFD64545),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(27),
                ),
              ),
              child: Text(
                t('storageClearAll'),
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
