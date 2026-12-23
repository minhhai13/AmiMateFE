class ChatMessage {
  const ChatMessage({
    required this.messageId,
    required this.isUser,
    required this.content,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    if (json case {
      'messageId': final int messageId,
      'role': final String role && ('USER' || 'ASSISTANT'),
      'content': final String content,
      'createdAt': final String createdAt,
    }) {
      return ChatMessage(
        messageId: messageId,
        isUser: role == 'USER',
        content: content,
        createdAt: DateTime.parse(createdAt),
      );
    }
    throw const FormatException('Tin nhắn trả về không hợp lệ.');
  }

  final int messageId;

  /// true là lời của người dùng, false là lời của robot.
  final bool isUser;
  final String content;
  final DateTime createdAt;
}
