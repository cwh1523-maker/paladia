# Nexus Foundation to Demo Checklist

Last updated: 2026-07-03

Purpose: execute the agreed priority order without scope drift.

## Execution Status (2026-05-29)

- Added backend endpoint test suite: `backend/tests/test_server.py` (status-path coverage added for `200/400/401/403/404/500`).
- Executed backend suite in venv: `9 tests, OK` on 2026-05-29.
- Added rollback-focused repository tests:
  - `test/features/maps/data/maps_repository_test.dart`
  - `MapsRepository.persistGeneratedMap` test seam for orchestration/rollback behavior.
- Added demo runtime profile template: `docs/demo-runtime-profile.template.md`.
- Extracted dual-mode UI into dedicated screens:
  - `lib/features/maps/presentation/main_graph_screen.dart`
  - `lib/features/maps/presentation/note_detail_graph_screen.dart`
- Updated `main_map_screen.dart` to orchestrate the two extracted screens.
- Tightened duplicate-submit UX guard in note editor to avoid extra navigator pop while generation is in progress.
- Completed auth/profile batch:
  - Google OAuth via Supabase
  - real `profiles` repository/model
  - live profile screen backed by Supabase
  - Android deep-link callback wiring
  - drawer header using live profile data
  - session entry now ensures/backfills profile data
  - drawer-to-profile white-flash fix
- Added startup/session timing mitigation:
  - `AuthGate` now seeds from restored current session
  - main workspace reloads notes/maps/profile sources on auth-state changes
- Manual follow-up indicates:
  - cold start and session restore now appear resolved in practice
  - original failure cause was not conclusively reproduced
- Completed core demo polish batch:
  - placeholder legal links replaced with in-app Terms and Privacy screens
  - dead-end drawer items removed
  - bottom-bar and drawer actions rewired to real flows
  - notes list action now refreshes instead of doing nothing
  - shared loading/empty/error states reused on graph/profile surfaces
- Completed auth and workspace polish batch:
  - auth flow visual polish across login, registration, reset password, auth gate, and legal screens
  - reset-password recovery-session cleanup when backing out before completing password change
  - in-app workspace status indicators for session, Supabase, and backend reachability
  - duplicate workspace navigation reduced; drawer now acts as workspace/account summary while bottom bar owns workspace actions
  - workspace shell polish for hierarchy, motion, interaction feedback, and typography consistency
- Completed local foundation verification on normal runtime:
  - happy path verified end-to-end
  - negative auth cases returned expected `401` responses with no writes
  - negative ownership case returned expected non-owner rejection with no writes
  - forced partial-write failure rolled back cleanly with no orphan graph rows
- Fixed post-verification defects:
  - repeated `Generate Node Map` on the same note now replaces the prior generated map instead of accumulating duplicate rows
  - backend startup docs now use the correct PowerShell env syntax for local Supabase-backed verification
- Completed local tooling verification outside Codex sandbox:
  - `flutter --version` succeeded
  - `flutter doctor -v` completed with Android-ready toolchain status
  - `flutter analyze` returned `No issues found!`
  - `flutter test` passed (`9` tests)
- Completed source-centered note workspace restructure:
  - note screen now uses `Sources`, `Notes`, and `Studio` ownership
  - generated outputs are note-scoped in `Studio`
  - generated maps now open in a dedicated detail screen instead of under the main workspace chrome
- Completed note workspace polish and utility batch:
  - duplicate metadata clutter was removed and note chrome was reduced on phone screens
  - the `Notes` tab now supports read mode and edit mode to reduce accidental touches
  - overflow note actions now support rename, duplicate, translate, export as PDF, and delete
  - local note translation currently targets Android/iOS and raised the Android baseline to `minSdk 24`
- Completed note workspace interaction refinement batch:
  - long-note layout now preserves more reading space near the top of the note card
  - custom rename and delete dialogs now better match the app styling direction
  - overflow action-sheet labels were shortened and rebalanced for cleaner phone presentation
  - duplicate/translate continuity was tightened so follow-up actions feel less disconnected
