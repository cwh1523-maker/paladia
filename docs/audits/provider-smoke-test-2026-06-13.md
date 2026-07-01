# Provider Smoke Test Notes

Date: 2026-06-13

Status: baseline fallback executed on a physical phone; provider credentials created; valid OpenAI path blocked by quota; invalid-provider fallback preflight passed; Gemini OpenAI-compatible endpoint smoke passed locally through the existing provider-neutral path; invalid Gemini model fallback confirmed locally; Flutter persistence/reopen verified on device with valid Gemini config.

## Purpose

Record how Nexus verifies the Slice 4B provider-neutral map generation path without making normal tests depend on a paid provider, network access, or API key availability.

This note is for FYP traceability. It should be updated after a real provider run is completed locally.

## Scope

In scope:

- Verify deterministic fallback when no `LLM_*` provider config is present.
- Verify the optional provider path when `LLM_PROVIDER=openai_compatible` and provider credentials are configured.
- Verify fallback when provider config is invalid or the provider cannot return usable output.
- Verify whether Gemini can use the existing `openai_compatible` path without backend or Flutter changes.
- Confirm the endpoint response remains `map_title`, `nodes`, and `edges`.
- Confirm generated maps still persist, reopen, and display evidence safely in Flutter.

Out of scope:

- No Flutter UI redesign.
- No Supabase schema or RLS changes.
- No endpoint URL or response-shape changes.
- No provider-specific response fields exposed to Flutter.
- No committed API keys, bearer tokens, or local `.env` files.

## Prepared Verification Assets

- Manual checklist: `backend/README.md`
- Opt-in smoke-test script: `backend/scripts/smoke_generate_map.py`
- Script tests: `backend/tests/test_smoke_generate_map.py`

## Current Validation Result

Automated validation completed with mocks/fakes only:

- `tests/test_smoke_generate_map.py` verifies the smoke-test script refuses missing env vars before making a request.
- `tests/test_smoke_generate_map.py` verifies a valid fake backend response produces a safe summary.
- `tests/test_smoke_generate_map.py` verifies provider-specific extra response fields are rejected.
- `tests/test_server.py` verifies the existing backend endpoint and generation/fallback behavior still pass.

One real provider call attempt has been recorded below. It reached OpenAI but was rejected for account quota/billing, so no valid provider map output has been recorded yet.

Manual baseline validation has been recorded below from a physical phone using the local backend.

## Live Provider Run Record

Fill any remaining provider-specific fields after a successful live provider run completes.

Provider label: OpenAI Platform, OpenAI-compatible chat completions

Model label: `gpt-5.4-mini`

Date/time: 2026-06-13 15:20 SGT baseline; 2026-06-13 16:01 SGT provider preflight

Backend URL: `http://192.168.1.3:5000`

Test note: `Human Psychology`

Provider base URL: `https://api.openai.com/v1/chat/completions`

## Gemini Compatibility Smoke Plan

Date prepared: 2026-06-15

Status: passed locally on 2026-06-15 using the existing `openai_compatible` provider path and `backend/scripts/smoke_generate_map.py`.

Purpose: determine whether Gemini can be used as a free-tier provider through the existing OpenAI-compatible backend path before implementing any provider-specific code.

Expected local environment:

```powershell
$env:LLM_PROVIDER="openai_compatible"
$env:LLM_API_KEY="<gemini-api-key>"
$env:LLM_MODEL="<current-gemini-model>"
$env:LLM_BASE_URL="https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
```

Run order:

1. Confirm deterministic fallback still works with no `LLM_*` config.
2. Start backend with the Gemini config above.
3. Generate from a saved note through Flutter `Studio`, or call `backend/scripts/smoke_generate_map.py` against the running backend with a real Supabase user token.
4. Record only non-secret output:
   - provider label
   - model label
   - backend URL
   - result
   - node count
   - edge count
   - node evidence count
   - edge evidence count
   - whether the generated map persisted and reopened
5. Restart with deliberately invalid Gemini config and verify deterministic fallback.

Pass criteria:

- endpoint returns only `map_title`, `nodes`, and `edges`
- generated map persists through existing Flutter/Supabase flow
- generated map reopens
- evidence sheet remains safe whether evidence is present or missing
- invalid Gemini config falls back to deterministic generation

Stop rules:

- If Gemini fails due to key, quota, model access, or rate limits, record it as provider availability and do not change code.
- If Gemini returns a response envelope the current parser cannot normalize, stop and plan a small backend compatibility slice with tests.
- If Gemini succeeds but evidence/map quality is weak, plan prompt/output-quality work separately.
- If deterministic fallback breaks at any point, stop provider work and restore fallback reliability first.

