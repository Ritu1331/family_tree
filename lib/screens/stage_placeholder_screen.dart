import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/family_provider.dart';
import '../utils/app_constants.dart';
import '../utils/app_theme.dart';
import '../widgets/empty_state_view.dart';

/// Stage 1 tab views for Members, Family Tree, and Settings so every
/// bottom-navigation destination is responsive and backed by real SQLite state.
class StagePlaceholderScreen extends StatelessWidget {
  const StagePlaceholderScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.headline,
    required this.description,
    required this.onReturnHome,
    this.isSettingsTab = false,
  });

  final String title;
  final IconData icon;
  final String headline;
  final String description;
  final VoidCallback onReturnHome;
  final bool isSettingsTab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Consumer<FamilyProvider>(
        builder: (context, provider, _) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                children: [
                  EmptyStateView(
                    icon: icon,
                    title: headline,
                    message: description,
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppTheme.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Local Storage Summary',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppTheme.spacingSm),
                          _InfoRow(
                            label: 'Saved Members',
                            value: '${provider.stats.totalMembers}',
                          ),
                          const Divider(height: 20),
                          _InfoRow(
                            label: 'Detected Generations',
                            value: '${provider.stats.totalGenerations}',
                          ),
                          const Divider(height: 20),
                          const _InfoRow(
                            label: 'Storage Mode',
                            value: 'Offline SQLite & Local Files',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isSettingsTab) ...[
                    const SizedBox(height: AppTheme.spacingMd),
                    Card(
                      child: Column(
                        children: [
                          const ListTile(
                            leading: Icon(
                              Icons.info_outline_rounded,
                              color: AppTheme.primaryGreen,
                            ),
                            title: Text('${AppConstants.appName} – ${AppConstants.appTagline}'),
                            subtitle: Text('Version ${AppConstants.appVersion} • 100% Offline'),
                          ),
                          const Divider(),
                          ListTile(
                            leading: const Icon(
                              Icons.delete_forever_outlined,
                              color: AppTheme.errorRed,
                            ),
                            title: const Text(
                              'Clear All Family Data',
                              style: TextStyle(color: AppTheme.errorRed),
                            ),
                            subtitle: const Text(
                              'Remove all local members, relationships, and photos',
                            ),
                            onTap: () => _confirmClearData(context, provider),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AppTheme.spacingMd),
                  OutlinedButton.icon(
                    onPressed: onReturnHome,
                    icon: const Icon(Icons.home_outlined),
                    label: const Text('Back to Home Dashboard'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmClearData(
    BuildContext context,
    FamilyProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear All Data?'),
        content: const Text(
          'This will permanently delete all locally stored family members, relationships, and profile photos on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.errorRed,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete Everything'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await provider.clearAllData();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All local family data has been cleared.'),
          ),
        );
      }
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(
          value,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: AppTheme.primaryGreen,
              ),
        ),
      ],
    );
  }
}
