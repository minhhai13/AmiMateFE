import 'package:flutter/material.dart';

import 'erase_controller.dart';

/// Tiến độ trong hộp thoại; không hiện gì khi việc xóa xong ngay trong một lượt.
class EraseProgressView extends StatelessWidget {
  const EraseProgressView(this.state, {super.key});

  final EraseState state;

  @override
  Widget build(BuildContext context) {
    final remaining = state.remaining;
    if (!state.isSubmitting || remaining == null) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Semantics(
        liveRegion: true,
        child: Text(
          state.isStopping
              ? 'Đang dừng...'
              : 'Đang xóa, còn $remaining mục. Vui lòng giữ app mở.',
          key: const Key('erase-progress'),
        ),
      ),
    );
  }
}

/// "Hủy" khi chưa làm gì; "Dừng" khi đang xóa qua nhiều lượt.
class EraseCancelButton extends StatelessWidget {
  const EraseCancelButton({
    super.key,
    required this.state,
    required this.onStop,
  });

  final EraseState state;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    if (state.isSubmitting && state.remaining != null) {
      return TextButton(
        key: const Key('erase-stop'),
        onPressed: state.isStopping ? null : onStop,
        child: const Text('Dừng'),
      );
    }
    return TextButton(
      onPressed: state.isSubmitting
          ? null
          : () => Navigator.of(context).pop(false),
      child: const Text('Hủy'),
    );
  }
}

class EraseSubmitButton extends StatelessWidget {
  const EraseSubmitButton({
    super.key,
    required this.state,
    required this.label,
    required this.onPressed,
  });

  final EraseState state;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: state.isSubmitting ? null : onPressed,
      style: TextButton.styleFrom(
        foregroundColor: Theme.of(context).colorScheme.error,
      ),
      child: state.isSubmitting
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Đang xử lý',
              ),
            )
          : Text(label),
    );
  }
}
