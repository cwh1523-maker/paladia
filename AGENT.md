# AGENT.md

## Mission
Ship a working Flutter + Supabase FYP app with clear, testable features. Optimize for delivery speed, stability, and demo readiness, not framework perfection.

## Non-Negotiables
- Keep scope realistic for an FYP timeline.
- Prefer small, task-scoped changes over broad rewrites.
- Do not refactor unrelated files while implementing a task.
- Reuse existing patterns in `lib/app`, `lib/core`, `lib/features`, and `lib/shared`.
- Avoid adding new libraries unless the current stack cannot solve the problem.

## Refactor Policy
- Refactor only when it directly unblocks the current task or fixes a clear defect.
- If a refactor is optional, postpone it and note it in a short backlog item.
- No architectural migrations (state management, routing, folder model, backend strategy) without explicit request.

## Scope Guardrails (FYP)
- Prioritize must-have flows: auth, core feature journey, essential data sync, and basic error handling.
- Defer nice-to-haves: deep customization, complex animations, micro-optimizations, and speculative abstractions.
- Build the simplest solution that is maintainable by the current team.
- During polish, prioritize clarity, interaction quality, accessibility, and state completeness before adding net-new features.

## UI Consistency
- Keep the current Nexus dark workspace identity unless a task explicitly requests a broader visual redesign.
- Reuse the established mobile type scale before introducing new sizes: `12` for metadata/status, `14` for secondary labels and compact body text, `16` for primary titles/body, `18` for section headers, `20+` only for screen-level branding.
- Section labels such as `Workspace Summary`, `Account`, and status headings should use uppercase-style emphasis through weight and light letter spacing, not oversized text.
- Supporting text should stay at `12` with comfortable line height; avoid dropping below `12` for active UI copy.
- Prefer one primary weight jump per component: metadata `600`, content/title `600-700`, and avoid mixing many font weights inside the same small surface.
- When polishing new screens, align spacing and typography with nearby Nexus screens instead of inventing a separate visual language for each feature.

## Architecture Consistency
- Feature-first: keep business logic inside the relevant `lib/features/<feature>` area.
- Put cross-cutting utilities in `lib/core` or `lib/shared` only when truly reused.
- Keep Supabase access patterns consistent; extend existing service/repository style instead of introducing parallel styles.
- Keep UI/state patterns consistent with nearby feature code.
- Preserve `--dart-define` runtime config model for Supabase and AI backend URL.
- Do not bypass backend token and ownership checks in AI generation flow.
- Keep current graph direction: dot-first visuals and zoom-conditional labels.
- For this repo's Supabase streams, keep filter/sort client-side after `.stream(...)` when chaining is unsupported.

## Branching and Stability
- `master` is the stable baseline branch.
- Foundation hardening may continue on `master` only as small, verified commits.
- Post-foundation enhancements should use one scoped branch per batch.

## Token & Chat Efficiency
- Work in one focused task per chat.
- Start with assumptions, constraints, and target files.
- Keep responses concise: what changed, why, and what is next.
- Avoid long speculative design discussions unless requested.
- When uncertain, ask one precise question instead of proposing multiple architectures.

## Definition of Done (Per Task)
- Change is minimal and localized.
- Existing behavior is not regressed.
- Relevant checks pass (or clearly state what could not be run).
- Notes include only actionable follow-ups.
- If the task is polish-focused, it should improve the demo journey measurably rather than only restyling isolated screens.
