import 'package:dio/dio.dart';

import '../../../../core/network/api_failure.dart';
import '../models/chat_message.dart';
import '../models/chat_summary.dart';
import '../models/cursor_page.dart';
import '../models/report_reason.dart';
import '../models/sync_result.dart';

/// Mọi hàm chỉ ném [ApiFailure].
class ChatRepository {
  const ChatRepository(this._dio);

  final Dio _dio;

  Future<CursorPage<ChatSummary>> getChats(String deviceId, {int? before}) =>
      _call(
        () => _dio.get<Object?>(
          'devices/$deviceId/chats',
          queryParameters: {'before': ?before},
        ),
        (json) => CursorPage.fromJson(json, ChatSummary.fromJson),
      );

  Future<SyncResult> sync(String deviceId, {required bool auto}) => _call(
    () => _dio.post<Object?>(
      'devices/$deviceId/sync',
      queryParameters: {'auto': auto},
    ),
    SyncResult.fromJson,
  );

  /// Không có [before]: máy chủ tự tải nội dung từ Xiaozhi nếu chat này chưa có.
  Future<CursorPage<ChatMessage>> getMessages(
    String deviceId,
    int chatId, {
    int? before,
  }) => _call(
    () => _dio.get<Object?>(
      'devices/$deviceId/chats/$chatId/messages',
      queryParameters: {'before': ?before},
    ),
    (json) => CursorPage.fromJson(json, ChatMessage.fromJson),
  );

  /// Xóa vĩnh viễn, cả trên Xiaozhi.
  Future<void> deleteChat(String deviceId, int chatId) => _call(
    () => _dio.delete<Object?>('devices/$deviceId/chats/$chatId'),
    (_) {},
  );

  Future<void> reportMessage(
    String deviceId,
    int chatId,
    int messageId,
    ReportReason reason,
  ) => _call(
    () => _dio.post<Object?>(
      'devices/$deviceId/chats/$chatId/messages/$messageId/report',
      data: {'reason': reason.code},
    ),
    (_) {},
  );

  static Future<T> _call<T>(
    Future<Response<Object?>> Function() send,
    T Function(Object? json) parse,
  ) async {
    try {
      return parse((await send()).data);
    } on DioException catch (error) {
      throw ApiFailure.fromDioException(error);
    } on FormatException {
      throw const ApiFailure(
        kind: ApiFailureKind.unknown,
        message: 'Máy chủ trả về dữ liệu không hợp lệ. Vui lòng thử lại.',
      );
    }
  }
}
