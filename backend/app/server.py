from __future__ import annotations

import json
import logging
import os
import random
import re
import time
import uuid
from dataclasses import dataclass
from urllib import error, parse, request as urlrequest
from typing import Any

from flask import Flask, jsonify, request


_LLM_PROVIDER_OPENAI_COMPATIBLE = 'openai_compatible'
_LLM_PROVIDER_DISABLED_VALUES = {'', 'disabled', 'off', 'false', 'none', 'deterministic'}
_LLM_TIMEOUT_SECONDS = 20
_MAX_EVIDENCE_WORDS = 25
_QUIZ_TARGET_QUESTION_COUNT = 8
_QUIZ_MIN_SOURCE_WORDS = 35
_QUIZ_LIMITED_SOURCE_WORDS = 100
_QUIZ_OPTION_MAX_WORDS = 16
_QUIZ_PROMPT_MAX_WORDS = 32
_QUIZ_EXPLANATION_MAX_WORDS = 80
_SLIDE_TARGET_COUNT = 6
_SLIDE_MIN_SOURCE_WORDS = 35
_SLIDE_LIMITED_SOURCE_WORDS = 120
_SLIDE_MIN_COUNT = 4
_SLIDE_MAX_COUNT = 8
_VAGUE_EDGE_LABELS = {
    'associated with',
    'about',
    'branch of',
    'connected',
    'connected to',
    'has',
    'is',
    'is a',
    'is an example of',
    'is example of',
    'linked',
    'linked to',
    'mentions',
    'related',
    'related to',
}
_REPEAT_SENSITIVE_EDGE_LABELS = {
    'illustrates',
    'supports',
}
_SPARSE_MAP_TITLE_HINTS = {
    'example',
    'examples',
    'fact',
    'facts',
    'observation',
    'observations',
    'trivia',
}
_RELATIONSHIP_EVIDENCE_CUES = {
    'is part of': {'part of', 'component of', 'within', 'belongs to'},
    'depends on': {'depends on', 'dependent on', 'requires', 'relies on'},
    'contrasts with': {'contrasts', 'different', 'differs', 'distinct', 'unlike', 'whereas'},
    'causes': {'causes', 'caused by', 'leads to', 'results in', 'produces'},
    'leads to': {'leads to', 'results in', 'causes', 'produces'},
    'requires': {'requires', 'needed', 'depends on', 'must'},
    'reduces': {'reduces', 'decreases', 'lowers', 'limits'},
    'improves': {'improves', 'increases', 'enhances', 'strengthens'},
}
_LLM_SYSTEM_PROMPT = (
    'You are an extraction engine for Paladia, an educational note-to-map app. '
    'Create an evidence-grounded concept map using only the provided note. '
    'Do not use outside knowledge, assumptions, or facts that are not present in the note. '
    'Return valid JSON only, with no markdown, code fences, prose, or explanation. '
    'The JSON object must contain exactly map_title, nodes, and edges. '
    'Each node must include id, label, body, node_type, x, y, and evidence. '
    'Each edge must include source_id, target_id, label, edge_type, and evidence. '
    'Copy evidence directly from the note for every node and every edge; prefer short quotes under 25 words. '
    'Use 3 to 8 nodes and up to 10 edges when the note supports them. '
    'Prefer meaningful educational concepts over generic words or section labels. '
    'Use simple stable node ids such as node_1, node_2, and node_3. '
    'Ensure every edge source_id and target_id matches an existing node id. '
    'Create an edge only when the note explicitly supports a meaningful directional relationship. '
    'Prefer fewer strong edges over forcing every concept into one connected graph. '
    'Use short grammatical labels that explain the relationship, such as causes, supports, '
    'depends on, contrasts with, leads to, is part of, explains, improves, reduces, or requires. '
    'Do not connect concepts merely because they appear in the same note. '
    'For definition-plus-example lists, use illustrates only when the source explicitly frames an example, '
    'and leave genuinely independent concepts unconnected. '
    'Avoid vague, malformed, or filler labels such as related to, connected to, associated with, '
    'is a, is example of, or is an example of.'
)
_QUIZ_SYSTEM_PROMPT = (
    'You are an extraction engine for Nexus, an educational revision app. '
    'Create a university-level quiz using only the supplied source material. '
    'Prioritize understanding, comparing, applying, and explaining relationships between concepts, not isolated recall. '
    'Do not use outside knowledge, assumptions, or facts not present in the source. '
    'Return valid JSON only, with no markdown, code fences, prose, or explanation. '
    'The JSON object must contain exactly quiz_title, source_summary, and questions. '
    'Create exactly 8 questions when the source can support it; use fewer only when the source is too limited. '
    'Use only multiple_choice and true_false question_type values, and prefer multiple_choice for exam-style revision. '
    'Each question must include id, question_type, prompt, difficulty, options, correct_option_id, explanation, and source_snippet. '
    'Each options list must include 2 options for true_false and 4 options for multiple_choice. '
    'Exactly one option must be correct. '
    'Every question must be answerable from the source excerpt but not answerable from the title alone. '
    'Prefer prompts such as "Which statement best explains...", "What is the main consequence of...", '
    'and "Which comparison is accurate..." over generic recall prompts. '
    'Wrong options must be plausible close distractors that become clearly wrong after reading the source. '
    'Avoid raw full source chunks as answer options; keep prompts and options short enough to read on a phone. '
    'Use option ids a, b, c, and d in display order, and vary the correct option position. '
    'Do not use a repeated answer-key sequence such as A-B-C-D-A-B-C-D. '
    'Avoid true_false questions unless the false option is meaningful; never make all true_false answers True. '
    'Every explanation must explain why the correct answer is right and why a tempting distractor would be wrong. '
    'Every source_snippet must be an exact quotation from the provided source in under 25 words. '
    'Avoid generic prompts such as "What is the main topic?" or questions answerable without reading the source.'
)
_SLIDES_SYSTEM_PROMPT = (
    'You are a university revision-deck planner for Nexus, an educational revision app. '
    'Create a revision and exam-prep slide deck using only the supplied source material. '
    'Do not behave like a generic summarizer. First extract the learning structure: '
    'main topic, learning objectives, key definitions, relationships, processes or frameworks, '
    'examples or use cases, common confusions or mistakes, and source evidence. '
    'Prioritize representative source coverage, then select the strongest ideas within that coverage. '
    'Favor definitions first, then relationships, processes, examples or use cases, and mistakes. '
    'Do not dump random source phrases or split paragraphs into slides. '
    'Return valid JSON only, with no markdown, code fences, prose, or explanation. '
    'The JSON object must contain exactly deck_title, source_summary, canva_outline, and slides. '
    'Create 4 to 8 slides, defaulting to 6 when the source can support it. '
    'Each slide must include id, layout_type, title, learning_goal, bullets, study_notes, '
    'memory_hook, self_check_questions, evidence_snippets, and canva_layout_hint. '
    'Each slide needs one clear learning goal and concise explanatory bullets, not keyword fragments. '
    'Use academic minimalist slide density: normally 2 to 4 bullets per slide and short study notes. '
    'Use memory_hook only when a useful short hook naturally fits; otherwise return an empty string. '
    'Put 2 to 3 self-check questions on the final summary or revision-check slide only. '
    'Evidence snippets must directly support slide content and stay under 25 words each. '
    'Canva layout hints should describe clean academic layouts such as numbered points, '
    'two-column comparison, process steps, concept cards, or revision checklist. '
    'Avoid unrelated illustrations; suggest visuals only when they clarify the topic.'
)
_GENERIC_QUIZ_PROMPT_FRAGMENTS = {
    'what is the main topic',
    'what is this about',
    'what does the text discuss',
    'what is the passage about',
}


@dataclass(frozen=True)
class _GenerationTrace:
    generation_mode: str
    model: str | None = None
    fallback_reason: str | None = None


