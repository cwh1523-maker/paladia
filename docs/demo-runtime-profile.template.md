# Demo Runtime Profile (Template)

Last updated: 2026-06-15

Use this as the single source for final-week demo launch values.

## Flutter `--dart-define`

- `SUPABASE_URL=<fill>`
- `SUPABASE_ANON_KEY=<fill>`
- `AI_BACKEND_BASE_URL=https://nexus-4k5h.onrender.com`

## Hosted Backend

- Service: Render Free web service
- URL: `https://nexus-4k5h.onrender.com`
- Health check: `https://nexus-4k5h.onrender.com/health`
- Source branch for deployment validation: `codex/render-backend-deploy`

## Hosted Backend Env

Set these in Render, not in committed files:

- `SUPABASE_URL=<same Supabase URL used by Flutter>`
- `SUPABASE_ANON_KEY=<same Supabase anon key used by Flutter>`
- `LLM_PROVIDER=disabled`

Do not set provider secrets for the normal demo baseline while provider quota/billing is unavailable.

Optional provider env, only after quota/billing is available:

- `LLM_PROVIDER=openai_compatible`
- `LLM_API_KEY=<provider-api-key>`
- `LLM_MODEL=<provider-model>`
- `LLM_BASE_URL=<provider-chat-completions-url>`

Gemini OpenAI-compatible provider candidate, after local endpoint smoke, invalid-model fallback, and device Flutter persistence/reopen passed on 2026-06-15:

- `LLM_PROVIDER=openai_compatible`
- `LLM_API_KEY=<gemini-api-key>`
- `LLM_MODEL=<current-gemini-model>`
- `LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`

Keep the normal demo baseline on `LLM_PROVIDER=disabled` until Gemini output quality is improved enough for a predictable supervisor demo.

## Launch Commands

Hosted backend warm-up:

```powershell
Invoke-RestMethod https://nexus-4k5h.onrender.com/health
```

Flutter (example):

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<fill> `
  --dart-define=SUPABASE_ANON_KEY=<fill> `
  --dart-define=AI_BACKEND_BASE_URL=https://nexus-4k5h.onrender.com
```

## Pre-Demo Quick Checks

- Render env is reset to the normal demo baseline:
  - `SUPABASE_URL=<real value>`
  - `SUPABASE_ANON_KEY=<real value>`
  - `LLM_PROVIDER=disabled`
- `GET /health` returns `{"status":"ok"}`.
- Workspace overview shows `Backend: Reachable`.
- Login succeeds with demo account.
- Note create/edit works.
- Map generation succeeds and appears in dashboard.
- Generated map opens.
- Evidence sheet opens and closes safely.

## Known Demo Limitations

- Render Free can sleep or cold start after inactivity. Warm `/health` before the meeting.
- Deterministic fallback is the reliability path.
- OpenAI Platform provider-backed generation is still blocked until provider quota/billing is available.
- Gemini has passed local endpoint smoke, invalid-model fallback, and device Flutter persistence/reopen through the existing provider-neutral path, but output quality still needs improvement before it is used in the demo baseline.
- Flutter still persists generated maps to Supabase; the hosted Flask backend only validates auth/ownership and generates the response.
- Current Gemini output can be structurally valid but too generic: repeated title-only evidence, generic relationship labels, and dense phone graph layouts may weaken the demo explanation.

## Supporting Docs

- Render deployment checklist: `docs/render-backend-deployment-checklist.md`
- Hosted smoke-test record: `docs/audits/render-hosted-backend-smoke-test-2026-06-13.md`
