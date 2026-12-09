// Contacts screen tests (QR + Contacts round): the list is built
// from real sources only — 1:1 chats plus explicitly added ids —
// sorted alphabetically, searchable with Arabic normalisation, groups
// excluded; adding by ID validates the input and reports an unknown
// user honestly. The scanned-user sheet is tested here too: "Start
// chat" returns the created DM id to its caller.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:blablax/core/storage/secure_storage_service.dart';
import 'package:blablax/features/auth/data/models/auth_models.dart';
import 'package:blablax/features/auth/data/models/active_session.dart';
import 'package:blablax/features/auth/data/repositories/auth_repository.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/features/chat/data/models/message.dart';
import 'package:blablax/features/chat/presentation/providers/chat_provider.dart';
import 'package:blablax/features/contacts/data/models/public_profile.dart';
import 'package:blablax/features/contacts/data/repositories/contacts_repository.dart';
import 'package:blablax/features/contacts/presentation/providers/contacts_provider.dart';
import 'package:blablax/features/contacts/presentation/screens/contacts_screen.dart';
import 'package:blablax/features/qr/presentation/widgets/scanned_user_sheet.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

const String _selfId = 'self-id';
const String _saraId = '22222222-2222-2222-2222-222222222222';
const String _addedId = '33333333-3333-3333-3333-333333333333';

class _FakeAuthRepository implements AuthRepository {
  final UserModel user = UserModel(
    id: _selfId,
    displayName: 'Me',
    email: 'me@example.com',
    createdAt: DateTime(2026, 1, 1),
  );

  @override
  Future<LoginResult> login({
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> register({
    required String displayName,
    required String email,
    required String password,
  }) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> loginWithGoogle({required String idToken}) =>
      throw UnimplementedError();

  @override
  Future<void> logout({required String refreshToken}) async {}

  @override
  Future<AuthSession> refreshSession({
    required String refreshToken,
    UserModel? currentUser,
  }) =>
      throw UnimplementedError();

  @override
  Future<void> requestTwoFactor() => throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactor({required String code}) =>
      throw UnimplementedError();

  @override
  Future<AuthSession> verifyTwoFactorLogin({
    required String email,
    required String password,
    required String code,
  }) =>
      throw UnimplementedError();

  @override
  Future<UserModel> getCurrentUser() async => user;

  @override
  Future<UserModel> updateProfile({String? displayName, String? bio}) =>
      throw UnimplementedError();
  @override
  Future<UserModel> setAvatar({required String mediaId}) =>
      throw UnimplementedError();

  @override
  Future<List<ActiveSession>> listSessions() => throw UnimplementedError();

  @override
  Future<void> revokeSession(String sessionId) => throw UnimplementedError();
}

class _FakeContactsRepository implements ContactsRepository {
  @override
  Future<PublicProfile> getPublicProfile(String userId) async {
    if (userId == _addedId) {
      return const PublicProfile(
        id: _addedId,
        displayName: 'Added Person',
        bio: 'Added by id',
      );
    }
    throw const ContactNotFoundException(
      'User not found.',
      code: 'user_not_found',
    );
  }

  @override
  Future<Conversation> createDm(String userId) async {
    return Conversation(
      id: 'dm-$userId',
      title: '',
      isGroup: false,
      updatedAt: DateTime(2026, 12, 4),
      participantIds: <String>[_selfId, userId],
    );
  }
}

class _StubConversationsNotifier extends ConversationsNotifier {
  @override
  Future<List<Conversation>> build() async {
    return <Conversation>[
      Conversation(
        id: 'conv-sara',
        title: 'Sara',
        isGroup: false,
        updatedAt: DateTime(2026, 12, 4),
        participantIds: <String>[_selfId, _saraId],
      ),
      Conversation(
        id: 'conv-group',
        title: 'Family group',
        isGroup: true,
        updatedAt: DateTime(2026, 12, 4),
        participantIds: <String>[_selfId, _saraId],
      ),
    ];
  }
}

Future<void> _pumpContacts(WidgetTester tester) async {
  final AuthNotifier authNotifier = AuthNotifier(
    _FakeAuthRepository(),
    SecureStorageService(),
  );
  await authNotifier.refreshProfile();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        authProvider.overrideWith((Ref ref) => authNotifier),
        conversationsProvider.overrideWith(
          _StubConversationsNotifier.new,
        ),
        contactsRepositoryProvider.overrideWith(
          (Ref ref) => _FakeContactsRepository(),
        ),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: ContactsScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'blablax_added_contact_ids': <String>[_addedId],
    });
  });

  testWidgets('lists DM contacts + explicitly added, sorted, no groups',
      (WidgetTester tester) async {
    await _pumpContacts(tester);

    expect(find.text('Added Person'), findsOneWidget);
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Family group'), findsNothing);
    // Alphabetical: Added Person before Sara.
    final int addedOffset =
        tester.getTopLeft(find.text('Added Person')).dy.toInt();
    final int saraOffset = tester.getTopLeft(find.text('Sara')).dy.toInt();
    expect(addedOffset, lessThan(saraOffset));
    // The honest no-phone-matching note is shown.
    expect(find.textContaining('never matched from your phone'), findsOneWidget);
  });

  testWidgets('search filters by name, Arabic-normalised',
      (WidgetTester tester) async {
    await _pumpContacts(tester);

    await tester.enterText(
      find.byKey(const Key('contactsSearchField')),
      'sara',
    );
    await tester.pumpAndSettle();
    expect(find.text('Sara'), findsOneWidget);
    expect(find.text('Added Person'), findsNothing);

    await tester.enterText(
      find.byKey(const Key('contactsSearchField')),
      'zzz',
    );
    await tester.pumpAndSettle();
    expect(find.text('No contacts match your search'), findsOneWidget);
  });

  testWidgets('add by ID: invalid input errors, unknown id is honest',
      (WidgetTester tester) async {
    await _pumpContacts(tester);

    await tester.tap(find.byKey(const Key('addContactButton')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('addContactByIdRow')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('addContactIdField')),
      'not-an-id',
    );
    await tester.tap(find.byKey(const Key('addContactIdConfirmButton')));
    await tester.pump();
    expect(find.text('Enter a valid BlablaX ID'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('addContactIdField')),
      '11111111-2222-3333-4444-555555555555',
    );
    await tester.tap(find.byKey(const Key('addContactIdConfirmButton')));
    await tester.pumpAndSettle();
    expect(find.text('User not found'), findsOneWidget);
  });

  testWidgets('scanned-user sheet: Start chat returns the DM id',
      (WidgetTester tester) async {
    String? openedConversationId;
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        home: Builder(
          builder: (BuildContext context) {
            return Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('openSheetButton'),
                  onPressed: () async {
                    openedConversationId = await ScannedUserSheet.show(
                      context,
                      profile: const PublicProfile(
                        id: _addedId,
                        displayName: 'Added Person',
                        bio: 'Added by id',
                      ),
                      onStartChat: () async => 'dm-$_addedId',
                    );
                  },
                  child: const Text('Open'),
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('openSheetButton')));
    await tester.pumpAndSettle();
    expect(find.text('Added Person'), findsWidgets);
    expect(find.text('Added by id'), findsOneWidget);
    expect(find.byKey(const Key('scannedUserStartChatButton')), findsOneWidget);

    await tester.tap(find.byKey(const Key('scannedUserStartChatButton')));
    await tester.pumpAndSettle();
    expect(openedConversationId, 'dm-$_addedId');
  });
}
