import 'package:dio/dio.dart';

import '../../../../core/erase/erase_controller.dart';
import '../../../../core/network/api_failure.dart';
import '../models/claim_device_request.dart';
import '../models/device_response.dart';

class DeviceRepository {
  const DeviceRepository(this._dio);

  final Dio _dio;

  Future<List<DeviceResponse>> getMyDevices() async {
    try {
      final response = await _dio.get<Object?>('devices');
      final data = response.data;
      if (data is! List) {
        throw const FormatException('Danh sách thiết bị trả về không hợp lệ.');
      }

      return data
          .map((item) {
            if (item is! Map) {
              throw const FormatException(
                'Thông tin thiết bị trả về không hợp lệ.',
              );
            }
            return DeviceResponse.fromJson(Map<String, dynamic>.from(item));
          })
          .toList(growable: false);
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    }
  }

  /// Sai mật khẩu: máy chủ trả 400, không phải 401, nên app không tự đăng xuất.
  ///
  /// [deleteHistory] có thể cần nhiều lượt; giữ dữ liệu thì luôn xong ngay.
  Future<EraseProgress> unclaim(
    String deviceId,
    String password, {
    required bool deleteHistory,
  }) async {
    try {
      final response = await _dio.post<Object?>(
        'devices/$deviceId/unclaim',
        data: {'password': password, 'deleteHistory': deleteHistory},
      );
      return deleteHistory
          ? EraseProgress.fromJson(response.data)
          : EraseProgress.finished;
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    }
  }

  Future<DeviceResponse> claimDevice(ClaimDeviceRequest request) =>
      _device(() => _dio.post('devices/claim', data: request.toJson()));

  Future<DeviceResponse> rename(String deviceId, String name) =>
      _device(() => _dio.patch('devices/$deviceId', data: {'name': name}));

  Future<DeviceResponse> _device(
    Future<Response<Object?>> Function() send,
  ) async {
    try {
      final response = await send();
      final data = response.data;
      if (data is! Map) {
        throw const FormatException('Thông tin thiết bị trả về không hợp lệ.');
      }
      return DeviceResponse.fromJson(Map<String, dynamic>.from(data));
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    }
  }
}
