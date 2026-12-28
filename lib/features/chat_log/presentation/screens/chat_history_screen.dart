import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/network/api_failure.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/ami_sheet.dart';
import '../../../../core/widgets/dust_burst.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../device/presentation/widgets/rename_device_dialog.dart';
import '../../application/chat_list_controller.dart';
import '../../data/models/chat_summary.dart';
import '../../data/models/sync_result.dart';
import '../widgets/delete_chat_dialog.dart';
import '../widgets/chat_error_view.dart';

class ChatHistoryScreen extends ConsumerStatefulWidget {
  const ChatHistoryScreen({required this.deviceId, this.deviceName, super.key});

  final String deviceId;
  final String? deviceName;

  @override
  ConsumerState<ChatHistoryScreen> createState() => _ChatHistoryScreenState();
}

class _ChatHistoryScreenState extends ConsumerState<ChatHistoryScreen>
    with SingleTickerProviderStateMixin {
  static const double _loadMoreThreshold = 240;
  static const double _faceHeight = 134;
  static const double _smallFaceHeight = 74;

  late final _provider = chatListProvider(widget.deviceId);
  final _scrollController = ScrollController();
  late final AppLifecycleListener _lifecycle;

  bool _isSyncing = false;
  late String? _deviceName = widget.deviceName;

  final _face = RobotFaceController();
  bool _isFaceSmall = false;

  /// Chỉ những dòng có mặt ngay lúc mở mới trượt vào; dòng cuộn tới sau thì hiện luôn.
  bool _isEntering = true;

  // Chat vừa xóa tan thành chấm tại chỗ cũ, rồi chat bên dưới mới dồn lên.
  final _bodyKey = GlobalKey();
  Rect? _dustArea;
  int? _gapAboveId;
  double _gapHeight = 0;
  late final _gap = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 980),
  );

  // Giữ nguyên chỗ đang xem khi chat mới chèn vào phía trên: chat [_anchorId] làm mốc số 0 của
  // vùng cuộn, mọi thứ mới hơn nằm ở phía âm nên không đẩy được nó. null là mốc ở đầu trang.
  static const _headerKey = ValueKey('chat-list-header');
  static const _anchorKey = ValueKey('chat-list-anchor');
  final _listKey = GlobalKey();
  final _tileContexts = <int, BuildContext>{};
  int? _anchorId;

  /// Hoàn thành khi danh sách hết trôi, hoặc khi màn hình đóng.
  Completer<void>? _idle;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (ModalRoute.isCurrentOf(context) ?? true) unawaited(_autoSync());
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoSync());
  }

  @override
  void dispose() {
    if (_idle?.isCompleted == false) _idle!.complete();
    _lifecycle.dispose();
    _scrollController.dispose();
    _gap.dispose();
    _face.dispose();
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.userScrollDirection != ScrollDirection.idle &&
        position.extentAfter < _loadMoreThreshold) {
      unawaited(ref.read(_provider.notifier).loadMore());
    }
    _resizeFace(position);
  }

  /// Danh sách quá ngắn thì không thu nhỏ: chỗ vừa thêm làm hết cuộn, robot sẽ co giãn liên tục.
  void _resizeFace(ScrollPosition position) {
    final isLong =
        position.extentBefore + position.extentAfter >
        2 * (_faceHeight - _smallFaceHeight);
    final isSmall = _isFaceSmall
        ? position.extentBefore > 2
        : position.extentBefore > 14 && isLong;
    if (isSmall != _isFaceSmall) setState(() => _isFaceSmall = isSmall);
  }

  /// Chờ dữ liệu đã lưu hiện ra trước, rồi mới đồng bộ ngầm. Máy chủ tự giới hạn 5 phút một lần.
  Future<void> _autoSync() async {
    if (!mounted) return;
    try {
      await ref.read(_provider.future);
    } on ApiFailure {
      return; // màn hình đang hiện lỗi và nút "Thử lại"
    }
    await _sync(auto: true);
  }

  Future<void> _sync({required bool auto}) async {
    if (!mounted || _isSyncing) return;
    setState(() => _isSyncing = true);
    _face.isBusy = true;
    try {
      final result = await ref
          .read(_provider.notifier)
          .sync(auto: auto, beforeShow: _untilIdle);
      if (result != null) _showMessage(_describe(result, auto: auto));
      if (mounted && result?.status == SyncStatus.updated) {
        if (!auto) Feel.play(FeelEvent.happy);
        _face
          ..flash(FaceMood.happy, const Duration(milliseconds: 1200))
          ..ripple();
      }
    } on ApiFailure catch (failure) {
      if (!auto) Feel.play(FeelEvent.error);
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSyncing = false);
      _face.isBusy = false;
    }
  }

  /// null là không cần báo gì: tự đồng bộ mà không có gì mới thì không làm phiền.
  static String? _describe(SyncResult result, {required bool auto}) {
    return switch (result.status) {
      SyncStatus.updated => 'Đã cập nhật',
      SyncStatus.partial =>
        'Còn ${result.pendingChats} đoạn chat chưa tải, kéo để thử lại',
      SyncStatus.noChange => auto ? null : 'Không có cuộc trò chuyện mới',
      SyncStatus.cooldown => auto ? null : 'Vừa cập nhật',
    };
  }

  void _showMessage(String? message) {
    if (message == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _retry() {
    ref.invalidate(_provider);
    unawaited(_autoSync());
  }

  Future<void> _rename() async {
    final name = await showRenameDeviceDialog(
      context,
      deviceId: widget.deviceId,
      currentName: _deviceName ?? '',
    );
    if (name == null || !mounted) return;
    setState(() => _deviceName = name);
    _showMessage('Đã đổi tên robot');
    Feel.play(FeelEvent.success);
    _face
      ..flash(FaceMood.love)
      ..ripple();
  }

  Future<void> _open(ChatSummary chat) async {
    await context.pushNamed(
      'chat-conversation',
      pathParameters: {'deviceId': widget.deviceId, 'chatId': '${chat.chatId}'},
      extra: chat.displayTitle,
    );
    if (mounted && chat.messageCount == null) {
      await ref.read(_provider.notifier).reloadChat(chat.chatId);
    }
  }

  Future<void> _showActions(ChatSummary chat) async {
    final delete = await showAmiSheet<bool>(
      context,
      isDismissible: true,
      builder: (sheet) => _ChatActions(chat: chat),
    );
    if (delete != true || !mounted) return;
    final area = _areaOf(chat.chatId);
    _face.flash(FaceMood.wow);
    final deleted = await showDeleteChatDialog(
      context,
      deviceId: widget.deviceId,
      chat: chat,
    );
    if (!deleted || !mounted) return;
    _showMessage('Đã xóa cuộc trò chuyện');
    Feel.play(FeelEvent.dust);
    _face.flash(FaceMood.happy, const Duration(milliseconds: 1900));
    if (area != null) _dissolve(chat.chatId, area);
    // Danh sách ngắn hơn màn hình thì không cuộn được nữa để tải chat cũ hơn.
    await WidgetsBinding.instance.endOfFrame;
    if (mounted &&
        _scrollController.hasClients &&
        _scrollController.position.extentAfter < _loadMoreThreshold) {
      await ref.read(_provider.notifier).loadMore();
    }
  }

  /// Vị trí của một dòng trong phần thân trang; null nếu dòng đó không nằm trọn trên màn hình.
  Rect? _areaOf(int chatId) {
    final body = _bodyKey.currentContext?.findRenderObject();
    final tileContext = _tileContexts[chatId];
    if (body is! RenderBox || tileContext == null || !tileContext.mounted) {
      return null;
    }
    final tile = tileContext.findRenderObject();
    if (tile is! RenderBox || !tile.attached || !tile.hasSize) return null;
    final area = tile.localToGlobal(Offset.zero, ancestor: body) & tile.size;
    return area.top >= 0 && area.bottom <= body.size.height ? area : null;
  }

  void _dissolve(int chatId, Rect area) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    // Mã chat giảm dần theo danh sách, nên chat cũ hơn gần nhất chính là dòng ngay bên dưới.
    final next = ref
        .read(_provider)
        .value
        ?.items
        .where((chat) => chat.chatId < chatId)
        .firstOrNull;
    setState(() {
      _dustArea = area.deflate(4);
      // Dòng làm mốc phải đứng yên để không làm nhảy chỗ đang xem.
      _gapAboveId = next == null || next.chatId == _anchorId
          ? null
          : next.chatId;
      _gapHeight = area.height;
    });
    unawaited(_gap.forward(from: 0));
  }

  /// Đổi vị trí khi danh sách đang trôi sẽ làm nó giật, nên chờ dừng hẳn.
  Future<void> _untilIdle() async {
    if (!mounted || !_scrollController.hasClients) return;
    final scrolling = _scrollController.position.isScrollingNotifier;
    if (!scrolling.value) return;
    final idle = _idle = Completer<void>();
    void onChange() {
      if (!scrolling.value && !idle.isCompleted) idle.complete();
    }

    scrolling.addListener(onChange);
    await idle.future;
    if (!mounted) return;
    scrolling.removeListener(onChange);
    await WidgetsBinding
        .instance
        .endOfFrame; // khung hình cuối phải vẽ xong mới đo được
  }

  /// Gọi ngay trước khi vẽ danh sách mới, lúc các chat cũ còn nằm trên màn hình.
  void _holdPosition(ChatListState? previous, ChatListState? next) {
    if (previous == null || next == null || !_scrollController.hasClients) {
      return;
    }
    final anchorGone =
        _anchorId != null &&
        !next.items.any((chat) => chat.chatId == _anchorId);
    if (!anchorGone &&
        previous.items.firstOrNull?.chatId == next.items.firstOrNull?.chatId) {
      return;
    }
    final position = _scrollController.position;
    if (position.extentBefore > 0) {
      final viewport = _listKey.currentContext?.findRenderObject();
      final stillListed = {for (final chat in next.items) chat.chatId};
      _tileContexts.removeWhere((_, context) => !context.mounted);
      for (final chat in previous.items) {
        final tile = _tileContexts[chat.chatId]?.findRenderObject();
        if (tile is! RenderBox || !tile.attached || !tile.hasSize) continue;
        final top = tile.localToGlobal(Offset.zero, ancestor: viewport).dy;
        if (top < 0 || !stillListed.contains(chat.chatId)) continue;
        _anchorId = chat.chatId;
        position.correctPixels(-top);
        return;
      }
    }
    _anchorId = null;
    position.correctPixels(0);
  }

  Widget _buildTile(ChatSummary chat, int index) {
    return Builder(
      key: ValueKey(chat.chatId),
      builder: (context) {
        _tileContexts[chat.chatId] = context;
        return AnimatedBuilder(
          animation: _gap,
          builder: (_, child) => Padding(
            padding: EdgeInsets.fromLTRB(16, _gapAbove(chat.chatId), 16, 0),
            child: child,
          ),
          child: _Entrance(
            order: index,
            isEnabled: _isEntering,
            child: _ChatTile(
              chat: chat,
              onTap: () => _open(chat),
              onShowActions: () => _showActions(chat),
            ),
          ),
        );
      },
    );
  }

  double _gapAbove(int chatId) {
    if (chatId != _gapAboveId || !_gap.isAnimating) return 0;
    const close = Interval(0.57, 1, curve: Curves.easeOutCubic);
    return _gapHeight * (1 - close.transform(_gap.value));
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      _provider,
      (previous, next) => _holdPosition(previous?.value, next.value),
    );
    final chats = ref.watch(_provider);
    final canSync = !_isSyncing && chats.hasValue;

    _face.mood = chats.hasError && !chats.isLoading
        ? FaceMood.error
        : FaceMood.idle;
    if (_isEntering && chats.hasValue) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _isEntering = false);
    }

    return AmiPage(
      title: 'Các cuộc trò chuyện',
      scrollsUnderBottom: true,
      actions: [
        IconButton(
          key: const Key('chat-history-sync'),
          tooltip: 'Kiểm tra cuộc trò chuyện mới',
          onPressed: canSync ? () => _sync(auto: false) : null,
          icon: _isSyncing
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync_rounded),
        ),
        const SizedBox(width: 8),
      ],
      body: Column(
        children: [
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 420),
            curve: Curves.easeOutCubic,
            height: _isFaceSmall ? _smallFaceHeight : _faceHeight,
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: RobotFace(controller: _face),
          ),
          Expanded(
            child: Stack(
              key: _bodyKey,
              fit: StackFit.expand,
              clipBehavior: Clip.none,
              children: [
                chats.when(
                  skipLoadingOnRefresh: false,
                  data: (data) => RefreshIndicator(
                    onRefresh: () {
                      Feel.play(FeelEvent.pull);
                      return _sync(auto: false);
                    },
                    child: _buildList(data),
                  ),
                  error: (error, _) => ChatErrorView(
                    title: 'Chưa tải được danh sách chat',
                    message: '$error',
                    onRetry: _retry,
                    retryKey: const Key('chat-history-retry'),
                  ),
                  loading: () => const Center(
                    child: CircularProgressIndicator(
                      key: Key('chat-history-loading'),
                    ),
                  ),
                ),
                if (_dustArea case final area?)
                  DustBurst(
                    key: ValueKey(area),
                    area: area,
                    onDone: () => setState(() => _dustArea = null),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList(ChatListState data) {
    final anchor = _anchorId == null
        ? -1
        : data.items.indexWhere((chat) => chat.chatId == _anchorId);
    final newer = anchor < 0
        ? const <ChatSummary>[]
        : data.items.sublist(0, anchor);
    final rest = anchor < 0 ? data.items : data.items.sublist(anchor);

    return CustomScrollView(
      key: _listKey,
      controller: _scrollController,
      center: anchor < 0 ? _headerKey : _anchorKey,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverToBoxAdapter(
          key: _headerKey,
          child: _DeviceHeader(
            title: _deviceName ?? widget.deviceId,
            onRename: _rename,
          ),
        ),
        if (anchor >= 0)
          // Nằm trước mốc nên xếp ngược từ mốc lên trên.
          SliverList.builder(
            itemCount: newer.length,
            itemBuilder: (context, index) =>
                _buildTile(newer[newer.length - 1 - index], index),
          ),
        if (data.items.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: _EmptyChats())
        else
          SliverList.builder(
            key: _anchorKey,
            itemCount: rest.length,
            itemBuilder: (context, index) => _buildTile(rest[index], index),
          ),
        if (data.isLoadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (data.loadMoreError != null)
          SliverToBoxAdapter(
            child: TextButton(
              onPressed: () =>
                  ref.read(_provider.notifier).loadMore(retry: true),
              child: Text(
                'Chưa tải được chat cũ hơn: ${data.loadMoreError} '
                'Chạm để thử lại.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        SliverToBoxAdapter(
          child: SizedBox(height: 12 + MediaQuery.paddingOf(context).bottom),
        ),
      ],
    );
  }
}

/// Trượt nhẹ lên lúc mở trang, dòng dưới vào sau dòng trên một chút.
class _Entrance extends StatefulWidget {
  const _Entrance({
    required this.order,
    required this.isEnabled,
    required this.child,
  });

  final int order;
  final bool isEnabled;
  final Widget child;

  @override
  State<_Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<_Entrance>
    with SingleTickerProviderStateMixin {
  static const _length = 460;
  static const _stagger = 50;

  late final int _delay = _stagger * widget.order.clamp(0, 8);
  late final _time = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _delay + _length),
    value: widget.isEnabled ? 0 : 1,
  );
  late final _progress = CurvedAnimation(
    parent: _time,
    curve: Interval(_delay / (_delay + _length), 1, curve: Curves.easeOutCubic),
  );
  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hasStarted) return;
    _hasStarted = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
    } else if (widget.isEnabled) {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _progress.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _progress,
    child: AnimatedBuilder(
      animation: _progress,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 26 * (1 - _progress.value)),
        child: child,
      ),
      child: widget.child,
    ),
  );
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.onTap,
    required this.onShowActions,
  });

  final ChatSummary chat;
  final VoidCallback onTap;
  final VoidCallback onShowActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final count = chat.messageCount;
    return Card(
      key: Key('chat-tile-${chat.chatId}'),
      margin: const EdgeInsets.only(bottom: 9),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Xóa cuộc trò chuyện'):
              onShowActions,
        },
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
          leading: DotGlyph(chat.chatId),
          title: Text(
            chat.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleMedium,
          ),
          subtitle: Text(
            '${count == null ? 'Chưa tải' : '$count tin nhắn'} · '
            '${_formatDate(chat.occurredAt)}',
            style: theme.textTheme.labelSmall,
          ),
          trailing: IconButton(
            key: Key('chat-menu-${chat.chatId}'),
            tooltip: 'Tùy chọn',
            onPressed: onShowActions,
            icon: const Icon(Icons.more_horiz_rounded),
          ),
          onTap: onTap,
          onLongPress: () {
            Feel.play(FeelEvent.hold);
            onShowActions();
          },
        ),
      ),
    );
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

class _ChatActions extends StatelessWidget {
  const _ChatActions({required this.chat});

  final ChatSummary chat;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              chat.displayTitle,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              key: const Key('chat-action-delete'),
              style: sheetButtonStyle(context, isDanger: true),
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Xóa cuộc trò chuyện'),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceHeader extends StatelessWidget {
  const _DeviceHeader({required this.title, required this.onRename});

  final String title;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(child: Text(title, style: text.headlineSmall)),
              IconButton(
                key: const Key('device-rename'),
                tooltip: 'Đổi tên robot',
                onPressed: onRename,
                iconSize: 19,
                icon: const Icon(Icons.edit_outlined),
              ),
            ],
          ),
          Text(
            'Cuộc trò chuyện sẽ hiện sau khi bạn nói xong',
            style: text.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Chưa có cuộc trò chuyện', style: text.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Kéo xuống để kiểm tra lại.',
              textAlign: TextAlign.center,
              style: text.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
