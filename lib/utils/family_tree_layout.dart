import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui';

import '../models/member.dart';
import 'generation_calculator.dart';

/// Positioned member node inside a 2D family tree layout.
class TreeNodeLayout {
  const TreeNodeLayout({
    required this.member,
    required this.generation,
    required this.rect,
  });

  final Member member;
  final int generation;
  final Rect rect;

  Offset get topCenter => Offset(rect.center.dx, rect.top);
  Offset get bottomCenter => Offset(rect.center.dx, rect.bottom);
  Offset get leftCenter => Offset(rect.left, rect.center.dy);
  Offset get rightCenter => Offset(rect.right, rect.center.dy);
}

/// Horizontal spouse link between two members in the same generation row.
class SpouseEdgeLayout {
  const SpouseEdgeLayout({
    required this.leftMemberId,
    required this.rightMemberId,
    required this.start,
    required this.end,
  });

  final String leftMemberId;
  final String rightMemberId;
  final Offset start;
  final Offset end;

  Offset get midpoint => Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
}

/// Orthogonal parent-to-children connector group.
class ParentChildEdgeGroup {
  const ParentChildEdgeGroup({
    required this.parentOrigin,
    required this.busY,
    required this.childTargets,
  });

  final Offset parentOrigin;
  final double busY;
  final List<Offset> childTargets;
}

/// Complete 2D coordinates for rendering a multi-generation traditional tree.
class TraditionalTreeLayout {
  const TraditionalTreeLayout({
    required this.nodes,
    required this.nodesById,
    required this.spouseEdges,
    required this.parentChildEdges,
    required this.generationBands,
    required this.canvasSize,
    required this.totalGenerations,
  });

  const TraditionalTreeLayout.empty()
      : nodes = const [],
        nodesById = const {},
        spouseEdges = const [],
        parentChildEdges = const [],
        generationBands = const [],
        canvasSize = Size.zero,
        totalGenerations = 0;

  final List<TreeNodeLayout> nodes;
  final Map<String, TreeNodeLayout> nodesById;
  final List<SpouseEdgeLayout> spouseEdges;
  final List<ParentChildEdgeGroup> parentChildEdges;
  final List<GenerationBand> generationBands;
  final Size canvasSize;
  final int totalGenerations;
}

/// Vertical Y-span metadata for each generation row.
class GenerationBand {
  const GenerationBand({
    required this.generation,
    required this.top,
    required this.height,
  });

  final int generation;
  final double top;
  final double height;
}

/// Computes spouse-aligned generation levels and non-overlapping 2D coordinates
/// for multi-generation family trees.
class FamilyTreeLayoutEngine {
  FamilyTreeLayoutEngine._();

  static const double cardWidth = 164;
  static const double cardHeight = 108;
  static const double spouseGap = 20;
  static const double siblingGap = 32;
  static const double generationGap = 86;
  static const double canvasPadding = 48;

  /// Assigns 0-based generation levels where parents always sit above children
  /// and parentless spouses align horizontally with their partner.
  static Map<String, int> computeAlignedGenerations(List<Member> members) {
    if (members.isEmpty) return const {};

    final byId = <String, Member>{for (final m in members) m.id: m};
    final levels = Map<String, int>.from(
      GenerationCalculator.assignGenerationLevels(members),
    );

    // Bounded iterative relaxation aligns parentless spouses and keeps
    // children strictly below both parents even across merged lineages.
    final maxPasses = members.length + 2;
    for (var pass = 0; pass < maxPasses; pass++) {
      var changed = false;

      for (final member in members) {
        var targetLevel = levels[member.id] ?? 0;

        if (member.fatherId != null && byId.containsKey(member.fatherId)) {
          targetLevel = math.max(targetLevel, (levels[member.fatherId!] ?? 0) + 1);
        }
        if (member.motherId != null && byId.containsKey(member.motherId)) {
          targetLevel = math.max(targetLevel, (levels[member.motherId!] ?? 0) + 1);
        }

        final hasKnownParents =
            (member.fatherId != null && byId.containsKey(member.fatherId)) ||
                (member.motherId != null && byId.containsKey(member.motherId));
        if (!hasKnownParents) {
          for (final spouseId in member.spouseIds) {
            if (byId.containsKey(spouseId)) {
              targetLevel = math.max(targetLevel, levels[spouseId] ?? 0);
            }
          }
        }

        if (targetLevel > (levels[member.id] ?? 0)) {
          levels[member.id] = targetLevel;
          changed = true;
        }
      }

      if (!changed) break;
    }

    // Normalize so the topmost occupied generation starts at 0.
    final minLevel = levels.values.reduce(math.min);
    if (minLevel != 0) {
      for (final key in levels.keys) {
        levels[key] = levels[key]! - minLevel;
      }
    }

    return levels;
  }

