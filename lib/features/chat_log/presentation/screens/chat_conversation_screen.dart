import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../application/chat_conversation_controller.dart';
import '../../data/models/chat_message.dart';
import '../widgets/chat_error_view.dart';
import '../widgets/report_message_sheet.dart';

/// Chat đã kết thúc nên không có thao tác làm mới; cuộn lên để xem tin cũ hơn.
class ChatConversationScreen extends StatefulWidget {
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
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen> {
  final _face = RobotFaceController();

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final id = widget.chatId;
    return RobotFaceScope(
      controller: _face,
      child: AmiPage(
        title:
            widget.title ?? (id == null ? 'Đoạn chat' : 'Cuộc trò chuyện $id'),
        scrollsUnderBottom: true,
        leadingFace: SizedBox(
          width: 70,
          height: 40,
          child: RobotFace(controller: _face),
        ),
        body: id == null
            ? const Center(child: Text('Không tìm thấy đoạn chat này.'))
            : _Conversation(
                conversation: (deviceId: widget.deviceId, chatId: id),
              ),
      ),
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

  /// Chỉ các tin có mặt lúc mở mới nảy ra; tin cuộn tới sau thì hiện luôn.
  bool _isEntering = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  /// Robot mấp máy miệng một chút lúc nội dung vừa hiện.
  void _finishEntering() {
    if (!mounted || !_isEntering) return;
    _isEntering = false;
    RobotFaceScope.maybeOf(context)?.talk(const Duration(milliseconds: 1100));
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

  Future<void> _report(ChatMessage message) async {
    final sent = await showReportMessageSheet(
      context,
      conversation: widget.conversation,
      messageId: message.messageId,
    );
    if (!sent || !mounted) return;
    Feel.play(FeelEvent.success);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Đã gửi báo cáo. Cảm ơn bạn.')),
    );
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
    if (_isEntering && messages.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _finishEntering());
    }
    final hasFooter = data.isLoadingOlder || data.loadOlderError != null;
    return ListView.builder(
      key: const Key('chat-conversation-messages'),
      controller: _scrollController,
      reverse: true,
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: messages.length + (hasFooter ? 1 : 0),
      itemBuilder: (context, index) {
        if (index < messages.length) {
          final message = messages[index];
          final older = index + 1 < messages.length
              ? messages[index + 1]
              : null;
          // Còn tin cũ hơn chưa tải thì chưa biết đây có phải tin đầu ngày không.
          final startsDay = older == null
              ? !data.hasMore
              : !_isSameDay(older.createdAt, message.createdAt);
          return Column(
            key: ValueKey(message.messageId),
            children: [
              if (startsDay) _DayLabel(message.createdAt),
              _MessageBubble(
                message: message,
                order: index,
                isEntering: _isEntering,
                onReport: message.isUser ? null : () => _report(message),
              ),
            ],
          );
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

bool _isSameDay(DateTime a, DateTime b) =>
    DateUtils.isSameDay(a.toLocal(), b.toLocal());

class _DayLabel extends StatelessWidget {
  const _DayLabel(this.day);

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final local = day.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(
        '${two(local.day)}/${two(local.month)}/${local.year}',
        style: Theme.of(context).textTheme.labelSmall,
      ),
    );
  }
}

class _MessageBubble extends StatefulWidget {
  const _MessageBubble({
    required this.message,
    required this.order,
    required this.isEntering,
    required this.onReport,
  });

  final ChatMessage message;

  /// 0 là tin mới nhất, nằm dưới cùng.
  final int order;
  final bool isEntering;

  /// null với tin của người dùng: chỉ báo cáo được lời của robot.
  final VoidCallback? onReport;

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble>
    with SingleTickerProviderStateMixin {
  late final _pop = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: 320 + 60 * widget.order.clamp(0, 8)),
    value: widget.isEntering ? 0 : 1,
  );
  late final _scale = CurvedAnimation(
    parent: _pop,
    curve: Interval(
      1 - 320 / _pop.duration!.inMilliseconds,
      1,
      curve: Curves.easeOutCubic,
    ),
  );
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pop.value = 1;
    } else if (widget.isEntering) {
      _pop.forward();
    }
  }

  @override
  void dispose() {
    _scale.dispose();
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final message = widget.message;
    final foreground = message.isUser ? colors.onPrimary : colors.onSurface;
    const round = Radius.circular(22);
    const corner = Radius.circular(6);

    final bubble = ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: MediaQuery.sizeOf(context).width * 0.78,
      ),
      child: FadeTransition(
        opacity: _scale,
        child: ScaleTransition(
          scale: Tween(begin: 0.86, end: 1.0).animate(_scale),
          alignment: message.isUser
              ? Alignment.bottomRight
              : Alignment.bottomLeft,
          child: Container(
            key: Key('message-${message.messageId}'),
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: BoxDecoration(
              color: message.isUser ? colors.primary : colors.surface,
              border: message.isUser
                  ? null
                  : Border.all(color: colors.outlineVariant),
              borderRadius: BorderRadius.only(
                topLeft: round,
                topRight: round,
                bottomLeft: message.isUser ? round : corner,
                bottomRight: message.isUser ? corner : round,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  message.content,
                  style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
                ),
                const SizedBox(height: 3),
                Text(
                  _formatTime(message.createdAt),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: foreground.withAlpha(190),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Trên màn hình phân biệt bằng màu và vị trí; trình đọc màn hình cần được nghe tên.
    final named = MergeSemantics(
      child: Semantics(label: message.isUser ? 'Bạn' : 'Robot', child: bubble),
    );
    final onReport = widget.onReport;
    if (onReport == null) {
      return Align(alignment: Alignment.centerRight, child: named);
    }
    return Row(
      children: [
        Flexible(
          child: GestureDetector(
            onLongPress: () {
              Feel.play(FeelEvent.hold);
              onReport();
            },
            child: named,
          ),
        ),
        IconButton(
          key: Key('message-menu-${message.messageId}'),
          tooltip: 'Báo cáo tin nhắn',
          onPressed: onReport,
          color: colors.onSurfaceVariant,
          iconSize: 20,
          icon: const Icon(Icons.more_horiz_rounded),
        ),
      ],
    );
  }

  static String _formatTime(DateTime value) {
    final local = value.toLocal();
    return '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }
}
