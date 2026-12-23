import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/code_request_controller.dart';

/// "Gửi lại mã" kèm đếm ngược. Tính theo giờ thật, nên vẫn đúng khi app vừa ở dưới nền.
class ResendCodeButton extends ConsumerStatefulWidget {
  const ResendCodeButton({
    super.key,
    required this.purpose,
    required this.email,
    required this.enabled,
  });

  final CodePurpose purpose;
  final String email;
  final bool enabled;

  @override
  ConsumerState<ResendCodeButton> createState() => _ResendCodeButtonState();
}

class _ResendCodeButtonState extends ConsumerState<ResendCodeButton> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    final sent = await ref
        .read(codeRequestProvider(widget.purpose).notifier)
        .send(widget.email);
    if (!sent || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Đã gửi mã mới')));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(codeRequestProvider(widget.purpose));
    final seconds = state.secondsUntilResend;
    return TextButton(
      key: const Key('resend-code'),
      onPressed: widget.enabled && !state.isSending && seconds == 0
          ? _resend
          : null,
      child: Text(
        state.isSending
            ? 'Đang gửi...'
            : seconds > 0
            ? 'Gửi lại mã sau $seconds giây'
            : 'Gửi lại mã',
      ),
    );
  }
}
