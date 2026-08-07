import json
import logging
import random
import unittest
from unittest.mock import Mock, patch

from app.server import (
    _build_llm_quiz_messages,
    _build_llm_slides_messages,
    _build_quiz_source_material,
    _build_slides_source_material,
    _build_llm_map_messages,
    _call_openai_compatible_provider,
    _call_openai_compatible_quiz_provider,
    _call_openai_compatible_slides_provider,
    _generate_map,
    _generate_map_deterministic,
    _generate_map_with_trace,
    _generate_map_with_llm,
    _generate_quiz,
    _generate_quiz_deterministic,
    _generate_quiz_with_trace,
    _generate_slides,
    _generate_slides_with_trace,
    _load_json_object_from_text,
    _log_generation_event,
    _map_quality_failure_reason,
    _normalize_generated_quiz_payload,
    _normalize_generated_slides_payload,
    _normalize_generated_map_payload,
    _quiz_concept_label,
    _randomize_quiz_option_positions,
    _is_predictable_quiz_answer_pattern,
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
        self.assertEqual(data['generation']['mode'], 'deterministic_fallback')
        self.assertIsNone(data['generation']['model'])
        self.assertEqual(data['generation']['fallback_reason'], 'provider_disabled')
        self.assertGreaterEqual(len(data['nodes']), 1)
        self.assertGreaterEqual(len(data['edges']), 0)


class GenerateQuizFromNoteEndpointTests(unittest.TestCase):
    def setUp(self) -> None:
        self.app = create_app()
        self.client = self.app.test_client()
        self.payload = {
            'note_id': 'test-note-id',
            'title': 'ERD Revision',
            'content': 'Entity relationship diagrams model entities, attributes, and relationships. '
            'Cardinality explains how many instances may participate in a relationship. '
            'Primary keys uniquely identify records. Foreign keys connect related tables. '
            'One-to-many relationships show that one entity instance can connect to many instances of another entity. '
            'Many-to-many relationships usually require a bridge table so each side can be represented clearly.',
        }

    def _post(self, token: str | None = None, payload: dict | None = None):
        headers = {}
        if token is not None:
            headers['Authorization'] = f'Bearer {token}'
        return self.client.post(
            '/generate-quiz-from-note',
            json=payload if payload is not None else self.payload,
            headers=headers,
        )

    def test_returns_401_when_auth_header_is_missing(self):
        with patch('app.server._is_supabase_backend_configured', return_value=True):
            response = self._post(token=None)
        self.assertEqual(response.status_code, 401)

    def test_returns_400_when_quiz_source_is_missing(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': 'Empty Note',
                    'content': '',
                    'pdf_source_text': '',
                },
            )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(
            response.get_json()['error'],
            'PDF source text or note content is required',
        )

    def test_returns_422_when_quiz_source_is_too_short(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': 'Short Note',
                    'content': 'too short for quiz',
                },
            )
        self.assertEqual(response.status_code, 422)

    def test_returns_200_with_questions_on_success(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='ok'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 200)
        data = response.get_json()
        self.assertIn('quiz_title', data)
        self.assertIn('questions', data)
        self.assertGreaterEqual(len(data['questions']), 4)
        self.assertIn(data['source_mode'], {'note', 'pdf', 'pdf_note'})
        self.assertEqual(data['generation']['mode'], 'deterministic_fallback')
        self.assertIsNone(data['generation']['model'])
        self.assertEqual(data['generation']['fallback_reason'], 'provider_disabled')


class GenerateSlidesFromNoteEndpointTests(unittest.TestCase):
    def setUp(self) -> None:
        self.app = create_app()
        self.client = self.app.test_client()
        self.payload = {
            'note_id': 'test-note-id',
            'title': 'ERD Revision',
            'content': 'Entity relationship diagrams model entities, attributes, and relationships. '
            'Cardinality explains how many instances may participate in a relationship. '
            'Primary keys uniquely identify records. Foreign keys connect related tables. '
            'One-to-many relationships show that one entity instance can connect to many instances of another entity. '
            'Many-to-many relationships usually require a bridge table so each side can be represented clearly.',
            'style': 'neutral_simple',
            'include_evidence': True,
        }

    def _post(self, token: str | None = None, payload: dict | None = None):
        headers = {}
        if token is not None:
            headers['Authorization'] = f'Bearer {token}'
        return self.client.post(
            '/generate-slides-from-note',
            json=payload if payload is not None else self.payload,
            headers=headers,
        )

    def test_returns_401_when_auth_header_is_missing(self):
        with patch('app.server._is_supabase_backend_configured', return_value=True):
            response = self._post(token=None)
        self.assertEqual(response.status_code, 401)

    def test_returns_400_when_slide_source_is_missing(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': 'Empty Note',
                    'content': '',
                    'pdf_source_text': '',
                },
            )
        self.assertEqual(response.status_code, 400)
        self.assertEqual(
            response.get_json()['error'],
            'PDF source text or note content is required',
        )

    def test_returns_422_when_slide_source_is_too_short(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
        ):
            response = self._post(
                token='ok-token',
                payload={
                    'note_id': 'test-note-id',
                    'title': 'Short Note',
                    'content': 'too short for slides',
                },
            )
        self.assertEqual(response.status_code, 422)

    def test_returns_200_with_slides_on_success(self):
        with (
            patch('app.server._is_supabase_backend_configured', return_value=True),
            patch('app.server._resolve_user_id', return_value='user-1234'),
            patch('app.server._verify_note_ownership', return_value='ok'),
        ):
            response = self._post(token='ok-token')
        self.assertEqual(response.status_code, 200)
        data = response.get_json()
        self.assertEqual(data['style'], 'neutral_simple')
        self.assertTrue(data['include_evidence'])
        self.assertIn('deck_title', data)
        self.assertIn('canva_outline', data)
        self.assertIn('slides', data)
        self.assertEqual(data['generation']['mode'], 'deterministic_fallback')
        self.assertIsNone(data['generation']['model'])
        self.assertEqual(data['generation']['fallback_reason'], 'provider_disabled')
        self.assertGreaterEqual(len(data['slides']), 4)
        self.assertLessEqual(len(data['slides']), 8)
        self.assertIn(data['source_mode'], {'note', 'pdf', 'pdf_note'})


