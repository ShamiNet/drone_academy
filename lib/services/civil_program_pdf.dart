import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../models/civil_training_program.dart';
import 'report_arabic_font.dart';

class CivilProgramPdf {
  static Future<Uint8List> build(CivilTrainingProgram program) async {
    final font = ReportArabicFont(
      await rootBundle.load('assets/fonts/Cairo-Regular.ttf'),
    );
    final document = pw.Document();
    final teal = PdfColor.fromHex('#176D70');
    final navy = PdfColor.fromHex('#10283D');
    final date = DateFormat('yyyy/MM/dd');

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        maxPages: 250,
        theme: pw.ThemeData.withFont(base: font, bold: font),
        textDirection: pw.TextDirection.rtl,
        header: (_) => pw.Container(
          width: double.infinity,
          margin: const pw.EdgeInsets.only(bottom: 12),
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: navy,
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'أكاديمية الدرون | الخطة الزمنية والبرنامج التدريبي',
                      style: const pw.TextStyle(
                        color: PdfColors.amber200,
                        fontSize: 11,
                      ),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      program.name,
                      style: const pw.TextStyle(
                        color: PdfColors.white,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text(
                    'من: ${date.format(program.start)}',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 10,
                    ),
                  ),
                  pw.Text(
                    'إلى: ${date.format(program.dateFor(program.days.length - 1))}',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Drone Academy - منهاج المسير العمودي',
              style: const pw.TextStyle(
                fontSize: 9,
                color: PdfColors.blueGrey700,
              ),
            ),
            pw.Text(
              'صفحة ${context.pageNumber} من ${context.pagesCount}',
              style: const pw.TextStyle(
                fontSize: 9,
                color: PdfColors.blueGrey700,
              ),
            ),
          ],
        ),
        build: (_) => [
          pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.blueGrey50,
              borderRadius: pw.BorderRadius.circular(8),
              border: pw.Border.all(color: PdfColors.blueGrey200),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                pw.Text(
                  'المدة: ${program.days.length} أيام',
                  style: pw.TextStyle(fontSize: 11, color: navy),
                ),
                pw.Text(
                  'عدد الوحدات: ${program.lessonCount}',
                  style: pw.TextStyle(fontSize: 11, color: teal),
                ),
                pw.Text(
                  'إجمالي الساعات: ${(program.totalMinutes / 60).toStringAsFixed(1)} ساعة',
                  style: pw.TextStyle(fontSize: 11, color: navy),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 10),
          for (var day = 0; day < program.days.length; day++) ...[
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 7,
              ),
              margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
              decoration: pw.BoxDecoration(
                color: teal,
                borderRadius: pw.BorderRadius.circular(6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'اليوم ${day + 1} (${date.format(program.dateFor(day))})',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 11,
                    ),
                  ),
                  pw.Text(
                    '${program.days[day].length} دروس | ${program.days[day].fold(0, (sum, row) => sum + row.minutes)} دقيقة',
                    style: const pw.TextStyle(
                      color: PdfColors.white,
                      fontSize: 10,
                    ),
                  ),
                ],
              ),
            ),
            if (program.days[day].isEmpty)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                color: PdfColors.grey100,
                child: pw.Text(
                  'يوم مخصص للمراجعة الشاملة والتقييم النظري والعملي.',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
            for (var index = 0; index < program.days[day].length; index++)
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: index.isEven ? PdfColors.white : PdfColors.blueGrey50,
                  border: const pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.blueGrey100),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            '${index + 1}. ${program.days[day][index].title}',
                            style: pw.TextStyle(fontSize: 11, color: navy),
                          ),
                        ),
                        pw.Text(
                          'المستوى ${program.days[day][index].level} • ${program.days[day][index].minutes} د',
                          style: pw.TextStyle(fontSize: 9, color: teal),
                        ),
                      ],
                    ),
                    if (program.days[day][index].steps.isNotEmpty)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(top: 3, right: 12),
                        child: pw.Text(
                          '• المحاور: ${program.days[day][index].steps.join(' | ')}',
                          style: const pw.TextStyle(
                            fontSize: 9,
                            color: PdfColors.blueGrey700,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
    return document.save();
  }

  static Future<void> print(
    CivilTrainingProgram program, {
    bool download = false,
  }) async {
    final bytes = await build(program);
    if (download) {
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'training-program-a4.pdf',
      );
    } else {
      await Printing.layoutPdf(
        name: 'training-program-a4',
        format: PdfPageFormat.a4,
        onLayout: (_) async => bytes,
      );
    }
  }
}
