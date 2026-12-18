import 'package:flutter/material.dart';

import 'home_screen.dart';
import 'stage_placeholder_screen.dart';

/// Root navigation shell with a bottom navigation bar across the 4 primary
/// sections: Home, Members, Family Tree, and Settings.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _currentIndex = 0;

  void _selectTab(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  void _showStageInfoDialog({
    required String featureTitle,
    required String details,
  }) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(featureTitle),
        content: Text(details),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      HomeScreen(
        onNavigateTab: _selectTab,
        onAddMemberTap: () => _showStageInfoDialog(
          featureTitle: 'Add Family Member',
          details:
              'The SQLite database, photo storage service, and relationship validator are ready. The Add/Edit Member form and Member Directory will be added in Stage 2.',
        ),
        onExportTap: () => _showStageInfoDialog(
          featureTitle: 'Export Backup ZIP',
          details:
              'Offline ZIP + JSON backup export (including all member photos) will be implemented in the Backup & Restore stage.',
        ),
        onImportTap: () => _showStageInfoDialog(
          featureTitle: 'Import Backup ZIP',
          details:
              'Offline ZIP validation, duplicate protection, and restore confirmation will be implemented in the Backup & Restore stage.',
        ),
        onPdfTap: () => _showStageInfoDialog(
          featureTitle: 'PDF Family Report',
          details:
              'Multi-page PDF generation with the visual family tree, member portraits, and relationships will be implemented in the PDF Export stage.',
        ),
      ),
      StagePlaceholderScreen(
        title: 'Family Members',
        icon: Icons.groups_rounded,
        headline: 'Member Directory Ready for Stage 2',
        description:
            'The local SQLite schema, transactional repository, and photo storage foundation are wired up. Searchable member profiles and add/edit forms come next.',
        onReturnHome: () => _selectTab(0),
      ),
      StagePlaceholderScreen(
        title: 'Family Tree',
        icon: Icons.account_tree_rounded,
        headline: 'Tree Visualizations Ready for Stage 3',
        description:
            'Traditional multi-generation and interactive zoom/pan family tree views will render directly from the local SQLite relationship graph.',
        onReturnHome: () => _selectTab(0),
      ),
      StagePlaceholderScreen(
        title: 'Settings',
        icon: Icons.settings_outlined,
        headline: 'Offline App Settings',
        description:
            'Manage your local device database, review app details, and access backup/PDF tools as each stage is completed.',
        onReturnHome: () => _selectTab(0),
        isSettingsTab: true,
      ),
    ];

    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: pages,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups_rounded),
            label: 'Members',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_tree_outlined),
            selectedIcon: Icon(Icons.account_tree_rounded),
            label: 'Tree',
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
