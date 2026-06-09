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

## Current Status

- Core auth, notes, graph persistence, and map rendering are implemented.
- Profile flow is backed by Supabase and supports Google OAuth.
- Foundation verification on a normal local runtime has been completed across happy-path, negative auth, negative ownership, and partial-write-failure scenarios.
- Local verification now also includes a clean `flutter analyze` run and a passing `flutter test` suite (`9` tests passed).
- Auth flow UI has been polished across sign in, registration, reset password, auth bootstrap, and legal screens.
- Startup/session restore behavior appears stable in current manual testing, though the original root cause was not conclusively reproduced.
- Workspace shell has been refined with a clearer drawer/bottom-bar split, in-app reachability indicators, and presentation-only graph/dashboard polish.
- The note experience now uses a source-centered workspace with `Sources`, `Notes`, and `Studio` ownership.
- The note workspace now includes a lighter bottom bar, read-vs-edit mode, and functional note actions for rename, duplicate, translate, export as PDF, and delete.
- Generated maps now open on a dedicated map detail screen instead of competing with the main workspace chrome.
- Regenerating a map for the same note now replaces the prior generated map for that note instead of accumulating duplicate map rows.
- The AI integration path is live, but the current generation logic remains MVP-level and should not yet be treated as advanced concept reasoning.
- Local note translation currently targets Android/iOS and the current mobile build baseline is now `minSdk 24`.
