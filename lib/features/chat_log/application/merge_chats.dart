import '../data/models/chat_summary.dart';
import '../data/models/cursor_page.dart';

/// Hợp nhất trang đầu vừa nhận vào danh sách đang có, giữ lại các chat cũ hơn đã tải.
///
/// Trang đầu không chạm danh sách đang có nghĩa là ở giữa còn chat chưa tải, nên thay
/// cả danh sách thay vì để khuyết.
({List<ChatSummary> items, bool hasMore}) mergeFirstPage(
  List<ChatSummary> current,
  bool currentHasMore,
  CursorPage<ChatSummary> page,
) {
  if (page.hasMore && page.items.isNotEmpty) {
    final oldest = page.items.last.chatId;
    final overlaps =
        current.any((chat) => chat.chatId >= oldest) &&
        page.items.any((chat) => chat.chatId <= current.first.chatId);
    final older = current.where((chat) => chat.chatId < oldest).toList();
    if (overlaps && older.isNotEmpty) {
      return (items: [...page.items, ...older], hasMore: currentHasMore);
    }
  }
  return (items: page.items, hasMore: page.hasMore);
}
