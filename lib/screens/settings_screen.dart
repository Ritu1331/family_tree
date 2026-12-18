import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/family_provider.dart';
import '../utils/app_constants.dart';
import '../utils/app_theme.dart';

/// Settings screen providing app info, backup/PDF shortcuts, local storage
/// summary, and confirmed data reset.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.onExportPdf,
    required this.onExportBackup,
    required this.onImportBackup,
  });

  final VoidCallback onExportPdf;
  final VoidCallback onExportBackup;
  final VoidCallback onImportBackup;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: Consumer<FamilyProvider>(
        builder: (context, provider, _) {
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                children: [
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
                          _StatRow(
                            label: 'Saved Family Members',
                            value: '${provider.stats.totalMembers}',
                          ),
                          const Divider(height: 18),
                          _StatRow(
                            label: 'Detected Generations',
                            value: '${provider.stats.totalGenerations}',
                          ),
                          const Divider(height: 18),
                          _StatRow(
                            label: 'Saved Profile Photos',
                            value: '${provider.stats.photosCount}',
                          ),
                          const Divider(height: 18),
                          const _StatRow(
                            label: 'Storage Mode',
                            value: '100% Offline SQLite & Local Files',
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(
                            Icons.picture_as_pdf_outlined,
                            color: AppTheme.primaryGreen,
                          ),
                          title: const Text('Export PDF Report'),
                          subtitle: const Text(
                            'Visual family tree and multi-page member history',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: onExportPdf,
                        ),
                        const Divider(),
                        ListTile(
                          leading: const Icon(
                            Icons.archive_outlined,
                            color: AppTheme.primaryGreen,
                          ),
                          title: const Text('Export Backup ZIP'),
                          subtitle: const Text(
                            'Save complete family data and local photos',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: onExportBackup,
                        ),
                        const Divider(),
                        ListTile(
                          leading: const Icon(
                            Icons.unarchive_outlined,
                            color: AppTheme.primaryGreen,
                          ),
                          title: const Text('Import Backup ZIP'),
                          subtitle: const Text(
                            'Restore a shared family archive offline',
                          ),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: onImportBackup,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppTheme.spacingMd),
                  Card(
                    child: Column(
                      children: [
                        const ListTile(
                          leading: Icon(
                            Icons.info_outline_rounded,
                            color: AppTheme.primaryGreen,
                          ),
                          title: Text(
                            '${AppConstants.appName} – ${AppConstants.appTagline}',
                          ),
                          subtitle: Text(
                            'Version ${AppConstants.appVersion} • No cloud, no login, private on-device storage',
                          ),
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

class _StatRow extends StatelessWidget {
  const _StatRow({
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
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: AppTheme.primaryGreen,
                ),
          ),
        ),
      ],
    );
  }
}
