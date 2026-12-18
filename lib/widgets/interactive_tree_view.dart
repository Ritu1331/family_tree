import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/member.dart';
import '../utils/app_theme.dart';
import '../utils/family_tree_layout.dart';
import 'member_avatar.dart';
import 'member_selector_sheet.dart';
import 'tree_member_card.dart';
import 'tree_zoom_controls.dart';

/// Mode B: Interactive family tree focused around a selected member,
/// displaying parents, spouses, and children with zoom/pan, tap-to-open-profile,
/// and generation navigation.
class InteractiveTreeView extends StatefulWidget {
  const InteractiveTreeView({
    super.key,
    required this.members,
    required this.onOpenMember,
  });

  final List<Member> members;
  final ValueChanged<Member> onOpenMember;

  @override
  State<InteractiveTreeView> createState() => _InteractiveTreeViewState();
}

class _InteractiveTreeViewState extends State<InteractiveTreeView> {
  final TransformationController _transformController =
      TransformationController();

  String? _focusedMemberId;

  @override
  void initState() {
    super.initState();
    if (widget.members.isNotEmpty) {
      _focusedMemberId = widget.members.first.id;
    }
  }

  @override
  void didUpdateWidget(covariant InteractiveTreeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final exists = widget.members.any((m) => m.id == _focusedMemberId);
    if (!exists) {
      _focusedMemberId =
          widget.members.isNotEmpty ? widget.members.first.id : null;
    }
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _focusMember(String memberId) {
    setState(() {
      _focusedMemberId = memberId;
      _transformController.value = Matrix4.identity();
    });
  }

  void _zoomBy(double factor) {
    final current = _transformController.value.clone();
    final currentScale = current.getMaxScaleOnAxis();
    final nextScale = (currentScale * factor).clamp(0.45, 2.2);
    current.scale(nextScale / currentScale);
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
    final byId = <String, Member>{for (final m in widget.members) m.id: m};
    final focus = byId[_focusedMemberId] ?? widget.members.first;
    final alignedGenerations =
        FamilyTreeLayoutEngine.computeAlignedGenerations(widget.members);
    final maxGeneration = alignedGenerations.values.isEmpty
        ? 0
        : alignedGenerations.values.reduce(math.max);
    final currentGen = alignedGenerations[focus.id] ?? 0;

    final father = focus.fatherId != null ? byId[focus.fatherId] : null;
    final mother = focus.motherId != null ? byId[focus.motherId] : null;
    final spouses = focus.spouseIds
        .map((id) => byId[id])
        .whereType<Member>()
        .toList();
    final children = widget.members
        .where((m) => m.fatherId == focus.id || m.motherId == focus.id)
        .toList();
    final siblings = widget.members.where((m) {
      if (m.id == focus.id) return false;
      final sameFather = focus.fatherId != null && m.fatherId == focus.fatherId;
      final sameMother = focus.motherId != null && m.motherId == focus.motherId;
      return sameFather || sameMother;
    }).toList();

    final canvasLayout = _computeFocusedCanvas(
      focus: focus,
      father: father,
      mother: mother,
      spouses: spouses,
      children: children,
    );

    return Column(
      children: [
        _InteractiveControlsBar(
          focus: focus,
          currentGeneration: currentGen,
          totalGenerations: maxGeneration + 1,
          onPreviousGeneration: currentGen > 0
              ? () => _jumpToGeneration(
                    targetGen: currentGen - 1,
                    focus: focus,
                    byId: byId,
                    levels: alignedGenerations,
                  )
              : null,
          onNextGeneration: currentGen < maxGeneration
              ? () => _jumpToGeneration(
                    targetGen: currentGen + 1,
                    focus: focus,
                    byId: byId,
                    levels: alignedGenerations,
                  )
              : null,
          onSelectGeneration: (gen) => _jumpToGeneration(
            targetGen: gen,
            focus: focus,
            byId: byId,
            levels: alignedGenerations,
          ),
          onPickFocusMember: () async {
            final selectedId = await MemberSelectorSheet.pickSingle(
              context: context,
              title: 'Focus Family Member',
              candidates: widget.members,
              currentId: focus.id,
            );
            if (selectedId != null && mounted) {
              _focusMember(selectedId);
            }
          },
        ),
        Expanded(
          child: Stack(
            children: [
              InteractiveViewer(
                transformationController: _transformController,
                constrained: false,
                minScale: 0.45,
                maxScale: 2.2,
                boundaryMargin: const EdgeInsets.all(140),
                child: SizedBox(
                  width: canvasLayout.size.width,
                  height: canvasLayout.size.height,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _FocusedLinesPainter(layout: canvasLayout),
                        ),
                      ),
                      // Parents row (or Unknown parent placeholders).
                      for (final slot in canvasLayout.parentSlots)
                        Positioned(
                          left: slot.rect.left,
                          top: slot.rect.top,
                          child: slot.member != null
                              ? TreeMemberCard(
                                  member: slot.member!,
                                  roleLabel: slot.label,
                                  width: slot.rect.width,
                                  height: slot.rect.height,
                                  onTap: () => widget.onOpenMember(slot.member!),
                                  onFocusTap: () =>
                                      _focusMember(slot.member!.id),
                                )
                              : _UnknownParentCard(
                                  label: slot.label,
                                  width: slot.rect.width,
                                  height: slot.rect.height,
                                ),
                        ),
                      // Focused member card.
                      Positioned(
                        left: canvasLayout.focusRect.left,
                        top: canvasLayout.focusRect.top,
                        child: TreeMemberCard(
                          member: focus,
                          isHighlighted: true,
                          roleLabel: 'Gen ${currentGen + 1}',
                          width: canvasLayout.focusRect.width,
                          height: canvasLayout.focusRect.height,
                          onTap: () => widget.onOpenMember(focus),
                        ),
                      ),
                      // Spouse cards.
                      for (final spouseSlot in canvasLayout.spouseSlots)
                        Positioned(
                          left: spouseSlot.rect.left,
                          top: spouseSlot.rect.top,
                          child: TreeMemberCard(
                            member: spouseSlot.member!,
                            roleLabel: spouseSlot.label,
                            width: spouseSlot.rect.width,
                            height: spouseSlot.rect.height,
                            onTap: () => widget.onOpenMember(spouseSlot.member!),
                            onFocusTap: () =>
                                _focusMember(spouseSlot.member!.id),
                          ),
                        ),
                      // Children cards (or empty hint).
                      if (canvasLayout.childSlots.isNotEmpty)
                        for (final childSlot in canvasLayout.childSlots)
                          Positioned(
                            left: childSlot.rect.left,
                            top: childSlot.rect.top,
                            child: TreeMemberCard(
                              member: childSlot.member!,
                              roleLabel: childSlot.label,
                              width: childSlot.rect.width,
                              height: childSlot.rect.height,
                              onTap: () =>
                                  widget.onOpenMember(childSlot.member!),
                              onFocusTap: () =>
                                  _focusMember(childSlot.member!.id),
                            ),
                          )
                      else
                        Positioned(
                          left: canvasLayout.childrenEmptyRect.left,
                          top: canvasLayout.childrenEmptyRect.top,
                          width: canvasLayout.childrenEmptyRect.width,
                          height: canvasLayout.childrenEmptyRect.height,
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppTheme.warmSurfaceVariant,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: AppTheme.warmBorder),
                            ),
                            child: const Text(
                              'No children recorded',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.textMuted,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Positioned(
                right: AppTheme.spacingMd,
                bottom: siblings.isEmpty
                    ? AppTheme.spacingMd
                    : AppTheme.spacingMd + 56,
                child: TreeZoomControls(
                  onZoomIn: () => _zoomBy(1.2),
                  onZoomOut: () => _zoomBy(0.82),
                  onReset: _resetZoom,
                ),
              ),
              if (siblings.isNotEmpty)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: _SiblingsStrip(
                    siblings: siblings,
                    onFocusSibling: _focusMember,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  void _jumpToGeneration({
    required int targetGen,
    required Member focus,
    required Map<String, Member> byId,
    required Map<String, int> levels,
  }) {
    // Prefer an immediate parent when stepping up, or an immediate child when stepping down.
    final currentGen = levels[focus.id] ?? 0;
    if (targetGen == currentGen - 1) {
      if (focus.fatherId != null &&
          byId.containsKey(focus.fatherId) &&
          levels[focus.fatherId] == targetGen) {
        _focusMember(focus.fatherId!);
        return;
      }
      if (focus.motherId != null &&
          byId.containsKey(focus.motherId) &&
          levels[focus.motherId] == targetGen) {
        _focusMember(focus.motherId!);
        return;
      }
    } else if (targetGen == currentGen + 1) {
      final matchingChild = widget.members.where((m) {
        return (m.fatherId == focus.id || m.motherId == focus.id) &&
            levels[m.id] == targetGen;
      });
      if (matchingChild.isNotEmpty) {
        _focusMember(matchingChild.first.id);
        return;
      }
    }

    // Fallback: pick the first member belonging to targetGen.
    for (final member in widget.members) {
      if (levels[member.id] == targetGen) {
        _focusMember(member.id);
        return;
      }
    }
  }

  _FocusedCanvasLayout _computeFocusedCanvas({
    required Member focus,
    required Member? father,
    required Member? mother,
    required List<Member> spouses,
    required List<Member> children,
  }) {
    const cardW = 168.0;
    const cardH = 112.0;
    const hGap = 24.0;
    const vGap = 72.0;
    const pad = 40.0;

    const parentsRowCount = 2; // Father + Mother slots
    final centerRowCount = 1 + spouses.length;
    final childrenRowCount = math.max(1, children.length);

    double rowWidth(int count) => count * cardW + math.max(0, count - 1) * hGap;

    final maxRowW = math.max(
      rowWidth(parentsRowCount),
      math.max(rowWidth(centerRowCount), rowWidth(childrenRowCount)),
    );
    final canvasW = math.max(maxRowW + pad * 2, 420.0);
    const canvasH = pad * 2 + cardH * 3 + vGap * 2;

    // Parents row (Y = pad)
    final parentsStartX = (canvasW - rowWidth(parentsRowCount)) / 2;
    final parentSlots = <_PositionedSlot>[
      _PositionedSlot(
        label: 'Father',
        member: father,
        rect: Rect.fromLTWH(parentsStartX, pad, cardW, cardH),
      ),
      _PositionedSlot(
        label: 'Mother',
        member: mother,
        rect: Rect.fromLTWH(parentsStartX + cardW + hGap, pad, cardW, cardH),
      ),
    ];

    // Center row (Focus + Spouses)
    const centerY = pad + cardH + vGap;
    final centerStartX = (canvasW - rowWidth(centerRowCount)) / 2;
    final focusRect = Rect.fromLTWH(centerStartX, centerY, cardW, cardH);

    final spouseSlots = <_PositionedSlot>[];
    for (var i = 0; i < spouses.length; i++) {
      final x = centerStartX + (i + 1) * (cardW + hGap);
      spouseSlots.add(
        _PositionedSlot(
          label: 'Spouse',
          member: spouses[i],
          rect: Rect.fromLTWH(x, centerY, cardW, cardH),
        ),
      );
    }

    // Children row
    const childrenY = centerY + cardH + vGap;
    final childSlots = <_PositionedSlot>[];
    if (children.isNotEmpty) {
      final childStartX = (canvasW - rowWidth(children.length)) / 2;
      for (var i = 0; i < children.length; i++) {
        final x = childStartX + i * (cardW + hGap);
        childSlots.add(
          _PositionedSlot(
            label: 'Child',
            member: children[i],
            rect: Rect.fromLTWH(x, childrenY, cardW, cardH),
          ),
        );
      }
    }

    final childrenEmptyRect = Rect.fromLTWH(
      (canvasW - 190) / 2,
      childrenY + 18,
      190,
      46,
    );

    return _FocusedCanvasLayout(
      size: Size(canvasW, canvasH),
      parentSlots: parentSlots,
      focusRect: focusRect,
      spouseSlots: spouseSlots,
      childSlots: childSlots,
      childrenEmptyRect: childrenEmptyRect,
      hasKnownFather: father != null,
      hasKnownMother: mother != null,
    );
  }
}

class _InteractiveControlsBar extends StatelessWidget {
  const _InteractiveControlsBar({
    required this.focus,
    required this.currentGeneration,
    required this.totalGenerations,
    required this.onPreviousGeneration,
    required this.onNextGeneration,
    required this.onSelectGeneration,
    required this.onPickFocusMember,
  });

  final Member focus;
  final int currentGeneration;
  final int totalGenerations;
  final VoidCallback? onPreviousGeneration;
  final VoidCallback? onNextGeneration;
  final ValueChanged<int> onSelectGeneration;
  final VoidCallback onPickFocusMember;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppTheme.spacingMd,
        AppTheme.spacingXs,
        AppTheme.spacingMd,
        AppTheme.spacingSm,
      ),
      color: AppTheme.warmSurfaceVariant,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: onPickFocusMember,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.cardSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.warmBorder),
                    ),
                    child: Row(
                      children: [
                        MemberAvatar(member: focus, radius: 14),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Focus: ${focus.fullName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        const Icon(
                          Icons.swap_horiz_rounded,
                          size: 18,
                          color: AppTheme.primaryGreen,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Previous generation',
                onPressed: onPreviousGeneration,
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              IconButton.filledTonal(
                tooltip: 'Next generation',
                onPressed: onNextGeneration,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              ),
            ],
          ),
          if (totalGenerations > 1) ...[
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (var gen = 0; gen < totalGenerations; gen++) ...[
                    ChoiceChip(
                      label: Text('Gen ${gen + 1}'),
                      selected: gen == currentGeneration,
                      selectedColor: AppTheme.primaryGreen,
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: gen == currentGeneration
                            ? Colors.white
                            : AppTheme.primaryGreen,
                      ),
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => onSelectGeneration(gen),
                    ),
                    if (gen < totalGenerations - 1) const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UnknownParentCard extends StatelessWidget {
  const _UnknownParentCard({
    required this.label,
    required this.width,
    required this.height,
  });

  final String label;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.warmSurfaceVariant.withAlpha(150),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.warmBorder),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.person_outline_rounded,
            color: AppTheme.textMuted,
            size: 24,
          ),
          const SizedBox(height: 6),
          Text(
            'Unknown $label',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              color: AppTheme.textMuted,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SiblingsStrip extends StatelessWidget {
  const _SiblingsStrip({
    required this.siblings,
    required this.onFocusSibling,
  });

  final List<Member> siblings;
  final ValueChanged<String> onFocusSibling;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 52,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.spacingMd),
      decoration: const BoxDecoration(
        color: AppTheme.cardSurface,
        border: Border(top: BorderSide(color: AppTheme.warmBorder)),
      ),
      child: Row(
        children: [
          const Text(
            'Siblings:',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: siblings.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final sibling = siblings[index];
                return ActionChip(
                  avatar: MemberAvatar(member: sibling, radius: 12),
                  label: Text(
                    sibling.fullName,
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => onFocusSibling(sibling.id),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _PositionedSlot {
  const _PositionedSlot({
    required this.label,
    required this.member,
    required this.rect,
  });

  final String label;
  final Member? member;
  final Rect rect;
}

class _FocusedCanvasLayout {
  const _FocusedCanvasLayout({
    required this.size,
    required this.parentSlots,
    required this.focusRect,
    required this.spouseSlots,
    required this.childSlots,
    required this.childrenEmptyRect,
    required this.hasKnownFather,
    required this.hasKnownMother,
  });

  final Size size;
  final List<_PositionedSlot> parentSlots;
  final Rect focusRect;
  final List<_PositionedSlot> spouseSlots;
  final List<_PositionedSlot> childSlots;
  final Rect childrenEmptyRect;
  final bool hasKnownFather;
  final bool hasKnownMother;
}

class _FocusedLinesPainter extends CustomPainter {
  const _FocusedLinesPainter({required this.layout});

  final _FocusedCanvasLayout layout;

  @override
  void paint(Canvas canvas, Size size) {
    final parentPaint = Paint()
      ..color = AppTheme.secondaryGreen
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final mutedPaint = Paint()
      ..color = AppTheme.warmBorder
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;

    final spousePaint = Paint()
      ..color = AppTheme.softGreenAccent
      ..strokeWidth = 2.4
      ..style = PaintingStyle.stroke;

    // Parents -> Focus orthogonal lines.
    final fatherRect = layout.parentSlots[0].rect;
    final motherRect = layout.parentSlots[1].rect;
    final parentsMidX = (fatherRect.center.dx + motherRect.center.dx) / 2;
    final parentsBottomY = fatherRect.bottom;
    final focusTop = Offset(layout.focusRect.center.dx, layout.focusRect.top);
    final upperBusY = parentsBottomY + (focusTop.dy - parentsBottomY) / 2;

    canvas.drawLine(
      Offset(fatherRect.center.dx, fatherRect.bottom),
      Offset(fatherRect.center.dx, upperBusY),
      layout.hasKnownFather ? parentPaint : mutedPaint,
    );
    canvas.drawLine(
      Offset(motherRect.center.dx, motherRect.bottom),
      Offset(motherRect.center.dx, upperBusY),
      layout.hasKnownMother ? parentPaint : mutedPaint,
    );
    canvas.drawLine(
      Offset(fatherRect.center.dx, upperBusY),
      Offset(motherRect.center.dx, upperBusY),
      (layout.hasKnownFather || layout.hasKnownMother)
          ? parentPaint
          : mutedPaint,
    );
    canvas.drawLine(
      Offset(parentsMidX, upperBusY),
      Offset(parentsMidX, upperBusY + (focusTop.dy - upperBusY) / 2),
      (layout.hasKnownFather || layout.hasKnownMother)
          ? parentPaint
          : mutedPaint,
    );
    final midToFocusY = upperBusY + (focusTop.dy - upperBusY) / 2;
    canvas.drawLine(
      Offset(parentsMidX, midToFocusY),
      Offset(focusTop.dx, midToFocusY),
      (layout.hasKnownFather || layout.hasKnownMother)
          ? parentPaint
          : mutedPaint,
    );
    canvas.drawLine(
      Offset(focusTop.dx, midToFocusY),
      focusTop,
      (layout.hasKnownFather || layout.hasKnownMother)
          ? parentPaint
          : mutedPaint,
    );

    // Focus <-> Spouses horizontal lines.
    if (layout.spouseSlots.isNotEmpty) {
      var prevRight = Offset(layout.focusRect.right, layout.focusRect.center.dy);
      for (final slot in layout.spouseSlots) {
        final nextLeft = Offset(slot.rect.left, slot.rect.center.dy);
        canvas.drawLine(prevRight, nextLeft, spousePaint);
        prevRight = Offset(slot.rect.right, slot.rect.center.dy);
      }
    }

    // Focus (or couple midpoint) -> Children orthogonal bus.
    if (layout.childSlots.isNotEmpty) {
      final originX = layout.spouseSlots.isNotEmpty
          ? (layout.focusRect.right + layout.spouseSlots.first.rect.left) / 2
          : layout.focusRect.center.dx;
      final originY = layout.spouseSlots.isNotEmpty
          ? layout.focusRect.center.dy
          : layout.focusRect.bottom;
      final childTopY = layout.childSlots.first.rect.top;
      final lowerBusY =
          layout.focusRect.bottom + (childTopY - layout.focusRect.bottom) / 2;

      canvas.drawLine(
        Offset(originX, originY),
        Offset(originX, lowerBusY),
        parentPaint,
      );

      var minX = originX;
      var maxX = originX;
      for (final child in layout.childSlots) {
        final cx = child.rect.center.dx;
        if (cx < minX) minX = cx;
        if (cx > maxX) maxX = cx;
      }

      canvas.drawLine(
        Offset(minX, lowerBusY),
        Offset(maxX, lowerBusY),
        parentPaint,
      );

      for (final child in layout.childSlots) {
        canvas.drawLine(
          Offset(child.rect.center.dx, lowerBusY),
          Offset(child.rect.center.dx, child.rect.top),
          parentPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FocusedLinesPainter oldDelegate) {
    return oldDelegate.layout.size != layout.size ||
        oldDelegate.layout.focusRect != layout.focusRect ||
        oldDelegate.layout.childSlots.length != layout.childSlots.length ||
        oldDelegate.layout.spouseSlots.length != layout.spouseSlots.length;
  }
}
