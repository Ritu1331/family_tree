import 'package:flutter/material.dart';

import '../models/member.dart';
import '../utils/app_theme.dart';
import '../utils/date_formatter.dart';
import 'member_avatar.dart';

/// Searchable modal bottom sheet for selecting either a single relative
/// (Father / Mother) or multiple relatives (Spouses / Children).
class MemberSelectorSheet extends StatefulWidget {
  const MemberSelectorSheet({
    super.key,
    required this.title,
    required this.candidates,
    required this.initialSelectedIds,
    required this.multiSelect,
    this.emptyHint = 'No other family members available yet.',
  });

  final String title;
  final List<Member> candidates;
  final Set<String> initialSelectedIds;
  final bool multiSelect;
  final String emptyHint;

  static Future<String?> pickSingle({
    required BuildContext context,
    required String title,
    required List<Member> candidates,
    String? currentId,
  }) async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.creamBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MemberSelectorSheet(
        title: title,
        candidates: candidates,
        initialSelectedIds: currentId != null ? {currentId} : <String>{},
        multiSelect: false,
      ),
    );
    if (result == null) return currentId;
    return result.isEmpty ? null : result.first;
  }

  static Future<List<String>?> pickMultiple({
    required BuildContext context,
    required String title,
    required List<Member> candidates,
    required List<String> currentIds,
  }) async {
    final result = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.creamBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => MemberSelectorSheet(
        title: title,
        candidates: candidates,
        initialSelectedIds: currentIds.toSet(),
        multiSelect: true,
      ),
    );
    if (result == null) return null;
    return result.toList();
  }

  @override
  State<MemberSelectorSheet> createState() => _MemberSelectorSheetState();
}

class _MemberSelectorSheetState extends State<MemberSelectorSheet> {
  final TextEditingController _searchController = TextEditingController();
  late Set<String> _selectedIds;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _selectedIds = Set<String>.from(widget.initialSelectedIds);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.candidates.where((member) {
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return member.fullName.toLowerCase().contains(q) ||
          (member.birthplace?.toLowerCase().contains(q) ?? false) ||
          (member.currentLocation?.toLowerCase().contains(q) ?? false);
    }).toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: AppTheme.spacingMd,
              right: AppTheme.spacingMd,
              top: AppTheme.spacingSm,
              bottom: MediaQuery.viewInsetsOf(context).bottom + AppTheme.spacingMd,
            ),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.warmBorder,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSm),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    if (_selectedIds.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          if (widget.multiSelect) {
                            setState(() => _selectedIds.clear());
                          } else {
                            Navigator.of(context).pop(<String>{});
                          }
                        },
                        child: const Text('Clear'),
                      ),
                    if (widget.multiSelect)
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(_selectedIds),
                        child: const Text('Done'),
                      ),
                  ],
                ),
                const SizedBox(height: AppTheme.spacingSm),
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value.trim()),
                  decoration: InputDecoration(
                    hintText: 'Search by name or location...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: AppTheme.spacingSm),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            widget.candidates.isEmpty
                                ? widget.emptyHint
                                : 'No matching family members found.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final member = filtered[index];
                            final isSelected = _selectedIds.contains(member.id);

                            return Card(
                              color: isSelected
                                  ? AppTheme.mintTint
                                  : AppTheme.cardSurface,
                              child: ListTile(
                                leading: MemberAvatar(member: member, radius: 22),
                                title: Text(
                                  member.fullName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: Text(
                                  DateFormatter.formatLifespan(member),
                                ),
                                trailing: widget.multiSelect
                                    ? Checkbox(
                                        value: isSelected,
                                        activeColor: AppTheme.primaryGreen,
                                        onChanged: (_) =>
                                            _toggleMultiSelect(member.id),
                                      )
                                    : (isSelected
                                        ? const Icon(
                                            Icons.check_circle_rounded,
                                            color: AppTheme.primaryGreen,
                                          )
                                        : null),
                                onTap: () {
                                  if (widget.multiSelect) {
                                    _toggleMultiSelect(member.id);
                                  } else {
                                    Navigator.of(context).pop(<String>{member.id});
                                  }
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _toggleMultiSelect(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }
}
