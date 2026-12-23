import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/erase/erase_controller.dart';
import '../../../../core/erase/erase_progress_view.dart';
import '../../application/unclaim_controller.dart';
import '../../data/models/device_response.dart';

Future<EraseResult> showUnclaimDialog(
  BuildContext context,
  DeviceResponse device,
) async {
  final result = await showDialog<EraseResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UnclaimDialog(device: device),
  );
  return result ?? EraseResult.notFinished;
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

  /// null là chưa chọn: không chọn sẵn, vì chọn vội bên nào cũng có hại.
  bool? _deleteHistory;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // Nút chỉ bị khóa sau khi vẽ lại; phím Xong và nút bấm có thể đến cùng lúc.
    final deleteHistory = _deleteHistory;
    if (deleteHistory == null ||
        ref.read(unclaimControllerProvider).isSubmitting) {
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _missingPassword = 'Vui lòng nhập mật khẩu.');
      return;
    }
    setState(() => _missingPassword = null);
    final result = await ref
        .read(unclaimControllerProvider.notifier)
        .unclaim(
          widget.device.deviceId,
          _password.text,
          deleteHistory: deleteHistory,
        );
    if (result != EraseResult.notFinished && mounted) {
      Navigator.of(context).pop(result);
    }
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
              'nữa. Mã PIN được giữ để liên kết lại.\n\nBạn muốn làm gì với các '
              'cuộc trò chuyện và trí nhớ của robot?',
            ),
            const SizedBox(height: 8),
            RadioGroup<bool>(
              groupValue: _deleteHistory,
              onChanged: (value) {
                if (!state.isSubmitting) setState(() => _deleteHistory = value);
              },
              child: Column(
                children: [
                  RadioListTile<bool>(
                    key: const Key('unclaim-delete'),
                    value: true,
                    enabled: !state.isSubmitting,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Xóa vĩnh viễn'),
                    subtitle: const Text(
                      'Mọi cuộc trò chuyện và trí nhớ của robot sẽ bị xóa, '
                      'không thể khôi phục.',
                    ),
                  ),
                  RadioListTile<bool>(
                    key: const Key('unclaim-keep'),
                    value: false,
                    enabled: !state.isSubmitting,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Giữ lại'),
                    subtitle: const Text(
                      'Người liên kết robot sau sẽ xem được các cuộc trò '
                      'chuyện này.',
                    ),
                  ),
                ],
              ),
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
                errorMaxLines: 5,
              ),
            ),
            EraseProgressView(state),
          ],
        ),
        actions: [
          EraseCancelButton(
            state: state,
            onStop: ref.read(unclaimControllerProvider.notifier).stop,
          ),
          EraseSubmitButton(
            key: const Key('unclaim-submit'),
            state: state,
            label: 'Gỡ liên kết',
            onPressed: _deleteHistory == null ? null : _submit,
          ),
        ],
      ),
    );
  }
}
