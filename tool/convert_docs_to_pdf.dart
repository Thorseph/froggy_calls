import 'dart:io';

import 'package:markdown/markdown.dart' as md;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Converts every `.md` file inside one or more target staging directories
/// into a styled `.pdf` next to it, then deletes the `.md` copy in staging.
///
/// Usage:
///   `dart run tool/convert_docs_to_pdf.dart <staging_dir> [--keep-md]`
Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      'Usage: dart run tool/convert_docs_to_pdf.dart <staging_dir> [--keep-md]',
    );
    exitCode = 64;
    return;
  }

  final targetDir = Directory(args.first);
  final keepMd = args.contains('--keep-md');

  if (!targetDir.existsSync()) {
    stderr.writeln('Error: Directory does not exist: ${targetDir.path}');
    exitCode = 66;
    return;
  }

  final theme = _loadPdfTheme();
  final mdFiles = targetDir
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where((f) => f.path.toLowerCase().endsWith('.md'))
      .where((f) {
    final rel = _relativeDisplayPath(targetDir.path, f.path);
    // Never mutate Flutter's compiled runtime asset bundle under data/.
    return !rel.startsWith('data/');
  }).toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  if (mdFiles.isEmpty) {
    stdout.writeln('No .md files found under ${targetDir.path}.');
    return;
  }

  for (final mdFile in mdFiles) {
    final raw = mdFile.readAsStringSync();
    final rewritten = _rewriteBundledReferences(raw);
    final relativePath = _relativeDisplayPath(targetDir.path, mdFile.path);
    final pdfPath = '${mdFile.path.substring(0, mdFile.path.length - 3)}.pdf';
    final displayPdfPath =
        '${relativePath.substring(0, relativePath.length - 3)}.pdf';

    final bytes = await _renderMarkdownToPdf(
      rewritten,
      relativePdfPath: displayPdfPath,
      theme: theme,
    );

    final outFile = File(pdfPath);
    outFile.writeAsBytesSync(bytes, flush: true);

    if (!keepMd) {
      mdFile.deleteSync();
    }

    stdout.writeln(
        'Converted $relativePath -> $displayPdfPath (${bytes.length} bytes)');
  }
}

class _PdfTheme {
  _PdfTheme({
    required this.regular,
    required this.bold,
    required this.italic,
    required this.boldItalic,
    required this.mono,
  });

  final pw.Font regular;
  final pw.Font bold;
  final pw.Font italic;
  final pw.Font boldItalic;
  final pw.Font mono;

  pw.ThemeData toThemeData() => pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        italic: italic,
        boldItalic: boldItalic,
      );
}

_PdfTheme _loadPdfTheme() {
  pw.Font? tryTtf(String path) {
    final file = File(path);
    if (!file.existsSync()) return null;
    final data = file.readAsBytesSync().buffer.asByteData();
    return pw.Font.ttf(data);
  }

  final regular =
      tryTtf(r'C:\Windows\Fonts\segoeui.ttf') ?? pw.Font.helvetica();
  final bold =
      tryTtf(r'C:\Windows\Fonts\segoeuib.ttf') ?? pw.Font.helveticaBold();
  final italic =
      tryTtf(r'C:\Windows\Fonts\segoeuii.ttf') ?? pw.Font.helveticaOblique();
  final boldItalic = tryTtf(r'C:\Windows\Fonts\segoeuiz.ttf') ??
      pw.Font.helveticaBoldOblique();
  final mono = tryTtf(r'C:\Windows\Fonts\consola.ttf') ?? pw.Font.courier();

  return _PdfTheme(
    regular: regular,
    bold: bold,
    italic: italic,
    boldItalic: boldItalic,
    mono: mono,
  );
}

/// Updates bundled `.md` references inside release PDFs so users looking at
/// the extracted zip folder see the exact `.pdf` filenames present alongside
/// the executable, without altering any source `.md` files in Git.
String _rewriteBundledReferences(String input) {
  const bundledDocs = <String, String>{
    'docs/user_guide/': 'user_guide/',
    'README.md': 'README.pdf',
    '00_QUICKSTART.md': '00_QUICKSTART.pdf',
    '01_AUDIO_PREP.md': '01_AUDIO_PREP.pdf',
    '02_REVIEWING_CALLS.md': '02_REVIEWING_CALLS.pdf',
    '03_EXPORTING_DATA.md': '03_EXPORTING_DATA.pdf',
    '04_FAQ_AND_BACKUPS.md': '04_FAQ_AND_BACKUPS.pdf',
    '05_MANAGING_SPECIES_CATALOG.md': '05_MANAGING_SPECIES_CATALOG.pdf',
    'ATTRIBUTION.md': 'ATTRIBUTION.pdf',
  };

  var output = input;
  for (final entry in bundledDocs.entries) {
    output = output.replaceAll(entry.key, entry.value);
  }
  return output;
}