- Completed PDF import and source reader batch:
  - PDF import is Android-compatible through the vendored `third_party/pdf_text` package path
  - source-only PDF linking is supported
  - full PDF extract can replace or append note content
  - in-app page reading is supported from `Sources`
  - page-level append/replace into `Notes` is supported
  - imported-PDF title sync only auto-follows the PDF while the note title is still system-derived
  - `Studio` generation is gated behind saving the current workspace
  - unsaved-exit protection covers note/source changes
- Completed source reader document-viewer refinement:
  - dedicated full-screen reader
  - fixed page navigation/actions
  - jump-to-page
  - scroll reset on page change
  - tighter bottom control dock
  - cleaner loading overlay messaging for long PDF names
- Completed map cleanup and drawer density fix:
  - deleting a saved note now deletes generated maps created from that note
  - map dashboard entries now expose a direct delete action
  - long recent-map titles are constrained so dashboard cards do not overflow
  - long note titles are clamped in `My Notes` so one item does not bloat the list
- Completed saved-source persistence pass:
  - saved PDF sources now upload to private Supabase Storage so the reader can reopen them later for the same signed-in user
  - deleting a note now also removes its stored PDF source object
  - source metadata is persisted on the note row without moving PDF extraction into the Flask backend
  - map delete feedback now uses a shorter, cleaner workspace snackbar
- Completed durable reader-cache and completion-state sync pass:
  - saved PDF reader artifacts now cache in app-local storage for more reliable same-device reopen
  - reopening a saved note can restore reader-ready state from durable local cache instead of waiting for fresh in-memory extraction
  - closing import/loading status no longer leaves the workspace ambiguous when processing later finishes
  - app-styled completion notices now guide the user back to `Open Reader` or `Review import`
  - background-finished imports do not auto-apply themselves to the source or notes until the user explicitly reviews the result
- Completed generated-map explainability pass:
  - Slice 1 persisted generated edge evidence in `map_edges.metadata.evidence`
  - Slice 2 added a read-only node evidence bottom sheet on generated maps
  - Slice 3 added selected-node visual highlight while the evidence sheet is open
  - old maps without evidence remain safe through fallback text and nullable evidence getters
- Completed AI generation failure recovery and note-workspace extraction checkpoint:
  - backend/network generation failures now map to recovery-oriented Flutter messages
  - Studio generation failures now leave an app-styled retry notice
  - Notes tab chrome was compressed to recover writing space on phone screens
  - note metadata chips, action dialogs, and the full-screen source reader were extracted from `note_editor_screen.dart`
  - manual device verification confirmed current functions still work after extraction
- Prepared real-provider smoke-test traceability:
  - manual provider/fallback checklist is documented in `backend/README.md`
  - opt-in endpoint smoke-test script is available at `backend/scripts/smoke_generate_map.py`
  - result note template is recorded at `docs/audits/provider-smoke-test-2026-06-13.md`
  - Gemini endpoint smoke passed locally through the existing provider-neutral path and was recorded without secrets
  - invalid Gemini model fallback passed locally and was recorded without secrets
  - device Flutter persistence/reopen with valid Gemini config passed and was recorded without secrets
- Completed generated-map output clarity and evidence readability slice:
  - backend prompt/output guardrails now require useful evidence before trusting provider output
  - vague generated edge labels are rejected and allowed to fall back deterministically
  - the smoke script now validates output quality instead of only response shape
  - Flutter preserves generated evidence from direct fields or metadata
  - generated-map layout/readability now includes better initial placement, an expanded interactive canvas, clearer node/edge hierarchy, a compact floating status dock, and a two-step evidence preview with full Evidence Inspector
  - physical device checks passed for the latest preview and sheet interaction
