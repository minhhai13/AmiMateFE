import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/features/chat_log/presentation/screens/chat_conversation_screen.dart';
import 'package:amimate/features/chat_log/presentation/screens/chat_history_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'fake_api.dart';

/// Màn hình trống → danh sách chat → đoạn chat, để test cả việc vào, ra và vào lại.
class ChatTestApp {
  ChatTestApp(this.tester, this.api, {this.chatPath});

  final WidgetTester tester;
  final FakeApi api;
  final String? chatPath;

  late final router = GoRouter(
    initialLocation: '/',
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('Trang chủ')),
      ),
      GoRoute(
        path: '/devices/:deviceId/logs',
        builder: (_, state) =>
            ChatHistoryScreen(deviceId: state.pathParameters['deviceId']!),
      ),
      GoRoute(
        path: '/devices/:deviceId/logs/:chatId',
        name: 'chat-conversation',
        builder: (_, state) => ChatConversationScreen(
          deviceId: state.pathParameters['deviceId']!,
          chatId: int.tryParse(state.pathParameters['chatId']!),
          title: state.extra as String?,
        ),
      ),
    ],
  );

  Future<void> start() async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [dioProvider.overrideWithValue(api.dio)],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    addTearDown(router.dispose);
  }

  Future<void> openList() async {
    router.push('/devices/24/logs');
    await tester.pumpAndSettle();
  }

  Future<void> openChat(int id) async {
    router.push('/devices/24/logs/$id');
    await tester.pumpAndSettle();
  }

  Future<void> back() async {
    router.pop();
    await tester.pumpAndSettle();
  }

  ProviderContainer get container => ProviderScope.containerOf(
    tester.element(find.byType(Router<Object>).first),
  );
}
