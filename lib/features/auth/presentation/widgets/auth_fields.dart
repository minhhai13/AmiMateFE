import 'package:flutter/material.dart';

import '../../../../core/widgets/ami_controls.dart';
import '../../../../core/widgets/robot_face.dart';
import '../../../../core/widgets/six_digit_field.dart';

const checkSpamHint =
    'Không thấy email? Hãy xem cả mục Thư rác, và kiểm tra lại địa chỉ email.';

/// Báo cho robot biết ô nào đang được gõ. Không tham gia vào thứ tự chuyển ô.
class _FaceFocus extends StatelessWidget {
  const _FaceFocus({required this.onChange, required this.child});

  final void Function(RobotFaceController face, bool hasFocus) onChange;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: (hasFocus) {
        final face = context.mounted ? RobotFaceScope.maybeOf(context) : null;
        if (face != null) onChange(face, hasFocus);
      },
      child: child,
    );
  }
}

class EmailField extends StatefulWidget {
  const EmailField({
    super.key,
    required this.controller,
    this.onSubmitted,
    this.autofillHint = AutofillHints.email,
    this.validator = _validate,
  });

  final TextEditingController controller;
  final VoidCallback? onSubmitted;
  final String autofillHint;
  final FormFieldValidator<String> validator;

  static String? _validate(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'Vui lòng nhập email.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'Vui lòng nhập email hợp lệ.';
    }
    if (email.length > 255) return 'Email không được vượt quá 255 ký tự.';
    return null;
  }

  @override
  State<EmailField> createState() => _EmailFieldState();
}

class _EmailFieldState extends State<EmailField> {
  /// Mắt robot đi theo chữ đang gõ, từ trái sang phải.
  void _follow(RobotFaceController face) {
    final typed = (widget.controller.text.length / 4).clamp(0, 6);
    face.lookAt(Offset(typed - 3, 1.6));
  }

  @override
  Widget build(BuildContext context) {
    final onSubmitted = widget.onSubmitted;
    return _FaceFocus(
      onChange: (face, hasFocus) {
        if (!hasFocus) return face.blur(this);
        face.focus(this, FaceMood.idle);
        _follow(face);
      },
      child: TextFormField(
        controller: widget.controller,
        onChanged: (_) {
          final face = RobotFaceScope.maybeOf(context);
          if (face != null) _follow(face);
        },
        keyboardType: TextInputType.emailAddress,
        textInputAction: onSubmitted == null
            ? TextInputAction.next
            : TextInputAction.done,
        onFieldSubmitted: onSubmitted == null ? null : (_) => onSubmitted(),
        autofillHints: [widget.autofillHint],
        decoration: const InputDecoration(
          labelText: 'Email',
          prefixIcon: Icon(Icons.mail_outline_rounded),
        ),
        validator: widget.validator,
      ),
    );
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
  bool _hasFocus = false;

  /// Đang gõ thì robot nhắm mắt; bấm hiện mật khẩu thì hé một mắt.
  void _tellFace(RobotFaceController face) => _hasFocus
      ? face.focus(this, _visible ? FaceMood.peek : FaceMood.shut)
      : face.blur(this);

  void _toggle() {
    setState(() => _visible = !_visible);
    final face = RobotFaceScope.maybeOf(context);
    if (face != null) _tellFace(face);
  }

  @override
  Widget build(BuildContext context) {
    final onSubmitted = widget.onSubmitted;
    final nextField = widget.nextField;
    return _FaceFocus(
      onChange: (face, hasFocus) {
        _hasFocus = hasFocus;
        _tellFace(face);
      },
      child: TextFormField(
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
          prefixIcon: const Icon(Icons.lock_outline_rounded),
          suffixIcon: IconButton(
            tooltip: _visible ? 'Ẩn mật khẩu' : 'Hiện mật khẩu',
            onPressed: _toggle,
            icon: Icon(
              _visible
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
          ),
        ),
        validator: (value) => widget.validator(value ?? ''),
      ),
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
    return SixDigitField(
      controller: controller,
      label: 'Mã 6 số',
      autofocus: true,
      autofillHints: const [AutofillHints.oneTimeCode],
      textInputAction: onSubmitted == null
          ? TextInputAction.next
          : TextInputAction.done,
      onSubmitted: onSubmitted,
      validator: (value) => (value ?? '').length == 6
          ? null
          : 'Vui lòng nhập đủ 6 số trong email.',
    );
  }
}

class AuthErrorText extends StatefulWidget {
  const AuthErrorText(this.message, {super.key});

  final String? message;

  @override
  State<AuthErrorText> createState() => _AuthErrorTextState();
}

class _AuthErrorTextState extends State<AuthErrorText> {
  @override
  void didUpdateWidget(AuthErrorText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.message == null || widget.message == oldWidget.message) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) RobotFaceScope.maybeOf(context)?.fail();
    });
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    if (message == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14, left: 4, right: 4),
      child: Semantics(
        liveRegion: true,
        child: Text(
          message,
          key: const Key('auth-error'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ),
    );
  }
}

/// Nút gửi của các trang nhập liệu; khi chờ thì mắt robot đảo qua lại.
class SubmitButton extends StatefulWidget {
  const SubmitButton({
    super.key,
    required this.label,
    required this.isBusy,
    required this.onPressed,
    this.icon = Icons.arrow_forward_rounded,
  });

  final String label;
  final bool isBusy;
  final VoidCallback onPressed;
  final IconData icon;

  @override
  State<SubmitButton> createState() => _SubmitButtonState();
}

class _SubmitButtonState extends State<SubmitButton> {
  @override
  void didUpdateWidget(SubmitButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isBusy != widget.isBusy) {
      RobotFaceScope.maybeOf(context)?.isBusy = widget.isBusy;
    }
  }

  @override
  Widget build(BuildContext context) => PrimaryButton(
    label: widget.label,
    icon: widget.icon,
    isBusy: widget.isBusy,
    onPressed: widget.onPressed,
  );
}
