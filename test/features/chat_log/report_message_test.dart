import 'package:amimate/core/feel/feel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/chat_test_app.dart';
import '../../support/fake_api.dart';
import '../../support/recording_feel.dart';

const path = 'devices/24/chats/9/messages';

void main() {
  final send = find.byKey(const Key('report-send'));
  Finder reason(String name) => find.byKey(Key('report-reason-$name'));

  FakeApi createApi({FakeReply report = (status: 204, body: null)}) => FakeApi(
    (r) => r.path.endsWith('/report')
        ? report
        : ok(
            pageJson([
              messageJson(2, content: 'Câu của robot'),
              messageJson(1),
            ]),
          ),
  );

  Future<void> openChat(WidgetTester tester, FakeApi api) async {
    final app = ChatTestApp(tester, api);
    await app.start();
    await app.openChat(9);
  }

  testWidgets('the menu of a robot message sends a report with the reason', (
    tester,
  ) async {
    final api = createApi();
    await openChat(tester, api);
    await tester.tap(find.byKey(const Key('message-menu-2')));
    await tester.pumpAndSettle();
    expect(find.text('Báo cáo tin nhắn này?'), findsOneWidget);
    expect(find.textContaining('gửi tới AmiMate'), findsOneWidget);
    expect(tester.widget<TextButton>(send).onPressed, isNull);

    await tester.tap(reason('HATE'));
    await tester.pumpAndSettle();
    await tester.tap(send);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Đã gửi báo cáo'), findsOneWidget);
    expect(find.text('Báo cáo tin nhắn này?'), findsNothing);
    expect(api.calls.last, 'POST $path/2/report');
    expect(api.requests.last.data, {'reason': 'HATE'});
    await tester.pumpAndSettle();
  });

  testWidgets('holding a robot message opens the same sheet', (tester) async {
    final feel = RecordingFeel();
    await openChat(tester, createApi());
    await tester.longPress(find.byKey(const Key('message-2')));
    await tester.pumpAndSettle();
    expect(find.text('Báo cáo tin nhắn này?'), findsOneWidget);
    expect(feel.haptics, contains(FeelEvent.hold));
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(find.text('Báo cáo tin nhắn này?'), findsNothing);
  });

  testWidgets('own messages cannot be reported', (tester) async {
    await openChat(tester, createApi());
    expect(find.byKey(const Key('message-menu-1')), findsNothing);
    await tester.longPress(find.byKey(const Key('message-1')));
    await tester.pumpAndSettle();
    expect(find.text('Báo cáo tin nhắn này?'), findsNothing);
  });

  testWidgets('a failed report keeps the sheet and says why', (tester) async {
    final api = createApi(report: failure(503, 'Chưa gửi được báo cáo.'));
    await openChat(tester, api);
    await tester.tap(find.byKey(const Key('message-menu-2')));
    await tester.pumpAndSettle();
    await tester.tap(reason('OTHER'));
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(find.text('Chưa gửi được báo cáo.'), findsOneWidget);
    expect(tester.widget<TextButton>(send).onPressed, isNotNull);
  });

  testWidgets('every reason is reachable on a small phone with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openChat(tester, createApi());
    await tester.tap(find.byKey(const Key('message-menu-2')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(reason('OTHER'));
    await tester.pumpAndSettle();
    await tester.tap(reason('OTHER'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextButton>(send).onPressed, isNotNull);
  });
}
