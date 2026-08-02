# Paladia

Paladia is a Flutter-based Final Year Project study workspace. It helps students turn source material into organised notes, evidence-backed concept maps, revision quizzes, and slide decks that can be reopened and refined later.

[View the Paladia portfolio](https://paladia-portfolio.pages.dev/)

| PDF source import | Evidence-backed concept map |
| --- | --- |
| <img src="assets/screenshots/pdf-import.jpg" alt="Paladia importing a PDF source" width="250" /> | <img src="assets/screenshots/evidence-map.png" alt="Paladia concept map with an evidence inspector" width="250" /> |

> **Naming note:** Paladia is the public product name. Existing internal package, asset, and source identifiers retain `nexus` to avoid an unnecessary late-stage code migration.

## Capabilities

- Create and refine study notes, including PDF import, page-level source reading, and append/replace extraction into the note draft.
- Generate and reopen source-backed concept maps with node and connection evidence inspection.
- Generate revision quizzes with answer selection, scoring, explanations, and source snippets.
- Generate revision slide decks with evidence, Canva handoff, and editable `.pptx` export.
- Organise notes with persistent tags and explore their relationships through the home graph.
- Sign in with email/password or Google OAuth, with profile and workspace data persisted per user.

## Technology Stack

- Flutter mobile client
- Supabase for authentication and persistence
- Python Flask backend for validated generation requests, structured output, and deterministic fallback support

## Core Workflow

1. The student signs in and opens a note workspace.
2. They create or refine notes, optionally importing PDF source material.
3. Paladia sends the selected note/source payload to the backend with the authenticated session.
4. The backend validates the request and returns structured study output.
5. Paladia saves and reopens generated maps, quizzes, or revision slide decks within the workspace.

## Local Development

Runtime credentials are intentionally not included in this repository. Supply your own Supabase project values and backend URL when running the prototype locally.

### Flutter

Provide runtime configuration through `--dart-define`:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<your-supabase-url> `
  --dart-define=SUPABASE_ANON_KEY=<your-supabase-anon-key> `
  --dart-define=AI_BACKEND_BASE_URL=<your-backend-url>
```

### Backend

```powershell
cd backend
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
$env:SUPABASE_URL="<your-supabase-url>"
$env:SUPABASE_ANON_KEY="<your-supabase-anon-key>"
python -m app.main
```

For additional backend configuration, including the optional provider configuration, see [`backend/README.md`](backend/README.md).

## Validation

On 2 August 2026, the current checkout passed `flutter analyze` with no issues and `flutter test` with 105 passing tests. This demonstrates defined functional workflows and automated checks; it does not claim measured learning-outcome improvement or guaranteed AI accuracy.

## Documentation

- FYP scope: [`docs/fyp-scope.md`](docs/fyp-scope.md)
- Architecture: [`docs/architecture-plan.md`](docs/architecture-plan.md)
- Evidence-map demo walkthrough: [`docs/map-evidence-demo-walkthrough.md`](docs/map-evidence-demo-walkthrough.md)
- Google OAuth and profile behaviour: [`docs/google-auth-profile-setup.md`](docs/google-auth-profile-setup.md)
- Database rollout reference: [`docs/database-apply-checklist.md`](docs/database-apply-checklist.md)

## Project Status

Paladia is an FYP prototype. It is intended for assessed demonstration and further refinement rather than production deployment.
