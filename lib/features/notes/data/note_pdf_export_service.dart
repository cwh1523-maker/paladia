import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class NotePdfExportService {
  const NotePdfExportService();

  Future<void> exportNote({
    required String title,
    required String content,
    void Function(String message)? onProgress,
  }) async {
    onProgress?.call('Loading export fonts...');
    final text = content.trim().isEmpty
        ? 'No note content yet.'
        : content.trim();
    final displayTitle = title.trim().isEmpty
        ? 'Untitled Notebook'
        : title.trim();
    final fonts = await _loadFonts();

    final document = pw.Document(
      title: displayTitle,
      author: 'Paladia',
      subject: 'Study note export',
    );

    onProgress?.call('Building the PDF pages...');
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(36, 42, 36, 42),
        build: (context) => [
          pw.Text(
            displayTitle,
            style: pw.TextStyle(
              font: fonts.bold,
              fontSize: 22,
              fontFallback: fonts.fallbacks,
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromInt(0xFFEDE7FF),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Text(
              'Exported from Paladia note workspace',
              style: pw.TextStyle(
                font: fonts.base,
                fontSize: 10,
                color: PdfColor.fromInt(0xFF4D3E7B),
                fontFallback: fonts.fallbacks,
              ),
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            text,
            style: pw.TextStyle(
              font: fonts.base,
              fontSize: 12.5,
              lineSpacing: 4,
              fontFallback: fonts.fallbacks,
            ),
          ),
        ],
        footer: (context) => pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.Text(
            'Page ${context.pageNumber}',
            style: pw.TextStyle(
              font: fonts.base,
              fontSize: 10,
              color: PdfColors.grey700,
              fontFallback: fonts.fallbacks,
            ),
          ),
        ),
      ),
    );

    final bytes = await document.save();
    onProgress?.call('Opening the system export dialog...');
    await Printing.layoutPdf(
      name: '${_slugify(displayTitle)}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  Future<_NotePdfFonts> _loadFonts() async {
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final simplifiedChinese = await PdfGoogleFonts.notoSansSCRegular();
    final traditionalChinese = await PdfGoogleFonts.notoSansTCRegular();
    final japanese = await PdfGoogleFonts.notoSansJPRegular();
    return _NotePdfFonts(
      base: base,
      bold: bold,
      fallbacks: [simplifiedChinese, traditionalChinese, japanese],
    );
  }

  String _slugify(String input) {
    final slug = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'nexus-note' : slug;
  }
}

class _NotePdfFonts {
  const _NotePdfFonts({
    required this.base,
    required this.bold,
    this.fallbacks = const <pw.Font>[],
  });

  final pw.Font base;
  final pw.Font bold;
  final List<pw.Font> fallbacks;
}
