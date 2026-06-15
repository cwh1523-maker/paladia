# Nexus UI/UX Scope Audit

Date: 2026-06-12

Scope: audit-only checkpoint after the current project state was committed and pushed. No app code was changed as part of this audit.

## 1. Executive Summary

Nexus is still aligned with a realistic FYP core: auth, Supabase-backed notes, PDF-to-note preparation, AI map generation, map persistence, and map reopening. The project is healthier than a scaffold now, but it is starting to carry polish debt in large presentation files and duplicated styling.

The biggest issue is not scope collapse yet. It is that the current note workspace has become the center of too many responsibilities. Before adding quiz, guided tour, Drive ingestion, or richer AI features, the safest move is to stabilize the current source-to-note-to-map loop and make the AI/evidence story defensible.

## 2. Current Project Health Rating

Rating: 7.5 / 10

Strong demo foundation, good FYP scope discipline, acceptable architecture baseline. Main deductions are for oversized screens, duplicated UI tokens, incomplete evidence/reason presentation, and MVP-level backend generation.

## 3. What Is Working Well

- Core FYP loop is coherent: sign in, create/import note, generate map, persist, reopen.
- Docs, README, and architecture plan agree on the current direction.
- Feature-first structure is still intact: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Supabase ownership/RLS model is clear in `docs/database-schema.sql`.
- PDF handling is scoped correctly as Flutter-side note preparation, not a backend ingestion expansion.
- Tests cover important backend status paths and map rollback seams.

## 4. Main Risks

- Important: `lib/features/notes/presentation/note_editor_screen.dart` is now 4868 lines and owns UI, async workflow, import state, storage/cache coordination, dialogs, reader UI, save/generate behavior, and local mode state.
- Important: `lib/features/maps/presentation/main_map_screen.dart` is 1834 lines and mixes shell UI, dashboard, status checks, Supabase stream/query logic, auth actions, map actions, and navigation.
- Resolved after audit: edge evidence is now persisted into `map_edges.metadata.evidence`, and generated-map nodes now expose a read-only evidence panel with related connection evidence.
- Important: backend generation is explicitly deterministic MVP extraction, not provider-backed LLM reasoning, in `backend/app/server.py`. Present it honestly.

## 5. Scope Concerns

Scope is still mostly healthy. Signs of possible creep are around note/PDF polish continuing indefinitely and the checklist still mentioning Search, Notifications, and Settings.

Postpone for now:

- Quiz generation.
- Guided tour.
- Lecture capture.
- Drive ingestion.
- Slides/Canva export.
- Rich text editing.
- Offline editing.
- Sharing/collaboration.
- Dedicated Maps Library, unless drawer density becomes real usage pain.

## 6. UX Concerns

The primary flow is logical: `AuthGate -> MainMapScreen -> NotesDirectory/NoteEditor -> Studio -> GeneratedMapScreen`.

Main UX gaps:

- Failure fallback for unstable network/backend is still listed as pending.
- Some flows depend on snackbars for important outcomes; app-styled notices exist in note workspace, but feedback patterns are not fully unified.
- Navigation uses direct `Navigator.push` and `MaterialPageRoute`; `lib/app/app_router.dart` only defines constants and is unused.
- The app has many actions in the note workspace. They are useful, but the user may need stronger visual hierarchy between primary study flow and utilities.

## 7. UI Concerns

The dark Nexus identity is coherent, but implementation consistency is uneven.

- `lib/app/app_theme.dart` defines tokens, but screens still define local colors such as `darkCanvas`, `darkPanel`, `primaryPurple`, and `textGrey`.
- Radius values are visually broad: `14`, `16`, `18`, `20`, `22`, `24`, `28`, `30`, `999`. This can look AI-generated if not rationalized later.
- Shared widgets exist for loading/empty/error, but repeated cards, chips, action tiles, dialogs, and icon buttons remain local to large screens.
- Typography mostly follows the stated scale, but some small `10.5`, `11`, `11.5`, `12.5`, `13.5`, and `16.5` sizes should be reviewed during a UI cleanup pass.

## 8. Architecture Concerns

The feature-first structure fits the project. The risk is file-level responsibility, not folder structure.