@dataclass(frozen=True)
class _ProviderAttempt:
    payload: dict[str, Any] | None
    model: str | None = None
    failure_reason: str | None = None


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

        generated_map, generation_trace = _generate_map_with_trace(
            title=title,
            content=content,
        )

        response = (
            jsonify(
                {
                    'map_title': generated_map['map_title'],
                    'nodes': generated_map['nodes'],
                    'edges': generated_map['edges'],
                    'generation': _generation_provenance_payload(generation_trace),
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
            output_type='map',
            generation_mode=generation_trace.generation_mode,
            model=generation_trace.model,
            fallback_reason=generation_trace.fallback_reason,
        )
        return response

    @app.post('/generate-quiz-from-note')
    def generate_quiz_from_note() -> tuple[Any, int]:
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
        note_content = str(data.get('content', '')).strip()
        pdf_source_text = str(data.get('pdf_source_text', '')).strip()
        map_context = str(data.get('map_context', '')).strip()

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

        source_material = _build_quiz_source_material(
            pdf_source_text=pdf_source_text,
            note_content=note_content,
            map_context=map_context,
        )
        if source_material['word_count'] == 0:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=400,
                reason='missing_quiz_source',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'PDF source text or note content is required'}), 400
        if source_material['word_count'] < _QUIZ_MIN_SOURCE_WORDS:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=422,
                reason='insufficient_quiz_source',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify(
                {
                    'error': 'Add more PDF source text or note content before generating a quiz.',
                    'word_count': source_material['word_count'],
                }
            ), 422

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

        generated_quiz, generation_trace = _generate_quiz_with_trace(
            title=title,
            source_text=source_material['source_text'],
            source_mode=source_material['source_mode'],
            source_warning=source_material['source_warning'],
        )

        response_payload = {
            'quiz_title': generated_quiz['quiz_title'],
            'source_mode': source_material['source_mode'],
            'source_warning': source_material['source_warning'],
            'source_summary': generated_quiz['source_summary'],
            'questions': generated_quiz['questions'],
            'generation': _generation_provenance_payload(generation_trace),
        }
        _log_generation_event(
            logger=logger,
            request_id=request_id,
            user_id=user_id,
            note_id=note_id,
            status_code=200,
            reason='ok',
            elapsed_ms=_elapsed_ms(started_at),
            question_count=len(generated_quiz['questions']),
            output_type='quiz',
            generation_mode=generation_trace.generation_mode,
            model=generation_trace.model,
            fallback_reason=generation_trace.fallback_reason,
        )
        return jsonify(response_payload), 200

    @app.post('/generate-slides-from-note')
    def generate_slides_from_note() -> tuple[Any, int]:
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
        note_content = str(data.get('content', '')).strip()
        pdf_source_text = str(data.get('pdf_source_text', '')).strip()
        map_context = str(data.get('map_context', '')).strip()
        style = _normalize_slide_style(data.get('style'))
        include_evidence = bool(data.get('include_evidence', True))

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

        source_material = _build_slides_source_material(
            pdf_source_text=pdf_source_text,
            note_content=note_content,
            map_context=map_context,
        )
        if source_material['word_count'] == 0:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=400,
                reason='missing_slide_source',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify({'error': 'PDF source text or note content is required'}), 400
        if source_material['word_count'] < _SLIDE_MIN_SOURCE_WORDS:
            _log_generation_event(
                logger=logger,
                request_id=request_id,
                user_id=user_id,
                note_id=note_id,
                status_code=422,
                reason='insufficient_slide_source',
                elapsed_ms=_elapsed_ms(started_at),
            )
            return jsonify(
                {
                    'error': 'Add more PDF source text or note content before generating slides.',
                    'word_count': source_material['word_count'],
                }
            ), 422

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

        generated_deck, generation_trace = _generate_slides_with_trace(
            title=title,
            source_text=source_material['source_text'],
            source_mode=source_material['source_mode'],
            source_warning=source_material['source_warning'],
            style=style,
            include_evidence=include_evidence,
        )

        response_payload = {
            'deck_title': generated_deck['deck_title'],
            'style': style,
            'include_evidence': include_evidence,
            'source_mode': source_material['source_mode'],
            'source_warning': source_material['source_warning'],
            'source_summary': generated_deck['source_summary'],
            'canva_outline': generated_deck['canva_outline'],
            'slides': generated_deck['slides'],
            'generation': _generation_provenance_payload(generation_trace),
        }
        _log_generation_event(
            logger=logger,
            request_id=request_id,
            user_id=user_id,
            note_id=note_id,
            status_code=200,
            reason='ok',
            elapsed_ms=_elapsed_ms(started_at),
            slide_count=len(generated_deck['slides']),
            output_type='slides',
            generation_mode=generation_trace.generation_mode,
            model=generation_trace.model,
            fallback_reason=generation_trace.fallback_reason,
        )
        return jsonify(response_payload), 200

    return app


def _generate_map(*, title: str, content: str) -> dict[str, Any]:
    generated_map, _ = _generate_map_with_trace(title=title, content=content)
    return generated_map


def _generate_map_with_trace(
    *,
    title: str,
    content: str,
) -> tuple[dict[str, Any], _GenerationTrace]:
    attempt = _attempt_map_generation_with_llm(title=title, content=content)
    if attempt.payload is not None:
        return attempt.payload, _GenerationTrace(
            generation_mode='provider',
            model=attempt.model,
        )
    return _generate_map_deterministic(title=title, content=content), _GenerationTrace(
        generation_mode='deterministic_fallback',
        model=attempt.model,
        fallback_reason=attempt.failure_reason or 'provider_unavailable',
    )


def _generation_provenance_payload(trace: _GenerationTrace) -> dict[str, Any]:
    return {
        'mode': trace.generation_mode,
        'model': trace.model if trace.generation_mode == 'provider' else None,
        'fallback_reason': trace.fallback_reason,
    }


def _build_quiz_source_material(
    *,
    pdf_source_text: str,
    note_content: str,
    map_context: str,
) -> dict[str, Any]:
    source_parts: list[str] = []
    source_mode = 'note'
    if pdf_source_text:
        source_parts.append(f'PDF source material:\n{pdf_source_text}')
        source_mode = 'pdf'
    if note_content:
        source_parts.append(f'Refined note focus:\n{note_content}')
        source_mode = 'pdf_note' if pdf_source_text else 'note'
    if map_context:
        source_parts.append(f'Optional map/evidence context:\n{map_context}')
        if source_mode == 'pdf':
            source_mode = 'pdf_map'
        elif source_mode == 'pdf_note':
            source_mode = 'pdf_note_map'
        elif source_mode == 'note':
            source_mode = 'note_map'

    source_text = '\n\n'.join(source_parts).strip()
    word_count = _word_count(source_text)
    source_warning = None
    if 0 < word_count < _QUIZ_LIMITED_SOURCE_WORDS:
        source_warning = (
            'The available source is limited, so this quiz may be shorter or less comprehensive.'
        )

    return {
        'source_text': source_text,
        'source_mode': source_mode,
        'source_warning': source_warning,
        'word_count': word_count,
    }


def _build_slides_source_material(
    *,
    pdf_source_text: str,
    note_content: str,
    map_context: str,
) -> dict[str, Any]:
    source_parts: list[str] = []
    source_mode = 'note'
    if pdf_source_text:
        source_parts.append(f'PDF source material:\n{pdf_source_text}')
        source_mode = 'pdf'
    if note_content:
        source_parts.append(f'Refined note focus:\n{note_content}')
        source_mode = 'pdf_note' if pdf_source_text else 'note'
    if map_context:
        source_parts.append(f'Optional map/evidence context:\n{map_context}')
        if source_mode == 'pdf':
            source_mode = 'pdf_map'
        elif source_mode == 'pdf_note':
            source_mode = 'pdf_note_map'
        elif source_mode == 'note':
            source_mode = 'note_map'

    source_text = '\n\n'.join(source_parts).strip()
    word_count = _word_count(source_text)
    source_warning = None
    if 0 < word_count < _SLIDE_LIMITED_SOURCE_WORDS:
        source_warning = (
            'The available source is limited, so this deck may be shorter or less comprehensive.'
        )

    return {
        'source_text': source_text,
        'source_mode': source_mode,
        'source_warning': source_warning,
        'word_count': word_count,
    }


