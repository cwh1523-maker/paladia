# Provider Smoke Test Notes

Date: 2026-06-13

Status: prepared, not yet executed with a live provider in this Codex session.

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

No real provider call has been recorded in this note yet.

## Live Provider Run Record

Fill this section after running the smoke test locally with real provider config.

Provider label:

Model label:

Date/time:

Backend URL:

Test note:

### Baseline Fallback

No `LLM_*` config:

- Result:
- Node count:
- Edge count:
- Evidence count:
- Notes:

### Provider Success Path

Valid provider config:

- Result:
- Node count:
- Edge count:
- Node evidence count:
- Edge evidence count:
- Notes:

### Provider Fallback Path

Invalid provider config:

- Result:
- Fallback observed:
- Response shape preserved:
- Notes:

## Pass Criteria

The live provider smoke test passes when:

- deterministic generation works with no `LLM_*` config
- provider generation works with valid config
- invalid provider config falls back safely
- generated maps persist and reopen from Flutter
- node/edge evidence display remains safe when evidence is missing
- no provider-specific response fields appear in the endpoint response

## Current Risk

Risk remains medium until a live provider run is recorded.

The architecture is ready, and mock validation is passing, but real provider behavior can still vary in formatting, response latency, evidence quality, and rate-limit behavior.

## Future Recommendations

- After the first live provider run, record the provider label and model label without storing secrets.
- If the provider returns weak or malformed evidence, tune the backend prompt in a separate small slice with tests.
- Keep the deterministic fallback as the reliability path even after provider output improves.