Potential reuse from `C:\Users\User\StudioProjects\node_test`:

- Reusable concept: a provider can return a compact map plus a short verdict/summary.
- Not reusable directly: the prototype Flutter client, canvas, provider state management, and hardcoded `/analyze` call.
- Do not add a `verdict` response field in this smoke slice because it would expand the current backend contract.

### Gemini Smoke Attempt 2026-06-15

Result: blocked before network/provider execution in the Codex shell.

What was checked:

- Current shell env did not contain `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `LLM_PROVIDER`, `LLM_API_KEY`, `LLM_MODEL`, `LLM_BASE_URL`, `GEMINI_API_KEY`, `GOOGLE_API_KEY`, `SUPABASE_ACCESS_TOKEN`, `NEXUS_SMOKE_NOTE_ID`, `NEXUS_SMOKE_TITLE`, or `NEXUS_SMOKE_CONTENT`.
- `backend/.env.local` exists and contains an `LLM_API_KEY`, but no provider/model/base URL values were available. The key value was not printed or copied.
- Running `python -m scripts.smoke_generate_map` exited before any request with missing required env vars: `SUPABASE_ACCESS_TOKEN`, `NEXUS_SMOKE_NOTE_ID`, `NEXUS_SMOKE_TITLE`, and `NEXUS_SMOKE_CONTENT`.

Conclusion:

- No Gemini provider call was made.
- No backend endpoint call was made.
- No code change is justified from this attempt.
- The next execution attempt needs a real signed-in user access token, owned note id/title/content, and Gemini provider env configured locally without committing secrets.

### Gemini Endpoint Smoke Result 2026-06-15

Result: passed locally from the user's PowerShell session against `http://127.0.0.1:5000`.

Safe output recorded:

```text
Smoke test passed.
Backend: http://127.0.0.1:5000
Map title: Core Branches of Psychology
Nodes: 6 (with evidence: 5)
Edges: 5 (with evidence: 5)
```

Conclusion:

- Gemini can use the existing OpenAI-compatible provider path for endpoint-level map generation.
- The backend response contract remained compatible with the smoke script: `map_title`, `nodes`, and `edges`.
- Node and edge evidence were present in the generated response.
- No backend or Flutter code change is justified from this successful compatibility run.
- Invalid Gemini model fallback has also been confirmed locally.

### Gemini Invalid-Model Fallback Result 2026-06-15

Result: passed locally from the user's PowerShell session after deliberately breaking `LLM_MODEL`.

Safe output recorded:

```text
Model restored, confirmed map still generates even with broken LLM model.
```

Conclusion:

- Invalid Gemini model configuration did not break `/generate-map-from-note`.
- The backend fell back safely enough for map generation to continue.
- The valid Gemini model was restored after the fallback check.
- No backend or Flutter code change is justified from this fallback result.

### Gemini Flutter Persistence/Reopen Result 2026-06-15

Result: passed on device with the valid Gemini model restored.

Safe output recorded:

- Generated map opened successfully after generation.
- Saved generated map reopened successfully from Flutter.
- Evidence sheet opened without crashes.
- No provider-specific details appeared in Flutter.
- Observed issue: generated output quality needs improvement. The root node had no saved node evidence, edge evidence repeated the map title, relationship labels were generic (`branch of`), and the dense graph layout caused bottom-node labels to overlap on phone.

Conclusion:

- Gemini provider output can pass through the current backend contract and Flutter persistence path without architecture changes.
- The current weakness is output quality and presentation clarity, not provider plumbing, Supabase persistence, or the `map_title`/`nodes`/`edges` response contract.
- Any fix should be planned as a separate prompt/output-quality and map clarity slice with tests, preserving deterministic fallback and the current Flutter/Supabase ownership split.

### Baseline Fallback

No `LLM_*` config:

- Result: Pass
- Node count: 2
- Edge count: 1
- Evidence count: evidence fields were present and the evidence sheet opened/closed safely, but evidence quality was weak.
- Notes:
  - Physical phone reached the local Flask backend through `AI_BACKEND_BASE_URL=http://192.168.1.3:5000`.
  - Backend log recorded `status=200 reason=ok` for note `5039c0ae-aa46-4650-a07a-95e809aa52f2`, with `nodes=2` and `edges=1`.
  - Supabase rows were updated after generation.
  - An earlier `401 invalid_or_expired_token` was resolved by correcting the backend Supabase configuration.
  - Evidence display was safe, but the deterministic fallback produced a large raw text chunk as node/edge evidence because the note content was pasted as one dense paragraph with missing spaces after periods.
  - Source text used for the baseline note:

