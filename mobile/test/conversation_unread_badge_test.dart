import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/chat/presentation/screens/conversation_list_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

// Fix round 2, item 7: an unread-message count badge on each chat in
// the conversation list. Contract: GET /conversations items include
// `unreadCount` (int) — parsed by Conversation.fromJson and rendered
// by UnreadBadge (count > 0 only, hidden at 0). NOTE: the live backend
// does not send `unreadCount` yet (no `unread` field in
// backend/src/conversations/), so live verification is blocked on the
// backend half — these tests pin the app half against the contract.

class _FakeConversationsNotifier extends ConversationsNotifier {
  _FakeConversationsNotifier(this._conversations);

  final List<Conversation> _conversations;

  @override
  Future<List<Conversation>> build() async => _conversations;
}

class _FakeArchivedNotifier extends ArchivedConversationsNotifier {
  _FakeArchivedNotifier(this._conversations);

  final List<Conversation> _conversations;

  @override
  Future<List<Conversation>> build() async => _conversations;
}

Conversation _conversation(
  String id,
  String title, {
  int unreadCount = 0,
}) =>
    Conversation(
      id: id,
      title: title,
      isGroup: false,
      unreadCount: unreadCount,
      updatedAt: DateTime(2026, 12, 9, 10, 0),
      participantIds: const <String>['u1', 'u2'],
    );

void main() {
  group('unread badge (fix round 2, item 7)', () {
    test('Conversation.fromJson parses the backend unreadCount', () {
      final Conversation withCount = Conversation.fromJson(
        <String, dynamic>{
          'id': 'c1',
          'title': 'Chat',
          'type': 'dm',
          'unreadCount': 5,
          'participantIds': <String>['u1', 'u2'],
          'updatedAt': '2026-12-09T10:00:00.000',
        },
      );
      expect(withCount.unreadCount, 5);

      // Absent on older payloads = 0, never a crash, never a badge.
      final Conversation withoutCount = Conversation.fromJson(
        <String, dynamic>{
          'id': 'c2',
          'title': 'Chat',
          'type': 'dm',
          'participantIds': <String>['u1', 'u2'],
          'updatedAt': '2026-12-09T10:00:00.000',
        },
      );
      expect(withoutCount.unreadCount, 0);
    });

    Future<void> pumpList(
      WidgetTester tester,
      List<Conversation> conversations,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            conversationsProvider.overrideWith(
              () => _FakeConversationsNotifier(conversations),
            ),
            archivedConversationsProvider.overrideWith(
              () => _FakeArchivedNotifier(const <Conversation>[]),
            ),
            deletedMessageIdsProvider
                .overrideWith((Ref ref) => <String>{}),
          ],
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale('en'),
            home: ConversationListScreen(),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
    }

    testWidgets('shows the count badge when unreadCount > 0',
        (WidgetTester tester) async {
      await pumpList(tester, <Conversation>[
        _conversation('c1', 'Chat One', unreadCount: 3),
        _conversation('c2', 'Chat Two'),
      ]);

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('hides the badge when unreadCount is 0',
        (WidgetTester tester) async {
      await pumpList(tester, <Conversation>[
        _conversation('c1', 'Chat One'),
        _conversation('c2', 'Chat Two', unreadCount: 0),
      ]);

      expect(find.text('Chat One'), findsOneWidget);
      expect(find.text('Chat Two'), findsOneWidget);
      // No badge digits anywhere: neither tile shows a count.
      expect(find.text('1'), findsNothing);
      expect(find.text('2'), findsNothing);
    });

    testWidgets('caps a large count at 99+',
        (WidgetTester tester) async {
      await pumpList(tester, <Conversation>[
        _conversation('c1', 'Chat One', unreadCount: 150),
      ]);

      expect(find.text('99+'), findsOneWidget);
    });
  });
}
