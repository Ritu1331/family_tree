import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/member.dart';
import '../utils/app_constants.dart';
import '../utils/date_formatter.dart';
import '../utils/family_tree_layout.dart';
import '../utils/generation_calculator.dart';

/// Generates completely offline, multi-page PDF reports containing a visual
/// family tree diagram and detailed member history cards with local photos.
class PdfExportService {
  PdfExportService({Directory? outputDirectoryOverride})
      : _outputDirectoryOverride = outputDirectoryOverride;

  final Directory? _outputDirectoryOverride;

  static const PdfColor _creamBg = PdfColor.fromInt(0xFFFAF7F0);
  static const PdfColor _cardBg = PdfColor.fromInt(0xFFFFFFFF);
  static const PdfColor _warmSurface = PdfColor.fromInt(0xFFF1ECE1);
  static const PdfColor _warmBorder = PdfColor.fromInt(0xFFE4DDD0);
  static const PdfColor _primaryGreen = PdfColor.fromInt(0xFF1B4332);
  static const PdfColor _secondaryGreen = PdfColor.fromInt(0xFF2D6A4F);
  static const PdfColor _softGreenAccent = PdfColor.fromInt(0xFF52B788);
  static const PdfColor _softGreenTint = PdfColor.fromInt(0xFFD8F3DC);
  static const PdfColor _textPrimary = PdfColor.fromInt(0xFF1B241E);
  static const PdfColor _textSecondary = PdfColor.fromInt(0xFF58635B);
  static const PdfColor _textMuted = PdfColor.fromInt(0xFF7D877F);

