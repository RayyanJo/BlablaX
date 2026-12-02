import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Feature screens owned by other agents — imported only with the exact
// constructors specified for this scaffold. If a feature agent places a
// screen at a different path, update the import below (not the usage).
import '../../features/admin/presentation/screens/admin_screen.dart';
import '../../features/ai/presentation/screens/agent_detail_screen.dart';
import '../../features/ai/presentation/screens/agent_list_screen.dart';
import '../../features/ai/presentation/screens/ai_chat_screen.dart';
import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/auth/presentation/screens/two_factor_screen.dart';
import '../../features/calls/presentation/screens/call_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/chat/presentation/screens/conversation_list_screen.dart';
import '../../features/groups/presentation/screens/group_detail_screen.dart';
import '../../features/groups/presentation/screens/groups_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';

/// Simple, self-contained auth state for routing.
///
/// TODO: Wire this to AuthNotifier / AuthState in
/// `lib/features/auth/presentation/providers/auth_provider.dart` once that
/// file exists (owned by the auth agent). Until then this [ValueNotifier]
/// is the single source the router listens to; set
/// `authState.value = true` after a successful login and `false` on logout.
/// Keeping it local here avoids a compile dependency on a file that does
/// not exist yet in this scaffold.
final ValueNotifier<bool> authState = ValueNotifier<bool>(false);

const _publicRoutes = ['/login', '/register', '/2fa'];

final GoRouter appRouter = GoRouter(
  initialLocation: '/',
  refreshListenable: authState,
  redirect: (context, state) {
    final isAuthenticated = authState.value;
    final location = state.matchedLocation;
    final isPublic = _publicRoutes.contains(location);
    if (!isAuthenticated && !isPublic) return '/login';
    if (isAuthenticated && (location == '/login' || location == '/register')) {
      return '/';
    }
    return null;
  },
  routes: [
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
      builder: (context, state) => const HomeScreen(),
    ),
    GoRoute(
      path: '/chat/:conversationId',
      builder: (context, state) {
        final id = state.pathParameters['conversationId']!;
        return ChatScreen(conversationId: id);
      },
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
      path: '/agents',
      builder: (context, state) => const AgentListScreen(),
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
      path: '/admin',
      builder: (context, state) => const AdminScreen(),
    ),
  ],
);

/// Home shell: bottom-navigation tabs for Chats / Groups / AI / Settings.
/// Kept here (rather than a separate shell route) so the router file stays
/// self-contained; feature screens are owned by their feature agents.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _index = 0;

  static const List<Widget> _tabs = [
    ConversationListScreen(),
    GroupsScreen(),
    AiChatScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _tabs),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline_rounded),
            selectedIcon: Icon(Icons.chat_bubble_rounded),
            label: 'Chats',
          ),
          NavigationDestination(
            icon: Icon(Icons.group_outlined),
            selectedIcon: Icon(Icons.group_rounded),
            label: 'Groups',
          ),
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome_rounded),
            label: 'AI',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings_rounded),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
