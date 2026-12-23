import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import 'auth_controller.dart';

enum CodePurpose { register, resetPassword }

class CodeRequestState {
  const CodeRequestState({
    this.sentTo,
    this.resendAt,
    this.isSending = false,
    this.failureMessage,
  });

  /// Email đã nhận mã gần nhất.
  final String? sentTo;
  final DateTime? resendAt;
  final bool isSending;
  final String? failureMessage;

  int get secondsUntilResend {
    final at = resendAt;
    if (at == null) return 0;
    final left = at.difference(clock.now());
    return left.isNegative ? 0 : (left.inMilliseconds / 1000).ceil();
  }
}

final codeRequestProvider = NotifierProvider.autoDispose
    .family<CodeRequestController, CodeRequestState, CodePurpose>(
      CodeRequestController.new,
    );

class CodeRequestController extends Notifier<CodeRequestState> {
  CodeRequestController(this.purpose);

  /// Bằng giới hạn của máy chủ.
  static const resendDelay = Duration(seconds: 60);

  final CodePurpose purpose;

  @override
  CodeRequestState build() => const CodeRequestState();

  /// true khi email này đang có mã để nhập. Vừa gửi xong thì không gửi thêm.
  Future<bool> send(String email) async {
    if (state.isSending) return false;
    final previous = state;
    if (previous.sentTo == email && previous.secondsUntilResend > 0) {
      state = CodeRequestState(sentTo: email, resendAt: previous.resendAt);
      return true;
    }
    state = CodeRequestState(
      sentTo: previous.sentTo,
      resendAt: previous.resendAt,
      isSending: true,
    );
    try {
      final auth = ref.read(authRepositoryProvider);
      await switch (purpose) {
        CodePurpose.register => auth.requestRegisterCode(email),
        CodePurpose.resetPassword => auth.requestResetCode(email),
      };
      if (!ref.mounted) return false;
      state = CodeRequestState(
        sentTo: email,
        resendAt: clock.now().add(resendDelay),
      );
      return true;
    } on ApiFailure catch (failure) {
      if (!ref.mounted) return false;
      state = CodeRequestState(
        sentTo: previous.sentTo,
        resendAt: previous.resendAt,
        failureMessage: failure.message,
      );
      return false;
    } on Object {
      if (!ref.mounted) return false;
      state = CodeRequestState(
        sentTo: previous.sentTo,
        resendAt: previous.resendAt,
        failureMessage: 'Không gửi được mã. Vui lòng thử lại.',
      );
      return false;
    }
  }

  void clearFailure() {
    if (state.failureMessage == null) return;
    state = CodeRequestState(sentTo: state.sentTo, resendAt: state.resendAt);
  }
}
