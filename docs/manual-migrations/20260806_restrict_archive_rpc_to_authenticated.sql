-- Follow-up for projects where the archive lifecycle migration was already applied.
-- Supabase grants execute to anon by default, so revoke that explicit grant.

begin;

revoke execute on function public.archive_note_with_outputs(uuid) from anon;
revoke execute on function public.restore_note_with_outputs(uuid) from anon;

commit;
