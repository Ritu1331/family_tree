import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/member.dart';
import '../providers/family_provider.dart';
import '../utils/app_constants.dart';
import '../utils/app_theme.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/quick_action_card.dart';
import '../widgets/stat_card.dart';

/// Main dashboard displaying family totals, offline status, and quick actions.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onNavigateTab,
    required this.onAddMemberTap,
    required this.onExportTap,
    required this.onImportTap,
    required this.onPdfTap,
  });

  final ValueChanged<int> onNavigateTab;
  final VoidCallback onAddMemberTap;
  final VoidCallback onExportTap;
  final VoidCallback onImportTap;
  final VoidCallback onPdfTap;

  @override
  Widget build(BuildContext context) {
    return Consumer<FamilyProvider>(
      builder: (context, provider, _) {
        final stats = provider.stats;
        final members = provider.members;

        return SafeArea(
          child: RefreshIndicator(
            color: AppTheme.primaryGreen,
            onRefresh: provider.loadFamilyData,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 680;
                final quickActionColumns = constraints.maxWidth >= 760
                    ? 3
                    : (constraints.maxWidth >= 340 ? 2 : 1);

                return Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppTheme.spacingMd,
                        AppTheme.spacingMd,
                        AppTheme.spacingMd,
                        AppTheme.spacingLg,
                      ),
                      children: [
                        _DashboardHeader(
                          livingCount: stats.livingMembers,
                          photosCount: stats.photosCount,
                        ),
                        const SizedBox(height: AppTheme.spacingMd),
                        if (provider.errorMessage != null) ...[
                          _ErrorBanner(message: provider.errorMessage!),
                          const SizedBox(height: AppTheme.spacingMd),
                        ],
                        _StatsSection(
                          totalMembers: stats.totalMembers,
                          totalGenerations: stats.totalGenerations,
                          livingMembers: stats.livingMembers,
                          isWide: isWide || constraints.maxWidth >= 360,
                        ),
                        const SizedBox(height: AppTheme.spacingLg),
                        Text(
                          'Quick Actions',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: AppTheme.spacingSm),
                        GridView.count(
                          crossAxisCount: quickActionColumns,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: AppTheme.spacingSm,
                          mainAxisSpacing: AppTheme.spacingSm,
                          childAspectRatio: isWide ? 1.55 : 1.28,
                          children: [
                            QuickActionCard(
                              title: 'Add Member',
                              subtitle: 'Create profile & link parents',
                              icon: Icons.person_add_alt_1_rounded,
                              isPrimary: true,
                              onTap: onAddMemberTap,
                            ),
                            QuickActionCard(
                              title: 'View Family Tree',
                              subtitle: 'Traditional & interactive views',
                              icon: Icons.account_tree_rounded,
                              onTap: () => onNavigateTab(2),
                            ),
                            QuickActionCard(
                              title: 'Members',
                              subtitle: 'Browse & manage records',
                              icon: Icons.groups_rounded,
                              onTap: () => onNavigateTab(1),
                            ),
                            QuickActionCard(
                              title: 'Export',
                              subtitle: 'Offline ZIP with photos',
                              icon: Icons.archive_outlined,
                              onTap: onExportTap,
                            ),
                            QuickActionCard(
                              title: 'Import',
                              subtitle: 'Restore from backup ZIP',
                              icon: Icons.unarchive_outlined,
                              onTap: onImportTap,
                            ),
                            QuickActionCard(
                              title: 'PDF',
                              subtitle: 'Printable tree & history',
                              icon: Icons.picture_as_pdf_outlined,
                              onTap: onPdfTap,
                            ),
                          ],
                        ),
                        const SizedBox(height: AppTheme.spacingLg),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Recent Family Members',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (members.isNotEmpty)
                              TextButton(
                                onPressed: () => onNavigateTab(1),
                                child: const Text('View All'),
                              ),
                          ],
                        ),
                        const SizedBox(height: AppTheme.spacingSm),
                        if (provider.isLoading && !provider.hasLoaded)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 32),
                            child: Center(
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else if (members.isEmpty)
                          EmptyStateView(
                            icon: Icons.spa_outlined,
                            title: 'Start Your Offline Family Tree',
                            message:
                                'All records and photos stay privately on your device. Add your first family member or import an existing backup ZIP.',
                            actionLabel: 'Add First Member',
                            onAction: onAddMemberTap,
                          )
                        else
                          _RecentMembersCard(
                            members: members.take(4).toList(),
                            onOpenMembers: () => onNavigateTab(1),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _DashboardHeader extends StatelessWidget {
  const _DashboardHeader({
    required this.livingCount,
    required this.photosCount,
  });

  final int livingCount;
  final int photosCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingLg),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primaryGreen, AppTheme.secondaryGreen],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(41),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.offline_pin_rounded,
                      size: 15,
                      color: AppTheme.softGreenTint,
                    ),
                    SizedBox(width: 6),
                    Text(
                      '100% Offline • Stored on Device',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const Icon(
                Icons.park_rounded,
                color: AppTheme.softGreenTint,
                size: 28,
              ),
            ],
          ),
          const SizedBox(height: AppTheme.spacingMd),
          Text(
            AppConstants.appName,
            style: theme.textTheme.headlineMedium?.copyWith(
              color: Colors.white,
              fontSize: 28,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${AppConstants.appTagline} — preserve your family lineage, photos, and stories privately.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white.withAlpha(224),
            ),
          ),
          const SizedBox(height: AppTheme.spacingMd),
          Wrap(
            spacing: AppTheme.spacingSm,
            runSpacing: AppTheme.spacingXs,
            children: [
              _HeaderChip(
                icon: Icons.favorite_outline_rounded,
                label: '$livingCount living',
              ),
              _HeaderChip(
                icon: Icons.photo_library_outlined,
                label: '$photosCount photos',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderChip extends StatelessWidget {
  const _HeaderChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(36),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppTheme.softGreenTint),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatsSection extends StatelessWidget {
  const _StatsSection({
    required this.totalMembers,
    required this.totalGenerations,
    required this.livingMembers,
    required this.isWide,
  });

  final int totalMembers;
  final int totalGenerations;
  final int livingMembers;
  final bool isWide;

  @override
  Widget build(BuildContext context) {
    final membersCard = StatCard(
      label: 'Total Family Members',
      value: '$totalMembers',
      icon: Icons.people_alt_rounded,
      subtitle: totalMembers == 0
          ? 'No members added yet'
          : '$livingMembers living in local tree',
    );

    final generationsCard = StatCard(
      label: 'Total Generations',
      value: '$totalGenerations',
      icon: Icons.layers_rounded,
      subtitle: totalGenerations == 0
          ? 'Awaiting first lineage'
          : 'Calculated from parent links',
    );

    if (isWide) {
      return Row(
        children: [
          Expanded(child: membersCard),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(child: generationsCard),
        ],
      );
    }

    return Column(
      children: [
        membersCard,
        const SizedBox(height: AppTheme.spacingSm),
        generationsCard,
      ],
    );
  }
}

class _RecentMembersCard extends StatelessWidget {
  const _RecentMembersCard({
    required this.members,
    required this.onOpenMembers,
  });

  final List<Member> members;
  final VoidCallback onOpenMembers;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < members.length; i++) ...[
            ListTile(
              onTap: onOpenMembers,
              leading: CircleAvatar(
                backgroundColor: AppTheme.softGreenTint,
                foregroundColor: AppTheme.primaryGreen,
                child: Text(
                  members[i].initials,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              title: Text(
                members[i].fullName,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                members[i].currentLocation ??
                    members[i].birthplace ??
                    members[i].gender.label,
              ),
              trailing: const Icon(
                Icons.chevron_right_rounded,
                color: AppTheme.textMuted,
              ),
            ),
            if (i < members.length - 1) const Divider(indent: 72),
          ],
        ],
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: AppTheme.errorTint,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.errorRed.withAlpha(89)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: AppTheme.errorRed),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppTheme.errorRed, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
