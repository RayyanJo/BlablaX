import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/translation_service.dart';

/// TranslationService against MyMemory (fix round, item 20).
///
/// The service is complete and unit-tested, but NOT wired to any UI:
/// no free provider verified with a live translation from the sandbox
/// on 2026-12-09 (MyMemory answers HTTP 429 — the shared egress IP
/// spent its anonymous daily quota; LibreTranslate.com needs an API
/// key; Argos returns empty responses; Google's free endpoint is
/// bot-blocked). These tests prove the parsing + quota-error mapping
/// with a stubbed transport, so wiring the button is a one-step UI
/// change once a live translation verifies.
///
/// Plain `test`, NOT `testWidgets`: Dio drives real async machinery
/// that never completes inside testWidgets' fake-async zone in this
/// sandbox (see AGENTS.md).
class _StubAdapter implements HttpClientAdapter {
  _StubAdapter({required this.body, this.statusCode = 200});

  final Map<String, dynamic> body;
  final int statusCode;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: <String, List<String>>{
        Headers.contentTypeHeader: <String>[Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

TranslationService _service(_StubAdapter adapter) {
  final Dio dio = Dio()..httpClientAdapter = adapter;
  return TranslationService(dio: dio);
}

void main() {
  group('TranslationService (MyMemory)', () {
    test('returns the translated text on success', () async {
      final _StubAdapter adapter = _StubAdapter(
        body: <String, dynamic>{
          'responseData': <String, dynamic>{
            'translatedText': 'مرحبا كيف حالك',
          },
          'responseStatus': 200,
        },
      );
      final String out = await _service(adapter).translate(
        'Hello how are you',
        sourceLang: 'en',
        targetLang: 'ar',
      );
      expect(out, 'مرحبا كيف حالك');
      expect(
        adapter.requests.single.uri.queryParameters['langpair'],
        'en|ar',
      );
    });

    test('auto-detect picks ar->en for Arabic text, en->ar otherwise',
        () async {
      final _StubAdapter adapter = _StubAdapter(
        body: <String, dynamic>{
          'responseData': <String, dynamic>{'translatedText': 'x'},
          'responseStatus': 200,
        },
      );
      final TranslationService service = _service(adapter);
      await service.translate('مرحبا', targetLang: 'en');
      await service.translate('Hello', targetLang: 'ar');
      expect(
        adapter.requests[0].uri.queryParameters['langpair'],
        'ar|en',
      );
      expect(
        adapter.requests[1].uri.queryParameters['langpair'],
        'en|ar',
      );
    });

    test('same-language input returns as-is without a request', () async {
      final _StubAdapter adapter = _StubAdapter(
        body: <String, dynamic>{
          'responseData': <String, dynamic>{'translatedText': 'x'},
          'responseStatus': 200,
        },
      );
      final String out = await _service(adapter).translate(
        'مرحبا',
        sourceLang: 'ar',
        targetLang: 'ar',
      );
      expect(out, 'مرحبا');
      expect(adapter.requests, isEmpty);
    });

    test('quota warning text maps to TranslationQuotaException', () async {
      final _StubAdapter adapter = _StubAdapter(
        body: <String, dynamic>{
          'responseData': <String, dynamic>{
            'translatedText':
                'MYMEMORY WARNING: YOU USED ALL AVAILABLE FREE TRANSLATIONS FOR TODAY.',
          },
          'responseStatus': 429,
        },
      );
      await expectLater(
        _service(adapter).translate('Hello', targetLang: 'ar'),
        throwsA(isA<TranslationQuotaException>()),
      );
    });

    test('HTTP 429 maps to TranslationQuotaException', () async {
      final _StubAdapter adapter = _StubAdapter(
        statusCode: 429,
        body: <String, dynamic>{
          'responseData': <String, dynamic>{'translatedText': ''},
          'responseStatus': 429,
        },
      );
      await expectLater(
        _service(adapter).translate('Hello', targetLang: 'ar'),
        throwsA(isA<TranslationQuotaException>()),
      );
    });
  });
}
