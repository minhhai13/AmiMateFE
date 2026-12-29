import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/network/api_failure.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../application/chat_conversation_controller.dart';
import '../../data/models/chat_message.dart';
import '../widgets/chat_error_view.dart';
import '../widgets/report_message_sheet.dart';

/// Tin mới nhất ở dưới cùng; cuộn lên để xem tin cũ hơn. Cuộc đang nói tự cập nhật; nút trên góc để
/// tự tay xem lời vừa nói.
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
  final _conversation = GlobalKey<_ConversationState>();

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
        actions: [
          if (id != null)
            IconButton(
              key: const Key('chat-conversation-refresh'),
              tooltip: 'Xem lời vừa nói',
              onPressed: () => _conversation.currentState?.refreshByHand(),
              icon: const Icon(Icons.sync_rounded),
            ),
          const SizedBox(width: 8),
        ],
        body: id == null
            ? const Center(child: Text('Không tìm thấy đoạn chat này.'))
            : _Conversation(
                key: _conversation,
                conversation: (deviceId: widget.deviceId, chatId: id),
              ),
      ),
    );
  }
}

class _Conversation extends ConsumerStatefulWidget {
  const _Conversation({required this.conversation, super.key});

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

  /// Robot tự ngắt sau 2 phút im lặng, nên tin mới nhất cũ hơn mức này là cuộc đã xong.
  static const _liveWindow = Duration(minutes: 3);
  late final Timer _live;

  /// Còn chạy là vừa bấm làm mới chưa tới 3 giây.
  Timer? _cooldown;
  late final AppLifecycleListener _lifecycle;

