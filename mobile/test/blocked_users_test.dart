// Regression tests for the block flow + first-start language screen
// (fix round, items 10 + 22).
//
// Item 10: the Privacy row in Settings used to show a dead "not
// available yet" snackbar — the app never called `POST /users/block`.
// These tests pin the real contract: block posts to `/users/block`
// with `{targetUserId}`, search queries `/users/search?q=`, and the
// screen's block button drives that POST end to end (mock HTTP layer).
// There is deliberately NO unblock test: the backend has no unblock
// endpoint (verified 2026-12-09), so the screen offers no unblock
// action — the test below asserts the honest note is shown instead.
//
// Item 22: the language-choice screen persists the pick and routes to
// /login. `pumpAndSettle` is avoided (spinner guidance in AGENTS.md);
// bounded pumps only.

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/features/settings/data/block_repository.dart';
import 'package:blablax/features/settings/presentation/screens/blocked_users_screen.dart';
import 'package:blablax/features/settings/presentation/screens/language_choice_screen.dart';
import 'package:blablax/features/settings/presentation/screens/settings_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

/// Captures every request and answers from a per-path handler, so the
/// repository tests assert the exact method + path + body the app sends.
class _CapturingAdapter implements HttpClientAdapter {
  _CapturingAdapter(this._handler);

  final ResponseBody Function(RequestOptions options) _handler;
  final List<RequestOptions> requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return _handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object value, [int status = 200]) {
  return ResponseBody.fromString(
    jsonEncode(value),
    status,
    headers: <String, List<String>>{
      Headers.contentTypeHeader: <String>['application/json'],
    },
  );
}

BlockRepository _repository(_CapturingAdapter adapter) {
  final Dio dio = Dio(BaseOptions(baseUrl: 'https://api.example.com'));
  dio.httpClientAdapter = adapter;
  return BlockRepository(dio);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('BlockRepository (POST /users/block contract)', () {
    test('blockUser posts targetUserId to /users/block', () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(<String, dynamic>{
          'id': 'block-1',
          'blockerId': 'me',
          'targetUserId': 'user-2',
        }, 201),
      );
      final BlockRepository repo = _repository(adapter);

      final String id = await repo.blockUser('user-2');

      expect(id, 'block-1');
      expect(adapter.requests, hasLength(1));
      final RequestOptions req = adapter.requests.single;
      expect(req.method, 'POST');
      expect(req.path, '/users/block');
      expect(req.data, <String, dynamic>{'targetUserId': 'user-2'});
    });

    test('searchUsers queries /users/search and parses public users',
        () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(<Object>[
          <String, dynamic>{
            'id': 'user-2',
            'displayName': 'Demo',
            'bio': 'hi',
          },
        ]),
      );
      final BlockRepository repo = _repository(adapter);

      final List<BlockableUser> users = await repo.searchUsers('Demo');

      expect(users, hasLength(1));
      expect(users.single.id, 'user-2');
      expect(users.single.displayName, 'Demo');
      final RequestOptions req = adapter.requests.single;
      expect(req.method, 'GET');
      expect(req.path, '/users/search');
      expect(req.queryParameters['q'], 'Demo');
    });

    test('searchUsers sends no request for a blank query', () async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) =>
            throw StateError('must not be called'),
      );
      final BlockRepository repo = _repository(adapter);

      expect(await repo.searchUsers('   '), isEmpty);
      expect(adapter.requests, isEmpty);
    });
  });

  group('BlockedUsersScreen', () {
    Future<void> pumpScreen(
      WidgetTester tester,
      _CapturingAdapter adapter,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            blockRepositoryProvider.overrideWith(
              (Ref ref) => _repository(adapter),
            ),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: BlockedUsersScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
    }

    testWidgets('empty blocked list shows the empty state + unblock note',
        (WidgetTester tester) async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) => _json(<Object>[]),
      );
      await pumpScreen(tester, adapter);

      expect(find.text('No blocked users yet'), findsOneWidget);
      expect(
        find.text(
          "Unblocking isn't available yet — the server doesn't offer an unblock option.",
        ),
        findsOneWidget,
      );
      // No decorative unblock button anywhere.
      expect(find.text('Unblock'), findsNothing);
    });

    testWidgets('searching and blocking a user posts to /users/block',
        (WidgetTester tester) async {
      final _CapturingAdapter adapter = _CapturingAdapter(
        (RequestOptions options) {
          if (options.path == '/users/search') {
            return _json(<Object>[
              <String, dynamic>{'id': 'user-2', 'displayName': 'Demo'},
            ]);
          }
          if (options.path == '/users/block') {
            return _json(<String, dynamic>{
              'id': 'block-1',
              'blockerId': 'me',
              'targetUserId': 'user-2',
            }, 201);
          }
          return _json(<String, dynamic>{});
        },
      );
      await pumpScreen(tester, adapter);

      await tester.enterText(
        find.byKey(const Key('blockSearchField')),
        'Demo',
      );
      await tester.tap(find.byKey(const Key('blockSearchButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byKey(const Key('blockUserButton-user-2')), findsOneWidget);
      await tester.tap(find.byKey(const Key('blockUserButton-user-2')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Confirm dialog, then the real POST.
      expect(find.byKey(const Key('blockConfirmButton')), findsOneWidget);
      await tester.tap(find.byKey(const Key('blockConfirmButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        adapter.requests.any(
          (RequestOptions r) =>
              r.method == 'POST' &&
              r.path == '/users/block' &&
              (r.data as Map<String, dynamic>)['targetUserId'] == 'user-2',
        ),
        isTrue,
      );
      expect(find.text('User blocked'), findsOneWidget);
      // The blocked user now appears in the blocked list (the search
      // field still holds the typed query, so match the ListTile).
      expect(find.widgetWithText(ListTile, 'Demo'), findsOneWidget);
      expect(find.text('No blocked users yet'), findsNothing);
    });
  });

  group('LanguageChoiceScreen (item 22)', () {
    testWidgets('picking Arabic persists it and routes to /login',
        (WidgetTester tester) async {
      final ProviderContainer container = ProviderContainer();
      final GoRouter router = GoRouter(
        initialLocation: '/language-choice',
        routes: <RouteBase>[
          GoRoute(
            path: '/language-choice',
            builder: (BuildContext context, GoRouterState state) =>
                const LanguageChoiceScreen(),
          ),
          GoRoute(
            path: '/login',
            builder: (BuildContext context, GoRouterState state) =>
                const Scaffold(body: Text('Login')),
          ),
        ],
      );
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp.router(
            routerConfig: router,
            localizationsDelegates:
                AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('en'),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      await tester.tap(find.byKey(const Key('langArabicOption')));
      await tester.tap(find.byKey(const Key('langContinueButton')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Login'), findsOneWidget);
      expect(container.read(localeProvider), const Locale('ar'));
      final SharedPreferences prefs =
          await SharedPreferences.getInstance();
      expect(prefs.getString('blablax_locale'), 'ar');
      expect(await hasSavedLocaleChoice(), isTrue);
    });
  });
}
