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
EXPECTED_RESPONSE_KEYS = {'map_title', 'nodes', 'edges'}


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
    return _summarize_payload(payload, backend_url=config['backend_url'])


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
    if not isinstance(map_title, str) or not map_title.strip():
        raise SmokeValidationError('map_title must be a non-empty string')
    if not isinstance(nodes, list) or not nodes:
        raise SmokeValidationError('nodes must be a non-empty list')
    if not isinstance(edges, list):
        raise SmokeValidationError('edges must be a list')

    node_evidence_count = sum(1 for node in nodes if _has_evidence(node))
    edge_evidence_count = sum(1 for edge in edges if _has_evidence(edge))

    return {
        'backend_url': backend_url,
        'map_title': map_title,
        'node_count': len(nodes),
        'edge_count': len(edges),
        'node_evidence_count': node_evidence_count,
        'edge_evidence_count': edge_evidence_count,
    }


def _has_evidence(item: Any) -> bool:
    if not isinstance(item, dict):
        return False
    evidence = item.get('evidence')
    if isinstance(evidence, str) and evidence.strip():
        return True
    metadata = item.get('metadata')
    if not isinstance(metadata, dict):
        return False
    metadata_evidence = metadata.get('evidence')
    return isinstance(metadata_evidence, str) and metadata_evidence.strip()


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


if __name__ == '__main__':
    raise SystemExit(main())
