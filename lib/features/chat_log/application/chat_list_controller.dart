import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/dio_provider.dart';
import '../../auth/application/auth_controller.dart';
import '../data/models/chat_summary.dart';
import '../data/models/cursor_page.dart';
import '../data/models/sync_result.dart';
import '../data/repositories/chat_repository.dart';
import 'chat_conversation_controller.dart';
import 'merge_chats.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(dioProvider));
});

/// Danh sách chat theo mã robot. Tải được thì giữ trong RAM đến khi đăng xuất hoặc gỡ robot
/// (xem [keepChatsInMemory]); tải lỗi thì không giữ, nên lần sau vào sẽ thử lại.
final chatListProvider = AsyncNotifierProvider.autoDispose
    .family<ChatListController, ChatListState, String>(
      ChatListController.new,
      retry: (_, _) => null,
    );

/// Chỉ giữ dữ liệu khi còn đăng nhập. Nếu không, màn hình đang đóng dở lúc đăng xuất sẽ để lại
/// dữ liệu cho tài khoản sau.
void keepChatsInMemory(Ref ref) {
  if (ref.mounted &&
      ref.read(authControllerProvider).status !=
          AuthSessionStatus.unauthenticated) {
    ref.keepAlive();
  }
}

/// Xóa mọi chat trong RAM.
void forgetAllChats(WidgetRef ref) {
  ref.invalidate(chatListProvider);
  ref.invalidate(chatConversationProvider);
}

class ChatListState {
  const ChatListState({
    required this.items,
    required this.hasMore,
    this.isLoadingMore = false,
    this.loadMoreError,
  });

  final List<ChatSummary> items;
  final bool hasMore;
  final bool isLoadingMore;
  final String? loadMoreError;
}

class ChatListController extends AsyncNotifier<ChatListState> {
  ChatListController(this.deviceId);

  final String deviceId;
  var _isSyncing = false;

  @override
  Future<ChatListState> build() async {
    final page = await ref.watch(chatRepositoryProvider).getChats(deviceId);
    keepChatsInMemory(ref);
    return ChatListState(items: page.items, hasMore: page.hasMore);
  }

  /// Nhờ máy chủ lấy chat mới. Trả về null nếu đang có một lần đồng bộ khác, hoặc danh sách
  /// này đã đóng. Lỗi: giữ nguyên dữ liệu và ném [ApiFailure] cho màn hình.
  Future<SyncResult?> sync({required bool auto}) async {
    if (_isSyncing) return null;
    _isSyncing = true;
    try {
      final result = await ref
          .read(chatRepositoryProvider)
          .sync(deviceId, auto: auto);
      if (!ref.mounted) return null;
      _showFirstPage(result.chats);
      return result;
    } finally {
      _isSyncing = false;
    }
  }

  /// Sau một lần lỗi thì chỉ tải lại khi người dùng chạm [retry], không tự gọi theo mỗi lần cuộn.
  Future<void> loadMore({bool retry = false}) async {
    final current = state.value;
    if (current?.loadMoreError != null && !retry) return;
    if (current == null || current.isLoadingMore || !current.hasMore) return;

    final before = current.items.last.chatId;
    state = AsyncData(
      ChatListState(
        items: current.items,
        hasMore: current.hasMore,
        isLoadingMore: true,
      ),
    );
    CursorPage<ChatSummary>? page;
    String? error;
    try {
      page = await ref
          .read(chatRepositoryProvider)
          .getChats(deviceId, before: before);
    } on ApiFailure catch (failure) {
      error = failure.message;
    }
    if (!ref.mounted) return;

    // Danh sách có thể vừa được thay trong lúc chờ; ghép trang này vào sẽ làm khuyết ở giữa.
    final latest = state.requireValue;
    final fits = latest.items.isNotEmpty && latest.items.last.chatId == before;
    state = AsyncData(
      ChatListState(
        items: page != null && fits
            ? [...latest.items, ...page.items]
            : latest.items,
        hasMore: page != null && fits ? page.hasMore : latest.hasMore,
        loadMoreError: error,
      ),
    );
  }

  /// Đọc lại một chat từ máy chủ, ví dụ sau khi mở chat "Chưa tải". Lỗi thì bỏ qua.
  Future<void> reloadChat(int chatId) async {
    try {
      final page = await ref
          .read(chatRepositoryProvider)
          .getChats(deviceId, before: chatId + 1);
      final current = ref.mounted ? state.value : null;
      if (current == null) return;
      final fresh = {for (final chat in page.items) chat.chatId: chat};
      state = AsyncData(
        ChatListState(
          items: [for (final chat in current.items) fresh[chat.chatId] ?? chat],
          hasMore: current.hasMore,
          isLoadingMore: current.isLoadingMore,
          loadMoreError: current.loadMoreError,
        ),
      );
    } on ApiFailure {
      // Danh sách cũ vẫn dùng được; lần đồng bộ sau sẽ cập nhật.
    }
  }

  void _showFirstPage(CursorPage<ChatSummary> page) {
    final current = state.value;
    if (current == null || current.items.isEmpty) {
      state = AsyncData(
        ChatListState(items: page.items, hasMore: page.hasMore),
      );
      keepChatsInMemory(ref);
      return;
    }
    _forgetChangedConversations(current.items, page.items);
    final merged = mergeFirstPage(current.items, current.hasMore, page);
    state = AsyncData(
      ChatListState(
        items: merged.items,
        hasMore: merged.hasMore,
        isLoadingMore: current.isLoadingMore,
        loadMoreError: current.loadMoreError,
      ),
    );
  }

  /// Số tin của một chat bình thường không đổi. Nếu đổi thì nội dung đang giữ đã cũ.
  void _forgetChangedConversations(
    List<ChatSummary> old,
    List<ChatSummary> fresh,
  ) {
    final oldCounts = {for (final chat in old) chat.chatId: chat.messageCount};
    for (final chat in fresh) {
      final before = oldCounts[chat.chatId];
      if (before != null && before != chat.messageCount) {
        ref.invalidate(
          chatConversationProvider((deviceId: deviceId, chatId: chat.chatId)),
        );
      }
    }
  }
}
