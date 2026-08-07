-- Nexus foundation database schema
-- Project: dijfrhfmmxbvzfqpvlvf
-- Created: 2026-05-26
--
-- Review this file before applying it to Supabase.
-- It is written to preserve the existing public.profiles table and its data.

begin;

-- Supabase commonly installs pgcrypto in the extensions schema.
-- gen_random_uuid() is used for app-owned records.
create extension if not exists pgcrypto with schema extensions;

-- Private helper schema for trigger functions that should not be exposed
-- through the public Data API.
create schema if not exists private;
revoke all on schema private from public;
revoke all on schema private from anon;
revoke all on schema private from authenticated;

-- Shared timestamp trigger.
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = timezone('utc'::text, now());
  return new;
end;
$$;

create or replace function private.regex_escape(value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  result text := '';
  current_char text;
  index integer;
begin
  if value is null then
    return null;
  end if;

  for index in 1..char_length(value) loop
    current_char := substr(value, index, 1);
    if current_char in ('\', '.', '^', '$', '|', '?', '*', '+', '(', ')', '{', '}', '[', ']') then
      result := result || '\' || current_char;
    else
      result := result || current_char;
    end if;
  end loop;

  return result;
end;
$$;

create or replace function private.normalize_tag_name(value text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  trimmed text;
begin
  trimmed := btrim(coalesce(value, ''));

  if trimmed = ''
    or trimmed like '%/%'
    or strpos(trimmed, chr(92)) > 0
    or trimmed like '%[%'
    or trimmed like '%]%'
    or trimmed like '%' || chr(10) || '%'
    or trimmed like '%' || chr(13) || '%'
  then
    return null;
  end if;

  return lower(trimmed);
end;
$$;

revoke execute on function private.regex_escape(text) from public;
revoke execute on function private.normalize_tag_name(text) from public;
grant usage on schema private to authenticated;
grant execute on function private.regex_escape(text) to authenticated;
grant execute on function private.normalize_tag_name(text) to authenticated;

-- App profile rows. Supabase Auth remains the source of truth for identity.
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text,
  avatar_url text,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now())
);

alter table public.profiles
  add column if not exists email text,
  add column if not exists display_name text,
  add column if not exists avatar_url text,
  add column if not exists created_at timestamptz,
  add column if not exists updated_at timestamptz;

update public.profiles
set
  created_at = coalesce(created_at, timezone('utc'::text, now())),
  updated_at = coalesce(updated_at, created_at, timezone('utc'::text, now()));

alter table public.profiles
  alter column created_at set default timezone('utc'::text, now()),
  alter column created_at set not null,
  alter column updated_at set default timezone('utc'::text, now()),
  alter column updated_at set not null;

-- Backfill emails for any existing profile rows created before this schema.
update public.profiles as p
set email = u.email
from auth.users as u
where p.id = u.id
  and p.email is null;

-- Create/update a profile automatically when a user signs up.
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, display_name, avatar_url)
  values (
    new.id,
    new.email,
    coalesce(
      new.raw_user_meta_data ->> 'display_name',
      new.raw_user_meta_data ->> 'full_name'
    ),
    new.raw_user_meta_data ->> 'avatar_url'
  )
  on conflict (id) do update
  set
    email = excluded.email,
    updated_at = timezone('utc'::text, now())
  where public.profiles.email is distinct from excluded.email;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function private.handle_new_user();

create table if not exists public.notes (
  id uuid primary key default extensions.gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  content text not null default '',
  category text,
  pdf_source_bucket text,
  pdf_source_path text,
  pdf_source_file_name text,
  pdf_source_page_count integer,
  is_pinned boolean not null default false,
  archived_at timestamptz,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now())
);

create table if not exists public.tags (
  id uuid primary key default extensions.gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  name text not null,
  normalized_name text not null,
  color_key text,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint tags_name_not_blank check (btrim(name) <> ''),
  constraint tags_normalized_name_not_blank check (btrim(normalized_name) <> ''),
  constraint tags_color_key_valid check (
    color_key is null or color_key in ('sage', 'clay', 'violet', 'blue_grey', 'sand')
  ),
  constraint tags_owner_normalized_name_unique unique (owner_id, normalized_name)
);