class MapGenerationHelperTests(unittest.TestCase):
    def test_llm_prompt_requires_note_grounded_json_map_output(self):
        messages = _build_llm_map_messages(
            title='Psychology',
            content='Cognitive psychology studies memory.',
        )

        self.assertEqual(messages[0]['role'], 'system')
        self.assertEqual(messages[1]['role'], 'user')
        system_prompt = messages[0]['content']
        self.assertIn('extraction engine for Paladia', system_prompt)
        self.assertIn('educational note-to-map app', system_prompt)
        self.assertIn('Return valid JSON only', system_prompt)
        self.assertIn('Do not use outside knowledge', system_prompt)
        self.assertIn('exactly map_title, nodes, and edges', system_prompt)
        self.assertIn('Prefer fewer strong edges', system_prompt)
        self.assertIn('leave genuinely independent concepts unconnected', system_prompt)
        self.assertIn('Copy evidence directly from the note for every node and every edge', system_prompt)
        self.assertIn('under 25 words', system_prompt)
        self.assertIn('3 to 8 nodes and up to 10 edges', system_prompt)
        self.assertIn('simple stable node ids such as node_1, node_2, and node_3', system_prompt)
        self.assertIn('source_id and target_id matches an existing node id', system_prompt)
        self.assertIn('Create an edge only when the note explicitly supports', system_prompt)
        self.assertIn('causes, supports, depends on, contrasts with', system_prompt)
        self.assertIn('improves, reduces, or requires', system_prompt)
        self.assertIn('Avoid vague, malformed, or filler labels', system_prompt)
        self.assertIn('is a', system_prompt)
        self.assertIn('Title: Psychology', messages[1]['content'])
        self.assertIn('Note:\nCognitive psychology studies memory.', messages[1]['content'])

    def test_openai_compatible_requests_omit_deprecated_sampling_fields(self):
        captured = []

        class FakeProviderResponse:
            def __enter__(self):
                return self

            def __exit__(self, exc_type, exc_value, traceback):
                return False

            def read(self):
                return json.dumps({'choices': []}).encode('utf-8')

        def fake_urlopen(req, timeout):
            captured.append({
                'url': req.full_url,
                'timeout': timeout,
                'auth': req.get_header('Authorization'),
                'content_type': req.get_header('Content-type'),
                'accept': req.get_header('Accept'),
                'payload': json.loads(req.data.decode('utf-8')),
            })
            return FakeProviderResponse()

        with patch('app.server.urlrequest.urlopen', side_effect=fake_urlopen):
            response = _call_openai_compatible_provider(
                api_key='test-key',
                model='test-model',
                base_url='https://example.test/v1/chat/completions',
                title='Cell Biology',
                content='Cells use membranes to control transport.',
            )
            _call_openai_compatible_quiz_provider(
                api_key='test-key',
                model='test-model',
                base_url='https://example.test/v1/chat/completions',
                title='Cell Biology',
                source_text='Cells use membranes to control transport.',
                source_mode='note',
                source_warning=None,
            )
            _call_openai_compatible_slides_provider(
                api_key='test-key',
                model='test-model',
                base_url='https://example.test/v1/chat/completions',
                title='Cell Biology',
                source_text='Cells use membranes to control transport.',
                source_mode='note',
                source_warning=None,
                style='clean_light',
                include_evidence=True,
            )

        self.assertEqual(response, {'choices': []})
        self.assertEqual(len(captured), 3)
        for request in captured:
            self.assertEqual(request['url'], 'https://example.test/v1/chat/completions')
            self.assertEqual(request['timeout'], 20)
            self.assertEqual(request['auth'], 'Bearer test-key')
            self.assertEqual(request['content_type'], 'application/json')
            self.assertEqual(request['accept'], 'application/json')
            self.assertEqual(request['payload']['model'], 'test-model')
            self.assertNotIn('temperature', request['payload'])
            self.assertEqual(request['payload']['response_format'], {'type': 'json_object'})
        self.assertEqual(captured[0]['payload']['messages'], _build_llm_map_messages(
            title='Cell Biology',
            content='Cells use membranes to control transport.',
        ))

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

    def test_generation_trace_identifies_provider_model(self):
        provider_payload = {
            'map_title': 'Provider Map',
            'nodes': [
                {
                    'id': 'core',
                    'label': 'Recall',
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
                    'evidence': 'linked cues',
                },
            ],
        }
        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'secret-key',
                    'LLM_MODEL': 'gemini-3.5-flash-lite',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch('app.server._call_openai_compatible_provider', return_value=provider_payload),
        ):
            generated, trace = _generate_map_with_trace(
                title='Recall',
                content='Recall improves with linked cues.',
            )

        self.assertEqual(generated['map_title'], 'Provider Map')
        self.assertEqual(trace.generation_mode, 'provider')
        self.assertEqual(trace.model, 'gemini-3.5-flash-lite')
        self.assertIsNone(trace.fallback_reason)

    def test_structured_map_repairs_sparse_provider_output_once(self):
        source = (
            'Entity relationship modeling represents entities, attributes, and relationships. '
            'Peter Chen developed the original ERD format in 1976. '
            'The relational format evolved later. '
            'Information Engineering is another ERD format.'
        )
        sparse_payload = {
            'map_title': 'ERD Concepts',
            'nodes': [
                {'id': 'erd', 'label': 'Entity Relationship Modeling', 'evidence': 'Entity relationship modeling represents entities, attributes, and relationships.'},
                {'id': 'chen', 'label': "Chen's Format", 'evidence': 'Peter Chen developed the original ERD format in 1976.'},
                {'id': 'relational', 'label': 'Relational Format', 'evidence': 'The relational format evolved later.'},
                {'id': 'ie', 'label': 'Information Engineering', 'evidence': 'Information Engineering is another ERD format.'},
            ],
            'edges': [
                {'source_id': 'chen', 'target_id': 'erd', 'label': 'explains', 'evidence': 'Peter Chen developed the original ERD format in 1976.'},
            ],
        }
        repaired_payload = {
            **sparse_payload,
            'edges': [
                {'source_id': 'chen', 'target_id': 'erd', 'label': 'explains', 'evidence': 'Peter Chen developed the original ERD format in 1976.'},
                {'source_id': 'ie', 'target_id': 'erd', 'label': 'explains', 'evidence': 'Information Engineering is another ERD format.'},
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
                side_effect=[sparse_payload, repaired_payload],
            ) as provider_call,
        ):
            generated, trace = _generate_map_with_trace(
                title='Entity Relationship Modeling',
                content=source,
            )

        self.assertEqual(trace.generation_mode, 'provider')
        self.assertEqual(len(generated['edges']), 2)
        self.assertEqual(provider_call.call_count, 2)
        repair_messages = provider_call.call_args.kwargs['quality_feedback']
        self.assertIn('too few concepts', repair_messages)

    def test_facts_map_can_keep_independent_nodes_without_forced_edges(self):
        payload = {
            'map_title': 'Facts',
            'nodes': [
                {'id': 'definition', 'label': 'Fact Definition'},
                {'id': 'space', 'label': 'Space Fact'},
                {'id': 'biology', 'label': 'Biology Fact'},
                {'id': 'history', 'label': 'History Fact'},
                {'id': 'language', 'label': 'Language Fact'},
            ],
            'edges': [
                {
                    'source_id': 'definition',
                    'target_id': 'space',
                    'label': 'contrasts with',
                    'evidence': 'It is distinct from opinions, beliefs, or falsehoods.',
                },
            ],
        }

        failure = _map_quality_failure_reason(
            payload,
            title='Facts',
            content='Space: one fact.\nBiology: another fact.\nHistory: a third fact.',
        )

        self.assertIsNone(failure)

    def test_causal_relationship_claim_requires_matching_evidence_cue(self):
        failure = _map_quality_failure_reason(
            {
                'nodes': [
                    {'id': 'dependent', 'label': 'Dependent Entities'},
                    {'id': 'ie', 'label': 'Information Engineering Format'},
                ],
                'edges': [
                    {
                        'source_id': 'dependent',
                        'target_id': 'ie',
                        'label': 'causes',
                        'evidence': '5.1 ERD Formats - Information Engineering Format',
                    },
                ],
            },
            title='Entity Relationship Modeling',
            content='5.1 ERD Formats - Information Engineering Format',
        )

        self.assertEqual(failure, 'provider_unsupported_relationship')

    def test_structural_relationship_does_not_require_a_literal_evidence_cue(self):
        failure = _map_quality_failure_reason(
            {
                'nodes': [
                    {'id': 'format', 'label': 'Information Engineering Format'},
                    {'id': 'erd', 'label': 'Entity Relationship Modeling'},
                ],
                'edges': [
                    {
                        'source_id': 'format',
                        'target_id': 'erd',
                        'label': 'is part of',
                        'evidence': 'Information Engineering is another ERD format.',
                    },
                ],
            },
            title='Facts',
            content='Information Engineering is another ERD format.',
        )

        self.assertIsNone(failure)

    def test_generation_trace_records_timeout_fallback_without_sensitive_data(self):
        with (
            patch.dict(
                'os.environ',
                {
                    'LLM_PROVIDER': 'openai_compatible',
                    'LLM_API_KEY': 'secret-key',
                    'LLM_MODEL': 'gemini-3.5-flash-lite',
                    'LLM_BASE_URL': 'https://example.test/v1/chat/completions',
                },
                clear=True,
            ),
            patch('app.server._call_openai_compatible_provider', side_effect=TimeoutError),
        ):
            _, trace = _generate_map_with_trace(
                title='Timeout',
                content='Provider timed out, so a deterministic map remains available.',
            )

        self.assertEqual(trace.generation_mode, 'deterministic_fallback')
        self.assertEqual(trace.model, 'gemini-3.5-flash-lite')
        self.assertEqual(trace.fallback_reason, 'provider_timeout')

    def test_generation_event_logs_safe_provider_metadata(self):
        logger = Mock(spec=logging.Logger)

        _log_generation_event(
            logger=logger,
            request_id='request-1',
            status_code=200,
            reason='ok',
            elapsed_ms=42,
            generation_mode='deterministic_fallback',
            model='gemini-3.5-flash-lite',
            fallback_reason='provider_timeout',
            output_type='map',
        )

        message = logger.info.call_args.args[0]
        self.assertIn('output=map', message)
        self.assertIn('generation_mode=deterministic_fallback', message)
        self.assertIn('model=gemini-3.5-flash-lite', message)
        self.assertIn('fallback_reason=provider_timeout', message)
        self.assertNotIn('secret', message)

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

    def test_generation_falls_back_when_provider_node_evidence_is_missing(self):
        provider_payload = {
            'map_title': 'Weak Provider Map',
            'nodes': [
                {
                    'id': 'node_1',
                    'label': 'Working memory',
                    'evidence': 'Working memory briefly stores information.',
                },
                {
                    'id': 'node_2',
                    'label': 'Chunking',
                },
            ],
            'edges': [
                {
                    'source_id': 'node_1',
                    'target_id': 'node_2',
                    'label': 'supports',
                    'evidence': 'Chunking helps working memory handle more information.',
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
            patch('app.server._call_openai_compatible_provider', return_value=provider_payload),
        ):
            generated = _generate_map(
                title='Working Memory',
                content='Fallback should run when provider node evidence is missing.',
            )

        self.assertEqual(generated['map_title'], 'Working Memory Map')

    def test_generation_falls_back_when_provider_edges_have_no_evidence(self):
        provider_payload = {
            'map_title': 'Weak Provider Map',
            'nodes': [
                {
                    'id': 'node_1',
                    'label': 'Working memory',
                    'evidence': 'Working memory briefly stores information.',
                },
                {
                    'id': 'node_2',
                    'label': 'Chunking',
                    'evidence': 'Chunking helps group information.',
                },
            ],
            'edges': [
                {
                    'source_id': 'node_1',
                    'target_id': 'node_2',
                    'label': 'supports',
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
            patch('app.server._call_openai_compatible_provider', return_value=provider_payload),
        ):
            generated = _generate_map(
                title='Working Memory',
                content='Fallback should run when provider edge evidence is missing.',
            )

        self.assertEqual(generated['map_title'], 'Working Memory Map')

    def test_generation_falls_back_when_provider_edge_label_is_generic(self):
        provider_payload = {
            'map_title': 'Weak Provider Map',
            'nodes': [
                {
                    'id': 'node_1',
                    'label': 'Fact',
                    'evidence': 'A fact is an objective, verifiable piece of information.',
                },
                {
                    'id': 'node_2',
                    'label': 'Space Fact',
                    'evidence': 'There are more trees on Earth than stars in the Milky Way.',
                },
            ],
            'edges': [
                {
                    'source_id': 'node_1',
                    'target_id': 'node_2',
                    'label': 'is a',
                    'evidence': 'Space: There are more trees on Earth than stars in the Milky Way.',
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
            patch('app.server._call_openai_compatible_provider', return_value=provider_payload),
        ):
            generated = _generate_map(
                title='Facts',
                content='Fallback should run when provider labels are generic.',
            )

        self.assertEqual(generated['map_title'], 'Facts Map')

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
        self.assertEqual(
            normalized['nodes'][0]['metadata'],
            {
                'source_page': 2,
                'evidence': 'The membrane controls transport.',
            },
        )
        self.assertEqual(normalized['edges'][0]['evidence'], 'Diffusion is a membrane transport process.')
        self.assertEqual(
            normalized['edges'][0]['metadata'],
            {
                'confidence': 'medium',
                'evidence': 'Diffusion is a membrane transport process.',
            },
        )

    def test_normalize_accepts_metadata_evidence_and_mirrors_it(self):
        normalized = _normalize_generated_map_payload(
            {
                'map_title': 'Memory Map',
                'nodes': [
                    {
                        'id': 'a',
                        'label': 'Working memory',
                        'metadata': {
                            'evidence': 'Working memory briefly stores information.',
                        },
                    },
                    {
                        'id': 'b',
                        'label': 'Chunking',
                        'metadata': {'evidence': 'Chunking groups information.'},
                    },
                ],
                'edges': [
                    {
                        'source_id': 'a',
                        'target_id': 'b',
                        'label': 'improves',
                        'metadata': {
                            'evidence': 'Chunking helps working memory handle more information.',
                        },
                    },
                ],
            },
            fallback_title='Memory',
            require_evidence=True,
        )

        self.assertEqual(
            normalized['nodes'][0]['evidence'],
            'Working memory briefly stores information.',
        )
        self.assertEqual(
            normalized['nodes'][0]['metadata']['evidence'],
            'Working memory briefly stores information.',
        )
        self.assertEqual(
            normalized['edges'][0]['evidence'],
            'Chunking helps working memory handle more information.',
        )
        self.assertEqual(
            normalized['edges'][0]['metadata']['evidence'],
            'Chunking helps working memory handle more information.',
        )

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

    def test_normalize_provider_payload_rejects_generic_edge_label(self):
        long_evidence = (
            'Working memory stores small amounts of information temporarily while learners solve '
            'problems compare options follow instructions connect new details to prior knowledge '
            'and organize classroom explanations during practice.'
        )

        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Memory Map',
                    'nodes': [
                        {
                            'id': 'node_1',
                            'label': 'Working memory',
                            'evidence': long_evidence,
                        },
                        {
                            'id': 'node_2',
                            'label': 'Prior knowledge',
                            'evidence': 'Prior knowledge helps learners connect new details.',
                        },
                    ],
                    'edges': [
                        {
                            'source_id': 'node_1',
                            'target_id': 'node_2',
                            'label': 'related to',
                            'evidence': 'connect new details to prior knowledge',
                        },
                    ],
                },
                fallback_title='Memory',
                require_evidence=True,
            )

    def test_facts_fixture_rejects_malformed_example_relationships(self):
        source = (
            'A fact is an objective, verifiable piece of information. '
            'Space: There are more trees on Earth than stars in the Milky Way. '
            'Biology: Bananas are technically berries, but strawberries are not.'
        )
        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Facts Map',
                    'nodes': [
                        {'id': 'definition', 'label': 'Fact definition', 'evidence': 'A fact is an objective, verifiable piece of information.'},
                        {'id': 'space', 'label': 'Space fact', 'evidence': 'Space: There are more trees on Earth than stars in the Milky Way.'},
                        {'id': 'biology', 'label': 'Biology fact', 'evidence': 'Biology: Bananas are technically berries, but strawberries are not.'},
                    ],
                    'edges': [
                        {'source_id': 'space', 'target_id': 'definition', 'label': 'is example of', 'evidence': 'Space: There are more trees on Earth than stars in the Milky Way.'},
                        {'source_id': 'biology', 'target_id': 'definition', 'label': 'is example of', 'evidence': 'Biology: Bananas are technically berries, but strawberries are not.'},
                    ],
                },
                fallback_title='Facts',
                require_evidence=True,
                source_text=source,
            )

    def test_erd_fixture_rejects_repeated_low_information_relationships(self):
        source = (
            'Entity relationship modeling represents entities, attributes, and relationships. '
            'Peter Chen developed the original ERD format in 1976. '
            'The relational format evolved later. '
            'Information Engineering is another ERD format.'
        )
        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Entity Relationship Model Map',
                    'nodes': [
                        {'id': 'erd', 'label': 'Entity Relationship Model', 'evidence': 'Entity relationship modeling represents entities, attributes, and relationships.'},
                        {'id': 'chen', 'label': "Chen's format", 'evidence': 'Peter Chen developed the original ERD format in 1976.'},
                        {'id': 'relational', 'label': 'Relational format', 'evidence': 'The relational format evolved later.'},
                        {'id': 'ie', 'label': 'Information Engineering', 'evidence': 'Information Engineering is another ERD format.'},
                    ],
                    'edges': [
                        {'source_id': 'chen', 'target_id': 'erd', 'label': 'supports', 'evidence': 'Peter Chen developed the original ERD format in 1976.'},
                        {'source_id': 'relational', 'target_id': 'erd', 'label': 'supports', 'evidence': 'The relational format evolved later.'},
                        {'source_id': 'ie', 'target_id': 'erd', 'label': 'supports', 'evidence': 'Information Engineering is another ERD format.'},
                    ],
                },
                fallback_title='Entity Relationship Model',
                require_evidence=True,
                source_text=source,
            )

    def test_provider_evidence_must_appear_in_source_material(self):
        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Memory Map',
                    'nodes': [
                        {
                            'id': 'memory',
                            'label': 'Working memory',
                            'evidence': 'This quotation was invented by the provider.',
                        },
                    ],
                    'edges': [],
                },
                fallback_title='Memory',
                require_evidence=True,
                source_text='Working memory briefly stores information.',
            )

    def test_normalize_provider_payload_trims_evidence_with_meaningful_label(self):
        long_evidence = (
            'Working memory stores small amounts of information temporarily while learners solve '
            'problems compare options follow instructions connect new details to prior knowledge '
            'and organize classroom explanations during practice.'
        )

        normalized = _normalize_generated_map_payload(
            {
                'map_title': 'Memory Map',
                'nodes': [
                    {
                        'id': 'node_1',
                        'label': 'Working memory',
                        'evidence': long_evidence,
                    },
                    {
                        'id': 'node_2',
                        'label': 'Prior knowledge',
                        'evidence': 'Prior knowledge helps learners connect new details.',
                    },
                ],
                'edges': [
                    {
                        'source_id': 'node_1',
                        'target_id': 'node_2',
                        'label': 'improves',
                        'evidence': 'connect new details to prior knowledge',
                    },
                ],
            },
            fallback_title='Memory',
            require_evidence=True,
        )

        self.assertEqual(len(normalized['nodes'][0]['evidence'].split()), 25)
        self.assertEqual(normalized['edges'][0]['label'], 'improves')
        self.assertEqual(normalized['edges'][0]['evidence'], 'connect new details to prior knowledge')

    def test_normalize_provider_payload_rejects_title_only_evidence(self):
        with self.assertRaises(ValueError):
            _normalize_generated_map_payload(
                {
                    'map_title': 'Psychology Map',
                    'nodes': [
                        {
                            'id': 'node_1',
                            'label': 'Cognitive psychology',
                            'evidence': 'Psychology Map',
                        },
                    ],
                    'edges': [],
                },
                fallback_title='Psychology',
                require_evidence=True,
            )


