import 'package:markdown/markdown.dart' as md;

class AiMarkdownText {
  static String normalize(String source) {
    final text = source.replaceAll('\r\n', '\n').trim();
    final wrapper = RegExp(
      r'^```(?:markdown|md)\s*\n([\s\S]*?)\n```$',
      caseSensitive: false,
    ).firstMatch(text);
    return wrapper?.group(1)?.trim() ?? text;
  }

  static List<md.Node> parse(String source) => md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  ).parseLines(normalize(source).split('\n'));

  static String plain(String source) =>
      parse(source).map(_block).join('\n\n').trim();
  static String _inline(md.Node node) {
    if (node is md.Text) return node.text;
    final element = node as md.Element;
    if (element.tag == 'br') return '\n';
    if (element.tag == 'img') return element.attributes['alt'] ?? 'صورة';
    final text = (element.children ?? []).map(_inline).join();
    if (element.tag == 'a') {
      final href = element.attributes['href'] ?? '';
      return href.isEmpty || text == href ? text : '$text ($href)';
    }
    return text;
  }

  static String _block(md.Node node) {
    if (node is md.Text) return node.text;
    final e = node as md.Element;
    if (e.tag == 'hr') return '────────';
    if (e.tag == 'ul' || e.tag == 'ol') {
      var index = int.tryParse(e.attributes['start'] ?? '') ?? 1;
      return (e.children ?? [])
          .whereType<md.Element>()
          .map((li) {
            final prefix = e.tag == 'ol' ? '${index++}.' : '•';
            return '$prefix ${(li.children ?? []).map((n) => n is md.Element && ['ul', 'ol'].contains(n.tag) ? '\n${_block(n).split('\n').map((line) => '  $line').join('\n')}' : _block(n)).join(' ').trim()}';
          })
          .join('\n');
    }
    if (e.tag == 'blockquote') {
      return '“${(e.children ?? []).map(_block).join('\n')}”';
    }
    if (e.tag == 'table') {
      final rows = <String>[];
      void visit(md.Node n) {
        if (n is md.Element && n.tag == 'tr') {
          rows.add((n.children ?? []).map(_inline).join(' | '));
        } else if (n is md.Element) {
          for (final child in n.children ?? <md.Node>[]) {
            visit(child);
          }
        }
      }

      visit(e);
      return rows.join('\n');
    }
    return _inline(e);
  }
}
