import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/data/map_model.dart';
import 'package:nexus/features/maps/data/maps_repository.dart';

void main() {
  MapModel map({required String title, bool isTitleCustom = false}) {
    return MapModel(
      id: title,
      ownerId: 'owner',
      sourceNoteId: 'note',
      title: title,
      isPinned: false,
      isTitleCustom: isTitleCustom,
      createdAt: DateTime.utc(2026, 8, 6),
      updatedAt: DateTime.utc(2026, 8, 6),
    );
  }

  test('generated map replacement preserves a custom map title', () {
    final result = MapsRepository.resolveGeneratedMapTitle(
      generatedTitle: 'AI generated title',
      supersededMaps: [map(title: 'Exam revision map', isTitleCustom: true)],
    );

    expect(result.title, 'Exam revision map');
    expect(result.isCustom, isTrue);
  });

  test('generated map replacement keeps the generated title when none is custom', () {
    final result = MapsRepository.resolveGeneratedMapTitle(
      generatedTitle: 'AI generated title',
      supersededMaps: [map(title: 'Previous AI title')],
    );

    expect(result.title, 'AI generated title');
    expect(result.isCustom, isFalse);
  });
}
