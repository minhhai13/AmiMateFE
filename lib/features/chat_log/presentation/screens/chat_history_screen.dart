import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/network/api_failure.dart';
import '../../application/chat_list_controller.dart';
import '../../data/models/chat_summary.dart';
import '../../data/models/sync_result.dart';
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

  /// Để đo vị trí từng chat trên màn hình khi có chat mới chèn vào phía trên.
  final _tileKeys = <int, GlobalKey>{};
  bool _isSyncing = false;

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
      final result = await ref.read(_provider.notifier).sync(auto: auto);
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

  double? _topOf(int chatId) {
    final box = _tileKeys[chatId]?.currentContext?.findRenderObject();
    return box is RenderBox && box.attached
        ? box.localToGlobal(Offset.zero).dy
        : null;
  }

  /// Có chat mới chèn lên trên khi đang cuộn dở: giữ nguyên chỗ đang xem.
  void _holdPosition(ChatListState? previous, ChatListState? next) {
    if (previous == null ||
        next == null ||
        previous.items.isEmpty ||
        next.items.isEmpty ||
        previous.items.first.chatId == next.items.first.chatId ||
        !_scrollController.hasClients ||
        _scrollController.offset <= 0) {
      return;
    }
    for (final chat in previous.items) {
      final before = _topOf(chat.chatId);
      if (before == null || before < 0) continue;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final after = mounted ? _topOf(chat.chatId) : null;
        if (after != null && after != before) {
          _scrollController.position.correctBy(after - before);
          _scrollController.position.notifyListeners();
        }
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      _provider,
      (previous, next) => _holdPosition(previous?.value, next.value),
    );
    final chats = ref.watch(_provider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Các cuộc trò chuyện'),
        actions: [
          IconButton(
            key: const Key('chat-history-sync'),
            tooltip: 'Kiểm tra cuộc trò chuyện mới',
            onPressed: _isSyncing ? null : () => _sync(auto: false),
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
          child: CustomScrollView(
            controller: _scrollController,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: _DeviceHeader(
                  title: widget.deviceName ?? widget.deviceId,
                ),
              ),
              if (data.items.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyChats(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  sliver: SliverList.builder(
                    itemCount: data.items.length,
                    itemBuilder: (context, index) {
                      final chat = data.items[index];
                      return KeyedSubtree(
                        key: _tileKeys.putIfAbsent(chat.chatId, GlobalKey.new),
                        child: _ChatTile(chat: chat, onTap: () => _open(chat)),
                      );
                    },
                  ),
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
            ],
          ),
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
}

class _ChatTile extends StatelessWidget {
  const _ChatTile({required this.chat, required this.onTap});

  final ChatSummary chat;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final count = chat.messageCount;
    return Card(
      key: Key('chat-tile-${chat.chatId}'),
      clipBehavior: Clip.antiAlias,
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
  const _DeviceHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: ListTile(
        leading: const Icon(Icons.smart_toy_outlined, color: Color(0xFF1677D2)),
        title: Text(title),
        subtitle: const Text('Cuộc trò chuyện sẽ hiện sau khi bé nói xong'),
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
