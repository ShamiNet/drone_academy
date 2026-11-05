import 'package:flutter/material.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/ai_markdown_text.dart';

/// A reader-facing response: Markdown is rendered, never executed as HTML.
class AiRichResponse extends StatelessWidget {
  const AiRichResponse(this.data, {super.key, this.darkBackground});
  final String data;
  final bool? darkBackground;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = darkBackground ?? theme.brightness == Brightness.dark;
    final ink = dark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B);
    final accent = dark ? const Color(0xFF65D8C4) : const Color(0xFF00695C);
    final muted = dark ? const Color(0xFFBCCCDC) : const Color(0xFF475569);
    final base = TextStyle(
      fontFamily: theme.textTheme.bodyMedium?.fontFamily,
      fontSize: 16,
      height: 1.8,
      color: ink,
    );
    TextStyle heading(double size) => base.copyWith(
      fontSize: size,
      height: 1.5,
      fontWeight: FontWeight.w800,
      color: accent,
    );
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SelectionArea(
        child: MarkdownBody(
          data: AiMarkdownText.normalize(data),
          selectable: false,
          fitContent: false,
          styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
            p: base,
            pPadding: const EdgeInsets.only(bottom: 6),
            h1: heading(26),
            h2: heading(23),
            h3: heading(20),
            h4: heading(18),
            h5: heading(17),
            h6: heading(16),
            h1Padding: const EdgeInsets.only(top: 12, bottom: 12),
            h2Padding: const EdgeInsets.only(top: 12, bottom: 10),
            h3Padding: const EdgeInsets.only(top: 10, bottom: 8),
            strong: base.copyWith(
              fontWeight: FontWeight.w800,
              color: dark ? const Color(0xFFFFD586) : const Color(0xFF805000),
            ),
            em: base.copyWith(fontStyle: FontStyle.italic),
            blockSpacing: 14,
            listIndent: 24,
            listBullet: base.copyWith(color: accent),
            blockquote: base.copyWith(color: muted),
            blockquotePadding: const EdgeInsets.all(14),
            blockquoteDecoration: BoxDecoration(
              color: accent.withValues(alpha: .08),
              borderRadius: BorderRadius.circular(10),
              border: BorderDirectional(
                start: BorderSide(color: accent, width: 3),
              ),
            ),
            code: base.copyWith(
              fontFamily: 'monospace',
              fontSize: 13,
              backgroundColor: accent.withValues(alpha: .08),
            ),
            codeblockPadding: const EdgeInsets.all(14),
            codeblockDecoration: BoxDecoration(
              color: dark ? const Color(0xFF0D1828) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(10),
            ),
            horizontalRuleDecoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: muted.withValues(alpha: .3)),
              ),
            ),
            tableHead: base.copyWith(
              fontWeight: FontWeight.w800,
              color: accent,
            ),
            tableBody: base.copyWith(fontSize: 14),
            tableBorder: TableBorder.all(color: muted.withValues(alpha: .3)),
            tableCellsPadding: const EdgeInsets.all(10),
            a: base.copyWith(
              color: accent,
              decoration: TextDecoration.underline,
            ),
          ),
          // Model-supplied image URLs do not trigger automatic network/file reads.
          imageBuilder: (_, _, alt) => Text(
            alt?.isNotEmpty == true ? alt! : 'صورة مرفقة',
            style: base.copyWith(color: muted),
          ),
          onTapLink: (_, href, _) async {
            final uri = Uri.tryParse(href ?? '');
            if (uri == null ||
                !['https', 'http'].contains(uri.scheme) ||
                uri.host.isEmpty) {
              return;
            }
            try {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            } catch (_) {
              /* A failed external link must not interrupt reading. */
            }
          },
        ),
      ),
    );
  }
}
