# Render Hosted Backend Smoke Test

Date: 2026-06-13

Status: hosted backend verified end to end on a physical phone; hosted invalid-provider fallback verified.

## Scope

Verify that the Render-hosted Flask backend can replace the development-PC backend for campus demos while preserving the current Nexus backend contract.

Hosted backend:

```text
https://nexus-4k5h.onrender.com
```

Source branch:

```text
codex/render-backend-deploy
```

Deployment commit:

```text
623c10c chore(backend): prepare Render deployment
```

## Expected Contract

```text
GET /health -> {"status":"ok"}
POST /generate-map-from-note
Authorization: Bearer <supabase_access_token>
Response: map_title, nodes, edges
```

The hosted baseline keeps `LLM_PROVIDER=disabled`, so deterministic fallback remains the reliability path.

## Validation Results

### Health Check

Command:

```powershell
node -e "fetch('https://nexus-4k5h.onrender.com/health').then(async r => { console.log(r.status); console.log(await r.text()); })"
```

Result:

```text
200
{"status":"ok"}
```

Pass: yes.

### Unauthenticated Generation Guard

Command:

```powershell
node -e "fetch('https://nexus-4k5h.onrender.com/generate-map-from-note',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({note_id:'test',title:'Test',content:'Test content'})}).then(async r => { console.log(r.status); console.log(await r.text()); })"
```

Result:

```text
401
{"error":"missing or invalid Authorization header"}
```

Pass: yes. The hosted endpoint still requires a Supabase bearer token before generation.

### Physical-Phone Authenticated Generation

Status: pass.

Run Flutter with:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<same Supabase URL> `
  --dart-define=SUPABASE_ANON_KEY=<same Supabase anon key> `
  --dart-define=AI_BACKEND_BASE_URL=https://nexus-4k5h.onrender.com
```

Pass criteria:

- Workspace overview shows `Backend: Reachable`.
- A saved note can generate a map from `Studio`.
- Render logs show `POST /generate-map-from-note` with `status=200 reason=ok`.
- Supabase rows update in `maps`, `map_nodes`, and `map_edges`.
- Generated map opens in Flutter.
- Evidence sheet opens and closes safely.

Result:

```text
Pass. User completed physical-phone verification and confirmed all criteria were fulfilled.
```

This completes the hosted deterministic fallback smoke test. The app can now generate maps through the Render-hosted backend without the development PC being present.

### Hosted Invalid-Provider Fallback

Status: pass.

Temporary Render environment change:

```text
LLM_PROVIDER=openai_compatible
LLM_API_KEY=dummy-key-for-invalid-provider-fallback
LLM_MODEL=gpt-5.4-mini
LLM_BASE_URL=http://127.0.0.1:9/v1/chat/completions
```

Observed Render behavior:

```text
POST /generate-map-from-note -> 200
status=200 reason=ok
nodes=6
edges=5
```

Result:

```text
Pass. User completed physical-phone verification after changing Render provider environment variables. A map was created successfully, and the result is expected to be deterministic fallback because the provider base URL was deliberately invalid.
```

Notes:

- Earlier requests during environment setup returned `500 reason=missing_supabase_backend_config`, which indicates Render was missing required Supabase env vars before redeploy.
- After Supabase env values were restored and the service redeployed, generation returned `200 reason=ok`.
- This confirms provider failure does not break the hosted Flutter generation flow when backend Supabase config is correct.
- Reset Render to `LLM_PROVIDER=disabled` for normal deterministic demo mode unless actively testing provider fallback.

## Tooling Notes

PowerShell `Invoke-RestMethod` and Windows `curl.exe` failed in the Codex sandbox with local TLS/Schannel errors before receiving an HTTP response. Node `fetch` successfully validated the hosted service, and the user's browser screenshot also showed `{"status":"ok"}` from `/health`.

## Current Limitations

- Render Free can sleep or cold start after inactivity.
- Valid provider-backed generation is still blocked by OpenAI quota/billing.
- Hosted deterministic fallback is the current demo reliability path.
- Hosted invalid-provider fallback is verified.
- The deployment branch can be considered for merge after reviewing the deployment commits and confirming Render is reset to the intended demo environment values.
