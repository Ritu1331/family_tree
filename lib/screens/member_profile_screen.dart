import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/member.dart';
import '../models/relationship.dart';
import '../providers/family_provider.dart';
import '../utils/app_theme.dart';
import '../utils/date_formatter.dart';
import '../widgets/member_avatar.dart';
import 'add_edit_member_screen.dart';

/// Detailed profile screen for a single family member, displaying vital
/// records, biography, and tappable family relationships.
class MemberProfileScreen extends StatelessWidget {
  const MemberProfileScreen({
    super.key,
    required this.memberId,
  });

  final String memberId;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FamilyProvider>();
    final member = _findMember(provider.members, memberId);

    if (member == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Member Profile')),
        body: const Center(
          child: Text('This family member is no longer available.'),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Member Profile'),
        actions: [
          IconButton(
            tooltip: 'Edit Member',
            onPressed: () => _openEdit(context, member),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete Member',
            onPressed: () => _confirmDelete(context, provider, member),
            icon: const Icon(
              Icons.delete_outline_rounded,
              color: AppTheme.errorRed,
            ),
          ),
        ],
      ),
      body: FutureBuilder<MemberRelationships>(
        future: provider.getRelationshipsFor(member.id),
        builder: (context, snapshot) {
          final relationships = snapshot.data ?? const MemberRelationships();

          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.all(AppTheme.spacingMd),
                children: [
                  _ProfileHeaderCard(member: member),
                  const SizedBox(height: AppTheme.spacingMd),
                  _VitalDetailsCard(member: member),
                  const SizedBox(height: AppTheme.spacingMd),
                  _BiographyCard(biography: member.biography),
                  const SizedBox(height: AppTheme.spacingMd),
                  _RelationshipsCard(
                    relationships: relationships,
                    onOpenMember: (target) => _openProfile(context, target.id),
                    onEditLinks: () => _openEdit(context, member),
                  ),
                  const SizedBox(height: AppTheme.spacingLg),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Member? _findMember(List<Member> members, String id) {
    for (final m in members) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> _openEdit(BuildContext context, Member member) async {
    await Navigator.of(context).push<Member>(
      MaterialPageRoute(
        builder: (_) => AddEditMemberScreen(existingMember: member),
      ),
    );
  }

  void _openProfile(BuildContext context, String targetId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberProfileScreen(memberId: targetId),
      ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    FamilyProvider provider,
    Member member,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Member?'),
        content: Text(
          'Remove ${member.fullName} from your local family tree? '
          'Related members will remain in the tree with this link cleared.',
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
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await provider.deleteMember(member.id);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${member.fullName} deleted.')),
        );
      }
    }
  }
}

class _ProfileHeaderCard extends StatelessWidget {
  const _ProfileHeaderCard({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final age = member.calculateAge();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingLg),
        child: Column(
          children: [
            MemberAvatar(member: member, radius: 46),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              member.fullName,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium,
            ),
            const SizedBox(height: AppTheme.spacingXs),
            Text(
              DateFormatter.formatLifespan(member),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.center,
              children: [
                _StatusBadge(
                  label: member.gender.label,
                  icon: Icons.badge_outlined,
                ),
                _StatusBadge(
                  label: member.isLiving ? 'Living' : 'Deceased',
                  icon: member.isLiving
                      ? Icons.favorite_outline_rounded
                      : Icons.history_edu_outlined,
                ),
                if (age != null)
                  _StatusBadge(
                    label: member.isLiving ? '$age yrs old' : 'Lived $age yrs',
                    icon: Icons.cake_outlined,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.label,
    required this.icon,
  });

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.mintTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppTheme.primaryGreen),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: AppTheme.primaryGreen,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _VitalDetailsCard extends StatelessWidget {
  const _VitalDetailsCard({required this.member});

  final Member member;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Personal Details',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            _DetailRow(
              icon: Icons.cake_outlined,
              label: 'Date of Birth',
              value: DateFormatter.formatDate(
                member.dateOfBirth,
                fallback: 'Unknown',
              ),
            ),
            if (member.dateOfDeath != null) ...[
              const Divider(height: 18),
              _DetailRow(
                icon: Icons.event_note_outlined,
                label: 'Date of Death',
                value: DateFormatter.formatDate(member.dateOfDeath),
              ),
            ],
            const Divider(height: 18),
            _DetailRow(
              icon: Icons.location_city_outlined,
              label: 'Birthplace',
              value: member.birthplace ?? 'Unknown',
            ),
            const Divider(height: 18),
            _DetailRow(
              icon: Icons.place_outlined,
              label: 'Current Location',
              value: member.currentLocation ?? 'Unknown',
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final isUnknown = value == 'Unknown';
    return Row(
      children: [
        Icon(icon, size: 20, color: AppTheme.primaryGreen),
        const SizedBox(width: AppTheme.spacingSm),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: isUnknown ? AppTheme.textMuted : AppTheme.textPrimary,
                  fontWeight: isUnknown ? FontWeight.w400 : FontWeight.w600,
                ),
          ),
        ),
      ],
    );
  }
}

class _BiographyCard extends StatelessWidget {
  const _BiographyCard({required this.biography});

  final String? biography;

  @override
  Widget build(BuildContext context) {
    final text = biography?.trim();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Biography',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            Text(
              (text == null || text.isEmpty)
                  ? 'No biography recorded yet.'
                  : text,
              style: (text == null || text.isEmpty)
                  ? Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: AppTheme.textMuted)
                  : Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
  }
}

class _RelationshipsCard extends StatelessWidget {
  const _RelationshipsCard({
    required this.relationships,
    required this.onOpenMember,
    required this.onEditLinks,
  });

