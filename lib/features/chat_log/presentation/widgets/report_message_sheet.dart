import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_failure.dart';
import '../../../../core/widgets/ami_sheet.dart';
import '../../application/chat_conversation_controller.dart';
import '../../application/chat_list_controller.dart';
import '../../data/models/report_reason.dart';

/// Trả về true nếu báo cáo đã được gửi.
Future<bool> showReportMessageSheet(
  BuildContext context, {
  required ChatConversationKey conversation,
  required int messageId,
}) async {
  final sent = await showAmiSheet<bool>(
    context,
    builder: (_) =>
        _ReportMessageSheet(conversation: conversation, messageId: messageId),
  );
  return sent ?? false;
}

class _ReportMessageSheet extends ConsumerStatefulWidget {
  const _ReportMessageSheet({
    required this.conversation,
    required this.messageId,
  });

  final ChatConversationKey conversation;
  final int messageId;

  @override
  ConsumerState<_ReportMessageSheet> createState() =>
      _ReportMessageSheetState();
}

class _ReportMessageSheetState extends ConsumerState<_ReportMessageSheet> {
  ReportReason? _reason;
  bool _isSending = false;
  String? _failure;

  Future<void> _send() async {
    final reason = _reason;
    if (_isSending || reason == null) return;
    setState(() {
      _isSending = true;
      _failure = null;
    });
    try {
      await ref
          .read(chatRepositoryProvider)
          .reportMessage(
            widget.conversation.deviceId,
            widget.conversation.chatId,
            widget.messageId,
            reason,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _failure = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_isSending,
      child: AmiSheetBody(
        title: 'Báo cáo tin nhắn này?',
        content: [
          const Text(
            'Tin nhắn này và lý do bạn chọn sẽ được gửi tới AmiMate để xem xét. '
            'Các tin nhắn khác không bị gửi.',
          ),
          const SizedBox(height: 8),
          RadioGroup<ReportReason>(
            groupValue: _reason,
            onChanged: (reason) {
              if (!_isSending) setState(() => _reason = reason);
            },
            child: Column(
              children: [
                for (final reason in ReportReason.values)
                  RadioListTile<ReportReason>(
                    key: Key('report-reason-${reason.code}'),
                    value: reason,
                    enabled: !_isSending,
                    contentPadding: EdgeInsets.zero,
                    title: Text(reason.label, style: theme.textTheme.bodyLarge),
                  ),
              ],
            ),
          ),
          if (_failure != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                _failure!,
                key: const Key('report-error'),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            ),
          ],
        ],
        actions: [
          TextButton(
            onPressed: _isSending
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          TextButton(
            key: const Key('report-send'),
            onPressed: _isSending || _reason == null ? null : _send,
            child: _isSending
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Đang gửi',
                    ),
                  )
                : const Text('Gửi báo cáo'),
          ),
        ],
      ),
    );
  }
}
