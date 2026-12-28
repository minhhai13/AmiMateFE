import 'package:flutter/material.dart';

/// Bảng trượt từ dưới lên, thay cho hộp thoại giữa màn hình.
///
/// Mặc định phải bấm nút mới đóng được, vì hầu hết đều hỏi một việc cần quyết định.
Future<T?> showAmiSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  bool isDismissible = false,
}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  isDismissible: isDismissible,
  enableDrag: isDismissible,
  showDragHandle: isDismissible,
  builder: builder,
);

class AmiSheetBody extends StatelessWidget {
  const AmiSheetBody({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
  });

  final String title;
  final List<Widget> content;

  /// Luôn nhìn thấy, kể cả khi bàn phím mở và nội dung phải cuộn.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 26, 20, 4),
                child: DefaultTextStyle.merge(
                  style: theme.textTheme.bodyMedium,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          title,
                          style: theme.textTheme.headlineSmall,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...content,
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
              child: TextButtonTheme(
                data: TextButtonThemeData(style: sheetButtonStyle(context)),
                child: Row(
                  children: [
                    for (final (index, action) in actions.indexed) ...[
                      if (index > 0) const SizedBox(width: 10),
                      Expanded(child: action),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút viền trong bảng trượt; [isDanger] cho việc không thể hoàn tác.
ButtonStyle sheetButtonStyle(BuildContext context, {bool isDanger = false}) {
  final theme = Theme.of(context);
  final colors = theme.colorScheme;
  final color = isDanger ? colors.error : colors.onSurface;
  return TextButton.styleFrom(
    foregroundColor: color,
    minimumSize: const Size.fromHeight(54),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    textStyle: theme.textTheme.titleMedium,
  ).copyWith(
    side: WidgetStateProperty.resolveWith(
      (states) => BorderSide(
        color: isDanger && !states.contains(WidgetState.disabled)
            ? colors.error
            : colors.outlineVariant,
      ),
    ),
  );
}
