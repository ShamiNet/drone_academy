import 'dart:typed_data';
import 'package:drone_academy/models/personnel_report_entry.dart';
import 'package:drone_academy/services/report_arabic_font.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'personnel_table_extractor.dart';
import 'personnel_table_models.dart';

class PersonnelPdfBuilder {
  static Future<Uint8List> buildTablePdfBytes({
    required List<UserMap> users,
    required List<PersonnelTableColumn> columns,
    required String reportTitle,
    String? subtitle,
    String? filterSummary,
    String? sortLabel,
    bool includeStatsSummary = true,
  }) async {
    final doc = pw.Document();
    final arabicFont = ReportArabicFont(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final now = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());

    final headers = <String>[
      'م',
      ...columns.map((c) => PersonnelTableExtractor.sanitizeForPdf(c.label)),
    ];

    final columnWidths = <int, pw.TableColumnWidth>{
      0: const pw.FlexColumnWidth(0.45),
      for (int i = 0; i < columns.length; i++)
        i + 1: pw.FlexColumnWidth(columns[i].flexWeight),
    };

    final cellAlignments = <int, pw.Alignment>{
      0: pw.Alignment.center,
      for (int i = 0; i < columns.length; i++)
        i + 1: columns[i].isWideText
            ? pw.Alignment.centerRight
            : pw.Alignment.center,
    };

    final rows = <List<String>>[];
    int lvl1 = 0, lvl2 = 0, lvl3 = 0, completeCount = 0;
    for (int i = 0; i < users.length; i++) {
      final user = users[i];
      final entry = PersonnelReportEntry(user);
      if (entry.levelNumber == 1) lvl1++;
      if (entry.levelNumber == 2) lvl2++;
      if (entry.levelNumber == 3) lvl3++;
      if (entry.missingFields.isEmpty) completeCount++;

      rows.add([
        '${i + 1}',
        ...columns.map(
          (col) => PersonnelTableExtractor.sanitizeForPdf(
            PersonnelTableExtractor.cellValue(user, col),
          ),
        ),
      ]);
    }

    final combinedSubtitle = PersonnelTableExtractor.sanitizeForPdf([
      if (subtitle != null && subtitle.trim().isNotEmpty) subtitle.trim(),
      if (sortLabel != null && sortLabel.trim().isNotEmpty)
        'الترتيب: ${sortLabel.trim()}',
      if (filterSummary != null && filterSummary.trim().isNotEmpty)
        'التصفية: ${filterSummary.trim()}',
    ].join('  |  '));

    final isDense = columns.length >= 11;

    doc.addPage(
      pw.MultiPage(
        maxPages: 500,
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4.landscape,
          textDirection: pw.TextDirection.rtl,
          margin: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicFont),
        ),
        header: (_) => _buildHeader(
          arabicFont: arabicFont,
          reportTitle: reportTitle,
          combinedSubtitle: combinedSubtitle,
          totalUsers: users.length,
          now: now,
        ),
        footer: (context) => _buildFooter(context, arabicFont),
        build: (context) => [
          if (includeStatsSummary && users.isNotEmpty)
            _buildStatsBar(
              arabicFont: arabicFont,
              total: users.length,
              lvl1: lvl1,
              lvl2: lvl2,
              lvl3: lvl3,
              completeCount: completeCount,
            ),
          pw.TableHelper.fromTextArray(
            context: context,
            tableDirection: pw.TextDirection.rtl,
            headers: headers,
            data: rows,
            headerCount: 1,
            columnWidths: columnWidths,
            cellAlignments: cellAlignments,
            headerAlignment: pw.Alignment.center,
            border: pw.TableBorder.all(
              color: PdfColors.blueGrey200,
              width: 0.5,
            ),
            headerDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFF1B365D),
            ),
            headerStyle: pw.TextStyle(
              color: PdfColors.white,
              fontSize: isDense ? 7.5 : 8.5,
              font: arabicFont,
            ),
            cellStyle: pw.TextStyle(
              color: PdfColors.grey900,
              fontSize: isDense ? 7.0 : 8.0,
              font: arabicFont,
            ),
            oddRowDecoration: const pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFF4F7FA),
            ),
            cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 3.5,
              vertical: 4.5,
            ),
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _buildHeader({
    required pw.Font arabicFont,
    required String reportTitle,
    required String combinedSubtitle,
    required int totalUsers,
    required String now,
  }) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFF0F2537),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Expanded(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'أكاديمية الدرون / إدارة الموارد البشرية والهيكل التنظيمي',
                  style: pw.TextStyle(
                    color: const PdfColor.fromInt(0xFF52D9BE),
                    fontSize: 9,
                    font: arabicFont,
                  ),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  PersonnelTableExtractor.sanitizeForPdf(reportTitle),
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 14,
                    font: arabicFont,
                  ),
                ),
                if (combinedSubtitle.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 2),
                    child: pw.Text(
                      combinedSubtitle,
                      style: pw.TextStyle(
                        color: PdfColors.grey300,
                        fontSize: 8.5,
                        font: arabicFont,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          pw.SizedBox(width: 12),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFF1D3B53),
                  borderRadius: pw.BorderRadius.circular(6),
                ),
                child: pw.Text(
                  'إجمالي الأفراد: $totalUsers',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 10.5,
                    font: arabicFont,
                  ),
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                'تاريخ الإصدار: $now',
                style: pw.TextStyle(
                  color: PdfColors.grey300,
                  fontSize: 8,
                  font: arabicFont,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildFooter(pw.Context context, pw.Font arabicFont) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(top: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            'سجل بيانات الأفراد المعتمد - Drone Academy',
            style: pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey600,
              font: arabicFont,
            ),
          ),
          pw.Text(
            'صفحة ${context.pageNumber} من ${context.pagesCount}',
            style: pw.TextStyle(
              fontSize: 8,
              color: PdfColors.grey700,
              font: arabicFont,
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _buildStatsBar({
    required pw.Font arabicFont,
    required int total,
    required int lvl1,
    required int lvl2,
    required int lvl3,
    required int completeCount,
  }) {
    pw.Widget pill(String label, String value) => pw.Row(
      children: [
        pw.Text(
          '$label: ',
          style: pw.TextStyle(
            font: arabicFont,
            fontSize: 8.5,
            color: PdfColors.blueGrey700,
          ),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: arabicFont,
            fontSize: 9,
            color: const PdfColor.fromInt(0xFF0F2537),
          ),
        ),
      ],
    );

    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 8),
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFEEF4F8),
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.blueGrey200, width: 0.5),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
        children: [
          pill('إجمالي الكشف', '$total'),
          pill('المستوى 1', '$lvl1'),
          pill('المستوى 2', '$lvl2'),
          pill('المستوى 3', '$lvl3'),
          pill('مكتملو البيانات', '$completeCount / $total'),
        ],
      ),
    );
  }
}