class QuizGenerationHelperTests(unittest.TestCase):
    def test_quiz_concept_label_uses_the_earliest_supported_verb(self):
        self.assertEqual(
            _quiz_concept_label(
                'Temperature and light intensity can limit the rate of photosynthesis.'
            ),
            'Temperature and light intensity',
        )

    def test_quiz_trace_identifies_disabled_provider_fallback(self):
        with patch.dict('os.environ', {'LLM_PROVIDER': 'disabled'}, clear=True):
            generated, trace = _generate_quiz_with_trace(
                title='ERD',
                source_text=(
                    'Entities have attributes and relationships. Cardinality explains how many '
                    'instances participate. Primary keys identify records and foreign keys connect tables.'
                ),
                source_mode='note',
                source_warning=None,
            )

        self.assertTrue(generated['questions'])
        self.assertEqual(trace.generation_mode, 'deterministic_fallback')
        self.assertEqual(trace.fallback_reason, 'provider_disabled')

    def test_quiz_provider_repairs_invalid_output_once_before_fallback(self):
        snippets = [
            'Entities represent classes of objects with shared properties.',
            'Attributes describe the properties held by an entity.',
            'Relationships connect two or more entities in a model.',
            'Cardinality states how many instances participate in a relationship.',
        ]
        source_text = ' '.join(snippets)
        invalid_payload = {
            'quiz_title': 'ERD Quiz',
            'questions': [],
        }
        repaired_payload = {
            'quiz_title': 'ERD Quiz',
            'source_summary': 'Core ERD concepts.',
            'questions': [
                {
                    'id': f'q{index}',
                    'question_type': 'multiple_choice',
                    'prompt': f'Which statement best explains ERD concept {index}?',
                    'options': [
                        {'id': 'a', 'text': snippet, 'is_correct': True},
                        {'id': 'b', 'text': f'Unsupported alternative one {index}', 'is_correct': False},
                        {'id': 'c', 'text': f'Unsupported alternative two {index}', 'is_correct': False},
                        {'id': 'd', 'text': f'Unsupported alternative three {index}', 'is_correct': False},
                    ],
                    'correct_option_id': 'a',
                    'explanation': 'The correct answer matches the quoted source evidence.',
                    'source_snippet': snippet,
                }
                for index, snippet in enumerate(snippets)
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
                'app.server._call_openai_compatible_quiz_provider',
                side_effect=[invalid_payload, repaired_payload],
            ) as provider_call,
        ):
            generated, trace = _generate_quiz_with_trace(
                title='ERD',
                source_text=source_text,
                source_mode='note',
                source_warning=None,
            )

        self.assertEqual(trace.generation_mode, 'provider')
        self.assertEqual(len(generated['questions']), 4)
        self.assertEqual(provider_call.call_count, 2)
        self.assertIn(
            'at least four complete, distinct questions',
            provider_call.call_args.kwargs['quality_feedback'],
        )

    def test_quiz_source_material_prioritizes_pdf_and_warns_when_limited(self):
        material = _build_quiz_source_material(
            pdf_source_text='PDF source explains entities and relationships. ' * 8,
            note_content='Focus on cardinality.',
            map_context='',
        )

        self.assertEqual(material['source_mode'], 'pdf_note')
        self.assertIn('PDF source material', material['source_text'])
        self.assertIn('Refined note focus', material['source_text'])
        self.assertIsNotNone(material['source_warning'])

    def test_llm_quiz_prompt_requires_grounded_mixed_quiz_output(self):
        messages = _build_llm_quiz_messages(
            title='ERD',
            source_text='Entities connect through relationships.',
            source_mode='pdf_note',
            source_warning=None,
        )

        self.assertEqual(messages[0]['role'], 'system')
        system_prompt = messages[0]['content']
        self.assertIn('university-level quiz', system_prompt)
        self.assertIn('understanding, comparing, applying, and explaining relationships', system_prompt)
        self.assertIn('multiple_choice and true_false', system_prompt)
        self.assertIn('source_snippet', system_prompt)
        self.assertIn('Do not use outside knowledge', system_prompt)
        self.assertIn('not answerable from the title alone', system_prompt)
        self.assertIn('Which statement best explains', system_prompt)
        self.assertIn('What is the main consequence', system_prompt)
        self.assertIn('Which comparison is accurate', system_prompt)
        self.assertIn('plausible close distractors', system_prompt)
        self.assertIn('short enough to read on a phone', system_prompt)
        self.assertIn('vary the correct option position', system_prompt)
        self.assertIn('A-B-C-D-A-B-C-D', system_prompt)
        self.assertIn('exact quotation', system_prompt)
        self.assertIn('Title: ERD', messages[1]['content'])
        self.assertIn('Source mode: pdf_note', messages[1]['content'])

    def test_deterministic_quiz_returns_valid_question_shape(self):
        generated = _generate_quiz_deterministic(
            title='Virtualisation',
            source_text=(
                'Virtualisation abstracts physical hardware into logical resources. '
                'A hypervisor manages virtual machines on shared infrastructure. '
                'Isolation helps workloads run independently. '
                'Resource pooling improves utilization across servers. '
                'Snapshots preserve virtual machine state for recovery.'
            ),
            source_warning=None,
        )

        self.assertEqual(generated['quiz_title'], 'Virtualisation Quiz')
        self.assertGreaterEqual(len(generated['questions']), 4)
        first_question = generated['questions'][0]
        self.assertEqual(first_question['question_type'], 'multiple_choice')
        self.assertIn('options', first_question)
        self.assertIn('source_snippet', first_question)

    def test_deterministic_quiz_uses_exam_style_questions_with_balanced_answers(self):
        generated = _generate_quiz_deterministic(
            title='ERD Revision',
            source_text=(
                'Entity-Relationship Schema describes data requirements for a new information system. '
                'It uses direct, easy-to-understand graphical notation for database design. '
                'It translates readily to relational schema but remains more abstract than relational schema. '
                'An entity represents a class of objects with properties in common and autonomous existence. '
                'A relationship is a logical link between two or more entities. '
                'Entity relationship modeling visually represents entities, attributes, and relationships. '
                'The process is iterative because entities are discovered throughout the design process. '
                'ERDs can be understood by nontechnical people while still helping technical people.'
            ),
            source_warning=None,
        )

        questions = generated['questions']
        self.assertEqual(len(questions), 8)
        correct_positions = [
            next(
                index
                for index, option in enumerate(question['options'])
                if option['is_correct']
            )
            for question in questions
        ]
        self.assertEqual(sorted(correct_positions), [0, 0, 1, 1, 2, 2, 3, 3])
        self.assertFalse(_is_predictable_quiz_answer_pattern(correct_positions))
        self.assertTrue(all(question['question_type'] == 'multiple_choice' for question in questions))
        self.assertTrue(all(question['source_snippet'] for question in questions))
        self.assertTrue(any(question['prompt'].startswith('According to the source') for question in questions))
        self.assertTrue(any(question['prompt'].startswith('Which statement is directly supported') for question in questions))
        self.assertTrue(any(question['prompt'].startswith('What does the source state') for question in questions))
        self.assertTrue(all('The source states:' in question['explanation'] for question in questions))
        self.assertTrue(
            all(
                len(option['text'].split()) <= 16
                for question in questions
                for option in question['options']
            )
        )

    def test_normalize_quiz_rejects_generic_prompts(self):
        with self.assertRaises(ValueError):
            _normalize_generated_quiz_payload(
                {
                    'quiz_title': 'Generic Quiz',
                    'questions': [
                        {
                            'id': f'q{index}',
                            'question_type': 'true_false',
                            'prompt': 'What is the main topic?',
                            'options': [
                                {'id': 'a', 'text': 'True', 'is_correct': True},
                                {'id': 'b', 'text': 'False', 'is_correct': False},
                            ],
                            'correct_option_id': 'a',
                            'explanation': 'Too generic.',
                            'source_snippet': 'Source text',
                        }
                        for index in range(4)
                    ],
                },
                fallback_title='Generic',
            )

    def test_randomize_quiz_positions_breaks_abcd_cycle_and_relabels_options(self):
        payload = {
            'quiz_title': 'Balanced Quiz',
            'source_summary': 'Source-backed questions.',
            'questions': [
                {
                    'id': f'q{index}',
                    'question_type': 'multiple_choice',
                    'prompt': f'Which statement best explains concept {index}?',
                    'options': [
                        {'id': 'answer', 'text': f'Correct {index}', 'is_correct': True},
                        {'id': 'x', 'text': f'Distractor X {index}', 'is_correct': False},
                        {'id': 'y', 'text': f'Distractor Y {index}', 'is_correct': False},
                        {'id': 'z', 'text': f'Distractor Z {index}', 'is_correct': False},
                    ],
                    'correct_option_id': 'answer',
                    'explanation': 'The source supports the answer.',
                    'source_snippet': 'Source evidence.',
                }
                for index in range(8)
            ],
        }

        randomized = _randomize_quiz_option_positions(
            payload,
            rng=random.Random(17),
        )
        positions = [
            next(
                index
                for index, option in enumerate(question['options'])
                if option['is_correct']
            )
            for question in randomized['questions']
        ]

        self.assertEqual(sorted(positions), [0, 0, 1, 1, 2, 2, 3, 3])
        self.assertFalse(_is_predictable_quiz_answer_pattern(positions))
        self.assertNotEqual(positions, [0, 1, 2, 3, 0, 1, 2, 3])
        for question in randomized['questions']:
            self.assertEqual(
                [option['id'] for option in question['options']],
                ['a', 'b', 'c', 'd'],
            )
            correct = next(option for option in question['options'] if option['is_correct'])
            self.assertEqual(question['correct_option_id'], correct['id'])

    def test_normalize_quiz_rejects_source_snippet_not_found_in_source(self):
        source_text = (
            'A database entity represents a class of objects with shared properties. '
            'A relationship connects two or more entities in the model.'
        )
        payload = {
            'quiz_title': 'Grounding Quiz',
            'questions': [
                {
                    'id': f'q{index}',
                    'question_type': 'multiple_choice',
                    'prompt': f'Which statement best explains concept {index}?',
                    'options': [
                        {'id': 'a', 'text': 'Supported answer', 'is_correct': True},
                        {'id': 'b', 'text': 'Distractor one', 'is_correct': False},
                        {'id': 'c', 'text': 'Distractor two', 'is_correct': False},
                        {'id': 'd', 'text': 'Distractor three', 'is_correct': False},
                    ],
                    'correct_option_id': 'a',
                    'explanation': 'The source supports the answer.',
                    'source_snippet': 'This evidence was invented by the provider.',
                }
                for index in range(4)
            ],
        }

        with self.assertRaises(ValueError):
            _normalize_generated_quiz_payload(
                payload,
                fallback_title='Grounding',
                require_source_snippet=True,
                source_text=source_text,
            )


