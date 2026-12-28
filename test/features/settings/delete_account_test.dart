import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/auth_interceptor.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:amimate/features/auth/application/auth_controller.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

void main() {
  late MemoryTokenStorage storage;
  late FakeApi api;
  late FutureOr<FakeReply> Function(RequestOptions) onDelete;
  final password = find.byKey(const Key('delete-account-password'));
  final submit = find.byKey(const Key('delete-account-submit'));

  Future<void> openDialog(WidgetTester tester) async {
    storage = MemoryTokenStorage(token: 'jwt');
    api = FakeApi((r) => r.path == 'account/delete' ? onDelete(r) : ok([]));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWith((ref) {
            api.dio.interceptors.add(
              AuthInterceptor(
                tokenStorage: storage,
                onUnauthorized: () =>
                    ref.read(authControllerProvider.notifier).sessionExpired(),
              ),
            );
            return api.dio;
          }),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-settings')));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('settings-delete-account')),
      200,
    );
    await tapVisible(tester, find.byKey(const Key('settings-delete-account')));
    await tester.pumpAndSettle();
  }

  void expectSignedOut() {
    expect(storage.token, isNull);
    expect(find.byKey(const Key('login-submit')), findsOneWidget);
    expect(password, findsNothing);
  }

  testWidgets('deletes over several rounds then returns to login', (
    tester,
  ) async {
    final replies = [
      ok({'done': false, 'remaining': 9}),
      ok({'done': true, 'remaining': 0}),
    ];
    onDelete = (_) => replies.removeAt(0);
    await openDialog(tester);
    expect(find.textContaining('không thể khôi phục'), findsOneWidget);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Vui lòng nhập mật khẩu.'), findsOneWidget);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expectSignedOut();
    expect(find.text('Đã xóa tài khoản.'), findsOneWidget);
    expect(api.requests.last.data, {'password': 'password1'});
  });

  testWidgets('wrong password or lock keeps the user signed in', (
    tester,
  ) async {
    onDelete = (_) => failure(429, 'Bạn đã nhập sai mật khẩu 3 lần.');
    await openDialog(tester);
    await tester.enterText(password, 'sai');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Bạn đã nhập sai mật khẩu 3 lần.'), findsOneWidget);
    expect(storage.token, 'jwt');
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Cài đặt'), findsOneWidget);
  });

  testWidgets('trying again after a lost answer ends signed out', (
    tester,
  ) async {
    var first = true;
    onDelete = (r) {
      if (!first) return failure(401, 'Sai Token hoặc chưa đăng nhập!');
      first = false;
      throw DioException.connectionError(requestOptions: r, reason: 'mất mạng');
    };
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('Không thể kết nối máy chủ'), findsOneWidget);
    expect(storage.token, 'jwt');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expectSignedOut();
    expect(find.text('Đã xóa tài khoản.'), findsNothing);
    expect(find.textContaining('tài khoản chưa bị xóa'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an expired session is not reported as a deleted account', (
    tester,
  ) async {
    onDelete = (_) => failure(401, 'Sai Token hoặc chưa đăng nhập!');
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expectSignedOut();
    expect(find.text('Đã xóa tài khoản.'), findsNothing);
    expect(find.textContaining('tài khoản chưa bị xóa'), findsOneWidget);
  });

  testWidgets('cannot submit twice or leave while waiting', (tester) async {
    final gate = Completer<FakeReply>();
    onDelete = (_) => gate.future;
    await openDialog(tester);
    await tester.enterText(password, 'password1');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(submit);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 50));
    expect(password, findsOneWidget);
    expect(api.calls.where((c) => c.contains('account')), hasLength(1));
    gate.complete(ok({'done': true, 'remaining': 0}));
    await tester.pumpAndSettle();
    expectSignedOut();
  });
}
