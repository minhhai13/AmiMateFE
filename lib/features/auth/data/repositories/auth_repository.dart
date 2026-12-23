import 'package:dio/dio.dart';

import '../../../../core/network/api_failure.dart';
import '../models/auth_request.dart';
import '../models/auth_response.dart';

class AuthRepository {
  const AuthRepository(this._dio);

  final Dio _dio;

  Future<AuthResponse> login(AuthRequest request) =>
      _authenticate('auth/login', request.toJson());

  /// Máy chủ trả lời như nhau dù email đã có tài khoản hay chưa.
  Future<void> requestRegisterCode(String email) =>
      _post('auth/register/code', {'email': email});

  Future<AuthResponse> register(AuthRequest request, String code) =>
      _authenticate('auth/register', {...request.toJson(), 'code': code});

  Future<void> requestResetCode(String email) =>
      _post('auth/password/code', {'email': email});

  Future<void> resetPassword(String email, String code, String newPassword) =>
      _post('auth/password/reset', {
        'email': email,
        'code': code,
        'newPassword': newPassword,
      });

  /// Trả JWT mới cho thiết bị này; các thiết bị khác bị đăng xuất.
  Future<AuthResponse> changePassword(String current, String newPassword) =>
      _authenticate('account/password', {
        'currentPassword': current,
        'newPassword': newPassword,
      });

  Future<AuthResponse> _authenticate(
    String path,
    Map<String, Object> body,
  ) async {
    final data = await _post(path, body);
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Phản hồi xác thực không hợp lệ.');
    }
    return AuthResponse.fromJson(data);
  }

  Future<Object?> _post(String path, Map<String, Object> body) async {
    try {
      return (await _dio.post<Object?>(path, data: body)).data;
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    }
  }
}
