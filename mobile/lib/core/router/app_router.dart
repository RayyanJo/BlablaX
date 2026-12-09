import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Feature screens owned by other agents — imported only with the exact
// constructors specified for this scaffold. If a feature agent places a
// screen at a different path, update the import below (not the usage).
import '../../features/admin/presentation/screens/admin_screen.dart';
import '../../features/ai/presentation/screens/agent_detail_screen.dart';
import '../../features/ai/presentation/screens/agent_list_screen.dart';
import '../../features/ai/presentation/screens/ai_chat_screen.dart';
import '../../features/ai/presentation/screens/ai_image_screen.dart';
import '../../features/ai/presentation/screens/blabax_hub_screen.dart';
import '../../features/ai/presentation/screens/council_list_screen.dart';
import '../../features/ai/presentation/screens/council_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/splash_screen.dart';
import '../../features/auth/presentation/screens/two_factor_screen.dart';
import '../../features/calls/presentation/screens/call_screen.dart';
import '../../features/chat/presentation/screens/archived_conversations_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/chat/presentation/screens/conversation_list_screen.dart';
import '../../features/chat/presentation/screens/starred_messages_screen.dart';
import '../../features/memory/presentation/screens/memory_ask_screen.dart';
import '../../features/memory/presentation/screens/memory_decisions_screen.dart';
import '../../features/memory/presentation/screens/memory_import_screen.dart';
import '../../features/groups/presentation/screens/group_detail_screen.dart';
import '../../features/groups/presentation/screens/groups_screen.dart';
import '../../features/contacts/presentation/screens/contacts_screen.dart';
import '../../features/my_blablax/presentation/screens/my_blablax_screen.dart';
import '../../features/settings/presentation/screens/active_sessions_screen.dart';
import '../../features/settings/presentation/screens/blocked_users_screen.dart';
import '../../features/settings/presentation/screens/language_choice_screen.dart';
import '../../features/settings/presentation/screens/profile_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

import 'auth_state.dart';
import 'home_tab.dart';
import 'route_observer.dart';

const _publicRoutes = ['/login', '/register', '/2fa', '/splash', '/language-choice'];

final GoRouter appRouter = GoRouter(
  initialLocation: '/splash',
  refreshListenable: authState,
  observers: <NavigatorObserver>[routeObserver],
  redirect: (context, state) async {
    final isAuthenticated = authState.value;
    final location = state.matchedLocation;
    final isPublic = _publicRoutes.contains(location);
    if (!isAuthenticated && !isPublic) return '/login';
    if (isAuthenticated &&
        (location == '/login' ||
            location == '/register' ||
            location == '/language-choice')) {
      return '/';
    }
    // First start (fix round, item 22): a signed-out user who never
    // picked an app language sees the language-choice screen before
    // login. Async only on this path — SharedPreferences is cached
    // in-memory after the first read, so this costs one cheap lookup.
    if (!isAuthenticated &&
        location == '/login' &&
        !await hasSavedLocaleChoice()) {
      return '/language-choice';
    }
    return null;
  },
  routes: [
    GoRoute(
      path: '/splash',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/register',
      builder: (context, state) => const RegisterScreen(),
    ),
    GoRoute(
      path: '/2fa',
      builder: (context, state) => const TwoFactorScreen(),
    ),
    GoRoute(
      path: '/',
      builder: (context, state) {
        // Deep links back into the shell (e.g. the chat screen's bottom
        // nav) pick the tab: /?tab=2 opens the BlabaX tab.
        final int tab =
            int.tryParse(state.uri.queryParameters['tab'] ?? '') ?? 0;
        return HomeScreen(initialTab: tab.clamp(0, 5));
      },
    ),
    GoRoute(
      path: '/chat/:conversationId',
      builder: (context, state) {
        final id = state.pathParameters['conversationId']!;
        // Starred-hub deep link: ?messageId= scrolls to that message.
        return ChatScreen(
          conversationId: id,
          targetMessageId: state.uri.queryParameters['messageId'],
        );
      },
    ),
    GoRoute(
      path: '/contacts',
      builder: (context, state) => const ContactsScreen(),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/language-choice',
      builder: (context, state) => const LanguageChoiceScreen(),
    ),
    GoRoute(
      path: '/settings/blocked-users',
      builder: (context, state) => const BlockedUsersScreen(),
    ),
    GoRoute(
      path: '/settings/sessions',
      builder: (context, state) => const ActiveSessionsScreen(),
    ),
    GoRoute(
      path: '/starred',
      builder: (context, state) => const StarredMessagesScreen(),
    ),
    GoRoute(
      path: '/archived',
      builder: (context, state) => const ArchivedConversationsScreen(),
    ),
    GoRoute(
      path: '/groups/:groupId',
      builder: (context, state) {
        final id = state.pathParameters['groupId']!;
        return GroupDetailScreen(groupId: id);
      },
    ),
    GoRoute(
      path: '/ai-chat',
      builder: (context, state) => const AiChatScreen(),
    ),
    GoRoute(
      path: '/ai-image',
      builder: (context, state) => const AiImageScreen(),
    ),
    GoRoute(
      path: '/agents',
      builder: (context, state) => const AgentListScreen(),
    ),
    GoRoute(
      path: '/council',
      builder: (context, state) => const CouncilListScreen(),
    ),
    GoRoute(
      path: '/council/:councilId',
      builder: (context, state) {
        final id = state.pathParameters['councilId']!;
        return CouncilScreen(councilId: id);
      },
    ),
    GoRoute(
      path: '/agents/:agentId',
      builder: (context, state) {
        final id = state.pathParameters['agentId']!;
        return AgentDetailScreen(agentId: id);
      },
    ),
    GoRoute(
      path: '/call/:conversationId',
      builder: (context, state) {
        final id = state.pathParameters['conversationId']!;
        final isVideo =
            state.uri.queryParameters['video']?.toLowerCase() == 'true';
        return CallScreen(conversationId: id, isVideo: isVideo);
      },
    ),
    GoRoute(
      path: '/memory/import',
      builder: (context, state) => const MemoryImportScreen(),
    ),
    GoRoute(
      path: '/memory/ask/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        final source =
            state.uri.queryParameters['source'] == 'conversation'
                ? MemoryAskSource.conversation
                : MemoryAskSource.import;
        return MemoryAskScreen(
          sourceId: id,
          source: source,
          title: state.uri.queryParameters['title'],
        );
      },
    ),
    GoRoute(
      path: '/memory/decisions/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return MemoryDecisionsScreen(conversationId: id);
      },
    ),
    GoRoute(
      path: '/admin',
      builder: (context, state) => const AdminScreen(),
    ),
  ],
);

