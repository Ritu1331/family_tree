import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/member.dart';
import '../utils/app_theme.dart';
import '../utils/family_tree_layout.dart';
import 'tree_member_card.dart';
import 'tree_zoom_controls.dart';

/// Mode A: Traditional top-down multi-generation family tree with orthogonal
/// relationship connectors, generation labels, and pan/zoom support.
class TraditionalTreeView extends StatefulWidget {
  const TraditionalTreeView({
    super.key,
    required this.members,
    required this.onOpenMember,
  });

  final List<Member> members;
  final ValueChanged<Member> onOpenMember;

  @override
  State<TraditionalTreeView> createState() => _TraditionalTreeViewState();
}

class _TraditionalTreeViewState extends State<TraditionalTreeView> {
  final TransformationController _transformController =
      TransformationController();

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _zoomBy(double factor) {
    final current = _transformController.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    final nextScale = (currentScale * factor).clamp(0.35, 2.2);
    final appliedFactor = nextScale / currentScale;
    current.scale(appliedFactor);
    setState(() {
      _transformController.value = current;
    });
  }

  void _resetZoom() {
    setState(() {
      _transformController.value = Matrix4.identity();
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = FamilyTreeLayoutEngine.computeTraditionalLayout(
      widget.members,
    );

    return Column(
      children: [
        _GenerationLegendBar(totalGenerations: layout.totalGenerations),
        Expanded(
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _transformController,
                constrained: false,
                minScale: 0.35,
                maxScale: 2.2,
                boundaryMargin: const EdgeInsets.all(160),
                child: SizedBox(
                  width: layout.canvasSize.width,
                  height: layout.canvasSize.height,
                  child: Stack(
                    children: [
                      // Soft horizontal generation bands & labels.
                      for (final band in layout.generationBands)
                        Positioned(
                          left: 12,
                          top: band.top - 14,
                          right: 12,
                          height: band.height + 28,
                          child: Container(
                            decoration: BoxDecoration(
                              color: band.generation.isEven
                                  ? AppTheme.warmSurfaceVariant.withAlpha(115)
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            padding: const EdgeInsets.only(left: 12, top: 4),
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Text(
                                'Gen ${band.generation + 1}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ),
                          ),
                        ),
                      // Relationship connector lines.
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TraditionalLinesPainter(layout: layout),
                        ),
                      ),
                      // Member cards.
                      for (final node in layout.nodes)
                        Positioned(
                          left: node.rect.left,
                          top: node.rect.top,
                          child: TreeMemberCard(
                            member: node.member,
                            roleLabel: 'Gen ${node.generation + 1}',
                            width: node.rect.width,
                            height: node.rect.height,
                            onTap: () => widget.onOpenMember(node.member),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: AppTheme.spacingMd,
                bottom: AppTheme.spacingMd,
                child: TreeZoomControls(
                  onZoomIn: () => _zoomBy(1.2),
                  onZoomOut: () => _zoomBy(0.82),
                  onReset: _resetZoom,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GenerationLegendBar extends StatelessWidget {
  const _GenerationLegendBar({required this.totalGenerations});

  final int totalGenerations;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacingMd,
        vertical: AppTheme.spacingXs,
      ),
      color: AppTheme.warmSurfaceVariant,
      child: Row(
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: AppTheme.primaryGreen,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$totalGenerations generation${totalGenerations == 1 ? '' : 's'} • Pinch or drag to explore • Tap any card for profile',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TraditionalLinesPainter extends CustomPainter {
  const _TraditionalLinesPainter({required this.layout});

  final TraditionalTreeLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final parentLinePaint = Paint()
      ..color = AppTheme.secondaryGreen
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final spouseLinePaint = Paint()
      ..color = AppTheme.softGreenAccent
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final spouseDotPaint = Paint()
      ..color = AppTheme.primaryGreen
      ..style = PaintingStyle.fill;

    // Draw spouse links.
    for (final edge in layout.spouseEdges) {
      final distance = (edge.end.dx - edge.start.dx).abs();
      if ((edge.end.dy - edge.start.dy).abs() < 1 &&
          distance <= FamilyTreeLayoutEngine.spouseGap + 4) {
        canvas.drawLine(edge.start, edge.end, spouseLinePaint);
        canvas.drawCircle(edge.midpoint, 3.5, spouseDotPaint);
      } else {
        // Route non-adjacent spouse arcs cleanly above card centers.
        final path = Path()
          ..moveTo(edge.start.dx, edge.start.dy)
          ..quadraticBezierTo(
            edge.midpoint.dx,
            math.min(edge.start.dy, edge.end.dy) - 68,
            edge.end.dx,
            edge.end.dy,
          );
        canvas.drawPath(path, spouseLinePaint);
      }
    }

    // Draw orthogonal parent-child bus connectors.
    for (final group in layout.parentChildEdges) {
      final origin = group.parentOrigin;
      final busY = group.busY;

      canvas.drawLine(
        origin,
        Offset(origin.dx, busY),
        parentLinePaint,
      );

      var minX = origin.dx;
      var maxX = origin.dx;
      for (final target in group.childTargets) {
        if (target.dx < minX) minX = target.dx;
        if (target.dx > maxX) maxX = target.dx;
      }

      if ((maxX - minX).abs() > 0.5) {
        canvas.drawLine(
          Offset(minX, busY),
          Offset(maxX, busY),
          parentLinePaint,
        );
      }

      for (final target in group.childTargets) {
        canvas.drawLine(
          Offset(target.dx, busY),
          target,
          parentLinePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _TraditionalLinesPainter oldDelegate) {
    return oldDelegate.layout != layout;
  }
}
