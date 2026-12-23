import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/erase/erase_controller.dart';
import '../../../../core/erase/erase_progress_view.dart';
import '../../application/delete_account_controller.dart';

Future<EraseResult> showDeleteAccountDialog(BuildContext context) async {
  final result = await showDialog<EraseResult>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const _DeleteAccountDialog(),
  );
  return result ?? EraseResult.notFinished;
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() =>
      _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _password = TextEditingController();
  String? _missingPassword;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(deleteAccountControllerProvider).isSubmitting) return;
    if (_password.text.isEmpty) {
      setState(() => _missingPassword = 'Vui lòng nhập mật khẩu.');
      return;
    }
    setState(() => _missingPassword = null);
    final result = await ref
        .read(deleteAccountControllerProvider.notifier)
        .delete(_password.text);
    if (result != EraseResult.notFinished && mounted) {
      Navigator.of(context).pop(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(deleteAccountControllerProvider);
    return PopScope(
      canPop: !state.isSubmitting,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Xóa tài khoản?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Tài khoản, mọi cuộc trò chuyện và trí nhớ của các robot đang '
              'liên kết sẽ bị xóa vĩnh viễn, không thể khôi phục.\n\n'
              'Robot và mã PIN vẫn dùng lại được để liên kết với tài khoản '
              'khác.',
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('delete-account-password'),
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
            onStop: ref.read(deleteAccountControllerProvider.notifier).stop,
          ),
          EraseSubmitButton(
            key: const Key('delete-account-submit'),
            state: state,
            label: 'Xóa vĩnh viễn',
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
