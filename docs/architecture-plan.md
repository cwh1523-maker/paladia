# Nexus Architecture Plan

Last updated: 2026-06-02

## Purpose

Define the stable architecture baseline for Nexus and keep future work scoped to FYP-ready delivery.

Core loop:
1. User signs in.
2. User creates/edits notes.
3. User generates a map from a note.
4. User reopens only their own notes/maps/profile data.

## Current Project State

- Feature-first Flutter structure is active: `lib/app`, `lib/core`, `lib/features`, `lib/shared`.
- Core features in use: `auth`, `notes`, `maps`, `ai`, `profile`.
- Supabase is the source of truth for auth and persistence.
- Supabase `profiles` is the app-owned source of truth for editable profile data.
- Auth provider metadata is used only to seed/backfill missing profile values.
- Google OAuth is implemented alongside email/password auth.
- Runtime config uses `--dart-define`:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
  - `AI_BACKEND_BASE_URL`
- Database schema and RLS for `profiles`, `notes`, `maps`, `map_nodes`, `map_edges` are applied (`docs/database-schema.sql`).
- Main graph and generated-map graph responsibilities are split into focused presentation components:
  - `MainGraphScreen`: note-title graph from notes stream
  - `NoteDetailGraphScreen`: generated map graph from `maps` + `map_nodes` + `map_edges`
- `main_map_screen.dart` still acts as the orchestration container for the main workspace experience.
- Startup/session timing mitigation was added to reduce first-load empty-state issues.
- Manual testing now suggests cold start and session restore are stable, but the original root cause was not conclusively reproduced.

## Data Flow (Current)

### Authentication and Persistence

- Flutter uses Supabase client directly for auth/session and CRUD on notes/maps graph data.

### AI Map Generation

1. Flutter (`AiMapRepository`) sends `note_id`, `title`, `content` to `POST /generate-map-from-note`.
2. Backend validates bearer token and verifies note ownership.
3. Backend returns structured `map_title`, `nodes`, `edges`.
4. Flutter persists the result through `MapsRepository` into:
   - `maps`
   - `map_nodes`
   - `map_edges`

## Hardening Baseline (Completed)

1. Duplicate-submit guard in note editor generation action.
2. Partial-write rollback in generated map persistence path.
3. Backend token validation + ownership checks on generation endpoint.
4. Lightweight endpoint logging (`request_id`, status, reason, elapsed ms, masked user, note id, node/edge counts on success).
5. Profile/session bootstrap now ensures a real profile row before entering the main workspace.

## Architecture Rules

- Keep feature-first boundaries intact.
- Avoid architecture migrations without explicit request.
- Keep map visuals minimalist (dot-first; labels conditional by zoom).
- Keep Supabase stream filtering/sorting client-side where chained `.stream(...)` filters are unsupported in this repo.

## Backend Contract (Current)

- Endpoint: `POST /generate-map-from-note`
- Required header: `Authorization: Bearer <supabase_access_token>`
- Backend env required:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
- Backend role: validation + generation only; Flutter persists graph rows.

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
- Step 10 Startup/session timing stabilization: in verification.

## Next Direction

1. Clean navigation structure as the workspace grows:
   - reduce duplicate entry points
   - clarify drawer vs bottom-bar responsibilities
2. Finish remaining core UX completeness:
   - loading/empty/error consistency checks
   - remaining copy and behavior cleanup
3. Add or finish evidence/reason presentation for generated map clarity without expanding overall architecture.
4. Plan the next AI-engine enhancement batch without changing the current architecture baseline prematurely.
5. Continue post-foundation polish in scoped batches only.

## Deferred Scope

- PDF/presentation export.
- Sharing/collaboration.
- Rich text or markdown editing.
- Offline editing.
