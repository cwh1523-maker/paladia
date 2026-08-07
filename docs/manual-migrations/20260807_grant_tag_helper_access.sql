-- Allows the caller-scoped tag RPCs to use their private, pure string helpers.
-- No table privileges or RLS bypass are granted by this migration.

begin;

grant usage on schema private to authenticated;
grant execute on function private.regex_escape(text) to authenticated;
grant execute on function private.normalize_tag_name(text) to authenticated;

commit;
