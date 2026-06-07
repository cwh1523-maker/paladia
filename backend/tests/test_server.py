import unittest
from unittest.mock import patch

from app.server import create_app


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


if __name__ == '__main__':
    unittest.main()
