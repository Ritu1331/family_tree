import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/family_provider.dart';
import '../services/backup_service.dart';
import '../utils/app_theme.dart';
import '../utils/date_formatter.dart';

/// Offline ZIP + JSON backup and restore screen.
class BackupRestoreScreen extends StatefulWidget {
  const BackupRestoreScreen({
    super.key,
    this.backupService,
    this.pickZipFileOverride,
  });

  final BackupService? backupService;
  final Future<File?> Function()? pickZipFileOverride;

  @override
  State<BackupRestoreScreen> createState() => _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends State<BackupRestoreScreen> {
  late final BackupService _backupService;
  bool _isBusy = false;
  String? _statusMessage;
  bool _isErrorStatus = false;

  @override
  void initState() {
    super.initState();
    _backupService = widget.backupService ?? BackupService();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FamilyProvider>();
    final stats = provider.stats;

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & Restore')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(AppTheme.spacingMd),
            children: [
              const _OfflineInfoBanner(),
              if (_statusMessage != null) ...[
                const SizedBox(height: AppTheme.spacingMd),
                _StatusBanner(
                  message: _statusMessage!,
                  isError: _isErrorStatus,
                ),
              ],
              const SizedBox(height: AppTheme.spacingMd),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppTheme.softGreenTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.archive_outlined,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                          const SizedBox(width: AppTheme.spacingSm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Export Family Backup (.zip)',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  '${stats.totalMembers} member${stats.totalMembers == 1 ? '' : 's'} • '
                                  '${stats.photosCount} photo${stats.photosCount == 1 ? '' : 's'} ready',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      Text(
                        'Packages your complete SQLite family tree as JSON along with every member portrait into a single offline ZIP file you can save or share with relatives.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppTheme.spacingMd),
                      if (stats.totalMembers == 0)
                        const Text(
                          'Add at least one family member before creating a backup.',
                          style: TextStyle(
                            color: AppTheme.textMuted,
                            fontSize: 13,
                          ),
                        )
                      else
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _isBusy ? null : _saveBackupToDevice,
                                icon: const Icon(Icons.save_alt_rounded, size: 18),
                                label: const Text('Save ZIP'),
                              ),
                            ),
                            const SizedBox(width: AppTheme.spacingSm),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: _isBusy ? null : _shareBackupZip,
                                icon: const Icon(Icons.share_rounded, size: 18),
                                label: const Text('Share ZIP'),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.spacingMd),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppTheme.spacingMd),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: AppTheme.mintTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.unarchive_outlined,
                              color: AppTheme.primaryGreen,
                            ),
                          ),
                          const SizedBox(width: AppTheme.spacingSm),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Import & Restore Backup',
                                  style: Theme.of(context).textTheme.titleMedium,
                                ),
                                Text(
                                  'Validates data & protects against duplicates',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppTheme.spacingSm),
                      Text(
                        'Select a MyFamily backup ZIP file from your device. You will be asked whether to merge new members or replace existing data before anything changes.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: AppTheme.spacingMd),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _isBusy ? null : _importBackupZip,
                          icon: _isBusy
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.folder_open_rounded, size: 19),
                          label: Text(
                            _isBusy ? 'Processing...' : 'Select Backup ZIP',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveBackupToDevice() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final exportResult = await _backupService.exportBackupZip();
      final fileName = p.basename(exportResult.zipFile.path);
      final savedLocation = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Family Backup ZIP',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['zip'],
        bytes: exportResult.zipBytes,
      );

      if (!mounted) return;
      if (savedLocation == null) {
        setState(() {
          _isBusy = false;
        });
        return;
      }

      setState(() {
        _isBusy = false;
        _isErrorStatus = false;
        _statusMessage =
            'Backup saved (${exportResult.memberCount} members, ${exportResult.photoCount} photos).';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = true;
        _statusMessage = 'Unable to save backup: $error';
      });
    }
  }

  Future<void> _shareBackupZip() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final exportResult = await _backupService.exportBackupZip();
      await Share.shareXFiles(
        [XFile(exportResult.zipFile.path)],
        subject: 'MyFamily – Offline Family Tree Backup',
      );
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = false;
        _statusMessage =
            'Backup ready (${exportResult.memberCount} members, ${exportResult.photoCount} photos).';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = true;
        _statusMessage = 'Unable to share backup: $error';
      });
    }
  }

  Future<void> _importBackupZip() async {
    setState(() {
      _isBusy = true;
      _statusMessage = null;
    });

    try {
      final File? pickedFile;
      if (widget.pickZipFileOverride != null) {
        pickedFile = await widget.pickZipFileOverride!();
      } else {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['zip'],
        );
        final path = result?.files.single.path;
        pickedFile = path != null ? File(path) : null;
      }

      if (pickedFile == null) {
        if (mounted) {
          setState(() => _isBusy = false);
        }
        return;
      }

      final inspection = await _backupService.inspectBackupZip(pickedFile);
      if (!mounted) return;
      setState(() => _isBusy = false);

      final chosenMode = await _askRestoreConfirmation(
        fileName: p.basename(pickedFile.path),
        inspection: inspection,
      );
      if (chosenMode == null || !mounted) return;

      if (chosenMode == RestoreMode.replaceExisting &&
          inspection.existingLocalCount > 0) {
        final confirmedReplace = await _confirmReplaceWarning(
          existingCount: inspection.existingLocalCount,
          incomingCount: inspection.totalImportedMembers,
        );
        if (!confirmedReplace || !mounted) return;
      }

      setState(() => _isBusy = true);
      final restoreResult = await _backupService.restoreBackup(
        inspection: inspection,
        mode: chosenMode,
      );

      if (!mounted) return;
      await context.read<FamilyProvider>().loadFamilyData();

      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = false;
        _statusMessage =
            'Restored ${restoreResult.restoredCount} member${restoreResult.restoredCount == 1 ? '' : 's'} '
            'and ${restoreResult.photosRestored} photo${restoreResult.photosRestored == 1 ? '' : 's'}'
            '${restoreResult.skippedDuplicates > 0 ? ' (${restoreResult.skippedDuplicates} duplicate${restoreResult.skippedDuplicates == 1 ? '' : 's'} skipped)' : ''}.';
      });
    } on BackupValidationException catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = true;
        _statusMessage = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isBusy = false;
        _isErrorStatus = true;
        _statusMessage = 'Import failed: $error';
      });
    }
  }

  Future<RestoreMode?> _askRestoreConfirmation({
    required String fileName,
    required BackupInspection inspection,
  }) {
    final exportedLabel = inspection.exportedAt != null
        ? DateFormatter.formatDate(inspection.exportedAt!.toLocal())
        : 'Unknown date';

    return showDialog<RestoreMode>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Restore Backup?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('File: $fileName'),
              const SizedBox(height: 6),
              Text(
                '• Members in backup: ${inspection.totalImportedMembers}\n'
                '• Photos included: ${inspection.totalPhotosInBackup}\n'
                '• Exported: $exportedLabel',
              ),
              if (inspection.existingLocalCount > 0) ...[
                const SizedBox(height: 12),
                Text(
                  'This device already has ${inspection.existingLocalCount} saved member${inspection.existingLocalCount == 1 ? '' : 's'}.',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                if (inspection.duplicateCount > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    '${inspection.duplicateCount} matching member${inspection.duplicateCount == 1 ? '' : 's'} detected and will be skipped if you choose Merge.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                ],
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            if (inspection.existingLocalCount > 0) ...[
              TextButton(
                onPressed: () => Navigator.of(dialogContext)
                    .pop(RestoreMode.replaceExisting),
                child: const Text(
                  'Replace Existing',
                  style: TextStyle(color: AppTheme.errorRed),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext)
                    .pop(RestoreMode.mergeSkipDuplicates),
                child: const Text('Merge (Skip Duplicates)'),
              ),
            ] else
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext)
                    .pop(RestoreMode.replaceExisting),
                child: const Text('Restore Backup'),
              ),
          ],
        );
      },
    );
  }

  Future<bool> _confirmReplaceWarning({
    required int existingCount,
    required int incomingCount,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Replace Existing Family Data?'),
        content: Text(
          'Replacing will permanently delete all $existingCount current local '
          'member${existingCount == 1 ? '' : 's'} and their photos, and replace '
          'them with the $incomingCount member${incomingCount == 1 ? '' : 's'} '
          'from this backup.',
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
            child: const Text('Yes, Replace All'),
          ),
        ],
      ),
    );
    return result == true;
  }
}

class _OfflineInfoBanner extends StatelessWidget {
  const _OfflineInfoBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: AppTheme.mintTint,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.softGreenAccent.withAlpha(110)),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.shield_outlined, color: AppTheme.primaryGreen),
          SizedBox(width: AppTheme.spacingSm),
          Expanded(
            child: Text(
              'Backups work 100% offline. No cloud account or internet connection is used — only the ZIP file you choose to save or share.',
              style: TextStyle(
                fontSize: 13.5,
                color: AppTheme.primaryGreen,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.message,
    required this.isError,
  });

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final bgColor = isError ? AppTheme.errorTint : AppTheme.softGreenTint;
    final fgColor = isError ? AppTheme.errorRed : AppTheme.primaryGreen;

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: fgColor.withAlpha(90)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isError ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
            color: fgColor,
          ),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: fgColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