create table if not exists public.note_tags (
  note_id uuid not null references public.notes(id) on delete cascade,
  tag_id uuid not null references public.tags(id) on delete cascade,
  created_at timestamptz not null default timezone('utc'::text, now()),
  primary key (note_id, tag_id)
);

create table if not exists public.maps (
  id uuid primary key default extensions.gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  source_note_id uuid references public.notes(id) on delete set null,
  title text not null,
  is_pinned boolean not null default false,
  is_title_custom boolean not null default false,
  archived_at timestamptz,
  archived_with_note_id uuid references public.notes(id) on delete set null,
  generation_mode text,
  generation_model text,
  generation_fallback_reason text,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint maps_archived_with_note_requires_archive check (
    archived_with_note_id is null or archived_at is not null
  ),
  constraint maps_generation_mode_check check (
    generation_mode is null or generation_mode in ('provider', 'deterministic_fallback')
  )
);

create table if not exists public.map_nodes (
  id uuid primary key default extensions.gen_random_uuid(),
  map_id uuid not null references public.maps(id) on delete cascade,
  label text not null,
  body text,
  node_type text not null default 'concept',
  x double precision not null default 0,
  y double precision not null default 0,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint map_nodes_id_map_id_unique unique (id, map_id)
);

-- Archive a note and the currently active maps created from it together.
-- A map that was independently archived keeps a null archived_with_note_id and
-- is therefore not restored just because its source note is restored later.
create or replace function public.archive_note_with_outputs(target_note_id uuid)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  archived_timestamp timestamptz := timezone('utc'::text, now());
begin
  update public.notes
  set archived_at = archived_timestamp
  where id = target_note_id
    and owner_id = (select auth.uid());

  if not found then
    raise exception 'Note was not found or is not owned by the current user.';
  end if;

  update public.maps
  set
    archived_at = archived_timestamp,
    archived_with_note_id = target_note_id
  where source_note_id = target_note_id
    and owner_id = (select auth.uid())
    and archived_at is null;
end;
$$;

create or replace function public.restore_note_with_outputs(target_note_id uuid)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  update public.notes
  set archived_at = null
  where id = target_note_id
    and owner_id = (select auth.uid());

  if not found then
    raise exception 'Note was not found or is not owned by the current user.';
  end if;

  update public.maps
  set
    archived_at = null,
    archived_with_note_id = null
  where archived_with_note_id = target_note_id
    and owner_id = (select auth.uid());
end;
$$;

create table if not exists public.map_edges (
  id uuid primary key default extensions.gen_random_uuid(),
  map_id uuid not null references public.maps(id) on delete cascade,
  source_node_id uuid not null,
  target_node_id uuid not null,
  label text,
  edge_type text not null default 'related',
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint map_edges_source_node_same_map
    foreign key (source_node_id, map_id)
    references public.map_nodes(id, map_id)
    on delete cascade,
  constraint map_edges_target_node_same_map
    foreign key (target_node_id, map_id)
    references public.map_nodes(id, map_id)
    on delete cascade,
  constraint map_edges_no_self_loop
    check (source_node_id <> target_node_id)
);

alter table public.map_edges
  add column if not exists metadata jsonb not null default '{}'::jsonb;

create table if not exists public.quizzes (
  id uuid primary key default extensions.gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  source_note_id uuid references public.notes(id) on delete cascade,
  title text not null,
  source_mode text not null default 'note',
  source_summary text,
  source_warning text,
  generation_mode text,
  generation_model text,
  generation_fallback_reason text,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint quizzes_generation_mode_check check (
    generation_mode is null or generation_mode in ('provider', 'deterministic_fallback')
  )
);

create table if not exists public.quiz_questions (
  id uuid primary key default extensions.gen_random_uuid(),
  quiz_id uuid not null references public.quizzes(id) on delete cascade,
  position integer not null,
  question_type text not null,
  prompt text not null,
  difficulty text not null default 'university_revision',
  correct_option_key text not null,
  explanation text not null,
  source_snippet text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint quiz_questions_position_positive check (position > 0),
  constraint quiz_questions_type_check check (
    question_type in ('multiple_choice', 'true_false')
  )
);

