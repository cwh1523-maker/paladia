# Paladia FYP Scope

Last updated: 2026-06-13

## Purpose

This document locks the FYP scope before the Flutter app is reorganized. It combines the original proposal with the newer module plan and separates core FYP work from stretch features.

## Source Context

Inputs used:

- Original proposal PDF: retained locally and not included in this repository.
- Updated 8-module plan pasted into Codex on 2026-05-26
- Current Flutter/Supabase project state

The original proposal focused on a visual sensemaking app that converts dense text, PDFs, and AI-generated responses into interactive node maps for students and self-learners. The newer module list expands that into lecture capture, Drive ingestion, quiz generation, and an AI guided tour.

## Core FYP Goal

Paladia should help a student turn dense study material into a structured note and visual node map that is easier to understand, question, and review.

The strongest FYP version is not the version with the most modules. It is the version where the main loop works clearly:

1. User signs in.
2. User creates or imports note content.
3. AI converts the note into a structured node map.
4. User explores the map visually.
5. User can question why the AI made a connection.
6. User can return later and find the note/map again.

## Final Module Grouping

### Module A: Authentication and Profile

Status: Core.

Includes:

- Supabase authentication.
- User profile row.
- Logout.
- Private user-owned data.

Keep simple:

- Email/password remains a valid baseline.
- Google sign-in is now implemented, but it is not the core value of the FYP.

### Module B: Main Map Directory

Status: Core.

Includes:

- Home screen showing note pages as high-level nodes.
- Each node represents one note page title.
- Manual linking between related note pages can be added after basic notes work.
- Main map should not mix all individual note concepts together.

Important rule:

- The main directory map shows note pages only.
- Individual note maps show concepts inside one note.

### Module C: Note Page Workspace

Status: Core.

Includes:

- Mobile note editor.
- Title and note body.
- Save/load from Supabase.
- Junk Drawer menu for note tools.
- Generate visual map action.

First version:

- Plain text or basic rich text is acceptable.
- PDF import is now implemented as local/UI-side note preparation rather than a backend document pipeline.

Later utilities:

- In-app file viewer.
- Merge files.
- Share notes.
- PDF conversion/export.
- URL/image/video recognition.

### Module D: AI Logic Engine

Status: Core.

Includes:

- Backend AI bridge using Python Flask to match the FYP proposal.
- Provider-neutral LLM integration behind the Flask backend contract. Gemini remains an acceptable provider choice, but the app should not depend on provider-specific behavior.
- Prompting that returns structured JSON for maps.
- Hallucination control by requiring evidence from the provided note/file.
- AI verdict baseline when the uploaded content already contains a conclusion.

First version:

- Text note in, JSON node map out.
- Each node and edge should include a short evidence quote or source reason.
- The AI should say when the source text does not support a conclusion.
- Current repo status: the integration path is live, generated node/edge evidence is persisted/displayed, but the generation logic is still MVP-level and not yet a deep concept-reasoning engine.

Later:

- Reverse engine for hand-drawn mind maps using image-to-text.
- Multimodal image recognition.
- More advanced verdict comparison.

### Module E: Visual Canvas

Status: Core.

Includes:

- Interactive map canvas.
- Zoom and pan.
- Circular concept nodes.
- Node labels can hide when zoomed out and reveal when zoomed in.
- Per-note isolated maps.
- Multiple core ideas in one note are allowed.
- Links between core ideas should only be created when the AI can justify the correlation.

First version:

- Load nodes and edges from Supabase.
- Display the map.
- Allow basic node movement.

Later:

- Node physics.
- Advanced layout engine.
- Animated transitions.

### Module F: AI Verdict Inquiry

Status: Core, but keep small.

Includes:

- User can tap a node or edge and ask why it exists.
- App shows the AI's reason/evidence for that node or connection.

First version:

- Implemented as a simple read-only explanation panel opened from node selection.
- The panel shows node evidence and related incoming/outgoing edge evidence where available.
- A full conversational chat UI can come later.

### Module G: Lecture Capture and Output Choices

Status: Stretch.

Includes:

- Record lecture audio.
- Transcribe to raw text.
- Choose paragraph summary, bullet points, or visual map.

Reason for stretch status:

- The original proposal includes lecture capture, but the out-of-scope section also says video/audio processing is not handled in this version. That conflict should be cleaned up before treating this as mandatory.

Recommended approach:

- Build this only after note-to-map generation is working.
- If time is short, demonstrate the same output choices using pasted transcript text instead of live recording.

### Module H: AI Quiz Engine

Status: Stretch.

Includes:

- Multiple-choice questions generated from the active map.
- Wrong answers pan the canvas to the relevant node.

Reason for stretch status:

- It depends on stable maps, stable node IDs, and reliable source-grounded AI output.

### Module I: Guided AI Tour

Status: Stretch / USP candidate.

Includes:

- AI-generated voice summary.
- Canvas auto-pans, zooms, and highlights nodes as the explanation plays.

Reason for stretch status:

