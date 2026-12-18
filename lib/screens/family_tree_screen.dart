import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/member.dart';
import '../providers/family_provider.dart';
import '../utils/app_theme.dart';
import '../widgets/empty_state_view.dart';
import '../widgets/interactive_tree_view.dart';
import '../widgets/traditional_tree_view.dart';
import 'member_profile_screen.dart';

enum TreeViewMode {
  traditional,
  interactive,
}

/// Family Tree screen offering Traditional (full multi-generation chart) and
/// Interactive (focused pedigree with generation navigation) visualization modes.
class FamilyTreeScreen extends StatefulWidget {
  const FamilyTreeScreen({
    super.key,
    required this.onAddMemberTap,
  });

  final VoidCallback onAddMemberTap;

  @override
  State<FamilyTreeScreen> createState() => _FamilyTreeScreenState();
}

class _FamilyTreeScreenState extends State<FamilyTreeScreen> {
  TreeViewMode _mode = TreeViewMode.traditional;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Family Tree'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppTheme.spacingSm),
            child: IconButton.filledTonal(
              tooltip: 'Add Family Member',
              style: IconButton.styleFrom(
                backgroundColor: AppTheme.softGreenTint,
                foregroundColor: AppTheme.primaryGreen,
              ),
              onPressed: widget.onAddMemberTap,
              icon: const Icon(Icons.person_add_alt_1_rounded),
            ),
          ),
        ],
      ),
      body: Consumer<FamilyProvider>(
        builder: (context, provider, _) {
          if (provider.isLoading && !provider.hasLoaded) {
            return const Center(child: CircularProgressIndicator());
          }

          final members = provider.members;
          if (members.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              children: [
                EmptyStateView(
                  icon: Icons.account_tree_outlined,
                  title: 'No Family Tree Yet',
                  message:
                      'Add family members and link parents, spouses, or children to visualize your Traditional and Interactive family trees.',
                  actionLabel: 'Add First Member',
                  onAction: widget.onAddMemberTap,
                ),
              ],
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppTheme.spacingMd,
                  AppTheme.spacingXs,
                  AppTheme.spacingMd,
                  AppTheme.spacingSm,
                ),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<TreeViewMode>(
                    segments: const [
                      ButtonSegment<TreeViewMode>(
                        value: TreeViewMode.traditional,
                        icon: Icon(Icons.account_tree_outlined, size: 18),
                        label: Text('Traditional'),
                      ),
                      ButtonSegment<TreeViewMode>(
                        value: TreeViewMode.interactive,
                        icon: Icon(Icons.touch_app_outlined, size: 18),
                        label: Text('Interactive'),
                      ),
                    ],
                    selected: {_mode},
                    style: ButtonStyle(
                      backgroundColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return AppTheme.primaryGreen;
                        }
                        return AppTheme.cardSurface;
                      }),
                      foregroundColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.selected)) {
                          return Colors.white;
                        }
                        return AppTheme.primaryGreen;
                      }),
                    ),
                    onSelectionChanged: (selection) {
                      setState(() => _mode = selection.first);
                    },
                  ),
                ),
              ),
              Expanded(
                child: _mode == TreeViewMode.traditional
                    ? TraditionalTreeView(
                        members: members,
                        onOpenMember: (member) =>
                            _openMemberProfile(context, member),
                      )
                    : InteractiveTreeView(
                        members: members,
                        onOpenMember: (member) =>
                            _openMemberProfile(context, member),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openMemberProfile(BuildContext context, Member member) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MemberProfileScreen(memberId: member.id),
      ),
    );
  }
}
