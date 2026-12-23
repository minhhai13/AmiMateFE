class ChatSummary {
  const ChatSummary({
    required this.chatId,
    required this.occurredAt,
    this.title,
    this.messageCount,
  });

  factory ChatSummary.fromJson(Map<String, dynamic> json) {
    if (json case {
      'chatId': final int chatId,
      'title': final String? title,
      'occurredAt': final String occurredAt,
      'messageCount': final int? messageCount,
    }) {
      return ChatSummary(
        chatId: chatId,
        title: title == null || title.trim().isEmpty ? null : title.trim(),
        occurredAt: DateTime.parse(occurredAt),
        messageCount: messageCount,
      );
    }
    throw const FormatException('Thông tin cuộc trò chuyện không hợp lệ.');
  }

  final int chatId;
  final String? title;
  final DateTime occurredAt;

  /// null khi máy chủ chưa tải được nội dung.
  final int? messageCount;

  String get displayTitle => title ?? 'Cuộc trò chuyện $chatId';
}