String _relativeDisplayPath(String rootDir, String filePath) {
  final normRoot =
      rootDir.replaceAll(r'\', '/').replaceFirst(RegExp(r'/+$'), '');
  final normFile = filePath.replaceAll(r'\', '/');
  if (normFile.startsWith('$normRoot/')) {
    return normFile.substring(normRoot.length + 1);
  }
  return normFile;
}

/// Strips emoji/symbol codepoints unsupported by standard TrueType desktop
/// fonts so headings render cleanly without missing-glyph boxes.
String _sanitizeText(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final isSupplemental = rune > 0xFFFF;
    final isMiscSymbol = (rune >= 0x2600 && rune <= 0x27BF);
    final isVariationOrZwj = rune == 0xFE0E || rune == 0xFE0F || rune == 0x200D;
    if (isSupplemental || isMiscSymbol || isVariationOrZwj) {
      continue;
    }
    buffer.writeCharCode(rune);
  }
  return buffer
      .toString()
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'^\s+'), '');
}

String _sanitizeInline(String raw) {
  final buffer = StringBuffer();
  for (final rune in raw.runes) {
    final isSupplemental = rune > 0xFFFF;
    final isMiscSymbol = (rune >= 0x2600 && rune <= 0x27BF);
    final isVariationOrZwj = rune == 0xFE0E || rune == 0xFE0F || rune == 0x200D;
    if (isSupplemental || isMiscSymbol || isVariationOrZwj) {
      continue;
    }
    buffer.writeCharCode(rune);
  }
  return buffer
      .toString()
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
}

Future<List<int>> _renderMarkdownToPdf(
  String markdownSource, {
  required String relativePdfPath,
  required _PdfTheme theme,
}) async {
  final doc = md.Document(
    extensionSet: md.ExtensionSet.gitHubFlavored,
    encodeHtml: false,
  );
  final lines = markdownSource.replaceAll('\r\n', '\n').split('\n');
  final ast = doc.parseLines(lines);

  final pdf = pw.Document(
    title: 'Froggy Calls - $relativePdfPath',
    author: 'Froggy Calls Contributors',
    theme: theme.toThemeData(),
  );

  final widgets = _renderBlockList(ast, theme: theme);

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.symmetric(horizontal: 50, vertical: 52),
      header: (context) {
        if (context.pageNumber == 1) return pw.SizedBox();
        return pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          padding: const pw.EdgeInsets.only(bottom: 4),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Froggy Calls Documentation',
                style:
                    const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
              ),
              pw.Text(
                relativePdfPath,
                style:
                    const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
              ),
            ],
          ),
        );
      },
      footer: (context) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(
            top: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
          ),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Froggy Calls (Offline-First Amphibian Bioacoustics)',
              style:
                  const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style:
                  const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey600),
            ),
          ],
        ),
      ),
      build: (context) => widgets,
    ),
  );

  return pdf.save();
}

const _accentGreen = PdfColor.fromInt(0xFF15803D);
const _headingInk = PdfColor.fromInt(0xFF0F172A);
const _bodyInk = PdfColor.fromInt(0xFF1E293B);
const _mutedInk = PdfColor.fromInt(0xFF475569);
const _codeBg = PdfColor.fromInt(0xFFF1F5F9);
const _codeBorder = PdfColor.fromInt(0xFFCBD5E1);
const _quoteBg = PdfColor.fromInt(0xFFF0FDF4);
const _tableHeaderBg = PdfColor.fromInt(0xFFE2E8F0);
const _tableAltRowBg = PdfColor.fromInt(0xFFF8FAFC);

List<pw.Widget> _renderBlockList(
  List<md.Node> nodes, {
  required _PdfTheme theme,
}) {
  final widgets = <pw.Widget>[];
  for (final node in nodes) {
    if (node is md.Element) {
      final rendered = _renderBlockElement(node, theme: theme);
      if (rendered != null) {
        widgets.add(rendered);
      }
    } else if (node is md.Text) {
      final cleaned = _sanitizeText(node.text).trim();
      if (cleaned.isNotEmpty) {
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 6),
            child: pw.Text(
              cleaned,
              style: const pw.TextStyle(
                  fontSize: 10.5, lineSpacing: 3.5, color: _bodyInk),
            ),
          ),
        );
      }
    }
  }
  return widgets;
}

