import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../models/member.dart';
import '../providers/family_provider.dart';
import '../services/pdf_export_service.dart';
import '../utils/app_theme.dart';
import '../widgets/empty_state_view.dart';

/// Generates, previews, saves, and shares the offline multi-page family PDF report.
class PdfExportScreen extends StatefulWidget {
  const PdfExportScreen({
    super.key,
    this.pdfService,
    this.previewBuilder,
  });

  final PdfExportService? pdfService;
  final Widget Function(BuildContext context, Uint8List bytes)? previewBuilder;

  @override
  State<PdfExportScreen> createState() => _PdfExportScreenState();
}

class _PdfExportScreenState extends State<PdfExportScreen> {
  late final PdfExportService _pdfService;
  Future<Uint8List>? _pdfFuture;
  Uint8List? _cachedBytes;
  bool _isSharing = false;
  int _lastMemberSignature = -1;

  @override
  void initState() {
    super.initState();
    _pdfService = widget.pdfService ?? PdfExportService();
  }

  void _ensurePdfFuture(List<Member> members) {
    final signature = Object.hashAll(
      members.map((m) => Object.hash(m.id, m.updatedAt, m.photoPath)),
    );
    if (_pdfFuture == null || _lastMemberSignature != signature) {
      _lastMemberSignature = signature;
      _cachedBytes = null;
      _pdfFuture = _pdfService.generateFamilyReport(members).then((bytes) {
        if (mounted) {
          _cachedBytes = bytes;
        }
        return bytes;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<FamilyProvider>();
    final members = provider.members;

    if (members.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('PDF Family Report')),
        body: Padding(
          padding: const EdgeInsets.all(AppTheme.spacingMd),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: const EmptyStateView(
                icon: Icons.picture_as_pdf_outlined,
                title: 'No Family Data to Export',
                message:
                    'Add at least one family member first so your PDF report includes a visual tree and member history.',
              ),
            ),
          ),
        ),
      );
    }

    _ensurePdfFuture(members);

    return Scaffold(
      appBar: AppBar(
        title: const Text('PDF Family Report'),
        actions: [
          IconButton(
            tooltip: 'Print or Save PDF',
            onPressed: _cachedBytes == null ? null : _printOrSavePdf,
            icon: const Icon(Icons.print_outlined),
          ),
          IconButton(
            tooltip: 'Share PDF',
            onPressed:
                (_cachedBytes == null || _isSharing) ? null : _sharePdf,
            icon: const Icon(Icons.share_outlined),
          ),
        ],
      ),
      body: FutureBuilder<Uint8List>(
        future: _pdfFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: AppTheme.spacingMd),
                  Text('Generating offline PDF report...'),
                ],
              ),
            );
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppTheme.spacingLg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 42,
                      color: AppTheme.errorRed,
                    ),
                    const SizedBox(height: AppTheme.spacingSm),
                    Text(
                      'Failed to generate PDF: ${snapshot.error}',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: AppTheme.spacingMd),
                    ElevatedButton(
                      onPressed: () {
                        setState(() {
                          _lastMemberSignature = -1;
                        });
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          final bytes = snapshot.data!;
          _cachedBytes = bytes;

          return Column(
            children: [
              _ReportSummaryBar(
                memberCount: provider.stats.totalMembers,
                generationCount: provider.stats.totalGenerations,
                photoCount: provider.stats.photosCount,
              ),
              Expanded(
                child: widget.previewBuilder != null
                    ? widget.previewBuilder!(context, bytes)
                    : PdfPreview(
                        build: (PdfPageFormat format) async => bytes,
                        allowPrinting: true,
                        allowSharing: true,
                        canChangeOrientation: false,
                        canChangePageFormat: false,
                        canDebug: false,
                        pdfFileName: 'myfamily_report.pdf',
                      ),
              ),
              SafeArea(
                top: false,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(
                    AppTheme.spacingMd,
                    AppTheme.spacingSm,
                    AppTheme.spacingMd,
                    AppTheme.spacingMd,
                  ),
                  decoration: const BoxDecoration(
                    color: AppTheme.cardSurface,
                    border: Border(top: BorderSide(color: AppTheme.warmBorder)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _printOrSavePdf,
                          icon: const Icon(Icons.save_alt_rounded, size: 19),
                          label: const Text('Save / Print'),
                        ),
                      ),
                      const SizedBox(width: AppTheme.spacingSm),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isSharing ? null : _sharePdf,
                          icon: const Icon(Icons.share_rounded, size: 19),
                          label: Text(_isSharing ? 'Preparing...' : 'Share PDF'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _printOrSavePdf() async {
    final bytes = _cachedBytes;
    if (bytes == null) return;
    await Printing.layoutPdf(
      name: 'myfamily_report.pdf',
      onLayout: (PdfPageFormat format) async => bytes,
    );
  }

  Future<void> _sharePdf() async {
    final bytes = _cachedBytes;
    if (bytes == null) return;
    setState(() => _isSharing = true);
    try {
      final file = await _pdfService.savePdfToFile(
        bytes,
        fileName: 'myfamily_report.pdf',
      );
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'MyFamily – Family Tree & History Report',
      );
    } catch (_) {
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'myfamily_report.pdf',
      );
    } finally {
      if (mounted) {
        setState(() => _isSharing = false);
      }
    }
  }
}

class _ReportSummaryBar extends StatelessWidget {
  const _ReportSummaryBar({
    required this.memberCount,
    required this.generationCount,
    required this.photoCount,
  });

  final int memberCount;
  final int generationCount;
  final int photoCount;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppTheme.spacingMd,
        vertical: AppTheme.spacingXs,
      ),
      color: AppTheme.warmSurfaceVariant,
      child: Text(
        '$memberCount member${memberCount == 1 ? '' : 's'} • '
        '$generationCount generation${generationCount == 1 ? '' : 's'} • '
        '$photoCount photo${photoCount == 1 ? '' : 's'} included',
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: AppTheme.primaryGreen,
        ),
      ),
    );
  }
}
