# Step 7 Strict Mapping Table (node_test -> Nexus)

Purpose: ensure your prototype API shape maps cleanly to Nexus Step 7 persistence flow.

## A. Endpoint Mapping

| Prototype (`node_test`) | Nexus Step 7 |
|---|---|
| `POST /analyze` | `POST /generate-map-from-note` |
| Request `{ "text": "..." }` | Request `{ "note_id": "...", "title": "...", "content": "..." }` |
| Response `{ "ai_data": {...} }` | Response `{ "map_title": "...", "nodes": [...], "edges": [...] }` |

## B. Node Field Mapping

| Prototype Node Field | Nexus Response Field | Persistence Target |
|---|---|---|
| `id` | `id` | Temporary client id, then mapped to DB `map_nodes.id` |
| `name` | `label` | `map_nodes.label` |
| `type` (`Core/Support/Counter`) | `node_type` (`core/concept/counter` or chosen convention) | `map_nodes.node_type` |
| (optional detail text) | `body` | `map_nodes.body` |
| (optional reason/evidence) | `evidence` | `map_nodes.metadata.evidence` |
| (optional position) | `x`, `y` | `map_nodes.x`, `map_nodes.y` |

## C. Edge Field Mapping

| Prototype Link Field | Nexus Response Field | Persistence Target |
|---|---|---|
| `fromId` | `source_id` | mapped -> `map_edges.source_node_id` |
| `toId` | `target_id` | mapped -> `map_edges.target_node_id` |
| `type` (`Supports/Counters`) | `edge_type` (`related/supports/counters`) | `map_edges.edge_type` |
| (optional label) | `label` | `map_edges.label` |
| (optional reason/evidence) | `evidence` | `map_edges.metadata.evidence` |

## D. Verdict Mapping

| Prototype Field | Nexus Step 7 Status |
|---|---|
| `verdict` | Not persisted yet in current foundation Step 7 |

Notes:
- This is expected and does not block Step 7 completion.
- Verdict persistence/display belongs to the next module slice (AI verdict inquiry).

## E. Minimal Valid Nexus Response Example

```json
{
  "map_title": "Cell Biology Map",
  "nodes": [
    {
      "id": "n0",
      "label": "Cell Theory",
      "body": "All living things are made of cells.",
      "node_type": "core",
      "evidence": "All living things are made of cells.",
      "x": 0,
      "y": 0
    },
    {
      "id": "n1",
      "label": "Microscopy",
      "body": "Microscope observations supported the theory.",
      "node_type": "concept",
      "evidence": "Microscope observations supported the theory.",
      "x": 220,
      "y": 0
    }
  ],
  "edges": [
    {
      "source_id": "n0",
      "target_id": "n1",
      "label": "supported by",
      "edge_type": "related",
      "evidence": "Microscope observations supported the theory."
    }
  ]
}
```

## F. Step 7 Done Criteria (Using This Mapping)

1. Backend returns response matching section E shape.
2. Flutter request succeeds with `AI_BACKEND_BASE_URL` configured.
3. New rows appear in `maps` (with `source_note_id`), `map_nodes`, `map_edges`.
4. Dashboard refresh shows the new map.
5. Generated node and edge evidence is preserved in metadata and displayed from the generated-map evidence preview/Inspector when available.