def _generate_quiz(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
) -> dict[str, Any]:
    generated_quiz, _ = _generate_quiz_with_trace(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
    )
    return generated_quiz


def _generate_quiz_with_trace(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
) -> tuple[dict[str, Any], _GenerationTrace]:
    attempt = _attempt_quiz_generation_with_llm(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
    )
    if attempt.payload is not None:
        return attempt.payload, _GenerationTrace(
            generation_mode='provider',
            model=attempt.model,
        )
    return _generate_quiz_deterministic(
        title=title,
        source_text=source_text,
        source_warning=source_warning,
    ), _GenerationTrace(
        generation_mode='deterministic_fallback',
        model=attempt.model,
        fallback_reason=attempt.failure_reason or 'provider_unavailable',
    )


def _generate_slides(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> dict[str, Any]:
    generated_deck, _ = _generate_slides_with_trace(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
        style=style,
        include_evidence=include_evidence,
    )
    return generated_deck


def _generate_slides_with_trace(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> tuple[dict[str, Any], _GenerationTrace]:
    attempt = _attempt_slides_generation_with_llm(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
        style=style,
        include_evidence=include_evidence,
    )
    if attempt.payload is not None:
        return attempt.payload, _GenerationTrace(
            generation_mode='provider',
            model=attempt.model,
        )
    return _generate_slides_deterministic(
        title=title,
        source_text=source_text,
        source_warning=source_warning,
        include_evidence=include_evidence,
    ), _GenerationTrace(
        generation_mode='deterministic_fallback',
        model=attempt.model,
        fallback_reason=attempt.failure_reason or 'provider_unavailable',
    )


def _provider_settings() -> tuple[tuple[str, str, str] | None, str | None]:
    provider = os.getenv('LLM_PROVIDER', '').strip().lower()
    if provider in _LLM_PROVIDER_DISABLED_VALUES:
        return None, 'provider_disabled'
    if provider != _LLM_PROVIDER_OPENAI_COMPATIBLE:
        return None, 'unsupported_provider'

    api_key = os.getenv('LLM_API_KEY', '').strip()
    model = os.getenv('LLM_MODEL', '').strip()
    base_url = os.getenv('LLM_BASE_URL', '').strip()
    if not api_key or not model or not base_url:
        return None, 'missing_provider_config'
    return (api_key, model, base_url), None


def _is_expected_provider_exception(exception: Exception) -> bool:
    return isinstance(
        exception,
        (
            ValueError,
            KeyError,
            TypeError,
            error.URLError,
            error.HTTPError,
            json.JSONDecodeError,
            TimeoutError,
        ),
    )


def _provider_failure_reason(exception: Exception) -> str:
    if isinstance(exception, error.HTTPError):
        return 'provider_http_error'
    if isinstance(exception, TimeoutError):
        return 'provider_timeout'
    if isinstance(exception, error.URLError):
        return 'provider_network_error'
    if isinstance(exception, json.JSONDecodeError):
        return 'provider_invalid_json'
    return 'provider_invalid_payload'


def _generate_quiz_with_llm(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
) -> dict[str, Any] | None:
    return _attempt_quiz_generation_with_llm(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
    ).payload


def _attempt_quiz_generation_with_llm(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
) -> _ProviderAttempt:
    provider_settings, failure_reason = _provider_settings()
    if provider_settings is None:
        return _ProviderAttempt(payload=None, failure_reason=failure_reason)
    api_key, model, base_url = provider_settings

    try:
        payload = _call_openai_compatible_quiz_provider(
            api_key=api_key,
            model=model,
            base_url=base_url,
            title=title,
            source_text=source_text,
            source_mode=source_mode,
            source_warning=source_warning,
        )
        generated_payload = _extract_provider_quiz_payload(payload)
        try:
            normalized_payload = _normalize_generated_quiz_payload(
                generated_payload,
                fallback_title=title,
                require_source_snippet=True,
                source_text=source_text,
            )
        except ValueError as quality_exception:
            repaired_payload = _call_openai_compatible_quiz_provider(
                api_key=api_key,
                model=model,
                base_url=base_url,
                title=title,
                source_text=source_text,
                source_mode=source_mode,
                source_warning=source_warning,
                previous_payload=generated_payload,
                quality_feedback=_quiz_quality_feedback(str(quality_exception)),
            )
            normalized_payload = _normalize_generated_quiz_payload(
                _extract_provider_quiz_payload(repaired_payload),
                fallback_title=title,
                require_source_snippet=True,
                source_text=source_text,
            )
        return _ProviderAttempt(
            payload=_randomize_quiz_option_positions(normalized_payload),
            model=model,
        )
    except Exception as exception:
        if not _is_expected_provider_exception(exception):
            raise
        return _ProviderAttempt(
            payload=None,
            model=model,
            failure_reason=_provider_failure_reason(exception),
        )


def _call_openai_compatible_quiz_provider(
    *,
    api_key: str,
    model: str,
    base_url: str,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    previous_payload: dict[str, Any] | None = None,
    quality_feedback: str | None = None,
) -> dict[str, Any]:
    request_payload = {
        'model': model,
        'messages': _build_llm_quiz_messages(
            title=title,
            source_text=source_text,
            source_mode=source_mode,
            source_warning=source_warning,
            previous_payload=previous_payload,
            quality_feedback=quality_feedback,
        ),
        'response_format': {'type': 'json_object'},
    }
    data = json.dumps(request_payload).encode('utf-8')
    req = urlrequest.Request(base_url, data=data, method='POST')
    req.add_header('Authorization', f'Bearer {api_key}')
    req.add_header('Content-Type', 'application/json')
    req.add_header('Accept', 'application/json')

    with urlrequest.urlopen(req, timeout=_LLM_TIMEOUT_SECONDS) as response:
        return json.loads(response.read().decode('utf-8'))


def _build_llm_quiz_messages(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    previous_payload: dict[str, Any] | None = None,
    quality_feedback: str | None = None,
) -> list[dict[str, str]]:
    warning = f'\nSource limitation: {source_warning}' if source_warning else ''
    messages = [
        {
            'role': 'system',
            'content': _QUIZ_SYSTEM_PROMPT,
        },
        {
            'role': 'user',
            'content': (
                f'Title: {title}\n'
                f'Source mode: {source_mode}{warning}\n\n'
                f'Source material:\n{source_text}'
            ),
        },
    ]
    if previous_payload is not None and quality_feedback is not None:
        messages.extend(
            [
                {
                    'role': 'assistant',
                    'content': json.dumps(previous_payload, ensure_ascii=False),
                },
                {
                    'role': 'user',
                    'content': (
                        'Revise the JSON quiz once. Preserve source-grounded questions, '
                        f'but correct this quality issue: {quality_feedback} '
                        'Return the complete corrected JSON object only.'
                    ),
                },
            ]
        )
    return messages


def _generate_slides_with_llm(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> dict[str, Any] | None:
    return _attempt_slides_generation_with_llm(
        title=title,
        source_text=source_text,
        source_mode=source_mode,
        source_warning=source_warning,
        style=style,
        include_evidence=include_evidence,
    ).payload


def _attempt_slides_generation_with_llm(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> _ProviderAttempt:
    provider_settings, failure_reason = _provider_settings()
    if provider_settings is None:
        return _ProviderAttempt(payload=None, failure_reason=failure_reason)
    api_key, model, base_url = provider_settings

    try:
        payload = _call_openai_compatible_slides_provider(
            api_key=api_key,
            model=model,
            base_url=base_url,
            title=title,
            source_text=source_text,
            source_mode=source_mode,
            source_warning=source_warning,
            style=style,
            include_evidence=include_evidence,
        )
        generated_payload = _extract_provider_slides_payload(payload)
        return _ProviderAttempt(
            payload=_normalize_generated_slides_payload(
                generated_payload,
                fallback_title=title,
                include_evidence=include_evidence,
                require_evidence=include_evidence,
            ),
            model=model,
        )
    except Exception as exception:
        if not _is_expected_provider_exception(exception):
            raise
        return _ProviderAttempt(
            payload=None,
            model=model,
            failure_reason=_provider_failure_reason(exception),
        )


def _call_openai_compatible_slides_provider(
    *,
    api_key: str,
    model: str,
    base_url: str,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> dict[str, Any]:
    request_payload = {
        'model': model,
        'messages': _build_llm_slides_messages(
            title=title,
            source_text=source_text,
            source_mode=source_mode,
            source_warning=source_warning,
            style=style,
            include_evidence=include_evidence,
        ),
        'response_format': {'type': 'json_object'},
    }
    data = json.dumps(request_payload).encode('utf-8')
    req = urlrequest.Request(base_url, data=data, method='POST')
    req.add_header('Authorization', f'Bearer {api_key}')
    req.add_header('Content-Type', 'application/json')
    req.add_header('Accept', 'application/json')

    with urlrequest.urlopen(req, timeout=_LLM_TIMEOUT_SECONDS) as response:
        return json.loads(response.read().decode('utf-8'))


def _build_llm_slides_messages(
    *,
    title: str,
    source_text: str,
    source_mode: str,
    source_warning: str | None,
    style: str,
    include_evidence: bool,
) -> list[dict[str, str]]:
    warning = f'\nSource limitation: {source_warning}' if source_warning else ''
    evidence_instruction = (
        'Include short source-backed evidence snippets on relevant slides.'
        if include_evidence
        else 'Return empty evidence_snippets arrays because the user disabled evidence display/export.'
    )
    return [
        {
            'role': 'system',
            'content': _SLIDES_SYSTEM_PROMPT,
        },
        {
            'role': 'user',
            'content': (
                f'Title: {title}\n'
                f'Source mode: {source_mode}{warning}\n'
                f'Visual style: {style}\n'
                f'Evidence setting: {evidence_instruction}\n\n'
                f'Source material:\n{source_text}'
            ),
        },
    ]


def _extract_provider_slides_payload(response_payload: dict[str, Any]) -> dict[str, Any]:
    choices = response_payload.get('choices')
    if isinstance(choices, list) and choices:
        message = choices[0].get('message') if isinstance(choices[0], dict) else None
        content = message.get('content') if isinstance(message, dict) else None
        if isinstance(content, str):
            return _load_json_object_from_text(content)

    if {'deck_title', 'slides'}.intersection(response_payload.keys()):
        return response_payload
    raise ValueError('provider response did not include a slides payload')


def _extract_provider_quiz_payload(response_payload: dict[str, Any]) -> dict[str, Any]:
    choices = response_payload.get('choices')
    if isinstance(choices, list) and choices:
        message = choices[0].get('message') if isinstance(choices[0], dict) else None
        content = message.get('content') if isinstance(message, dict) else None
        if isinstance(content, str):
            return _load_json_object_from_text(content)

    if {'quiz_title', 'questions'}.intersection(response_payload.keys()):
        return response_payload
    raise ValueError('provider response did not include a quiz payload')


def _generate_quiz_deterministic(
    *,
    title: str,
    source_text: str,
    source_warning: str | None,
) -> dict[str, Any]:
    segments = _source_segments(source_text)
    if not segments:
        segments = [source_text[:220].strip() or title]

    questions: list[dict[str, Any]] = []
    target_count = _quiz_target_count_for_segments(segments)

    for index in range(target_count):
        source = segments[index % len(segments)]
        correct_index = 0
        options = _quiz_multiple_choice_options(
            source=source,
            segments=segments,
            question_index=index,
            correct_index=correct_index,
        )
        option_rows = _option_rows(options, correct_index=correct_index)
        questions.append(
            {
                'id': f'q{len(questions) + 1}',
                'question_type': 'multiple_choice',
                'prompt': _quiz_prompt_for_segment(source, index),
                'difficulty': 'university_revision',
                'options': option_rows,
                'correct_option_id': option_rows[correct_index]['id'],
                'explanation': _quiz_explanation(source, options[correct_index], options[(correct_index + 1) % 4]),
                'source_snippet': source,
            }
        )

    normalized = _normalize_generated_quiz_payload(
        {
            'quiz_title': f'{title} Quiz',
            'source_summary': source_warning
            or 'Generated from the available source material.',
            'questions': questions,
        },
        fallback_title=title,
        source_text=source_text,
    )
    return _randomize_quiz_option_positions(normalized)


def _generate_slides_deterministic(
    *,
    title: str,
    source_text: str,
    source_warning: str | None,
    include_evidence: bool,
) -> dict[str, Any]:
    segments = _source_segments(source_text)
    if not segments:
        segments = [source_text[:220].strip() or title]

    target_count = min(_SLIDE_TARGET_COUNT, max(_SLIDE_MIN_COUNT, len(segments)))
    selected_segments = segments[:target_count]
    layout_types = [
        'title_focus',
        'concept_cards',
        'relationship_flow',
        'process_steps',
        'example_application',
        'revision_check',
    ]
    title_by_position = [
        f'{title} Study Focus',
        'Core Definitions',
        'How The Ideas Connect',
        'Process Or Framework',
        'Example And Use Case',
        'Revision Check',
    ]

    slides: list[dict[str, Any]] = []
    for index in range(target_count):
        source = selected_segments[index % len(selected_segments)]
        is_final = index == target_count - 1
        bullets = _slide_bullets_from_segments(
            selected_segments,
            seed_index=index,
            count=2 if is_final else 3,
        )
        evidence_snippets = [_evidence_snippet(source)] if include_evidence else []
        slides.append(
            {
                'id': f'slide_{index + 1}',
                'position': index + 1,
                'layout_type': layout_types[min(index, len(layout_types) - 1)],
                'title': title_by_position[min(index, len(title_by_position) - 1)],
                'learning_goal': _learning_goal_for_slide(index, title),
                'bullets': bullets,
                'study_notes': (
                    'Use this slide to connect the source point back to the overall revision topic.'
                    if not is_final
                    else 'Use these checks to confirm whether the main ideas can be explained without rereading.'
                ),
                'memory_hook': '' if index % 2 else _short_memory_hook(source),
                'self_check_questions': _revision_check_questions(title, selected_segments)
                if is_final
                else [],
                'evidence_snippets': evidence_snippets,
                'canva_layout_hint': _canva_layout_hint_for_slide(
                    layout_types[min(index, len(layout_types) - 1)]
                ),
            }
        )

    return _normalize_generated_slides_payload(
        {
            'deck_title': f'{title} Revision Deck',
            'source_summary': source_warning
            or 'Revision deck generated from the available source material.',
            'canva_outline': _build_canva_outline(title=title, slides=slides),
            'slides': slides,
        },
        fallback_title=title,
        include_evidence=include_evidence,
    )


def _generate_map_with_llm(*, title: str, content: str) -> dict[str, Any] | None:
    return _attempt_map_generation_with_llm(title=title, content=content).payload


def _attempt_map_generation_with_llm(*, title: str, content: str) -> _ProviderAttempt:
    provider_settings, failure_reason = _provider_settings()
    if provider_settings is None:
        return _ProviderAttempt(payload=None, failure_reason=failure_reason)
    api_key, model, base_url = provider_settings

    try:
        payload = _call_openai_compatible_provider(
            api_key=api_key,
            model=model,
            base_url=base_url,
            title=title,
            content=content,
        )
        normalized_payload, quality_failure = _normalize_and_check_provider_map(
            payload,
            title=title,
            content=content,
        )
        if quality_failure is None:
            return _ProviderAttempt(payload=normalized_payload, model=model)

        repaired_payload = _call_openai_compatible_provider(
            api_key=api_key,
            model=model,
            base_url=base_url,
            title=title,
            content=content,
            previous_payload=normalized_payload,
            quality_feedback=_map_quality_feedback(quality_failure),
        )
        normalized_repair, repair_failure = _normalize_and_check_provider_map(
            repaired_payload,
            title=title,
            content=content,
        )
        if repair_failure is None:
            return _ProviderAttempt(payload=normalized_repair, model=model)
        return _ProviderAttempt(
            payload=None,
            model=model,
            failure_reason=repair_failure,
        )
    except Exception as exception:
        if not _is_expected_provider_exception(exception):
            raise
        return _ProviderAttempt(
            payload=None,
            model=model,
            failure_reason=_provider_failure_reason(exception),
        )


def _call_openai_compatible_provider(
    *,
    api_key: str,
    model: str,
    base_url: str,
    title: str,
    content: str,
    previous_payload: dict[str, Any] | None = None,
    quality_feedback: str | None = None,
) -> dict[str, Any]:
    request_payload = {
        'model': model,
        'messages': _build_llm_map_messages(
            title=title,
            content=content,
            previous_payload=previous_payload,
            quality_feedback=quality_feedback,
        ),
        'response_format': {'type': 'json_object'},
    }
    data = json.dumps(request_payload).encode('utf-8')
    req = urlrequest.Request(base_url, data=data, method='POST')
    req.add_header('Authorization', f'Bearer {api_key}')
    req.add_header('Content-Type', 'application/json')
    req.add_header('Accept', 'application/json')

    with urlrequest.urlopen(req, timeout=_LLM_TIMEOUT_SECONDS) as response:
        return json.loads(response.read().decode('utf-8'))


def _build_llm_map_messages(
    *,
    title: str,
    content: str,
    previous_payload: dict[str, Any] | None = None,
    quality_feedback: str | None = None,
) -> list[dict[str, str]]:
    messages = [
        {
            'role': 'system',
            'content': _LLM_SYSTEM_PROMPT,
        },
        {
            'role': 'user',
            'content': f'Title: {title}\n\nNote:\n{content}',
        },
    ]
    if previous_payload is not None and quality_feedback is not None:
        messages.extend(
            [
                {
                    'role': 'assistant',
                    'content': json.dumps(previous_payload, ensure_ascii=False),
                },
                {
                    'role': 'user',
                    'content': (
                        'Revise the JSON map once. Preserve source-grounded nodes and evidence, '
                        f'but correct this quality issue: {quality_feedback} '
                        'Return the complete corrected JSON object only.'
                    ),
                },
            ]
        )
    return messages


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


def _normalize_and_check_provider_map(
    response_payload: dict[str, Any],
    *,
    title: str,
    content: str,
) -> tuple[dict[str, Any] | None, str | None]:
    generated_payload = _extract_provider_map_payload(response_payload)
    if _payload_has_unsafe_edges(generated_payload):
        return None, 'unsafe_provider_edges'
    normalized = _normalize_generated_map_payload(
        generated_payload,
        fallback_title=title,
        require_evidence=True,
        source_text=content,
    )
    return normalized, _map_quality_failure_reason(
        normalized,
        title=title,
        content=content,
    )


def _map_quality_failure_reason(
    payload: dict[str, Any],
    *,
    title: str,
    content: str,
) -> str | None:
    nodes = payload.get('nodes')
    edges = payload.get('edges')
    if not isinstance(nodes, list) or not isinstance(edges, list):
        return 'provider_invalid_payload'

    for edge in edges:
        if not isinstance(edge, dict):
            return 'provider_invalid_payload'
        label = _string_or_none(edge.get('label'))
        evidence = _string_or_none(edge.get('evidence'))
        if label is None or evidence is None:
            return 'provider_invalid_payload'
        if not _relationship_label_supported_by_evidence(label, evidence):
            return 'provider_unsupported_relationship'

    if len(nodes) < 4 or _source_allows_sparse_map(title=title, content=content):
        return None

    minimum_edges = max(2, len(nodes) // 2)
    connected_node_ids = {
        node_id
        for edge in edges
        if isinstance(edge, dict)
        for node_id in (edge.get('source_id'), edge.get('target_id'))
        if isinstance(node_id, str) and node_id
    }
    minimum_connected_nodes = min(len(nodes), max(3, (len(nodes) + 1) // 2))
    if len(edges) < minimum_edges or len(connected_node_ids) < minimum_connected_nodes:
        return 'provider_sparse_map'
    return None


def _source_allows_sparse_map(*, title: str, content: str) -> bool:
    title_words = set(_normalize_evidence_text(title).split())
    if title_words.intersection(_SPARSE_MAP_TITLE_HINTS):
        return True
    category_lines = re.findall(r'(?m)^\s*[\w][\w /&-]{1,24}:\s+\S', content)
    return len(category_lines) >= 3


def _relationship_label_supported_by_evidence(label: str, evidence: str) -> bool:
    normalized_label = _normalize_comparison_text(label)
    cues = _RELATIONSHIP_EVIDENCE_CUES.get(normalized_label)
    if cues is None:
        return True
    normalized_evidence = _normalize_evidence_text(evidence)
    return any(_normalize_evidence_text(cue) in normalized_evidence for cue in cues)


def _map_quality_feedback(failure_reason: str) -> str:
    if failure_reason == 'provider_sparse_map':
        return (
            'This is a structured topic, but too few concepts are meaningfully connected. '
            'Add only relationships that the note explicitly supports, and connect at least '
            'half of the concepts without inventing links.'
        )
    if failure_reason == 'provider_unsupported_relationship':
        return (
            'At least one relationship label claims more than its quoted evidence supports. '
            'Replace it with a precise relationship supported by the quotation, or remove that edge.'
        )
    return 'The map did not pass Paladia quality validation. Correct its structure and evidence.'


def _normalize_generated_slides_payload(
    payload: dict[str, Any],
    *,
    fallback_title: str,
    include_evidence: bool,
    require_evidence: bool = False,
) -> dict[str, Any]:
    deck_title = _string_or_none(payload.get('deck_title')) or f'{fallback_title} Revision Deck'
    source_summary = (
        _string_or_none(payload.get('source_summary'))
        or 'Revision deck generated from the available source material.'
    )
    raw_slides = payload.get('slides')
    if not isinstance(raw_slides, list):
        raise ValueError('generated slides payload must include a slides list')

    slides: list[dict[str, Any]] = []
    used_slide_ids: set[str] = set()
    for index, raw_slide in enumerate(raw_slides):
        if not isinstance(raw_slide, dict):
            continue
        title = _string_or_none(raw_slide.get('title'))
        learning_goal = _string_or_none(raw_slide.get('learning_goal'))
        raw_bullets = raw_slide.get('bullets')
        if title is None or learning_goal is None or not isinstance(raw_bullets, list):
            continue

        bullets = [_limit_words(bullet, 22) for bullet in _string_list(raw_bullets)]
        if len(bullets) < 1:
            continue
        bullets = bullets[:4]

        slide_id = _string_or_none(raw_slide.get('id')) or f'slide_{index + 1}'
        if slide_id in used_slide_ids:
            slide_id = f'slide_{index + 1}'
        used_slide_ids.add(slide_id)

        evidence_snippets = (
            _normalize_evidence_snippets(raw_slide.get('evidence_snippets'))
            if include_evidence
            else []
        )
        if require_evidence and not evidence_snippets:
            continue

        slides.append(
            {
                'id': slide_id,
                'position': len(slides) + 1,
                'layout_type': _normalize_slide_layout(raw_slide.get('layout_type')),
                'title': _limit_words(title, 10),
                'learning_goal': _limit_words(learning_goal, 18),
                'bullets': bullets,
                'study_notes': _limit_words(
                    _string_or_none(raw_slide.get('study_notes')) or '',
                    45,
                ),
                'memory_hook': _limit_words(
                    _string_or_none(raw_slide.get('memory_hook')) or '',
                    16,
                ),
                'self_check_questions': _string_list(
                    raw_slide.get('self_check_questions')
                )[:3],
                'evidence_snippets': evidence_snippets,
                'canva_layout_hint': _limit_words(
                    _string_or_none(raw_slide.get('canva_layout_hint'))
                    or _canva_layout_hint_for_slide(
                        _normalize_slide_layout(raw_slide.get('layout_type'))
                    ),
                    20,
                ),
            }
        )
        if len(slides) == _SLIDE_MAX_COUNT:
            break

    if len(slides) < _SLIDE_MIN_COUNT:
        raise ValueError('generated slides payload must include at least four valid slides')

    final_slide = slides[-1]
    if not final_slide['self_check_questions']:
        final_slide['self_check_questions'] = _revision_check_questions(
            fallback_title,
            [bullet for slide in slides for bullet in slide['bullets']],
        )

    canva_outline = _string_or_none(payload.get('canva_outline')) or _build_canva_outline(
        title=deck_title,
        slides=slides,
    )

    return {
        'deck_title': deck_title,
        'source_summary': source_summary,
        'canva_outline': canva_outline,
        'slides': slides,
    }


def _normalize_slide_style(value: Any) -> str:
    style = _string_or_none(value)
    if style in {'clean_light', 'dark_minimalist', 'neutral_simple'}:
        return style
    return 'clean_light'


def _normalize_slide_layout(value: Any) -> str:
    layout = _string_or_none(value)
    allowed = {
        'title_focus',
        'concept_cards',
        'relationship_flow',
        'process_steps',
        'comparison_table',
        'example_application',
        'revision_check',
        'summary',
    }
    if layout in allowed:
        return layout
    return 'concept_cards'


def _string_list(value: Any) -> list[str]:
    if not isinstance(value, list):
        return []
    strings: list[str] = []
    for item in value:
        if isinstance(item, str) and item.strip():
            strings.append(item.strip())
    return strings


def _normalize_evidence_snippets(value: Any) -> list[dict[str, str]]:
    if not isinstance(value, list):
        return []
    snippets: list[dict[str, str]] = []
    for item in value:
        if isinstance(item, str):
            text = _string_or_none(item)
            source = 'Source material'
        elif isinstance(item, dict):
            text = _string_or_none(item.get('text'))
            source = _string_or_none(item.get('source')) or 'Source material'
        else:
            continue
        if text is None:
            continue
        snippets.append(
            {
                'text': _limit_words(text, _MAX_EVIDENCE_WORDS),
                'source': _limit_words(source, 8),
            }
        )
        if len(snippets) == 2:
            break
    return snippets


def _slide_bullets_from_segments(
    segments: list[str],
    *,
    seed_index: int,
    count: int,
) -> list[str]:
    bullets: list[str] = []
    for offset in range(count):
        source = segments[(seed_index + offset) % len(segments)]
        bullets.append(_limit_words(source, 22))
    return bullets


def _learning_goal_for_slide(index: int, title: str) -> str:
    goals = [
        f'Frame the main revision focus for {title}.',
        'Define the core ideas accurately.',
        'Explain how the important ideas relate to each other.',
        'Trace the process, structure, or framework in order.',
        'Apply the ideas to an example or use case.',
        'Check understanding and common exam risks.',
    ]
    return goals[min(index, len(goals) - 1)]


def _short_memory_hook(source: str) -> str:
    words = source.split()
    if len(words) < 6:
        return ''
    return _limit_words(f'Remember: {source}', 12)


def _revision_check_questions(title: str, segments: list[str]) -> list[str]:
    topic = title.strip() or 'this topic'
    first = segments[0] if segments else topic
    questions = [
        f'Can you define the key idea behind {topic} without rereading?',
        'How do the main concepts connect or depend on each other?',
        f'What mistake could happen if you confuse this point: {_limit_words(first, 10)}?',
    ]
    return questions[:3]


def _evidence_snippet(source: str) -> dict[str, str]:
    return {
        'text': _limit_words(source, _MAX_EVIDENCE_WORDS),
        'source': 'Source material',
    }


def _canva_layout_hint_for_slide(layout_type: str) -> str:
    hints = {
        'title_focus': 'Large title, short learning goal, small source badge.',
        'concept_cards': 'Two or three clean cards with concise definition bullets.',
        'relationship_flow': 'Numbered relationship chain with arrows between ideas.',
        'process_steps': 'Horizontal or vertical process steps with short labels.',
        'comparison_table': 'Simple two-column comparison with restrained accent color.',
        'example_application': 'Example block on one side, explanation bullets on the other.',
        'revision_check': 'Checklist layout with two or three self-check prompts.',
        'summary': 'Compact summary list with clear final takeaway.',
    }
    return hints.get(layout_type, hints['concept_cards'])


def _build_canva_outline(*, title: str, slides: list[dict[str, Any]]) -> str:
    lines = [
        f'Deck: {title}',
        'Style: academic minimalist revision deck with generous spacing.',
        'Keep text readable and avoid unrelated decoration.',
    ]
    for slide in slides:
        lines.append(f"Slide {slide.get('position', '?')}: {slide.get('title', 'Untitled')}")
        lines.append(f"Goal: {slide.get('learning_goal', '')}")
        for bullet in slide.get('bullets', []):
            lines.append(f'- {bullet}')
        evidence = slide.get('evidence_snippets', [])
        if evidence:
            lines.append('Evidence:')
            for snippet in evidence:
                if isinstance(snippet, dict):
                    lines.append(f"- {snippet.get('text', '')}")
        hint = slide.get('canva_layout_hint')
        if hint:
            lines.append(f'Layout hint: {hint}')
    return '\n'.join(lines)


def _normalize_generated_quiz_payload(
    payload: dict[str, Any],
    *,
    fallback_title: str,
    require_source_snippet: bool = False,
    source_text: str | None = None,
) -> dict[str, Any]:
    quiz_title = _string_or_none(payload.get('quiz_title')) or f'{fallback_title} Quiz'
    source_summary = (
        _string_or_none(payload.get('source_summary'))
        or 'Generated from the available source material.'
    )
    raw_questions = payload.get('questions')
    if not isinstance(raw_questions, list):
        raise ValueError('generated quiz payload must include a questions list')

    questions: list[dict[str, Any]] = []
    used_question_ids: set[str] = set()
    used_prompts: set[str] = set()
    for index, raw_question in enumerate(raw_questions):
        if not isinstance(raw_question, dict):
            continue

        question_type = _normalize_question_type(raw_question.get('question_type'))
        prompt = _quality_checked_quiz_prompt(raw_question.get('prompt'))
        if question_type is None or prompt is None:
            continue
        normalized_prompt = _normalize_comparison_text(prompt)
        if normalized_prompt in used_prompts:
            continue

        raw_options = raw_question.get('options')
        if not isinstance(raw_options, list):
            continue
        options = _normalize_quiz_options(raw_options)
        expected_options = 2 if question_type == 'true_false' else 4
        if len(options) != expected_options:
            continue

        correct_option_ids = [option['id'] for option in options if option['is_correct']]
        raw_correct_id = _string_or_none(raw_question.get('correct_option_id'))
        if raw_correct_id is not None:
            raw_correct_id = raw_correct_id.lower()
        if len(correct_option_ids) != 1:
            if raw_correct_id is None:
                continue
            for option in options:
                option['is_correct'] = option['id'] == raw_correct_id
            correct_option_ids = [option['id'] for option in options if option['is_correct']]
        if len(correct_option_ids) != 1:
            continue

        explanation = _string_or_none(raw_question.get('explanation'))
        if explanation is None:
            continue
        source_snippet = _quality_checked_evidence(
            raw_question.get('source_snippet'),
            map_title=quiz_title,
            fallback_title=fallback_title,
            source_text=source_text,
        )
        if require_source_snippet and source_snippet is None:
            continue

        question_id = _string_or_none(raw_question.get('id')) or f'q{index + 1}'
        if question_id in used_question_ids:
            question_id = f'q{index + 1}'
        used_question_ids.add(question_id)
        used_prompts.add(normalized_prompt)

        questions.append(
            {
                'id': question_id,
                'question_type': question_type,
                'prompt': _limit_words(prompt, _QUIZ_PROMPT_MAX_WORDS),
                'difficulty': _string_or_none(raw_question.get('difficulty'))
                or 'university_revision',
                'options': options,
                'correct_option_id': correct_option_ids[0],
                'explanation': _limit_words(explanation, _QUIZ_EXPLANATION_MAX_WORDS),
                'source_snippet': source_snippet,
            }
        )
        if len(questions) == _QUIZ_TARGET_QUESTION_COUNT:
            break

    if len(questions) < 4:
        raise ValueError('generated quiz payload must include at least four valid questions')

    true_false_answers = [
        option['text'].strip().lower()
        for question in questions
        if question['question_type'] == 'true_false'
        for option in question['options']
        if option['is_correct']
    ]
    if len(true_false_answers) >= 2 and len(set(true_false_answers)) == 1:
        raise ValueError('generated quiz payload must vary true/false answers')

    return {
        'quiz_title': quiz_title,
        'source_summary': source_summary,
        'questions': questions,
    }


def _normalize_quiz_options(raw_options: list[Any]) -> list[dict[str, Any]]:
    options: list[dict[str, Any]] = []
    used_ids: set[str] = set()
    used_text: set[str] = set()
    for index, raw_option in enumerate(raw_options):
        if not isinstance(raw_option, dict):
            continue
        text = _string_or_none(raw_option.get('text'))
        if text is None:
            continue
        text = _limit_words(text, _QUIZ_OPTION_MAX_WORDS)
        normalized_text = _normalize_comparison_text(text)
        if normalized_text in used_text:
            continue
        used_text.add(normalized_text)
        option_id = _string_or_none(raw_option.get('id')) or chr(ord('a') + index)
        option_id = option_id.lower()
        if option_id in used_ids:
            option_id = chr(ord('a') + index)
        used_ids.add(option_id)
        options.append(
            {
                'id': option_id,
                'text': text,
                'is_correct': bool(raw_option.get('is_correct')),
            }
        )
    return options


def _normalize_question_type(value: Any) -> str | None:
    question_type = _string_or_none(value)
    if question_type not in {'multiple_choice', 'true_false'}:
        return None
    return question_type


def _quality_checked_quiz_prompt(value: Any) -> str | None:
    prompt = _string_or_none(value)
    if prompt is None:
        return None
    normalized = _normalize_comparison_text(prompt)
    if any(fragment in normalized for fragment in _GENERIC_QUIZ_PROMPT_FRAGMENTS):
        return None
    return prompt


def _quiz_quality_feedback(failure_reason: str) -> str:
    if 'source' in failure_reason:
        return (
            'Every question needs a short source_snippet copied exactly from the supplied source. '
            'Remove unsupported questions rather than inventing evidence.'
        )
    if 'four valid questions' in failure_reason:
        return (
            'Return at least four complete, distinct questions with the required option count, '
            'one correct answer, a useful explanation, and source evidence.'
        )
    if 'true/false' in failure_reason:
        return 'Balance True and False correct answers instead of repeating the same truth value.'
    return (
        'Remove duplicate or generic questions, keep options distinct, and ensure every answer '
        'is supported by the supplied source.'
    )


def _randomize_quiz_option_positions(
    payload: dict[str, Any],
    *,
    rng: random.Random | None = None,
) -> dict[str, Any]:
    position_rng = rng or random.SystemRandom()
    raw_questions = payload.get('questions')
    if not isinstance(raw_questions, list):
        raise ValueError('generated quiz payload must include a questions list')

    questions = [dict(question) for question in raw_questions if isinstance(question, dict)]
    multiple_choice_indexes = [
        index
        for index, question in enumerate(questions)
        if question.get('question_type') == 'multiple_choice'
    ]
    target_positions = _balanced_quiz_answer_positions(
        len(multiple_choice_indexes),
        rng=position_rng,
    )
    target_by_question = dict(zip(multiple_choice_indexes, target_positions))

    for question_index, question in enumerate(questions):
        raw_options = question.get('options')
        if not isinstance(raw_options, list):
            continue
        options = [dict(option) for option in raw_options if isinstance(option, dict)]
        correct_options = [option for option in options if option.get('is_correct') is True]
        if len(correct_options) != 1:
            raise ValueError('generated quiz question must include exactly one correct option')

        correct_option = correct_options[0]
        distractors = [option for option in options if option is not correct_option]
        position_rng.shuffle(distractors)
        if question.get('question_type') == 'multiple_choice':
            target_position = target_by_question[question_index]
            ordered_options = distractors
            ordered_options.insert(target_position, correct_option)
        else:
            ordered_options = options

        option_ids = ['a', 'b', 'c', 'd']
        relabelled_options: list[dict[str, Any]] = []
        correct_option_id: str | None = None
        for option_index, option in enumerate(ordered_options):
            option_id = option_ids[option_index]
            relabelled_option = {
                **option,
                'id': option_id,
                'is_correct': option.get('is_correct') is True,
            }
            if relabelled_option['is_correct']:
                correct_option_id = option_id
            relabelled_options.append(relabelled_option)

        question['options'] = relabelled_options
        question['correct_option_id'] = correct_option_id

    return {
        **payload,
        'questions': questions,
    }


def _balanced_quiz_answer_positions(
    question_count: int,
    *,
    rng: random.Random,
) -> list[int]:
    positions = [index % 4 for index in range(question_count)]
    if question_count < 2:
        return positions

    candidate = positions.copy()
    for _ in range(64):
        candidate = positions.copy()
        rng.shuffle(candidate)
        if not _is_predictable_quiz_answer_pattern(candidate):
            return candidate

    fallback = positions[::2] + positions[1::2]
    return fallback if not _is_predictable_quiz_answer_pattern(fallback) else candidate


def _is_predictable_quiz_answer_pattern(positions: list[int]) -> bool:
    if len(positions) < 4:
        return False
    if any(
        positions[index] == positions[index + 1] == positions[index + 2]
        for index in range(len(positions) - 2)
    ):
        return True

    steps = [
        (positions[index + 1] - positions[index]) % 4
        for index in range(len(positions) - 1)
    ]
    if steps and (all(step == 1 for step in steps) or all(step == 3 for step in steps)):
        return True

    for period in range(1, min(4, len(positions) // 2) + 1):
        if all(
            positions[index] == positions[index % period]
            for index in range(period, len(positions))
        ):
            return True
    return False


def _quiz_target_count_for_segments(segments: list[str]) -> int:
    if len(segments) >= 5:
        return _QUIZ_TARGET_QUESTION_COUNT
    if len(segments) >= 3:
        return 6
    return 4


def _quiz_multiple_choice_options(
    *,
    source: str,
    segments: list[str],
    question_index: int,
    correct_index: int,
) -> list[str]:
    correct = _quiz_option_from_segment(source)
    distractors: list[str] = []
    _append_unique_quiz_option(
        distractors,
        _quiz_mutated_statement(correct, question_index),
        correct=correct,
    )
    other_segments = [segment for segment in segments if segment != source]
    if other_segments:
        offset = question_index % len(other_segments)
        other_segments = other_segments[offset:] + other_segments[:offset]
    for segment in other_segments:
        _append_unique_quiz_option(
            distractors,
            _quiz_option_from_segment(segment),
            correct=correct,
        )
        if len(distractors) >= 3:
            break

    concept = _quiz_concept_label(source)
    fallback_distractors = [
        f'The source rejects its stated description of {concept}.',
        f'The source presents {concept} as unrelated to the topic.',
        f'The source states that {concept} has no role in the described process.',
    ]
    fallback_index = 0
    while len(distractors) < 3:
        _append_unique_quiz_option(
            distractors,
            fallback_distractors[fallback_index % len(fallback_distractors)],
            correct=correct,
        )
        fallback_index += 1

    options = distractors[:3]
    options.insert(correct_index, correct)
    return options[:4]


def _quiz_prompt_for_segment(source: str, index: int) -> str:
    concept = _quiz_concept_label(source)
    templates = [
        'According to the source, which statement is accurate about {concept}?',
        'Which statement is directly supported about {concept}?',
        'What does the source state about {concept}?',
        'Which description best matches {concept} in the source?',
        'Which source-backed statement correctly describes {concept}?',
        'What conclusion is directly supported about {concept}?',
        'Which statement accurately describes the role of {concept}?',
        'Which option preserves the source meaning about {concept}?',
    ]
    return templates[index % len(templates)].format(concept=concept)


def _quiz_concept_label(source: str) -> str:
    cleaned = re.sub(r'^[A-Za-z ]+:\s*', '', source).strip()
    separator_matches: list[tuple[int, str]] = []
    for separator in [
        ' describes ',
        ' represents ',
        ' translates ',
        ' requires ',
        ' improves ',
        ' connects ',
        ' connect ',
        ' converts ',
        ' absorbs ',
        ' produces ',
        ' produce ',
        ' regulates ',
        ' regulate ',
        ' releases ',
        ' represents ',
        ' represent ',
        ' describes ',
        ' states ',
        ' fixes ',
        ' splits ',
        ' limits ',
        ' limit ',
        ' uses ',
        ' are ',
        ' is ',
        ' can ',
        ' helps ',
    ]:
        match = re.search(re.escape(separator), cleaned, flags=re.IGNORECASE)
        if match:
            prefix = cleaned[: match.start()].strip()
            if prefix and _normalize_comparison_text(prefix) not in {'it', 'this', 'that'}:
                separator_matches.append((match.start(), prefix))

    if separator_matches:
        _, prefix = min(separator_matches, key=lambda item: item[0])
        return _limit_words(prefix.rstrip('.,;:'), 5)

    label = _limit_words(cleaned, 5).rstrip('.,;:')
    if _normalize_comparison_text(label) in {'it', 'this', 'that'}:
        return 'this source idea'
    return label or 'this concept'


def _quiz_option_from_segment(segment: str) -> str:
    cleaned = re.sub(r'^[A-Za-z ]+:\s*', '', segment).strip()
    cleaned = re.sub(r'\s+', ' ', cleaned)
    return _limit_words(cleaned.rstrip('.,;:'), _QUIZ_OPTION_MAX_WORDS)


def _quiz_mutated_statement(correct: str, question_index: int) -> str:
    replacements = [
        (r'\bmore\b', 'less'),
        (r'\bless\b', 'more'),
        (r'\bincreases\b', 'decreases'),
        (r'\bimproves\b', 'reduces'),
        (r'\bsupports\b', 'prevents'),
        (r'\benables\b', 'prevents'),
        (r'\brequires\b', 'does not require'),
        (r'\bcan\b', 'cannot'),
        (r'\bare\b', 'are not'),
        (r'\bis\b', 'is not'),
        (r'\buses\b', 'does not use'),
        (r'\bproduces\b', 'does not produce'),
        (r'\breleases\b', 'does not release'),
        (r'\bconnects\b', 'separates'),
    ]
    ordered_replacements = replacements[question_index % len(replacements) :] + replacements[
        : question_index % len(replacements)
    ]
    for pattern, replacement in ordered_replacements:
        mutated = re.sub(pattern, replacement, correct, count=1, flags=re.IGNORECASE)
        if mutated != correct:
            return _limit_words(mutated, _QUIZ_OPTION_MAX_WORDS)

    concept = _quiz_concept_label(correct)
    return _limit_words(
        f'The source rejects the stated description of {concept}.',
        _QUIZ_OPTION_MAX_WORDS,
    )


def _quiz_explanation(source: str, correct: str, distractor: str) -> str:
    return (
        f'The source states: "{source}" The answer "{correct}" preserves that meaning. '
        f'"{distractor}" is not supported because it changes the scope, direction, or relationship in the source.'
    )


def _append_unique_quiz_option(
    options: list[str],
    value: str,
    *,
    correct: str,
) -> None:
    option = _limit_words(value.strip(), _QUIZ_OPTION_MAX_WORDS)
    if not option:
        return
    normalized_option = _normalize_comparison_text(option)
    existing = {_normalize_comparison_text(existing_option) for existing_option in options}
    if normalized_option == _normalize_comparison_text(correct):
        return
    if normalized_option in existing:
        return
    options.append(option)


def _option_rows(values: list[str], *, correct_index: int) -> list[dict[str, Any]]:
    option_ids = ['a', 'b', 'c', 'd']
    return [
        {
            'id': option_ids[index],
            'text': _limit_words(value.strip(), _QUIZ_OPTION_MAX_WORDS),
            'is_correct': index == correct_index,
        }
        for index, value in enumerate(values)
        if index < len(option_ids) and value.strip()
    ]


def _source_segments(source_text: str) -> list[str]:
    segments = [
        segment.strip()
        for segment in re.split(r'[\n\r]+|(?<=[.!?])\s+', source_text)
        if _word_count(segment) >= 6
    ]
    return [_limit_words(segment, _MAX_EVIDENCE_WORDS) for segment in segments[:12]]


def _word_count(value: str) -> int:
    stripped = value.strip()
    if not stripped:
        return 0
    return len(stripped.split())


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
    source_text: str | None = None,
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
            source_text=source_text,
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
            source_text=source_text,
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
    if require_evidence and _has_overused_edge_labels(edges):
        raise ValueError('generated map provider repeats low-information edge labels')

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
    source_text: str | None = None,
) -> str | None:
    evidence = _string_or_none(value)
    if evidence is None:
        return None
    if _is_title_only_evidence(evidence, map_title=map_title, fallback_title=fallback_title):
        return None
    if source_text is not None and not _evidence_appears_in_source(evidence, source_text):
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


def _has_overused_edge_labels(edges: list[dict[str, Any]]) -> bool:
    label_counts: dict[str, int] = {}
    for edge in edges:
        label = _normalize_comparison_text(str(edge.get('label', '')))
        if label in _REPEAT_SENSITIVE_EDGE_LABELS:
            label_counts[label] = label_counts.get(label, 0) + 1
    return any(count > 2 for count in label_counts.values())


def _evidence_appears_in_source(evidence: str, source_text: str) -> bool:
    normalized_evidence = _normalize_evidence_text(evidence)
    normalized_source = _normalize_evidence_text(source_text)
    return bool(normalized_evidence) and normalized_evidence in normalized_source


def _normalize_evidence_text(value: str) -> str:
    return re.sub(r'[^\w]+', ' ', value, flags=re.UNICODE).strip().lower()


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


def _safe_log_value(value: str | None) -> str:
    if not value:
        return '-'
    return re.sub(r'[^A-Za-z0-9._:/-]', '_', value)[:120]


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
    question_count: int | None = None,
    slide_count: int | None = None,
    generation_mode: str | None = None,
    model: str | None = None,
    fallback_reason: str | None = None,
    output_type: str | None = None,
) -> None:
    fields = [
        'event=ai_generation',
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
    if question_count is not None:
        fields.append(f'questions={question_count}')
    if slide_count is not None:
        fields.append(f'slides={slide_count}')
    if generation_mode is not None:
        fields.append(f'output={_safe_log_value(output_type)}')
        fields.append(f'generation_mode={_safe_log_value(generation_mode)}')
        fields.append(f'model={_safe_log_value(model)}')
        fields.append(f'fallback_reason={_safe_log_value(fallback_reason)}')
    logger.info(' '.join(fields))
