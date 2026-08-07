-- Persist provider-neutral generation provenance for saved study outputs.
-- Existing rows remain valid with null provenance because they predate tracking.

alter table public.maps
  add column if not exists generation_mode text,
  add column if not exists generation_model text,
  add column if not exists generation_fallback_reason text;

alter table public.quizzes
  add column if not exists generation_mode text,
  add column if not exists generation_model text,
  add column if not exists generation_fallback_reason text;

alter table public.slide_decks
  add column if not exists generation_mode text,
  add column if not exists generation_model text,
  add column if not exists generation_fallback_reason text;

do $$
declare
  table_name text;
  constraint_name text;
begin
  foreach table_name in array array['maps', 'quizzes', 'slide_decks']
  loop
    constraint_name := table_name || '_generation_mode_check';
    if not exists (
      select 1
      from pg_constraint
      where conname = constraint_name
        and conrelid = format('public.%I', table_name)::regclass
    ) then
      execute format(
        'alter table public.%I add constraint %I check '
        || '(generation_mode is null or generation_mode in (''provider'', ''deterministic_fallback''))',
        table_name,
        constraint_name
      );
    end if;
  end loop;
end
$$;

comment on column public.maps.generation_mode is
  'Provider-neutral mode used to create the saved output.';
comment on column public.maps.generation_model is
  'Model identifier only when generation_mode is provider.';
comment on column public.maps.generation_fallback_reason is
  'Safe diagnostic reason only when deterministic fallback was used.';

comment on column public.quizzes.generation_mode is
  'Provider-neutral mode used to create the saved output.';
comment on column public.quizzes.generation_model is
  'Model identifier only when generation_mode is provider.';
comment on column public.quizzes.generation_fallback_reason is
  'Safe diagnostic reason only when deterministic fallback was used.';

comment on column public.slide_decks.generation_mode is
  'Provider-neutral mode used to create the saved output.';
comment on column public.slide_decks.generation_model is
  'Model identifier only when generation_mode is provider.';
comment on column public.slide_decks.generation_fallback_reason is
  'Safe diagnostic reason only when deterministic fallback was used.';
