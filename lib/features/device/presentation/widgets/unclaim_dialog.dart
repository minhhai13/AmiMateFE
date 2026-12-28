import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/erase/erase_controller.dart';
import '../../../../core/erase/erase_progress_view.dart';
import '../../../../core/widgets/ami_sheet.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../application/unclaim_controller.dart';
import '../../data/models/device_response.dart';

Future<EraseResult> showUnclaimDialog(
  BuildContext context,
  DeviceResponse device, {
  RobotFaceController? face,
}) async {
  final result = await showAmiSheet<EraseResult>(
    context,
    builder: (_) => _UnclaimDialog(device: device, face: face),
  );
  return result ?? EraseResult.notFinished;
}

class _UnclaimDialog extends ConsumerStatefulWidget {
  const _UnclaimDialog({required this.device, this.face});

  final DeviceResponse device;

  /// Khuôn mặt phía sau tắt dần từng chấm theo số mục đã xóa.
  final RobotFaceController? face;

  @override
  ConsumerState<_UnclaimDialog> createState() => _UnclaimDialogState();
}

class _UnclaimDialogState extends ConsumerState<_UnclaimDialog> {
  final _password = TextEditingController();
  String? _missingPassword;

  /// null là chưa chọn: không chọn sẵn, vì chọn vội bên nào cũng có hại.
  bool? _deleteHistory;

  /// Số mục lúc bắt đầu xóa.
  int? _total;

  void _dimFace(EraseState state) {
    final face = widget.face;
    final remaining = state.remaining;
    if (face == null) return;
    if (!state.isSubmitting || remaining == null) {
      _total = null;
      face.fade = 0;
      return;
    }
    final total = _total ??= remaining;
    face.fade = total == 0 ? 0 : 1 - remaining / total;
  }

  @override
  void dispose() {
    widget.face?.fade = 0;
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

  static ShapeBorder _optionShape(
    BuildContext context, {
    required bool isChosen,
  }) {
    final colors = Theme.of(context).colorScheme;
    return RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(
        color: isChosen ? colors.onSurface : colors.outlineVariant,
        width: 1.5,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(unclaimControllerProvider);
    ref.listen(unclaimControllerProvider, (_, next) => _dimFace(next));

    return PopScope(
      canPop: !state.isSubmitting,
      child: AmiSheetBody(
        title: 'Gỡ liên kết ${widget.device.name}?',
        content: [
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
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  shape: _optionShape(
                    context,
                    isChosen: _deleteHistory == true,
                  ),
                  title: const Text('Xóa vĩnh viễn'),
                  subtitle: const Text(
                    'Mọi cuộc trò chuyện và trí nhớ của robot sẽ bị xóa, '
                    'không thể khôi phục.',
                  ),
                ),
                const SizedBox(height: 9),
                RadioListTile<bool>(
                  key: const Key('unclaim-keep'),
                  value: false,
                  enabled: !state.isSubmitting,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  shape: _optionShape(
                    context,
                    isChosen: _deleteHistory == false,
                  ),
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
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              errorText: _missingPassword ?? state.failureMessage,
              errorMaxLines: 5,
            ),
          ),
          EraseProgressView(state),
        ],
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
