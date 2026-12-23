import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_failure.dart';
import '../../../core/network/dio_provider.dart';
import '../../../core/storage/token_storage.dart';
import '../data/models/auth_request.dart';
import '../data/models/auth_response.dart';
import '../data/repositories/auth_repository.dart';

enum AuthSessionStatus { checking, unauthenticated, authenticated, error }

class AuthState {
  const AuthState({
    required this.status,
    this.isSubmitting = false,
    this.failureMessage,
  });

  final AuthSessionStatus status;
  final bool isSubmitting;
  final String? failureMessage;

  AuthState copyWith({
    AuthSessionStatus? status,
    bool? isSubmitting,
    String? failureMessage,
    bool clearFailure = false,
  }) {
    return AuthState(
      status: status ?? this.status,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      failureMessage: clearFailure
          ? null
          : failureMessage ?? this.failureMessage,
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(dioProvider));
});

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => const AuthState(status: AuthSessionStatus.checking);

  Future<void> restoreSession() async {
    state = const AuthState(status: AuthSessionStatus.checking);
    try {
      final token = await ref.read(tokenStorageProvider).readToken();
      state = AuthState(
        status: token != null && token.trim().isNotEmpty
            ? AuthSessionStatus.authenticated
            : AuthSessionStatus.unauthenticated,
      );
    } on Object {
      state = const AuthState(
        status: AuthSessionStatus.error,
        failureMessage: 'Không thể kiểm tra phiên đăng nhập. Vui lòng thử lại.',
      );
    }
  }

  Future<void> login(AuthRequest request) =>
      _authenticate(() => ref.read(authRepositoryProvider).login(request));

  Future<void> register(AuthRequest request, String code) => _authenticate(
    () => ref.read(authRepositoryProvider).register(request, code),
  );

  /// true khi đã đổi xong. Máy chủ đăng xuất mọi thiết bị, nên phải đăng nhập lại.
  Future<bool> resetPassword(
    String email,
    String code,
    String newPassword,
  ) async {
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      await ref
          .read(authRepositoryProvider)
          .resetPassword(email, code, newPassword);
    } on Object catch (error) {
      _changeFailed(error);
      return false;
    }
    await _forgetToken();
    state = const AuthState(status: AuthSessionStatus.unauthenticated);
    return true;
  }

  /// true khi đã đổi xong; thiết bị này vẫn đăng nhập.
  Future<bool> changePassword(String current, String newPassword) async {
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    final AuthResponse response;
    try {
      response = await ref
          .read(authRepositoryProvider)
          .changePassword(current, newPassword);
    } on Object catch (error) {
      if (error is ApiFailure && error.statusCode == 401) {
        // Có thể lần trước đã đổi xong nhưng mất mạng lúc nhận trả lời.
        state = const AuthState(
          status: AuthSessionStatus.unauthenticated,
          failureMessage:
              'Phiên đăng nhập đã kết thúc. Nếu vừa đổi mật khẩu, hãy đăng '
              'nhập bằng mật khẩu mới.',
        );
      } else {
        _changeFailed(error);
      }
      return false;
    }
    try {
      await ref.read(tokenStorageProvider).writeToken(response.token);
    } on Object {
      await _forgetToken();
      state = const AuthState(
        status: AuthSessionStatus.unauthenticated,
        failureMessage: 'Đã đổi mật khẩu. Hãy đăng nhập lại bằng mật khẩu mới.',
      );
      return false;
    }
    state = const AuthState(status: AuthSessionStatus.authenticated);
    return true;
  }

  /// Giữ nguyên phiên: đổi không được thì JWT đang có vẫn dùng được.
  void _changeFailed(Object error) {
    state = state.copyWith(
      isSubmitting: false,
      failureMessage: error is ApiFailure
          ? error.message
          : 'Không đổi được mật khẩu. Vui lòng thử lại.',
    );
  }

  /// JWT này không còn hiệu lực, nên xóa không được cũng không sao.
  Future<void> _forgetToken() async {
    try {
      await ref.read(tokenStorageProvider).deleteToken();
    } on Object {
      return;
    }
  }

  /// Để lỗi của màn hình này không hiện ở màn hình khác.
  void clearFailure() {
    if (state.failureMessage != null) {
      state = state.copyWith(clearFailure: true);
    }
  }

  void sessionExpired() {
    state = const AuthState(status: AuthSessionStatus.unauthenticated);
  }

  Future<void> signOut() async {
    try {
      await ref.read(tokenStorageProvider).deleteToken();
      state = const AuthState(status: AuthSessionStatus.unauthenticated);
    } on Object {
      state = const AuthState(
        status: AuthSessionStatus.authenticated,
        failureMessage: 'Không thể xóa phiên đăng nhập. Vui lòng thử lại.',
      );
    }
  }

  Future<void> _authenticate(
    Future<AuthResponse> Function() authenticate,
  ) async {
    state = state.copyWith(isSubmitting: true, clearFailure: true);
    try {
      final response = await authenticate();
      await ref.read(tokenStorageProvider).writeToken(response.token);
      state = const AuthState(status: AuthSessionStatus.authenticated);
    } on ApiFailure catch (failure) {
      state = AuthState(
        status: AuthSessionStatus.unauthenticated,
        failureMessage: failure.message,
      );
    } on FormatException {
      state = const AuthState(
        status: AuthSessionStatus.unauthenticated,
        failureMessage: 'Máy chủ trả về dữ liệu xác thực không hợp lệ.',
      );
    } on Object {
      state = const AuthState(
        status: AuthSessionStatus.unauthenticated,
        failureMessage: 'Không thể lưu phiên đăng nhập. Vui lòng thử lại.',
      );
    }
  }
}
