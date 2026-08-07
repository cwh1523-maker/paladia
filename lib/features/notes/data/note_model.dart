class NotePdfSourceRef {
  const NotePdfSourceRef({
    required this.bucket,
    required this.path,
    required this.fileName,
    required this.pageCount,
  });

  final String bucket;
  final String path;
  final String fileName;
  final int? pageCount;
}

class NoteModel {
  const NoteModel({
    required this.id,
    required this.ownerId,
    required this.title,
    required this.content,
    required this.category,
    required this.pdfSource,
    required this.isPinned,
    required this.createdAt,
    required this.updatedAt,
    this.archivedAt,
  });

  final String id;
  final String ownerId;
  final String title;
  final String content;
  final String? category;
  final NotePdfSourceRef? pdfSource;
  final bool isPinned;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? archivedAt;

  NoteModel copyWith({bool? isPinned, DateTime? archivedAt}) {
    return NoteModel(
      id: id,
      ownerId: ownerId,
      title: title,
      content: content,
      category: category,
      pdfSource: pdfSource,
      isPinned: isPinned ?? this.isPinned,
      createdAt: createdAt,
      updatedAt: updatedAt,
      archivedAt: archivedAt ?? this.archivedAt,
    );
  }

  factory NoteModel.fromMap(Map<String, dynamic> map) {
    final rawBucket = (map['pdf_source_bucket'] as String?)?.trim();
    final rawPath = (map['pdf_source_path'] as String?)?.trim();
    final rawFileName = (map['pdf_source_file_name'] as String?)?.trim();
    final pdfSource =
        rawBucket != null &&
            rawBucket.isNotEmpty &&
            rawPath != null &&
            rawPath.isNotEmpty &&
            rawFileName != null &&
            rawFileName.isNotEmpty
        ? NotePdfSourceRef(
            bucket: rawBucket,
            path: rawPath,
            fileName: rawFileName,
            pageCount: (map['pdf_source_page_count'] as num?)?.toInt(),
          )
        : null;

    return NoteModel(
      id: map['id'] as String,
      ownerId: map['owner_id'] as String,
      title: (map['title'] as String?) ?? '',
      content: (map['content'] as String?) ?? '',
      category: map['category'] as String?,
      pdfSource: pdfSource,
      isPinned: (map['is_pinned'] as bool?) ?? false,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
      archivedAt: map['archived_at'] == null
          ? null
          : DateTime.parse(map['archived_at'] as String),
    );
  }
}
