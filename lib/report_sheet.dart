import 'package:flutter/material.dart';

import 'nav.dart';
import 'report_service.dart';
import 'salon_friend_picker.dart';
import 'ui_polish.dart';

/// Fèy siyalman an (Play Store, pati C): rezon obligatwa
/// (Spam / Arnaque, Harcèlement / Contenu inapproprié,
/// Usurpation d'identité, Autre) + nòt opsyonèl. Menm style
/// nwa ak salon yo. Retounen true si rapò a voye.
Future<bool> showReportSheet(
  BuildContext context, {
  required String title,
  String? reportedUserId,
  String? salonId,
  String? messageId,
}) async {
  final sent = await safeShowModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    guardKey: 'report-sheet',
    builder: (sheetContext) => _ReportSheet(
      title: title,
      reportedUserId: reportedUserId,
      salonId: salonId,
      messageId: messageId,
    ),
  );
  return sent == true;
}

class _ReportSheet extends StatefulWidget {
  const _ReportSheet({
    required this.title,
    this.reportedUserId,
    this.salonId,
    this.messageId,
  });

  final String title;
  final String? reportedUserId;
  final String? salonId;
  final String? messageId;

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  ReportReason? _reason;
  final TextEditingController _note = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() => _sending = true);
    try {
      await ReportService.instance.report(
        reason: reason,
        reportedUserId: widget.reportedUserId,
        salonId: widget.salonId,
        messageId: widget.messageId,
        details: _note.text,
      );
      if (!mounted) return;
      salonSnack(context, salonT('reportSent'));
      safePop(context, true);
    } on ReportException catch (e) {
      if (!mounted) return;
      setState(() => _sending = false);
      salonSnack(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sending = false);
      salonSnack(context, salonT('reportRefused'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(18, 0, 18, 14 + bottom),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
          decoration: BoxDecoration(
            color: salonCard,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.flag_outlined,
                      color: KenDesign.danger, size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontFamily: KenDesign.sans,
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              for (final reason in ReportReason.values)
                Material(
                  color: Colors.transparent,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      _reason == reason
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: _reason == reason ? salonBlue : Colors.white38,
                      size: 22,
                    ),
                    title: Text(
                      salonT(reason.labelKey),
                      style: const TextStyle(
                        fontFamily: KenDesign.sans,
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: _sending
                        ? null
                        : () => setState(() => _reason = reason),
                  ),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                maxLength: ReportLogic.maxDetailsLength,
                maxLines: 3,
                minLines: 1,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: salonT('reportNoteHint'),
                  hintStyle: const TextStyle(color: Colors.white38),
                  counterStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: const Color(0xFF26262E),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  key: const ValueKey('report-send'),
                  style: FilledButton.styleFrom(
                    backgroundColor: KenDesign.danger,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: const Color(0xFF26262E),
                    disabledForegroundColor: Colors.white38,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _reason == null || _sending ? null : _send,
                  child: Text(
                    salonT('reportSend'),
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
