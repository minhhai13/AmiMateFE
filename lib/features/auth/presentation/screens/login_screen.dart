import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/face_form_page.dart';
import '../../application/auth_controller.dart';
import '../../data/models/auth_request.dart';
import '../widgets/auth_fields.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isSubmitting = authState.isSubmitting;

    return FaceFormPage(
      title: 'Chào mừng\nbạn trở lại',
      subtitle: 'Đăng nhập để quản lý robot và xem lịch sử hội thoại.',
      formKey: _formKey,
      children: [
        EmailField(
          key: const Key('login-email'),
          controller: _emailController,
          autofillHint: AutofillHints.username,
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Vui lòng nhập email.'
              : null,
        ),
        const SizedBox(height: 10),
        PasswordField(
          key: const Key('login-password'),
          controller: _passwordController,
          label: 'Mật khẩu',
          autofillHint: AutofillHints.password,
          onSubmitted: isSubmitting ? null : _submit,
          validator: (value) =>
              value.isEmpty ? 'Vui lòng nhập mật khẩu.' : null,
        ),
        AuthErrorText(authState.failureMessage),
        const SizedBox(height: 18),
        SubmitButton(
          key: const Key('login-submit'),
          label: 'Đăng nhập',
          isBusy: isSubmitting,
          onPressed: _submit,
        ),
        const SizedBox(height: 8),
        TextButton(
          key: const Key('login-forgot'),
          onPressed: isSubmitting
              ? null
              : () => _leaveTo(
                  AppRouteNames.forgotPassword,
                  extra: _emailController.text.trim(),
                ),
          child: const Text('Quên mật khẩu?'),
        ),
        TextButton(
          onPressed: isSubmitting
              ? null
              : () => _leaveTo(AppRouteNames.register),
          child: const Text('Chưa có tài khoản? Đăng ký'),
        ),
      ],
    );
  }

  void _leaveTo(String route, {Object? extra}) {
    ref.read(authControllerProvider.notifier).clearFailure();
    context.goNamed(route, extra: extra);
  }

  void _submit() {
    if (!_formKey.validateWithFace()) return;

    ref
        .read(authControllerProvider.notifier)
        .login(
          AuthRequest(
            email: _emailController.text.trim(),
            password: _passwordController.text,
          ),
        );
  }
}
