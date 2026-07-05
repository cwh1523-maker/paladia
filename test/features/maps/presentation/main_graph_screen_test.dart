import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/maps/presentation/main_graph_screen.dart';
import 'package:nexus/features/notes/data/note_model.dart';
import 'package:nexus/features/tags/data/tag_model.dart';

void main() {
  group('MainGraphEdgeBuilder', () {
    final baseTime = DateTime.utc(2026, 7, 3);

    NoteModel note(String id, int createdOffset) {
      return NoteModel(
        id: id,
        ownerId: 'owner-1',
        title: id,
        content: '',
        category: null,
        pdfSource: null,
        isPinned: false,
        createdAt: baseTime.add(Duration(minutes: createdOffset)),
        updatedAt: baseTime.add(Duration(minutes: createdOffset)),
      );
    }

    TagModel tag(String id, String name) {
      return TagModel(
        id: id,
        ownerId: 'owner-1',
        name: name,
        normalizedName: name.toLowerCase(),
        createdAt: baseTime,
        updatedAt: baseTime,
      );
    }

    test('builds semantic edges from tag hubs to linked notes', () {
      final edges = MainGraphEdgeBuilder.build(
        notes: [note('note-a', 0), note('note-b', 1)],
        tags: [tag('tag-1', 'Tag')],
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-b', tagId: 'tag-1'),
        ],
      );

      expect(edges, [
        const MainGraphEdge(
          sourceNodeId: 'tag:tag-1',
          targetNodeId: 'note:note-a',
          kind: MainGraphEdgeKind.semantic,
        ),
        const MainGraphEdge(
          sourceNodeId: 'tag:tag-1',
          targetNodeId: 'note:note-b',
          kind: MainGraphEdgeKind.semantic,
        ),
      ]);
    });

    test('leaves untagged notes isolated while keeping tag edges', () {
      final edges = MainGraphEdgeBuilder.build(
        notes: [
          note('tagged-a', 0),
          note('untagged-a', 1),
          note('tagged-b', 2),
          note('untagged-b', 3),
        ],
        tags: [tag('tag-1', 'Tag')],
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'tagged-a', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'tagged-b', tagId: 'tag-1'),
        ],
      );

      expect(edges, [
        const MainGraphEdge(
          sourceNodeId: 'tag:tag-1',
          targetNodeId: 'note:tagged-a',
          kind: MainGraphEdgeKind.semantic,
        ),
        const MainGraphEdge(
          sourceNodeId: 'tag:tag-1',
          targetNodeId: 'note:tagged-b',
          kind: MainGraphEdgeKind.semantic,
        ),
      ]);
    });

    test('deduplicates repeated note tag links', () {
      final edges = MainGraphEdgeBuilder.build(
        notes: [note('note-a', 0)],
        tags: [tag('tag-1', 'Tag')],
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
        ],
      );

      expect(edges, hasLength(1));
      expect(edges.single.sourceNodeId, 'tag:tag-1');
      expect(edges.single.targetNodeId, 'note:note-a');
    });

    test('builds graph nodes for linked tags and all notes', () {
      final nodes = MainGraphEdgeBuilder.nodes(
        notes: [note('note-a', 0), note('note-b', 1)],
        tags: [tag('tag-1', 'Tag'), tag('tag-2', 'Unused')],
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
        ],
      );

      expect(nodes.map((node) => node.id), [
        'tag:tag-1',
        'note:note-a',
        'note:note-b',
      ]);
    });

    test('identifies selected semantic neighbors across tag hub links', () {
      final neighbors = MainGraphEdgeBuilder.semanticNeighborIds(
        selectedNodeId: 'tag:tag-1',
        edges: const [
          MainGraphEdge(
            sourceNodeId: 'tag:tag-1',
            targetNodeId: 'note:note-a',
            kind: MainGraphEdgeKind.semantic,
          ),
          MainGraphEdge(
            sourceNodeId: 'tag:tag-2',
            targetNodeId: 'note:note-b',
            kind: MainGraphEdgeKind.semantic,
          ),
        ],
      );

      expect(neighbors, {'note:note-a'});
    });

    test('identifies graph nodes matching any active tag filter', () {
      final nodeIds = MainGraphEdgeBuilder.nodeIdsForTags(
        tagIds: {'tag-1', 'tag-3'},
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-b', tagId: 'tag-2'),
          NoteTagLinkModel(noteId: 'note-c', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-d', tagId: 'tag-3'),
        ],
      );

      expect(nodeIds, {
        'tag:tag-1',
        'tag:tag-3',
        'note:note-a',
        'note:note-c',
        'note:note-d',
      });
    });

    test('identifies graph nodes matching all active tag filters', () {
      final nodeIds = MainGraphEdgeBuilder.nodeIdsForTags(
        tagIds: {'tag-1', 'tag-3'},
        mode: MainGraphTagFilterMode.all,
        noteTagLinks: const [
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-3'),
          NoteTagLinkModel(noteId: 'note-b', tagId: 'tag-1'),
          NoteTagLinkModel(noteId: 'note-c', tagId: 'tag-3'),
        ],
      );

      expect(nodeIds, {
        'tag:tag-1',
        'tag:tag-3',
        'note:note-a',
      });
    });

    test(
      'leaves active tag filter membership empty when no tag is selected',
      () {
        final nodeIds = MainGraphEdgeBuilder.nodeIdsForTags(
          tagIds: const <String>{},
          noteTagLinks: const [
            NoteTagLinkModel(noteId: 'note-a', tagId: 'tag-1'),
          ],
        );

        expect(nodeIds, isEmpty);
      },
    );
  });
}
