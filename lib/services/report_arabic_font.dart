import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

// Cairo stores isolated letters at their base code points. The PDF
// shaper uses presentation forms, and the parser aliases FEEF to Yeh.
class ReportArabicFont extends pw.TtfFont {
  ReportArabicFont(super.data);

  @override
  PdfFont buildFont(PdfDocument pdfDocument) {
    final font = PdfTtfFont(pdfDocument, data);
    final glyphs = font.font.charToGlyphIndexMap;
    const isolatedForms = {0xFEEF: 0x0649, 0xFEF1: 0x064A, 0xFBFC: 0x06CC};
    for (final entry in isolatedForms.entries) {
      final glyph = glyphs[entry.value];
      if (glyph != null) {
        if (entry.key == 0xFEEF) {
          glyphs[entry.key] = glyph;
        } else {
          glyphs.putIfAbsent(entry.key, () => glyph);
        }
      }
    }
    return font;
  }
}
