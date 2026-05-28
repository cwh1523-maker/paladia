# Nexus Architecture Plan

Last updated: 2026-05-26

## Purpose

This document is the foundation plan for Nexus before adding more features. It should guide the next steps for database design, authentication, app navigation, folder structure, and feature work.

Nexus is a Flutter app backed by Supabase. The first stable version should focus on a small working loop:

1. A user creates an account or signs in.
2. The user creates and edits notes.
3. The user generates or edits a visual map from a note.
4. The user can return later and see only their own notes, maps, and profile data.

## Current Project State

The project currently has:

- A Flutter app shell.
- Supabase initialization in `lib/main.dart`.
- An auth gate in `lib/auth_gate.dart`.
- Login, signup, and password reset screens.
- Prototype screens for map workspace, notes directory, note editor, and profile.

The project does not yet have:

- A committed database schema.
- Supabase migrations.
- Row Level Security policies.
- A data/repository layer between screens and Supabase.
- Real notes/maps persistence.
- A stable route structure.
- Reusable UI components.
- Environment-based Supabase configuration.

## Architecture Goals

- Keep screens focused on UI and user interaction.
- Keep Supabase calls in feature data layers, not directly inside widgets.
- Use Supabase Auth for identity.
- Use Row Level Security on every public table.
- Avoid custom API routes until they are needed.
- Use a Python Flask backend for AI work so the implementation matches the FYP proposal.
- Keep private Gemini keys out of the Flutter app.
- Build one complete feature at a time, starting with notes.

## User Flows

### Authentication

1. User opens app.
2. App checks current Supabase session.
3. If no session exists, show login/signup.
4. User signs up with email and password.
5. Supabase creates the auth user.
6. App creates or loads the matching profile.
7. Authenticated user enters the main workspace.
8. User can sign out from the drawer/profile area.

### Password Reset

1. User taps forgot password.
2. User enters email.
3. Supabase sends recovery email/OTP.
4. User verifies recovery code.
5. User enters new password.
6. App signs user out and returns to login.

### Notes

1. User opens notes directory.
2. App fetches the user's notes.
3. User creates a note.
4. App inserts a note row owned by the current user.
5. User edits title/content/category/pinned state.
6. App saves changes to Supabase.
7. User can archive or delete a note later.

### Maps

1. User opens a note.
2. User taps generate map.
3. App sends the note ID to a server-side function.
4. Server function reads the note, creates a map, creates nodes and edges, then returns the map ID.
5. App opens the map workspace.
6. User can edit node positions, labels, and relationships.

### Profile

1. User opens profile.
2. App loads the user's profile row and lightweight activity stats.
3. User edits display name/avatar later.
4. App updates only that user's profile data.

## Database Schema Draft

All tables below should use `created_at` and `updated_at`. Tables in the public schema must have Row Level Security enabled.

### `profiles`

Stores app-level user profile data. Authentication still lives in `auth.users`.

Columns:

- `id uuid primary key references auth.users(id) on delete cascade`
- `display_name text`
- `avatar_url text`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

Access model:

- Users can read their own profile.
- Users can update their own profile.
- Profile creation should happen automatically after signup or through an app-controlled insert.

### `notes`

Stores user note content.

Columns:

- `id uuid primary key default gen_random_uuid()`
- `owner_id uuid not null references auth.users(id) on delete cascade`
- `title text not null`
- `content text not null default ''`
- `category text`
- `is_pinned boolean not null default false`
- `archived_at timestamptz`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

Access model:

- Users can create notes where `owner_id` is their own user ID.
- Users can read, update, and delete only their own notes.

### `maps`

Stores visual maps generated from or linked to notes.

Columns:

- `id uuid primary key default gen_random_uuid()`
- `owner_id uuid not null references auth.users(id) on delete cascade`
- `source_note_id uuid references notes(id) on delete set null`
- `title text not null`
- `is_pinned boolean not null default false`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

Access model:

- Users can create maps for themselves.
- Users can read, update, and delete only their own maps.
- Map access should also verify ownership of the source note when a note is linked.

### `map_nodes`

Stores nodes inside a map.

Columns:

- `id uuid primary key default gen_random_uuid()`
- `map_id uuid not null references maps(id) on delete cascade`
- `label text not null`
- `body text`
- `node_type text not null default 'concept'`
- `x double precision not null default 0`
- `y double precision not null default 0`
- `metadata jsonb not null default '{}'::jsonb`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

Access model:

- Users can access a node only if they own the parent map.

### `map_edges`

Stores relationships between map nodes.

Columns:

- `id uuid primary key default gen_random_uuid()`
- `map_id uuid not null references maps(id) on delete cascade`
- `source_node_id uuid not null references map_nodes(id) on delete cascade`
- `target_node_id uuid not null references map_nodes(id) on delete cascade`
- `label text`
- `edge_type text not null default 'related'`
- `created_at timestamptz not null default now()`
- `updated_at timestamptz not null default now()`

Access model:

- Users can access an edge only if they own the parent map.
- Edge source and target nodes must belong to the same map.

### Later Tables

These should wait until the core notes/maps loop works:

- `attachments` for PDFs/images/files.
- `ai_jobs` for long-running AI generation status.
- `study_sessions` for streaks/activity.
- `shared_maps` if collaboration or public sharing becomes part of the scope.

## Supabase Security Rules

Rules for the first schema migration:

- Enable Row Level Security on every public table.
- Use `to authenticated` in policies.
- Use `auth.uid()` only for ownership checks.
- Do not rely on user-editable metadata for authorization.
- Add a SELECT policy before expecting UPDATE to work.
- Confirm whether the project exposes new tables to the Data API automatically. New Supabase behavior may require explicit grants or table exposure settings.
- Never place a `service_role` key or secret key in Flutter code.

