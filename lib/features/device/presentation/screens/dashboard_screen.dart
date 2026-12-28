import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/erase/erase_controller.dart';
import '../../../../core/network/api_failure.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../application/device_controller.dart';
import '../../data/models/device_response.dart';
import '../widgets/unclaim_dialog.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  static const _swipeDistance = 45.0;

  final _face = RobotFaceController();
  String? _selectedId;
  double _dragged = 0;

  /// 1 là robot mới đi vào từ bên phải, -1 là từ bên trái.
  int _direction = 1;

  @override
  void dispose() {
    _face.dispose();
    super.dispose();
  }

  int _indexIn(List<DeviceResponse> devices) {
    final index = devices.indexWhere((d) => d.deviceId == _selectedId);
    return index < 0 ? 0 : index;
  }

  void _select(List<DeviceResponse> devices, int index) {
    final current = _indexIn(devices);
    final next = index % devices.length;
    if (next == current) return;
    setState(() {
      _direction = index > current ? 1 : -1;
      _selectedId = devices[next].deviceId;
    });
    Feel.play(FeelEvent.swipe);
    _face.flash(FaceMood.wink, const Duration(milliseconds: 900));
  }

  void _endSwipe(List<DeviceResponse> devices, DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (_dragged.abs() < _swipeDistance && speed.abs() < 300) return;
    final forward = _dragged.abs() < _swipeDistance ? speed < 0 : _dragged < 0;
    _select(devices, _indexIn(devices) + (forward ? 1 : -1));
  }

  Future<void> _openClaim() async {
    final known = {
      for (final device in ref.read(deviceListProvider).value ?? const [])
        device.deviceId,
    };
    final claimed = await context.pushNamed<bool>(AppRouteNames.claimDevice);
    if (!mounted) return;
    await ref.read(deviceListProvider.notifier).reload();
    if (claimed != true || !mounted) return;
    final devices = ref.read(deviceListProvider).value ?? const [];
    final added = devices.where((d) => !known.contains(d.deviceId)).firstOrNull;
    if (added != null) setState(() => _selectedId = added.deviceId);
    Feel.play(FeelEvent.success);
    _face
      ..flash(FaceMood.love, const Duration(milliseconds: 2200))
      ..ripple();
  }

  Future<void> _unclaim(DeviceResponse device) async {
    final result = await showUnclaimDialog(context, device, face: _face);
    if (result == EraseResult.notFinished || !mounted) return;
    if (result == EraseResult.finished) Feel.play(FeelEvent.dust);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            result == EraseResult.finished
                ? 'Đã gỡ liên kết robot.'
                : 'Robot không còn liên kết với tài khoản này.',
          ),
        ),
      );
    await ref.read(deviceListProvider.notifier).reload();
  }

  static String _errorMessage(Object error) {
    if (error is ApiFailure) return error.message;
    return 'Không thể tải danh sách thiết bị. Vui lòng thử lại.';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deviceListProvider);
    _face.mood = state.when(
      loading: () => FaceMood.scan,
      error: (_, _) => FaceMood.error,
      data: (devices) => devices.isEmpty ? FaceMood.sleep : FaceMood.idle,
    );

    return AmiPage(
      title: 'Thiết bị của tôi',
      actions: [
        IconButton(
          key: const Key('dashboard-settings'),
          tooltip: 'Cài đặt',
          onPressed: () => context.pushNamed(AppRouteNames.settings),
          icon: const Icon(Icons.settings_outlined),
        ),
        const SizedBox(width: 8),
      ],
      body: RefreshIndicator(
        onRefresh: () {
          Feel.play(FeelEvent.pull);
          return ref.read(deviceListProvider.notifier).reload();
        },
        child: LayoutBuilder(
          builder: (context, space) => CustomScrollView(
            key: const Key('device-list'),
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                sliver: SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 520),
                      child: _buildContent(
                        state,
                        faceHeight: (space.maxHeight * 0.46).clamp(120, 342),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildContent(
    AsyncValue<List<DeviceResponse>> state, {
    required double faceHeight,
  }) {
    final face = SizedBox(
      height: faceHeight,
      child: RobotFace(controller: _face),
    );
    return state.when(
      loading: () => _Layout(
        top: [
          face,
          const SizedBox(height: 28),
          const Center(
            child: CircularProgressIndicator(key: Key('devices-loading')),
          ),
        ],
        bottom: [_addButton('Thêm thiết bị')],
      ),
      error: (error, _) => _Layout(
        top: [
          face,
          const _Heading('Chưa tải được thiết bị'),
          _Description(
            _errorMessage(error),
            key: const Key('devices-error-message'),
          ),
        ],
        bottom: [
          PrimaryButton(
            key: const Key('devices-retry'),
            label: 'Thử lại',
            icon: Icons.refresh_rounded,
            onPressed: () => ref.read(deviceListProvider.notifier).reload(),
          ),
          _addButton('Thêm thiết bị'),
        ],
      ),
      data: (devices) => devices.isEmpty
          ? _Layout(
              top: [
                face,
                const _Heading(
                  'Chưa có thiết bị nào',
                  key: Key('devices-empty-title'),
                ),
                const _Description(
                  'Liên kết robot AmiMate để bắt đầu xem lịch sử hội thoại.',
                ),
              ],
              bottom: [
                PrimaryButton(
                  key: const Key('dashboard-add-device'),
                  label: 'Thêm thiết bị đầu tiên',
                  icon: Icons.add_rounded,
                  onPressed: _openClaim,
                ),
              ],
            )
          : _buildRobot(devices, face),
    );
  }

  Widget _addButton(String label) => PressScale(
    child: OutlinedButton.icon(
      key: const Key('dashboard-add-device'),
      onPressed: _openClaim,
      icon: const Icon(Icons.add_rounded),
      label: Text(label),
    ),
  );

  Widget _buildRobot(List<DeviceResponse> devices, Widget face) {
    final index = _indexIn(devices);
    final device = devices[index];
    final hasMany = devices.length > 1;
    return _Layout(
      top: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: hasMany ? (_) => _dragged = 0 : null,
          onHorizontalDragUpdate: hasMany
              ? (details) => _dragged += details.primaryDelta ?? 0
              : null,
          onHorizontalDragEnd: hasMany
              ? (details) => _endSwipe(devices, details)
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              face,
              const SizedBox(height: 18),
              AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 320),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                layoutBuilder: (current, previous) =>
                    Stack(children: [...previous, ?current]),
                transitionBuilder: (child, animation) {
                  final isNew = child.key == ValueKey(device.deviceId);
                  return SlideTransition(
                    position: Tween(
                      begin: Offset((isNew ? 0.12 : -0.12) * _direction, 0),
                      end: Offset.zero,
                    ).animate(animation),
                    child: FadeTransition(opacity: animation, child: child),
                  );
                },
                child: _RobotInfo(
                  key: ValueKey(device.deviceId),
                  device: device,
                  onUnclaim: () => _unclaim(device),
                ),
              ),
            ],
          ),
        ),
      ],
      bottom: [
        if (hasMany)
          _RobotDots(
            devices: devices,
            index: index,
            onSelect: (next) => _select(devices, next),
          ),
        PrimaryButton(
          key: Key('device-${device.deviceId}'),
          label: 'Các cuộc trò chuyện',
          onPressed: () => context.pushNamed(
            AppRouteNames.chatHistory,
            pathParameters: {'deviceId': device.deviceId},
            extra: device.name,
          ),
        ),
        _addButton('Thêm thiết bị'),
      ],
    );
  }
}

