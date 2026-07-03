# Nexus

Nexus is a Flutter-based FYP application for visual sensemaking. It helps a student turn dense study material into structured notes, interactive node maps, evidence-backed quizzes, and revision slide decks that can be reopened, explored, and refined later.

## Current Stack

- Flutter mobile client
- Supabase for auth and persistence
- Python Flask backend for AI generation and validation

## Current Core Flow

1. User signs in with email/password or Google OAuth.
2. User opens a note workspace with `Sources`, `Notes`, and `Studio` tabs.
3. User writes or edits the source note in the `Notes` tab, or imports/links PDF source material in `Sources`.
4. Flutter sends the note/source payload and bearer token to the AI backend from `Studio`.
5. Backend validates the token and note ownership, then returns structured generated output.
6. Flutter persists generated maps, quizzes, or revision slide decks to Supabase.
7. User reopens generated outputs from the note workspace and reviews evidence/export options.

## Run

### Flutter

Provide runtime config via `--dart-define`:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<fill> `
  --dart-define=SUPABASE_ANON_KEY=<fill> `
  --dart-define=AI_BACKEND_BASE_URL=<fill>
```

### Backend

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
$env:SUPABASE_URL="<fill>"
$env:SUPABASE_ANON_KEY="<fill>"
python -m app.main
```

If you are using `cmd.exe` instead of PowerShell, use:

```cmd
set SUPABASE_URL=<fill>
set SUPABASE_ANON_KEY=<fill>
```

## Key Docs

- Scope and FYP boundaries: [`docs/fyp-scope.md`](C:/Users/User/StudioProjects/Nexus/docs/fyp-scope.md)
- Current architecture and system state: [`docs/architecture-plan.md`](C:/Users/User/StudioProjects/Nexus/docs/architecture-plan.md)
- Active progress and next steps: [`docs/foundation-to-demo-checklist.md`](C:/Users/User/StudioProjects/Nexus/docs/foundation-to-demo-checklist.md)
- Map evidence demo walkthrough: [`docs/map-evidence-demo-walkthrough.md`](C:/Users/User/StudioProjects/Nexus/docs/map-evidence-demo-walkthrough.md)
- Backend contract and local backend run notes: [`backend/README.md`](C:/Users/User/StudioProjects/Nexus/backend/README.md)
- Google OAuth and profile persistence behavior: [`docs/google-auth-profile-setup.md`](C:/Users/User/StudioProjects/Nexus/docs/google-auth-profile-setup.md)
- Database rollout notes: [`docs/database-apply-checklist.md`](C:/Users/User/StudioProjects/Nexus/docs/database-apply-checklist.md)

## Project Snapshot

### Completed Work

- Core loop is implemented and verified locally: auth -> note create/edit -> AI map generation -> Supabase persistence -> map reopen from workspace.
- Foundation verification is complete across happy path, negative auth, negative ownership, and partial-write rollback scenarios.
- Local tooling verification is clean: `flutter analyze` passes and `flutter test` passes (`45` tests).
- Google OAuth, profile persistence, auth bootstrap, and recovery-session cleanup are working.
- Workspace shell and auth flow UI have been polished without changing the core data contracts.
- Note workspace now uses `Sources`, `Notes`, and `Studio`, with read/edit mode, refined note actions, translation, PDF export, and dedicated generated-map viewing.
- Note content tags using `[[tag]]` are persisted to Supabase, render as tag hub nodes with note branches on the home graph, support multi-select active tag graph filtering that dims unrelated notes, render without brackets using a distinct inline color in note read mode, and can be inserted from existing tag suggestions while editing, with a visible no-match state for new tags.
- The home graph top-right action opens a full-screen Tags browser with tag counts, tag-to-note drilldown, note opening, and `::tag` / `::note` search result types.
- PDF import is implemented for mobile-supported platforms through the vendored `third_party/pdf_text` package path, with source-only linking, full extract append/replace, page-level reading, page-level append/replace into the note draft, and storage-backed source reopening after save.
- The source reader has been refined into a dedicated full-screen document-viewer style flow with fixed page navigation/actions, jump-to-page, scroll reset on page change, clearer loading copy for long PDF names, durable same-device reader cache, and reader/import state sync after background completion.
- Re-generating a map for the same note now replaces the previous generated map instead of creating duplicates.
- Generated maps now preserve and display explainability evidence:
  - backend provider output is quality-gated for useful evidence and non-generic edge labels before it is trusted
  - deterministic fallback remains available when provider output is missing, unavailable, or too vague
  - edge evidence is persisted in `map_edges.metadata.evidence`
  - node evidence is read from direct fields or `map_nodes.metadata.evidence`
  - tapping a generated-map node opens a compact evidence preview first
  - the full Evidence Inspector shows node details, related connection evidence, and incoming/outgoing context
  - generated maps use a roomier readable canvas, stronger node/edge visual hierarchy, and a compact floating status dock