  /// Generates the full family PDF report as raw bytes.
  Future<Uint8List> generateFamilyReport(List<Member> members) async {
    final doc = pw.Document(
      title: '${AppConstants.appName} – ${AppConstants.appTagline}',
      author: AppConstants.appName,
      creator: AppConstants.appName,
    );

    final byId = <String, Member>{for (final m in members) m.id: m};
    final alignedLevels =
        FamilyTreeLayoutEngine.computeAlignedGenerations(members);
    final totalGenerations =
        GenerationCalculator.calculateTotalGenerations(members);
    final livingCount = members.where((m) => m.isLiving).length;
    final photoImages = await _loadMemberImages(members);
    final layout = FamilyTreeLayoutEngine.computeTraditionalLayout(members);

    // Page 1: Landscape cover summary + visual family tree chart.
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return _buildVisualTreePage(
            members: members,
            totalGenerations: totalGenerations,
            livingCount: livingCount,
            layout: layout,
          );
        },
      ),
    );

    // Subsequent pages: Multi-page detailed family history report.
    final sortedMembers = List<Member>.from(members)
      ..sort((a, b) {
        final genA = alignedLevels[a.id] ?? 0;
        final genB = alignedLevels[b.id] ?? 0;
        if (genA != genB) return genA.compareTo(genB);
        final dobA = a.dateOfBirth?.millisecondsSinceEpoch ?? 1 << 60;
        final dobB = b.dateOfBirth?.millisecondsSinceEpoch ?? 1 << 60;
        if (dobA != dobB) return dobA.compareTo(dobB);
        return a.fullName.toLowerCase().compareTo(b.fullName.toLowerCase());
      });

    final childrenByParent = <String, List<Member>>{};
    for (final member in members) {
      if (member.fatherId != null) {
        childrenByParent
            .putIfAbsent(member.fatherId!, () => <Member>[])
            .add(member);
      }
      if (member.motherId != null) {
        childrenByParent
            .putIfAbsent(member.motherId!, () => <Member>[])
            .add(member);
      }
    }

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 28, 28, 32),
        header: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 12),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: _warmBorder, width: 1),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${AppConstants.appName} — Family History Report',
                style: pw.TextStyle(
                  fontSize: 11,
                  fontWeight: pw.FontWeight.bold,
                  color: _primaryGreen,
                ),
              ),
              pw.Text(
                'Generated ${DateFormatter.formatDate(DateTime.now())}',
                style: const pw.TextStyle(
                  fontSize: 9.5,
                  color: _textMuted,
                ),
              ),
            ],
          ),
        ),
        footer: (context) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: _warmBorder, width: 1),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Offline Family Archive • Stored Locally',
                style: const pw.TextStyle(fontSize: 9, color: _textMuted),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(fontSize: 9, color: _textMuted),
              ),
            ],
          ),
        ),
        build: (context) {
          if (sortedMembers.isEmpty) {
            return [
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: _creamBg,
                  borderRadius: pw.BorderRadius.circular(10),
                  border: pw.Border.all(color: _warmBorder),
                ),
                child: pw.Text(
                  'No family members have been added yet.',
                  style: const pw.TextStyle(
                    fontSize: 12,
                    color: _textSecondary,
                  ),
                ),
              ),
            ];
          }

          return [
            for (final member in sortedMembers)
              _buildMemberReportCard(
                member: member,
                generation: (alignedLevels[member.id] ?? 0) + 1,
                byId: byId,
                children: childrenByParent[member.id] ?? const [],
                photo: photoImages[member.id],
              ),
          ];
        },
      ),
    );

    return doc.save();
  }

  /// Writes [bytes] to a local temporary or app-documents file and returns it.
  Future<File> savePdfToFile(
    Uint8List bytes, {
    String? fileName,
  }) async {
    final dir = _outputDirectoryOverride ?? await getTemporaryDirectory();
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final safeName = fileName ??
        'myfamily_report_${DateTime.now().millisecondsSinceEpoch}.pdf';
    final outFile = File(p.join(dir.path, safeName));
    return outFile.writeAsBytes(bytes, flush: true);
  }

  pw.Widget _buildVisualTreePage({
    required List<Member> members,
    required int totalGenerations,
    required int livingCount,
    required TraditionalTreeLayout layout,
  }) {
    const double treeViewportWidth = 794;
    const double treeViewportHeight = 430;

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: pw.BoxDecoration(
            color: _primaryGreen,
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${AppConstants.appName} — Visual Family Tree',
                    style: pw.TextStyle(
                      fontSize: 18,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.white,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    '${members.length} member${members.length == 1 ? '' : 's'} • '
                    '$totalGenerations generation${totalGenerations == 1 ? '' : 's'} • '
                    '$livingCount living',
                    style: const pw.TextStyle(
                      fontSize: 10.5,
                      color: _softGreenTint,
                    ),
                  ),
                ],
              ),
              pw.Text(
                DateFormatter.formatDate(DateTime.now()),
                style: const pw.TextStyle(
                  fontSize: 10,
                  color: _softGreenTint,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: _creamBg,
              borderRadius: pw.BorderRadius.circular(10),
              border: pw.Border.all(color: _warmBorder),
            ),
            child: layout.nodes.isEmpty
                ? pw.Center(
                    child: pw.Text(
                      'Add family members to display the visual family tree.',
                      style: const pw.TextStyle(
                        fontSize: 12,
                        color: _textSecondary,
                      ),
                    ),
                  )
                : _buildScaledTreeDiagram(
                    layout: layout,
                    maxWidth: treeViewportWidth,
                    maxHeight: treeViewportHeight,
                  ),
          ),
        ),
      ],
    );
  }

  pw.Widget _buildScaledTreeDiagram({
    required TraditionalTreeLayout layout,
    required double maxWidth,
    required double maxHeight,
  }) {
    final rawW = math.max(layout.canvasSize.width, 1.0);
    final rawH = math.max(layout.canvasSize.height, 1.0);
    final scale = math.min(maxWidth / rawW, maxHeight / rawH).clamp(0.15, 1.0);
    final scaledW = rawW * scale;
    final scaledH = rawH * scale;

    return pw.Center(
      child: pw.SizedBox(
        width: scaledW,
        height: scaledH,
        child: pw.Stack(
          children: [
            pw.CustomPaint(
              size: PdfPoint(scaledW, scaledH),
              painter: (PdfGraphics canvas, PdfPoint size) {
                // PdfGraphics origin is bottom-left, whereas layout uses top-left.
                double toPdfY(double flutterY) => size.y - flutterY * scale;
                double toPdfX(double flutterX) => flutterX * scale;

                // Draw spouse connectors.
                canvas
                  ..setStrokeColor(_softGreenAccent)
                  ..setLineWidth(math.max(1.0, 2.0 * scale));
                for (final edge in layout.spouseEdges) {
                  final x1 = toPdfX(edge.start.dx);
                  final y1 = toPdfY(edge.start.dy);
                  final x2 = toPdfX(edge.end.dx);
                  final y2 = toPdfY(edge.end.dy);
                  final dist = (edge.end.dx - edge.start.dx).abs();
                  if ((edge.end.dy - edge.start.dy).abs() < 1 &&
                      dist <= FamilyTreeLayoutEngine.spouseGap + 4) {
                    canvas
                      ..moveTo(x1, y1)
                      ..lineTo(x2, y2)
                      ..strokePath();
                  } else {
                    final arcTop = toPdfY(
                      math.min(edge.start.dy, edge.end.dy) - 42,
                    );
                    canvas
                      ..moveTo(x1, y1)
                      ..lineTo(x1, arcTop)
                      ..lineTo(x2, arcTop)
                      ..lineTo(x2, y2)
                      ..strokePath();
                  }
                }

                // Draw orthogonal parent-child buses.
                canvas
                  ..setStrokeColor(_secondaryGreen)
                  ..setLineWidth(math.max(0.9, 1.6 * scale));
                for (final group in layout.parentChildEdges) {
                  final ox = toPdfX(group.parentOrigin.dx);
                  final oy = toPdfY(group.parentOrigin.dy);
                  final by = toPdfY(group.busY);

                  canvas
                    ..moveTo(ox, oy)
                    ..lineTo(ox, by)
                    ..strokePath();

                  var minX = group.parentOrigin.dx;
                  var maxX = group.parentOrigin.dx;
                  for (final target in group.childTargets) {
                    if (target.dx < minX) minX = target.dx;
                    if (target.dx > maxX) maxX = target.dx;
                  }

                  if ((maxX - minX).abs() > 0.5) {
                    canvas
                      ..moveTo(toPdfX(minX), by)
                      ..lineTo(toPdfX(maxX), by)
                      ..strokePath();
                  }

                  for (final target in group.childTargets) {
                    final tx = toPdfX(target.dx);
                    final ty = toPdfY(target.dy);
                    canvas
                      ..moveTo(tx, by)
                      ..lineTo(tx, ty)
                      ..strokePath();
                  }
                }
              },
            ),
            for (final node in layout.nodes)
              pw.Positioned(
                left: node.rect.left * scale,
                top: node.rect.top * scale,
                child: pw.Container(
                  width: node.rect.width * scale,
                  height: node.rect.height * scale,
                  padding: pw.EdgeInsets.all(math.max(3, 6 * scale)),
                  decoration: pw.BoxDecoration(
                    color: _cardBg,
                    borderRadius:
                        pw.BorderRadius.circular(math.max(4, 8 * scale)),
                    border: pw.Border.all(
                      color: _primaryGreen,
                      width: math.max(0.6, 1.0 * scale),
                    ),
                  ),
                  child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'Gen ${node.generation + 1}',
                        style: pw.TextStyle(
                          fontSize: math.max(5.5, 7.5 * scale),
                          fontWeight: pw.FontWeight.bold,
                          color: _secondaryGreen,
                        ),
                      ),
                      pw.SizedBox(height: math.max(1, 2 * scale)),
                      pw.Text(
                        node.member.fullName,
                        maxLines: 2,
                        style: pw.TextStyle(
                          fontSize: math.max(6.5, 9.5 * scale),
                          fontWeight: pw.FontWeight.bold,
                          color: _textPrimary,
                        ),
                      ),
                      pw.SizedBox(height: math.max(1, 2 * scale)),
                      pw.Text(
                        _shortYears(node.member),
                        maxLines: 1,
                        style: pw.TextStyle(
                          fontSize: math.max(5.5, 7.5 * scale),
                          color: _textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  pw.Widget _buildMemberReportCard({
    required Member member,
    required int generation,
    required Map<String, Member> byId,
    required List<Member> children,
    required pw.MemoryImage? photo,
  }) {
    final fatherName = member.fatherId != null
        ? (byId[member.fatherId]?.fullName ?? 'Unknown')
        : 'Unknown';
    final motherName = member.motherId != null
        ? (byId[member.motherId]?.fullName ?? 'Unknown')
        : 'Unknown';
    final spouseNames = member.spouseIds
        .map((id) => byId[id]?.fullName)
        .whereType<String>()
        .toList();
    final childNames = children.map((c) => c.fullName).toList();
    final age = member.calculateAge();

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 12),
      padding: const pw.EdgeInsets.all(14),
      decoration: pw.BoxDecoration(
        color: _cardBg,
        borderRadius: pw.BorderRadius.circular(10),
        border: pw.Border.all(color: _warmBorder, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _buildPdfAvatar(member: member, photo: photo),
              pw.SizedBox(width: 12),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            member.fullName,
                            style: pw.TextStyle(
                              fontSize: 13.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _primaryGreen,
                            ),
                          ),
                        ),
                        pw.Container(
                          padding: const pw.EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: pw.BoxDecoration(
                            color: _softGreenTint,
                            borderRadius: pw.BorderRadius.circular(999),
                          ),
                          child: pw.Text(
                            'Gen $generation • ${member.isLiving ? 'Living' : 'Deceased'}',
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: _primaryGreen,
                            ),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      [
                        member.gender.label,
                        if (age != null)
                          member.isLiving ? '$age yrs old' : 'Lived $age yrs',
                        if (member.birthplace != null)
                          'Born in ${member.birthplace}',
                        if (member.currentLocation != null)
                          'Resides in ${member.currentLocation}',
                      ].join('  •  '),
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        color: _textSecondary,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Born: ${DateFormatter.formatDate(member.dateOfBirth, fallback: 'Unknown')}'
                      '${member.dateOfDeath != null ? '   |   Died: ${DateFormatter.formatDate(member.dateOfDeath)}' : ''}',
                      style: const pw.TextStyle(
                        fontSize: 9.5,
                        color: _textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: _warmSurface,
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Parents: Father: $fatherName  •  Mother: $motherName',
                  style: const pw.TextStyle(fontSize: 9, color: _textPrimary),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Spouse(s): ${spouseNames.isEmpty ? 'None recorded' : spouseNames.join(', ')}',
                  style: const pw.TextStyle(fontSize: 9, color: _textPrimary),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  'Children: ${childNames.isEmpty ? 'None recorded' : childNames.join(', ')}',
                  style: const pw.TextStyle(fontSize: 9, color: _textPrimary),
                ),
              ],
            ),
          ),
          if (member.biography != null && member.biography!.trim().isNotEmpty) ...[
            pw.SizedBox(height: 8),
            pw.Text(
              member.biography!.trim(),
              style: const pw.TextStyle(
                fontSize: 9.5,
                color: _textSecondary,
                lineSpacing: 2,
              ),
            ),
          ],
        ],
      ),
    );
  }

  pw.Widget _buildPdfAvatar({
    required Member member,
    required pw.MemoryImage? photo,
  }) {
    if (photo != null) {
      return pw.ClipOval(
        child: pw.Image(
          photo,
          width: 48,
          height: 48,
          fit: pw.BoxFit.cover,
        ),
      );
    }

    return pw.Container(
      width: 48,
      height: 48,
      alignment: pw.Alignment.center,
      decoration: const pw.BoxDecoration(
        color: _softGreenTint,
        shape: pw.BoxShape.circle,
      ),
      child: pw.Text(
        member.initials,
        style: pw.TextStyle(
          fontSize: 15,
          fontWeight: pw.FontWeight.bold,
          color: _primaryGreen,
        ),
      ),
    );
  }

  Future<Map<String, pw.MemoryImage>> _loadMemberImages(
    List<Member> members,
  ) async {
    final images = <String, pw.MemoryImage>{};
    for (final member in members) {
      final path = member.photoPath;
      if (path == null || path.trim().isEmpty) continue;
      try {
        final file = File(path);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) {
            images[member.id] = pw.MemoryImage(bytes);
          }
        }
      } catch (_) {
        // Fall back to initials avatar if image cannot be read or decoded.
      }
    }
    return images;
  }

  String _shortYears(Member member) {
    final dob = member.dateOfBirth;
    final dod = member.dateOfDeath;
    if (dob != null && dod != null) {
      return '${dob.year} - ${dod.year}';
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
