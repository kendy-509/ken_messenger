import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_settings.dart';
import 'ken_log.dart';

/// Siyalman (Play Store, pati C): siyale yon kont, yon salon
/// (tèks oswa vokal) oswa yon mesaj salon. Insert sèlman nan
/// public.reports — sèvè a fòse reporter_id = auth.uid(),
/// limit 10 rapò/èdtan/itilizatè, epi sèl rapòtè a oswa admin
/// ka li rapò a (SQL 1b-SQL-Reports.sql). Admin lan wè rapò a
/// sèlman, pa mesaj prive moun yo.
enum ReportReason {
  spam('spam'),
  harassment('harassment'),
  impersonation('impersonation'),
  other('other');

  const ReportReason(this.code);

  /// Kòd stab ki ale nan kolòn reason an (check sèvè a).
  final String code;

  /// Kle tradiksyon libele a nan app_settings.
  String get labelKey => switch (this) {
        ReportReason.spam => 'reportReasonSpam',
        ReportReason.harassment => 'reportReasonHarassment',
        ReportReason.impersonation => 'reportReasonImpersonation',
        ReportReason.other => 'reportReasonOther',
      };
}

class ReportException implements Exception {
  const ReportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Lojik pi, testab.
class ReportLogic {
  static const int maxDetailsLength = 1000;

  /// Nòt opsyonèl la: trim + koupe a limit sèvè a, vid = null
  /// (pa janm yon chèn vid nan baz la).
  static String? cleanDetails(String? details) {
    final value = (details ?? '').trim();
    if (value.isEmpty) return null;
    return value.length <= maxDetailsLength
        ? value
        : value.substring(0, maxDetailsLength).trim();
  }

  /// Yon rapò dwe vize omwen yon kont oswa yon salon; mesaj
  /// la pou kont li pa ase (li toujou ak salon + ekspeditè).
  static bool hasTarget({String? reportedUserId, String? salonId}) =>
      (reportedUserId?.trim().isNotEmpty ?? false) ||
      (salonId?.trim().isNotEmpty ?? false);

  /// Erè limit sèvè a (trigger/RPC leve 'report_rate_limited')
  /// rekonèt pou UI a montre mesaj klè a olye erè jeneral la.
  static bool isRateLimited(Object error) =>
      '$error'.contains('report_rate_limited');

  /// Liy insert la, san reporter_id: sèvè a mete l apati
  /// auth.uid() (defò kolòn + policy), kliyan an pa ka foje l.
  static Map<String, dynamic> buildRow({
    required ReportReason reason,
    String? reportedUserId,
    String? salonId,
    String? messageId,
    String? details,
  }) {
    String? cleanId(String? id) {
      final value = id?.trim() ?? '';
      return value.isEmpty ? null : value;
    }

    return {
      'reported_user_id': cleanId(reportedUserId),
      'salon_id': cleanId(salonId),
      'message_id': cleanId(messageId),
      'reason': reason.code,
      'details': cleanDetails(details),
    };
  }
}

class ReportService {
  ReportService._();
  static final ReportService instance = ReportService._();

  SupabaseClient get _client => Supabase.instance.client;

  String _t(String key) => AppSettings.instance.t(key);

  /// Voye yon rapò. [reportedUserId] pou yon kont,
  /// [salonId] pou yon salon tèks/vokal, [messageId] anplis
  /// lè se yon mesaj presi nan salon tèks la.
  Future<void> report({
    required ReportReason reason,
    String? reportedUserId,
    String? salonId,
    String? messageId,
    String? details,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) throw ReportException(_t('reportRefused'));
    if (!ReportLogic.hasTarget(
        reportedUserId: reportedUserId, salonId: salonId)) {
      throw ReportException(_t('reportRefused'));
    }
    if (reportedUserId != null && reportedUserId == uid) {
      throw ReportException(_t('reportRefused'));
    }
    try {
      await _client
          .from('reports')
          .insert(ReportLogic.buildRow(
            reason: reason,
            reportedUserId: reportedUserId,
            salonId: salonId,
            messageId: messageId,
            details: details,
          ))
          .timeout(const Duration(seconds: 15));
    } catch (e) {
      logError('report-insert', e);
      if (ReportLogic.isRateLimited(e)) {
        throw ReportException(_t('reportTooMany'));
      }
      throw ReportException(_t('reportRefused'));
    }
  }
}
