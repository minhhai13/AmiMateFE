import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_failure.dart';
import '../../application/chat_list_controller.dart';
import '../../data/models/chat_summary.dart';

/// Trả về true nếu cuộc trò chuyện đã bị xóa.
Future<bool> showDeleteChatDialog(
  BuildContext context, {
  required String deviceId,
  required ChatSummary chat,
}) async {
  final deleted = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _DeleteChatDialog(deviceId: deviceId, chat: chat),
  );
  return deleted ?? false;
}

class _DeleteChatDialog extends ConsumerStatefulWidget {
  const _DeleteChatDialog({required this.deviceId, required this.chat});

  final String deviceId;
  final ChatSummary chat;

  @override
  ConsumerState<_DeleteChatDialog> createState() => _DeleteChatDialogState();
}

class _DeleteChatDialogState extends ConsumerState<_DeleteChatDialog> {
  bool _isDeleting = false;
  String? _failure;

  Future<void> _delete() async {
    if (_isDeleting) return;
    setState(() {
      _isDeleting = true;
      _failure = null;
    });
    try {
      await ref
          .read(chatListProvider(widget.deviceId).notifier)
          .deleteChat(widget.chat.chatId);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _failure = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return PopScope(
      canPop: !_isDeleting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Xóa cuộc trò chuyện?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '“${widget.chat.displayTitle}” sẽ bị xóa vĩnh viễn, không thể '
              'khôi phục.\n\nRobot có thể vẫn nhớ một số điều đã nói.',
            ),
            if (_failure != null) ...[
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  _failure!,
                  key: const Key('delete-chat-error'),
                  style: TextStyle(color: error),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _isDeleting
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          TextButton(
            key: const Key('delete-chat-confirm'),
            onPressed: _isDeleting ? null : _delete,
            style: TextButton.styleFrom(foregroundColor: error),
            child: _isDeleting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Đang xóa',
                    ),
                  )
                : const Text('Xóa'),
          ),
        ],
      ),
    );
  }
}
