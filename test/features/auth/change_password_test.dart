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
  late FutureOr<FakeReply> Function(RequestOptions) onChange;
  late FutureOr<FakeReply> Function(RequestOptions) onReset;

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    storage = MemoryTokenStorage(token: 'jwt');
    onChange = (_) => ok({'token': 'jwt-moi', 'expiresInSeconds': 86400});
    onReset = (_) => (status: 204, body: null);
    api = FakeApi(
      (r) => switch (r.path) {
        'account/password' => onChange(r),
        'auth/password/code' => (status: 202, body: null),
        'auth/password/reset' => onReset(r),
        _ => ok([]),
      },
    );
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
    await tap(tester, 'dashboard-settings');
    await tap(tester, 'settings-change-password');
  }

  Future<void> fill(
    WidgetTester tester, {
    String current = 'password1',
    String next = 'mat-khau-moi',
    String? again,
  }) async {
    await tester.enterText(key('change-current'), current);
    await tester.enterText(key('change-new'), next);
    await tester.enterText(key('change-again'), again ?? next);
  }

  Iterable<RequestOptions> changes() =>
      api.requests.where((r) => r.path == 'account/password');

  testWidgets('changes the password and stays signed in', (tester) async {
    await open(tester);
    await fill(tester);
    await tap(tester, 'change-submit');

    expect(changes().single.data, {
      'currentPassword': 'password1',
      'newPassword': 'mat-khau-moi',
    });
    expect(storage.token, 'jwt-moi');
    expect(key('settings-sign-out'), findsOneWidget);
    expect(key('change-submit'), findsNothing);
    expect(find.textContaining('Đã đổi mật khẩu'), findsOneWidget);
  });

  testWidgets('checks the form before calling the server', (tester) async {
    await open(tester);
    await tap(tester, 'change-submit');
    expect(find.text('Vui lòng nhập mật khẩu hiện tại.'), findsOneWidget);

    await fill(tester, again: 'mat-khau-khac');
    await tap(tester, 'change-submit');
    expect(find.text('Hai mật khẩu mới chưa giống nhau.'), findsOneWidget);

    await fill(tester, next: 'password1');
    await tap(tester, 'change-submit');
    expect(
      find.text('Mật khẩu mới phải khác mật khẩu hiện tại.'),
      findsOneWidget,
    );
    expect(changes(), isEmpty);
  });

  testWidgets('next on the keyboard moves to the next password field', (
    tester,
  ) async {
    await open(tester);
    bool focused(String value) => tester
        .widget<EditableText>(
          find.descendant(of: key(value), matching: find.byType(EditableText)),
        )
        .focusNode
        .hasFocus;
    await tester.enterText(key('change-current'), 'password1');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focused('change-new'), isTrue);
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    expect(focused('change-again'), isTrue);
  });

  testWidgets('wrong password keeps the session, and the error stays here', (
    tester,
  ) async {
    await open(tester);
    onChange = (_) => failure(400, 'Mật khẩu hiện tại không đúng');
    await fill(tester, current: 'sai');
    await tap(tester, 'change-submit');
    expect(find.text('Mật khẩu hiện tại không đúng'), findsOneWidget);
    expect(storage.token, 'jwt');

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(key('settings-sign-out'), findsOneWidget);
    expect(find.text('Mật khẩu hiện tại không đúng'), findsNothing);
  });

  testWidgets('trying again after a lost answer explains what to do', (
    tester,
  ) async {
    await open(tester);
    onChange = (r) => throw DioException.connectionError(
      requestOptions: r,
      reason: 'mất mạng',
    );
    await fill(tester);
    await tap(tester, 'change-submit');
    expect(find.textContaining('Không thể kết nối máy chủ'), findsOneWidget);

    onChange = (_) => failure(401, 'Sai Token hoặc chưa đăng nhập!');
    await tap(tester, 'change-submit');
    expect(key('login-submit'), findsOneWidget);
    expect(storage.token, isNull);
    expect(find.textContaining('bằng mật khẩu mới'), findsOneWidget);
  });

  testWidgets('cannot submit twice or leave while waiting', (tester) async {
    await open(tester);
    final gate = Completer<FakeReply>();
    onChange = (_) => gate.future;
    await fill(tester);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 50));
    expect(key('change-submit'), findsOneWidget);
    expect(changes(), hasLength(1));
    gate.complete(ok({'token': 'jwt-moi', 'expiresInSeconds': 86400}));
    await tester.pumpAndSettle();
    expect(storage.token, 'jwt-moi');
    expect(key('settings-sign-out'), findsOneWidget);
  });

  testWidgets('forgot password from here resets by email then asks to log in', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'change-forgot');
    await tester.enterText(key('forgot-email'), 'a@example.com');
    await tap(tester, 'forgot-submit');

    // Mã sai không được làm mất phiên đăng nhập.
    onReset = (_) => failure(400, 'Mã không đúng hoặc đã hết hạn');
    await tester.enterText(key('forgot-code'), '111111');
    await tester.enterText(key('forgot-password'), 'mat-khau-moi');
    await tap(tester, 'forgot-reset');
    expect(find.text('Mã không đúng hoặc đã hết hạn'), findsOneWidget);
    expect(storage.token, 'jwt');

    onReset = (_) => (status: 204, body: null);
    await tester.enterText(key('forgot-code'), '654321');
    await tap(tester, 'forgot-reset');
    expect(key('login-submit'), findsOneWidget);
    expect(storage.token, isNull);
    expect(
      find.textContaining('Hãy đăng nhập bằng mật khẩu mới'),
      findsOneWidget,
    );
  });

  testWidgets('leaving forgot password returns here, still signed in', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'change-forgot');
    expect(find.text('Quay lại đăng nhập'), findsNothing);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(key('change-submit'), findsOneWidget);

    await tap(tester, 'change-forgot');
    await tap(tester, 'forgot-back');
    expect(key('change-submit'), findsOneWidget);
    expect(storage.token, 'jwt');
  });
}
