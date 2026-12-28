import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/feel/feel.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/face_form_page.dart';
import '../../application/auth_controller.dart';
import '../../application/code_request_controller.dart';
import '../widgets/auth_fields.dart';
import '../widgets/resend_code_button.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  static const _purpose = CodePurpose.resetPassword;

  final _formKey = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.initialEmail);
  final _code = TextEditingController();
  final _password = TextEditingController();

  /// Email đang chờ mã; null là đang ở bước nhập email.
  String? _verifying;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    if (!_formKey.validateWithFace()) return;
    final email = _email.text.trim();
    final sent = await ref
        .read(codeRequestProvider(_purpose).notifier)
        .send(email);
    if (sent && mounted) _enterCode();
  }

  /// Cũng dùng khi đã có mã mà màn hình này chưa biết, ví dụ mất mạng đúng lúc máy chủ trả lời.
  void _enterCode() {
    if (!_formKey.validateWithFace()) return;
    _clearErrors();
    _code.clear();
    setState(() => _verifying = _email.text.trim());
  }

  Future<void> _resend() async {
    _clearErrors();
    final sent = await ref
        .read(codeRequestProvider(_purpose).notifier)
        .send(_verifying!);
    if (!sent || !mounted) return;
    Feel.play(FeelEvent.success);
    _code.clear();
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã gửi mã mới')));
  }

  void _clearErrors() {
    ref.read(authControllerProvider.notifier).clearFailure();
    ref.read(codeRequestProvider(_purpose).notifier).clearFailure();
  }

  Future<void> _reset() async {
    if (ref.read(authControllerProvider).isSubmitting ||
        !_formKey.validateWithFace()) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final changed = await ref
        .read(authControllerProvider.notifier)
        .resetPassword(_verifying!, _code.text, _password.text);
    if (!changed || !mounted) return;
    Feel.play(FeelEvent.success);
    context.goNamed(AppRouteNames.login);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Đã đổi mật khẩu. Hãy đăng nhập bằng mật khẩu mới.'),
        ),
      );
  }

  /// Về màn hình đổi mật khẩu nếu mở từ đó, còn lại về đăng nhập.
  void _leave() {
    _clearErrors();
    context.canPop() ? context.pop() : context.goNamed(AppRouteNames.login);
  }

  void _editEmail() {
    _clearErrors();
    setState(() => _verifying = null);
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final request = ref.watch(codeRequestProvider(_purpose));
    final verifying = _verifying;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || auth.isSubmitting) return;
        verifying == null ? _leave() : _editEmail();
      },
      child: verifying == null
          ? FaceFormPage(
              key: const ValueKey('forgot-step-1'),
              appBarTitle: 'Quên mật khẩu',
              title: 'Lấy lại mật khẩu',
              subtitle:
                  'Nhập email của tài khoản. Chúng tôi sẽ gửi mã để bạn đặt '
                  'mật khẩu mới.',
              formKey: _formKey,
              children: [
                EmailField(
                  key: const Key('forgot-email'),
                  controller: _email,
                  onSubmitted: _sendCode,
                ),
                AuthErrorText(request.failureMessage),
                const SizedBox(height: 18),
                SubmitButton(
                  key: const Key('forgot-submit'),
                  label: 'Gửi mã',
                  isBusy: request.isSending,
                  onPressed: _sendCode,
                ),
                const SizedBox(height: 8),
                TextButton(
                  key: const Key('have-code'),
                  onPressed: request.isSending ? null : _enterCode,
                  child: const Text('Tôi đã có mã'),
                ),
                TextButton(
                  key: const Key('forgot-back'),
                  onPressed: request.isSending ? null : _leave,
                  child: Text(
                    context.canPop() ? 'Quay lại' : 'Quay lại đăng nhập',
                  ),
                ),
              ],
            )
          : FaceFormPage(
              key: const ValueKey('forgot-step-2'),
              appBarTitle: 'Quên mật khẩu',
              title: 'Đặt mật khẩu mới',
              subtitle:
                  'Nếu $verifying có tài khoản AmiMate, bạn sẽ nhận được '
                  'email có mã 6 số.',
              formKey: _formKey,
              children: [
                CodeField(key: const Key('forgot-code'), controller: _code),
                const SizedBox(height: 10),
                NewPasswordField(
                  key: const Key('forgot-password'),
                  controller: _password,
                  label: 'Mật khẩu mới',
                  onSubmitted: _reset,
                ),
                AuthErrorText(auth.failureMessage ?? request.failureMessage),
                const SizedBox(height: 18),
                SubmitButton(
                  key: const Key('forgot-reset'),
                  label: 'Đổi mật khẩu',
                  isBusy: auth.isSubmitting,
                  onPressed: _reset,
                ),
                const SizedBox(height: 8),
                ResendCodeButton(
                  purpose: _purpose,
                  enabled: !auth.isSubmitting,
                  onPressed: _resend,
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
