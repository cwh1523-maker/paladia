import json
import unittest
from unittest.mock import patch

from app.server import (
    _generate_map,
    _generate_map_deterministic,
    _generate_map_with_llm,
    _load_json_object_from_text,
    _normalize_generated_map_payload,
    create_app,
)


class GenerateMapFromNoteEndpointTests(unittest.TestCase):
    def setUp(self) -> None:
        self.app = create_app()
        self.client = self.app.test_client()
        self.payload = {
            'note_id': 'test-note-id',
            'title': 'Test Note',
            'content': 'Line one. Line two. Line three.',
        }

    def _post(self, token: str | None = None, payload: dict | None = None):
        headers = {}
        if token is not None:
            headers['Authorization'] = f'Bearer {token}'
        return self.client.post(
            '/generate-map-from-note',
            json=payload if payload is not None else self.payload,
            headers=headers,
        )

    def test_returns_401_when_auth_header_is_missing(self):
        with patch('app.server._is_supabase_backend_configured', return_value=True):
            response = self._post(token=None)
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.get_json()['error'], 'missing or invalid Authorization header')

    def test_returns_500_when_backend_supabase_config_is_missing(self):
        with patch('app.server._is_supabase_backend_configured', return_value=False):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 500)
        self.assertEqual(response.get_json()['error'], 'backend Supabase configuration is missing')

    def test_returns_401_when_token_is_invalid(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value=None),
        ):
            response = self._post(token='bad-token')
        self.assertEqual(response.status_code, 401)
        self.assertEqual(response.get_json()['error'], 'invalid or expired access token')

    def test_returns_404_when_note_is_not_found(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='not_found'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 404)
        self.assertEqual(response.get_json()['error'], 'note not found')

    def test_returns_400_when_note_id_is_missing(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': '',
                    'title': 'Test Note',
                    'content': 'Line one.',
                },
            )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.get_json()['error'], 'note_id is required')

    def test_returns_400_when_title_is_missing(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': '',
                    'content': 'Line one.',
                },
            )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.get_json()['error'], 'title is required')

    def test_returns_400_when_content_is_missing(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': 'Test Note',
                    'content': '',
                },
            )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(response.get_json()['error'], 'content is required')

    def test_returns_403_when_note_is_forbidden(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='forbidden'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 403)
        self.assertEqual(response.get_json()['error'], 'forbidden')

    def test_returns_500_when_ownership_check_fails(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='error'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 500)
        self.assertEqual(response.get_json()['error'], 'ownership check failed')

    def test_returns_200_with_nodes_and_edges_on_success(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='ok'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 200)
        data = response.get_json()
        self.assertIn('map_title', data)
        self.assertIn('nodes', data)
        self.assertIn('edges', data)
        self.assertGreaterEqual(len(data['nodes']), 1)
        self.assertGreaterEqual(len(data['edges']), 0)


