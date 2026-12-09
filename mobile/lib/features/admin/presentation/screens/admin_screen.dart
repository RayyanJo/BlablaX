// BlablaX — admin screen.
//
// RBAC-gated by the signed-in user's real role from the server:
// `UserModel.role` ('user' | 'moderator' | 'admin'), parsed from
// `GET /users/me` / login / register (the backend returns `role` in
// the user object and also carries it in the JWT —
// `backend/src/users/users.service.ts`, `auth.service.ts`). The old
// code used a hardcoded `isAdminProvider` stuck at false, so every
// user — including real admins — always saw "Admin access required".
// Non-admins still see that empty state; NO fake admin data is shown.
//
// NOTE: the section cards below are still placeholders (no backend
// admin endpoints exist for users / reports / models / agents /
// subscriptions / health / audit log), so tapping one says so
// honestly instead of showing fake numbers.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:blablax/features/auth/presentation/providers/auth_provider.dart';
import 'package:blablax/l10n/gen/app_localizations.dart';

class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AppLocalizations l10n = AppLocalizations.of(context);
    // Only the 'admin' role opens the dashboard. 'moderator' is a
    // real server role but has no admin endpoints behind it, so it
    // stays out until the backend defines what a moderator may do.
    final bool isAdmin = ref.watch(authProvider).user?.role == 'admin';

    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.adminDashboard)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                const Icon(Icons.lock_outline, size: 48),
                const SizedBox(height: 12),
                Text(
                  l10n.admin_accessRequired,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.admin_accessRequiredBody,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.adminDashboard)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          _AdminSectionCard(
            title: l10n.admin_users,
            description: 'Manage users and roles.',
          ),
          _AdminSectionCard(
            title: l10n.admin_reports,
            description: 'Review user reports.',
          ),
          _AdminSectionCard(
            title: l10n.admin_aiProviders,
            description: 'Configure AI providers and models.',
          ),
          _AdminSectionCard(
            title: l10n.admin_agents,
            description: 'Manage AI agents.',
          ),
          _AdminSectionCard(
            title: l10n.admin_subscriptions,
            description: 'View and manage subscriptions.',
          ),
          _AdminSectionCard(
            title: l10n.admin_systemHealth,
            description: 'Check service status.',
          ),
          _AdminSectionCard(
            title: l10n.admin_auditLog,
            description: 'Review admin actions.',
          ),
        ],
      ),
    );
  }
}

class _AdminSectionCard extends StatelessWidget {
  const _AdminSectionCard({required this.title, required this.description});

  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        title: Text(title),
        subtitle: Text(description),
        trailing: const Icon(Icons.chevron_right),
        onTap: () {
          // TODO: implement the $title admin section (backend + UI).
          // No fake charts or numbers are shown.
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$title: Not implemented yet')),
          );
        },
      ),
    );
  }
}
