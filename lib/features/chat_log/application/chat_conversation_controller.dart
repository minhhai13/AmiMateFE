import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../data/models/chat_message.dart';
import '../data/models/cursor_page.dart';
import 'chat_list_controller.dart';

typedef ChatConversationKey = ({String deviceId, int chatId});

/// Nội dung một đoạn chat. Tải được thì giữ trong RAM: mở lại hiện ngay bản đang giữ rồi mới đọc
/// lại, vì robot có thể đang nói. Tải lỗi thì không giữ, nên mở lại sẽ thử lại.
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
  });

  /// Mới nhất trước.
  final List<ChatMessage> items;
  final bool hasMore;
  final bool isLoadingOlder;
  final String? loadOlderError;
}

class ChatConversationController extends AsyncNotifier<ChatConversationState> {
  ChatConversationController(this.key);

  final ChatConversationKey key;
  Ref? _refreshing;

  @override
  Future<ChatConversationState> build() async {
    final ref = this.ref;
    final page = await ref
        .watch(chatRepositoryProvider)
        .getMessages(key.deviceId, key.chatId);
    keepChatsInMemory(ref);
    return ChatConversationState(items: page.items, hasMore: page.hasMore);
  }

  void reload() => ref.invalidateSelf();

  /// Đọc lại các tin mới nhất. Trả về true nếu có gì khác; null nếu đang có một lần đọc lại khác hoặc
  /// chưa có nội dung nào. Lỗi: giữ nguyên nội dung và ném [ApiFailure], 404 là chat không còn.
  Future<bool?> refresh() async {
    final ref = this.ref;
    if (!state.hasValue || identical(_refreshing, ref)) return null;
    _refreshing = ref;
    try {
      final page = await ref
          .read(chatRepositoryProvider)
          .getMessages(key.deviceId, key.chatId);
      if (!ref.mounted) return null;
      final current = state.requireValue;
      final (items, hasMore) = _merge(current, page);
      final hasChanged =
          items.length != current.items.length ||
          items.indexed.any(
            (e) =>
                e.$2.messageId != current.items[e.$1].messageId ||
                e.$2.content != current.items[e.$1].content,
          );
      if (hasChanged) {
        state = AsyncData(
          ChatConversationState(
            items: items,
            hasMore: hasMore,
            isLoadingOlder: current.isLoadingOlder,
            loadOlderError: current.loadOlderError,
          ),
        );
      }
      return hasChanged;
    } on ApiFailure {
      if (!ref.mounted) return null;
      rethrow;
    } finally {
      if (identical(_refreshing, ref)) _refreshing = null;
    }
  }

  /// Trang mới thay phần trùng mã tin, vì câu robot đang nói sẽ dài thêm. Trang mới không chạm phần
  /// đang có thì ở giữa còn tin chưa tải, nên thay tất cả thay vì để khuyết.
  static (List<ChatMessage>, bool) _merge(
    ChatConversationState current,
    CursorPage<ChatMessage> page,
  ) {
    if (!page.hasMore || page.items.isEmpty || current.items.isEmpty) {
      return (page.items, page.hasMore);
    }
    final oldest = page.items.last.messageId;
    if (current.items.first.messageId < oldest) return (page.items, true);
    final older = [
      for (final message in current.items)
        if (message.messageId < oldest) message,
    ];
    return (
      [...page.items, ...older],
      older.isEmpty ? page.hasMore : current.hasMore,
    );
  }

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
      ),
    );
    final before = current.items.last.messageId;
    CursorPage<ChatMessage>? page;
    String? error;
    try {
      page = await ref
          .read(chatRepositoryProvider)
          .getMessages(key.deviceId, key.chatId, before: before);
    } on ApiFailure catch (failure) {
      error = failure.message;
    }
    if (!ref.mounted) return;
    // Nội dung có thể vừa được đọc lại trong lúc chờ; chỉ ghép khi trang này vẫn nối tiếp.
    final latest = state.requireValue;
    final fits =
        latest.items.isNotEmpty && latest.items.last.messageId == before;
    state = AsyncData(
      ChatConversationState(
        items: [...latest.items, if (fits) ...?page?.items],
        hasMore: fits && page != null ? page.hasMore : latest.hasMore,
        loadOlderError: error,
      ),
    );
  }
}
