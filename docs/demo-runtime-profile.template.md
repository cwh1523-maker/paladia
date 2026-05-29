# Demo Runtime Profile (Template)

Last updated: 2026-05-29

Use this as the single source for final-week demo launch values.

## Flutter `--dart-define`

- `SUPABASE_URL=<fill>`
- `SUPABASE_ANON_KEY=<fill>`
- `AI_BACKEND_BASE_URL=<fill>`

## Backend Env

- `SUPABASE_URL=<fill>`
- `SUPABASE_ANON_KEY=<fill>`

## Launch Commands

Backend:

```powershell
cd backend
python -m app.main
```

Flutter (example):

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<fill> `
  --dart-define=SUPABASE_ANON_KEY=<fill> `
  --dart-define=AI_BACKEND_BASE_URL=<fill>
```

## Pre-Demo Quick Checks

- `GET /health` returns `200`.
- Login succeeds with demo account.
- Note create/edit works.
- Map generation succeeds and appears in dashboard.
