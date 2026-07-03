# Nexus Architecture Plan

Last updated: 2026-07-03

## Purpose

Define the stable architecture baseline for Nexus and keep future work scoped to FYP-ready delivery.

Core loop:
1. User signs in.
2. User creates/edits notes.
3. User generates a map from a note.
4. User reopens only their own notes/maps/profile data.

## Current Project State

- Feature-first Flutter structure is active: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Core features in use: `auth`, `notes`, `maps`, `ai`, `profile`, `quiz`, `slides`, `speech_capture`.
- Supabase is the source of truth for auth and persistence.
- Supabase `profiles` is the app-owned source of truth for editable profile data.
- Auth provider metadata is used only to seed/backfill missing profile values.
- Google OAuth is implemented alongside email/password auth.
- Runtime config uses `--dart-define`:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
  - `AI_BACKEND_BASE_URL`
- Database schema and RLS for `profiles`, `notes`, `tags`, `note_tags`, `maps`, `map_nodes`, `map_edges` are applied (`docs/database-schema.sql`).
- Main graph and generated-map graph responsibilities are split into focused presentation components:
  - `MainGraphScreen`: note/tag home graph from notes, tags, and note-tag links, with tag hub nodes branching to linked notes and weak fallback edges for untagged notes
  - `NoteDetailGraphScreen`: generated map graph from `maps` + `map_nodes` + `map_edges`
- `main_map_screen.dart` still acts as the orchestration container for the main workspace experience.
- `note_editor_screen.dart` is now evolving into a note-centered workspace with three local modes:
  - `Sources`: source summary, PDF linking/import, in-app source reading, and short live speech capture
  - `Notes`: source-note writing, read mode with bracketless inline tag coloring, edit mode with existing-tag suggestions, and note utility actions
  - `Studio`: source-scoped generated outputs and actions
- The note workspace now includes functional local note actions for rename, duplicate, translate, export as PDF, and delete.
- PDF import is implemented as local note preparation, not a backend ingestion pipeline:
  - source-only PDF linking
  - full extract replace/append
  - in-app page reading
  - page-level append/replace into `Notes`
  - storage-backed source reopening after save
  - title sync that only auto-follows the PDF while the note title is still system-derived
  - save gating before `Studio` generation
  - unsaved-exit protection
- Saved PDF sources are persisted through Supabase Storage in a private per-user bucket, while extracted note content and source metadata stay on the `notes` row.
- Parsed reader state is cached locally on-device so saved PDF sources can reopen faster and the `Sources` UI can recover reader-ready state across later sessions on the same device.
- PDF text extraction uses the vendored `third_party/pdf_text` package path and mobile-supported platform checks.
- The source reader now uses a dedicated full-screen document-viewer style flow with fixed page navigation/actions, jump-to-page, scroll reset on page change, a tighter bottom control dock, and clearer loading overlay messaging for long PDF names.
- The note workspace has completed a scoped component-extraction checkpoint:
  - metadata chips and context rows now live in `lib/features/notes/presentation/widgets/note_meta_widgets.dart`
  - the shared action dialog shell now lives in `lib/features/notes/presentation/widgets/note_action_dialog.dart`
  - the full-screen source reader now lives in `lib/features/notes/presentation/widgets/source_reader_screen.dart`
  - `note_editor_screen.dart` remains the orchestration surface for note state, save/generate actions, PDF source loading, and returned reader actions
- If a user closes import/loading status early, the underlying parse may still finish; the workspace now surfaces app-styled completion notices and updates the `Sources` UI to reflect the completed state instead of silently reverting to the saved-only view.
- The note workspace interaction pass tightened the current UX without changing note/data contracts:
  - long-note read mode now favors readability over dense chrome
  - custom rename/delete flows now match the app direction more closely
  - overflow action-sheet content was shortened and visually rebalanced for phone screens
- Note translation is currently an on-device mobile utility and the Android build baseline is now `minSdk 24`.
- Generated note maps now open in a dedicated detail screen instead of rendering under the main workspace chrome.
- Startup/session timing mitigation was added to reduce first-load empty-state issues.
- Manual testing now suggests cold start and session restore are stable, but the original root cause was not conclusively reproduced.
- Local foundation verification has now been completed on a normal runtime across:
  - happy path
  - negative auth
  - negative ownership
  - partial-write failure rollback
