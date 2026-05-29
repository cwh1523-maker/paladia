# Nexus Architecture Plan

Last updated: 2026-05-29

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
- Runtime config uses `--dart-define`:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
  - `AI_BACKEND_BASE_URL`
- Database schema and RLS for `profiles`, `notes`, `maps`, `map_nodes`, `map_edges` are applied (`docs/database-schema.sql`).
- Main map experience currently runs dual-mode inside `main_map_screen.dart`:
  - Main mode: note-title graph from notes stream
  - Detail mode: generated map graph from `maps` + `map_nodes` + `map_edges`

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

## Next Direction

1. Verify hardening end-to-end (positive + negative auth/ownership cases).
2. Split dual-mode map screen into focused routes/screens:
   - `MainGraphScreen`
   - `NoteDetailGraphScreen`
3. Continue post-foundation enhancements in scoped batches only.

## Deferred Scope

- PDF/presentation export.
- Sharing/collaboration.
- Rich text or markdown editing.
- Offline editing.