- This is a strong demo feature, but it requires the visual canvas and generated map data to be stable first.

Practical version:

- Start with text narration and node highlighting.
- Add generated voice only if time allows.

### Module J: Slides / Canva-Ready Presentation Export

Status: Stretch.

Includes:

- Generate a simple presentation from the active note map.
- Use the AI verdict, reasoning, node labels, and evidence as slide content.
- Export a simple deck format such as PPTX or PDF.
- Optionally produce Canva-ready text/image structure that the user can copy into Canva.

Reason for stretch status:

- This depends on stable AI reasoning and stable map data.
- Direct Canva integration may require extra API/platform work, so the first version should focus on exportable slides rather than full Canva automation.

Practical version:

- Generate a short slide outline first.
- Then export a basic PPTX/PDF if time allows.

### Module K: Google Drive Folder Ingestion and Master Map

Status: Defer.

Includes:

- Google Drive API connection.
- Read a full folder such as a semester folder.
- Build a master map across many PDFs/documents.

Reason for deferral:

- This adds OAuth complexity, file permissions, document parsing, sync logic, and cross-document AI linking.
- It is too large before the core note-to-map loop is complete.

Future direction:

- This can become the major post-FYP expansion.

## MVP Scope

Build these first:

- Authentication and profile.
- Notes saved to Supabase.
- Main directory showing note pages.
- One note editor.
- Generate node map from note text through the Flask AI backend and a provider-neutral LLM integration.
- Save generated map, nodes, and edges.
- Display visual canvas for one note map.
- Show AI evidence/reason for nodes and links.

## Professional Readiness

The FYP should not stop at "functionally works." Before stretch features, the app should also be credible as a polished student product.

Minimum quality bar:

- No placeholder legal/policy links in the core auth flow.
- Stable session restore and first-load behavior for the core demo journey.
- Clear loading, empty, and error states on auth, notes, maps, and profile flows.
- Touch-friendly controls and safe-area-safe layout on mobile.
- Consistent visual language across the main demo screens.
- One repeatable end-to-end walkthrough that works without manual recovery steps.

## Stretch Scope

Only build these after MVP works:

- Broader document ingestion beyond the current local PDF import/source reader.
- Better rich-text editing.
- AI verdict comparison with uploaded conclusions.
- Lecture transcript output choices.
- Quiz engine.
- Guided tour with text narration.
- Slides / Canva-ready presentation export.
- Node physics.

## Not Started Inventory

These items remain planned or previously discussed, but they are not approved for the immediate roadmap. Use this list to avoid forgetting originally planned scope while still protecting the current FYP timeline.

### Core-adjacent but not started

- Search workspace area.
- Notifications workspace area.
- Settings workspace area.
- Timed final demo walkthrough with seed data.

### Stretch features not started

- `map -> quiz generation`.
- AI verdict comparison with uploaded/provided conclusions.
- Guided AI tour with text narration and node highlighting.
- Slides or Canva-ready presentation export.
- Broader document ingestion beyond current local PDF import/source reader.
- Lecture transcript output choices.
- Rich text or markdown editing.

### Deferred post-FYP features not started

- Google Drive folder ingestion and master map.
- Direct edge tap hit-testing.
- Conversational follow-up over map evidence.
- Node physics or advanced layout modes.
- Offline editing.
- Full sharing/collaboration workflow.
- Full in-app file management system.

## Deferred Scope

Do not build these for the first FYP version unless the lecturer specifically requires them:

- Google Drive folder ingestion.
- Massive synced master map.
- Real-time collaboration.
- Guest-to-cloud migration.
- Video analysis.
- Full in-app file management system.
- Full share/collaboration workflow.

## Screen List

Core screens:

- Auth screen.
- Forgot password screen.
- Main map directory.
- Notes directory or note list mode.
- Note editor.
- Visual canvas.
- Profile/settings.

Optional later screens:

- AI quiz screen.
- Guided tour player.
- Presentation export preview.
- File viewer.
- Lecture recorder.
- Drive connection screen.

## Backend Decision

For the FYP, the AI backend should be:

- Python Flask server.
- Provider-neutral LLM integration. Gemini can be used as the concrete provider if it is the easiest available option, but the Flutter app should only depend on the backend contract.
- Structured JSON output.
- Source-grounded prompts.

Supabase should handle:

- Authentication.
- PostgreSQL database.
- Row Level Security.
- User-owned notes/maps/nodes/edges.

Do not put private LLM provider keys in the Flutter app.

## Data Ownership Rules

- A user owns their profile.
- A user owns their notes.
- A user owns their maps.
- A map belongs to one user.
- A note can have zero or more generated maps.
- Map nodes and edges belong to a map.
- Individual note maps should stay isolated.
- Main directory nodes represent note pages, not every concept from every note.

## Step 3 Implication

The Flutter folder structure should support the core modules first:

- `auth`
- `profile`
- `notes`
- `maps`
- `ai`
- `shared`

Do not create full folders for Drive ingestion, quiz, guided tour, or lecture capture yet. Add those later when the core loop is stable.
