import 'dart:async';

import 'package:amimate/app.dart';
import 'package:amimate/core/network/auth_interceptor.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

const _token = {'token': 'test-jwt', 'expiresInSeconds': 86400};

FakeReply _happy(RequestOptions r) => switch (r.path) {
  'auth/register/code' || 'auth/password/code' => (status: 202, body: null),
  'auth/register' => (status: 201, body: _token),
  'auth/password/reset' => (status: 204, body: null),
  'devices' => ok([]),
  _ => failure(401, 'Email hoặc mật khẩu không đúng'),
};

void main() {
  late FakeApi api;
  late MemoryTokenStorage storage;

  Future<void> open(WidgetTester tester) async {
    storage = MemoryTokenStorage();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(storage),
          dioProvider.overrideWithValue(api.dio),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  setUp(() => api = FakeApi(_happy));

  Finder key(String value) => find.byKey(Key(value));

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  Future<void> toRegisterCode(WidgetTester tester) async {
    await open(tester);
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    await tester.enterText(key('register-email'), ' a@example.com ');
    await tester.enterText(key('register-password'), 'password123');
    await tap(tester, 'register-submit');
  }

  bool enabled(WidgetTester tester, String value) =>
      tester.widget<ButtonStyleButton>(key(value)).enabled;

  testWidgets('registers with the code from the email', (tester) async {
    await toRegisterCode(tester);
    expect(api.requests.single.data, {'email': 'a@example.com'});
    expect(find.textContaining('tới a@example.com'), findsOneWidget);
    expect(find.textContaining('Thư rác'), findsOneWidget);

    await tap(tester, 'register-verify');
    expect(find.text('Vui lòng nhập đủ 6 số trong email.'), findsOneWidget);
    expect(api.requests, hasLength(1));

    await tester.enterText(key('register-code'), '012 345');
    await tap(tester, 'register-verify');
    expect(api.requests[1].data, {
      'email': 'a@example.com',
      'password': 'password123',
      'code': '012345',
    });
    expect(storage.token, 'test-jwt');
    expect(find.text('Thiết bị của tôi'), findsOneWidget);
  });

  testWidgets('wrong code keeps the step, code and password', (tester) async {
    await toRegisterCode(tester);
    api.handler = (r) => r.path == 'auth/register'
        ? failure(400, 'Mã không đúng hoặc đã hết hạn')
        : _happy(r);
    await tester.enterText(key('register-code'), '111111');
    await tap(tester, 'register-verify');
    expect(find.text('Mã không đúng hoặc đã hết hạn'), findsOneWidget);
    expect(find.text('111111'), findsOneWidget);

    api.handler = _happy;
    await tester.enterText(key('register-code'), '222222');
    await tap(tester, 'register-verify');
    expect(api.requests[2].data, containsPair('password', 'password123'));
    expect(find.text('Thiết bị của tôi'), findsOneWidget);
  });

  testWidgets('resend waits 60 seconds', (tester) async {
    await toRegisterCode(tester);
    expect(find.text('Gửi lại mã sau 60 giây'), findsOneWidget);
    expect(enabled(tester, 'resend-code'), isFalse);
    await tester.pump(const Duration(seconds: 59));
    expect(enabled(tester, 'resend-code'), isFalse);
    await tester.pump(const Duration(seconds: 1));
    await tap(tester, 'resend-code');
    expect(api.calls, ['POST auth/register/code', 'POST auth/register/code']);
    expect(find.text('Đã gửi mã mới'), findsOneWidget);
    expect(enabled(tester, 'resend-code'), isFalse);
  });

  testWidgets('going back keeps the code, changing the email sends a new one', (
    tester,
  ) async {
    await toRegisterCode(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('a@example.com'), findsNothing); // còn khoảng trắng đã gõ
    expect(key('register-submit'), findsOneWidget);
    await tap(tester, 'register-submit');
    expect(api.requests, hasLength(1));
    expect(key('register-code'), findsOneWidget);

    await tap(tester, 'edit-email');
    await tester.enterText(key('register-email'), 'b@example.com');
    await tap(tester, 'register-submit');
    expect(api.requests, hasLength(2));
    expect(api.requests.last.data, {'email': 'b@example.com'});
    expect(find.textContaining('tới b@example.com'), findsOneWidget);
  });

  testWidgets('server limit is shown and the step does not change', (
    tester,
  ) async {
    api.handler = (_) => failure(429, 'Vui lòng thử lại sau 60 giây.');
    await toRegisterCode(tester);
    expect(find.text('Vui lòng thử lại sau 60 giây.'), findsOneWidget);
    expect(key('register-submit'), findsOneWidget);
  });

  testWidgets('a code that arrived without a reply can still be entered', (
    tester,
  ) async {
    api.handler = (r) => r.path == 'auth/register/code'
        ? failure(429, 'Vui lòng thử lại sau 60 giây.')
        : _happy(r);
    await toRegisterCode(tester);
    await tap(tester, 'have-code');
    expect(find.text('Vui lòng thử lại sau 60 giây.'), findsNothing);
    await tester.enterText(key('register-code'), '123456');
    await tap(tester, 'register-verify');
    expect(api.requests[1].data, containsPair('email', 'a@example.com'));
    expect(find.text('Thiết bị của tôi'), findsOneWidget);
  });

  testWidgets('resend replaces the old error with its own result', (
    tester,
  ) async {
    await toRegisterCode(tester);
    api.handler = (_) => failure(400, 'Mã không đúng hoặc đã hết hạn');
    await tester.enterText(key('register-code'), '111111');
    await tap(tester, 'register-verify');
    await tester.pump(const Duration(seconds: 60));

    api.handler = (_) => failure(429, 'Vui lòng thử lại sau 40 phút.');
    await tap(tester, 'resend-code');
    expect(find.text('Mã không đúng hoặc đã hết hạn'), findsNothing);
    expect(find.text('Vui lòng thử lại sau 40 phút.'), findsOneWidget);

    api.handler = _happy;
    await tap(tester, 'resend-code');
    expect(key('auth-error'), findsNothing);
    expect(find.text('111111'), findsNothing);
    expect(find.text('Đã gửi mã mới'), findsOneWidget);
  });

  testWidgets('double taps send one request', (tester) async {
    await open(tester);
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    await tester.enterText(key('register-email'), 'a@example.com');
    await tester.enterText(key('register-password'), 'password123');
    var gate = Completer<FakeReply>();
    api.handler = (_) => gate.future;
    await tester.tap(key('register-submit'));
    await tester.tap(key('register-submit'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.requests, hasLength(1));
    gate.complete((status: 202, body: null));
    await tester.pumpAndSettle();

    gate = Completer<FakeReply>();
    await tester.enterText(key('register-code'), '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.tap(key('register-verify'), warnIfMissed: false);
    await tester.pump(const Duration(milliseconds: 50));
    expect(api.requests, hasLength(2));
    await tester.binding.handlePopRoute(); // đang gửi thì không quay lại
    await tester.pump();
    expect(key('register-code'), findsOneWidget);
    api.handler = _happy;
    gate.complete((status: 201, body: _token));
    await tester.pumpAndSettle();
    expect(find.text('Thiết bị của tôi'), findsOneWidget);
  });

  testWidgets('resets the password then returns to login', (tester) async {
    await open(tester);
    await tester.enterText(key('login-email'), 'a@example.com');
    await tester.enterText(key('login-password'), 'sai');
    await tap(tester, 'login-submit');
    expect(find.text('Email hoặc mật khẩu không đúng'), findsOneWidget);

    await tap(tester, 'login-forgot');
    expect(find.text('Email hoặc mật khẩu không đúng'), findsNothing);
    expect(find.text('a@example.com'), findsOneWidget);
    await tap(tester, 'forgot-submit');
    expect(
      find.textContaining('Nếu a@example.com có tài khoản'),
      findsOneWidget,
    );

    await tester.enterText(key('forgot-code'), '654321');
    await tester.enterText(key('forgot-password'), 'mat-khau-moi');
    await tap(tester, 'forgot-reset');
    expect(api.requests.last.path, 'auth/password/reset');
    expect(api.requests.last.data, {
      'email': 'a@example.com',
      'code': '654321',
      'newPassword': 'mat-khau-moi',
    });
    expect(key('login-submit'), findsOneWidget);
    expect(find.textContaining('Đã đổi mật khẩu'), findsOneWidget);
    expect(storage.token, isNull);
  });

  testWidgets('system back leaves forgot password one step at a time', (
    tester,
  ) async {
    await open(tester);
    await tap(tester, 'login-forgot');
    await tester.enterText(key('forgot-email'), 'a@example.com');
    await tap(tester, 'forgot-submit');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key('forgot-submit'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(key('login-submit'), findsOneWidget);
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester);
    await tester.ensureVisible(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.tap(find.text('Chưa có tài khoản? Đăng ký'));
    await tester.pumpAndSettle();
    await tester.enterText(key('register-email'), 'a@example.com');
    await tester.enterText(key('register-password'), 'password123');
    await tap(tester, 'register-submit');
    expect(key('register-code'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('auth endpoints never carry a token or sign the user out', () async {
    final storage = MemoryTokenStorage(token: 'jwt');
    var signedOut = false;
    final api = FakeApi((_) => failure(401, 'x'));
    api.dio.interceptors.add(
      AuthInterceptor(
        tokenStorage: storage,
        onUnauthorized: () => signedOut = true,
      ),
    );
    for (final path in ['register/code', 'password/code', 'password/reset']) {
      await expectLater(
        api.dio.post<void>('auth/$path'),
        throwsA(isA<DioException>()),
      );
    }
    expect(
      api.requests.any((r) => r.headers['Authorization'] != null),
      isFalse,
    );
    expect(signedOut, isFalse);
    expect(storage.token, 'jwt');
  });
}
