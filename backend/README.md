# Paladia AI Backend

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

Quiz generation: `POST /generate-quiz-from-note`

Revision slides generation: `POST /generate-slides-from-note`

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

Map generation first tries optional provider-backed structured output when LLM config is present, then falls back to deterministic extraction from note text whenever the provider is disabled, missing config, unavailable, or returns unusable output. Provider maps must pass structural, evidence, and relationship-label quality checks before they are trusted. A failed first response receives one constrained repair attempt; a second failure uses deterministic fallback.

Every generation response includes a provider-neutral `generation` object alongside the output payload. It records `mode` (`provider` or `deterministic_fallback`), the model identifier only for verified provider output, and a safe `fallback_reason` when fallback was used. It never includes API keys, prompts, or source text.

Quiz and revision slide generation follow the same backend boundary:

- Flutter sends saved note/source material with a Supabase bearer token.
- Backend validates the session and note ownership.
- Backend returns provider-neutral structured JSON only.
- Flutter owns persistence of generated quizzes, questions, options, slide decks, and slides.
- Provider-specific `LLM_*` details stay backend-only and deterministic fallback remains available.

Quiz generation now applies quality rules before accepting provider output. Questions must stay source-grounded, include source snippets, avoid generic title-only prompts, vary correct-answer positions, and avoid repeated true/false answers that are all `True`. Deterministic fallback uses compact exam-style multiple-choice questions with plausible source-derived distractors instead of raw full source chunks as answer options.

Optional provider-neutral LLM config:

```powershell
$env:LLM_PROVIDER="openai_compatible"
$env:LLM_API_KEY="<provider-api-key>"
$env:LLM_MODEL="<provider-model>"
$env:LLM_BASE_URL="https://<provider-host>/v1/chat/completions"
```

Leave these unset, or set `LLM_PROVIDER=disabled`, to use deterministic generation only. The backend does not require an LLM API key to run.

### Gemini OpenAI-compatible smoke candidate

Gemini should be treated as a provider-compatibility smoke test before any backend implementation change. Do not commit Gemini keys or local `.env` files.

Use the current Gemini API key and model label from Google AI Studio, then run through the normal provider smoke-test flow with the existing `openai_compatible` path:

```powershell
$env:LLM_PROVIDER="openai_compatible"
$env:LLM_API_KEY="<gemini-api-key>"
$env:LLM_MODEL="<current-gemini-model>"
$env:LLM_BASE_URL="https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
```

Expected behavior is the same as any other provider:

- the endpoint response must contain `map_title`, `nodes`, `edges`, and the provider-neutral `generation` object
- generated maps must still persist from Flutter through `MapsRepository`
- node and edge evidence must display safely when present and fall back safely when missing
- vague edge labels or title-only evidence should be rejected and allowed to fall back deterministically
- invalid Gemini config must fall back to deterministic generation without breaking Flutter

Stop rules:

- If the request fails because of API key, quota, model access, or rate limits, record that as provider availability, not a Paladia architecture failure.
- If Gemini returns a different response envelope that the current OpenAI-compatible parser cannot normalize, stop and plan a small backend compatibility slice with tests.
- If Gemini succeeds but the map/evidence quality is weak, do not change provider plumbing in the same slice; plan a separate prompt/output-quality slice.
- If deterministic fallback breaks, stop immediately and fix fallback before continuing provider work.

## Campus demo hosting

Use hosted Flask first for campus demos so the mobile app does not depend on the development PC being present. The current low-risk target is a Render free web service using the existing backend contract.

The repository includes a Render blueprint at `render.yaml`.

Deployment checklist: `docs/render-backend-deployment-checklist.md`

Required hosted environment variables:

```text
SUPABASE_URL
SUPABASE_ANON_KEY
```

Recommended baseline provider setting while OpenAI quota is unavailable:

```text
LLM_PROVIDER=disabled
```

Optional provider settings, only after provider quota/billing is available:

```text
LLM_PROVIDER=openai_compatible
LLM_API_KEY=<provider-api-key>
LLM_MODEL=<provider-model>
LLM_BASE_URL=<provider-chat-completions-url>
```

Gemini compatibility candidate, only for local smoke testing or a guarded provider trial:

```text
LLM_PROVIDER=openai_compatible
LLM_API_KEY=<gemini-api-key>
LLM_MODEL=<current-gemini-model>
LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai/chat/completions
```

Keep deterministic fallback enabled as the reliability path even when a provider model is configured.

Render service settings:

```text
Root directory: backend
Build command: pip install -r requirements.txt
Start command: gunicorn app.main:app --bind 0.0.0.0:$PORT
Health check path: /health
```

After deployment, point Flutter at the hosted URL:

```powershell
flutter run `
  --dart-define=SUPABASE_URL=<fill> `
  --dart-define=SUPABASE_ANON_KEY=<fill> `
  --dart-define=AI_BACKEND_BASE_URL=https://<render-service>.onrender.com
