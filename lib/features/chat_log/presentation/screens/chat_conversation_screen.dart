import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/chat_conversation_controller.dart';
import '../../data/models/chat_message.dart';
import '../widgets/chat_error_view.dart';

/// Chat đã kết thúc nên không có thao tác làm mới; cuộn lên để xem tin cũ hơn.
class ChatConversationScreen extends StatelessWidget {
  const ChatConversationScreen({
    required this.deviceId,
    required this.chatId,
    this.title,
    super.key,
  });

  final String deviceId;

  /// null khi đường dẫn không chứa mã chat hợp lệ.
  final int? chatId;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final id = chatId;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          title ?? (id == null ? 'Đoạn chat' : 'Cuộc trò chuyện $id'),
        ),
      ),
      body: id == null
          ? const Center(child: Text('Không tìm thấy đoạn chat này.'))
          : _Conversation(conversation: (deviceId: deviceId, chatId: id)),
    );
  }
}

class _Conversation extends ConsumerStatefulWidget {
  const _Conversation({required this.conversation});

  final ChatConversationKey conversation;

  @override
  ConsumerState<_Conversation> createState() => _ConversationState();
}

class _ConversationState extends ConsumerState<_Conversation> {
  static const double _loadOlderThreshold = 240;

  late final _provider = chatConversationProvider(widget.conversation);
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.userScrollDirection != ScrollDirection.idle &&
        position.extentAfter < _loadOlderThreshold) {
      unawaited(ref.read(_provider.notifier).loadOlder());
    }
  }

  /// Tin trống bị ẩn nên một trang có thể không đủ lấp màn hình, và khi đó không cuộn để tải tiếp được.
  void _fillScreen() {
    if (!mounted) return;
    if (!_scrollController.hasClients ||
        _scrollController.position.maxScrollExtent <= 0) {
      unawaited(ref.read(_provider.notifier).loadOlder());
    }
  }

  @override
  Widget build(BuildContext context) {
    final conversation = ref.watch(_provider);
    final data = conversation.value;
    // Đang có nội dung thì giữ trên màn hình, kể cả khi tải lại hoặc tải lại bị lỗi.
    if (data != null) return _buildMessages(data);
    if (conversation.isLoading) {
      return const Center(
        child: CircularProgressIndicator(key: Key('chat-conversation-loading')),
      );
    }
    return ChatErrorView(
      title: 'Chưa tải được đoạn chat',
      message: '${conversation.error}',
      onRetry: ref.read(_provider.notifier).reload,
    );
  }

  Widget _buildMessages(ChatConversationState data) {
    final messages = data.items
        .where((message) => message.content.trim().isNotEmpty)
        .toList(growable: false);
    if (data.hasMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fillScreen());
    }
    if (messages.isEmpty && !data.hasMore) {
      return const Center(child: Text('Đoạn chat này không có nội dung.'));
    }
    final hasFooter = data.isLoadingOlder || data.loadOlderError != null;
    return ListView.builder(
      key: const Key('chat-conversation-messages'),
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
      itemCount: messages.length + (hasFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < messages.length) {
          return _MessageBubble(message: messages[index]);
        }
        if (data.isLoadingOlder) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return TextButton(
          onPressed: () => ref.read(_provider.notifier).loadOlder(retry: true),
          child: Text(
            'Chưa tải được tin cũ hơn: ${data.loadOlderError} '
            'Chạm để thử lại.',
            textAlign: TextAlign.center,
          ),
        );
      },
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final foreground = message.isUser ? colors.onPrimary : colors.onSurface;

    final bubble = Align(
      alignment: message.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.78,
        ),
        child: Container(
          key: Key('message-${message.messageId}'),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: message.isUser
                ? colors.primary
                : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(message.content, style: TextStyle(color: foreground)),
              const SizedBox(height: 4),
              Text(
                _formatTime(message.createdAt),
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: foreground.withAlpha(190)),
              ),
            ],
          ),
        ),
      ),
    );
    // Trên màn hình phân biệt bằng màu và vị trí; trình đọc màn hình cần được nghe tên.
    return MergeSemantics(
      child: Semantics(label: message.isUser ? 'Bạn' : 'Robot', child: bubble),
    );
  }

  static String _formatTime(DateTime value) {
    final local = value.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
