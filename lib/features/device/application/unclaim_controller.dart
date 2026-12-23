import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../chat_log/application/chat_conversation_controller.dart';
import '../../chat_log/application/chat_list_controller.dart';
import 'device_controller.dart';

class UnclaimState {
  const UnclaimState({this.isSubmitting = false, this.failureMessage});

  final bool isSubmitting;
  final String? failureMessage;
}

final unclaimControllerProvider =
    NotifierProvider.autoDispose<UnclaimController, UnclaimState>(
      UnclaimController.new,
    );

class UnclaimController extends Notifier<UnclaimState> {
  @override
  UnclaimState build() => const UnclaimState();

  /// true khi robot không còn thuộc tài khoản này.
  Future<bool> unclaim(String deviceId, String password) async {
    state = const UnclaimState(isSubmitting: true);
    try {
      await ref.read(deviceRepositoryProvider).unclaim(deviceId, password);
    } on ApiFailure catch (failure) {
      // 404: robot đã được gỡ rồi, ví dụ lần trước thành công nhưng mất mạng trước khi có trả lời.
      if (failure.statusCode != 404) {
        if (ref.mounted) state = UnclaimState(failureMessage: failure.message);
        return false;
      }
    }
    if (ref.mounted) {
      ref.invalidate(chatListProvider(deviceId));
      ref.invalidate(chatConversationProvider);
    }
    return true;
  }
}
