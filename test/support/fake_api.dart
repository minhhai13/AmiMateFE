import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef FakeReply = ({int status, Object? body});

/// Backend giả: [handler] quyết định trả lời từng request, [requests] ghi lại mọi lời gọi.
class FakeApi implements HttpClientAdapter {
  FakeApi(this.handler);

  FutureOr<FakeReply> Function(RequestOptions request) handler;
  final List<RequestOptions> requests = [];

  late final Dio dio = Dio(
    BaseOptions(baseUrl: 'http://localhost:8080/api/v1/'),
  )..httpClientAdapter = this;

  /// Các lời gọi dạng "GET devices/1/chats?before=5", dễ so sánh trong test.
  List<String> get calls => [
    for (final r in requests)
      '${r.method} ${r.path}'
          '${r.queryParameters.isEmpty ? '' : '?${r.queryParameters.entries.map((e) => '${e.key}=${e.value}').join('&')}'}',
  ];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final reply = await handler(options);
    return ResponseBody.fromString(
      reply.body == null ? '' : jsonEncode(reply.body),
      reply.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

FakeReply ok(Object? body) => (status: 200, body: body);

FakeReply failure(int status, String detail) =>
    (status: status, body: {'status': status, 'detail': detail});

Map<String, Object?> chatJson(int id, {String? title, int? messageCount = 4}) =>
    {
      'chatId': id,
      'title': title,
      'occurredAt': '2026-10-25T08:12:56Z',
      'messageCount': messageCount,
    };

Map<String, Object?> messageJson(int id, {String? content, String? role}) => {
  'messageId': id,
  'role': role ?? (id.isOdd ? 'USER' : 'ASSISTANT'),
  'content': content ?? 'Tin $id',
  'createdAt': '2026-10-25T08:12:50Z',
};

Map<String, Object?> pageJson(List<Object?> items, {bool hasMore = false}) => {
  'items': items,
  'hasMore': hasMore,
};

Map<String, Object?> syncJson(
  String status, {
  List<Object?> chats = const [],
  bool hasMore = false,
  int newChats = 0,
  int pendingChats = 0,
}) => {
  'status': status,
  'newChats': newChats,
  'pendingChats': pendingChats,
  'chats': pageJson(chats, hasMore: hasMore),
};
