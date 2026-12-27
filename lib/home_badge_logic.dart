/// Lojik pi badj tab bar Akèy la + rapèl espas la, separe pou
/// tès inite yo ka verifye l san bati tout app la.
library;

/// Kantite KONVÈSASYON ki gen mesaj poko li (unread > 0), pa
/// total mesaj yo: 10 konvèsasyon poko li, 2 ladan yo li →
/// badj la desann a 8, menm si chak te gen plizyè mesaj.
int unreadConversationCount(Iterable<int> unreadCounts) =>
    unreadCounts.where((count) => count > 0).length;

/// Tèks badj la: 99+ maksimòm, 0 = badj la kache (null).
String? badgeLabel(int count) {
  if (count <= 0) return null;
  return count > 99 ? '99+' : '$count';
}

/// Papòt rapèl espas Akèy la: ti kat la parèt sèlman lè kopi
/// lokal medya yo rive 220 Mo oswa plis.
const int storageReminderThresholdBytes = 220 * 1024 * 1024;

bool shouldShowStorageReminder(int cacheBytes) =>
    cacheBytes >= storageReminderThresholdBytes;
