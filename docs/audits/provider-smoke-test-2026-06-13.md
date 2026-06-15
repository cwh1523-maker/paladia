# Provider Smoke Test Notes

Date: 2026-06-13

Status: baseline fallback executed on a physical phone; provider credentials created; valid provider path blocked by OpenAI quota; invalid-provider fallback preflight passed.

## Purpose

Record how Nexus verifies the Slice 4B provider-neutral map generation path without making normal tests depend on a paid provider, network access, or API key availability.

This note is for FYP traceability. It should be updated after a real provider run is completed locally.

## Scope

In scope:

- Verify deterministic fallback when no `LLM_*` provider config is present.
- Verify the optional provider path when `LLM_PROVIDER=openai_compatible` and provider credentials are configured.
- Verify fallback when provider config is invalid or the provider cannot return usable output.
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

- Result: Backend generation-layer preflight passed; endpoint/Flutter fallback still pending.
- Fallback observed: yes, with deliberately invalid provider base URL.
- Response shape preserved: backend generated the normal deterministic map object with `map_title`, `nodes`, and `edges`.
- Notes:
  - Preflight used `LLM_PROVIDER=openai_compatible`, a dummy API key, `LLM_MODEL=gpt-5.4-mini`, and a deliberately invalid local base URL.
  - Backend fallback returned `nodes=3`, `edges=2`, `node_evidence=3`, and `edge_evidence=2`.
  - Full endpoint/Flutter fallback should still be run later by starting the backend with invalid provider config and generating from the phone.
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

Risk remains medium until a successful live provider run is recorded.

The architecture is ready, baseline deterministic fallback has now passed on a physical phone, mock validation is passing, and backend invalid-provider fallback has passed at generation-layer preflight. A real provider request reached OpenAI, but the account currently lacks available quota. Real provider behavior can still vary in formatting, response latency, evidence quality, and rate-limit behavior after quota is available.

Current observed product risk: deterministic fallback evidence is safe to display but can be low quality when source text is pasted as one dense paragraph. This is not a provider-path failure, but it is useful evidence for deciding whether a future Slice 4 should include prompt/segmentation/evidence-quality improvements after provider testing.

## Future Recommendations

- After quota/billing is available, re-run the valid provider path and record only non-secret provider metadata.
- If the provider returns weak or malformed evidence, tune the backend prompt in a separate small slice with tests.
- Keep the deterministic fallback as the reliability path even after provider output improves.
