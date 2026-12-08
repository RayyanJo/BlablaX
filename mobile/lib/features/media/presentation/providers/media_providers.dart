import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/core/network/live_dio.dart';
import '../../data/media_uploader.dart';
import '../../data/my_media_repository.dart';
import '../../data/stories_repository.dart';

final _mediaDioProvider = Provider<Dio>((ref) {
  return buildLiveDio();
});

/// Shared uploader (presign → PUT → complete) for chat attachments,
/// stories, avatars and voice notes. One instance per app — the
/// uploader itself is stateless between uploads.
final mediaUploaderProvider = Provider<MediaUploader>((ref) {
  return MediaUploader(ref.watch(_mediaDioProvider));
});

final storiesRepositoryProvider = Provider<StoriesRepository>((ref) {
  return StoriesRepositoryImpl(ref.watch(_mediaDioProvider));
});

/// The user's own media (`GET /media`, ready assets only, newest
/// first). No fake media: an empty list is an empty list.
final myMediaRepositoryProvider = Provider<MyMediaRepository>((ref) {
  return MyMediaRepository(ref.watch(_mediaDioProvider));
});

/// The MyBlablaX "My media" grid. Loaded on first watch; refresh
/// re-reads it (e.g. after sending new media).
final myMediaProvider = FutureProvider<List<MyMediaAsset>>((ref) async {
  return ref.watch(myMediaRepositoryProvider).listMine();
});

/// The stories feed (`GET /stories/feed`), own groups first. Loaded on
/// first watch by the MyBlablaX tray; [StoriesFeedNotifier.refresh]
/// re-reads it after a create or a delete so the tray never shows a
/// stale story. No fake stories: an empty feed is an empty list.
final storiesFeedProvider =
    AsyncNotifierProvider<StoriesFeedNotifier, List<StoryFeedGroup>>(
  StoriesFeedNotifier.new,
);

class StoriesFeedNotifier extends AsyncNotifier<List<StoryFeedGroup>> {
  @override
  Future<List<StoryFeedGroup>> build() async {
    final StoriesRepository repository = ref.watch(storiesRepositoryProvider);
    return repository.getFeed();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(storiesRepositoryProvider).getFeed(),
    );
  }

  /// Creates a story from an already-uploaded asset and refreshes the
  /// feed so the new ring appears immediately. Returns the created
  /// story. Throws the repository's error on failure.
  Future<Story> createStory({required String mediaId, String? caption}) async {
    final Story created = await ref
        .read(storiesRepositoryProvider)
        .createStory(mediaId: mediaId, caption: caption);
    await refresh();
    return created;
  }

  /// Deletes one of the user's own stories and refreshes the feed.
  Future<void> deleteStory(String storyId) async {
    await ref.read(storiesRepositoryProvider).deleteStory(storyId);
    await refresh();
  }
}
