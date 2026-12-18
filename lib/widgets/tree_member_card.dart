import 'package:flutter/material.dart';

import '../models/member.dart';
import '../utils/app_theme.dart';
import 'member_avatar.dart';

/// Compact rounded member card used across Traditional and Interactive tree views.
class TreeMemberCard extends StatelessWidget {
  const TreeMemberCard({
    super.key,
    required this.member,
    required this.onTap,
    this.isHighlighted = false,
    this.roleLabel,
    this.onFocusTap,
    this.width = 164,
    this.height = 108,
  });

  final Member member;
  final VoidCallback onTap;
  final bool isHighlighted;
  final String? roleLabel;
  final VoidCallback? onFocusTap;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final yearsText = _shortYears(member);

    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: isHighlighted ? AppTheme.mintTint : AppTheme.cardSurface,
        elevation: isHighlighted ? 2 : 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isHighlighted ? AppTheme.primaryGreen : AppTheme.warmBorder,
            width: isHighlighted ? 2 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    MemberAvatar(member: member, radius: 19),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (roleLabel != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 1,
                              ),
                              margin: const EdgeInsets.only(bottom: 2),
                              decoration: BoxDecoration(
                                color: isHighlighted
                                    ? AppTheme.primaryGreen
                                    : AppTheme.softGreenTint,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                roleLabel!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: isHighlighted
                                      ? Colors.white
                                      : AppTheme.primaryGreen,
                                ),
                              ),
                            ),
                          Text(
                            yearsText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.textMuted,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (onFocusTap != null)
                      IconButton(
                        tooltip: 'Focus on ${member.fullName}',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        iconSize: 17,
                        onPressed: onFocusTap,
                        icon: Icon(
                          isHighlighted
                              ? Icons.center_focus_strong_rounded
                              : Icons.center_focus_weak_rounded,
                          color: AppTheme.primaryGreen,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    member.fullName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.2,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _shortYears(Member member) {
    final dob = member.dateOfBirth;
    final dod = member.dateOfDeath;
    if (dob != null && dod != null) {
      return '${dob.year} – ${dod.year}';
    }
    if (dob != null) {
      return 'b. ${dob.year}';
    }
    if (dod != null) {
      return 'd. ${dod.year}';
    }
    return member.gender.label;
  }
}