pw.Widget? _renderBlockElement(
  md.Element el, {
  required _PdfTheme theme,
}) {
  switch (el.tag) {
    case 'h1':
    case 'h2':
    case 'h3':
    case 'h4':
    case 'h5':
    case 'h6':
      return _renderHeading(el, theme: theme);
    case 'p':
      return _renderParagraph(el, theme: theme);
    case 'hr':
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 8),
        child: pw.Divider(color: PdfColors.grey300, thickness: 0.75),
      );
    case 'blockquote':
      return _renderBlockquote(el, theme: theme);
    case 'pre':
      return _renderCodeBlock(el, theme: theme);
    case 'ul':
      return _renderList(el, ordered: false, depth: 0, theme: theme);
    case 'ol':
      return _renderList(el, ordered: true, depth: 0, theme: theme);
    case 'table':
      return _renderTable(el, theme: theme);
    default:
      final children = el.children;
      if (children == null || children.isEmpty) return null;
      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: _renderBlockList(children, theme: theme),
      );
  }
}

pw.Widget _renderHeading(md.Element el, {required _PdfTheme theme}) {
  final level = int.tryParse(el.tag.substring(1)) ?? 2;
  final fontSize = switch (level) {
    1 => 20.0,
    2 => 14.5,
    3 => 12.0,
    _ => 11.0,
  };
  final topPad = level == 1 ? 0.0 : (level == 2 ? 12.0 : 8.0);
  final spans = _buildInlineSpans(
    el.children ?? const [],
    baseStyle: pw.TextStyle(
      font: theme.bold,
      fontSize: fontSize,
      fontWeight: pw.FontWeight.bold,
      color: level == 1 ? _accentGreen : _headingInk,
    ),
    theme: theme,
    trimLeadingWhitespace: true,
  );

  return pw.Container(
    margin: pw.EdgeInsets.only(top: topPad, bottom: level == 1 ? 10 : 6),
    padding: level <= 2 ? const pw.EdgeInsets.only(bottom: 4) : null,
    decoration: level <= 2
        ? pw.BoxDecoration(
            border: pw.Border(
              bottom: pw.BorderSide(
                color: level == 1 ? _accentGreen : PdfColors.grey300,
                width: level == 1 ? 1.5 : 0.75,
              ),
            ),
          )
        : null,
    width: double.infinity,
    child: pw.RichText(text: pw.TextSpan(children: spans)),
  );
}

pw.Widget _renderParagraph(
  md.Element el, {
  required _PdfTheme theme,
  double bottomMargin = 7,
  pw.TextStyle? styleOverride,
}) {
  final baseStyle = styleOverride ??
      const pw.TextStyle(
        fontSize: 10.2,
        lineSpacing: 3.5,
        color: _bodyInk,
      );
  final spans = _buildInlineSpans(
    el.children ?? const [],
    baseStyle: baseStyle,
    theme: theme,
  );
  return pw.Padding(
    padding: pw.EdgeInsets.only(bottom: bottomMargin),
    child: pw.RichText(text: pw.TextSpan(children: spans)),
  );
}

pw.Widget _renderBlockquote(md.Element el, {required _PdfTheme theme}) {
  final inner = <pw.Widget>[];
  for (final child in el.children ?? const <md.Node>[]) {
    if (child is md.Element && child.tag == 'p') {
      inner.add(
        _renderParagraph(
          child,
          theme: theme,
          bottomMargin: 3,
          styleOverride: const pw.TextStyle(
            fontSize: 9.8,
            lineSpacing: 3.0,
            color: _mutedInk,
          ),
        ),
      );
    } else if (child is md.Element) {
      final block = _renderBlockElement(child, theme: theme);
      if (block != null) inner.add(block);
    }
  }

  return pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(top: 4, bottom: 9),
    padding: const pw.EdgeInsets.fromLTRB(12, 8, 12, 6),
    decoration: const pw.BoxDecoration(
      color: _quoteBg,
      border: pw.Border(
        left: pw.BorderSide(color: _accentGreen, width: 3),
      ),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: inner,
    ),
  );
}

