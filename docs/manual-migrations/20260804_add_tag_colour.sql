-- Paladia tag colour overrides
-- Run once in the Supabase SQL Editor before using the tag-colour picker.
-- Null means "Automatic": the Flutter client derives a stable palette colour
-- from the tag ID, while an allowed value is a user-selected override.

begin;

alter table public.tags
  add column if not exists color_key text;

alter table public.tags
  drop constraint if exists tags_color_key_valid;

alter table public.tags
  add constraint tags_color_key_valid check (
    color_key is null or color_key in ('sage', 'clay', 'violet', 'blue_grey', 'sand')
  );

commit;
