from __future__ import annotations

import json
import logging
import os
import re
import time
import uuid
from urllib import error, parse, request as urlrequest
from typing import Any

from flask import Flask, jsonify, request


def create_app() -> Flask:
    app = Flask(__name__)
    logger = app.logger
    logger.setLevel(logging.INFO)

    @app.get('/health')
    def health() -> tuple[dict[str, str], int]:
        return {'status': 'ok'}, 200

    @app.post('/generate-map-from-note')
    def generate_map_from_note() -> tuple[Any, int]:
        request_id = str(uuid.uuid4())
        started_at = time.perf_counter()

        if not _is_supabase_backend_configured():
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                status_code=500,
                reason='missing_supabase_backend_config',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'backend Supabase configuration is missing'}), 500

        access_token = _extract_bearer_token()
        if access_token is None:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                status_code=401,
                reason='missing_auth_header',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'missing or invalid Authorization header'}), 401

        user_id = _resolve_user_id(access_token)
        if user_id is None:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                status_code=401,
                reason='invalid_or_expired_token',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'invalid or expired access token'}), 401

        data = request.get_json(silent=True) or {}
        note_id = str(data.get('note_id', '')).strip()
        title = str(data.get('title', '')).strip()
        content = str(data.get('content', '')).strip()

        if not note_id:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                status_code=400,
                reason='missing_note_id',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'note_id is required'}), 400
        if not title:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=400,
                reason='missing_title',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'title is required'}), 400
        if not content:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=400,
                reason='missing_content',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'content is required'}), 400

        ownership = _verify_note_ownership(note_id=note_id, access_token=access_token)
        if ownership == 'not_found':
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=404,
                reason='note_not_found',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'note not found'}), 404
        if ownership == 'forbidden':
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=403,
                reason='forbidden_note_access',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'forbidden'}), 403
        if ownership == 'error':
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=500,
                reason='ownership_check_failed',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'ownership check failed'}), 500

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

        response = (
            jsonify(
                {
                    'map_title': f'{title} Map',
                    'nodes': nodes,
                    'edges': edges,
                }
            ),
            200,
        )
        _log_generation_event(
            logger=logger,
            request_id=request_id,
            user_id=user_id,
            note_id=note_id,
            status_code=200,
            reason='ok',
            elapsed_ms=_elapsed_ms(started_at),
            node_count=len(nodes),
            edge_count=len(edges),
        )
        return response

    return app


def _extract_bearer_token() -> str | None:
    auth_header = request.headers.get('Authorization', '').strip()
    if not auth_header.startswith('Bearer '):
        return None
    token = auth_header.removeprefix('Bearer ').strip()
    return token or None


def _is_supabase_backend_configured() -> bool:
    supabase_url = os.getenv('SUPABASE_URL', '').strip()
    supabase_anon_key = os.getenv('SUPABASE_ANON_KEY', '').strip()
    return bool(supabase_url and supabase_anon_key)


def _resolve_user_id(access_token: str) -> str | None:
    supabase_url = os.getenv('SUPABASE_URL', '').strip()
    supabase_anon_key = os.getenv('SUPABASE_ANON_KEY', '').strip()
    if not supabase_url or not supabase_anon_key:
        return None

    endpoint = f"{supabase_url.rstrip('/')}/auth/v1/user"
    req = urlrequest.Request(endpoint, method='GET')
    req.add_header('apikey', supabase_anon_key)
    req.add_header('Authorization', f'Bearer {access_token}')

    try:
        with urlrequest.urlopen(req, timeout=8) as response:
            payload = json.loads(response.read().decode('utf-8'))
            user_id = payload.get('id')
            if isinstance(user_id, str) and user_id.strip():
                return user_id.strip()
    except (error.URLError, error.HTTPError, json.JSONDecodeError, TimeoutError):
        return None
    return None


def _verify_note_ownership(note_id: str, access_token: str) -> str:
    supabase_url = os.getenv('SUPABASE_URL', '').strip()
    supabase_anon_key = os.getenv('SUPABASE_ANON_KEY', '').strip()
    if not supabase_url or not supabase_anon_key:
        return 'error'

    base = f"{supabase_url.rstrip('/')}/rest/v1/notes"
    query = parse.urlencode(
        {
            'id': f'eq.{note_id}',
            'select': 'id',
            'limit': '1',
        },
    )
    req = urlrequest.Request(f'{base}?{query}', method='GET')
    req.add_header('apikey', supabase_anon_key)
    req.add_header('Authorization', f'Bearer {access_token}')

    try:
        with urlrequest.urlopen(req, timeout=8) as response:
            payload = json.loads(response.read().decode('utf-8'))
            if isinstance(payload, list) and payload:
                return 'ok'
            return 'not_found'
    except error.HTTPError as http_error:
        if http_error.code in (401, 403):
            return 'forbidden'
        return 'error'
    except (error.URLError, json.JSONDecodeError, TimeoutError):
        return 'error'


def _elapsed_ms(started_at: float) -> int:
    return int((time.perf_counter() - started_at) * 1000)


def _mask_user_id(user_id: str | None) -> str:
    if not user_id:
        return '-'
    if len(user_id) <= 8:
        return user_id
    return f'{user_id[:4]}...{user_id[-4:]}'


def _log_generation_event(
    *,
    logger: logging.Logger,
    request_id: str,
    status_code: int,
    reason: str,
    elapsed_ms: int,
    user_id: str | None = None,
    note_id: str | None = None,
    node_count: int | None = None,
    edge_count: int | None = None,
) -> None:
    fields = [
        'event=generate_map_from_note',
        f'request_id={request_id}',
        f'status={status_code}',
        f'reason={reason}',
        f'elapsed_ms={elapsed_ms}',
        f'user={_mask_user_id(user_id)}',
        f'note_id={note_id or "-"}',
    ]
    if node_count is not None:
        fields.append(f'nodes={node_count}')
    if edge_count is not None:
        fields.append(f'edges={edge_count}')
    logger.info(' '.join(fields))
