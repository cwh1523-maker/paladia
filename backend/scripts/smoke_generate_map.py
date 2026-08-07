from __future__ import annotations

import json
import os
import sys
from typing import Any, TextIO
from urllib import error, request as urlrequest


DEFAULT_BACKEND_URL = 'http://127.0.0.1:5000'
REQUIRED_ENV_VARS = (
    'SUPABASE_ACCESS_TOKEN',
    'NEXUS_SMOKE_NOTE_ID',
    'NEXUS_SMOKE_TITLE',
    'NEXUS_SMOKE_CONTENT',
)
EXPECTED_RESPONSE_KEYS = {'map_title', 'nodes', 'edges', 'generation'}
MAX_EVIDENCE_WORDS = 25
VAGUE_EDGE_LABELS = {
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


class SmokeConfigError(Exception):
    pass


class SmokeRequestError(Exception):
    pass


class SmokeValidationError(Exception):
    pass


def main() -> int:
    try:
        summary = run_smoke_test()
    except (SmokeConfigError, SmokeRequestError, SmokeValidationError) as exc:
        print(f'Smoke test failed: {exc}', file=sys.stderr)
        return 2

    _print_summary(summary, sys.stdout)
    return 0


def run_smoke_test(
    *,
    environ: dict[str, str] | None = None,
    opener: Any = urlrequest.urlopen,
) -> dict[str, Any]:
    env = environ if environ is not None else os.environ
    config = _read_config(env)
    payload = _request_generated_map(config=config, opener=opener)
    return _summarize_payload(
        payload,
        backend_url=config['backend_url'],
        note_title=config['title'],
    )


def _read_config(environ: dict[str, str]) -> dict[str, str]:
    missing = [name for name in REQUIRED_ENV_VARS if not environ.get(name, '').strip()]
    if missing:
        joined = ', '.join(missing)
        raise SmokeConfigError(f'missing required env var(s): {joined}')

    backend_url = environ.get('AI_BACKEND_BASE_URL', DEFAULT_BACKEND_URL).strip()
    if not backend_url:
        backend_url = DEFAULT_BACKEND_URL

    return {
        'backend_url': backend_url.rstrip('/'),
        'access_token': environ['SUPABASE_ACCESS_TOKEN'].strip(),
        'note_id': environ['NEXUS_SMOKE_NOTE_ID'].strip(),
        'title': environ['NEXUS_SMOKE_TITLE'].strip(),
        'content': environ['NEXUS_SMOKE_CONTENT'].strip(),
    }


def _request_generated_map(
    *,
    config: dict[str, str],
    opener: Any,
) -> dict[str, Any]:
    request_payload = {
        'note_id': config['note_id'],
        'title': config['title'],
        'content': config['content'],
    }
    data = json.dumps(request_payload).encode('utf-8')
    req = urlrequest.Request(
        f"{config['backend_url']}/generate-map-from-note",
        data=data,
        method='POST',
    )
    req.add_header('Authorization', f"Bearer {config['access_token']}")
    req.add_header('Content-Type', 'application/json')
    req.add_header('Accept', 'application/json')

    try:
        with opener(req, timeout=30) as response:
            response_payload = json.loads(response.read().decode('utf-8'))
    except error.HTTPError as http_error:
        body = _read_error_body(http_error)
        raise SmokeRequestError(
            f'backend returned HTTP {http_error.code}: {body}',
        ) from http_error
    except (error.URLError, TimeoutError) as request_error:
        raise SmokeRequestError(f'backend request failed: {request_error}') from request_error
    except json.JSONDecodeError as decode_error:
        raise SmokeRequestError('backend returned non-JSON response') from decode_error

    if not isinstance(response_payload, dict):
        raise SmokeValidationError('backend response JSON must be an object')
    return response_payload


def _read_error_body(http_error: error.HTTPError) -> str:
    try:
        body = http_error.read().decode('utf-8').strip()
    except Exception:
        body = ''
    return body or '<empty response body>'


def _summarize_payload(
    payload: dict[str, Any],
    *,
    backend_url: str,
    note_title: str,
) -> dict[str, Any]:
    unexpected_keys = set(payload.keys()) - EXPECTED_RESPONSE_KEYS
    missing_keys = EXPECTED_RESPONSE_KEYS - set(payload.keys())
    if missing_keys:
        raise SmokeValidationError(
            f'missing expected response key(s): {", ".join(sorted(missing_keys))}',
        )
    if unexpected_keys:
        raise SmokeValidationError(
            f'unexpected provider-specific response key(s): {", ".join(sorted(unexpected_keys))}',
        )

    map_title = payload.get('map_title')
    nodes = payload.get('nodes')
    edges = payload.get('edges')
    generation = payload.get('generation')
    if not isinstance(map_title, str) or not map_title.strip():
        raise SmokeValidationError('map_title must be a non-empty string')
    if not isinstance(nodes, list) or not nodes:
        raise SmokeValidationError('nodes must be a non-empty list')
    if not isinstance(edges, list):
        raise SmokeValidationError('edges must be a list')
    if not isinstance(generation, dict):
        raise SmokeValidationError('generation must be an object')
    generation_mode = generation.get('mode')
    if generation_mode not in {'provider', 'deterministic_fallback'}:
        raise SmokeValidationError('generation mode must be provider or deterministic_fallback')

    node_evidence_count = sum(1 for node in nodes if _has_evidence(node))
    edge_evidence_count = sum(1 for edge in edges if _has_evidence(edge))
    title_only_evidence_count = sum(
        1
        for item in [*nodes, *edges]
        if _has_title_only_evidence(item, map_title=map_title, note_title=note_title)
    )
    overlong_evidence_count = sum(1 for item in [*nodes, *edges] if _has_overlong_evidence(item))
    vague_edge_label_count = sum(1 for edge in edges if _has_vague_edge_label(edge))
    if node_evidence_count != len(nodes):
        raise SmokeValidationError('every node must include evidence')
    if edge_evidence_count != len(edges):
        raise SmokeValidationError('every edge must include evidence')
    if title_only_evidence_count:
        raise SmokeValidationError('evidence must not repeat only the map or note title')
    if overlong_evidence_count:
        raise SmokeValidationError(f'evidence quotes must stay under {MAX_EVIDENCE_WORDS} words')
    if vague_edge_label_count:
        raise SmokeValidationError('edge labels must avoid vague relationship text')

    return {
        'backend_url': backend_url,
        'map_title': map_title,
        'node_count': len(nodes),
        'edge_count': len(edges),
        'node_evidence_count': node_evidence_count,
        'edge_evidence_count': edge_evidence_count,
        'title_only_evidence_count': title_only_evidence_count,
        'overlong_evidence_count': overlong_evidence_count,
        'vague_edge_label_count': vague_edge_label_count,
        'generation_mode': generation_mode,
        'generation_model': generation.get('model'),
        'fallback_reason': generation.get('fallback_reason'),
    }


def _has_evidence(item: Any) -> bool:
    return _evidence_text(item) is not None


def _evidence_text(item: Any) -> str | None:
    if not isinstance(item, dict):
        return None
    evidence = item.get('evidence')
    if isinstance(evidence, str) and evidence.strip():
        return evidence.strip()
    metadata = item.get('metadata')
    if not isinstance(metadata, dict):
        return None
    metadata_evidence = metadata.get('evidence')
    if isinstance(metadata_evidence, str) and metadata_evidence.strip():
        return metadata_evidence.strip()
    return None


def _has_title_only_evidence(item: Any, *, map_title: str, note_title: str) -> bool:
    evidence = _evidence_text(item)
    if evidence is None:
        return False
    normalized_evidence = _normalize_comparison_text(evidence)
    title_values = {
        _normalize_comparison_text(map_title),
        _normalize_comparison_text(note_title),
        _normalize_comparison_text(f'{note_title} Map'),
    }
    return normalized_evidence in title_values


def _has_overlong_evidence(item: Any) -> bool:
    evidence = _evidence_text(item)
    if evidence is None:
        return False
    return len(evidence.split()) > MAX_EVIDENCE_WORDS


def _has_vague_edge_label(edge: Any) -> bool:
    if not isinstance(edge, dict):
        return False
    label = edge.get('label')
    if not isinstance(label, str):
        return False
    return _normalize_comparison_text(label) in VAGUE_EDGE_LABELS


def _normalize_comparison_text(value: str) -> str:
    return ' '.join(value.split()).lower()


def _print_summary(summary: dict[str, Any], output: TextIO) -> None:
    print('Smoke test passed.', file=output)
    print(f"Backend: {summary['backend_url']}", file=output)
    print(f"Map title: {summary['map_title']}", file=output)
    print(
        f"Nodes: {summary['node_count']} "
        f"(with evidence: {summary['node_evidence_count']})",
        file=output,
    )
    print(
        f"Edges: {summary['edge_count']} "
        f"(with evidence: {summary['edge_evidence_count']})",
        file=output,
    )
    print(
        f"Vague edge labels: {summary['vague_edge_label_count']}",
        file=output,
    )
    print(
        f"Title-only evidence: {summary['title_only_evidence_count']}",
        file=output,
    )
    print(
        f"Overlong evidence quotes: {summary['overlong_evidence_count']}",
        file=output,
    )


if __name__ == '__main__':
    raise SystemExit(main())
