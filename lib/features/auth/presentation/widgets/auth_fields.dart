import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class EmailField extends StatelessWidget {
  const EmailField({super.key, required this.controller, this.onSubmitted});

  final TextEditingController controller;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.emailAddress,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(
        labelText: 'Email',
        prefixIcon: Icon(Icons.email_outlined),
      ),
      validator: _validate,
    );
  }

  static String? _validate(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Vui lòng nhập email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Vui lòng nhập email hợp lệ.';
    }
    if (email.length > 255) return 'Email không được vượt quá 255 ký tự.';
    return null;
  }
}

class NewPasswordField extends StatelessWidget {
  const NewPasswordField({
    super.key,
    required this.controller,
    required this.label,
    this.differentFrom,
    this.focusNode,
    this.nextField,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;

  /// Mật khẩu hiện tại, để nhắc khi người dùng nhập lại đúng mật khẩu đó.
  final TextEditingController? differentFrom;
  final FocusNode? focusNode;

  /// Ô mà nút "Tiếp" trên bàn phím chuyển tới; null là ô cuối.
  final FocusNode? nextField;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return PasswordField(
      controller: controller,
      label: label,
      helperText: 'Từ 8 đến 72 ký tự.',
      autofillHint: AutofillHints.newPassword,
      focusNode: focusNode,
      nextField: nextField,
      onSubmitted: onSubmitted,
      validator: _validate,
    );
  }

  String? _validate(String password) {
    if (password.isEmpty) return 'Vui lòng nhập mật khẩu.';
    if (password.length < 8 || password.length > 72) {
      return 'Mật khẩu phải có từ 8 đến 72 ký tự.';
    }
    if (password == differentFrom?.text) {
      return 'Mật khẩu mới phải khác mật khẩu hiện tại.';
    }
    return null;
  }
}

/// Ô mật khẩu có nút hiện/ẩn.
class PasswordField extends StatefulWidget {
  const PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    required this.autofillHint,
    this.helperText,
    this.focusNode,
    this.nextField,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final String? Function(String password) validator;
  final String autofillHint;
  final String? helperText;
  final FocusNode? focusNode;

  /// Ô mà nút "Tiếp" trên bàn phím chuyển tới; null là ô cuối.
  final FocusNode? nextField;
  final VoidCallback? onSubmitted;

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _visible = false;

  @override
  Widget build(BuildContext context) {
    final onSubmitted = widget.onSubmitted;
    final nextField = widget.nextField;
    return TextFormField(
      controller: widget.controller,
      obscureText: !_visible,
      focusNode: widget.focusNode,
      textInputAction: nextField == null
          ? TextInputAction.done
          : TextInputAction.next,
      // Chỉ rõ ô kế tiếp, vì mặc định con trỏ dừng ở nút hiện/ẩn.
      onEditingComplete: nextField?.requestFocus,
      autofillHints: [widget.autofillHint],
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: widget.helperText,
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
          onPressed: () => setState(() => _visible = !_visible),
          icon: Icon(
            _visible
                ? Icons.visibility_off_outlined
                : Icons.visibility_outlined,
          ),
        ),
      ),
      validator: (value) => widget.validator(value ?? ''),
    );
  }
}

/// Nhận cả mã dán có khoảng trắng, ví dụ "123 456".
class CodeField extends StatelessWidget {
  const CodeField({super.key, required this.controller, this.onSubmitted});

  final TextEditingController controller;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      autofocus: true,
      keyboardType: TextInputType.number,
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      autofillHints: const [AutofillHints.oneTimeCode],
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(6),
      ],
      decoration: const InputDecoration(
        labelText: 'Mã 6 số',
        prefixIcon: Icon(Icons.pin_outlined),
      ),
      validator: (value) => (value ?? '').length == 6
          ? null
          : 'Vui lòng nhập đủ 6 số trong email.',
    );
  }
}

class AuthErrorText extends StatelessWidget {
  const AuthErrorText(this.message, {super.key});

  final String? message;

  @override
  Widget build(BuildContext context) {
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message!,
          key: const Key('auth-error'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}

class SubmitButton extends StatelessWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.isBusy,
    required this.onPressed,
  });

  final String label;
  final bool isBusy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return FilledButton(
      onPressed: isBusy ? null : onPressed,
      child: isBusy
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
                semanticsLabel: 'Đang xử lý',
              ),
            )
          : Text(label),
    );
  }
}
