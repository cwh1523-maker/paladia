import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';

class SlideDeckPptxExportService {
  const SlideDeckPptxExportService();

  Uint8List buildPresentation({
    required SlideDeckModel deck,
    required List<SlideDeckSlideModel> slides,
    required bool includeEvidence,
  }) {
    final activeSlides = slides.where((slide) => !slide.isDeleted).toList();
    final archive = Archive();

    void addText(String path, String content) {
      final bytes = utf8.encode(content);
      archive.addFile(ArchiveFile(path, bytes.length, bytes));
    }

    addText('[Content_Types].xml', _contentTypes(activeSlides.length));
    addText('_rels/.rels', _rootRels());
    addText('docProps/app.xml', _appProps(activeSlides.length));
    addText('docProps/core.xml', _coreProps(deck.title));
    addText('ppt/presentation.xml', _presentation(activeSlides.length));
    addText(
      'ppt/_rels/presentation.xml.rels',
      _presentationRels(activeSlides.length),
    );
    addText('ppt/theme/theme1.xml', _theme());
    addText('ppt/slideMasters/slideMaster1.xml', _slideMaster());
    addText('ppt/slideMasters/_rels/slideMaster1.xml.rels', _slideMasterRels());
    addText('ppt/slideLayouts/slideLayout1.xml', _slideLayout());
    addText('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _slideLayoutRels());

    for (var i = 0; i < activeSlides.length; i++) {
      addText(
        'ppt/slides/slide${i + 1}.xml',
        _slideXml(
          slide: activeSlides[i],
          index: i + 1,
          total: activeSlides.length,
          style: deck.style,
          includeEvidence: includeEvidence,
        ),
      );
      addText('ppt/slides/_rels/slide${i + 1}.xml.rels', _slideRels());
    }

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  String suggestedFileName(String title) {
    final slug = title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return '${slug.isEmpty ? 'nexus-revision-deck' : slug}.pptx';
  }

  String _contentTypes(int slideCount) {
    final slideOverrides = StringBuffer();
    for (var i = 1; i <= slideCount; i++) {
      slideOverrides.write(
        '<Override PartName="/ppt/slides/slide$i.xml" '
        'ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
<Default Extension="xml" ContentType="application/xml"/>
<Override PartName="/docProps/app.xml" ContentType="application/vnd.openxmlformats-officedocument.extended-properties+xml"/>
<Override PartName="/docProps/core.xml" ContentType="application/vnd.openxmlformats-package.core-properties+xml"/>
<Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
<Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>
<Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/>
<Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/>
$slideOverrides
</Types>''';
  }

  String _rootRels() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/package/2006/relationships/metadata/core-properties" Target="docProps/core.xml"/>
<Relationship Id="rId3" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/extended-properties" Target="docProps/app.xml"/>
</Relationships>''';
  }

  String _appProps(int slideCount) {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Properties xmlns="http://schemas.openxmlformats.org/officeDocument/2006/extended-properties" xmlns:vt="http://schemas.openxmlformats.org/officeDocument/2006/docPropsVTypes">
<Application>Paladia</Application>
<PresentationFormat>Widescreen</PresentationFormat>
<Slides>$slideCount</Slides>
</Properties>''';
  }

  String _coreProps(String title) {
    final safeTitle = _xml(
      title.trim().isEmpty ? 'Paladia Revision Deck' : title.trim(),
    );
    final now = DateTime.now().toUtc().toIso8601String();
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<cp:coreProperties xmlns:cp="http://schemas.openxmlformats.org/package/2006/metadata/core-properties" xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:dcterms="http://purl.org/dc/terms/" xmlns:dcmitype="http://purl.org/dc/dcmitype/" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance">
<dc:title>$safeTitle</dc:title>
<dc:creator>Paladia</dc:creator>
<cp:lastModifiedBy>Paladia</cp:lastModifiedBy>
<dcterms:created xsi:type="dcterms:W3CDTF">$now</dcterms:created>
<dcterms:modified xsi:type="dcterms:W3CDTF">$now</dcterms:modified>
</cp:coreProperties>''';
  }

  String _presentation(int slideCount) {
    final slideIds = StringBuffer();
    for (var i = 1; i <= slideCount; i++) {
      slideIds.write('<p:sldId id="${255 + i}" r:id="rId${i + 1}"/>');
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst>
<p:sldIdLst>$slideIds</p:sldIdLst>
<p:sldSz cx="12192000" cy="6858000" type="wide"/>
<p:notesSz cx="6858000" cy="9144000"/>
<p:defaultTextStyle/>
</p:presentation>''';
  }

  String _presentationRels(int slideCount) {
    final rels = StringBuffer(
      '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>'
      '<Relationship Id="rId${slideCount + 2}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>',
    );
    for (var i = 1; i <= slideCount; i++) {
      rels.write(
        '<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide$i.xml"/>',
      );
    }
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels</Relationships>''';
  }

  String _slideMaster() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>
<p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst>
<p:txStyles><p:titleStyle/><p:bodyStyle/><p:otherStyle/></p:txStyles>
</p:sldMaster>''';
  }

  String _slideMasterRels() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/>
</Relationships>''';
  }

  String _slideLayout() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank" preserve="1">
<p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr></p:spTree></p:cSld>
</p:sldLayout>''';
  }

  String _slideLayoutRels() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/>
</Relationships>''';
  }

  String _slideRels() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/>
</Relationships>''';
  }

  String _slideXml({
    required SlideDeckSlideModel slide,
    required int index,
    required int total,
    required String style,
    required bool includeEvidence,
  }) {
    final palette = _ExportPalette.fromStyle(style);
    final hasEvidence = includeEvidence && slide.evidenceSnippets.isNotEmpty;
    final bulletWidth = hasEvidence ? 6150000 : 9800000;
    final shapes = StringBuffer()
      ..write(_background(palette.background))
      ..write(
        _rect(
          id: 2,
          name: 'Accent bar',
          x: 520000,
          y: 520000,
          w: 120000,
          h: 5818000,
          fill: palette.accent,
          line: palette.accent,
        ),
      )
      ..write(
        _textBox(
          id: 3,
          name: 'Title',
          x: 820000,
          y: 520000,
          w: 9700000,
          h: 800000,
          text: slide.title.toUpperCase(),
          fontSize: 30,
          bold: true,
          color: palette.textPrimary,
        ),
      )
      ..write(
        _textBox(
          id: 4,
          name: 'Slide number',
          x: 11200000,
          y: 520000,
          w: 480000,
          h: 260000,
          text: '$index / $total',
          fontSize: 10,
          bold: true,
          color: palette.textSecondary,
        ),
      )
      ..write(
        _textBox(
          id: 5,
          name: 'Learning goal',
          x: 820000,
          y: 1280000,
          w: 9800000,
          h: 420000,
          text: slide.learningGoal,
          fontSize: 13,
          bold: true,
          color: palette.textSecondary,
        ),
      )
      ..write(
        _textBox(
          id: 6,
          name: 'Bullets',
          x: 820000,
          y: 1850000,
          w: bulletWidth,
          h: 2650000,
          paragraphs: slide.bullets.take(4).map((b) => '• $b').toList(),
          fontSize: 16,
          bold: true,
          color: palette.textPrimary,
          lineSpacing: 1.18,
        ),
      );

    final notes = slide.studyNotes?.trim();
    final hook = slide.memoryHook?.trim();
    final footerText = [
      if (hook != null && hook.isNotEmpty) 'Memory hook: $hook',
      if (notes != null && notes.isNotEmpty) 'Study notes: $notes',
    ].join('\n');
    if (footerText.isNotEmpty) {
      shapes
        ..write(
          _rect(
            id: 7,
            name: 'Study notes panel',
            x: 820000,
            y: 4860000,
            w: hasEvidence ? 6150000 : 10000000,
            h: 900000,
            fill: palette.callout,
            line: palette.calloutLine,
          ),
        )
        ..write(
          _textBox(
            id: 8,
            name: 'Study notes text',
            x: 1010000,
            y: 5020000,
            w: hasEvidence ? 5770000 : 9620000,
            h: 580000,
            text: footerText,
            fontSize: 12,
            color: palette.textSecondary,
          ),
        );
    }

    if (hasEvidence) {
      final evidenceText = slide.evidenceSnippets
          .take(2)
          .map((snippet) => '• ${snippet.text} (${snippet.source})')
          .join('\n');
      shapes
        ..write(
          _rect(
            id: 9,
            name: 'Evidence panel',
            x: 7350000,
            y: 1860000,
            w: 3700000,
            h: 3900000,
            fill: palette.evidence,
            line: palette.calloutLine,
          ),
        )
        ..write(
          _textBox(
            id: 10,
            name: 'Evidence heading',
            x: 7600000,
            y: 2070000,
            w: 3200000,
            h: 300000,
            text: 'Source evidence',
            fontSize: 14,
            bold: true,
            color: palette.textPrimary,
          ),
        )
        ..write(
          _textBox(
            id: 11,
            name: 'Evidence text',
            x: 7600000,
            y: 2500000,
            w: 3200000,
            h: 2850000,
            text: evidenceText,
            fontSize: 11,
            color: palette.textSecondary,
            lineSpacing: 1.18,
          ),
        );
    }

    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main">
<p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="0" cy="0"/><a:chOff x="0" y="0"/><a:chExt cx="0" cy="0"/></a:xfrm></p:grpSpPr>$shapes</p:spTree></p:cSld>
<p:clrMapOvr><a:masterClrMapping/></p:clrMapOvr>
</p:sld>''';
  }

  String _background(String fill) {
    return _rect(
      id: 100,
      name: 'Background',
      x: 0,
      y: 0,
      w: 12192000,
      h: 6858000,
      fill: fill,
      line: fill,
    );
  }

  String _rect({
    required int id,
    required String name,
    required int x,
    required int y,
    required int w,
    required int h,
    required String fill,
    required String line,
  }) {
    return '''<p:sp><p:nvSpPr><p:cNvPr id="$id" name="${_xml(name)}"/><p:cNvSpPr/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:solidFill><a:srgbClr val="$fill"/></a:solidFill><a:ln><a:solidFill><a:srgbClr val="$line"/></a:solidFill></a:ln></p:spPr><p:txBody><a:bodyPr/><a:lstStyle/><a:p/></p:txBody></p:sp>''';
  }

  String _textBox({
    required int id,
    required String name,
    required int x,
    required int y,
    required int w,
    required int h,
    String? text,
    List<String>? paragraphs,
    required int fontSize,
    bool bold = false,
    required String color,
    double lineSpacing = 1.0,
  }) {
    final textParagraphs = paragraphs ?? _splitParagraphs(text ?? '');
    final paraXml = textParagraphs.isEmpty
        ? '<a:p/>'
        : textParagraphs.map((paragraph) {
            final safe = _xml(paragraph);
            final sz = fontSize * 100;
            final b = bold ? ' b="1"' : '';
            final lnSpc = (lineSpacing * 100000).round();
            return '<a:p><a:pPr><a:lnSpc><a:spcPct val="$lnSpc"/></a:lnSpc></a:pPr><a:r><a:rPr lang="en-US" sz="$sz"$b><a:solidFill><a:srgbClr val="$color"/></a:solidFill><a:latin typeface="Aptos"/></a:rPr><a:t>$safe</a:t></a:r><a:endParaRPr lang="en-US" sz="$sz"/></a:p>';
          }).join();
    return '''<p:sp><p:nvSpPr><p:cNvPr id="$id" name="${_xml(name)}"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom><a:noFill/><a:ln><a:noFill/></a:ln></p:spPr><p:txBody><a:bodyPr wrap="square" lIns="0" tIns="0" rIns="0" bIns="0"/><a:lstStyle/>$paraXml</p:txBody></p:sp>''';
  }

  List<String> _splitParagraphs(String text) {
    return text
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();
  }

  String _theme() {
    return '''<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Paladia">
<a:themeElements><a:clrScheme name="Paladia"><a:dk1><a:srgbClr val="111827"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="475569"/></a:dk2><a:lt2><a:srgbClr val="F8FAFC"/></a:lt2><a:accent1><a:srgbClr val="2F7193"/></a:accent1><a:accent2><a:srgbClr val="B45309"/></a:accent2><a:accent3><a:srgbClr val="7C5E4B"/></a:accent3><a:accent4><a:srgbClr val="A21CAF"/></a:accent4><a:accent5><a:srgbClr val="0F766E"/></a:accent5><a:accent6><a:srgbClr val="4F46E5"/></a:accent6><a:hlink><a:srgbClr val="2563EB"/></a:hlink><a:folHlink><a:srgbClr val="7C3AED"/></a:folHlink></a:clrScheme><a:fontScheme name="Paladia"><a:majorFont><a:latin typeface="Aptos Display"/></a:majorFont><a:minorFont><a:latin typeface="Aptos"/></a:minorFont></a:fontScheme><a:fmtScheme name="Paladia"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="6350"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements>
</a:theme>''';
  }

  String _xml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}

class _ExportPalette {
  const _ExportPalette({
    required this.background,
    required this.accent,
    required this.textPrimary,
    required this.textSecondary,
    required this.callout,
    required this.calloutLine,
    required this.evidence,
  });

  final String background;
  final String accent;
  final String textPrimary;
  final String textSecondary;
  final String callout;
  final String calloutLine;
  final String evidence;

  factory _ExportPalette.fromStyle(String style) {
    switch (style) {
      case 'dark_minimalist':
        return const _ExportPalette(
          background: '111821',
          accent: 'C026D3',
          textPrimary: 'F8FAFC',
          textSecondary: 'CBD5E1',
          callout: '1F2937',
          calloutLine: '334155',
          evidence: '172033',
        );
      case 'neutral_simple':
        return const _ExportPalette(
          background: 'F4F1EA',
          accent: '7C5E4B',
          textPrimary: '1D1B18',
          textSecondary: '5E554B',
          callout: 'E8E0D3',
          calloutLine: 'D8CFBE',
          evidence: 'EEE7DC',
        );
      case 'clean_light':
      default:
        return const _ExportPalette(
          background: 'F8FAFC',
          accent: '2F7193',
          textPrimary: '111827',
          textSecondary: '536172',
          callout: 'EAF2F7',
          calloutLine: 'D8E2EA',
          evidence: 'EEF6FA',
        );
    }
  }
}
