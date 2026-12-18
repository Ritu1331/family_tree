import '../models/member.dart';

/// Computes generation counts and per-member generation depths safely,
/// guarding against disconnected trees, missing parents, and cycles.
class GenerationCalculator {
  GenerationCalculator._();

  /// Returns total generation count across the entire family dataset.
  ///
  /// - 0 members -> 0
  /// - 1 member or couple with no parent/child edges -> 1
  /// - Parent -> child -> 2
  /// - Grandparent -> parent -> child -> 3, etc.
  static int calculateTotalGenerations(List<Member> members) {
    if (members.isEmpty) return 0;

    final byId = <String, Member>{for (final m in members) m.id: m};
    final memo = <String, int>{};
    final visiting = <String>{};

    int depthFromAncestors(String memberId) {
      if (memo.containsKey(memberId)) return memo[memberId]!;
      if (visiting.contains(memberId)) {
        // Cycle guard: break cycles safely without infinite recursion.
        return 1;
      }

      visiting.add(memberId);
      final member = byId[memberId];
      if (member == null) {
        visiting.remove(memberId);
        return 0;
      }

      var bestParentDepth = 0;
      if (member.fatherId != null && byId.containsKey(member.fatherId)) {
        final d = depthFromAncestors(member.fatherId!);
        if (d > bestParentDepth) bestParentDepth = d;
      }
      if (member.motherId != null && byId.containsKey(member.motherId)) {
        final d = depthFromAncestors(member.motherId!);
        if (d > bestParentDepth) bestParentDepth = d;
      }

      visiting.remove(memberId);
      final depth = bestParentDepth + 1;
      memo[memberId] = depth;
      return depth;
    }

    var maxDepth = 0;
    for (final member in members) {
      final depth = depthFromAncestors(member.id);
      if (depth > maxDepth) {
        maxDepth = depth;
      }
    }
    return maxDepth;
  }

  /// Assigns a 0-based generation index to each member for tree layout.
  static Map<String, int> assignGenerationLevels(List<Member> members) {
    if (members.isEmpty) return const {};

    final byId = <String, Member>{for (final m in members) m.id: m};
    final memo = <String, int>{};
    final visiting = <String>{};

    int levelOf(String memberId) {
      if (memo.containsKey(memberId)) return memo[memberId]!;
      if (visiting.contains(memberId)) return 0;

      visiting.add(memberId);
      final member = byId[memberId];
      if (member == null) {
        visiting.remove(memberId);
        return 0;
      }

      var parentLevel = -1;
      if (member.fatherId != null && byId.containsKey(member.fatherId)) {
        final l = levelOf(member.fatherId!);
        if (l > parentLevel) parentLevel = l;
      }
      if (member.motherId != null && byId.containsKey(member.motherId)) {
        final l = levelOf(member.motherId!);
        if (l > parentLevel) parentLevel = l;
      }

      visiting.remove(memberId);
      final level = parentLevel + 1;
      memo[memberId] = level;
      return level;
    }

    return {
      for (final member in members) member.id: levelOf(member.id),
    };
  }
}
