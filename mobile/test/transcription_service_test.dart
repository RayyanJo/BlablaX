import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/core/network/api_client.dart';
import 'package:blablax/features/ai/data/transcription_service.dart';

/// TranscriptionService remote-URL path (diagnosed 2026-12-09).
///
/// `ChatScreen._transcribe` passes `Message.mediaUrl` — for a synced
/// voice note that is a remote presigned URL, not a local file.
/// `MultipartFile.fromFile` on a URL used to throw, so transcribing
/// any received voice note always failed. The service now downloads
/// the bytes first (with a bare Dio — the API client's auth
/// interceptor would attach the JWT to the B2 presigned URL and S3
/// rejects a request carrying both a signature and an Authorization
/// header) and uploads from bytes.
///
/// The fake adapters capture the requests so the tests can assert:
/// the download carried NO Authorization header, and the upload to
/// /ai/transcribe carried the downloaded bytes under the original
/// filename with an explicit audio content type.
///
/// Plain `test`, NOT `testWidgets`: the service drives Dio (real async
/// machinery — platform channels, FormData streams, response
/// transformers), and async dart:io / real async work never completes
/// inside testWidgets' fake-async zone in this sandbox (see
/// AGENTS.md). As testWidgets these three tests hung forever on the
/// first `await service.transcribe(...)`; as plain tests they run.

class _StubAdapter implements HttpClientAdapter {
  _StubAdapter({required this.audioBytes, this.lowConfidence = false});

  final List<int> audioBytes;
  final bool lowConfidence;
  final List<RequestOptions> requests = <RequestOptions>[];
  final List<List<int>> uploadBodies = <List<int>>[];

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
      // The presigned download: raw audio bytes, no JSON.
      return ResponseBody.fromBytes(audioBytes, 200);
    }
    if (options.path == '/ai/transcribe' && options.method == 'POST') {
      final List<int> body = <int>[];
      if (requestStream != null) {
        await for (final Uint8List chunk in requestStream) {
          body.addAll(chunk);
        }
      }
      uploadBodies.add(body);
      return _json(<String, dynamic>{
        'text': 'إدار جميطال عطالة ماني بحق عرف',
        'convertedToMsa': false,
        'requestedLocale': 'ar-JO',
        'detectedLanguage': 'ar',
        'model': 'whisper-large-v3-turbo',
        'lowConfidence': lowConfidence,
      }, 201);
    }
    return _json(<String, dynamic>{'message': 'not found'}, 404);
  }

  @override
  void close({bool force = false}) {}
}

void _mockSecureStorage() {
  // Secure storage has no platform channel in tests: reads return null.
  const MethodChannel channel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(channel, (MethodCall call) async => null);
  addTearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null),
  );
}

TranscriptionService _service(_StubAdapter apiAdapter, _StubAdapter downloadAdapter) {
  final Dio apiDio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
  apiDio.httpClientAdapter = apiAdapter;
  final Dio downloadDio = Dio();
  downloadDio.httpClientAdapter = downloadAdapter;
  return TranscriptionService(api: ApiClient(dio: apiDio), downloadDio: downloadDio);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a remote mediaUrl is downloaded (no auth header) then transcribed', () async {
    _mockSecureStorage();

    final _StubAdapter apiAdapter =
        _StubAdapter(audioBytes: <int>[0x66, 0x74, 0x79, 0x70]);
    final _StubAdapter downloadAdapter =
        _StubAdapter(audioBytes: <int>[0x66, 0x74, 0x79, 0x70]);
    final TranscriptionService service = _service(apiAdapter, downloadAdapter);

    final TranscriptionResult result = await service.transcribe(
      audioPath:
          'https://b2.example.com/blablax-media/u1/voice.m4a?X-Amz-Signature=abc',
      languageId: 'ar-JO',
      outputStyle: TranscriptOutputStyle.verbatim,
    );

    expect(result.text, 'إدار جميطال عطالة ماني بحق عرف');
    expect(result.lowConfidence, isFalse);

    // The download hit B2 with no Authorization header (S3 rejects a
    // presigned URL + Authorization header combination).
    expect(downloadAdapter.requests.length, 1);
    expect(
      downloadAdapter.requests.first.uri.toString(),
      contains('b2.example.com'),
    );
    expect(
      downloadAdapter.requests.first.headers.containsKey('Authorization'),
      isFalse,
    );

    // The upload went to /ai/transcribe with the downloaded bytes as
    // multipart `audio` under the original filename.
    expect(apiAdapter.requests.length, 1);
    expect(apiAdapter.requests.first.path, '/ai/transcribe');
    final String uploadBody =
        String.fromCharCodes(apiAdapter.uploadBodies.single);
    expect(uploadBody, contains('filename="voice.m4a"'));
    expect(uploadBody.toLowerCase(), contains('content-type: audio/m4a'));
    expect(uploadBody, contains('name="language"'));
  });

  test('lowConfidence from the server is parsed and kept', () async {
    _mockSecureStorage();

    final _StubAdapter apiAdapter = _StubAdapter(
      audioBytes: <int>[0x66, 0x74, 0x79, 0x70],
      lowConfidence: true,
    );
    final _StubAdapter downloadAdapter =
        _StubAdapter(audioBytes: <int>[0x66, 0x74, 0x79, 0x70]);
    final TranscriptionService service = _service(apiAdapter, downloadAdapter);

    final TranscriptionResult result = await service.transcribe(
      audioPath:
          'https://b2.example.com/blablax-media/u1/voice.m4a?X-Amz-Signature=abc',
      languageId: 'ar-JO',
      outputStyle: TranscriptOutputStyle.verbatim,
    );

    expect(result.lowConfidence, isTrue);
    expect(result.text, 'إدار جميطال عطالة ماني بحق عرف');
  });

  test('a local file is uploaded from disk with an explicit content type', () async {
    _mockSecureStorage();

    final _StubAdapter apiAdapter =
        _StubAdapter(audioBytes: <int>[0x66, 0x74, 0x79, 0x70]);
    final _StubAdapter downloadAdapter =
        _StubAdapter(audioBytes: <int>[0x66, 0x74, 0x79, 0x70]);
    final TranscriptionService service = _service(apiAdapter, downloadAdapter);

    final File file = File('${Directory.systemTemp.path}/blablax-test-voice.m4a');
    // Sync file APIs only: async dart:io never completes inside
    // testWidgets in this sandbox (see AGENTS.md).
    file.writeAsBytesSync(<int>[0x66, 0x74, 0x79, 0x70, 0x00, 0x01]);
    addTearDown(() {
      if (file.existsSync()) file.deleteSync();
    });

    final TranscriptionResult result = await service.transcribe(
      audioPath: file.path,
      languageId: 'auto',
      outputStyle: TranscriptOutputStyle.verbatim,
    );

    expect(result.text, 'إدار جميطال عطالة ماني بحق عرف');
    // No download happened for a local path.
    expect(downloadAdapter.requests, isEmpty);
    final String uploadBody =
        String.fromCharCodes(apiAdapter.uploadBodies.single);
    expect(uploadBody, contains('filename="blablax-test-voice.m4a"'));
    expect(uploadBody.toLowerCase(), contains('content-type: audio/m4a'));
  });
}