/// Home shell: the 6-tab bottom nav (nav restructure, plan approved
/// 2026-12-03 22:02) — Chats | Groups | BlabaX | MyBlablaX | Profile |
/// Settings. Chats lists one-to-one chats only (groups live in the
/// Groups tab); Starred + Archive moved to MyBlablaX; the Settings
/// profile card switches to the Profile tab. BlabaX (sparkle icon) and
/// MyBlablaX (collections icon) use deliberately different icons so the
/// similar names are never confused. Kept here (rather than a separate
/// shell route) so the router file stays self-contained; feature screens
/// are owned by their feature agents.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late int _index = widget.initialTab;

  @override
  void initState() {
    super.initState();
    // The shell's tab is shared state (see home_tab.dart): a fresh
    // shell takes its tab from the route (`?tab=`), and the notifier
    // is kept in sync so any screen can switch the tab directly.
    // Set the value BEFORE adding the listener, so this widget's own
    // listener does not fire for its initial value.
    homeTabNotifier.value = widget.initialTab;
    homeTabNotifier.addListener(_onTabChanged);
  }

  /// A tab switch requested from outside the shell (the chat screen's
  /// bottom nav): switch immediately, without waiting for a route.
  void _onTabChanged() {
    if (!mounted) return;
    final int tab = homeTabNotifier.value.clamp(0, 5);
    if (_index != tab) {
      setState(() => _index = tab);
    }
  }

  @override
  void didUpdateWidget(HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The router re-used this shell for a new `?tab=` location: the
    // new initial tab wins. (The notifier listener then mirrors it
    // into _index; assigning _index first keeps the listener quiet.)
    if (widget.initialTab != oldWidget.initialTab) {
      _index = widget.initialTab;
      homeTabNotifier.value = widget.initialTab;
    }
  }

  @override
  void dispose() {
    homeTabNotifier.removeListener(_onTabChanged);
    super.dispose();
  }

  /// A tab tap inside the shell: switch directly (no route involved
  /// — the shell IS the destination) and keep the shared tab in sync.
  void _selectTab(int i) {
    homeTabNotifier.value = i;
    if (_index != i) {
      setState(() => _index = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: <Widget>[
          const ConversationListScreen(dmOnly: true),
          const GroupsScreen(),
          const BlabaxHubScreen(),
          const MyBlablaXScreen(),
          const ProfileScreen(),
          SettingsScreen(
            onOpenProfile: () => _selectTab(4),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _selectTab,
        destinations: <NavigationDestination>[
          NavigationDestination(
            icon: const Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: l10n.chats,
          ),
          NavigationDestination(
            icon: const Icon(Icons.group_outlined),
            selectedIcon: const Icon(Icons.group_rounded),
            label: l10n.groups,
          ),
          NavigationDestination(
            icon: const Icon(Icons.auto_awesome_outlined),
            selectedIcon: const Icon(Icons.auto_awesome_rounded),
            label: l10n.blabaxAi,
          ),
          NavigationDestination(
            icon: const Icon(Icons.collections_outlined),
            selectedIcon: const Icon(Icons.collections_rounded),
            label: l10n.myBlablaX,
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: l10n.profile,
          ),
          NavigationDestination(
            icon: const Icon(Icons.settings_outlined),
            selectedIcon: const Icon(Icons.settings_rounded),
            label: l10n.settings,
          ),
        ],
      ),
    );
  }
}
