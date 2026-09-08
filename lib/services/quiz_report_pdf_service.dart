import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class QuizReportPdfService {
  static Future<void> generateAndPrintStrategicReport({
    required List<Map<String, dynamic>> filteredResults,
    required bool includeStats,
    required int avgScore,
    required int passRate,
  }) async {
    final pdf = pw.Document();
    final font = await PdfGoogleFonts.cairoRegular();
    final boldFont = await PdfGoogleFonts.cairoBold();
    final emojiFont = await PdfGoogleFonts.notoColorEmoji();

    pdf.addPage(
      pw.MultiPage(
        theme: pw.ThemeData.withFont(
          base: font,
          bold: boldFont,
          fontFallback: [emojiFont],
        ),
        textDirection: pw.TextDirection.rtl,
        margin: const pw.EdgeInsets.all(30),
        build: (pw.Context context) {
          return [
            // الترويسة الرسمية
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'أكاديمية الدرون المتقدمة',
                        style: pw.TextStyle(
                          fontSize: 22,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromInt(0xFF0F172A),
                        ),
                      ),
                      pw.Text(
                        'السجل الاستراتيجي لنتائج المتدربين',
                        style: const pw.TextStyle(
                          fontSize: 14,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ],
                  ),
                  pw.Text(
                    'تاريخ الإصدار:\n${DateFormat('yyyy/MM/dd').format(DateTime.now())}',
                    textAlign: pw.TextAlign.left,
                    style: const pw.TextStyle(
                      fontSize: 10,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // لوحة الإحصائيات العامة
            if (includeStats) ...[
              pw.Container(
                padding: const pw.EdgeInsets.all(15),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFF1F5F9),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(10),
                  ),
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                  children: [
                    _buildPdfStatBox(
                      'إجمالي السجلات',
                      '${filteredResults.length}',
                      PdfColors.blue800,
                    ),
                    _buildPdfStatBox(
                      'متوسط الدرجات',
                      '$avgScore%',
                      PdfColors.orange800,
                    ),
                    _buildPdfStatBox(
                      'نسبة الاجتياز',
                      '$passRate%',
                      passRate >= 50 ? PdfColors.green800 : PdfColors.red800,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),
            ],

            // جدول مصفوفة النتائج
            pw.TableHelper.fromTextArray(
              context: context,
              border: pw.TableBorder.all(
                color: PdfColors.grey300,
                width: 0.5,
              ),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.white,
              ),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFF1E293B),
              ),
              cellAlignment: pw.Alignment.center,
              cellStyle: const pw.TextStyle(fontSize: 11),
              oddRowDecoration: const pw.BoxDecoration(
                color: PdfColor.fromInt(0xFFF8FAFC),
              ),
              headers: [
                'م',
                'الاسم',
                'المهمة/الاختبار',
                'النتيجة',
                'النسبة',
                'التقييم',
              ],
              data: List<List<String>>.generate(filteredResults.length, (
                index,
              ) {
                final r = filteredResults[index];
                int score = (r['earnedScore'] as num?)?.toInt() ?? 0;
                int total = (r['totalScore'] as num?)?.toInt() ?? 100;
                int percent = total > 0 ? ((score / total) * 100).toInt() : 0;
                String status = percent >= 50 ? '✅ مجتاز' : '❌ إعادة';

                return [
                  '${index + 1}',
                  r['traineeName'] ?? 'مجهول',
                  r['quizTitle'] ?? 'غير معروف',
                  '$score / $total',
                  '$percent%',
                  status,
                ];
              }),
            ),

            pw.SizedBox(height: 40),
            // تذييل التوقيعات والاعتماد
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'اعتماد الإدارة العليا:',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
                pw.Text('توقيع المدرب المختص: .........................'),
              ],
            ),
          ];
        },
      ),
    );

    // فتح واجهة الطباعة والمشاركة المباشرة
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdf.save(),
      name: 'Strategic_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  static pw.Widget _buildPdfStatBox(String title, String value, PdfColor color) {
    return pw.Column(
      children: [
        pw.Text(
          title,
          style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 4),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }
}