pw.Widget _renderCodeBlock(md.Element el, {required _PdfTheme theme}) {
  final rawCode =
      _sanitizeInline(el.textContent).replaceAll(RegExp(r'\n+$'), '');
  return pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(top: 4, bottom: 9),
    padding: const pw.EdgeInsets.all(10),
    decoration: pw.BoxDecoration(
      color: _codeBg,
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
      border: pw.Border.all(color: _codeBorder, width: 0.75),
    ),
    child: pw.Text(
      rawCode,
      style: pw.TextStyle(
        font: theme.mono,
        fontSize: 8.8,
        lineSpacing: 2.5,
        color: _headingInk,
      ),
    ),
  );
}

pw.Widget _renderList(
  md.Element listEl, {
  required bool ordered,
  required int depth,
  required _PdfTheme theme,
}) {
  final items = <pw.Widget>[];
  var index = int.tryParse(listEl.attributes['start'] ?? '1') ?? 1;

  for (final child in listEl.children ?? const <md.Node>[]) {
    if (child is! md.Element || child.tag != 'li') continue;
    final marker = ordered ? '${index++}.' : (depth == 0 ? '•' : '◦');

    final inlineBuffer = <md.Node>[];
    final bodyWidgets = <pw.Widget>[];

    void flushInline() {
      if (inlineBuffer.isEmpty) return;
      final spans = _buildInlineSpans(
        inlineBuffer,
        baseStyle: const pw.TextStyle(
          fontSize: 10.1,
          lineSpacing: 3.2,
          color: _bodyInk,
        ),
        theme: theme,
      );
      bodyWidgets.add(
        pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 3),
          child: pw.RichText(text: pw.TextSpan(children: spans)),
        ),
      );
      inlineBuffer.clear();
    }

    for (final liChild in child.children ?? const <md.Node>[]) {
      if (liChild is md.Element &&
          (liChild.tag == 'ul' || liChild.tag == 'ol')) {
        flushInline();
        bodyWidgets.add(
          _renderList(
            liChild,
            ordered: liChild.tag == 'ol',
            depth: depth + 1,
            theme: theme,
          ),
        );
      } else if (liChild is md.Element && liChild.tag == 'p') {
        flushInline();
        bodyWidgets
            .add(_renderParagraph(liChild, theme: theme, bottomMargin: 3));
      } else {
        inlineBuffer.add(liChild);
      }
    }
    flushInline();

    items.add(
      pw.Padding(
        padding: pw.EdgeInsets.only(left: depth > 0 ? 12 : 4, bottom: 3),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: ordered ? 18 : 12,
              child: pw.Text(
                marker,
                style: pw.TextStyle(
                  font: theme.bold,
                  fontSize: 10.1,
                  color: _accentGreen,
                ),
              ),
            ),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: bodyWidgets,
              ),
            ),
          ],
        ),
      ),
    );
  }

  return pw.Padding(
    padding: pw.EdgeInsets.only(bottom: depth == 0 ? 6 : 2),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: items,
    ),
  );
}

