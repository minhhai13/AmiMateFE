import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/erase/erase_controller.dart';
import '../../chat_log/application/chat_conversation_controller.dart';
import '../../chat_log/application/chat_list_controller.dart';
import 'device_controller.dart';

final unclaimControllerProvider =
    NotifierProvider.autoDispose<UnclaimController, EraseState>(
      UnclaimController.new,
    );

class UnclaimController extends EraseController {
  /// true khi robot không còn thuộc tài khoản này.
  Future<bool> unclaim(
    String deviceId,
    String password, {
    required bool deleteHistory,
  }) async {
    final devices = ref.read(deviceRepositoryProvider);
    final removed = await run(
      () => devices.unclaim(deviceId, password, deleteHistory: deleteHistory),
      goneStatus: 404,
    );
    if (removed && ref.mounted) {
      ref.invalidate(chatListProvider(deviceId));
      ref.invalidate(chatConversationProvider);
    }
    return removed;
  }
}