- Completed evidence-backed quiz generation MVP:
  - backend endpoint validates bearer session and note ownership before generation
  - generated quiz payloads include questions, options, explanations, and source snippets
  - Flutter persists and reopens quizzes from the note `Studio` flow
  - provider prompts now target source-grounded exam-style questions with plausible distractors and varied correct-answer positions
  - deterministic fallback now avoids raw source chunks as options and produces compact source-backed multiple-choice questions
  - attempts/history are intentionally deferred
- Completed revision slide deck MVP:
  - backend endpoint generates structured revision decks with evidence and Canva layout hints
  - Flutter persists/reopens slide decks and slides
  - viewer supports evidence toggle, slide delete/restore, regenerate, Canva handoff, and editable `.pptx` export
- Completed Android-first live speech capture MVP:
  - `Sources` opens a dedicated recorder screen using device-native speech recognition
  - captured transcript remains temporary until the user chooses `Append to Notes` or `Replace Notes`
  - applied transcript content uses the existing note save and unsaved-exit protection paths
  - transcript readability is improved locally with spacing, capitalization, ending punctuation, and spoken punctuation cues
  - no backend STT provider, paid transcription service, or Supabase schema change was added
  - demo wording: Nexus supports short live speech capture into notes using device speech recognition. Audio file transcription and longer lecture transcription are planned future work.
- Completed tag-linked home graph foundation slices:
  - `[[tag]]` content saves now sync into Supabase `tags` and `note_tags`
  - home graph edges now prefer shared-tag semantic links between tagged notes
  - untagged notes retain weak dashed fallback edges instead of disappearing from the overview
  - selected semantic neighbors get stronger visual emphasis
  - note read mode now shows valid inline `[[tag]]` tokens without brackets using distinct text color while edit mode remains plain text
  - edit mode now expands typed `[[` into `[[]]`, keeps the cursor between brackets, shows a floating existing-tag suggestion tray above the keyboard, shows a no-match state for new tag text, and inserts the selected tag display name
  - home graph now has multi-select active tag filters that dim unrelated notes and edges instead of hiding them
  - home graph tag links now render as tag hub nodes with note branches instead of direct note-to-note cliques
  - home graph node positions and viewport transform now persist locally across app restarts
  - top-right home action now opens a full-screen Tags browser with `::tag` and `::note` search result types
  - tag management now supports RPC-backed rename/delete flows that update related note content and enforce exact-name delete confirmation
- Latest focused verification stayed clean:
  - `flutter test test/features/notes/presentation/note_tag_editing_test.dart`
  - `flutter test test/features/maps/presentation/main_graph_screen_test.dart`
  - `flutter analyze lib/features/notes lib/features/tags test/features/notes/presentation/note_tag_editing_test.dart`
  - `flutter analyze lib/features/maps/presentation lib/features/tags test/features/maps/presentation/main_graph_screen_test.dart`
  - `flutter analyze`
  - `flutter test`
- Latest milestone verification stayed clean:
  - `flutter analyze lib/features/notes`
  - `flutter test`
  - `flutter analyze`
  - manual device check after component extraction
- Codex environment note:
  - Flutter runtime checks may still time out inside the Codex sandbox even though they work correctly in the user's normal terminal.

### Flutter Runtime Check Recovery (Windows)

Run these in your normal user terminal (not sandbox user):

```powershell
git config --global --add safe.directory C:/flutter
taskkill /F /IM dart.exe /IM dartvm.exe
Remove-Item C:\flutter\bin\cache\flutter.bat.lock -ErrorAction SilentlyContinue
Remove-Item C:\flutter\bin\cache\lockfile -ErrorAction SilentlyContinue
flutter --version
flutter doctor -v
flutter analyze
flutter test
```

If `C:\flutter` permission remains problematic, move SDK to a user-writable path (example `C:\Users\User\dev\flutter`) and update `PATH`.

## 1) Lock Foundation Reliability

- [x] Run end-to-end happy path:
  - note create/edit -> generate map -> rows persisted in `maps`, `map_nodes`, `map_edges` -> dashboard shows result.
- [x] Run negative auth case:
  - missing/invalid bearer token returns `401`, no writes.