create table if not exists public.quiz_question_options (
  id uuid primary key default extensions.gen_random_uuid(),
  question_id uuid not null references public.quiz_questions(id) on delete cascade,
  position integer not null,
  option_key text not null,
  text text not null,
  is_correct boolean not null default false,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint quiz_question_options_position_positive check (position > 0),
  constraint quiz_question_options_key_not_blank check (btrim(option_key) <> '')
);

create table if not exists public.slide_decks (
  id uuid primary key default extensions.gen_random_uuid(),
  owner_id uuid not null references auth.users(id) on delete cascade,
  source_note_id uuid references public.notes(id) on delete cascade,
  title text not null,
  style text not null default 'clean_light',
  source_mode text not null default 'note',
  source_summary text,
  source_warning text,
  include_evidence boolean not null default true,
  canva_outline text,
  generation_mode text,
  generation_model text,
  generation_fallback_reason text,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint slide_decks_style_check check (
    style in ('clean_light', 'dark_minimalist', 'neutral_simple')
  ),
  constraint slide_decks_generation_mode_check check (
    generation_mode is null or generation_mode in ('provider', 'deterministic_fallback')
  )
);

create table if not exists public.slide_deck_slides (
  id uuid primary key default extensions.gen_random_uuid(),
  deck_id uuid not null references public.slide_decks(id) on delete cascade,
  position integer not null,
  layout_type text not null default 'concept_cards',
  title text not null,
  learning_goal text not null,
  bullets jsonb not null default '[]'::jsonb,
  study_notes text,
  memory_hook text,
  self_check_questions jsonb not null default '[]'::jsonb,
  evidence_snippets jsonb not null default '[]'::jsonb,
  canva_layout_hint text,
  is_deleted boolean not null default false,
  deleted_at timestamptz,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default timezone('utc'::text, now()),
  updated_at timestamptz not null default timezone('utc'::text, now()),
  constraint slide_deck_slides_position_positive check (position > 0),
  constraint slide_deck_slides_layout_check check (
    layout_type in (
      'title_focus',
      'concept_cards',
      'relationship_flow',
      'process_steps',
      'comparison_table',
      'example_application',
      'revision_check',
      'summary'
    )
  ),
  constraint slide_deck_slides_bullets_array check (jsonb_typeof(bullets) = 'array'),
  constraint slide_deck_slides_self_check_array check (
    jsonb_typeof(self_check_questions) = 'array'
  ),
  constraint slide_deck_slides_evidence_array check (
    jsonb_typeof(evidence_snippets) = 'array'
  )
);

-- Helpful indexes for ownership filtering and map loading.
create index if not exists profiles_email_idx on public.profiles(email);
create index if not exists notes_owner_updated_idx on public.notes(owner_id, updated_at desc);
create index if not exists notes_owner_pinned_idx on public.notes(owner_id, is_pinned);
create index if not exists notes_owner_archived_idx
  on public.notes(owner_id, archived_at desc)
  where archived_at is not null;
create index if not exists notes_pdf_source_path_idx on public.notes(pdf_source_path)
  where pdf_source_path is not null;
create index if not exists tags_owner_name_idx on public.tags(owner_id, name);
create index if not exists note_tags_tag_idx on public.note_tags(tag_id);
create index if not exists maps_owner_updated_idx on public.maps(owner_id, updated_at desc);
create index if not exists maps_source_note_idx on public.maps(source_note_id);
create index if not exists maps_owner_archived_idx
  on public.maps(owner_id, archived_at desc)
  where archived_at is not null;
create index if not exists maps_archived_with_note_idx
  on public.maps(archived_with_note_id)
  where archived_with_note_id is not null;
create index if not exists map_nodes_map_idx on public.map_nodes(map_id);
create index if not exists map_edges_map_idx on public.map_edges(map_id);
create index if not exists map_edges_source_idx on public.map_edges(source_node_id);
create index if not exists map_edges_target_idx on public.map_edges(target_node_id);
create index if not exists quizzes_owner_updated_idx on public.quizzes(owner_id, updated_at desc);
create index if not exists quizzes_source_note_idx on public.quizzes(source_note_id);
create index if not exists quiz_questions_quiz_position_idx
  on public.quiz_questions(quiz_id, position);
