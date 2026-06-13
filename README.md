# Nexus

Nexus is a Flutter-based FYP application for visual sensemaking. It helps a student turn dense study material into structured notes and interactive node maps that can be reopened, explored, and refined later.

## Current Stack

- Flutter mobile client
- Supabase for auth and persistence
- Python Flask backend for AI generation and validation

## Current Core Flow

1. User signs in with email/password or Google OAuth.
2. User opens a note workspace with `Sources`, `Notes`, and `Studio` tabs.
3. User writes or edits the source note in the `Notes` tab.
4. Flutter sends the note payload and bearer token to the AI backend from `Studio`.
5. Backend validates the token and note ownership, then returns structured map data.
6. Flutter persists the generated map, nodes, and edges to Supabase.
7. User reopens generated maps from the note workspace or main workspace, and views them on a dedicated map detail screen.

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
- Local tooling verification is clean: `flutter analyze` passes and `flutter test` passes (`9` tests).
- Google OAuth, profile persistence, auth bootstrap, and recovery-session cleanup are working.
- Workspace shell and auth flow UI have been polished without changing the core data contracts.
- Note workspace now uses `Sources`, `Notes`, and `Studio`, with read/edit mode, refined note actions, translation, PDF export, and dedicated generated-map viewing.
- PDF import is implemented for mobile-supported platforms through the vendored `third_party/pdf_text` package path, with source-only linking, full extract append/replace, page-level reading, page-level append/replace into the note draft, and storage-backed source reopening after save.
- The source reader has been refined into a dedicated full-screen document-viewer style flow with fixed page navigation/actions, jump-to-page, scroll reset on page change, clearer loading copy for long PDF names, durable same-device reader cache, and reader/import state sync after background completion.
- Re-generating a map for the same note now replaces the previous generated map instead of creating duplicates.
- Generated maps now preserve and display explainability evidence:
  - edge evidence is persisted in `map_edges.metadata.evidence`
  - node evidence is read from `map_nodes.metadata.evidence`
  - tapping a generated-map node opens a read-only evidence sheet with node details and related connection evidence
  - the selected node is highlighted while the evidence sheet is open

### Current Architecture State

- Feature-first Flutter structure remains intact: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Supabase is the source of truth for auth and persisted app data.
- `profiles` is the editable profile source of truth; provider metadata is only for seed/backfill.
- AI backend remains validation + generation only.
- Flutter persists `maps`, `map_nodes`, and `map_edges`.
- `main_map_screen.dart` still orchestrates the main workspace; note-generated maps open on a dedicated detail screen.
- Generated-map explainability remains node-driven and presentation-only after persistence:
  - `MapsRepository` stores generated edge evidence in edge metadata
  - `MapNodeModel` and `MapEdgeModel` expose safe evidence getters
  - `GeneratedMapScreen` displays a read-only evidence bottom sheet for selected nodes and related edges
- PDF handling remains local/UI-side note preparation, with Supabase Storage used only to persist a saved source file and app-local cache used to speed later reader reopening on the same device/account.
- Current graph direction is still dot-first visuals with zoom-conditional labels.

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
- Dependency/config:
  - `pubspec.yaml`
  - `pubspec.lock`
  - `analysis_options.yaml`
  - `android/app/build.gradle.kts`
  - `third_party/pdf_text/...`
  - `lib/features/notes/data/note_pdf_local_cache_paths.dart`

### Next Recommended Steps

- Decide whether to do one more focused source-reader polish pass before broader UI follow-up:
  - push the reader further toward a professional PDF-viewer feel
  - trim dock density if needed after device review
  - keep reviewing jump-to-page and page-navigation ergonomics on a real device
- Then do the two queued note-workspace visual follow-up passes:
  - compress Notes tab chrome so the editor gets more vertical space
  - finish visual differentiation across `Sources`, `Notes`, and `Studio`
- Keep the dedicated Maps Library/management screen deferred for now; revisit it only if the workspace drawer becomes too crowded in real usage.
- After the note/PDF workflow feels locked, return to the next beyond-foundation product direction rather than broadening note UI indefinitely.
- For explainability, next small slice should improve demo readability without expanding architecture, such as a compact evidence walkthrough note or supervisor-facing demo script.
- Keep using the verification gate after meaningful changes:
  - `flutter analyze lib/features/notes`
  - `flutter test`
