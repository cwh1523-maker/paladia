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
- Re-generating a map for the same note now replaces the previous generated map instead of creating duplicates.

### Current Architecture State

- Feature-first Flutter structure remains intact: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Supabase is the source of truth for auth and persisted app data.
- `profiles` is the editable profile source of truth; provider metadata is only for seed/backfill.
- AI backend remains validation + generation only.
- Flutter persists `maps`, `map_nodes`, and `map_edges`.
- `main_map_screen.dart` still orchestrates the main workspace; note-generated maps open on a dedicated detail screen.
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
- Notes/data:
  - `lib/features/notes/presentation/note_editor_screen.dart`
  - `lib/features/notes/data/notes_repository.dart`
  - `lib/features/notes/data/note_translation_service.dart`
  - `lib/features/notes/data/note_pdf_export_service.dart`
- Map persistence/backend:
  - `lib/features/maps/data/maps_repository.dart`
  - `backend/app/server.py`
  - `backend/tests/test_server.py`
- Dependency/config:
  - `pubspec.yaml`
  - `pubspec.lock`
  - `android/app/build.gradle.kts`

### Next Recommended Steps

- Do a final real-device pass on the refined note workspace:
  - rename/delete dialog feel
  - translate first-run model download flow
  - PDF export handoff
  - long pasted text in read mode
- Then choose one beyond-foundation slice only:
  - `PDF import -> note -> map`, or
  - `map -> quiz generation`
- Add or finish evidence/reason presentation for generated map clarity.
- Keep using the verification gate after meaningful changes:
  - `flutter analyze`
  - `flutter test`
