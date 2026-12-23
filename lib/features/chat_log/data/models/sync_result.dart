import 'chat_summary.dart';
import 'cursor_page.dart';

enum SyncStatus {
  updated('UPDATED'),
  noChange('NO_CHANGE'),
  cooldown('COOLDOWN'),
  partial('PARTIAL');

  const SyncStatus(this.code);

  final String code;
}

class SyncResult {
  const SyncResult({
    required this.status,
    required this.newChats,
    required this.pendingChats,
    required this.chats,
  });

  factory SyncResult.fromJson(Object? json) {
    if (json case {
      'status': final String code,
      'newChats': final int newChats,
      'pendingChats': final int pendingChats,
      'chats': final Object chats,
    }) {
      return SyncResult(
        status: SyncStatus.values.firstWhere(
          (status) => status.code == code,
          orElse: () => throw FormatException('Trạng thái lạ: $code'),
        ),
        newChats: newChats,
        pendingChats: pendingChats,
        chats: CursorPage.fromJson(chats, ChatSummary.fromJson),
      );
    }
    throw const FormatException('Kết quả đồng bộ không hợp lệ.');
  }

  final SyncStatus status;
  final int newChats;

  /// Số chat chưa tải được nội dung.
  final int pendingChats;

  /// Trang đầu của danh sách, luôn có kể cả khi không đồng bộ được gì.
  final CursorPage<ChatSummary> chats;
}
