import 'package:markdown/markdown.dart' as md;
import '../utils/ai_markdown_text.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class AiReportPdfService {
  static List<pw.Widget> buildAnswerBlocks(String answer) {
    final result = <pw.Widget>[];
    List<pw.InlineSpan> spans(List<md.Node> nodes) =>
        nodes.map<pw.InlineSpan>((node) {
          if (node is md.Text) return pw.TextSpan(text: node.text);
          final e = node as md.Element;
          if (e.tag == 'br') return const pw.TextSpan(text: '\n');
          if (e.tag == 'img') {
            return pw.TextSpan(text: e.attributes['alt'] ?? 'صورة');
          }
          return pw.TextSpan(
            children: spans(e.children ?? []),
            style: pw.TextStyle(
              fontWeight: e.tag == 'strong' ? pw.FontWeight.bold : null,
              color: e.tag == 'strong'
                  ? PdfColors.brown800
                  : e.tag == 'a'
                  ? PdfColors.teal800
                  : null,
              decoration: e.tag == 'del'
                  ? pw.TextDecoration.lineThrough
                  : e.tag == 'em'
                  ? pw.TextDecoration.underline
                  : null,
            ),
          );
        }).toList();
    void paragraph(
      List<md.Node> nodes, {
      String prefix = '',
      double size = 13,
      bool heading = false,
      bool quote = false,
    }) {
      result.add(
        pw.RichText(
          text: pw.TextSpan(
            children: [
              if (prefix.isNotEmpty) pw.TextSpan(text: prefix),
              ...spans(nodes),
            ],
            style: pw.TextStyle(
              fontSize: size,
              lineSpacing: 4,
              fontWeight: heading ? pw.FontWeight.bold : pw.FontWeight.normal,
              color: heading
                  ? PdfColors.teal800
                  : quote
                  ? PdfColors.blueGrey700
                  : PdfColors.grey900,
            ),
          ),
        ),
      );
      result.add(pw.SizedBox(height: heading ? 10 : 7));
    }

    void visit(md.Node node, {int depth = 0}) {
      if (node is md.Text) {
        if (node.text.trim().isNotEmpty) paragraph([node]);
        return;
      }
      final e = node as md.Element;
      final children = e.children ?? <md.Node>[];
      if (RegExp(r'^h[1-6]$').hasMatch(e.tag)) {
        result.add(pw.SizedBox(height: 8));
        paragraph(
          children,
          heading: true,
          size: 23 - int.parse(e.tag.substring(1)) * 1.5,
        );
      } else if (e.tag == 'ul' || e.tag == 'ol') {
        var index = int.tryParse(e.attributes['start'] ?? '') ?? 1;
        for (final li in children.whereType<md.Element>()) {
          final inline = (li.children ?? [])
              .where((n) => n is! md.Element || !['ul', 'ol'].contains(n.tag))
              .toList();
          paragraph(
            inline,
            prefix: '${'  ' * depth}${e.tag == 'ol' ? '${index++}.' : '•'} ',
          );
          for (final child in li.children ?? <md.Node>[]) {
            if (child is md.Element && ['ul', 'ol'].contains(child.tag)) {
              visit(child, depth: depth + 1);
            }
          }
        }
      } else if (e.tag == 'blockquote') {
        for (final child in children) {
          if (child is md.Element && child.tag == 'p') {
            paragraph(child.children ?? [], prefix: '“ ', quote: true);
          } else {
            visit(child);
          }
        }
      } else if (e.tag == 'hr') {
        result.add(pw.Divider(color: PdfColors.grey300));
      } else if (e.tag == 'table') {
        final rows = <List<String>>[];
        void collect(md.Node n) {
          if (n is md.Element && n.tag == 'tr') {
            rows.add((n.children ?? []).map((c) => c.textContent).toList());
          } else if (n is md.Element) {
            for (final c in n.children ?? <md.Node>[]) {
              collect(c);
            }
          }
        }

        collect(e);
        if (rows.isNotEmpty) {
          result.add(
            pw.TableHelper.fromTextArray(
              headers: rows.first,
              data: rows.skip(1).toList(),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.teal50),
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.teal800,
                fontSize: 11,
              ),
              cellStyle: const pw.TextStyle(fontSize: 11),
              cellAlignment: pw.Alignment.centerRight,
              border: pw.TableBorder.all(color: PdfColors.grey300),
              cellPadding: const pw.EdgeInsets.all(6),
            ),
          );
        }
        result.add(pw.SizedBox(height: 10));
      } else {
        paragraph(children, size: e.tag == 'pre' ? 11 : 13);
      }
    }

    for (final node in AiMarkdownText.parse(answer)) {
      visit(node);
    }
    return result;
  }

  static Future<void> exportQueryToPdf({
    required String question,
    required String answer,
  }) async {
    final arabicFont = await PdfGoogleFonts.cairoRegular();
    final arabicBoldFont = await PdfGoogleFonts.cairoBold();
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: arabicFont, bold: arabicBoldFont),
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'تقرير الذكاء الاصطناعي',
                  style: pw.TextStyle(
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'Drone Academy',
                  style: const pw.TextStyle(
                    fontSize: 14,
                    color: PdfColors.grey,
                  ),
                ),
                pw.Divider(thickness: 2),
              ],
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Text(
            'السؤال:',
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blue800,
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Text(question, style: const pw.TextStyle(fontSize: 14)),
          pw.SizedBox(height: 20),
          pw.Text(
            'الإجابة:',
            style: pw.TextStyle(
              fontSize: 16,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.teal800,
            ),
          ),
          pw.SizedBox(height: 10),
          ...buildAnswerBlocks(answer),
          pw.SizedBox(height: 30),
          pw.Text(
            'تاريخ التوليد: ${DateFormat('yyyy/MM/dd HH:mm').format(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey),
          ),
        ],
      ),
    );

    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'AI_Report_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }
}