class SlideGenerationHelperTests(unittest.TestCase):
    def test_slides_trace_identifies_disabled_provider_fallback(self):
        with patch.dict('os.environ', {'LLM_PROVIDER': 'disabled'}, clear=True):
            generated, trace = _generate_slides_with_trace(
                title='ERD',
                source_text=(
                    'Entities have attributes and relationships. Cardinality explains how many '
                    'instances participate. Primary keys identify records and foreign keys connect tables.'
                ),
                source_mode='note',
                source_warning=None,
                style='academic',
                include_evidence=True,
            )

        self.assertTrue(generated['slides'])
        self.assertEqual(trace.generation_mode, 'deterministic_fallback')
        self.assertEqual(trace.fallback_reason, 'provider_disabled')

    def test_slides_source_material_prioritizes_pdf_and_warns_when_limited(self):
        material = _build_slides_source_material(
            pdf_source_text='PDF source explains entities and relationships. ' * 8,
            note_content='Focus on cardinality.',
            map_context='',
        )

        self.assertEqual(material['source_mode'], 'pdf_note')
        self.assertIn('PDF source material', material['source_text'])
        self.assertIn('Refined note focus', material['source_text'])
        self.assertIsNotNone(material['source_warning'])

    def test_llm_slides_prompt_requires_revision_deck_planning(self):
        messages = _build_llm_slides_messages(
            title='ERD',
            source_text='Entities connect through relationships.',
            source_mode='pdf_note',
            source_warning=None,
            style='clean_light',
            include_evidence=True,
        )

        self.assertEqual(messages[0]['role'], 'system')
        system_prompt = messages[0]['content']
        self.assertIn('university revision-deck planner', system_prompt)
        self.assertIn('learning structure', system_prompt)
        self.assertIn('4 to 8 slides', system_prompt)
        self.assertIn('Canva layout hints', system_prompt)
        self.assertIn('Evidence setting', messages[1]['content'])
        self.assertIn('Visual style: clean_light', messages[1]['content'])

    def test_deterministic_slides_returns_valid_deck_shape(self):
        generated = _generate_slides(
            title='Virtualisation',
            source_text=(
                'Virtualisation abstracts physical hardware into logical resources. '
                'A hypervisor manages virtual machines on shared infrastructure. '
                'Isolation helps workloads run independently. '
                'Resource pooling improves utilization across servers. '
                'Snapshots preserve virtual machine state for recovery. '
                'Live migration moves workloads with limited service interruption.'
            ),
            source_mode='note',
            source_warning=None,
            style='dark_minimalist',
            include_evidence=True,
        )

        self.assertEqual(generated['deck_title'], 'Virtualisation Revision Deck')
        self.assertGreaterEqual(len(generated['slides']), 4)
        self.assertLessEqual(len(generated['slides']), 8)
        first_slide = generated['slides'][0]
        self.assertIn('layout_type', first_slide)
        self.assertIn('learning_goal', first_slide)
        self.assertIn('bullets', first_slide)
        self.assertIn('evidence_snippets', first_slide)
        self.assertIn('canva_layout_hint', first_slide)
        self.assertIn('canva_outline', generated)

    def test_normalize_slides_respects_disabled_evidence(self):
        normalized = _normalize_generated_slides_payload(
            {
                'deck_title': 'ERD Deck',
                'source_summary': 'Generated from ERD source.',
                'slides': [
                    {
                        'id': f'slide_{index}',
                        'layout_type': 'concept_cards',
                        'title': f'Slide {index}',
                        'learning_goal': 'Understand the concept.',
                        'bullets': ['Entities represent objects in a system.'],
                        'study_notes': 'Review the definition.',
                        'memory_hook': '',
                        'self_check_questions': [],
                        'evidence_snippets': [
                            {'text': 'Entities represent objects.', 'source': 'PDF'}
                        ],
                        'canva_layout_hint': 'Use clean concept cards.',
                    }
                    for index in range(1, 5)
                ],
            },
            fallback_title='ERD',
            include_evidence=False,
        )

        self.assertEqual(len(normalized['slides']), 4)
        self.assertEqual(normalized['slides'][0]['evidence_snippets'], [])


if __name__ == '__main__':
    unittest.main()