- The workspace shell has been polished without changing feature contracts:
  - drawer now acts as workspace/account summary
  - bottom bar owns core workspace actions
  - lightweight session/Supabase/backend indicators are exposed in-app
  - graph shell, motion, and typography were refined as presentation-only changes
- Auth presentation has been polished, while auth behavior remains on the existing Supabase-based flow.
- Re-running node-map generation for the same note now replaces the previous generated map for that note instead of accumulating duplicate `maps` rows.
- Generated map explainability is now implemented in small slices:
  - backend provider output is accepted only after useful evidence and meaningful edge labels are present
  - deterministic fallback remains the reliability path whenever provider output is missing, malformed, unavailable, or too vague
  - `map_edges.metadata` stores generated edge evidence as `metadata.evidence`
  - `MapNodeModel` and `MapEdgeModel` expose safe `evidence` getters that return `null` for missing, blank, or malformed values
  - `AiMapRepository` preserves generated evidence from direct fields or metadata for compatibility with provider and persisted outputs
  - `GeneratedMapScreen` opens a compact node evidence preview from node selection
  - the full Evidence Inspector shows selected node label/body/evidence, incoming and outgoing related connections, edge labels, and edge evidence fallbacks
  - selected and related nodes/edges receive stronger visual emphasis while evidence is being inspected
  - generated maps use a wider readable canvas, improved initial placement, clearer node/edge hierarchy, and a compact floating status dock
- AI map generation failure recovery has been tightened without changing the backend contract:
  - `AiMapRepository` now maps backend/network failures to recovery-oriented messages
  - the `Studio` generation flow keeps an app-styled retry notice after failure
  - successful generation clears stale failure notices before reloading/opening the generated map
- Quiz generation is implemented as an MVP:
  - `POST /generate-quiz-from-note` uses the existing bearer-token and note-ownership validation pattern
  - Flutter persists generated quizzes, questions, options, explanations, and source snippets
  - provider prompts prefer exam-style concept, comparison, consequence, and application questions over generic recall
  - provider output is rejected when correct answers do not vary or repeated true/false questions are all true
  - deterministic fallback remains provider-neutral and now builds compact multiple-choice questions with source snippets, concise options, plausible distractors, and rotated correct-answer positions
  - quiz attempts/history are intentionally deferred until the next explicit scope decision
- Revision slide decks are implemented as an MVP:
  - `POST /generate-slides-from-note` returns structured deck/slides data with evidence snippets and Canva layout hints
  - Flutter persists slide decks/slides, supports reopen, soft-delete/restore, regenerate, Canva handoff, and editable `.pptx` export
- Live speech capture is implemented as an Android-first MVP:
  - Flutter uses device-native speech recognition from `Sources`
  - capture opens in a dedicated full-screen recorder with a responsive waveform and transcript preview
  - transcript drafts remain local editor state until the user appends or replaces note content
  - applied transcript text follows the existing save and unsaved-exit protection paths
  - local transcript formatting improves spacing, capitalization, ending punctuation, and spoken punctuation cues
  - no backend STT provider, billing/card-required service, or Supabase schema change is involved
  - demo wording: Nexus supports short live speech capture into notes using device speech recognition. Audio file transcription and longer lecture transcription are planned future work.

## Data Flow (Current)

### Authentication and Persistence

- Flutter uses Supabase client directly for auth/session and CRUD on notes/maps graph data.
- Note content `[[tag]]` relationships persist through `tags` and `note_tags`; the home graph reads those relationships to render tag hub nodes with note branches, can dim unrelated notes through multi-select active tag filters, note read mode shows valid tags without brackets using a distinct text color, and edit mode can suggest existing tags without suggesting note titles while showing a no-match state for new tag text.
- Home graph node positions and viewport transform are persisted locally through `MainGraphLayoutStore`; this is device-local convenience state, not shared Supabase data.
- `TagManagementScreen` is the full-screen tag browsing surface opened from the home graph top-right action; it supports tag rows with note counts, tag-to-note drilldown, note opening, `::tag` / `::note` search result types, and RPC-backed tag rename/delete actions.

