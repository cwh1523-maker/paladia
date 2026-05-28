# Nexus AI Backend (Step 7 MVP)

## Run

```bash
cd backend
python -m venv .venv
.venv\\Scripts\\activate
pip install -r requirements.txt
python -m app.main
```

Server URL: `http://127.0.0.1:5000`

Health check: `GET /health`

Map generation: `POST /generate-map-from-note`

Request body:

```json
{
  "note_id": "<uuid>",
  "title": "My Note",
  "content": "Full note text"
}
```

Current implementation is deterministic extraction from note text so the Flutter flow is fully testable now. Replace `app/server.py` generation block with Gemini structured output next.

## Flutter config

Add to your run command:

```bash
--dart-define=AI_BACKEND_BASE_URL=http://10.0.2.2:5000
```

Use `10.0.2.2` for Android emulator, `127.0.0.1` for desktop/web on the same machine.
