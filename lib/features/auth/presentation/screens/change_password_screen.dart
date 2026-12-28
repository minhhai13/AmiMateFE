import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/face_form_page.dart';
import '../../application/auth_controller.dart';
import '../widgets/auth_fields.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  final _newFocus = FocusNode();
  final _againFocus = FocusNode();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _again.dispose();
    _newFocus.dispose();
    _againFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (ref.read(authControllerProvider).isSubmitting ||
        !_formKey.validateWithFace()) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final changed = await ref
        .read(authControllerProvider.notifier)
        .changePassword(_current.text, _new.text);
    if (!changed || !mounted) return;
    Feel.play(FeelEvent.success);
    context.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đã đổi mật khẩu. Các thiết bị khác đã đăng xuất.'),
        ),
      );
  }

  void _clearError() =>
      ref.read(authControllerProvider.notifier).clearFailure();

  void _forgot() {
    _clearError();
    context.pushNamed(AppRouteNames.forgotPassword);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || auth.isSubmitting) return;
        _clearError();
        context.pop();
      },
      child: FaceFormPage(
        appBarTitle: 'Đổi mật khẩu',
        title: 'Đổi mật khẩu',
        subtitle:
            'Điện thoại này vẫn đăng nhập. Các thiết bị khác sẽ bị đăng xuất.',
        formKey: _formKey,
        children: [
          PasswordField(
            key: const Key('change-current'),
            controller: _current,
            label: 'Mật khẩu hiện tại',
            autofillHint: AutofillHints.password,
            nextField: _newFocus,
            validator: (value) =>
                value.isEmpty ? 'Vui lòng nhập mật khẩu hiện tại.' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const Key('change-forgot'),
              onPressed: auth.isSubmitting ? null : _forgot,
              child: const Text('Quên mật khẩu?'),
            ),
          ),
          const SizedBox(height: 8),
          NewPasswordField(
            key: const Key('change-new'),
            controller: _new,
            label: 'Mật khẩu mới',
            differentFrom: _current,
            focusNode: _newFocus,
            nextField: _againFocus,
          ),
          const SizedBox(height: 10),
          PasswordField(
            key: const Key('change-again'),
            controller: _again,
            focusNode: _againFocus,
            label: 'Nhập lại mật khẩu mới',
            autofillHint: AutofillHints.newPassword,
            onSubmitted: _submit,
            validator: (value) =>
                value == _new.text ? null : 'Hai mật khẩu mới chưa giống nhau.',
          ),
          AuthErrorText(auth.failureMessage),
          const SizedBox(height: 18),
          SubmitButton(
            key: const Key('change-submit'),
            label: 'Đổi mật khẩu',
            isBusy: auth.isSubmitting,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