### AI Map Generation

1. Flutter (`AiMapRepository`) sends `note_id`, `title`, `content` to `POST /generate-map-from-note`.
2. Backend validates bearer token and verifies note ownership.
3. Backend returns structured `map_title`, `nodes`, `edges`.
4. Flutter persists the result through `MapsRepository` into:
   - `maps`
   - `map_nodes` with node metadata such as source evidence
   - `map_edges` with edge metadata such as source evidence
5. Generated maps can then be reopened from:
   - note `Studio` outputs, or
   - the main workspace dashboard
6. Reopened maps render on the dedicated generated-map detail screen.
7. Tapping a node opens a read-only evidence sheet that derives related incoming/outgoing connections from the already-loaded nodes and edges.

### Studio Generated Outputs

1. Flutter sends the saved note/source payload and Supabase bearer token to the backend.
2. Backend validates session and note ownership before generation.
3. Backend returns provider-neutral structured JSON for maps, quizzes, or revision slide decks.
4. Flutter persists the generated output into Supabase-owned user data tables.
5. Users reopen outputs from the note `Studio` tab and review evidence/export options in-app.

### Live Speech Capture

1. The user opens live speech capture from the note `Sources` tab.
2. Flutter requests microphone permission through the device-native speech recognition package.
3. The recorder screen captures a short English transcript and visualizes live sound level locally.
4. The returned transcript is held as temporary editor state.
5. The user chooses `Append to Notes`, `Replace Notes`, or `Discard`.
6. Only applied transcript text becomes note content; persistence still requires the existing note save flow.
7. Once saved, the transcript-backed note content can be reused by Maps, Quiz, and Slides.

## Hardening Baseline (Completed)

1. Duplicate-submit guard in note editor generation action.
2. Partial-write rollback in generated map persistence path.
3. Backend token validation + ownership checks on generation endpoint.
4. Lightweight endpoint logging (`request_id`, status, reason, elapsed ms, masked user, note id, node/edge counts on success).
5. Profile/session bootstrap now ensures a real profile row before entering the main workspace.
6. Recovery-session cleanup now signs out temporary reset-password sessions if the user exits before completing the password change.
7. Workspace shell now exposes lightweight in-app system reachability checks without altering data contracts.
8. Re-generated maps for the same note now replace prior generated rows instead of stacking duplicate map records.
9. Backend startup guidance now correctly distinguishes PowerShell env syntax from `cmd.exe` syntax to avoid false auth/config failures during local verification.
10. PDF import and source reader work are kept local to Flutter note preparation so the backend remains validation + generation only.
11. Saved source-file persistence uses Supabase Storage directly from Flutter and does not expand the Flask backend contract.
12. True parse cancellation is still not implemented because the vendored `pdf_text` path exposes no cancellation hook; the current UX closes foreground status honestly while ignoring any late result unless it is intentionally reattached through the workspace state flow.
13. Generated-map evidence is now persisted and displayed through a simple node-driven explanation panel; direct edge hit-testing and conversational reasoning remain deferred.
14. AI generation failure recovery is handled in Flutter with clearer messages and retry UI while preserving deterministic backend fallback and the `POST /generate-map-from-note` response contract.
15. Provider-backed generated-map output is quality-gated for useful evidence and meaningful edge labels; rejected provider output falls back deterministically without changing the response contract.
16. Generated-map evidence inspection is now demo-ready through a compact preview plus full Evidence Inspector rather than a single large sheet.
17. Quiz generation quality has been tightened without changing the response contract: prompts require source-grounded exam-style questions, fallback avoids all-A/raw-sentence output, and every accepted question keeps a source snippet.
18. Live speech capture is Flutter-owned, local to the note workspace, and intentionally does not add backend transcription or provider-specific secrets.

## Architecture Rules

- Keep feature-first boundaries intact.
- Avoid architecture migrations without explicit request.
- Keep map visuals minimalist (dot-first; labels conditional by zoom).
- Keep Supabase stream filtering/sorting client-side where chained `.stream(...)` filters are unsupported in this repo.

## Backend Contract (Current)