```text
Core Branches of Psychology

Cognitive Psychology: Investigates mental processes like memory, problem-solving, decision-making, and language.Social Psychology: Studies how the presence of others and societal norms influence our behaviors, such as conformity and group dynamics.Developmental Psychology: Tracks human cognitive, emotional, and social growth across the entire lifespan, from infancy to old age.Clinical Psychology: Focuses on the diagnosis, prevention, and treatment of mental health conditions and psychological distress.Personality Psychology: Examines what makes each individual unique, focusing on inherent traits and behavioral patterns
```

### Provider Success Path

Valid provider config:

- Result: Blocked by provider quota; credentials were created and loaded locally, but OpenAI returned `429 insufficient_quota`.
- Node count: not tested
- Edge count: not tested
- Node evidence count: not tested
- Edge evidence count: not tested
- Notes:
  - A key named `Nexus provider smoke test` was created through the secure OpenAI Platform flow and saved locally as `LLM_API_KEY` in `backend/.env.local`.
  - `backend/.env.local` is ignored by Git and must not be committed.
  - Provider preflight used `LLM_PROVIDER=openai_compatible`, `LLM_MODEL=gpt-5.4-mini`, and `LLM_BASE_URL=https://api.openai.com/v1/chat/completions`.
  - The provider request reached OpenAI, but OpenAI returned `429 insufficient_quota`.
  - This is an account quota/billing blocker, not a Nexus response-shape failure.
  - Re-run this path after quota/billing is available.

### Provider Fallback Path

Invalid provider config:

- Result: Backend generation-layer preflight passed; Gemini invalid-model endpoint fallback also passed locally; Flutter fallback still pending.
- Fallback observed: yes, with deliberately invalid provider base URL.
- Response shape preserved: backend generated the normal deterministic map object with `map_title`, `nodes`, and `edges`.
- Notes:
  - Preflight used `LLM_PROVIDER=openai_compatible`, a dummy API key, `LLM_MODEL=gpt-5.4-mini`, and a deliberately invalid local base URL.
  - Backend fallback returned `nodes=3`, `edges=2`, `node_evidence=3`, and `edge_evidence=2`.
  - Local endpoint fallback was later confirmed with a deliberately invalid Gemini model.
  - Flutter fallback should still be run later by starting the backend with invalid provider config and generating from the phone.
  - Expected Flutter behavior remains: flow should not break, backend should fall back to deterministic generation, and the response should remain limited to `map_title`, `nodes`, and `edges`.

## Pass Criteria

The live provider smoke test passes when:

- deterministic generation works with no `LLM_*` config
- provider generation works with valid config
- invalid provider config falls back safely
- generated maps persist and reopen from Flutter
- node/edge evidence display remains safe when evidence is missing
- no provider-specific response fields appear in the endpoint response

## Current Risk

Risk is reduced after the successful local Gemini endpoint smoke, invalid-model fallback check, and device Flutter persistence/reopen verification. Remaining provider-related risk is now mostly output quality, graph readability, and evidence specificity.

The architecture is ready, baseline deterministic fallback has now passed on a physical phone, mock validation is passing, backend invalid-provider fallback has passed at generation-layer preflight, Gemini has returned a valid endpoint smoke response through the existing OpenAI-compatible provider path, invalid Gemini model fallback still allows map generation, and Flutter persistence/reopen works with valid Gemini output. OpenAI Platform remains blocked by account quota. Real provider behavior can still vary in formatting, response latency, evidence quality, and rate-limit behavior by provider/model.

Current observed product risk: deterministic fallback and Gemini provider output are safe to display but can be low quality. Gemini produced a structurally valid map, but evidence and labels were too repetitive/generic and the generated layout was hard to read on phone. This is not a provider-path failure, but it is strong evidence for prioritizing a prompt/output-quality and map clarity slice next.

## Future Recommendations

- After quota/billing is available, re-run the OpenAI Platform valid provider path and record only non-secret provider metadata.
- Prioritize prompt/output-quality work for Gemini output: more specific node evidence, less repetitive edge evidence, stronger relationship labels, and constraints that discourage title-only evidence.
- Consider a separate map readability slice if better provider output still creates overlapping labels or too-dense phone layouts.
- Keep the deterministic fallback as the reliability path even after provider output improves.