class MapGenerationHelperTests(unittest.TestCase):
    def test_generation_falls_back_to_deterministic_when_llm_config_is_missing(self):
        with patch.dict('os.environ', {}, clear=True):
            generated = _generate_map(
                title='Fallback',
                content='First idea. Second idea.',
            )

        self.assertEqual(generated['map_title'], 'Fallback Map')
        self.assertGreaterEqual(len(generated['nodes']), 1)

    def test_generation_uses_provider_when_configured_and_payload_is_valid(self):
        provider_payload = {
            'map_title': 'Provider Map',
            'nodes': [
                {
                    'id': 'core',
                    'label': 'Recall',
                    'body': 'Recall improves with linked cues.',
                    'node_type': 'core',
                    'evidence': 'Recall improves with linked cues.',
                },
                {
                    'id': 'cue',
                    'label': 'Cue',
                    'evidence': 'linked cues',
                },
            ],
            'edges': [
                {
                    'source_id': 'core',
                    'target_id': 'cue',
                    'label': 'uses',
                    'edge_type': 'supports',
                    'evidence': 'linked cues',
                },
            ],
        }

        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'test-key',
                    'LLM_MODEL': 'test-model',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch(
                'app.server._call_openai_compatible_provider',
                return_value={
                    'choices': [
                        {
                            'message': {
                                'content': '```json\n'
                                + json.dumps(provider_payload)
                                + '\n```',
                            },
                        },
                    ],
                },
            ),
        ):
            generated = _generate_map(
                title='Recall',
                content='Recall improves with linked cues.',
            )

        self.assertEqual(generated['map_title'], 'Provider Map')
        self.assertEqual(generated['nodes'][0]['evidence'], 'Recall improves with linked cues.')
        self.assertEqual(generated['edges'][0]['evidence'], 'linked cues')

    def test_generation_falls_back_when_provider_call_fails(self):
        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'test-key',
                    'LLM_MODEL': 'test-model',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch('app.server._call_openai_compatible_provider', side_effect=TimeoutError),
        ):
            generated = _generate_map(
                title='Timeout',
                content='Provider timed out. Deterministic generation remains available.',
            )

        self.assertEqual(generated['map_title'], 'Timeout Map')
        self.assertGreaterEqual(len(generated['nodes']), 1)

    def test_generation_falls_back_when_provider_payload_is_malformed(self):
        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'test-key',
                    'LLM_MODEL': 'test-model',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch(
                'app.server._call_openai_compatible_provider',
                return_value={
                    'choices': [
                        {
                            'message': {
                                'content': '{"map_title":"Broken","nodes":[],"edges":[]}',
                            },
                        },
                    ],
                },
            ),
        ):
            generated = _generate_map(
                title='Malformed',
                content='A usable fallback node should still be produced.',
            )

        self.assertEqual(generated['map_title'], 'Malformed Map')
        self.assertGreaterEqual(len(generated['nodes']), 1)

    def test_generation_falls_back_when_provider_edges_reference_unknown_nodes(self):
        provider_payload = {
            'map_title': 'Unsafe Provider Map',
            'nodes': [{'id': 'a', 'label': 'A'}],
            'edges': [{'source_id': 'a', 'target_id': 'missing', 'label': 'invalid'}],
        }

        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'test-key',
                    'LLM_MODEL': 'test-model',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch('app.server._call_openai_compatible_provider', return_value=provider_payload),
        ):
            generated = _generate_map(
                title='Unsafe',
                content='Fallback should handle unsafe provider edges.',
            )

        self.assertEqual(generated['map_title'], 'Unsafe Map')

    def test_llm_generation_returns_none_when_provider_is_disabled(self):
        with patch.dict('os.environ', {'LLM_PROVIDER': 'disabled'}, clear=True):
            generated = _generate_map_with_llm(
                title='Disabled',
                content='This should use deterministic generation elsewhere.',
            )

        self.assertIsNone(generated)

    def test_json_loader_extracts_object_from_provider_text(self):
        payload = _load_json_object_from_text(
            'Here is the JSON:\n```json\n{"map_title":"Map","nodes":[],"edges":[]}\n```',
        )

        self.assertEqual(payload['map_title'], 'Map')

    def test_deterministic_generation_returns_valid_map_shape(self):
        generated = _generate_map_deterministic(
            title='Photosynthesis',
            content='Plants convert light into energy. Chlorophyll captures sunlight.',
        )

        self.assertEqual(generated['map_title'], 'Photosynthesis Map')
        self.assertGreaterEqual(len(generated['nodes']), 1)
        self.assertIn('edges', generated)
        first_node = generated['nodes'][0]
        self.assertEqual(first_node['id'], 'n0')
        self.assertEqual(first_node['node_type'], 'core')
        self.assertEqual(first_node['evidence'], first_node['body'])

    def test_normalize_accepts_valid_payload_and_preserves_evidence(self):
        normalized = _normalize_generated_map_payload(
            {
                'map_title': 'Cell Biology Map',
                'nodes': [
                    {
                        'id': 'a',
                        'label': 'Cell membrane',
                        'body': 'Controls movement in and out of the cell.',
                        'node_type': 'core',
                        'evidence': 'The membrane controls transport.',
                        'metadata': {'source_page': 2},
                        'x': 12,
                        'y': 24,
                    },
                    {
                        'id': 'b',
                        'label': 'Diffusion',
                        'evidence': 'Diffusion moves particles down a gradient.',
                    },
                ],
                'edges': [
                    {
                        'source_id': 'a',
                        'target_id': 'b',
                        'label': 'explains',
                        'edge_type': 'supports',
                        'evidence': 'Diffusion is a membrane transport process.',
                        'metadata': {'confidence': 'medium'},
                    },
                ],
            },
            fallback_title='Cell Biology',
        )

        self.assertEqual(normalized['map_title'], 'Cell Biology Map')
        self.assertEqual(normalized['nodes'][0]['evidence'], 'The membrane controls transport.')
        self.assertEqual(normalized['nodes'][0]['metadata'], {'source_page': 2})
        self.assertEqual(normalized['edges'][0]['evidence'], 'Diffusion is a membrane transport process.')
        self.assertEqual(normalized['edges'][0]['metadata'], {'confidence': 'medium'})

    def test_normalize_rejects_payload_without_valid_nodes(self):
        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Invalid Map',
                    'nodes': [{'id': 'a', 'label': '   '}],
                    'edges': [],
                },
                fallback_title='Invalid',
            )

    def test_normalize_handles_malformed_optional_values(self):
        normalized = _normalize_generated_map_payload(
            {
                'map_title': '   ',
                'nodes': [
                    {
                        'id': 123,
                        'label': 'Valid node',
                        'body': 456,
                        'node_type': '',
                        'evidence': 789,
                        'x': 'bad',
                        'y': True,
                    },
                ],
                'edges': 'not-a-list',
            },
            fallback_title='Fallback',
        )

        self.assertEqual(normalized['map_title'], 'Fallback Map')
        self.assertEqual(normalized['nodes'][0]['id'], 'n0')
        self.assertEqual(normalized['nodes'][0]['body'], None)
        self.assertEqual(normalized['nodes'][0]['node_type'], 'concept')
        self.assertNotIn('evidence', normalized['nodes'][0])
        self.assertEqual(normalized['nodes'][0]['x'], 0.0)
        self.assertEqual(normalized['nodes'][0]['y'], 0.0)
        self.assertEqual(normalized['edges'], [])

    def test_normalize_drops_edges_that_reference_unknown_nodes_or_self_loops(self):
        normalized = _normalize_generated_map_payload(
            {
                'map_title': 'Safe Edges',
                'nodes': [
                    {'id': 'a', 'label': 'A'},
                    {'id': 'b', 'label': 'B'},
                ],
                'edges': [
                    {'source_id': 'a', 'target_id': 'b', 'label': 'valid'},
                    {'source_id': 'a', 'target_id': 'missing', 'label': 'invalid'},
                    {'source_id': 'a', 'target_id': 'a', 'label': 'self'},
                ],
            },
            fallback_title='Safe',
        )

        self.assertEqual(len(normalized['edges']), 1)
        self.assertEqual(normalized['edges'][0]['label'], 'valid')


if __name__ == '__main__':
    unittest.main()