- Endpoint: `POST /generate-map-from-note`
- Endpoint: `POST /generate-quiz-from-note`
- Endpoint: `POST /generate-slides-from-note`
- Required header: `Authorization: Bearer <supabase_access_token>`
- Backend env required:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
- Backend role: validation + generation only; Flutter persists generated output rows.
- Live speech capture is not a backend endpoint; it is device-native Flutter functionality.
- Failure recovery remains Flutter-owned: the backend returns status/error information, while Flutter translates that into user-facing recovery guidance and retry actions.

## Build Progress

- Step 1 Architecture plan: completed.
- Step 2 Database schema + RLS: completed.
- Step 3 Feature-first structure: completed.
- Step 4 Auth cleanup baseline: completed.
- Step 5 Real notes: completed.
- Step 6 Real maps: completed.
- Step 7 AI generation pipeline: completed.
- Step 8 Foundation enhancement (hardening): completed.
- Step 9 Profile/auth completion batch: completed.
- Step 10 Startup/session timing stabilization: completed in current manual verification.
- Step 11 Auth and workspace shell polish: completed as presentation-only enhancement.
- Step 12 Foundation verification on normal local runtime: completed.
- Step 13 Duplicate regenerate behavior fix: completed.
- Step 14 Note workspace flow restructure: completed.
- Step 15 Note workspace polish and utility actions: completed.
- Step 16 Note workspace interaction refinement: completed.
- Step 17 PDF import to note workflow: completed.
- Step 18 Source reader document-viewer refinement: completed.
- Step 19 Saved-source storage and reopen flow: completed.
- Step 20 Durable local reader cache and background-completion state sync: completed.
- Step 21 Generated-map explainability persistence and display: completed.
- Step 22 AI generation failure recovery and note-workspace component extraction checkpoint: completed.
- Step 23 Generated-map output clarity and evidence preview/Inspector polish: completed.
- Step 24 Evidence-backed quiz generation MVP: completed.
- Step 25 Studio output navigation clarity: completed.
- Step 26 Revision slide deck backend generation: completed.
- Step 27 Revision slide deck Flutter persistence/view/export MVP: completed.
- Step 28 Quiz generation quality and docs sync: completed.
- Step 29 Android-first live speech capture into notes: completed.
- Step 30 Tag-linked home graph foundation: in progress.
  - Slice 1 tag parser/schema/repository sync: completed.
  - Slice 2 shared-tag home graph edges: completed and physically reviewed on device.
  - Slice 3 read-mode inline tag rendering: completed and physically reviewed on device.
  - Slice 4 editor tag suggestions: completed and physically reviewed on device.
  - Slice 5 active tag graph filtering: completed with multi-select interaction and scroll-safe sheet, pending physical device review.
  - Slice 6 tag hub home graph model and local layout persistence: completed in code, pending physical device review.
  - Slice 7 tag management browse/search screen: completed in code, pending physical device review.
  - Slice 8 tag rename/delete with Supabase RPCs: completed in code, pending physical device review.

## Next Direction

1. Validate and push the current live speech capture checkpoint:
   - keep generated platform registrant churn out of commits
   - run `git diff --check`, `flutter analyze`, and focused Flutter tests
   - push `codex/live-speech-capture` after the checkpoint is clean
2. Merge the validated live speech capture branch back to `master`.
3. Continue demo hardening from the updated `master` baseline.

## Planned But Not Started Yet

These are intentionally not part of the immediate roadmap. Keep them visible so originally planned scope is not lost.

- Search, Notifications, and Settings workspace areas.
- AI verdict comparison against uploaded/provided conclusions.
- Guided AI tour with text narration and node highlighting.
- Broader document ingestion beyond the current local PDF import/source reader.
- Audio file transcription.
- Longer lecture transcription.
- Google Drive folder ingestion and master map.
- Direct edge tap hit-testing.
- Conversational follow-up over map evidence.
- Rich text or markdown editing.
- Offline editing.
- Full sharing/collaboration workflow.
- Node physics or advanced layout modes.

## Deferred Scope

- Rich export beyond the current note PDF export/import preparation flows.
- Sharing/collaboration.
- Rich text or markdown editing.
- Offline editing.
- Direct edge tap hit-testing.
- Conversational AI explanation over map evidence.
