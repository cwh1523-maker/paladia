-- Paladia archive lifecycle for notes and generated maps.
-- Run once in the Supabase SQL Editor before using Archive.

begin;

alter table public.maps
  add column if not exists is_title_custom boolean not null default false,
  add column if not exists archived_at timestamptz,
  add column if not exists archived_with_note_id uuid references public.notes(id) on delete set null;

alter table public.maps
  drop constraint if exists maps_archived_with_note_requires_archive;

alter table public.maps
  add constraint maps_archived_with_note_requires_archive check (
    archived_with_note_id is null or archived_at is not null
  );

create index if not exists notes_owner_archived_idx
  on public.notes(owner_id, archived_at desc)
  where archived_at is not null;

create index if not exists maps_owner_archived_idx
  on public.maps(owner_id, archived_at desc)
  where archived_at is not null;

create index if not exists maps_archived_with_note_idx
  on public.maps(archived_with_note_id)
  where archived_with_note_id is not null;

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

revoke execute on function public.archive_note_with_outputs(uuid) from public;
revoke execute on function public.restore_note_with_outputs(uuid) from public;
revoke execute on function public.archive_note_with_outputs(uuid) from anon;
revoke execute on function public.restore_note_with_outputs(uuid) from anon;
grant execute on function public.archive_note_with_outputs(uuid) to authenticated;
grant execute on function public.restore_note_with_outputs(uuid) to authenticated;

commit;
