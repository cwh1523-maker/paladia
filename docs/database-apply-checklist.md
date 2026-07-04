# Database Apply Checklist

Use this checklist before applying `docs/database-schema.sql` to Supabase.

## Current Live Project Findings

Project ID:

- `dijfrhfmmxbvzfqpvlvf`

Current database state found during Step 2:

- `public.profiles` already exists.
- `public.profiles` has 3 rows.
- Row Level Security is enabled on `public.profiles`.
- No RLS policies currently exist.
- No Supabase migrations are currently recorded.
- No Edge Functions currently exist.
- The Supabase CLI is not installed locally on this machine.

Because there is already live profile data, the schema is written to preserve existing rows.

## Files Created

- `docs/database-schema.sql`

This file defines:

- `profiles`
- `notes`
- `maps`
- `map_nodes`
- `map_edges`
- Updated timestamp triggers
- Signup profile trigger
- Row Level Security policies
- Authenticated Data API grants

## Before Applying

Check these points first:

- You are comfortable preserving the existing `profiles` table.
- You do not need anonymous users to access app tables.
- Notes should be private per user.
- Maps should be private per user.
- Map nodes and edges should only be accessible through owned maps.
- Google sign-in is not required before this schema is applied.

## Apply Options

Option A: Ask Codex to apply it.

- Codex can apply this through the Supabase connector.
- This changes the live Supabase database.
- After applying, Codex should run read-only verification queries.

Option B: Apply it yourself in Supabase.

1. Open Supabase Dashboard.
2. Select project `dijfrhfmmxbvzfqpvlvf`.
3. Open SQL Editor.
4. Paste the contents of `docs/database-schema.sql`.
5. Run the SQL.

## Verification After Applying

Status: verified on 2026-05-26.

Follow-up schema note:

- `map_edges.metadata jsonb not null default '{}'::jsonb` was added later for generated edge evidence and verified in the live Supabase project on 2026-06-12.
- `tags` and `note_tags` were added later for note-content `[[tag]]` relationships and verified in the live Supabase project on 2026-07-03.
- Tag rename/delete RPCs (`public.rename_note_tag`, `public.delete_note_tag`) were added later for atomic tag mutations and verified in the live Supabase project on 2026-07-04.

After applying, verify:

- The five public tables exist. Verified.
- RLS is enabled on all five public tables. Verified.
- Policies exist for all five public tables. Verified.
- `anon` has no table access to app data. Verified.
- `authenticated` has the intended table access. Verified.
- Existing profile rows are still present. Verified.
- New user signup creates a profile row. Trigger exists; final behavior should be tested with the next real signup.
- Tag schema is live:
  - `public.tags` exists with RLS enabled. Verified 2026-07-03.
  - `public.note_tags` exists with RLS enabled. Verified 2026-07-03.
  - `authenticated` has the intended tag and join-table grants. Verified 2026-07-03.
  - `anon` has no tag or join-table access. Verified 2026-07-03.
  - Ownership policies exist for tag and join-table select/insert/delete paths. Verified 2026-07-03.
  - `tags_owner_normalized_name_unique` is present for case-insensitive tag identity. Verified 2026-07-03.
  - Tag mutation RPCs are guarded `security definer` functions with explicit `auth.uid()` ownership checks; `authenticated` can execute them and `anon` cannot. Verified 2026-07-04.
  - Tag mutation helpers reject empty, malformed, and nested-path tags, and content replacement smoke checks pass. Verified 2026-07-04.

## Do Not Do Yet

Do not add AI map generation yet.

Do not add PDF import/export yet.

Do not build more mock screens before connecting notes to real data.