- Quiz MVP is implemented from saved note/PDF source material:
  - backend quiz generation uses the same bearer-token and note-ownership validation model
  - Flutter parses, persists, and reopens quizzes with questions, options, explanations, and source snippets
  - the in-app quiz screen supports answer selection, reveal, scoring, and question review
  - provider prompts now prefer source-grounded exam-style questions, plausible distractors, varied correct-answer positions, and required source snippets
  - deterministic fallback now produces compact multiple-choice revision questions instead of raw source-sentence options or always-true true/false padding
  - attempts/history remain deferred until explicitly chosen
- Revision Slides MVP is implemented:
  - backend slide generation returns structured revision decks with evidence and Canva-ready layout hints
  - Flutter persists decks/slides, supports reopen, evidence toggle, delete/restore, regenerate, Canva handoff, and editable `.pptx` export

### Current Architecture State

- Feature-first Flutter structure remains intact: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Supabase is the source of truth for auth and persisted app data.
- `profiles` is the editable profile source of truth; provider metadata is only for seed/backfill.
- AI backend remains validation + generation only.
- Flutter persists `maps`, `map_nodes`, and `map_edges`.
- Flutter persists generated quizzes/questions/options and generated revision slide decks/slides.
- `main_map_screen.dart` still orchestrates the main workspace; note-generated maps open on a dedicated detail screen.
- Generated-map explainability remains node-driven and presentation-only after persistence:
  - backend prompt/output validation rejects vague provider edges before accepting generated output
  - `MapsRepository` stores generated edge evidence in edge metadata
  - `MapNodeModel` and `MapEdgeModel` expose safe evidence getters
  - `AiMapRepository` accepts generated evidence from direct fields or metadata so provider and fallback outputs reopen consistently
  - `GeneratedMapScreen` displays a two-step node preview and full Evidence Inspector for selected nodes and related edges
- PDF handling remains local/UI-side note preparation, with Supabase Storage used only to persist a saved source file and app-local cache used to speed later reader reopening on the same device/account.
- Current graph direction is still dot-first visuals with zoom-conditional labels; tag hub home graph edges are stronger while untagged fallback edges are weaker and dashed, multi-select active tag filters dim unrelated graph content rather than hiding it, and home graph positions/viewport persist locally on the device.

### Important Constraints

- Keep scope realistic for the FYP; avoid broad rewrites or architecture migration.
- Preserve `--dart-define` runtime config.
- Keep Supabase stream filtering/sorting client-side where chained `.stream(...)` filtering is unsupported.
- Preserve current node-map identity and existing graph/backend flow.
- Prefer scoped feature batches over parallel expansion.
- `.codex/` should remain uncommitted.
- Local note translation currently targets Android/iOS and the Android baseline is now `minSdk 24`.

### Impacted Files

- Core docs:
  - `README.md`
  - `docs/architecture-plan.md`
  - `docs/foundation-to-demo-checklist.md`
  - `backend/README.md`
  - `AGENT.md`
- Auth/presentation:
  - `lib/app/app_theme.dart`
  - `lib/features/auth/presentation/auth_gate.dart`
  - `lib/features/auth/presentation/auth_screen.dart`
  - `lib/features/auth/presentation/forgot_password_screen.dart`
  - `lib/features/auth/presentation/legal_document_screen.dart`
- Workspace/graph:
  - `lib/features/maps/presentation/main_map_screen.dart`
  - `lib/features/maps/presentation/main_graph_screen.dart`
  - `lib/features/maps/presentation/note_detail_graph_screen.dart`
  - `lib/features/maps/presentation/generated_map_screen.dart`
  - `lib/features/maps/presentation/map_evidence_details.dart`
- Notes/data:
  - `lib/features/notes/presentation/note_editor_screen.dart`
  - `lib/features/notes/data/notes_repository.dart`
  - `lib/features/notes/data/note_pdf_import_service.dart`
  - `lib/features/notes/data/note_translation_service.dart`
  - `lib/features/notes/data/note_pdf_export_service.dart`
- Map persistence/backend:
  - `lib/features/maps/data/maps_repository.dart`
  - `lib/features/maps/data/map_edge_model.dart`
  - `lib/features/maps/data/map_node_model.dart`
  - `backend/app/server.py`
  - `backend/tests/test_server.py`
- Quiz and slides:
  - `lib/features/ai/data/ai_quiz_repository.dart`
  - `lib/features/ai/data/ai_slides_repository.dart`
  - `lib/features/quiz/...`
  - `lib/features/slides/...`
  - `test/features/ai/data/ai_quiz_repository_test.dart`
  - `test/features/ai/data/ai_slides_repository_test.dart`
  - `test/features/quiz/data/quiz_repository_test.dart`
  - `test/features/slides/data/...`
- Dependency/config:
  - `pubspec.yaml`
  - `pubspec.lock`
  - `analysis_options.yaml`
  - `android/app/build.gradle.kts`
  - `third_party/pdf_text/...`
  - `lib/features/notes/data/note_pdf_local_cache_paths.dart`

### Next Recommended Steps

- Physically review active tag filtering on Android before proceeding to full tag management.
- Keep generated Flutter registrant churn unstaged unless intentionally refreshing platform files.
- Keep radial/orbital interaction ideas, direct edge tapping, conversational explanation, Drive ingestion, and broader export/sharing features out of the immediate roadmap unless explicitly approved.
