import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/member.dart';
import '../providers/family_provider.dart';
import '../utils/app_theme.dart';
import '../utils/date_formatter.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/member_avatar.dart';
import 'add_edit_member_screen.dart';
import 'member_profile_screen.dart';

enum _MemberFilter {
  all,
  living,
  deceased;

  String get label {
    switch (this) {
      case _MemberFilter.all:
        return 'All';
      case _MemberFilter.living:
        return 'Living';
      case _MemberFilter.deceased:
        return 'Deceased';
    }
  }
}

/// Searchable directory of all locally saved family members.
class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _MemberFilter _filter = _MemberFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Family Members'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppTheme.spacingSm),
            child: IconButton.filledTonal(
              tooltip: 'Add Family Member',
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.softGreenTint,
                foregroundColor: AppTheme.primaryGreen,
              ),
              onPressed: () => _openAddMember(context),
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppTheme.primaryGreen,
        foregroundColor: Colors.white,
        onPressed: () => _openAddMember(context),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('Add Member'),
      ),
      body: Consumer<FamilyProvider>(
        builder: (context, provider, _) {
          final allMembers = provider.members;
          final filteredMembers = _applyFilter(allMembers);

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 920),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppTheme.spacingMd,
                      AppTheme.spacingXs,
                      AppTheme.spacingMd,
                      AppTheme.spacingSm,
                    ),
                    child: Column(
                      children: [
                        TextField(
                          controller: _searchController,
                          onChanged: (value) =>
                              setState(() => _searchQuery = value.trim()),
                          decoration: InputDecoration(
                            hintText: 'Search by name, birthplace, or location...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchQuery.isNotEmpty
                                ? IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _searchController.clear();
                                      setState(() => _searchQuery = '');
                                    },
                                    icon: const Icon(Icons.close_rounded),
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(height: AppTheme.spacingSm),
                        Row(
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                children: _MemberFilter.values.map((option) {
                                  final selected = _filter == option;
                                  return ChoiceChip(
                                    label: Text(option.label),
                                    selected: selected,
                                    selectedColor: AppTheme.softGreenTint,
                                    labelStyle: TextStyle(
                                      color: selected
                                          ? AppTheme.primaryGreen
                                          : AppTheme.textSecondary,
                                      fontWeight: selected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                    ),
                                    onSelected: (_) =>
                                        setState(() => _filter = option),
                                  );
                                }).toList(),
                              ),
                            ),
                            Text(
                              '${filteredMembers.length} shown',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: _buildBody(
                      context: context,
                      provider: provider,
                      allMembers: allMembers,
                      filteredMembers: filteredMembers,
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

  List<Member> _applyFilter(List<Member> members) {
    return members.where((member) {
      if (_filter == _MemberFilter.living && !member.isLiving) {
        return false;
      }
      if (_filter == _MemberFilter.deceased && member.isLiving) {
        return false;
      }
      if (_searchQuery.isEmpty) {
        return true;
      }

      final q = _searchQuery.toLowerCase();
      return member.fullName.toLowerCase().contains(q) ||
          (member.birthplace?.toLowerCase().contains(q) ?? false) ||
          (member.currentLocation?.toLowerCase().contains(q) ?? false) ||
          (member.biography?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Widget _buildBody({
    required BuildContext context,
    required FamilyProvider provider,
    required List<Member> allMembers,
    required List<Member> filteredMembers,
  }) {
    if (provider.isLoading && !provider.hasLoaded) {
      return const Center(child: CircularProgressIndicator());
    }

    if (allMembers.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          EmptyStateView(
            icon: Icons.groups_outlined,
            title: 'No Family Members Yet',
            message:
                'Tap Add Member to record your first family profile with photos, dates, and relationships.',
            actionLabel: 'Add First Member',
            onAction: () => _openAddMember(context),
          ),
        ],
      );
    }

    if (filteredMembers.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        children: [
          EmptyStateView(
            icon: Icons.search_off_rounded,
            title: 'No Matching Members',
            message: 'Try adjusting your search text or status filter.',
            actionLabel: 'Reset Search',
            actionIcon: Icons.refresh_rounded,
            onAction: () {
              _searchController.clear();
              setState(() {
                _searchQuery = '';
                _filter = _MemberFilter.all;
              });
            },
          ),
        ],
      );
    }

    return RefreshIndicator(
      color: AppTheme.primaryGreen,
      onRefresh: provider.loadFamilyData,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(
          AppTheme.spacingMd,
          AppTheme.spacingXs,
          AppTheme.spacingMd,
          96,
        ),
        itemCount: filteredMembers.length,
        separatorBuilder: (_, __) => const SizedBox(height: AppTheme.spacingSm),
        itemBuilder: (context, index) {
          final member = filteredMembers[index];
          return _MemberListCard(
            member: member,
            allMembers: allMembers,
            onTap: () => _openProfile(context, member.id),
          );
        },
      ),
    );
  }

  Future<void> _openAddMember(BuildContext context) async {
    await Navigator.of(context).push<Member>(
      MaterialPageRoute(builder: (_) => const AddEditMemberScreen()),
    );
  }

  void _openProfile(BuildContext context, String memberId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberProfileScreen(memberId: memberId),
      ),
    );
  }
}

class _MemberListCard extends StatelessWidget {
  const _MemberListCard({
    required this.member,
    required this.allMembers,
    required this.onTap,
  });

  final Member member;
  final List<Member> allMembers;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final childCount = allMembers
        .where((m) => m.fatherId == member.id || m.motherId == member.id)
        .length;
    final locationText = member.currentLocation ?? member.birthplace;

    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppTheme.spacingMd,
          vertical: AppTheme.spacingXs,
        ),
        leading: MemberAvatar(member: member, radius: 26),
        title: Text(
          member.fullName,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(DateFormatter.formatLifespan(member)),
              if (locationText != null || childCount > 0 || member.spouseIds.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    [
                      if (locationText != null) locationText,
                      if (member.spouseIds.isNotEmpty)
                        '${member.spouseIds.length} spouse${member.spouseIds.length == 1 ? '' : 's'}',
                      if (childCount > 0)
                        '$childCount child${childCount == 1 ? '' : 'ren'}',
                    ].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 12.5,
                          color: AppTheme.secondaryGreen,
                        ),
                  ),
                ),
            ],
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppTheme.textMuted,
        ),
        onTap: onTap,
      ),
    );
  }
}
