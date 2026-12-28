import 'package:amimate/app.dart';
import 'package:amimate/core/links.dart';
import 'package:amimate/core/network/dio_provider.dart';
import 'package:amimate/core/storage/token_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/auth_test_helpers.dart';
import '../../support/fake_api.dart';

void main() {
  Future<List<Uri>> tapLink(WidgetTester tester, {required bool opens}) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tokenStorageProvider.overrideWithValue(
            MemoryTokenStorage(token: 'jwt'),
          ),
          dioProvider.overrideWithValue(FakeApi((_) => ok([])).dio),
          openLinkProvider.overrideWithValue((url) async {
            opened.add(url);
            return opens;
          }),
        ],
        child: const AmiMateApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-settings')));
    await tester.pumpAndSettle();
    final link = find.byKey(const Key('settings-privacy'));
    await tester.scrollUntilVisible(link, 200);
    await tapVisible(tester, link);
    await tester.pump();
    return opened;
  }

  testWidgets('settings open the public privacy policy', (tester) async {
    expect(await tapLink(tester, opens: true), [
      Uri.parse('https://amimate-api.mywire.org/privacy'),
    ]);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pumpAndSettle();
  });

  testWidgets('shows the address when it cannot be opened', (tester) async {
    await tapLink(tester, opens: false);
    expect(
      find.textContaining('amimate-api.mywire.org/privacy'),
      findsOneWidget,
    );
    await tester.pumpAndSettle();
  });
}
