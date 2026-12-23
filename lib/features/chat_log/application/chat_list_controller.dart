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

/// Mỗi hàm giữ lại `ref` lúc bắt đầu: Riverpod dùng lại controller sau khi dữ liệu bị xóa, nên chỉ
/// `ref` cũ mới cho biết kết quả đang chờ có còn dành cho dữ liệu hiện tại không.
class ChatListController extends AsyncNotifier<ChatListState> {
  ChatListController(this.deviceId);

  final String deviceId;
  Ref? _syncing;

  /// Trả lời đến muộn, được máy chủ gửi trước khi xóa, không được đưa các chat này trở lại.
  final _deletedIds = <int>{};

  @override
  Future<ChatListState> build() async {
    final ref = this.ref;
    final page = await ref.watch(chatRepositoryProvider).getChats(deviceId);
    keepChatsInMemory(ref);
    return ChatListState(items: page.items, hasMore: page.hasMore);
  }

  /// Nhờ máy chủ lấy chat mới. Trả về null nếu đang có một lần đồng bộ khác, hoặc danh sách
  /// này đã bị xóa. Lỗi: giữ nguyên dữ liệu và ném [ApiFailure] cho màn hình.
  ///
  /// [beforeShow] cho màn hình hoãn việc chèn chat mới, ví dụ đến khi danh sách hết trôi.
  Future<SyncResult?> sync({
    required bool auto,
    Future<void> Function()? beforeShow,
  }) async {
    final ref = this.ref;
    if (identical(_syncing, ref)) return null;
    _syncing = ref;
    try {
      final result = await ref
          .read(chatRepositoryProvider)
          .sync(deviceId, auto: auto);
      await beforeShow?.call();
      if (!ref.mounted) return null;
      _showFirstPage(ref, result.chats);
      return result;
    } on ApiFailure catch (failure) {
      if (!ref.mounted) return null;
      if (failure.statusCode != 404) rethrow;
      // Robot vừa bị gỡ, ví dụ trên điện thoại khác: không được xem chat của nó nữa.
      ref.invalidate(chatConversationProvider);
      ref.invalidateSelf();
      return null;
    } finally {
      if (identical(_syncing, ref)) _syncing = null;
    }
  }

  /// Sau một lần lỗi thì chỉ tải lại khi người dùng chạm [retry], không tự gọi theo mỗi lần cuộn.
  Future<void> loadMore({bool retry = false}) async {
    final ref = this.ref;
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
    if (page != null) _forgetStaleConversations(ref, page.items);
    state = AsyncData(
      ChatListState(
        items: page != null && fits
            ? _withoutDeleted([...latest.items, ...page.items])
            : latest.items,
        hasMore: page != null && fits ? page.hasMore : latest.hasMore,
        loadMoreError: error,
      ),
    );
  }

  /// Đọc lại một chat từ máy chủ, ví dụ sau khi mở chat "Chưa tải". Lỗi thì bỏ qua.
  Future<void> reloadChat(int chatId) async {
    final ref = this.ref;
    try {
      final page = await ref
          .read(chatRepositoryProvider)
          .getChats(deviceId, before: chatId + 1);
      final current = ref.mounted ? state.value : null;
      if (current == null) return;
      _forgetStaleConversations(ref, page.items);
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

  /// Xóa vĩnh viễn một chat. Lỗi: giữ nguyên danh sách và ném [ApiFailure].
  Future<void> deleteChat(int chatId) async {
    final ref = this.ref;
    try {
      await ref.read(chatRepositoryProvider).deleteChat(deviceId, chatId);
    } on ApiFailure catch (failure) {
      if (failure.statusCode != 404) rethrow; // 404: đã bị xóa từ trước
    }
    _deletedIds.add(chatId);
    if (!ref.mounted) return;
    ref.invalidate(
      chatConversationProvider((deviceId: deviceId, chatId: chatId)),
    );
    final current = state.value;
    if (current == null) return;
    final items = _withoutDeleted(current.items);
    if (items.isEmpty && current.hasMore) {
      ref.invalidateSelf(); // còn chat cũ hơn chưa tải
      return;
    }
    state = AsyncData(
      ChatListState(
        items: items,
        hasMore: current.hasMore,
        isLoadingMore: current.isLoadingMore,
        loadMoreError: current.loadMoreError,
      ),
    );
  }

  List<ChatSummary> _withoutDeleted(List<ChatSummary> chats) => [
    for (final chat in chats)
      if (!_deletedIds.contains(chat.chatId)) chat,
  ];

  void _showFirstPage(Ref ref, CursorPage<ChatSummary> page) {
    _forgetStaleConversations(ref, page.items);
    final current = state.value;
    final merged = mergeFirstPage(
      current?.items ?? const [],
      current?.hasMore ?? false,
      page,
    );
    state = AsyncData(
      ChatListState(
        items: _withoutDeleted(merged.items),
        hasMore: merged.hasMore,
        isLoadingMore: current?.isLoadingMore ?? false,
        loadMoreError: current?.loadMoreError,
      ),
    );
    keepChatsInMemory(ref);
  }

  /// Số tin của một chat bình thường không đổi. Nếu khác với nội dung đang giữ trong RAM thì nội
  /// dung đó đã cũ, lần xem tới phải tải lại.
  void _forgetStaleConversations(Ref ref, List<ChatSummary> fresh) {
    for (final chat in fresh) {
      final conversation = chatConversationProvider((
        deviceId: deviceId,
        chatId: chat.chatId,
      ));
      if (chat.messageCount == null || !ref.exists(conversation)) continue;
      final cached = ref.read(conversation).value;
      if (cached != null && !cached.matches(chat.messageCount!)) {
        ref.invalidate(conversation);
      }
    }
  }
}
