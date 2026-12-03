import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/composer_draft_store.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('round-trips a draft for a conversation', () async {
    const store = ComposerDraftStore();
    const String key =
        'composer_draft:c-1'; // == keyForConversation('c-1')
    expect(ComposerDraftStore.keyForConversation('c-1'), key);

    expect(await store.load(key), isNull);
    await store.save(key, 'hello there');
    expect(await store.load(key), 'hello there');
  });

  test('drafts are isolated per conversation', () async {
    const store = ComposerDraftStore();
    await store.save(
      ComposerDraftStore.keyForConversation('c-1'),
      'draft one',
    );
    await store.save(
      ComposerDraftStore.keyForConversation('c-2'),
      'draft two',
    );
    expect(
      await store.load(ComposerDraftStore.keyForConversation('c-1')),
      'draft one',
    );
    expect(
      await store.load(ComposerDraftStore.keyForConversation('c-2')),
      'draft two',
    );
    // The AI chat draft lives under its own key.
    expect(await store.load(ComposerDraftStore.aiChatKey), isNull);
    await store.save(ComposerDraftStore.aiChatKey, 'ai draft');
    expect(await store.load(ComposerDraftStore.aiChatKey), 'ai draft');
  });

  test('saving blank text removes the draft', () async {
    const store = ComposerDraftStore();
    const String key = 'composer_draft:c-1';
    await store.save(key, 'something');
    await store.save(key, '   ');
    expect(await store.load(key), isNull);
  });

  test('clear removes the draft', () async {
    const store = ComposerDraftStore();
    const String key = 'composer_draft:c-1';
    await store.save(key, 'something');
    await store.clear(key);
    expect(await store.load(key), isNull);
  });
}
