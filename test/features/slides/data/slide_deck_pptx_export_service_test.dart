import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/slides/data/slide_deck_model.dart';
import 'package:nexus/features/slides/data/slide_deck_pptx_export_service.dart';

void main() {
  test('buildPresentation creates editable pptx package with evidence', () {
    final service = const SlideDeckPptxExportService();
    final bytes = service.buildPresentation(
      deck: _deck(),
      slides: [_slide()],
      includeEvidence: true,
    );

    expect(bytes.take(2), [0x50, 0x4B]);
    final archive = ZipDecoder().decodeBytes(bytes);
    expect(archive.findFile('ppt/presentation.xml'), isNotNull);
    final slideFile = archive.findFile('ppt/slides/slide1.xml');
    expect(slideFile, isNotNull);

    final slideXml = String.fromCharCodes(slideFile!.content as List<int>);
    expect(slideXml, contains('THE ACM CODE'));
    expect(slideXml, contains('Source evidence'));
    expect(slideXml, contains('contract among professionals'));
  });

  test('buildPresentation omits evidence when disabled', () {
    final service = const SlideDeckPptxExportService();
    final bytes = service.buildPresentation(
      deck: _deck(),
      slides: [_slide()],
      includeEvidence: false,
    );

    final archive = ZipDecoder().decodeBytes(bytes);
    final slideFile = archive.findFile('ppt/slides/slide1.xml');
    final slideXml = String.fromCharCodes(slideFile!.content as List<int>);
    expect(slideXml, isNot(contains('Source evidence')));
  });
}

SlideDeckModel _deck() {
  final now = DateTime.utc(2026);
  return SlideDeckModel(
    id: 'deck-1',
    ownerId: 'user-1',
    sourceNoteId: 'note-1',
    title: 'ACM Code',
    style: 'neutral_simple',
    sourceMode: 'pdf',
    sourceSummary: 'ACM ethics material',
    sourceWarning: null,
    includeEvidence: true,
    canvaOutline: null,
    createdAt: now,
    updatedAt: now,
  );
}

SlideDeckSlideModel _slide() {
  final now = DateTime.utc(2026);
  return SlideDeckSlideModel(
    id: 'slide-1',
    deckId: 'deck-1',
    position: 1,
    layoutType: 'concept_cards',
    title: 'The ACM Code',
    learningGoal: 'Understand the purpose and scope of the ACM Code.',
    bullets: const [
      'Acts as a contract among professionals.',
      'Guides ethical decision-making.',
    ],
    studyNotes: 'The Code is an aspirational guide.',
    memoryHook: 'Computing actions change the world.',
    selfCheckQuestions: const [],
    evidenceSnippets: const [
      SlideEvidenceSnippetModel(
        text: 'The Code is a contract among professionals.',
        source: 'Source material',
      ),
    ],
    canvaLayoutHint: 'Centered title with concise bullets.',
    isDeleted: false,
    deletedAt: null,
    metadata: const {},
    createdAt: now,
    updatedAt: now,
  );
}
