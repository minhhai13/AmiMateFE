import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/unclaim_controller.dart';
import '../../data/models/device_response.dart';

/// Trả về true nếu robot đã được gỡ.
Future<bool> showUnclaimDialog(
  BuildContext context,
  DeviceResponse device,
) async {
  final removed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UnclaimDialog(device: device),
  );
  return removed ?? false;
}

class _UnclaimDialog extends ConsumerStatefulWidget {
  const _UnclaimDialog({required this.device});

  final DeviceResponse device;

  @override
  ConsumerState<_UnclaimDialog> createState() => _UnclaimDialogState();
}

class _UnclaimDialogState extends ConsumerState<_UnclaimDialog> {
  final _password = TextEditingController();
  String? _missingPassword;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Nút chỉ bị khóa sau khi vẽ lại; phím Xong và nút bấm có thể đến cùng lúc.
    if (ref.read(unclaimControllerProvider).isSubmitting) return;
    if (_password.text.isEmpty) {
      setState(() => _missingPassword = 'Vui lòng nhập mật khẩu.');
      return;
    }
    setState(() => _missingPassword = null);
    final removed = await ref
        .read(unclaimControllerProvider.notifier)
        .unclaim(widget.device.deviceId, _password.text);
    if (removed && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(unclaimControllerProvider);

    return PopScope(
      canPop: !state.isSubmitting,
      child: AlertDialog(
        scrollable: true,
        title: Text('Gỡ liên kết ${widget.device.name}?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tài khoản này sẽ không xem được các cuộc trò chuyện của robot '
              'nữa.\n\nMã PIN và các cuộc trò chuyện cũ được giữ lại, nên '
              'người liên kết robot sau sẽ xem được các cuộc trò chuyện cũ '
              'của bé.',
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('unclaim-password'),
              controller: _password,
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              enabled: !state.isSubmitting,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                labelText: 'Mật khẩu tài khoản',
                errorText: _missingPassword ?? state.failureMessage,
                errorMaxLines: 3,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: state.isSubmitting
                ? null
                : () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          TextButton(
            key: const Key('unclaim-submit'),
            onPressed: state.isSubmitting ? null : _submit,
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: state.isSubmitting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Gỡ liên kết'),
          ),
        ],
      ),
    );
  }
}