- Presentation files are becoming mini-apps.
- Some Supabase checks live directly in presentation, for example status/profile checks in `main_map_screen.dart`.
- Note deletion has side-effect ordering risk: stored PDF delete, map delete, then note archive in `notes_repository.dart`. A failure mid-flow could leave user-visible inconsistency.
- No architecture migration is needed. A careful extraction of local widgets/services later would be enough.

## 9. Recommended Next 5 Actions

1. Important: finish the queued `Notes` chrome compression and `Sources` / `Notes` / `Studio` visual differentiation.
2. Completed first pass: make evidence/reason presentation defensible for nodes and edges before adding quiz or guided-tour features.
3. Important: add failure fallback behavior for backend/network instability in the demo flow.
4. Important: do a scoped component extraction from `note_editor_screen.dart`, starting with reader, dialogs/sheets, and repeated cards/chips.
5. Later: rationalize theme tokens and local colors after the current note/PDF UX is stable.

## 10. Files That May Need Future Changes

- `lib/features/notes/presentation/note_editor_screen.dart`
- `lib/features/maps/presentation/main_map_screen.dart`
- `lib/features/maps/data/maps_repository.dart`
- `docs/database-schema.sql`
- `backend/app/server.py`
- `lib/app/app_theme.dart`
- `lib/features/notes/data/notes_repository.dart`

## 11. Things Intentionally Not Changed

- No app code was edited.
- No implementation changes were made.
- No refactor was performed.
- No formatting pass was run.
- No database migration was changed or applied.
- No dependency was changed.
- No UI adjustment was made.
- Verification tests were not run because the requested pass was audit-only.

Note: `package.json` is absent because this is a Flutter project. Dependency and package review should use `pubspec.yaml` instead.

## 12. Post-Audit Explainability Update

Date: 2026-06-13

Implemented in three small slices after this audit:

- Slice 1: edge evidence persistence
  - added `map_edges.metadata jsonb default '{}'`
  - updated `MapEdgeModel` with safe metadata/evidence parsing
  - updated `MapsRepository` to persist generated edge evidence
  - verified old edges without metadata remain compatible
- Slice 2: node evidence bottom sheet
  - added safe node evidence parsing
  - added a read-only node evidence sheet in generated maps
  - displayed selected node label/body/evidence and related incoming/outgoing edge labels/evidence
  - kept the interaction node-driven without direct edge hit-testing
- Slice 3: selected-node highlight polish
  - added a subtle visual highlight while the evidence sheet is open
  - kept graph layout, edge drawing, drag behavior, routing, persistence, and AI generation unchanged

Current explainability status:

- The app can now support the FYP supervisor question: "Why does this node or connection exist?"
- The answer is source-grounded display of saved evidence, not deeper live AI reasoning.
- Remaining risk is presentation clarity and evidence quality, not persistence.

## 13. Post-Milestone Recovery And Extraction Update

Date: 2026-06-15

Implemented after the explainability pass:

- AI generation failure recovery:
  - `AiMapRepository` now converts backend/network failures into recovery-oriented messages.
  - The `Studio` map-generation flow now shows an app-styled retry notice after failure.
  - Successful generation clears stale failure notices before reloading/opening the generated map.
- Notes density polish:
  - The `Notes` tab chrome was tightened to recover more writing space on phone screens.
  - Read/edit behavior, save behavior, source handling, and map generation behavior were preserved.
- Scoped component extraction:
  - metadata chips and context rows moved to `lib/features/notes/presentation/widgets/note_meta_widgets.dart`
  - the shared action dialog shell moved to `lib/features/notes/presentation/widgets/note_action_dialog.dart`
  - the full-screen source reader moved to `lib/features/notes/presentation/widgets/source_reader_screen.dart`

Manual device verification after extraction confirmed the current functions still work without breaking.

Current architecture status after extraction:

- `note_editor_screen.dart` is still large, but it is now closer to an orchestration surface.
- Further extraction of full `Notes` or `Studio` tab sections is not recommended immediately because those sections depend heavily on parent state, controllers, save/generate conditions, source state, and workspace notices.
- The safer next step is to lock the milestone, then move to a feature-facing slice.

Updated recommendation:

1. Lock the current milestone with docs synced and generated/plugin registrant noise excluded.
2. Review the prior Gemini/free-tier prototype before provider work.
3. Prefer map generation/output clarity as the next implementation slice unless the provider prototype shows a very low-risk reuse path.
4. Keep provider/Gemini integration gated behind deterministic fallback and the unchanged backend response contract.