pw.Widget _renderTable(md.Element tableEl, {required _PdfTheme theme}) {
  final headerRows = <List<md.Element>>[];
  final bodyRows = <List<md.Element>>[];

  for (final section in tableEl.children ?? const <md.Node>[]) {
    if (section is! md.Element) continue;
    for (final row in section.children ?? const <md.Node>[]) {
      if (row is! md.Element || row.tag != 'tr') continue;
      final cells = (row.children ?? const <md.Node>[])
          .whereType<md.Element>()
          .where((c) => c.tag == 'th' || c.tag == 'td')
          .toList();
      if (section.tag == 'thead') {
        headerRows.add(cells);
      } else {
        bodyRows.add(cells);
      }
    }
  }

  final colCount = headerRows.isNotEmpty
      ? headerRows.first.length
      : (bodyRows.isNotEmpty ? bodyRows.first.length : 1);
  final fontSize = colCount >= 5 ? 8.3 : 9.2;

  final columnWidths = <int, pw.TableColumnWidth>{};
  if (colCount == 2) {
    columnWidths[0] = const pw.FlexColumnWidth(1.4);
    columnWidths[1] = const pw.FlexColumnWidth(2.6);
  } else if (colCount == 3) {
    columnWidths[0] = const pw.FlexColumnWidth(0.9);
    columnWidths[1] = const pw.FlexColumnWidth(1.6);
    columnWidths[2] = const pw.FlexColumnWidth(3.0);
  } else if (colCount == 6) {
    columnWidths[0] = const pw.FlexColumnWidth(1.5);
    columnWidths[1] = const pw.FlexColumnWidth(1.7);
    columnWidths[2] = const pw.FlexColumnWidth(1.1);
    columnWidths[3] = const pw.FlexColumnWidth(1.4);
    columnWidths[4] = const pw.FlexColumnWidth(0.7);
    columnWidths[5] = const pw.FlexColumnWidth(1.9);
  }

  final rows = <pw.TableRow>[];

  for (final headerCells in headerRows) {
    rows.add(
      pw.TableRow(
        decoration: const pw.BoxDecoration(color: _tableHeaderBg),
        children: headerCells
            .map(
              (cell) => pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.RichText(
                  text: pw.TextSpan(
                    children: _buildInlineSpans(
                      cell.children ?? const [],
                      baseStyle: pw.TextStyle(
                        font: theme.bold,
                        fontSize: fontSize,
                        fontWeight: pw.FontWeight.bold,
                        color: _headingInk,
                      ),
                      theme: theme,
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  for (var i = 0; i < bodyRows.length; i++) {
    final rowCells = bodyRows[i];
    rows.add(
      pw.TableRow(
        decoration:
            i.isOdd ? const pw.BoxDecoration(color: _tableAltRowBg) : null,
        children: rowCells
            .map(
              (cell) => pw.Padding(
                padding: const pw.EdgeInsets.all(6),
                child: pw.RichText(
                  text: pw.TextSpan(
                    children: _buildInlineSpans(
                      cell.children ?? const [],
                      baseStyle: pw.TextStyle(
                        fontSize: fontSize,
                        lineSpacing: 2.0,
                        color: _bodyInk,
                      ),
                      theme: theme,
                    ),
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }

  return pw.Padding(
    padding: const pw.EdgeInsets.only(top: 4, bottom: 10),
    child: pw.Table(
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
      columnWidths: columnWidths.isEmpty ? null : columnWidths,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
      children: rows,
    ),
  );
}

List<pw.InlineSpan> _buildInlineSpans(
  List<md.Node> nodes, {
  required pw.TextStyle baseStyle,
  required _PdfTheme theme,
  bool trimLeadingWhitespace = false,
}) {
  final spans = <pw.InlineSpan>[];
  var trimmedFirst = !trimLeadingWhitespace;

  for (final node in nodes) {
    if (node is md.Text) {
      var text = _sanitizeInline(node.text);
      if (!trimmedFirst) {
        text = text.replaceFirst(RegExp(r'^\s+'), '');
        if (text.isNotEmpty) trimmedFirst = true;
      }
      if (text.isNotEmpty) {
        spans.add(pw.TextSpan(text: text, style: baseStyle));
      }
    } else if (node is md.Element) {
      trimmedFirst = true;
      switch (node.tag) {
        case 'strong':
          spans.addAll(
            _buildInlineSpans(
              node.children ?? const [],
              baseStyle: baseStyle.copyWith(
                font: theme.bold,
                fontWeight: pw.FontWeight.bold,
              ),
              theme: theme,
            ),
          );
          break;
        case 'em':
          spans.addAll(
            _buildInlineSpans(
              node.children ?? const [],
              baseStyle: baseStyle.copyWith(
                font: theme.italic,
                fontStyle: pw.FontStyle.italic,
              ),
              theme: theme,
            ),
          );
          break;
        case 'code':
          final codeText = _sanitizeInline(node.textContent);
          spans.add(
            pw.TextSpan(
              text: codeText,
              style: baseStyle.copyWith(
                font: theme.mono,
                fontSize: (baseStyle.fontSize ?? 10) * 0.9,
                color: _headingInk,
                background: const pw.BoxDecoration(color: _codeBg),
              ),
            ),
          );
          break;
        case 'a':
          final href = node.attributes['href'];
          spans.addAll(
            _buildInlineSpans(
              node.children ?? const [],
              baseStyle: baseStyle.copyWith(
                color: _accentGreen,
                decoration: pw.TextDecoration.underline,
              ),
              theme: theme,
            ),
          );
          if (href != null &&
              href.isNotEmpty &&
              !node.textContent.contains(href)) {
            spans.add(
              pw.TextSpan(
                text: ' ($href)',
                style: baseStyle.copyWith(
                  fontSize: (baseStyle.fontSize ?? 10) * 0.88,
                  color: _mutedInk,
                ),
              ),
            );
          }
          break;
        case 'br':
          spans.add(const pw.TextSpan(text: '\n'));
          break;
        default:
          spans.addAll(
            _buildInlineSpans(
              node.children ?? const [],
              baseStyle: baseStyle,
              theme: theme,
            ),
          );
          break;
      }
    }
  }
  return spans;
}
