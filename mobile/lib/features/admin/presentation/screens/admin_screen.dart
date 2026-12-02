// BlablaX — admin screen.
//
// RBAC-gated: access is decided by a simple `isAdmin` flag.
// TODO(backend): replace with the real role from the backend JWT / user
// profile. Default is false, and non-admins see an "Admin access
// required" empty state — NO fake admin data is shown.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

// TODO(backend): real role from backend JWT / user profile.
// Default false — never assume admin.
final isAdminProvider = StateProvider<bool>((ref) => false);

class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);

    if (!isAdmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Admin')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 48),
                SizedBox(height: 12),
                Text(
                  'Admin access required',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                Text(
                  'You do not have admin access. Contact an administrator if you need it.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Admin')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          _AdminSectionCard(title: 'Users', description: 'Manage users and roles.'),
          _AdminSectionCard(title: 'Reports', description: 'Review user reports.'),
          _AdminSectionCard(title: 'AI Providers / Models', description: 'Configure AI providers and models.'),
          _AdminSectionCard(title: 'Agents', description: 'Manage AI agents.'),
          _AdminSectionCard(title: 'Subscriptions', description: 'View and manage subscriptions.'),
          _AdminSectionCard(title: 'System Health', description: 'Check service status.'),
          _AdminSectionCard(title: 'Audit Log', description: 'Review admin actions.'),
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
