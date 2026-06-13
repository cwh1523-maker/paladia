# Nexus AI Backend (Step 7 MVP)

## Run

```powershell
cd backend
python -m venv .venv
.venv\\Scripts\\activate
pip install -r requirements.txt
$env:SUPABASE_URL="https://<project-ref>.supabase.co"
$env:SUPABASE_ANON_KEY="<your-anon-key>"
python -m app.main
```

If you are using `cmd.exe` instead of PowerShell, use:

```cmd
set SUPABASE_URL=https://<project-ref>.supabase.co
set SUPABASE_ANON_KEY=<your-anon-key>
python -m app.main
```

Server URL: `http://127.0.0.1:5000`

Health check: `GET /health`

Map generation: `POST /generate-map-from-note`

Authorization header is required:

```http
Authorization: Bearer <supabase_access_token>
```

Request body:

```json
{
  "note_id": "<uuid>",
  "title": "My Note",
  "content": "Full note text"
}
```

Map generation first tries optional provider-backed structured output when LLM config is present, then falls back to deterministic extraction from note text whenever the provider is disabled, missing config, unavailable, or returns unusable output. The Flutter contract stays the same: `map_title`, `nodes`, and `edges`.

Optional provider-neutral LLM config:

```powershell
$env:LLM_PROVIDER="openai_compatible"
$env:LLM_API_KEY="<provider-api-key>"
$env:LLM_MODEL="<provider-model>"
$env:LLM_BASE_URL="https://<provider-host>/v1/chat/completions"
```

Leave these unset, or set `LLM_PROVIDER=disabled`, to use deterministic generation only. The backend does not require an LLM API key to run.

## Hardening behavior (current)

- Validates bearer token against Supabase Auth (`/auth/v1/user`).
- Verifies note ownership via Supabase REST (`/rest/v1/notes`) before generation.
- Returns explicit statuses: `401` (invalid/missing token), `403` (forbidden), `404` (note not found), `500` (ownership-check failure or missing backend Supabase config).
- Emits lightweight request logs for generation endpoint (`request_id`, masked `user`, `note_id`, status, elapsed ms, node/edge count on success).

## Flutter config

Add to your run command:

```bash
--dart-define=AI_BACKEND_BASE_URL=http://10.0.2.2:5000
```

Use `10.0.2.2` for Android emulator, `127.0.0.1` for desktop/web on the same machine.
