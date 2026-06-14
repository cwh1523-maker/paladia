# Render Backend Deployment Checklist

Date: 2026-06-13

Purpose: deploy the existing Nexus Flask AI backend for campus demos without depending on the development PC.

## Scope

This deployment keeps the current backend contract unchanged:

```text
POST /generate-map-from-note
Authorization: Bearer <supabase_access_token>
Response: map_title, nodes, edges
```

The hosted baseline should use deterministic fallback first. Provider-backed generation remains optional because the current OpenAI provider path is blocked by quota/billing.

## Required Before Deployment

- Commit and push the backend deployment files to the GitHub branch Render will deploy from.
- Have access to the Render dashboard.
- Have the same Supabase project values used by Flutter:
  - `SUPABASE_URL`
  - `SUPABASE_ANON_KEY`
- Keep provider secrets disabled unless quota/billing is available.

## Deployment Path A: Blueprint

Use the root `render.yaml` blueprint.

Expected service:

```text
Name: nexus-ai-backend
Runtime: Python
Plan: Free
Root directory: backend
Build command: pip install -r requirements.txt
Start command: gunicorn app.main:app --bind 0.0.0.0:$PORT
Health check path: /health
```

Set these required environment variables in Render:

```text
SUPABASE_URL=<same Supabase URL used by Flutter>
SUPABASE_ANON_KEY=<same Supabase anon key used by Flutter>
LLM_PROVIDER=disabled
```

Do not set `LLM_API_KEY`, `LLM_MODEL`, or `LLM_BASE_URL` until provider quota/billing is available.

## Deployment Path B: Manual Web Service

If the blueprint path is not available, create a new Render Web Service manually with:

```text
Root directory: backend
Runtime: Python
Build command: pip install -r requirements.txt
Start command: gunicorn app.main:app --bind 0.0.0.0:$PORT
Health check path: /health
Instance type: Free
```

Then add the same environment variables from Deployment Path A.

## Validation

After Render deploys, open:

```text
https://<render-service>.onrender.com/health
```

Pass:

```json
{"status":"ok"}
```

Then run Flutter against the hosted URL:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<same Supabase URL> `
  --dart-define=SUPABASE_ANON_KEY=<same Supabase anon key> `
  --dart-define=AI_BACKEND_BASE_URL=https://<render-service>.onrender.com
```

Physical-phone pass criteria:

- Workspace overview shows `Backend: Reachable`.
- A saved note can generate a map from `Studio`.
- Backend logs show `status=200 reason=ok`.
- Supabase rows update in `maps`, `map_nodes`, and `map_edges`.
- Generated map opens from the app.
- Evidence sheet opens and closes safely.

Failure checks:

- `401 invalid_or_expired_token`: Render `SUPABASE_URL` or `SUPABASE_ANON_KEY` does not match the Flutter Supabase project, or the phone session is stale.
- `500 backend Supabase configuration is missing`: required Render env vars are absent.
- Phone cannot reach backend: confirm Flutter uses `https://<render-service>.onrender.com`, not a local LAN IP.
- First request is slow: free service may be cold-starting; warm `/health` before the meeting.

## Hosted Invalid-Provider Fallback Check

Use this only after the normal hosted deterministic path passes.

Temporarily set these Render environment variables:

```text
LLM_PROVIDER=openai_compatible
LLM_API_KEY=dummy-key-for-invalid-provider-fallback
LLM_MODEL=gpt-5.4-mini
LLM_BASE_URL=http://127.0.0.1:9/v1/chat/completions
```

Redeploy or restart the Render service, then generate a map from the physical phone.

Pass criteria:

- Flutter generation still succeeds.
- Render logs show `POST /generate-map-from-note` with `status=200 reason=ok`.
- Supabase rows update in `maps`, `map_nodes`, and `map_edges`.
- Generated map opens from the app.
- No provider-specific fields appear in the response.

After this check, reset Render to the normal demo baseline:

```text
LLM_PROVIDER=disabled
```

Remove the temporary dummy provider values if they are no longer needed.

## Demo-Day Warm-Up

Before a supervisor meeting:

1. Open `https://<render-service>.onrender.com/health`.
2. Confirm the response is `{"status":"ok"}`.
3. Launch Flutter with the hosted `AI_BACKEND_BASE_URL`.
4. Confirm the workspace shows `Backend: Reachable`.
5. Generate one test map before the meeting starts.

## Current Limitations

- Render Free can sleep or cold start after inactivity.
- Hosted valid-provider testing is still blocked until OpenAI quota/billing is available.
- Deterministic fallback remains the reliability path.
- The hosted backend does not persist maps; Flutter still persists generated maps to Supabase.