## API and Backend Plan

### Direct Supabase Client Calls

Use direct Supabase calls from Flutter for:

- Loading the current user session.
- Creating, reading, updating, and deleting notes.
- Loading maps and map details.
- Updating node positions and labels.
- Loading profile data.

### Python Flask AI Backend

Use a Flask backend for:

- AI map generation from note content.
- PDF import or extraction.
- PDF export if it requires server-side processing.
- Presentation export if it requires server-side slide generation.
- Any feature that needs private API keys.

Planned backend endpoints:

- `POST /generate-map-from-note`
- `POST /import-pdf-note`
- `POST /export-note-pdf`
- `POST /generate-presentation`

The Flask backend should accept the user's Supabase auth token, validate ownership before reading or writing data, and return small structured responses. Supabase Edge Functions remain an optional future alternative, but they are not the main FYP backend path.

## Flutter Folder Structure

Target structure:

```text
lib/
  app/
    nexus_app.dart
    app_router.dart
    app_theme.dart
  core/
    config/
      env.dart
    supabase/
      supabase_client_provider.dart
    errors/
      app_exception.dart
  features/
    auth/
      data/
        auth_repository.dart
      presentation/
        auth_gate.dart
        auth_screen.dart
        forgot_password_screen.dart
    notes/
      data/
        note_model.dart
        notes_repository.dart
      presentation/
        notes_directory_screen.dart
        note_editor_screen.dart
        widgets/
          note_card.dart
    maps/
      data/
        map_model.dart
        map_node_model.dart
        map_edge_model.dart
        maps_repository.dart
      presentation/
        main_map_screen.dart
        widgets/
          map_canvas.dart
          map_node_widget.dart
          map_toolbar.dart
    ai/
      data/
        ai_map_repository.dart
      presentation/
        ai_verdict_panel.dart
    profile/
      data/
        profile_model.dart
        profile_repository.dart
      presentation/
        profile_screen.dart
  shared/
    widgets/
      loading_view.dart
      error_view.dart
      empty_state.dart
```

This structure can be introduced gradually. Do not move every file at once unless tests and imports are updated in the same step.

## Component Structure

Shared components:

- `LoadingView`
- `ErrorView`
- `EmptyState`
- `NexusScaffold` if repeated page chrome appears.

Notes components:

- `NoteCard`
- `NotesSortMenu`
- `NoteEditorToolbar`

Map components:

- `MapCanvas`
- `MapNodeWidget`
- `MapEdgePainter`
- `MapToolbar`
- `MapDashboardSheet`

Auth components:

- `AuthForm`
- `PasswordField`
- `TermsCheckbox`

Keep these components simple. Extract a component only when a screen is getting hard to read or the component is reused.

## Authentication Flow

Implementation target:

1. `main.dart` initializes Flutter and Supabase.
2. `NexusApp` owns `MaterialApp`.
3. `AuthGate` listens to Supabase auth state.
4. Signed-out users see auth screens.
5. Signed-in users enter the app shell.
6. After signup, app ensures a `profiles` row exists.
7. Sign out returns the user to auth screens.

Near-term auth cleanup:

- Move Supabase URL/key out of `main.dart`.
- Replace placeholder terms link.
- Decide whether email confirmation is required.
- Fix copy mismatch in password reset screen where one line says 8-digit code but validation expects 6 digits.
- Implement Google sign-in only after email/password is stable.

## Routing Plan

Initial routes:

- `/auth`
- `/forgot-password`
- `/home`
- `/notes`
- `/notes/new`
- `/notes/:id`
- `/maps/:id`
- `/profile`

Use simple Flutter navigation first. A router package can be added later if route complexity increases.

## Build Order

### Step 1: Architecture Plan

Status: completed.

Deliverable:

- This document.

### Step 2: Database Schema

Status: applied and verified.

Deliverable:

- SQL schema file for `profiles`, `notes`, `maps`, `map_nodes`, and `map_edges`.
- RLS policies for each table.
- Apply checklist for the live Supabase project.

### Step 3: App Structure

Status: completed.

Deliverable:

- Move files into the target feature folders.
- Keep behavior the same.
- Fix broken imports.

### Step 4: Auth Cleanup

Deliverable:

- Auth repository.
- Environment-based Supabase config.
- Profile creation/loading flow.
- Password reset copy fix.

### Step 5: Real Notes

Deliverable:

- Notes repository.
- Note model.
- Notes list loads from Supabase.
- Note editor creates and updates real notes.

### Step 6: Real Maps

Deliverable:

- Maps repository.
- Map models.
- Map workspace loads real map data.
- User can update node positions.

### Step 7: AI Map Generation

Deliverable:

- Flask `POST /generate-map-from-note` endpoint.
- Flutter call from note editor.
- Generated map saved to database.

### Step 8: Stretch Exports

Deliverable:

- Optional PDF export.
- Optional presentation export from verdict/reasoning.
- Optional Canva-ready slide outline.

## Decisions To Make Later

- Whether notes support rich text, Markdown, or plain text first.
- Whether maps are always linked to a note or can exist independently.
- Whether sharing/collaboration is in MVP.
- Whether file attachments are required for FYP scope.
- Whether local offline editing is needed.

## Sources Checked

- Supabase Auth documentation: https://supabase.com/docs/guides/auth
- Supabase password auth documentation: https://supabase.com/docs/guides/auth/passwords
- Supabase Row Level Security documentation: https://supabase.com/docs/guides/auth/auth-row-level-security
- Supabase Edge Functions documentation: https://supabase.com/docs/guides/functions
- Supabase Flutter quickstart notes on publishable keys: https://supabase.com/docs/guides/getting-started/quickstarts/flutter
- Supabase changelog note on public table Data API exposure changes: https://supabase.com/changelog