  // Đang đọc tin cũ thì tin mới không được làm nhảy chỗ đang xem: tin [_anchorId] làm mốc số 0 của
  // vùng cuộn, tin mới hơn nằm ở phía âm. null là mốc ở tin mới nhất.
  static const _bottomKey = ValueKey('messages-bottom');
  static const _anchorKey = ValueKey('messages-anchor');
  static const double _bottomGap = 16;
  final _tileContexts = <int, BuildContext>{};
  int? _anchorId;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _lifecycle = AppLifecycleListener(
      onResume: () => unawaited(_refresh(auto: true)),
    );
    _live = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isLive) unawaited(_refresh(auto: true));
    });
    // Có sẵn trong RAM thì hiện ngay rồi đọc lại; chưa có thì đang tự tải lần đầu.
    if (ref.read(_provider).hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _refresh(auto: true));
    }
  }

  /// Đang mở trước mắt người dùng và robot vừa nói xong chưa lâu.
  bool get _isLive {
    final appState = WidgetsBinding.instance.lifecycleState;
    if (appState != null && appState != AppLifecycleState.resumed) return false;
    final newest = ref.read(_provider).value?.items.firstOrNull;
    return newest != null &&
        DateTime.now().difference(newest.createdAt) < _liveWindow;
  }

  Future<void> refreshByHand() async {
    if (!ref.read(_provider).hasValue) return;
    if (_cooldown?.isActive ?? false) return _showMessage('Vừa cập nhật');
    _cooldown = Timer(const Duration(seconds: 3), () {});
    await _refresh(auto: false);
  }

  Future<void> _refresh({required bool auto}) async {
    if (!mounted) return;
    try {
      final hasChanged = await ref.read(_provider.notifier).refresh();
      if (!mounted || hasChanged == null) return;
      if (hasChanged) {
        RobotFaceScope.maybeOf(context)
            ?.talk(const Duration(milliseconds: 1100));
      } else if (!auto) {
        _showMessage('Chưa có gì mới');
      }
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      if (failure.statusCode == 404) return _leave();
      if (auto) return;
      Feel.play(FeelEvent.error);
      _showMessage(failure.message);
    }
  }

  /// Chat đã bị xóa, hoặc robot đã bị gỡ, trên điện thoại khác.
  void _leave() {
    final route = ModalRoute.of(context);
    final navigator = Navigator.of(context);
    _showMessage('Cuộc trò chuyện này không còn nữa');
    ref.invalidate(_provider);
    navigator.popUntil((r) => r == route || r.isFirst); // bảng đang mở, nếu có
    if (route != null && route.isCurrent) unawaited(navigator.maybePop());
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Gọi ngay trước khi vẽ nội dung mới, lúc các tin cũ còn nằm trên màn hình.
  void _holdPosition(
    ChatConversationState? previous,
    ChatConversationState? next,
  ) {
    if (previous == null || next == null || !_scrollController.hasClients) {
      return;
    }
    final position = _scrollController.position;
    if (position.extentBefore <= 0) {
      if (_anchorId != null) {
        _anchorId = null;
        position.correctPixels(0);
      }
      return;
    }
    final viewport = position.context.storageContext.findRenderObject();
    if (viewport is! RenderBox) return;
    final contents = {for (final m in next.items) m.messageId: m.content};
    _tileContexts.removeWhere((_, context) => !context.mounted);
    for (final message in previous.items) {
      // Tin đang dài thêm không làm mốc được.
      if (contents[message.messageId] != message.content) continue;
      final tile = _tileContexts[message.messageId]?.findRenderObject();
      if (tile is! RenderBox || !tile.attached || !tile.hasSize) continue;
      final bottom = tile
          .localToGlobal(Offset(0, tile.size.height), ancestor: viewport)
          .dy;
      final gap = viewport.size.height - bottom;
      if (gap < 0 || bottom <= 0) continue;
      _anchorId = message.messageId;
      position.correctPixels(-gap);
      return;
    }
  }

  /// Robot mấp máy miệng một chút lúc nội dung vừa hiện.
  void _finishEntering() {
    if (!mounted || !_isEntering) return;
    _isEntering = false;
    RobotFaceScope.maybeOf(context)?.talk(const Duration(milliseconds: 1100));
  }

  @override
  void dispose() {
    _live.cancel();
    _cooldown?.cancel();
    _lifecycle.dispose();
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
        _scrollController.position.maxScrollExtent <=
            _scrollController.position.minScrollExtent) {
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
    ref.listen(
      _provider,
      (previous, next) => _holdPosition(previous?.value, next.value),
    );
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
    final anchor = _anchorId == null
        ? -1
        : messages.indexWhere((message) => message.messageId == _anchorId);
    Widget tile(int index) => _buildTile(data, messages, index);

    return CustomScrollView(
      key: const Key('chat-conversation-messages'),
      controller: _scrollController,
      reverse: true,
      center: anchor < 0 ? _bottomKey : _anchorKey,
      slivers: [
        SliverToBoxAdapter(
          key: _bottomKey,
          child: SizedBox(
            height: _bottomGap + MediaQuery.paddingOf(context).bottom,
          ),
        ),
        if (anchor >= 0)
          // Nằm trước mốc nên xếp ngược từ mốc xuống dưới.
          SliverList.builder(
            itemCount: anchor,
            itemBuilder: (_, index) => tile(anchor - 1 - index),
          ),
        SliverList.builder(
          key: _anchorKey,
          itemCount: messages.length - (anchor < 0 ? 0 : anchor),
          itemBuilder: (_, index) => tile(index + (anchor < 0 ? 0 : anchor)),
        ),
        if (data.isLoadingOlder)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (data.loadOlderError != null)
          SliverToBoxAdapter(
            child: TextButton(
              onPressed: () =>
                  ref.read(_provider.notifier).loadOlder(retry: true),
              child: Text(
                'Chưa tải được tin cũ hơn: ${data.loadOlderError} '
                'Chạm để thử lại.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 8)),
      ],
    );
  }

  Widget _buildTile(
    ChatConversationState data,
    List<ChatMessage> messages,
    int index,
  ) {
    final message = messages[index];
    final older = index + 1 < messages.length ? messages[index + 1] : null;
    // Còn tin cũ hơn chưa tải thì chưa biết đây có phải tin đầu ngày không.
    final startsDay = older == null
        ? !data.hasMore
        : !_isSameDay(older.createdAt, message.createdAt);
    return Builder(
      key: ValueKey(message.messageId),
      builder: (context) {
        _tileContexts[message.messageId] = context;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              if (startsDay) _DayLabel(message.createdAt),
              _MessageBubble(
                message: message,
                order: index,
                isEntering: _isEntering,
                onReport: message.isUser ? null : () => _report(message),
              ),
            ],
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
