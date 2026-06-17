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


_LLM_PROVIDER_OPENAI_COMPATIBLE = 'openai_compatible'
_LLM_PROVIDER_DISABLED_VALUES = {'', 'disabled', 'off', 'false', 'none', 'deterministic'}
_LLM_TIMEOUT_SECONDS = 20
_MAX_EVIDENCE_WORDS = 25
_VAGUE_EDGE_LABELS = {
    'associated with',
    'about',
    'branch of',
    'connected',
    'connected to',
    'has',
    'is',
    'is a',
    'linked',
    'linked to',
    'mentions',
    'related',
    'related to',
}
_LLM_SYSTEM_PROMPT = (
    'You are an extraction engine for Nexus, an educational note-to-map app. '
    'Create an evidence-grounded concept map using only the provided note. '
    'Do not use outside knowledge, assumptions, or facts that are not present in the note. '
    'Return valid JSON only, with no markdown, code fences, prose, or explanation. '
    'The JSON object must contain exactly map_title, nodes, and edges. '
    'Each node must include id, label, body, node_type, x, y, and evidence. '
    'Each edge must include source_id, target_id, label, edge_type, and evidence. '
    'Copy evidence directly from the note for every node and every edge; prefer short quotes under 25 words. '
    'Use 3 to 8 nodes and 2 to 10 edges unless the note is too short. '
    'Prefer meaningful educational concepts over generic words or section labels. '
    'Use simple stable node ids such as node_1, node_2, and node_3. '
    'Ensure every edge source_id and target_id matches an existing node id. '
    'Create an edge only when the note provides evidence for that relationship. '
    'Prefer specific edge labels such as causes, supports, depends on, contrasts with, '
    'leads to, is part of, is example of, explains, improves, reduces, or requires. '
    'Avoid vague edge labels like related to, connected to, associated with, or is a unless no clearer relationship exists.'
)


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

        generated_map = _generate_map(title=title, content=content)

        response = (
            jsonify(
                {
                    'map_title': generated_map['map_title'],
                    'nodes': generated_map['nodes'],
                    'edges': generated_map['edges'],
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
            node_count=len(generated_map['nodes']),
            edge_count=len(generated_map['edges']),
        )
        return response

    return app


def _generate_map(*, title: str, content: str) -> dict[str, Any]:
    generated_map = _generate_map_with_llm(title=title, content=content)
    if generated_map is not None:
        return generated_map
    return _generate_map_deterministic(title=title, content=content)


def _generate_map_with_llm(*, title: str, content: str) -> dict[str, Any] | None:
    provider = os.getenv('LLM_PROVIDER', '').strip().lower()
    if provider in _LLM_PROVIDER_DISABLED_VALUES:
        return None
    if provider != _LLM_PROVIDER_OPENAI_COMPATIBLE:
        return None

    api_key = os.getenv('LLM_API_KEY', '').strip()
    model = os.getenv('LLM_MODEL', '').strip()
    base_url = os.getenv('LLM_BASE_URL', '').strip()
    if not api_key or not model or not base_url:
        return None

    try:
        payload = _call_openai_compatible_provider(
            api_key=api_key,
            model=model,
            base_url=base_url,
            title=title,
            content=content,
        )
        generated_payload = _extract_provider_map_payload(payload)
        if _payload_has_unsafe_edges(generated_payload):
            return None
        return _normalize_generated_map_payload(
            generated_payload,
            fallback_title=title,
            require_evidence=True,
        )
    except (
        ValueError,
        KeyError,
        TypeError,
        error.URLError,
        error.HTTPError,
        json.JSONDecodeError,
        TimeoutError,
    ):
        return None


def _call_openai_compatible_provider(
    *,
    api_key: str,
    model: str,
    base_url: str,
    title: str,
    content: str,
) -> dict[str, Any]:
    request_payload = {
        'model': model,
        'messages': _build_llm_map_messages(title=title, content=content),
        'temperature': 0.2,
        'response_format': {'type': 'json_object'},
    }
    data = json.dumps(request_payload).encode('utf-8')
    req = urlrequest.Request(base_url, data=data, method='POST')
    req.add_header('Authorization', f'Bearer {api_key}')
    req.add_header('Content-Type', 'application/json')
    req.add_header('Accept', 'application/json')

    with urlrequest.urlopen(req, timeout=_LLM_TIMEOUT_SECONDS) as response:
        return json.loads(response.read().decode('utf-8'))


def _build_llm_map_messages(*, title: str, content: str) -> list[dict[str, str]]:
    return [
        {
            'role': 'system',
            'content': _LLM_SYSTEM_PROMPT,
        },
        {
            'role': 'user',
            'content': f'Title: {title}\n\nNote:\n{content}',
        },
    ]


def _extract_provider_map_payload(response_payload: dict[str, Any]) -> dict[str, Any]:
    choices = response_payload.get('choices')
    if isinstance(choices, list) and choices:
        message = choices[0].get('message') if isinstance(choices[0], dict) else None
        content = message.get('content') if isinstance(message, dict) else None
        if isinstance(content, str):
            return _load_json_object_from_text(content)

    if {'map_title', 'nodes', 'edges'}.intersection(response_payload.keys()):
        return response_payload
    raise ValueError('provider response did not include a map payload')


def _load_json_object_from_text(text: str) -> dict[str, Any]:
    stripped = text.strip()
    start = stripped.find('{')
    end = stripped.rfind('}')
    if start == -1 or end == -1 or end <= start:
        raise ValueError('provider response content did not include JSON')
    payload = json.loads(stripped[start : end + 1])
    if not isinstance(payload, dict):
        raise ValueError('provider response JSON must be an object')
    return payload


def _payload_has_unsafe_edges(payload: dict[str, Any]) -> bool:
    raw_nodes = payload.get('nodes')
    raw_edges = payload.get('edges')
    if not isinstance(raw_nodes, list) or not isinstance(raw_edges, list):
        return True

    valid_node_ids = {
        node_id
        for raw_node in raw_nodes
        if isinstance(raw_node, dict)
        for node_id in [_string_or_none(raw_node.get('id'))]
        if node_id is not None and _string_or_none(raw_node.get('label')) is not None
    }
    if not valid_node_ids:
        return False

    for raw_edge in raw_edges:
        if not isinstance(raw_edge, dict):
            return True
        source_id = _string_or_none(raw_edge.get('source_id'))
        target_id = _string_or_none(raw_edge.get('target_id'))
        if source_id is None or target_id is None:
            return True
        if source_id not in valid_node_ids or target_id not in valid_node_ids:
            return True
        if source_id == target_id:
            return True
    return False


def _generate_map_deterministic(*, title: str, content: str) -> dict[str, Any]:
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

    return _normalize_generated_map_payload(
        {
            'map_title': f'{title} Map',
            'nodes': nodes,
            'edges': edges,
        },
        fallback_title=title,
    )


def _normalize_generated_map_payload(
    payload: dict[str, Any],
    *,
    fallback_title: str,
    require_evidence: bool = False,
) -> dict[str, Any]:
    map_title = _string_or_none(payload.get('map_title')) or f'{fallback_title} Map'
    raw_nodes = payload.get('nodes')
    raw_edges = payload.get('edges')
    if not isinstance(raw_nodes, list):
        raise ValueError('generated map payload must include a nodes list')
    if not isinstance(raw_edges, list):
        raw_edges = []

    nodes: list[dict[str, Any]] = []
    used_node_ids: set[str] = set()
    for index, raw_node in enumerate(raw_nodes):
        if not isinstance(raw_node, dict):
            continue

        label = _string_or_none(raw_node.get('label'))
        if label is None:
            continue

        node_id = _string_or_none(raw_node.get('id')) or f'n{index}'
        if node_id in used_node_ids:
            node_id = _next_available_node_id(used_node_ids, index)
        used_node_ids.add(node_id)

        node = {
            'id': node_id,
            'label': label,
            'body': _string_or_none(raw_node.get('body')),
            'node_type': _string_or_none(raw_node.get('node_type')) or 'concept',
            'x': _number_or_default(raw_node.get('x'), 0.0),
            'y': _number_or_default(raw_node.get('y'), 0.0),
        }
        evidence = _quality_checked_evidence(
            _raw_evidence_value(raw_node),
            map_title=map_title,
            fallback_title=fallback_title,
        )
        if require_evidence and evidence is None:
            raise ValueError('generated map provider node must include evidence')
        if evidence is not None:
            node['evidence'] = evidence
        metadata = _metadata_with_evidence(raw_node.get('metadata'), evidence)
        if metadata is not None:
            node['metadata'] = metadata
        nodes.append(node)

    if not nodes:
        raise ValueError('generated map payload must include at least one valid node')

    valid_node_ids = {node['id'] for node in nodes}
    edges: list[dict[str, Any]] = []
    for raw_edge in raw_edges:
        if not isinstance(raw_edge, dict):
            continue

        source_id = _string_or_none(raw_edge.get('source_id'))
        target_id = _string_or_none(raw_edge.get('target_id'))
        if source_id not in valid_node_ids or target_id not in valid_node_ids:
            continue
        if source_id == target_id:
            continue

        evidence = _quality_checked_evidence(
            _raw_evidence_value(raw_edge),
            map_title=map_title,
            fallback_title=fallback_title,
        )
        if require_evidence and evidence is None:
            continue
        label = _quality_checked_edge_label(raw_edge.get('label'))
        if require_evidence and label is None:
            continue

        edge = {
            'source_id': source_id,
            'target_id': target_id,
            'label': label,
            'edge_type': _string_or_none(raw_edge.get('edge_type')) or 'related',
        }
        if evidence is not None:
            edge['evidence'] = evidence
        metadata = _metadata_with_evidence(raw_edge.get('metadata'), evidence)
        if metadata is not None:
            edge['metadata'] = metadata
        edges.append(edge)

    if require_evidence and len(nodes) > 1 and not edges:
        raise ValueError('generated map provider edges must include evidence')

    return {
        'map_title': map_title,
        'nodes': nodes,
        'edges': edges,
    }


def _quality_checked_evidence(
    value: Any,
    *,
    map_title: str,
    fallback_title: str,
) -> str | None:
    evidence = _string_or_none(value)
    if evidence is None:
        return None
    if _is_title_only_evidence(evidence, map_title=map_title, fallback_title=fallback_title):
        return None
    return _limit_words(evidence, _MAX_EVIDENCE_WORDS)


def _raw_evidence_value(item: Any) -> Any:
    if not isinstance(item, dict):
        return None
    evidence = item.get('evidence')
    if _string_or_none(evidence) is not None:
        return evidence
    metadata = item.get('metadata')
    if not isinstance(metadata, dict):
        return None
    return metadata.get('evidence')


def _metadata_with_evidence(value: Any, evidence: str | None) -> dict[str, Any] | None:
    metadata = _dict_or_none(value) or {}
    if evidence is not None:
        metadata['evidence'] = evidence
    return metadata or None


def _is_title_only_evidence(
    evidence: str,
    *,
    map_title: str,
    fallback_title: str,
) -> bool:
    normalized_evidence = _normalize_comparison_text(evidence)
    title_values = {
        _normalize_comparison_text(map_title),
        _normalize_comparison_text(fallback_title),
        _normalize_comparison_text(f'{fallback_title} Map'),
    }
    return normalized_evidence in title_values


def _quality_checked_edge_label(value: Any) -> str | None:
    label = _string_or_none(value)
    if label is None:
        return None
    if _normalize_comparison_text(label) in _VAGUE_EDGE_LABELS:
        return None
    return label


def _limit_words(value: str, max_words: int) -> str:
    words = value.split()
    if len(words) <= max_words:
        return value
    return ' '.join(words[:max_words])


def _normalize_comparison_text(value: str) -> str:
    return re.sub(r'\s+', ' ', value).strip().lower()


def _string_or_none(value: Any) -> str | None:
    if not isinstance(value, str):
        return None
    stripped = value.strip()
    return stripped or None


def _number_or_default(value: Any, default: float) -> float:
    if isinstance(value, bool):
        return default
    if isinstance(value, (int, float)):
        return float(value)
    return default


def _dict_or_none(value: Any) -> dict[str, Any] | None:
    if not isinstance(value, dict):
        return None
    return dict(value)


def _next_available_node_id(used_node_ids: set[str], seed_index: int) -> str:
    next_index = seed_index
    while True:
        candidate = f'n{next_index}'
        if candidate not in used_node_ids:
            return candidate
        next_index += 1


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
