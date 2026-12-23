import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/erase/erase_controller.dart';
import '../../../core/network/dio_provider.dart';
import '../data/account_repository.dart';

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return AccountRepository(ref.watch(dioProvider));
});

final deleteAccountControllerProvider =
    NotifierProvider.autoDispose<DeleteAccountController, EraseState>(
      DeleteAccountController.new,
    );

class DeleteAccountController extends EraseController {
  /// true khi tài khoản không còn trên máy chủ.
  Future<bool> delete(String password) {
    final account = ref.read(accountRepositoryProvider);
    return run(() => account.delete(password), goneStatus: 401);
  }
}
