import json
import unittest

from scripts.smoke_generate_map import (
    SmokeConfigError,
    SmokeValidationError,
    run_smoke_test,
)


class _FakeResponse:
    def __init__(self, payload: dict):
        self._payload = payload

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        return False

    def read(self):
        return json.dumps(self._payload).encode('utf-8')


class SmokeGenerateMapScriptTests(unittest.TestCase):
    def test_missing_required_env_vars_fails_before_request(self):
        calls = []

        def opener(*args, **kwargs):
            calls.append((args, kwargs))
            return _FakeResponse({})

        with self.assertRaises(SmokeConfigError):
            run_smoke_test(environ={}, opener=opener)

        self.assertEqual(calls, [])

    def test_valid_backend_response_returns_safe_summary(self):
        captured = {}

        def opener(req, timeout):
            captured['url'] = req.full_url
            captured['timeout'] = timeout
            captured['auth'] = req.get_header('Authorization')
            return _FakeResponse(
                {
                    'map_title': 'Provider Map',
                    'nodes': [
                        {'id': 'a', 'label': 'A', 'evidence': 'quoted source'},
                        {'id': 'b', 'label': 'B'},
                    ],
                    'edges': [
                        {
                            'source_id': 'a',
                            'target_id': 'b',
                            'metadata': {'evidence': 'relationship quote'},
                        },
                    ],
                },
            )

        summary = run_smoke_test(
            environ={
                'AI_BACKEND_BASE_URL': 'http://localhost:5000/',
                'SUPABASE_ACCESS_TOKEN': 'token-123',
                'NEXUS_SMOKE_NOTE_ID': 'note-123',
                'NEXUS_SMOKE_TITLE': 'Smoke Note',
                'NEXUS_SMOKE_CONTENT': 'Source text.',
            },
            opener=opener,
        )

        self.assertEqual(captured['url'], 'http://localhost:5000/generate-map-from-note')
        self.assertEqual(captured['timeout'], 30)
        self.assertEqual(captured['auth'], 'Bearer token-123')
        self.assertEqual(summary['map_title'], 'Provider Map')
        self.assertEqual(summary['node_count'], 2)
        self.assertEqual(summary['edge_count'], 1)
        self.assertEqual(summary['node_evidence_count'], 1)
        self.assertEqual(summary['edge_evidence_count'], 1)

    def test_unexpected_provider_specific_response_fields_are_rejected(self):
        def opener(req, timeout):
            return _FakeResponse(
                {
                    'map_title': 'Provider Map',
                    'nodes': [{'id': 'a', 'label': 'A'}],
                    'edges': [],
                    'provider': 'example',
                },
            )

        with self.assertRaises(SmokeValidationError):
            run_smoke_test(
                environ={
                    'SUPABASE_ACCESS_TOKEN': 'token-123',
                    'NEXUS_SMOKE_NOTE_ID': 'note-123',
                    'NEXUS_SMOKE_TITLE': 'Smoke Note',
                    'NEXUS_SMOKE_CONTENT': 'Source text.',
                },
                opener=opener,
            )


if __name__ == '__main__':
    unittest.main()
