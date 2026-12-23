import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/models/chat_message.dart';
import '../data/models/cursor_page.dart';
import 'chat_list_controller.dart';

typedef ChatConversationKey = ({String deviceId, int chatId});

/// Nội dung một đoạn chat. Chat đã kết thúc không thay đổi, nên tải được thì giữ trong RAM và
/// mở lại không gọi máy chủ; tải lỗi thì không giữ, nên mở lại sẽ thử lại.
final chatConversationProvider = AsyncNotifierProvider.autoDispose
    .family<
      ChatConversationController,
      ChatConversationState,
      ChatConversationKey
    >(ChatConversationController.new, retry: (_, _) => null);

class ChatConversationState {
  const ChatConversationState({
    required this.items,
    required this.hasMore,
    this.isLoadingOlder = false,
    this.loadOlderError,
    this.expectedCount,
  });

  /// Mới nhất trước.
  final List<ChatMessage> items;
  final bool hasMore;
  final bool isLoadingOlder;
  final String? loadOlderError;

  /// Tổng số tin theo danh sách chat lúc tải; null nếu khi đó chưa biết.
  final int? expectedCount;

  /// Nội dung này có còn đúng khi danh sách báo chat có [messageCount] tin không.
  bool matches(int messageCount) =>
      hasMore ? expectedCount == messageCount : items.length == messageCount;
}

class ChatConversationController extends AsyncNotifier<ChatConversationState> {
  ChatConversationController(this.key);

  final ChatConversationKey key;

  @override
  Future<ChatConversationState> build() async {
    final ref = this.ref;
    final expectedCount = _countInList(ref);
    final page = await ref
        .watch(chatRepositoryProvider)
        .getMessages(key.deviceId, key.chatId);
    keepChatsInMemory(ref);
    return ChatConversationState(
      items: page.items,
      hasMore: page.hasMore,
      expectedCount: expectedCount,
    );
  }

  int? _countInList(Ref ref) {
    final list = chatListProvider(key.deviceId);
    if (!ref.exists(list)) return null;
    for (final chat in ref.read(list).value?.items ?? const []) {
      if (chat.chatId == key.chatId) return chat.messageCount;
    }
    return null;
  }

  void reload() => ref.invalidateSelf();

  /// Sau một lần lỗi thì chỉ tải lại khi người dùng chạm [retry], không tự gọi theo mỗi lần cuộn.
  Future<void> loadOlder({bool retry = false}) async {
    final ref = this.ref;
    final current = state.value;
    if (current?.loadOlderError != null && !retry) return;
    if (current == null || current.isLoadingOlder || !current.hasMore) return;

    state = AsyncData(
      ChatConversationState(
        items: current.items,
        hasMore: true,
        isLoadingOlder: true,
        expectedCount: current.expectedCount,
      ),
    );
    CursorPage<ChatMessage>? page;
    String? error;
    try {
      page = await ref
          .read(chatRepositoryProvider)
          .getMessages(
            key.deviceId,
            key.chatId,
            before: current.items.last.messageId,
          );
    } on ApiFailure catch (failure) {
      error = failure.message;
    }
    if (!ref.mounted) return;
    state = AsyncData(
      ChatConversationState(
        items: [...current.items, ...?page?.items],
        hasMore: page?.hasMore ?? true,
        loadOlderError: error,
        expectedCount: current.expectedCount,
      ),
    );
  }
}
