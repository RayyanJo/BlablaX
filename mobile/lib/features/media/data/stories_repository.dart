import 'package:dio/dio.dart';
import 'package:blablax/core/errors/app_exceptions.dart';

/// One story (24h status item). `mediaUrl` is a fresh presigned GET
/// URL from the server — never stored, resolved per feed load. The
/// server enforces the 24h expiry, so the feed never contains an
/// expired story; [isExpired] is only a client-side guard for a stale
/// cached item.
class Story {
  const Story({
    required this.id,
    required this.mediaUrl,
    required this.mediaType,
    this.caption,
    required this.createdAt,
    required this.expiresAt,
  });

  factory Story.fromJson(Map<String, dynamic> json) {
    return Story(
      id: json['id'] as String,
      mediaUrl: (json['mediaUrl'] as String?) ?? '',
      mediaType: (json['mediaType'] as String?) ?? 'image',
      caption: json['caption'] as String?,
      createdAt: json['createdAt'] == null
          ? DateTime.now()
          : DateTime.parse(json['createdAt'] as String),
      expiresAt: json['expiresAt'] == null
          ? DateTime.now().add(const Duration(hours: 24))
          : DateTime.parse(json['expiresAt'] as String),
    );
  }

  final String id;
  final String mediaUrl;
  final String mediaType;
  final String? caption;
  final DateTime createdAt;
  final DateTime expiresAt;

  bool get isVideo => mediaType == 'video';
  bool get isExpired => DateTime.now().isAfter(expiresAt);

  /// Time left before the story disappears (never negative).
  Duration get remaining {
    final Duration left = expiresAt.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }
}

/// One user's stories in the feed: their identity plus their (live)
/// stories, newest first within the group.
class StoryFeedGroup {
  const StoryFeedGroup({
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    required this.stories,
  });

  factory StoryFeedGroup.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> user =
        (json['user'] as Map<String, dynamic>?) ?? <String, dynamic>{};
    final List<dynamic> rawStories =
        (json['stories'] as List<dynamic>?) ?? const <dynamic>[];
    return StoryFeedGroup(
      userId: (user['id'] as String?) ?? '',
      displayName: (user['displayName'] as String?) ?? '',
      avatarUrl: user['avatarUrl'] as String?,
      stories: rawStories
          .whereType<Map<String, dynamic>>()
          .map(Story.fromJson)
          .where((Story s) => !s.isExpired)
          .toList(),
    );
  }

  final String userId;
  final String displayName;
  final String? avatarUrl;
  final List<Story> stories;

  bool get isEmpty => stories.isEmpty;
}

/// Stories (24h status) repository. Endpoints follow the frozen batch-B
/// contract: `POST /stories {mediaId, caption?}`, `GET /stories/feed`,
/// `GET /stories/mine`, `DELETE /stories/:id`. No fake stories are ever
/// seeded — an empty feed renders the honest empty state.
abstract class StoriesRepository {
  Future<Story> createStory({required String mediaId, String? caption});

  Future<List<StoryFeedGroup>> getFeed();

  Future<List<Story>> getMine();

  Future<void> deleteStory(String storyId);
}

class StoriesRepositoryImpl implements StoriesRepository {
  StoriesRepositoryImpl(this._dio);

  final Dio _dio;

  @override
  Future<Story> createStory({required String mediaId, String? caption}) async {
    try {
      final Response<Map<String, dynamic>> res =
          await _dio.post<Map<String, dynamic>>(
        '/stories',
        data: <String, dynamic>{
          'mediaId': mediaId,
          if (caption != null && caption.isNotEmpty) 'caption': caption,
        },
      );
      return Story.fromJson(res.data ?? <String, dynamic>{});
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<StoryFeedGroup>> getFeed() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/stories/feed');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(StoryFeedGroup.fromJson)
          .where((StoryFeedGroup g) => !g.isEmpty)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<List<Story>> getMine() async {
    try {
      final Response<List<dynamic>> res =
          await _dio.get<List<dynamic>>('/stories/mine');
      final List<dynamic> data = res.data ?? const <dynamic>[];
      return data
          .whereType<Map<String, dynamic>>()
          .map(Story.fromJson)
          .where((Story s) => !s.isExpired)
          .toList();
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  @override
  Future<void> deleteStory(String storyId) async {
    try {
      await _dio.delete<void>('/stories/$storyId');
    } on DioException catch (e) {
      throw _mapError(e);
    }
  }

  AppException _mapError(DioException e) {
    final Object? data = e.response?.data;
    Object? rawMessage;
    if (data is Map<String, dynamic>) {
      rawMessage = data['message'];
    }
    final String? serverMessage = rawMessage is List
        ? rawMessage.map((Object? v) => v.toString()).join(', ')
        : rawMessage?.toString();
    return AppException(
      serverMessage ?? e.message ?? 'Something went wrong.',
    );
  }
}
