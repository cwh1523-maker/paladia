# Map Evidence Demo Walkthrough

Last updated: 2026-06-18

Purpose: give a short, supervisor-ready explanation of how Paladia answers: "Why does this node or connection exist?"

## Demo Positioning

This is source-grounded evidence display, not a live conversational reasoning engine.

The app stores short evidence snippets produced during map generation, then shows them when the user inspects a generated map. This keeps the FYP explanation credible without expanding into edge hit-testing, chat, or deeper provider-specific reasoning.

## User Walkthrough

1. Sign in with the demo account.
2. Open or create a note with enough source text to generate a map.
3. Go to `Studio`.
4. Generate the node map.
5. Open the generated map.
6. Point out that the map opens on a readable canvas with a compact status dock.
7. Tap a node.
8. Use the compact preview to show the first evidence snippet without leaving the map context.
9. Open the Evidence Inspector.
10. In the Evidence Inspector, explain:
   - the node title comes from the generated concept node
   - the node body is the generated description
   - node evidence is the saved source quote/reason for that node
   - related connections are derived from incoming and outgoing edges for the selected node
   - edge evidence explains why each saved connection exists
   - selected and related map elements are emphasized so the source explanation is easier to follow

## Technical Flow

1. Flutter sends note content to the Flask AI backend.
2. Backend validates the Supabase bearer token and note ownership.
3. Backend returns structured nodes and edges with evidence fields after rejecting vague provider output or falling back deterministically.
4. `AiMapRepository` parses the generated map payload and accepts evidence from direct fields or metadata.
5. `MapsRepository` persists:
   - nodes into `map_nodes`
   - node evidence into `map_nodes.metadata.evidence`
   - edges into `map_edges`
   - edge evidence into `map_edges.metadata.evidence`
6. `GeneratedMapScreen` loads nodes and edges through `MapsRepository`.
7. `MapNodeModel.evidence` and `MapEdgeModel.evidence` safely expose evidence text.
8. Tapping a node opens a compact read-only evidence preview.
9. Opening the Evidence Inspector shows the full selected-node and related-connection explanation.
10. `map_evidence_details.dart` derives incoming and outgoing related connections from already-loaded graph data.
11. The selected and related map elements remain emphasized while evidence is being inspected.

## What To Say In Defense

Short version:

> Paladia does not just draw an AI-generated map. It checks for useful generated evidence, stores the source evidence behind nodes and connections, then lets the user inspect that evidence from the map.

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

- Evidence quality is now guarded by prompt/output validation, but it still depends on source quality and provider behavior.
- The app does not yet support direct edge tap hit-testing.
- The app does not yet provide conversational "ask why" follow-up.
- The backend should still be described as validation plus generation, not advanced reasoning.

## Next Small Improvement

Before building larger AI features, run a timed demo rehearsal using this walkthrough and note any confusing wording, missing evidence cases, preview-placement issues, or places where the supervisor might ask for clearer source grounding.