create index if not exists quiz_question_options_question_position_idx
  on public.quiz_question_options(question_id, position);
create index if not exists slide_decks_owner_updated_idx
  on public.slide_decks(owner_id, updated_at desc);
create index if not exists slide_decks_source_note_idx
  on public.slide_decks(source_note_id);
create index if not exists slide_deck_slides_deck_position_idx
  on public.slide_deck_slides(deck_id, position);
create index if not exists slide_deck_slides_deck_deleted_idx
  on public.slide_deck_slides(deck_id, is_deleted, position);

-- Keep updated_at current.
drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at
before update on public.profiles
for each row execute function private.set_updated_at();

drop trigger if exists set_notes_updated_at on public.notes;
create trigger set_notes_updated_at
before update on public.notes
for each row execute function private.set_updated_at();

drop trigger if exists set_tags_updated_at on public.tags;
create trigger set_tags_updated_at
before update on public.tags
for each row execute function private.set_updated_at();

drop trigger if exists set_maps_updated_at on public.maps;
create trigger set_maps_updated_at
before update on public.maps
for each row execute function private.set_updated_at();

drop trigger if exists set_map_nodes_updated_at on public.map_nodes;
create trigger set_map_nodes_updated_at
before update on public.map_nodes
for each row execute function private.set_updated_at();

drop trigger if exists set_map_edges_updated_at on public.map_edges;
create trigger set_map_edges_updated_at
before update on public.map_edges
for each row execute function private.set_updated_at();

drop trigger if exists set_quizzes_updated_at on public.quizzes;
create trigger set_quizzes_updated_at
before update on public.quizzes
for each row execute function private.set_updated_at();

drop trigger if exists set_quiz_questions_updated_at on public.quiz_questions;
create trigger set_quiz_questions_updated_at
before update on public.quiz_questions
for each row execute function private.set_updated_at();

drop trigger if exists set_quiz_question_options_updated_at on public.quiz_question_options;
create trigger set_quiz_question_options_updated_at
before update on public.quiz_question_options
for each row execute function private.set_updated_at();

drop trigger if exists set_slide_decks_updated_at on public.slide_decks;
create trigger set_slide_decks_updated_at
before update on public.slide_decks
for each row execute function private.set_updated_at();

drop trigger if exists set_slide_deck_slides_updated_at on public.slide_deck_slides;
create trigger set_slide_deck_slides_updated_at
before update on public.slide_deck_slides
for each row execute function private.set_updated_at();

-- Data API access. RLS policies below still decide which rows are visible.
grant usage on schema public to authenticated;

insert into storage.buckets (id, name, public)
values ('note-pdf-sources', 'note-pdf-sources', false)
on conflict (id) do update
set public = excluded.public;

revoke all on public.profiles from anon, authenticated;
revoke all on public.notes from anon, authenticated;
revoke all on public.tags from anon, authenticated;
revoke all on public.note_tags from anon, authenticated;
revoke all on public.maps from anon, authenticated;
revoke all on public.map_nodes from anon, authenticated;
revoke all on public.map_edges from anon, authenticated;
revoke all on public.quizzes from anon, authenticated;
revoke all on public.quiz_questions from anon, authenticated;
revoke all on public.quiz_question_options from anon, authenticated;
revoke all on public.slide_decks from anon, authenticated;
revoke all on public.slide_deck_slides from anon, authenticated;

revoke execute on function public.archive_note_with_outputs(uuid) from public;
revoke execute on function public.restore_note_with_outputs(uuid) from public;
revoke execute on function public.archive_note_with_outputs(uuid) from anon;
revoke execute on function public.restore_note_with_outputs(uuid) from anon;
grant execute on function public.archive_note_with_outputs(uuid) to authenticated;
grant execute on function public.restore_note_with_outputs(uuid) to authenticated;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, update, delete on public.notes to authenticated;
grant select, insert, update, delete on public.tags to authenticated;
grant select, insert, delete on public.note_tags to authenticated;
grant select, insert, update, delete on public.maps to authenticated;
grant select, insert, update, delete on public.map_nodes to authenticated;
grant select, insert, update, delete on public.map_edges to authenticated;
grant select, insert, update, delete on public.quizzes to authenticated;
grant select, insert, update, delete on public.quiz_questions to authenticated;
grant select, insert, update, delete on public.quiz_question_options to authenticated;
grant select, insert, update, delete on public.slide_decks to authenticated;
grant select, insert, update, delete on public.slide_deck_slides to authenticated;

