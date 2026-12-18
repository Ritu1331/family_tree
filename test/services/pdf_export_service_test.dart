import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_family/models/member.dart';
import 'package:my_family/services/pdf_export_service.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late PdfExportService pdfService;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('my_family_pdf_test_');
    pdfService = PdfExportService(outputDirectoryOverride: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('generates valid PDF bytes even when family list is empty', () async {
    final bytes = await pdfService.generateFamilyReport(const []);
    expect(bytes.length, greaterThan(100));
    expect(utf8.decode(bytes.take(5).toList()), '%PDF-');
  });

  test('generates multi-page PDF with photos and saves to disk', () async {
    // Minimal 1x1 transparent PNG bytes for testing embedded local photo loading.
    const pngBytes = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
      0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
      0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
      0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
      0x42, 0x60, 0x82,
    ];
    final photoFile = File(p.join(tempDir.path, 'avatar.png'));
    await photoFile.writeAsBytes(pngBytes);

    final now = DateTime.utc(2026, 1, 1);
    final members = <Member>[
      Member(
        id: 'gp-1',
        fullName: 'Yusuf Khan',
        gender: Gender.male,
        dateOfBirth: DateTime(1940, 2, 1),
        dateOfDeath: DateTime(2015, 6, 10),
        birthplace: 'Lahore',
        photoPath: photoFile.path,
        spouseIds: const ['gp-2'],
        createdAt: now,
        updatedAt: now,
      ),
      Member(
        id: 'gp-2',
        fullName: 'Amina Khan',
        gender: Gender.female,
        dateOfBirth: DateTime(1944, 7, 15),
        spouseIds: const ['gp-1'],
        createdAt: now,
        updatedAt: now,
      ),
      for (var i = 1; i <= 12; i++)
        Member(
          id: 'child-$i',
          fullName: 'Family Member $i',
          gender: i.isEven ? Gender.female : Gender.male,
          fatherId: 'gp-1',
          motherId: 'gp-2',
          dateOfBirth: DateTime(1965 + i, 1, 1),
          biography: 'Detailed biography entry for family member $i.',
          photoPath: i == 1 ? p.join(tempDir.path, 'missing_photo.jpg') : null,
          createdAt: now,
          updatedAt: now,
        ),
    ];

    final bytes = await pdfService.generateFamilyReport(members);
    expect(utf8.decode(bytes.take(5).toList()), '%PDF-');

    // Large family should span more than 2 PDF pages (1 visual tree + >=2 history pages).
    final rawPdf = latin1.decode(bytes);
    final pageCount = RegExp(r'/Type\s*/Page\b').allMatches(rawPdf).length;
    expect(pageCount, greaterThanOrEqualTo(3));

    final saved = await pdfService.savePdfToFile(
      bytes,
      fileName: 'family_test_report.pdf',
    );
    expect(await saved.exists(), isTrue);
    expect(await saved.length(), bytes.length);
  });
}
