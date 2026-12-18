/// Aggregated family dashboard statistics derived from local SQLite data.
class FamilyStats {
  const FamilyStats({
    required this.totalMembers,
    required this.totalGenerations,
    required this.livingMembers,
    required this.photosCount,
  });

  const FamilyStats.empty()
      : totalMembers = 0,
        totalGenerations = 0,
        livingMembers = 0,
        photosCount = 0;

  final int totalMembers;
  final int totalGenerations;
  final int livingMembers;
  final int photosCount;
}
