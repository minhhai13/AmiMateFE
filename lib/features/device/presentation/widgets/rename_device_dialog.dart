import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/api_failure.dart';
import '../../../../core/widgets/ami_sheet.dart';
import '../../application/device_controller.dart';

/// Trả về tên mới, hoặc null nếu tên không đổi.
Future<String?> showRenameDeviceDialog(
  BuildContext context, {
  required String deviceId,
  required String currentName,
}) => showAmiSheet<String>(
  context,
  builder: (_) =>
      _RenameDeviceDialog(deviceId: deviceId, currentName: currentName),
);

class _RenameDeviceDialog extends ConsumerStatefulWidget {
  const _RenameDeviceDialog({
    required this.deviceId,
    required this.currentName,
  });

  final String deviceId;
  final String currentName;

  @override
  ConsumerState<_RenameDeviceDialog> createState() =>
      _RenameDeviceDialogState();
}

class _RenameDeviceDialogState extends ConsumerState<_RenameDeviceDialog> {
  /// Bằng giới hạn của máy chủ.
  static const _maxLength = 50;

  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.currentName);
  bool _isSaving = false;
  String? _failure;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !_formKey.currentState!.validate()) return;
    final name = _name.text.trim();
    if (name == widget.currentName) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _isSaving = true;
      _failure = null;
    });
    String failure;
    try {
      final device = await ref
          .read(deviceRepositoryProvider)
          .rename(widget.deviceId, name);
      if (!mounted) return;
      if (ref.exists(deviceListProvider)) {
        ref.read(deviceListProvider.notifier).replace(device);
      }
      Navigator.of(context).pop(device.name);
      return;
    } on ApiFailure catch (error) {
      failure = error.message;
    } on FormatException catch (error) {
      failure = error.message;
    }
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      _failure = failure;
    });
  }

  static String? _validate(String? value) {
    final name = value?.trim() ?? '';
    if (name.isEmpty) return 'Vui lòng nhập tên robot.';
    if (name.length > _maxLength) {
      return 'Tên robot tối đa $_maxLength ký tự.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AmiSheetBody(
        title: 'Đổi tên robot',
        content: [
          const SizedBox(height: 6),
          Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  key: const Key('rename-name'),
                  controller: _name,
                  autofocus: true,
                  readOnly: _isSaving,
                  autocorrect: false, // tên riêng, bàn phím không được tự sửa
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: 'Tên robot',
                    helperText: 'Tên này chỉ hiển thị trong app.',
                    prefixIcon: Icon(Icons.smart_toy_outlined),
                  ),
                  validator: _validate,
                  onFieldSubmitted: (_) => _save(),
                ),
                if (_failure != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _failure!,
                      key: const Key('rename-error'),
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Hủy'),
          ),
          TextButton(
            key: const Key('rename-submit'),
            onPressed: _isSaving ? null : _save,
            child: _isSaving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      semanticsLabel: 'Đang lưu',
                    ),
                  )
                : const Text('Lưu'),
          ),
        ],
      ),
    );
  }
}
