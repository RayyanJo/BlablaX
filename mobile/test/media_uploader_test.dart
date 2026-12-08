import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/errors/app_exceptions.dart';
import 'package:blablax/features/media/data/media_uploader.dart';

/// Captures every request the uploader makes (API + B2 PUT) so the
/// headers of the presigned PUT can be asserted exactly.
class _CapturingAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = <RequestOptions>[];

  /// Raw bodies of the presigned PUTs, in order — lets a test assert
  /// the exact bytes that left the device.
  final List<List<int>> putBodies = <List<int>>[];

  /// The presigned URL the fake presign returns. It carries the
  /// checksum as a QUERY param (as B2 does) — the header must NOT
  /// be sent even though the query param is present.
  String presignUploadUrl =
      'https://b2.example.com/blablax-media/test.jpg?x-amz-checksum-crc32=AAAAAA%3D%3D&X-Amz-Signature=abc';

  int putStatus = 200;

  ResponseBody _json(Object data, int status) => ResponseBody.fromString(
        jsonEncode(data),
        status,
        headers: <String, List<String>>{
          Headers.contentTypeHeader: <String>[Headers.jsonContentType],
        },
      );

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final Uri uri = options.uri;
    if (uri.host == 'b2.example.com') {
      final List<int> body = <int>[];
      if (requestStream != null) {
        await for (final Uint8List chunk in requestStream) {
          body.addAll(chunk);
        }
      }
      putBodies.add(body);
      return ResponseBody.fromString('', putStatus);
    }
    if (requestStream != null) {
      await for (final Uint8List _ in requestStream) {}
    }
    if (options.path == '/media/presign' && options.method == 'POST') {
      return _json(<String, dynamic>{
        'mediaId': 'media-1',
        's3Key': 'u1/test.jpg',
        'uploadUrl': presignUploadUrl,
        'expiresInSeconds': 900,
        'bucket': 'blablax-media',
      }, 201);
    }
    if (options.path == '/media/media-1/complete') {
      return _json(<String, dynamic>{}, 200);
    }
    if (options.path == '/media/abc/url') {
      return _json(<String, dynamic>{
        'url': 'https://cdn.example.com/test.jpg',
        'expiresInSeconds': 900,
      }, 200);
    }
    return _json(<String, dynamic>{'message': 'not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

MediaUploader _uploader(_CapturingAdapter adapter) {
  final Dio apiDio = Dio(
    BaseOptions(baseUrl: 'https://api.example.com'),
  );
  apiDio.httpClientAdapter = adapter;
  final Dio uploadDio = Dio();
  uploadDio.httpClientAdapter = adapter;
  return MediaUploader(apiDio, uploadDio: uploadDio);
}

void main() {
  group('MediaUploader (batch B)', () {
    test('presign -> PUT -> complete returns the media id', () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);

      final MediaUploadResult result = await uploader.uploadBytes(
        filename: 'photo.jpg',
        contentType: 'image/jpeg',
        bytes: <int>[1, 2, 3],
      );

      expect(result.mediaId, 'media-1');
      expect(result.contentType, 'image/jpeg');
      expect(adapter.requests.length, 3);
      expect(adapter.requests[0].path, '/media/presign');
      expect(adapter.requests[1].uri.toString(),
          adapter.presignUploadUrl);
      expect(adapter.requests[2].path, '/media/media-1/complete');
    });

    test('REGRESSION: the PUT sends Content-Type only — no checksum '
        'header, no Authorization', () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);

      await uploader.uploadBytes(
        filename: 'photo.jpg',
        contentType: 'image/jpeg',
        bytes: <int>[1, 2, 3],
      );

      final RequestOptions put = adapter.requests[1];
      final Map<String, String> headers = <String, String>{
        for (final MapEntry<String, dynamic> e in put.headers.entries)
          e.key.toLowerCase(): e.value.toString(),
      };
      // B2 400s when this header is sent — the presigned URL's query
      // carries the checksum, the header must not.
      expect(headers.containsKey('x-amz-checksum-crc32'), isFalse);
      // The bare upload Dio must not attach the account token.
      expect(headers.containsKey('authorization'), isFalse);
      // The one header that IS sent.
      expect(headers['content-type'], contains('image/jpeg'));
      expect(put.uri.queryParameters['x-amz-checksum-crc32'],
          'AAAAAA==');
    });

    test('a 400 from the PUT surfaces as an honest upload error',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter()..putStatus = 400;
      final MediaUploader uploader = _uploader(adapter);

      await expectLater(
        uploader.uploadBytes(
          filename: 'photo.jpg',
          contentType: 'image/jpeg',
          bytes: <int>[1, 2, 3],
        ),
        throwsA(isA<AppException>()),
      );
    });

    test('files over 100 MB are rejected before any network call',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);

      await expectLater(
        uploader.uploadBytes(
          filename: 'huge.mp4',
          contentType: 'video/mp4',
          bytes: List<int>.filled(kMaxMediaBytes + 1, 0),
        ),
        throwsA(isA<AppException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('uploadFile uploads a real file (compression falls back to '
        'the original when the native compressor is unavailable)',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);
      final File file = File(
        '${Directory.systemTemp.path}/blablax_uploader_test.jpg',
      );
      await file.writeAsBytes(<int>[1, 2, 3, 4]);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });

      final MediaUploadResult result = await uploader.uploadFile(file);

      expect(result.mediaId, 'media-1');
      expect(result.contentType, 'image/jpeg');
    });

    test('uploadFile with compressImage:false uploads the ORIGINAL '
        'bytes unchanged (Original quality skips compression)', () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);
      final File file = File(
        '${Directory.systemTemp.path}/blablax_uploader_original.jpg',
      );
      const List<int> original = <int>[10, 20, 30, 40, 50];
      await file.writeAsBytes(original);
      addTearDown(() async {
        if (await file.exists()) await file.delete();
      });

      final MediaUploadResult result =
          await uploader.uploadFile(file, compressImage: false);

      expect(result.mediaId, 'media-1');
      expect(adapter.putBodies, <List<int>>[original]);
    });

    test('resolveUrl returns the fresh presigned URL for a bare id',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);

      final String url = await uploader.resolveUrl('abc');

      expect(url, 'https://cdn.example.com/test.jpg');
      expect(adapter.requests.length, 1);
      expect(adapter.requests.single.path, '/media/abc/url');
    });

    test('resolveUrl passes a full URL through without a request',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter();
      final MediaUploader uploader = _uploader(adapter);

      final String url = await uploader.resolveUrl(
        'https://cdn.example.com/already.jpg',
      );

      expect(url, 'https://cdn.example.com/already.jpg');
      expect(adapter.requests, isEmpty);
    });
  });

  group('contentTypeForFile', () {
    test('maps known extensions, falls back to octet-stream', () {
      expect(contentTypeForFile('a.jpg'), 'image/jpeg');
      expect(contentTypeForFile('a.jpeg'), 'image/jpeg');
      expect(contentTypeForFile('a.PNG'), 'image/png');
      expect(contentTypeForFile('a.webp'), 'image/webp');
      expect(contentTypeForFile('a.mp4'), 'video/mp4');
      expect(contentTypeForFile('a.ogg'), 'audio/ogg');
      expect(contentTypeForFile('a.mp3'), 'audio/mpeg');
      expect(contentTypeForFile('a.pdf'), 'application/pdf');
      // .m4a (AAC voice notes) has no backend allow-list entry: it
      // uploads as octet-stream, never as a mislabelled audio/mpeg.
      expect(contentTypeForFile('voice.m4a'), 'application/octet-stream');
      expect(contentTypeForFile('a.unknown'), 'application/octet-stream');
    });
  });
}
