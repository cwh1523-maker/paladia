-- Release security hardening for Supabase Security Advisor findings.
--
-- Applies safely to both older projects whose signup trigger function lives
-- in `public` and fresh projects using the private-schema definition in
-- docs/database-schema.sql.

begin;

create schema if not exists private;

-- The function is invoked only by the Auth trigger. Keeping it in a
-- non-exposed schema prevents it being addressed as a public Data API RPC.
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

-- Remove the legacy public trigger function after the trigger has moved.
-- Direct callers have no legitimate reason to execute either trigger function.
drop function if exists public.handle_new_user();
revoke execute on function private.handle_new_user() from public;
revoke execute on function private.handle_new_user() from anon;
revoke execute on function private.handle_new_user() from authenticated;

-- Tag mutations already have authenticated-only grants and per-user RLS
-- policies. Run them as the caller so they no longer bypass those policies.
alter function public.rename_note_tag(uuid, text) security invoker;
alter function public.delete_note_tag(uuid, text) security invoker;

revoke execute on function public.rename_note_tag(uuid, text) from public;
revoke execute on function public.rename_note_tag(uuid, text) from anon;
grant execute on function public.rename_note_tag(uuid, text) to authenticated;

revoke execute on function public.delete_note_tag(uuid, text) from public;
revoke execute on function public.delete_note_tag(uuid, text) from anon;
grant execute on function public.delete_note_tag(uuid, text) to authenticated;

commit;
