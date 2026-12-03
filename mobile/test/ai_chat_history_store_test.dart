import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/ai_chat_history_store.dart';
import 'package:blablax/features/ai/data/models/ai_models.dart';

AiChatMessage _message(
  String id,
  AiMessageRole role,
  String content, {
  bool isStreaming = false,
}) {
  return AiChatMessage(
    id: id,
    role: role,
    content: content,
    createdAt: DateTime(2026, 12, 3, 10, 0),
    isStreaming: isStreaming,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('save then load round-trips a conversation', () async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    final List<AiChatMessage> messages = <AiChatMessage>[
      _message('u1', AiMessageRole.user, 'hello ai'),
      _message('a1', AiMessageRole.assistant, 'hello human'),
    ];

    await store.save(messages);

    final List<AiChatMessage> loaded = await store.load();
    expect(loaded.length, 2);
    expect(loaded[0].content, 'hello ai');
    expect(loaded[1].content, 'hello human');
    expect(loaded[1].role, AiMessageRole.assistant);
  });

  test('load returns empty when nothing was saved', () async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    expect(await store.load(), isEmpty);
  });

  test('corrupt stored data loads as empty, never throws', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AiChatHistoryStore.storageKey: 'this is not json{{{',
    });
    const AiChatHistoryStore store = AiChatHistoryStore();
    expect(await store.load(), isEmpty);
  });

  test('wrong version loads as empty, never throws', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AiChatHistoryStore.storageKey: jsonEncode(<String, dynamic>{
        'version': 99,
        'messages': <dynamic>[
          _message('u1', AiMessageRole.user, 'hello').toJson(),
        ],
      }),
    });
    const AiChatHistoryStore store = AiChatHistoryStore();
    expect(await store.load(), isEmpty);
  });

  test('one unparseable entry does not lose the rest', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AiChatHistoryStore.storageKey: jsonEncode(<String, dynamic>{
        'version': 1,
        'messages': <dynamic>[
          _message('u1', AiMessageRole.user, 'first').toJson(),
          <String, dynamic>{'role': 'user'},
          _message('a1', AiMessageRole.assistant, 'third').toJson(),
        ],
      }),
    });
    const AiChatHistoryStore store = AiChatHistoryStore();
    final List<AiChatMessage> loaded = await store.load();
    expect(loaded.map((m) => m.content), <String>['first', 'third']);
  });

  test('text-less messages are never stored', () async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(<AiChatMessage>[
      _message('u1', AiMessageRole.user, 'question'),
      // A streaming placeholder that never produced a reply, and a
      // failed turn: neither may come back as an empty bubble.
      _message('a1', AiMessageRole.assistant, '', isStreaming: true),
      _message('a2', AiMessageRole.assistant, '   '),
    ]);

    final List<AiChatMessage> loaded = await store.load();
    expect(loaded.map((m) => m.id), <String>['u1']);
  });

  test('a streaming flag left over from a kill is cleared on load',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      AiChatHistoryStore.storageKey: jsonEncode(<String, dynamic>{
        'version': 1,
        'messages': <dynamic>[
          _message('a1', AiMessageRole.assistant, 'half a reply',
                  isStreaming: true)
              .toJson(),
        ],
      }),
    });
    const AiChatHistoryStore store = AiChatHistoryStore();
    final List<AiChatMessage> loaded = await store.load();
    expect(loaded.length, 1);
    expect(loaded.single.content, 'half a reply');
    expect(loaded.single.isStreaming, isFalse);
  });

  test('only the newest maxMessages are kept', () async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    final List<AiChatMessage> messages = List<AiChatMessage>.generate(
      AiChatHistoryStore.maxMessages + 10,
      (int i) => _message('m$i', AiMessageRole.user, 'message $i'),
    );
    await store.save(messages);

    final List<AiChatMessage> loaded = await store.load();
    expect(loaded.length, AiChatHistoryStore.maxMessages);
    expect(loaded.first.id, 'm10');
    expect(loaded.last.id, 'm${AiChatHistoryStore.maxMessages + 9}');
  });

  test('clear removes the saved conversation', () async {
    const AiChatHistoryStore store = AiChatHistoryStore();
    await store.save(<AiChatMessage>[
      _message('u1', AiMessageRole.user, 'hello ai'),
    ]);
    expect(await store.load(), isNotEmpty);

    await store.clear();
    expect(await store.load(), isEmpty);
  });
}
