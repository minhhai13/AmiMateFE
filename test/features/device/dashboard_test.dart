import 'dart:typed_data';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';

void main() {
  testWidgets('shows devices and opens history for the selected device', (
    tester,
  ) async {
    final storage = MemoryTokenStorage(token: 'test-jwt');
    final adapter = _DashboardAdapter([
      (
        statusCode: 200,
        body: '[{"deviceId":"2496934","name":"Robot Ami","createdAt":"2026-10-13T09:00:00.000Z"}]',
      ),
      (
        statusCode: 200,
        body: '{"items":[{"chatId":7,"title":null,"occurredAt":"2026-10-13T09:30:00.123Z","messageCount":2}],"hasMore":false}',
      ),
      (
        statusCode: 200,
        body: '{"status":"COOLDOWN","newChats":0,"pendingChats":0,"chats":{"items":[{"chatId":7,"title":null,"occurredAt":"2026-10-13T09:30:00.123Z","messageCount":2}],"hasMore":false}}',
      ),
      (
        statusCode: 200,
        body: '{"items":[{"messageId":2,"role":"ASSISTANT","content":"Hôm nay trời nắng nhẹ bạn nhé.","createdAt":"2026-10-13T09:30:01Z"},{"messageId":1,"role":"USER","content":"Hôm nay thời tiết thế nào?","createdAt":"2026-10-13T09:30:00Z"}],"hasMore":false}',
      ),
    ]);
    final dio = _createDashboardDio(adapter);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWithValue(dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Robot Ami'), findsOneWidget);
    expect(find.text('2496934'), findsOneWidget);
    expect(adapter.requests.single.method, 'GET');
    expect(adapter.requests.single.path, 'devices');

    await tester.tap(find.byKey(const Key('device-2496934')));
    await tester.pumpAndSettle();
    expect(find.text('Cuộc trò chuyện 7'), findsOneWidget);
    expect(
      find.text('Robot Ami'),
      findsOneWidget,
    ); // header dùng tên robot, không phải ID
    expect(find.text('2496934'), findsNothing);
    expect(adapter.requests[1].path, 'devices/2496934/chats');
    expect(adapter.requests[2].path, 'devices/2496934/sync');

    await tester.tap(find.byKey(const Key('chat-tile-7')));
    await tester.pumpAndSettle();
    expect(find.text('Hôm nay thời tiết thế nào?'), findsOneWidget);
    expect(find.text('Hôm nay trời nắng nhẹ bạn nhé.'), findsOneWidget);
    expect(adapter.requests.last.path, 'devices/2496934/chats/7/messages');
    expect(adapter.requests.last.queryParameters, isEmpty);

    dio.close(force: true);
  });

  testWidgets('shows empty state and offers device claiming', (tester) async {
    final storage = MemoryTokenStorage(token: 'test-jwt');
    final adapter = _DashboardAdapter([(statusCode: 200, body: '[]')]);
    final dio = _createDashboardDio(adapter);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWithValue(dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(find.byKey(const Key('dashboard-add-device')), findsOneWidget);
    expect(find.text('Thêm thiết bị đầu tiên'), findsOneWidget);
    expect(adapter.requests, hasLength(1));

    await tester.tap(find.text('Thêm thiết bị đầu tiên'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('claim-device-id')), findsOneWidget);

    dio.close(force: true);
  });

  testWidgets('shows API error and retries device loading', (tester) async {
    final storage = MemoryTokenStorage(token: 'test-jwt');
    final adapter = _DashboardAdapter([
      (statusCode: 503, body: '{"detail":"Máy chủ tạm thời không khả dụng."}'),
      (statusCode: 200, body: '[]'),
    ]);
    final dio = _createDashboardDio(adapter);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWithValue(dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Thiết bị của tôi'), findsOneWidget);
    expect(find.text('Chưa tải được thiết bị'), findsOneWidget);
    expect(find.text('Máy chủ tạm thời không khả dụng.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('devices-retry')));
    await tester.pumpAndSettle();

    expect(find.text('Chưa có thiết bị nào'), findsOneWidget);
    expect(adapter.requests, hasLength(2));

    dio.close(force: true);
  });
}

class _DashboardAdapter implements HttpClientAdapter {
  _DashboardAdapter(this.responses);

  final List<({int statusCode, String body})> responses;
  final List<RequestOptions> requests = [];
  var _responseIndex = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final response = responses[_responseIndex++];
    return ResponseBody.fromString(
      response.body,
      response.statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _createDashboardDio(_DashboardAdapter adapter) {
  return Dio(BaseOptions(baseUrl: 'http://localhost:8080/api/v1/'))
    ..httpClientAdapter = adapter;
}
