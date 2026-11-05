import 'package:drone_academy/models/ai_query_history.dart';
import 'dart:io';
import 'dart:typed_data';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:drone_academy/widgets/ai_rich_response.dart';
import 'package:drone_academy/utils/ai_markdown_text.dart';
import 'package:drone_academy/services/ai_report_pdf_service.dart';

void main() {
  test('history request modes use reader-facing Arabic names', () {
    String label(String mode) => AiQueryHistory(
      id: 'q',
      question: 'Q',
      answer: 'A',
      mode: mode,
      scope: {},
      timestamp: DateTime(2026),
      userName: 'Owner',
    ).getModeLabel();
    expect(label('add_quiz'), 'مسودة اختبار');
    expect(label('edit_training_steps'), 'اقتراح تعديل خطوات');
    expect(label('grade'), 'اقتراح تصحيح');
    expect(label('unknown_internal_code'), 'استعلام');
  });

  test(
    'plain copy removes formatting but preserves content, lists, links and literal code',
    () {
      const source =
          '### عنوان\n\n**مهم** و*تأكيد*\n\n> اقتباس\n\n1. أول\n2. ثان\n\n- بند\n\n[المصدر](https://example.com)\n\n```text\n### literal **code**\n```';
      final text = AiMarkdownText.plain(source);
      expect(text, contains('عنوان'));
      expect(text, contains('مهم وتأكيد'));
      expect(text, contains('“اقتباس”'));
      expect(text, contains('1. أول'));
      expect(text, contains('• بند'));
      expect(text, contains('المصدر (https://example.com)'));
      expect(text, contains('### literal **code**'));
      expect(text, isNot(contains('### عنوان')));
      expect(text, isNot(contains('**مهم**')));
    },
  );
  test(
    'markdown envelope and table preview become readable without destroying nested lists',
    () {
      const source =
          '```markdown\n## Report\n\n| Name | Value |\n| --- | --- |\n| A | **2** |\n\n- Parent\n  - Child\n```';
      final text = AiMarkdownText.plain(source);
      expect(text, contains('Name | Value'));
      expect(text, contains('A | 2'));
      expect(text, contains('• Child'));
      expect(text, isNot(contains('```')));
    },
  );
  testWidgets(
    'headings and bold render as styled rich text rather than raw markup',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: SingleChildScrollView(
              child: AiRichResponse(
                '### عنوان واضح\n\nهذا **نص مهم**.\n\n> ملاحظة\n\n- عنصر',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('عنوان واضح', findRichText: true), findsOneWidget);
      expect(find.textContaining('نص مهم', findRichText: true), findsOneWidget);
      expect(
        find.textContaining('### عنوان', findRichText: true),
        findsNothing,
      );
      final title = tester.widget<RichText>(
        find.text('عنوان واضح', findRichText: true),
      );
      TextStyle? headingStyle;
      void visit(InlineSpan span, TextStyle parent) {
        final style = parent.merge(span.style);
        if (span is TextSpan) {
          if (span.text?.contains('عنوان واضح') == true) headingStyle = style;
          for (final child in span.children ?? <InlineSpan>[]) {
            visit(child, style);
          }
        }
      }

      visit(title.text, const TextStyle());
      expect(headingStyle?.fontSize, 20);
      expect(headingStyle?.fontWeight, FontWeight.w800);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'compact RTL large text supports wide tables and long code without overflow',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 640),
              textScaler: TextScaler.linear(2),
            ),
            child: Scaffold(
              body: SingleChildScrollView(
                child: AiRichResponse(
                  '## تقرير\n\n> اقتباس\n\n| One | Two | Three | Four | Five |\n| --- | --- | --- | --- | --- |\n| Long content | Value | Result | 123 | 456 |\n\n```dart\n${'long_value_' * 30}\n```',
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('model image markup cannot trigger image loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AiRichResponse(
            '![وصف الصورة](https://example.invalid/image.png)',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsNothing);
    expect(find.text('وصف الصورة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test(
    'styled long PDF answer paginates and exports as a valid document',
    () async {
      final doc = pw.Document();
      final font = pw.Font.ttf(
        ByteData.sublistView(
          File('assets/fonts/Roboto-Regular.ttf').readAsBytesSync(),
        ),
      );
      final answer =
          '# Report\n\n**Important** summary.\n\n> Quotation\n\n1. First\n2. Second\n\n| A | B |\n| --- | --- |\n| 1 | 2 |\n\n${List.filled(80, '### Section\n\nThis is a longer readable paragraph with **bold emphasis** and enough words to exercise multiple PDF pages.').join('\n\n')}';
      doc.addPage(
        pw.MultiPage(
          maxPages: 40,
          theme: pw.ThemeData.withFont(base: font, bold: font),
          build: (_) => AiReportPdfService.buildAnswerBlocks(answer),
        ),
      );
      final bytes = await doc.save();
      expect(ascii.decode(bytes.take(5).toList()), '%PDF-');
      expect(bytes.length, greaterThan(1000));
    },
  );
}
