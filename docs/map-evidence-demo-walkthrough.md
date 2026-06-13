# Map Evidence Demo Walkthrough

Last updated: 2026-06-13

Purpose: give a short, supervisor-ready explanation of how Nexus answers: "Why does this node or connection exist?"

## Demo Positioning

This is source-grounded evidence display, not a live conversational reasoning engine.

The app stores short evidence snippets produced during map generation, then shows them when the user inspects a generated map. This keeps the FYP explanation credible without expanding into edge hit-testing, chat, or deeper provider-specific reasoning.

## User Walkthrough

1. Sign in with the demo account.
2. Open or create a note with enough source text to generate a map.
3. Go to `Studio`.
4. Generate the node map.
5. Open the generated map.
6. Tap a node.
7. Point out the selected-node highlight.
8. In the evidence sheet, explain:
   - the node title comes from the generated concept node
   - the node body is the generated description
   - node evidence is the saved source quote/reason for that node
   - related connections are derived from incoming and outgoing edges for the selected node
   - edge evidence explains why each saved connection exists

## Technical Flow

1. Flutter sends note content to the Flask AI backend.
2. Backend validates the Supabase bearer token and note ownership.
3. Backend returns structured nodes and edges with evidence fields.
4. `AiMapRepository` parses the generated map payload.
5. `MapsRepository` persists:
   - nodes into `map_nodes`
   - node evidence into `map_nodes.metadata.evidence`
   - edges into `map_edges`
   - edge evidence into `map_edges.metadata.evidence`
6. `GeneratedMapScreen` loads nodes and edges through `MapsRepository`.
7. `MapNodeModel.evidence` and `MapEdgeModel.evidence` safely expose evidence text.
8. Tapping a node opens a read-only bottom sheet.
9. `map_evidence_details.dart` derives incoming and outgoing related connections from already-loaded graph data.
10. The selected node remains highlighted while the sheet is open.

## What To Say In Defense

Short version:

> Nexus does not just draw an AI-generated map. It stores the source evidence behind nodes and connections, then lets the user inspect that evidence from the map.

Architecture version:

> Supabase remains the source of truth for persisted maps. Evidence is stored as JSON metadata on nodes and edges, so old rows remain compatible and future evidence fields can be added without changing the core graph tables again.

Scope version:

> I kept this intentionally simple for the FYP. The current version shows saved evidence in a read-only panel. Direct edge tapping and conversational follow-up are deferred because they add interaction and AI scope beyond the stable demo loop.

## Safe Fallbacks

- If a node has no evidence, the sheet says no node evidence is saved.
- If a connection has no evidence, the sheet says no edge evidence is saved.
- If an old map was created before evidence support, the map still opens and uses fallback text.
- If an edge points to a node that is not loaded, it is skipped in the evidence summary.

## Known Limits

- Evidence quality depends on the current MVP generation logic.
- The app does not yet support direct edge tap hit-testing.
- The app does not yet provide conversational "ask why" follow-up.
- The backend should still be described as validation plus generation, not advanced reasoning.

## Next Small Improvement

Before building larger AI features, run a timed demo rehearsal using this walkthrough and note any confusing wording, missing evidence cases, or places where the supervisor might ask for clearer source grounding.
