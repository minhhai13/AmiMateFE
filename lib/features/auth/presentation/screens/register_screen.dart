import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../application/auth_controller.dart';
import '../../application/code_request_controller.dart';
import '../../data/models/auth_request.dart';
import '../widgets/auth_fields.dart';
import '../widgets/auth_page.dart';
import '../widgets/resend_code_button.dart';

/// Hai bước trên một màn hình, để mật khẩu chỉ nằm trong bộ nhớ của màn hình này.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  static const _purpose = CodePurpose.register;

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _code = TextEditingController();

  /// Email đang chờ mã; null là đang ở bước nhập email và mật khẩu.
  String? _verifying;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_formKey.currentState!.validate()) return;
    final email = _email.text.trim();
    final sent = await ref
        .read(codeRequestProvider(_purpose).notifier)
        .send(email);
    if (!sent || !mounted) return;
    ref.read(authControllerProvider.notifier).clearFailure();
    _code.clear();
    setState(() => _verifying = email);
  }

  void _register() {
    if (ref.read(authControllerProvider).isSubmitting ||
        !_formKey.currentState!.validate()) {
      return;
    }
    ref
        .read(authControllerProvider.notifier)
        .register(
          AuthRequest(email: _verifying!, password: _password.text),
          _code.text,
        );
  }

  void _editEmail() {
    ref.read(authControllerProvider.notifier).clearFailure();
    setState(() => _verifying = null);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final request = ref.watch(codeRequestProvider(_purpose));
    final verifying = _verifying;

    if (verifying == null) {
      return AuthPage(
        key: const ValueKey('register-step-1'),
        appBarTitle: 'Tạo tài khoản',
        title: 'Bắt đầu cùng AmiMate',
        subtitle: 'Tạo tài khoản để kết nối với robot của bạn.',
        formKey: _formKey,
        children: [
          EmailField(key: const Key('register-email'), controller: _email),
          const SizedBox(height: 16),
          NewPasswordField(
            key: const Key('register-password'),
            controller: _password,
            label: 'Mật khẩu',
            onSubmitted: _sendCode,
          ),
          AuthErrorText(request.failureMessage),
          const SizedBox(height: 24),
          SubmitButton(
            key: const Key('register-submit'),
            label: 'Tiếp tục',
            isBusy: request.isSending,
            onPressed: _sendCode,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: request.isSending
                ? null
                : () => context.goNamed(AppRouteNames.login),
            child: const Text('Đã có tài khoản? Đăng nhập'),
          ),
        ],
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !auth.isSubmitting) _editEmail();
      },
      child: AuthPage(
        key: const ValueKey('register-step-2'),
        appBarTitle: 'Tạo tài khoản',
        title: 'Nhập mã xác minh',
        subtitle: 'Chúng tôi đã gửi email có mã 6 số tới $verifying.',
        formKey: _formKey,
        children: [
          CodeField(
            key: const Key('register-code'),
            controller: _code,
            onSubmitted: _register,
          ),
          AuthErrorText(auth.failureMessage ?? request.failureMessage),
          const SizedBox(height: 24),
          SubmitButton(
            key: const Key('register-verify'),
            label: 'Tạo tài khoản',
            isBusy: auth.isSubmitting,
            onPressed: _register,
          ),
          const SizedBox(height: 12),
          ResendCodeButton(
            purpose: _purpose,
            email: verifying,
            enabled: !auth.isSubmitting,
          ),
          TextButton(
            key: const Key('edit-email'),
            onPressed: auth.isSubmitting ? null : _editEmail,
            child: const Text('Sửa email'),
          ),
          const SizedBox(height: 8),
          Text(
            checkSpamHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
