import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../feel/feel.dart';

/// Sáu ô số. Bên dưới vẫn là một ô nhập thường, nên dán mã, tự điền và trình đọc màn hình đều chạy.
class SixDigitField extends StatefulWidget {
  const SixDigitField({
    super.key,
    required this.controller,
    required this.label,
    required this.validator,
    this.autofocus = false,
    this.autofillHints,
    this.textInputAction,
    this.onChanged,
    this.onSubmitted,
  });

  static const _length = 6;
  static const _height = 58.0;

  final TextEditingController controller;
  final String label;
  final FormFieldValidator<String> validator;
  final bool autofocus;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onSubmitted;

  @override
  State<SixDigitField> createState() => _SixDigitFieldState();
}

class _SixDigitFieldState extends State<SixDigitField> {
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _count = widget.controller.text.length;
    widget.controller.addListener(_onCleared);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onCleared);
    super.dispose();
  }

  /// Trang tự xóa mã cũ, ví dụ sau khi gửi lại mã, thì đếm lại từ đầu.
  void _onCleared() {
    if (widget.controller.text.isEmpty) _count = 0;
  }

  /// Mỗi số một nốt cao dần; xóa bớt thì im.
  void _playDigit(int count) {
    if (count > _count) Feel.play(FeelEvent.digits[count - 1]);
    _count = count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Text(widget.label, style: theme.textTheme.bodySmall),
          ),
        ),
        Stack(
          children: [
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: SixDigitField._height,
              child: ExcludeSemantics(
                child: ValueListenableBuilder(
                  valueListenable: widget.controller,
                  builder: (_, value, _) => _Cells(value.text),
                ),
              ),
            ),
            Semantics(
              label: widget.label,
              child: TextSelectionTheme(
                data: const TextSelectionThemeData(
                  selectionColor: Colors.transparent,
                ),
                child: TextFormField(
                  controller: widget.controller,
                  autofocus: widget.autofocus,
                  showCursor: false,
                  // Cuộn thêm để bàn phím không che nút ngay bên dưới.
                  scrollPadding: const EdgeInsets.fromLTRB(20, 20, 20, 124),
                  keyboardType: TextInputType.number,
                  textInputAction: widget.textInputAction,
                  autofillHints: widget.autofillHints,
                  onChanged: (value) {
                    _playDigit(value.length);
                    widget.onChanged?.call(value);
                  },
                  onFieldSubmitted: widget.onSubmitted == null
                      ? null
                      : (_) => widget.onSubmitted!(),
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(SixDigitField._length),
                  ],
                  // Các ô bên dưới mới là chữ nhìn thấy.
                  style: const TextStyle(
                    color: Colors.transparent,
                    fontSize: 18,
                    height: 1,
                  ),
                  decoration: const InputDecoration(
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    contentPadding: EdgeInsets.fromLTRB(16, 20, 16, 20),
                  ),
                  validator: widget.validator,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Cells extends StatelessWidget {
  const _Cells(this.digits);

  final String digits;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      children: [
        for (var i = 0; i < SixDigitField._length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: i < digits.length
                      ? colors.onSurface
                      : colors.outlineVariant,
                  width: 1.5,
                ),
              ),
              child: Text(
                i < digits.length ? digits[i] : '',
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.4),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 22,
                  height: 1,
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
