import 'package:flutter/material.dart';

import '../models/member.dart';
import 'add_edit_member_screen.dart';
import 'family_tree_screen.dart';
import 'home_screen.dart';
import 'member_profile_screen.dart';
import 'members_screen.dart';
import 'pdf_export_screen.dart';
import 'settings_screen.dart';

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

  Future<void> _openAddMember() async {
    await Navigator.of(context).push<Member>(
      MaterialPageRoute(builder: (_) => const AddEditMemberScreen()),
    );
  }

  void _openMemberProfile(Member member) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberProfileScreen(memberId: member.id),
      ),
    );
  }

  void _openPdfExport() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PdfExportScreen(),
      ),
    );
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
        onAddMemberTap: _openAddMember,
        onMemberTap: _openMemberProfile,
        onExportTap: () => _showStageInfoDialog(
          featureTitle: 'Export Backup ZIP',
          details:
              'Offline ZIP + JSON backup export (including all member photos) will be implemented in Stage 5.',
        ),
        onImportTap: () => _showStageInfoDialog(
          featureTitle: 'Import Backup ZIP',
          details:
              'Offline ZIP validation, duplicate protection, and restore confirmation will be implemented in Stage 5.',
        ),
        onPdfTap: _openPdfExport,
      ),
      const MembersScreen(),
      FamilyTreeScreen(onAddMemberTap: _openAddMember),
      SettingsScreen(
        onExportPdf: _openPdfExport,
        onExportBackup: () => _showStageInfoDialog(
          featureTitle: 'Export Backup ZIP',
          details:
              'Offline ZIP + JSON backup export (including all member photos) will be implemented in Stage 5.',
        ),
        onImportBackup: () => _showStageInfoDialog(
          featureTitle: 'Import Backup ZIP',
          details:
              'Offline ZIP validation, duplicate protection, and restore confirmation will be implemented in Stage 5.',
        ),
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