-- Row Level Security.
alter table public.profiles enable row level security;
alter table public.notes enable row level security;
alter table public.tags enable row level security;
alter table public.note_tags enable row level security;
alter table public.maps enable row level security;
alter table public.map_nodes enable row level security;
alter table public.map_edges enable row level security;
alter table public.quizzes enable row level security;
alter table public.quiz_questions enable row level security;
alter table public.quiz_question_options enable row level security;
alter table public.slide_decks enable row level security;
alter table public.slide_deck_slides enable row level security;

-- Profiles policies.
drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own"
on public.profiles
for select
to authenticated
using ((select auth.uid()) = id);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own"
on public.profiles
for insert
to authenticated
with check ((select auth.uid()) = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own"
on public.profiles
for update
to authenticated
using ((select auth.uid()) = id)
with check ((select auth.uid()) = id);

-- Notes policies.
drop policy if exists "notes_select_own" on public.notes;
create policy "notes_select_own"
on public.notes
for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "notes_insert_own" on public.notes;
create policy "notes_insert_own"
on public.notes
for insert
to authenticated
with check ((select auth.uid()) = owner_id);

drop policy if exists "notes_update_own" on public.notes;
create policy "notes_update_own"
on public.notes
for update
to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

drop policy if exists "notes_delete_own" on public.notes;
create policy "notes_delete_own"
on public.notes
for delete
to authenticated
using ((select auth.uid()) = owner_id);

-- Tag policies.
drop policy if exists "tags_select_own" on public.tags;
create policy "tags_select_own"
on public.tags
for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "tags_insert_own" on public.tags;
create policy "tags_insert_own"
on public.tags
for insert
to authenticated
with check ((select auth.uid()) = owner_id);

drop policy if exists "tags_update_own" on public.tags;
create policy "tags_update_own"
on public.tags
for update
to authenticated
using ((select auth.uid()) = owner_id)
with check ((select auth.uid()) = owner_id);

drop policy if exists "tags_delete_own" on public.tags;
create policy "tags_delete_own"
on public.tags
for delete
to authenticated
using ((select auth.uid()) = owner_id);

-- Note/tag join policies.
drop policy if exists "note_tags_select_own" on public.note_tags;
create policy "note_tags_select_own"
on public.note_tags
for select
to authenticated
using (
  exists (
    select 1
    from public.notes
    join public.tags on tags.id = note_tags.tag_id
    where notes.id = note_tags.note_id
      and notes.owner_id = (select auth.uid())
      and tags.owner_id = (select auth.uid())
  )
);

drop policy if exists "note_tags_insert_own" on public.note_tags;
create policy "note_tags_insert_own"
on public.note_tags
for insert
to authenticated
with check (
  exists (
    select 1
    from public.notes
    join public.tags on tags.id = note_tags.tag_id
    where notes.id = note_tags.note_id
      and notes.owner_id = (select auth.uid())
      and tags.owner_id = (select auth.uid())
  )
);

drop policy if exists "note_tags_delete_own" on public.note_tags;
create policy "note_tags_delete_own"
on public.note_tags
for delete
to authenticated
using (
  exists (
    select 1
    from public.notes
    join public.tags on tags.id = note_tags.tag_id
    where notes.id = note_tags.note_id
      and notes.owner_id = (select auth.uid())
      and tags.owner_id = (select auth.uid())
  )
);

-- Tag mutation RPCs.
create or replace function public.rename_note_tag(
  p_tag_id uuid,
  p_new_name text
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  current_user_id uuid := (select auth.uid());
  old_name text;
  old_normalized_name text;
  new_display_name text := btrim(coalesce(p_new_name, ''));
  new_normalized_name text := private.normalize_tag_name(p_new_name);
  tag_pattern text;
begin
  if current_user_id is null then
    raise exception 'Not authenticated';
  end if;

  if new_normalized_name is null then
    raise exception 'Invalid tag name';
  end if;

  select name, normalized_name
  into old_name, old_normalized_name
  from public.tags
  where id = p_tag_id
    and owner_id = current_user_id;

  if old_name is null then
    raise exception 'Tag not found';
  end if;

  if new_normalized_name <> old_normalized_name and exists (
    select 1
    from public.tags
    where owner_id = current_user_id
      and normalized_name = new_normalized_name
      and id <> p_tag_id
  ) then
    raise exception 'Tag already exists';
  end if;

  tag_pattern := '\[\[\s*' || private.regex_escape(old_name) || '\s*\]\]';

  update public.notes
  set
    content = regexp_replace(content, tag_pattern, '[[' || new_display_name || ']]', 'gi'),
    updated_at = timezone('utc'::text, now())
  where owner_id = current_user_id
    and id in (
      select note_id
      from public.note_tags
      where tag_id = p_tag_id
    );

  update public.tags
  set
    name = new_display_name,
    normalized_name = new_normalized_name
  where id = p_tag_id
    and owner_id = current_user_id;
end;
$$;

create or replace function public.delete_note_tag(
  p_tag_id uuid,
  p_confirmation_name text
)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  current_user_id uuid := (select auth.uid());
  current_name text;
  tag_pattern text;
begin
  if current_user_id is null then
    raise exception 'Not authenticated';
  end if;

  select name
  into current_name
  from public.tags
  where id = p_tag_id
    and owner_id = current_user_id;

  if current_name is null then
    raise exception 'Tag not found';
  end if;

  if p_confirmation_name is distinct from current_name then
    raise exception 'Tag confirmation did not match';
  end if;

  tag_pattern := '\[\[\s*' || private.regex_escape(current_name) || '\s*\]\]';

  update public.notes
  set
    content = regexp_replace(content, tag_pattern, '', 'gi'),
    updated_at = timezone('utc'::text, now())
  where owner_id = current_user_id
    and id in (
      select note_id
      from public.note_tags
      where tag_id = p_tag_id
    );

  delete from public.note_tags
  where tag_id = p_tag_id;

  delete from public.tags
  where id = p_tag_id
    and owner_id = current_user_id;
end;
$$;

revoke execute on function public.rename_note_tag(uuid, text) from public;
revoke execute on function public.rename_note_tag(uuid, text) from anon;
grant execute on function public.rename_note_tag(uuid, text) to authenticated;

revoke execute on function public.delete_note_tag(uuid, text) from public;
revoke execute on function public.delete_note_tag(uuid, text) from anon;
grant execute on function public.delete_note_tag(uuid, text) to authenticated;

-- Maps policies.
drop policy if exists "maps_select_own" on public.maps;
create policy "maps_select_own"
on public.maps
for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "maps_insert_own" on public.maps;
create policy "maps_insert_own"
on public.maps
for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "maps_update_own" on public.maps;
create policy "maps_update_own"
on public.maps
for update
to authenticated
using ((select auth.uid()) = owner_id)
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "maps_delete_own" on public.maps;
create policy "maps_delete_own"
on public.maps
for delete
to authenticated
using ((select auth.uid()) = owner_id);

-- Map node policies.
drop policy if exists "map_nodes_select_own" on public.map_nodes;
create policy "map_nodes_select_own"
on public.map_nodes
for select
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_nodes.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_nodes_insert_own" on public.map_nodes;
create policy "map_nodes_insert_own"
on public.map_nodes
for insert
to authenticated
with check (
  exists (
    select 1
    from public.maps
    where maps.id = map_nodes.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_nodes_update_own" on public.map_nodes;
create policy "map_nodes_update_own"
on public.map_nodes
for update
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_nodes.map_id
      and maps.owner_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.maps
    where maps.id = map_nodes.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_nodes_delete_own" on public.map_nodes;
create policy "map_nodes_delete_own"
on public.map_nodes
for delete
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_nodes.map_id
      and maps.owner_id = (select auth.uid())
  )
);

-- Map edge policies.
drop policy if exists "map_edges_select_own" on public.map_edges;
create policy "map_edges_select_own"
on public.map_edges
for select
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_edges.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_edges_insert_own" on public.map_edges;
create policy "map_edges_insert_own"
on public.map_edges
for insert
to authenticated
with check (
  exists (
    select 1
    from public.maps
    where maps.id = map_edges.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_edges_update_own" on public.map_edges;
create policy "map_edges_update_own"
on public.map_edges
for update
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_edges.map_id
      and maps.owner_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.maps
    where maps.id = map_edges.map_id
      and maps.owner_id = (select auth.uid())
  )
);

drop policy if exists "map_edges_delete_own" on public.map_edges;
create policy "map_edges_delete_own"
on public.map_edges
for delete
to authenticated
using (
  exists (
    select 1
    from public.maps
    where maps.id = map_edges.map_id
      and maps.owner_id = (select auth.uid())
  )
);

-- Quiz policies.
drop policy if exists "quizzes_select_own" on public.quizzes;
create policy "quizzes_select_own"
on public.quizzes
for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "quizzes_insert_own" on public.quizzes;
create policy "quizzes_insert_own"
on public.quizzes
for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "quizzes_update_own" on public.quizzes;
create policy "quizzes_update_own"
on public.quizzes
for update
to authenticated
using ((select auth.uid()) = owner_id)
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "quizzes_delete_own" on public.quizzes;
create policy "quizzes_delete_own"
on public.quizzes
for delete
to authenticated
using ((select auth.uid()) = owner_id);

-- Quiz question policies.
drop policy if exists "quiz_questions_select_own" on public.quiz_questions;
create policy "quiz_questions_select_own"
on public.quiz_questions
for select
to authenticated
using (
  exists (
    select 1
    from public.quizzes
    where quizzes.id = quiz_questions.quiz_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_questions_insert_own" on public.quiz_questions;
create policy "quiz_questions_insert_own"
on public.quiz_questions
for insert
to authenticated
with check (
  exists (
    select 1
    from public.quizzes
    where quizzes.id = quiz_questions.quiz_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_questions_update_own" on public.quiz_questions;
create policy "quiz_questions_update_own"
on public.quiz_questions
for update
to authenticated
using (
  exists (
    select 1
    from public.quizzes
    where quizzes.id = quiz_questions.quiz_id
      and quizzes.owner_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.quizzes
    where quizzes.id = quiz_questions.quiz_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_questions_delete_own" on public.quiz_questions;
create policy "quiz_questions_delete_own"
on public.quiz_questions
for delete
to authenticated
using (
  exists (
    select 1
    from public.quizzes
    where quizzes.id = quiz_questions.quiz_id
      and quizzes.owner_id = (select auth.uid())
  )
);

-- Quiz option policies.
drop policy if exists "quiz_question_options_select_own" on public.quiz_question_options;
create policy "quiz_question_options_select_own"
on public.quiz_question_options
for select
to authenticated
using (
  exists (
    select 1
    from public.quiz_questions
    join public.quizzes on quizzes.id = quiz_questions.quiz_id
    where quiz_questions.id = quiz_question_options.question_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_question_options_insert_own" on public.quiz_question_options;
create policy "quiz_question_options_insert_own"
on public.quiz_question_options
for insert
to authenticated
with check (
  exists (
    select 1
    from public.quiz_questions
    join public.quizzes on quizzes.id = quiz_questions.quiz_id
    where quiz_questions.id = quiz_question_options.question_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_question_options_update_own" on public.quiz_question_options;
create policy "quiz_question_options_update_own"
on public.quiz_question_options
for update
to authenticated
using (
  exists (
    select 1
    from public.quiz_questions
    join public.quizzes on quizzes.id = quiz_questions.quiz_id
    where quiz_questions.id = quiz_question_options.question_id
      and quizzes.owner_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.quiz_questions
    join public.quizzes on quizzes.id = quiz_questions.quiz_id
    where quiz_questions.id = quiz_question_options.question_id
      and quizzes.owner_id = (select auth.uid())
  )
);

drop policy if exists "quiz_question_options_delete_own" on public.quiz_question_options;
create policy "quiz_question_options_delete_own"
on public.quiz_question_options
for delete
to authenticated
using (
  exists (
    select 1
    from public.quiz_questions
    join public.quizzes on quizzes.id = quiz_questions.quiz_id
    where quiz_questions.id = quiz_question_options.question_id
      and quizzes.owner_id = (select auth.uid())
  )
);

-- Slide deck policies.
drop policy if exists "slide_decks_select_own" on public.slide_decks;
create policy "slide_decks_select_own"
on public.slide_decks
for select
to authenticated
using ((select auth.uid()) = owner_id);

drop policy if exists "slide_decks_insert_own" on public.slide_decks;
create policy "slide_decks_insert_own"
on public.slide_decks
for insert
to authenticated
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "slide_decks_update_own" on public.slide_decks;
create policy "slide_decks_update_own"
on public.slide_decks
for update
to authenticated
using ((select auth.uid()) = owner_id)
with check (
  (select auth.uid()) = owner_id
  and (
    source_note_id is null
    or exists (
      select 1
      from public.notes
      where notes.id = source_note_id
        and notes.owner_id = (select auth.uid())
    )
  )
);

drop policy if exists "slide_decks_delete_own" on public.slide_decks;
create policy "slide_decks_delete_own"
on public.slide_decks
for delete
to authenticated
using ((select auth.uid()) = owner_id);

-- Slide policies.
drop policy if exists "slide_deck_slides_select_own" on public.slide_deck_slides;
create policy "slide_deck_slides_select_own"
on public.slide_deck_slides
for select
to authenticated
using (
  exists (
    select 1
    from public.slide_decks
    where slide_decks.id = slide_deck_slides.deck_id
      and slide_decks.owner_id = (select auth.uid())
  )
);

drop policy if exists "slide_deck_slides_insert_own" on public.slide_deck_slides;
create policy "slide_deck_slides_insert_own"
on public.slide_deck_slides
for insert
to authenticated
with check (
  exists (
    select 1
    from public.slide_decks
    where slide_decks.id = slide_deck_slides.deck_id
      and slide_decks.owner_id = (select auth.uid())
  )
);

drop policy if exists "slide_deck_slides_update_own" on public.slide_deck_slides;
create policy "slide_deck_slides_update_own"
on public.slide_deck_slides
for update
to authenticated
using (
  exists (
    select 1
    from public.slide_decks
    where slide_decks.id = slide_deck_slides.deck_id
      and slide_decks.owner_id = (select auth.uid())
  )
)
with check (
  exists (
    select 1
    from public.slide_decks
    where slide_decks.id = slide_deck_slides.deck_id
      and slide_decks.owner_id = (select auth.uid())
  )
);

drop policy if exists "slide_deck_slides_delete_own" on public.slide_deck_slides;
create policy "slide_deck_slides_delete_own"
on public.slide_deck_slides
for delete
to authenticated
using (
  exists (
    select 1
    from public.slide_decks
    where slide_decks.id = slide_deck_slides.deck_id
      and slide_decks.owner_id = (select auth.uid())
  )
);

-- Storage policies for saved PDF note sources.
drop policy if exists "note_pdf_sources_select_own" on storage.objects;
create policy "note_pdf_sources_select_own"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'note-pdf-sources'
  and owner_id = (select auth.uid()::text)
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);

drop policy if exists "note_pdf_sources_insert_own" on storage.objects;
create policy "note_pdf_sources_insert_own"
on storage.objects
for insert
to authenticated
with check (
  bucket_id = 'note-pdf-sources'
  and (storage.foldername(name))[1] = (select auth.uid()::text)
  and lower(storage.extension(name)) = 'pdf'
);

drop policy if exists "note_pdf_sources_delete_own" on storage.objects;
create policy "note_pdf_sources_delete_own"
on storage.objects
for delete
to authenticated
using (
  bucket_id = 'note-pdf-sources'
  and owner_id = (select auth.uid()::text)
  and (storage.foldername(name))[1] = (select auth.uid()::text)
);

commit;
