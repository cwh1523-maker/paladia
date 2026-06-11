import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/notes/data/note_model.dart';

void main() {
  test('NoteModel.fromMap parses persisted PDF source metadata', () {
    final note = NoteModel.fromMap({
      'id': 'note-1',
      'owner_id': 'owner-1',
      'title': 'Stored PDF Note',
      'content': 'Extracted content',
      'category': 'PDF: source.pdf',
      'pdf_source_bucket': 'note-pdf-sources',
      'pdf_source_path': 'owner-1/note-1/source.pdf',
      'pdf_source_file_name': 'source.pdf',
      'pdf_source_page_count': 12,
      'is_pinned': false,
      'created_at': '2026-06-12T00:00:00.000Z',
      'updated_at': '2026-06-12T00:00:00.000Z',
    });

    expect(note.pdfSource, isNotNull);
    expect(note.pdfSource!.bucket, 'note-pdf-sources');
    expect(note.pdfSource!.path, 'owner-1/note-1/source.pdf');
    expect(note.pdfSource!.fileName, 'source.pdf');
    expect(note.pdfSource!.pageCount, 12);
  });

  test(
    'NoteModel.fromMap leaves pdfSource null when storage fields are absent',
    () {
      final note = NoteModel.fromMap({
        'id': 'note-1',
        'owner_id': 'owner-1',
        'title': 'Legacy Note',
        'content': 'Extracted content',
        'category': 'PDF: legacy.pdf',
        'is_pinned': false,
        'created_at': '2026-06-12T00:00:00.000Z',
        'updated_at': '2026-06-12T00:00:00.000Z',
      });

      expect(note.pdfSource, isNull);
    },
  );
}
