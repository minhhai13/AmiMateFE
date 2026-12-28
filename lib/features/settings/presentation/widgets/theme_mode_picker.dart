import 'package:flutter/material.dart';

import '../../../../core/theme/theme_reveal.dart';

/// Ba lựa chọn, ô đậm trượt tới lựa chọn đang dùng.
class ThemeModePicker extends StatelessWidget {
  const ThemeModePicker({
    super.key,
    required this.selected,
    required this.onSelected,
  });

  static const _options = [
    (ThemeMode.system, 'Hệ thống'),
    (ThemeMode.light, 'Sáng'),
    (ThemeMode.dark, 'Tối'),
  ];

  final ThemeMode selected;
  final void Function(ThemeMode mode, bool isDark) onSelected;

  void _select(BuildContext context, ThemeMode mode) {
    if (mode == selected) return;
    final isDark = switch (mode) {
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
      ThemeMode.light => false,
      ThemeMode.dark => true,
    };
    void change() => onSelected(mode, isDark);
    final reveal = ThemeReveal.maybeOf(context);
    final changesColor =
        isDark != (Theme.of(context).brightness == Brightness.dark);
    if (reveal == null || !changesColor) return change();
    final box = context.findRenderObject()! as RenderBox;
    reveal.run(box.localToGlobal(box.size.center(Offset.zero)), change);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final index = _options.indexWhere((option) => option.$1 == selected);
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(index - 1, 0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 420),
              curve: Curves.easeOutCubic,
              child: FractionallySizedBox(
                widthFactor: 1 / _options.length,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(15),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final (mode, label) in _options)
                Expanded(
                  child: Semantics(
                    selected: mode == selected,
                    inMutuallyExclusiveGroup: true,
                    child: Builder(
                      builder: (context) => TextButton(
                        key: Key('theme-${mode.name}'),
                        onPressed: () => _select(context, mode),
                        style: TextButton.styleFrom(
                          foregroundColor: mode == selected
                              ? colors.onPrimary
                              : colors.onSurface,
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          textStyle: theme.textTheme.titleMedium?.copyWith(
                            fontSize: 14.5,
                          ),
                        ),
                        child: Text(label, textAlign: TextAlign.center),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
