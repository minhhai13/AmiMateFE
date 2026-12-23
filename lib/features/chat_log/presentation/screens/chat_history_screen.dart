import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_failure.dart';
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

class _ChatHistoryScreenState extends ConsumerState<ChatHistoryScreen> {
  static const double _loadMoreThreshold = 240;

  late final _provider = chatListProvider(widget.deviceId);
  final _scrollController = ScrollController();
  late final AppLifecycleListener _lifecycle;

  bool _isSyncing = false;
  late String? _deviceName = widget.deviceName;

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
    super.dispose();
  }

  void _onScroll() {
    final position = _scrollController.position;
    if (position.userScrollDirection != ScrollDirection.idle &&
        position.extentAfter < _loadMoreThreshold) {
      unawaited(ref.read(_provider.notifier).loadMore());
    }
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
    try {
      final result = await ref
          .read(_provider.notifier)
          .sync(auto: auto, beforeShow: _untilIdle);
      if (result != null) _showMessage(_describe(result, auto: auto));
    } on ApiFailure catch (failure) {
      _showMessage(failure.message);
    } finally {
      if (mounted) setState(() => _isSyncing = false);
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
    final delete = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: ListTile(
          key: const Key('chat-action-delete'),
          leading: const Icon(Icons.delete_outline),
          title: const Text('Xóa cuộc trò chuyện'),
          textColor: Theme.of(context).colorScheme.error,
          iconColor: Theme.of(context).colorScheme.error,
          onTap: () => Navigator.of(sheet).pop(true),
        ),
      ),
    );
    if (delete != true || !mounted) return;
    final deleted = await showDeleteChatDialog(
      context,
      deviceId: widget.deviceId,
      chat: chat,
    );
    if (!deleted || !mounted) return;
    _showMessage('Đã xóa cuộc trò chuyện');
    // Danh sách ngắn hơn màn hình thì không cuộn được nữa để tải chat cũ hơn.
    await WidgetsBinding.instance.endOfFrame;
    if (mounted &&
        _scrollController.hasClients &&
        _scrollController.position.extentAfter < _loadMoreThreshold) {
      await ref.read(_provider.notifier).loadMore();
    }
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

  Widget _buildTile(ChatSummary chat) {
    return Builder(
      key: ValueKey(chat.chatId),
      builder: (context) {
        _tileContexts[chat.chatId] = context;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _ChatTile(
            chat: chat,
            onTap: () => _open(chat),
            onLongPress: () => _showActions(chat),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      _provider,
      (previous, next) => _holdPosition(previous?.value, next.value),
    );
    final chats = ref.watch(_provider);
    final canSync = !_isSyncing && chats.hasValue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Các cuộc trò chuyện'),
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
                : const Icon(Icons.sync),
          ),
        ],
      ),
      body: chats.when(
        skipLoadingOnRefresh: false,
        data: (data) => RefreshIndicator(
          onRefresh: () => _sync(auto: false),
          child: _buildList(data),
        ),
        error: (error, _) => ChatErrorView(
          title: 'Chưa tải được danh sách chat',
          message: '$error',
          onRetry: _retry,
          retryKey: const Key('chat-history-retry'),
        ),
        loading: () => const Center(
          child: CircularProgressIndicator(key: Key('chat-history-loading')),
        ),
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
                _buildTile(newer[newer.length - 1 - index]),
          ),
        if (data.items.isEmpty)
          const SliverFillRemaining(hasScrollBody: false, child: _EmptyChats())
        else
          SliverList.builder(
            key: _anchorKey,
            itemCount: rest.length,
            itemBuilder: (context, index) => _buildTile(rest[index]),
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
        const SliverToBoxAdapter(child: SizedBox(height: 12)),
      ],
    );
  }
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({
    required this.chat,
    required this.onTap,
    required this.onLongPress,
  });

  final ChatSummary chat;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final count = chat.messageCount;
    return Card(
      key: Key('chat-tile-${chat.chatId}'),
      clipBehavior: Clip.antiAlias,
      child: Semantics(
        customSemanticsActions: {
          const CustomSemanticsAction(label: 'Xóa cuộc trò chuyện'):
              onLongPress,
        },
        child: ListTile(
          leading: const CircleAvatar(child: Icon(Icons.chat_bubble_outline)),
          title: Text(
            chat.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${count == null ? 'Chưa tải' : '$count tin nhắn'} · '
            '${_formatDate(chat.occurredAt)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: onTap,
          onLongPress: onLongPress,
        ),
      ),
    );
  }

  static String _formatDate(DateTime value) {
    final local = value.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        'lúc ${two(local.hour)}:${two(local.minute)}';
  }
}

class _DeviceHeader extends StatelessWidget {
  const _DeviceHeader({required this.title, required this.onRename});

  final String title;
  final VoidCallback onRename;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: ListTile(
        leading: const Icon(Icons.smart_toy_outlined, color: Color(0xFF1677D2)),
        title: Row(
          children: [
            Flexible(child: Text(title)),
            IconButton(
              key: const Key('device-rename'),
              tooltip: 'Đổi tên robot',
              onPressed: onRename,
              iconSize: 20,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined),
            ),
          ],
        ),
        subtitle: const Text('Cuộc trò chuyện sẽ hiện sau khi bạn nói xong'),
      ),
    );
  }
}

class _EmptyChats extends StatelessWidget {
  const _EmptyChats();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.forum_outlined,
              size: 52,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'Chưa có cuộc trò chuyện',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'Kéo xuống để kiểm tra lại.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
