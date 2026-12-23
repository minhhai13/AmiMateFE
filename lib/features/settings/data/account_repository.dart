import 'package:dio/dio.dart';

import '../../../core/erase/erase_controller.dart';
import '../../../core/network/api_failure.dart';

class AccountRepository {
  const AccountRepository(this._dio);

  final Dio _dio;

  Future<EraseProgress> delete(String password) async {
    try {
      final response = await _dio.post<Object?>(
        'account/delete',
        data: {'password': password},
      );
      return EraseProgress.fromJson(response.data);
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    }
  }
}
