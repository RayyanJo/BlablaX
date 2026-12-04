import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/media/data/stories_repository.dart';

class _StoriesAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];

  ResponseBody _json(Object data, int status) => ResponseBody.fromString(
        jsonEncode(data),
        status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        },
      );

  Map<String, dynamic> _story(
    String id, {
    String mediaType = 'image',
    bool expired = false,
  }) {
    final DateTime now = DateTime.now();
    return <String, dynamic>{
      'id': id,
      'mediaUrl': 'https://cdn.example.com/$id.jpg',
      'mediaType': mediaType,
      'caption': 'hello',
      'createdAt': now.subtract(const Duration(hours: 1)).toIso8601String(),
      'expiresAt': expired
          ? now.subtract(const Duration(hours: 1)).toIso8601String()
          : now.add(const Duration(hours: 23)).toIso8601String(),
    };
  }

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (requestStream != null) {
      await for (final Uint8List _ in requestStream) {}
    }
    if (options.path == '/stories' && options.method == 'POST') {
      return _json(_story('s-new'), 201);
    }
    if (options.path == '/stories/feed') {
      return _json(<dynamic>[
        <String, dynamic>{
          'user': <String, dynamic>{
            'id': 'u1',
            'displayName': 'Sara',
            'avatarUrl': 'https://cdn.example.com/avatar.jpg',
          },
          'stories': <dynamic>[
            _story('s1'),
            // Expired an hour ago: the feed must not surface it.
            _story('s-expired', expired: true),
          ],
        },
        <String, dynamic>{
          'user': <String, dynamic>{
            'id': 'u2',
            'displayName': 'Omar',
          },
          'stories': <dynamic>[
            _story('s2', mediaType: 'video'),
          ],
        },
      ], 200);
    }
    if (options.path == '/stories/mine') {
      return _json(<dynamic>[
        _story('s-mine'),
        _story('s-mine-expired', expired: true),
      ], 200);
    }
    if (options.path == '/stories/s1' && options.method == 'DELETE') {
      return _json(<String, dynamic>{'deleted': true}, 200);
    }
    return _json(<String, dynamic>{'message': 'not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

StoriesRepository _repository(_StoriesAdapter adapter) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
  dio.httpClientAdapter = adapter;
  return StoriesRepositoryImpl(dio);
}

void main() {
  group('StoriesRepository (batch B)', () {
    test('createStory posts the media id and returns the story', () async {
      final _StoriesAdapter adapter = _StoriesAdapter();
      final StoriesRepository repository = _repository(adapter);

      final Story story = await repository.createStory(
        mediaId: 'media-1',
        caption: 'hello',
      );

      expect(story.id, 's-new');
      expect(story.mediaType, 'image');
      expect(story.caption, 'hello');
      final RequestOptions post = adapter.requests.single;
      expect(post.path, '/stories');
      expect(post.data['mediaId'], 'media-1');
      expect(post.data['caption'], 'hello');
    });

    test('getFeed groups by user and drops expired stories', () async {
      final _StoriesAdapter adapter = _StoriesAdapter();
      final StoriesRepository repository = _repository(adapter);

      final List<StoryFeedGroup> feed = await repository.getFeed();

      expect(feed.length, 2);
      expect(feed[0].userId, 'u1');
      expect(feed[0].displayName, 'Sara');
      expect(feed[0].stories.map((Story s) => s.id), <String>['s1']);
      expect(feed[1].stories.single.isVideo, isTrue);
    });

    test('getMine drops expired stories', () async {
      final _StoriesAdapter adapter = _StoriesAdapter();
      final StoriesRepository repository = _repository(adapter);

      final List<Story> mine = await repository.getMine();

      expect(mine.map((Story s) => s.id), <String>['s-mine']);
    });

    test('deleteStory calls DELETE on the story id', () async {
      final _StoriesAdapter adapter = _StoriesAdapter();
      final StoriesRepository repository = _repository(adapter);

      await repository.deleteStory('s1');

      expect(adapter.requests.single.path, '/stories/s1');
      expect(adapter.requests.single.method, 'DELETE');
    });

    test('a server error surfaces as AppException', () async {
      final _StoriesAdapter adapter = _StoriesAdapter();
      final StoriesRepository repository = _repository(adapter);

      await expectLater(
        repository.deleteStory('nope'),
        throwsA(isA<AppException>()),
      );
    });
  });

  group('Story model', () {
    test('remaining is zero once expired', () {
      final Story expired = Story(
        id: 's',
        mediaUrl: 'https://example.com/s.jpg',
        mediaType: 'image',
        createdAt: DateTime.now().subtract(const Duration(hours: 25)),
        expiresAt: DateTime.now().subtract(const Duration(hours: 1)),
      );
      expect(expired.isExpired, isTrue);
      expect(expired.remaining, Duration.zero);
    });
  });
}