  /// Computes a traditional top-down multi-generation tree layout with spouse
  /// pairing and orthogonal parent-child connectors.
  static TraditionalTreeLayout computeTraditionalLayout(List<Member> members) {
    if (members.isEmpty) {
      return const TraditionalTreeLayout.empty();
    }

    final byId = <String, Member>{for (final m in members) m.id: m};
    final levels = computeAlignedGenerations(members);
    final maxGeneration = levels.values.reduce(math.max);

    // Group members by generation.
    final membersByGen = <int, List<Member>>{};
    for (final member in members) {
      final gen = levels[member.id] ?? 0;
      membersByGen.putIfAbsent(gen, () => <Member>[]).add(member);
    }

    // Sort each generation so siblings/spouses stay grouped and predictable.
    final orderedClustersByGen = <int, List<List<Member>>>{};
    final xById = <String, double>{};

    for (var gen = 0; gen <= maxGeneration; gen++) {
      final rowMembers = membersByGen[gen] ?? const <Member>[];
      rowMembers.sort((a, b) {
        final parentAvgA = _parentAverageX(a, xById);
        final parentAvgB = _parentAverageX(b, xById);
        if (parentAvgA != null && parentAvgB != null) {
          final cmp = parentAvgA.compareTo(parentAvgB);
          if (cmp != 0) return cmp;
        } else if (parentAvgA != null) {
          return -1;
        } else if (parentAvgB != null) {
          return 1;
        }
        final dobA = a.dateOfBirth?.millisecondsSinceEpoch ?? 1 << 60;
        final dobB = b.dateOfBirth?.millisecondsSinceEpoch ?? 1 << 60;
        if (dobA != dobB) return dobA.compareTo(dobB);
        return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
      });

      final placed = <String>{};
      final clusters = <List<Member>>[];

      for (final member in rowMembers) {
        if (!placed.add(member.id)) continue;
        final cluster = <Member>[member];

        // Attach same-generation spouses directly adjacent in the cluster.
        for (final spouseId in member.spouseIds) {
          final spouse = byId[spouseId];
          if (spouse != null &&
              levels[spouse.id] == gen &&
              placed.add(spouse.id)) {
            cluster.add(spouse);
          }
        }
        clusters.add(cluster);
      }

      orderedClustersByGen[gen] = clusters;

      // Provisional X positions for child-sorting in subsequent generations.
      var cursorX = canvasPadding;
      for (final cluster in clusters) {
        for (var i = 0; i < cluster.length; i++) {
          xById[cluster[i].id] = cursorX;
          cursorX += cardWidth + (i < cluster.length - 1 ? spouseGap : 0);
        }
        cursorX += siblingGap;
      }
    }

    // Center each generation row relative to the widest generation row.
    final rowWidths = <int, double>{};
    var maxRowWidth = 0.0;
    for (var gen = 0; gen <= maxGeneration; gen++) {
      final clusters = orderedClustersByGen[gen] ?? const [];
      if (clusters.isEmpty) {
        rowWidths[gen] = 0;
        continue;
      }
      var width = 0.0;
      for (var c = 0; c < clusters.length; c++) {
        final cluster = clusters[c];
        width += cluster.length * cardWidth +
            math.max(0, cluster.length - 1) * spouseGap;
        if (c < clusters.length - 1) {
          width += siblingGap;
        }
      }
      rowWidths[gen] = width;
      if (width > maxRowWidth) maxRowWidth = width;
    }

    final totalWidth = math.max(maxRowWidth + canvasPadding * 2, 360.0);
    final totalHeight = canvasPadding * 2 +
        (maxGeneration + 1) * cardHeight +
        maxGeneration * generationGap;

    final nodes = <TreeNodeLayout>[];
    final nodesById = <String, TreeNodeLayout>{};
    final generationBands = <GenerationBand>[];

    for (var gen = 0; gen <= maxGeneration; gen++) {
      final clusters = orderedClustersByGen[gen] ?? const [];
      final rowWidth = rowWidths[gen] ?? 0;
      final rowTop = canvasPadding + gen * (cardHeight + generationGap);
      generationBands.add(
        GenerationBand(
          generation: gen,
          top: rowTop,
          height: cardHeight,
        ),
      );

      var cursorX = (totalWidth - rowWidth) / 2;
      for (var c = 0; c < clusters.length; c++) {
        final cluster = clusters[c];
        for (var i = 0; i < cluster.length; i++) {
          final member = cluster[i];
          final rect = Rect.fromLTWH(cursorX, rowTop, cardWidth, cardHeight);
          final node = TreeNodeLayout(
            member: member,
            generation: gen,
            rect: rect,
          );
          nodes.add(node);
          nodesById[member.id] = node;
          cursorX += cardWidth + (i < cluster.length - 1 ? spouseGap : 0);
        }
        if (c < clusters.length - 1) {
          cursorX += siblingGap;
        }
      }
    }

    // Build spouse edges.
    final spouseEdges = <SpouseEdgeLayout>[];
    final seenPairs = <String>{};
    for (final node in nodes) {
      for (final spouseId in node.member.spouseIds) {
        final spouseNode = nodesById[spouseId];
        if (spouseNode == null) continue;
        final pairKey = node.member.id.compareTo(spouseId) < 0
            ? '${node.member.id}|$spouseId'
            : '$spouseId|${node.member.id}';
        if (!seenPairs.add(pairKey)) continue;

        final leftFirst = node.rect.left <= spouseNode.rect.left;
        final leftNode = leftFirst ? node : spouseNode;
        final rightNode = leftFirst ? spouseNode : node;

        spouseEdges.add(
          SpouseEdgeLayout(
            leftMemberId: leftNode.member.id,
            rightMemberId: rightNode.member.id,
            start: leftNode.rightCenter,
            end: rightNode.leftCenter,
          ),
        );
      }
    }

    final spouseMap = <String, SpouseEdgeLayout>{};
    for (final edge in spouseEdges) {
      final key = edge.leftMemberId.compareTo(edge.rightMemberId) < 0
          ? '${edge.leftMemberId}|${edge.rightMemberId}'
          : '${edge.rightMemberId}|${edge.leftMemberId}';
      spouseMap[key] = edge;
    }

    // Group children by parent pair (fatherId, motherId) for clean orthogonal buses.
    final childrenByParentKey = LinkedHashMap<String, List<TreeNodeLayout>>();
    for (final node in nodes) {
      final fId = node.member.fatherId != null &&
              nodesById.containsKey(node.member.fatherId)
          ? node.member.fatherId
          : null;
      final mId = node.member.motherId != null &&
              nodesById.containsKey(node.member.motherId)
          ? node.member.motherId
          : null;
      if (fId == null && mId == null) continue;

      final key = '${fId ?? ''}|${mId ?? ''}';
      childrenByParentKey.putIfAbsent(key, () => <TreeNodeLayout>[]).add(node);
    }

    final parentChildEdges = <ParentChildEdgeGroup>[];
    for (final entry in childrenByParentKey.entries) {
      final parts = entry.key.split('|');
      final fId = parts[0].isEmpty ? null : parts[0];
      final mId = parts[1].isEmpty ? null : parts[1];
      final fatherNode = fId != null ? nodesById[fId] : null;
      final motherNode = mId != null ? nodesById[mId] : null;

      Offset? origin;
      if (fatherNode != null && motherNode != null) {
        final pairKey = fatherNode.member.id.compareTo(motherNode.member.id) < 0
            ? '${fatherNode.member.id}|${motherNode.member.id}'
            : '${motherNode.member.id}|${fatherNode.member.id}';
        final spouseEdge = spouseMap[pairKey];
        if (spouseEdge != null &&
            fatherNode.generation == motherNode.generation) {
          origin = spouseEdge.midpoint;
        } else {
          origin = fatherNode.bottomCenter;
        }
      } else if (fatherNode != null) {
        origin = fatherNode.bottomCenter;
      } else if (motherNode != null) {
        origin = motherNode.bottomCenter;
      }

      if (origin == null || entry.value.isEmpty) continue;

      final childTargets =
          entry.value.map((child) => child.topCenter).toList();
      final minChildTop =
          childTargets.map((offset) => offset.dy).reduce(math.min);
      final parentBottom = math.max(
        fatherNode?.rect.bottom ?? origin.dy,
        motherNode?.rect.bottom ?? origin.dy,
      );
      final busY = parentBottom + (minChildTop - parentBottom) / 2;

      parentChildEdges.add(
        ParentChildEdgeGroup(
          parentOrigin: origin,
          busY: busY,
          childTargets: childTargets,
        ),
      );
    }

    return TraditionalTreeLayout(
      nodes: List<TreeNodeLayout>.unmodifiable(nodes),
      nodesById: Map<String, TreeNodeLayout>.unmodifiable(nodesById),
      spouseEdges: List<SpouseEdgeLayout>.unmodifiable(spouseEdges),
      parentChildEdges:
          List<ParentChildEdgeGroup>.unmodifiable(parentChildEdges),
      generationBands: List<GenerationBand>.unmodifiable(generationBands),
      canvasSize: Size(totalWidth, totalHeight),
      totalGenerations: maxGeneration + 1,
    );
  }

  static double? _parentAverageX(Member member, Map<String, double> xById) {
    final xs = <double>[];
    if (member.fatherId != null && xById.containsKey(member.fatherId)) {
      xs.add(xById[member.fatherId!]!);
    }
    if (member.motherId != null && xById.containsKey(member.motherId)) {
      xs.add(xById[member.motherId!]!);
    }
    if (xs.isEmpty) return null;
    return xs.reduce((a, b) => a + b) / xs.length;
  }
}