/// Nội dung ở trên, các nút nằm sát đáy trong tầm ngón cái.
class _Layout extends StatelessWidget {
  const _Layout({required this.top, required this.bottom});

  final List<Widget> top;
  final List<Widget> bottom;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...top,
        const SizedBox(height: 16),
        const Spacer(),
        for (final (index, child) in bottom.indexed) ...[
          if (index > 0) const SizedBox(height: 10),
          child,
        ],
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 18),
    child: Text(text, style: Theme.of(context).textTheme.headlineMedium),
  );
}

class _Description extends StatelessWidget {
  const _Description(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 9),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}

class _RobotInfo extends StatelessWidget {
  const _RobotInfo({super.key, required this.device, required this.onUnclaim});

  final DeviceResponse device;
  final VoidCallback onUnclaim;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final claimedAt = device.claimedAt?.toLocal();
    final localizations = MaterialLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                device.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.headlineMedium,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text('ID ', style: text.labelSmall),
                  Flexible(
                    child: Text(device.deviceId, style: text.labelSmall),
                  ),
                ],
              ),
              if (claimedAt != null)
                Text(
                  'Đã kết nối ${localizations.formatShortDate(claimedAt)}'
                  ' · ${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(claimedAt))}',
                  style: text.labelSmall,
                ),
            ],
          ),
        ),
        PopupMenuButton<void>(
          key: Key('device-menu-${device.deviceId}'),
          tooltip: 'Tùy chọn',
          itemBuilder: (_) => [
            PopupMenuItem(
              onTap: onUnclaim,
              child: const Text('Gỡ liên kết robot'),
            ),
          ],
        ),
      ],
    );
  }
}

class _RobotDots extends StatelessWidget {
  const _RobotDots({
    required this.devices,
    required this.index,
    required this.onSelect,
  });

  final List<DeviceResponse> devices;
  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      alignment: WrapAlignment.center,
      children: [
        for (final (i, device) in devices.indexed)
          Semantics(
            button: true,
            selected: i == index,
            label: 'Robot ${i + 1}: ${device.name}',
            child: GestureDetector(
              key: Key('device-dot-${device.deviceId}'),
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelect(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 18,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 320),
                  curve: Curves.easeOutCubic,
                  width: i == index ? 26 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == index
                        ? colors.primary
                        : colors.onSurfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(9),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