- [x] Run negative ownership case:
  - non-owned note generation returns `403/404`, no writes.
- [x] Run partial-write failure scenario:
  - forced node/edge write failure leaves no orphan rows.
- [x] Add minimal tests:
  - backend endpoint status-path tests (`200/401/403/404/500`).
  - repository rollback behavior test.
  - duplicate-submit guard test in note editor flow.
- [x] Define and freeze demo runtime profile:
  - stable `AI_BACKEND_BASE_URL`
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
- [x] Add simple in-app status checks:
  - Supabase reachable
  - backend reachable
  - user session active

## 2) Split Graph UI Responsibilities

- [x] Extract `MainGraphScreen` from current dual-mode screen.
- [x] Extract `NoteDetailGraphScreen` from current dual-mode screen.
- [x] Keep existing repository/data contracts unchanged.
- [x] Verify map-open flow, node drag persistence, and edge redraw still work.

## 3) Complete High-Impact Core UX Gaps

- [x] Replace profile placeholders with real user/session-backed data.
- [x] Replace placeholder terms link with real policy target.
- [x] Wire currently stubbed actions that are needed for demo clarity.
- [x] Polish core loading/empty/error states across notes/maps/profile.
- [x] Verify startup/session fix removes first-load empty graph/dashboard behavior on real runtime.
- [x] Clean duplicate navigation entry points as the workspace grows.
- [x] Decide long-term ownership of drawer vs bottom-bar actions.
- [x] Restructure note flow around `Sources`, `Notes`, and `Studio`.
- [x] Move generated-map viewing to a dedicated detail screen.
- [x] Polish note-workspace density:
  - remove duplicate metadata tags
  - recover vertical space for writing on phone screens
  - reduce note-screen chrome before backend work resumes
- [x] Add note utility actions:
  - read vs edit mode
  - rename, duplicate, translate, export as PDF, delete
- [x] Add PDF import and source handling:
  - source-only PDF linking
  - full extract replace/append
  - in-app page reading
  - page-level append/replace into notes
  - save gating before Studio generation
  - unsaved-exit protection
- [x] Refine source reader toward a document-viewer flow:
  - full-screen reader
  - fixed page navigation/actions
  - jump-to-page
  - page-change scroll reset
  - compact bottom dock
- [x] Add generated-map evidence presentation:
  - persist generated edge evidence
  - show selected node body/evidence
  - show related incoming/outgoing connection labels and edge evidence
  - highlight the selected node while evidence is open
- [ ] Build deferred workspace areas:
  - Search
  - Notifications
  - Settings

## 4) Build One Beyond-Foundation Slice (Choose One Only)

- [x] Option A: `PDF import -> note -> map` local note-preparation flow.
- [x] Option B: `note/PDF source -> quiz generation` MVP.
- [x] Option C: Android-first short live speech capture into notes.
- [x] Add minimal tests for chosen slice.
- [x] Improve Quiz quality before transcription capture.

## 4A) Current Note/PDF Polish Queue

- [x] Add a compact supervisor/demo walkthrough note for explaining map evidence: generation -> metadata persistence -> node tap -> evidence sheet.
- [x] Compress `Notes` tab chrome so the editor gets more vertical space.
- [ ] Finish visual differentiation across `Sources`, `Notes`, and `Studio`.
- [x] Complete first component-extraction checkpoint for note workspace presentation pieces.
- [ ] Revisit a dedicated Maps library/management screen only if the workspace drawer becomes too crowded in real usage.
- [ ] After the note workflow feels locked, return to the next beyond-foundation product direction rather than broadening note UI indefinitely.

## 5) Demo Hardening (Final Month)

- [ ] Prepare demo seed account/data.
- [ ] Prepare clean walkthrough script:
  - sign in -> open/edit note -> generate map -> open map from dashboard.
