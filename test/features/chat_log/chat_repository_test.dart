import 'package:amimate/core/network/api_failure.dart';
import 'package:amimate/features/chat_log/data/models/chat_message.dart';
import 'package:amimate/features/chat_log/data/models/chat_summary.dart';
import 'package:amimate/features/chat_log/data/models/cursor_page.dart';
import 'package:amimate/features/chat_log/data/models/sync_result.dart';
import 'package:amimate/features/chat_log/data/repositories/chat_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_api.dart';

void main() {
  // JSON lấy từ mục 8 của TARGET_ARCHITECTURE.md.
  const chat = {
    'chatId': 89508199,
    'title': 'Học từ vựng tiếng Anh',
    'occurredAt': '2026-10-25T08:12:56Z',
    'messageCount': 18,
  };
  const message = {
    'messageId': 3617944581,
    'role': 'ASSISTANT',
    'content': 'Chào bạn nha!',
    'createdAt': '2026-10-25T08:12:50Z',
  };

  test('parses chats, messages and sync result from the spec examples', () {
    final chats = CursorPage.fromJson({
      'items': [chat],
      'hasMore': false,
    }, ChatSummary.fromJson);
    expect(chats.hasMore, isFalse);
    expect(chats.items.single.chatId, 89508199);
    expect(chats.items.single.displayTitle, 'Học từ vựng tiếng Anh');
    expect(
      chats.items.single.occurredAt,
      DateTime.utc(2026, 10, 25, 8, 12, 56),
    );
    expect(chats.items.single.messageCount, 18);

    final messages = CursorPage.fromJson({
      'items': [
        message,
        {...message, 'messageId': 1, 'role': 'USER'},
      ],
      'hasMore': true,
    }, ChatMessage.fromJson);
    expect(messages.hasMore, isTrue);
    expect(messages.items.first.messageId, 3617944581);
    expect(messages.items.first.isUser, isFalse);
    expect(messages.items.first.content, 'Chào bạn nha!');
    expect(messages.items.last.isUser, isTrue);

    for (final (name, status) in [
      ('UPDATED', SyncStatus.updated),
      ('NO_CHANGE', SyncStatus.noChange),
      ('COOLDOWN', SyncStatus.cooldown),
      ('PARTIAL', SyncStatus.partial),
    ]) {
      final sync = SyncResult.fromJson({
        'status': name,
        'newChats': 2,
        'pendingChats': 1,
        'chats': {
          'items': [chat],
          'hasMore': true,
        },
      });
      expect(sync.status, status);
      expect(sync.newChats, 2);
      expect(sync.pendingChats, 1);
      expect(sync.chats.items.single.chatId, 89508199);
      expect(sync.chats.hasMore, isTrue);
    }
  });

  test('messageCount null means not downloaded', () {
    final summary = ChatSummary.fromJson({
      ...chat,
      'title': null,
      'messageCount': null,
    });
    expect(summary.messageCount, isNull);
    expect(summary.displayTitle, 'Cuộc trò chuyện 89508199');
    expect(
      ChatSummary.fromJson({...chat, 'title': '  '}).displayTitle,
      'Cuộc trò chuyện 89508199',
    );
  });

  test('unknown status or missing field throws FormatException', () {
    final sync = {
      'status': 'UPDATED',
      'newChats': 0,
      'pendingChats': 0,
      'chats': {'items': <Object>[], 'hasMore': false},
    };
    final bad = <void Function()>[
      () => SyncResult.fromJson({...sync, 'status': 'OTHER'}),
      () => SyncResult.fromJson({...sync}..remove('newChats')),
      () => SyncResult.fromJson({...sync}..remove('chats')),
      () => ChatSummary.fromJson({...chat, 'chatId': '1'}),
      () => ChatSummary.fromJson({...chat, 'occurredAt': 'x'}),
      () => ChatSummary.fromJson({...chat, 'messageCount': 'x'}),
      () => ChatMessage.fromJson({...message, 'role': 'TOOL'}),
      () => ChatMessage.fromJson({...message, 'content': null}),
      () => CursorPage.fromJson({'items': <Object>[]}, ChatSummary.fromJson),
      () => CursorPage.fromJson({'hasMore': true}, ChatSummary.fromJson),
      () => CursorPage.fromJson('x', ChatSummary.fromJson),
      () => CursorPage.fromJson({
        'items': [1],
        'hasMore': true,
      }, ChatSummary.fromJson),
    ];
    for (final (i, parse) in bad.indexed) {
      expect(parse, throwsFormatException, reason: 'trường hợp $i');
    }
  });

  test('omits before when null and sends auto=true for auto sync', () async {
    final api = FakeApi(
      (r) => ok(r.method == 'POST' ? syncJson('NO_CHANGE') : pageJson([])),
    );
    final repository = ChatRepository(api.dio);

    await repository.getChats('24');
    await repository.getChats('24', before: 7);
    await repository.sync('24', auto: true);
    await repository.sync('24', auto: false);
    await repository.getMessages('24', 9);
    await repository.getMessages('24', 9, before: 3);

    expect(api.calls, [
      'GET devices/24/chats',
      'GET devices/24/chats?before=7',
      'POST devices/24/sync?auto=true',
      'POST devices/24/sync?auto=false',
      'GET devices/24/chats/9/messages',
      'GET devices/24/chats/9/messages?before=3',
    ]);
  });

  test('HTTP 502 becomes ApiFailure with the server message', () async {
    final api = FakeApi((_) => failure(502, 'Không thể tải dữ liệu.'));
    final repository = ChatRepository(api.dio);
    for (final call in [
      () => repository.getChats('1'),
      () => repository.sync('1', auto: true),
      () => repository.getMessages('1', 2),
    ]) {
      await expectLater(
        call(),
        throwsA(
          isA<ApiFailure>()
              .having((e) => e.message, 'message', 'Không thể tải dữ liệu.')
              .having((e) => e.statusCode, 'statusCode', 502),
        ),
      );
    }
  });

  test('an unreadable answer becomes ApiFailure with a friendly message', () {
    final api = FakeApi((_) => ok({'items': 'x'}));
    expect(
      ChatRepository(api.dio).getChats('1'),
      throwsA(
        isA<ApiFailure>().having(
          (e) => e.message,
          'message',
          'Máy chủ trả về dữ liệu không hợp lệ. Vui lòng thử lại.',
        ),
      ),
    );
  });
}
