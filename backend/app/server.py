from __future__ import annotations

import re
from typing import Any

from flask import Flask, jsonify, request


def create_app() -> Flask:
    app = Flask(__name__)

    @app.get('/health')
    def health() -> tuple[dict[str, str], int]:
        return {'status': 'ok'}, 200

    @app.post('/generate-map-from-note')
    def generate_map_from_note() -> tuple[Any, int]:
        data = request.get_json(silent=True) or {}
        note_id = str(data.get('note_id', '')).strip()
        title = str(data.get('title', '')).strip()
        content = str(data.get('content', '')).strip()

        if not note_id:
            return jsonify({'error': 'note_id is required'}), 400
        if not title:
            return jsonify({'error': 'title is required'}), 400
        if not content:
            return jsonify({'error': 'content is required'}), 400

        # MVP fallback: deterministic extraction from note text.
        # Replace this with Gemini structured generation in the next iteration.
        segments = [
            segment.strip()
            for segment in re.split(r'[\n\r]+|(?<=[.!?])\s+', content)
            if segment.strip()
        ]

        seed_points = segments[:6] if segments else [title]

        nodes = []
        for index, sentence in enumerate(seed_points):
            node_id = f'n{index}'
            short_label = sentence[:48].strip()
            if len(sentence) > 48:
                short_label += '...'
            nodes.append(
                {
                    'id': node_id,
                    'label': short_label or f'Concept {index + 1}',
                    'body': sentence,
                    'node_type': 'core' if index == 0 else 'concept',
                    'evidence': sentence,
                    'x': float((index % 3) * 220),
                    'y': float((index // 3) * 180),
                }
            )

        edges = []
        for index in range(1, len(nodes)):
            edges.append(
                {
                    'source_id': 'n0',
                    'target_id': f'n{index}',
                    'label': 'supports',
                    'edge_type': 'related',
                    'evidence': nodes[index]['body'],
                }
            )

        return (
            jsonify(
                {
                    'map_title': f'{title} Map',
                    'nodes': nodes,
                    'edges': edges,
                }
            ),
            200,
        )

    return app