```

Expected hosted baseline:

- `GET /health` returns `{"status":"ok"}`.
- `POST /generate-map-from-note` still requires `Authorization: Bearer <supabase_access_token>`.
- Missing or invalid auth still returns `401`.
- Valid note generation returns `map_title`, `nodes`, `edges`, and provider-neutral `generation` details.
- With `LLM_PROVIDER=disabled`, deterministic fallback remains the reliability path.

Known free-tier limitation:

- Free hosted services can cold start or sleep after inactivity. Warm `/health` before a supervisor meeting and keep a local fallback recording or screenshots for final demo risk control.

## Manual real-provider smoke test

Purpose: verify the optional provider path without making normal tests depend on a paid API, network access, or provider availability.

Do not commit provider API keys, bearer tokens, or local `.env` files.

### 1) Baseline fallback check

Start the backend without any `LLM_*` variables:

```powershell
cd backend
$env:SUPABASE_URL="https://<project-ref>.supabase.co"
$env:SUPABASE_ANON_KEY="<your-anon-key>"
Remove-Item Env:\LLM_PROVIDER -ErrorAction SilentlyContinue
Remove-Item Env:\LLM_API_KEY -ErrorAction SilentlyContinue
Remove-Item Env:\LLM_MODEL -ErrorAction SilentlyContinue
Remove-Item Env:\LLM_BASE_URL -ErrorAction SilentlyContinue
python -m app.main
```

Expected result:

- `GET /health` returns `{"status":"ok"}`.
- Map generation still works through deterministic fallback.
- No provider API key is required.

### 2) Provider success check

Restart the backend with provider config:

```powershell
$env:SUPABASE_URL="https://<project-ref>.supabase.co"
$env:SUPABASE_ANON_KEY="<your-anon-key>"
$env:LLM_PROVIDER="openai_compatible"
$env:LLM_API_KEY="<provider-api-key>"
$env:LLM_MODEL="<provider-model>"
$env:LLM_BASE_URL="https://<provider-host>/v1/chat/completions"
python -m app.main
```

Then generate a map from the Flutter `Studio` tab using a saved note with enough source text to produce several concepts.

Expected result:

- The endpoint returns `map_title`, `nodes`, `edges`, and provider-neutral `generation` details.
- The generated map opens normally in Flutter.
- Node evidence and edge evidence appear in the generated-map evidence sheet when the provider supplies them.
- Backend logs identify the output, generation path, and model, for example:
  `output=map generation_mode=provider model=gemini-3.5-flash-lite fallback_reason=-`.

Gemini-specific note:

- Use `LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai/chat/completions`.
- Use a current Gemini model available to the project/API key.
- Treat quota/rate-limit/model-access failures as smoke-test findings, not as reasons to change Flutter or persistence.

### 3) Provider fallback check

Repeat generation after deliberately making one provider value invalid, such as a bad `LLM_MODEL` or temporary bad `LLM_BASE_URL`.

Expected result:

- The request should not break the Flutter flow.
- The backend should fall back to deterministic map generation.
- The response shape should remain `map_title`, `nodes`, `edges`, and `generation`.
- No credentials, prompts, source text, or provider response envelopes should appear in the response.
- The matching backend log should show `generation_mode=deterministic_fallback` and a safe
  `fallback_reason` such as `provider_http_error`, `provider_timeout`, or `provider_invalid_payload`.

### 4) Smoke-test pass criteria

The smoke test passes when:

- deterministic generation works with no `LLM_*` config
- provider generation works with valid config
- invalid provider config falls back safely
- generated maps still persist and reopen from Flutter
- evidence display remains safe when evidence is missing

### Optional endpoint smoke-test script

Use this script only when the backend is already running and you have a real Supabase access token for a note owned by that user. The script calls the existing `/generate-map-from-note` endpoint and prints a safe summary. It does not print tokens or API keys.

```powershell
cd backend
$env:AI_BACKEND_BASE_URL="http://127.0.0.1:5000"
$env:SUPABASE_ACCESS_TOKEN="<signed-in-user-access-token>"
$env:NEXUS_SMOKE_NOTE_ID="<owned-note-id>"
$env:NEXUS_SMOKE_TITLE="Provider smoke test note"
$env:NEXUS_SMOKE_CONTENT="A short note body with enough content to generate several concepts."
python -m scripts.smoke_generate_map
```

Expected output:

```text
Smoke test passed.
Backend: http://127.0.0.1:5000
Map title: ...
Nodes: ... (with evidence: ...)
Edges: ... (with evidence: ...)
```

If required smoke-test variables are missing, the script exits before making any request. If the backend returns malformed output, provider-specific response fields, title-only evidence, or vague edge labels, the script fails the smoke check.

## Hardening behavior (current)

- Validates bearer token against Supabase Auth (`/auth/v1/user`).
- Verifies note ownership via Supabase REST (`/rest/v1/notes`) before generation.
- Returns explicit statuses: `401` (invalid/missing token), `403` (forbidden), `404` (note not found), `500` (ownership-check failure or missing backend Supabase config).
- Emits lightweight request logs for map, quiz, and slide generation (`request_id`, masked `user`,
  `note_id`, status, elapsed ms, output count, `generation_mode`, model, and safe fallback reason).
- Requires useful generated evidence, a suitable connected structure, and evidence-supported relationship labels before accepting provider map output; weak output receives one repair attempt before deterministic fallback.
- Returns and logs provider-neutral generation provenance so saved maps, quizzes, and slide decks can show whether the provider or built-in fallback produced them.

## Flutter config

Add to your run command:

```bash
--dart-define=AI_BACKEND_BASE_URL=http://10.0.2.2:5000
```

Use `10.0.2.2` for Android emulator, `127.0.0.1` for desktop/web on the same machine.