- [x] Complete real-provider map generation smoke test:
  - baseline deterministic fallback with no `LLM_*` config
  - [x] Gemini OpenAI-compatible endpoint smoke candidate through the existing provider-neutral path
  - [x] provider success path with valid local Gemini config
  - [x] provider fallback path with invalid Gemini model config
  - [x] Flutter persistence/reopen with valid Gemini config
  - record result in `docs/audits/provider-smoke-test-2026-06-13.md`
- [x] Verify auth restore, profile load, notes graph, and dashboard all work on cold start.
- [x] Verify foundation reliability on normal local runtime:
  - happy path
  - negative auth
  - negative ownership
  - partial-write rollback
- [x] Add failure fallback behavior for unstable network/backend.
- [x] Improve generated-map output clarity while preserving deterministic fallback and backend response shape:
  - provider output quality gate requires useful evidence
  - vague edge labels are rejected before provider output is trusted
  - smoke script checks map quality
  - Flutter evidence parsing accepts direct fields and metadata
  - generated-map preview/Inspector flow improves demo readability
- [ ] Run timed rehearsal and record issues/fixes.

## 6) Checkpoint Audit Roadmap (Ranked)

Use this roadmap before starting another feature. It is ranked by priority and risk-reward from highest to lowest.

1. [ ] Preserve current Slides checkpoint.
   - Risk-reward: highest risk reduction, low implementation risk.
   - Goal: push the current branch after docs and validation are clean.
   - Scope:
     - keep generated platform registrants unstaged
     - run `git diff --check`, `flutter analyze`, and `flutter test`
     - push `codex/sources-uiux-stabilization`
2. [x] Return to Quiz quality debt.
   - Risk-reward: high demo reward, medium implementation risk.
   - Goal: improve the existing Quiz MVP before opening transcription scope.
   - Scope:
     - improved generated question/fallback quality
     - kept explanations and source snippets evidence-backed
     - added focused backend tests for provider prompt rules, fallback output quality, and answer-position variation
   - Do not include:
     - attempts/history persistence unless explicitly selected
     - Supabase schema changes unless explicitly required
3. [x] Sync docs after Quiz work.
   - Risk-reward: high project clarity, low code risk.
   - Goal: make README, architecture plan, and checklist reflect implemented Quiz and Slides state.
4. [ ] Merge stable branch back to `main`.
   - Risk-reward: high integration value, medium conflict risk.
   - Goal: make the completed demo baseline official before the next feature branch.
5. [x] Start transcription capture on a fresh branch.
   - Risk-reward: high feature value, higher scope risk.
   - Goal: begin from the updated baseline rather than stacking another large feature on a long-lived branch.
   - Delivered scope:
     - Android-first short live capture from `Sources`
     - device-native speech recognition only
     - temporary transcript draft with append/replace/discard choices
     - no backend STT provider and no billing/card-required service
     - audio file transcription and longer lecture transcription remain future work

## Planned But Not Started Yet (Do Not Add To Roadmap Until Approved)

Keep this list visible so planned ideas are not forgotten, but do not treat these as the next build queue.

- Workspace areas:
  - Search
  - Notifications
  - Settings
- Learning features:
  - AI verdict comparison with uploaded/provided conclusions
  - guided AI tour with text narration and node highlighting
- Export and sharing:
  - richer export beyond current note PDF export
  - full sharing/collaboration workflow
- Input and ingestion:
  - broader document ingestion beyond current local PDF import/source reader
  - audio file transcription
  - longer lecture transcription
  - Google Drive folder ingestion and master map
- Map interaction:
  - direct edge tap hit-testing
  - conversational follow-up over map evidence
  - node physics or advanced layout modes
- Editor/platform depth:
  - rich text or markdown editing
  - offline editing
  - full in-app file management

## Execution Rules

- [ ] Keep changes batch-scoped; no unrelated refactors.
- [ ] Keep feature-first architecture (`lib/app`, `lib/core`, `lib/features`, `lib/shared`).
- [ ] Preserve `--dart-define` configuration model.
- [ ] Keep Supabase stream post-filter/sort client-side where chained `.stream(...)` filtering is unsupported.
