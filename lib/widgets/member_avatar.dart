import 'dart:io';

import 'package:flutter/material.dart';

import '../models/member.dart';
import '../utils/app_theme.dart';

/// Circular member avatar that renders the locally stored photo when present
/// and falls back cleanly to initials if no photo exists or the file is missing.
class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    required this.member,
    this.radius = 24,
    this.overrideFilePath,
    this.forcePlaceholder = false,
  });

  final Member member;
  final double radius;
  final String? overrideFilePath;
  final bool forcePlaceholder;

  @override
  Widget build(BuildContext context) {
    final effectivePath = forcePlaceholder
        ? null
        : (overrideFilePath ?? member.photoPath);

    File? validFile;
    if (effectivePath != null && effectivePath.trim().isNotEmpty) {
      final candidate = File(effectivePath);
      if (candidate.existsSync()) {
        validFile = candidate;
      }
    }

    if (validFile != null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: AppTheme.softGreenTint,
        backgroundImage: FileImage(validFile),
      );
    }

    return CircleAvatar(
      radius: radius,
      backgroundColor: AppTheme.softGreenTint,
      foregroundColor: AppTheme.primaryGreen,
      child: Text(
        member.initials,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: radius * 0.65,
        ),
      ),
    );
  }
}