  final MemberRelationships relationships;
  final ValueChanged<Member> onOpenMember;
  final VoidCallback onEditLinks;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Family Relationships',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                TextButton(
                  onPressed: onEditLinks,
                  child: const Text('Edit Links'),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.spacingXs),
            _RelationGroup(
              title: 'Father',
              members: relationships.father != null
                  ? [relationships.father!]
                  : const [],
              emptyText: 'Unknown',
              onTapMember: onOpenMember,
            ),
            const Divider(height: 20),
            _RelationGroup(
              title: 'Mother',
              members: relationships.mother != null
                  ? [relationships.mother!]
                  : const [],
              emptyText: 'Unknown',
              onTapMember: onOpenMember,
            ),
            const Divider(height: 20),
            _RelationGroup(
              title: 'Spouse(s)',
              members: relationships.spouses,
              emptyText: 'None recorded',
              onTapMember: onOpenMember,
            ),
            const Divider(height: 20),
            _RelationGroup(
              title: 'Children',
              members: relationships.children,
              emptyText: 'None recorded',
              onTapMember: onOpenMember,
            ),
            if (relationships.siblings.isNotEmpty) ...[
              const Divider(height: 20),
              _RelationGroup(
                title: 'Siblings',
                members: relationships.siblings,
                emptyText: 'None recorded',
                onTapMember: onOpenMember,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _RelationGroup extends StatelessWidget {
  const _RelationGroup({
    required this.title,
    required this.members,
    required this.emptyText,
    required this.onTapMember,
  });

  final String title;
  final List<Member> members;
  final String emptyText;
  final ValueChanged<Member> onTapMember;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 6),
        if (members.isEmpty)
          Text(
            emptyText,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(color: AppTheme.textMuted),
          )
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: members.map((relative) {
              return ActionChip(
                avatar: MemberAvatar(member: relative, radius: 14),
                label: Text(relative.fullName),
                backgroundColor: AppTheme.warmSurfaceVariant,
                side: const BorderSide(color: AppTheme.warmBorder),
                onPressed: () => onTapMember(relative),
              );
            }).toList(),
          ),
      ],
    );
  }
}
