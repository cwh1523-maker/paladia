# Nexus Design System Master

Status: Locked after validated physical-device colour refinement. Continue using this as the UI/UX source of truth unless a later device review explicitly revises it.

Last updated: 2026-08-04

## Purpose

This document is the design source of truth for Nexus before the next UI/UX implementation phase. It exists to prevent visual drift across screens while the app is still moving toward final FYP demo readiness.

Nexus is a personal knowledge and notes application for students and academic users. The product should feel like a premium, elegant academic workspace with AI support. It should not look like a luxury brand, generic AI lab, marketing site, or playful consumer app.

Target feel:

- 60% professional and academic.
- 40% visually memorable.
- Calm, focused, and source-grounded.
- Expressive only when the action deserves attention.

## Implementation Status

- Design system master: approved.
- Theme/token foundation: implemented in `lib/app/app_theme_tokens.dart` and wired through `lib/app/app_theme.dart`.
- Theme toggle: implemented as a persisted Light, Dark, and System device preference.
- Theme and colour refinement: completed and physically validated across the current app flow, including adaptive native system bars and the final success-sheet and Studio-loading states.
- Dark workspace palette refinement: implemented across the Home Graph, graph filters, and Live Speech Capture. It uses ink/navy structure, neutral notes, and amber for active/tag states while retaining semantic Notes and Studio accents.
- Home graph UI/UX stabilization: implemented. Its previous competing blue, pink, and purple node colours are replaced by the Dark workspace palette.
- Note Editor tabs: implemented as a scoped token and semantic-accent pass. Sources stays amber, Notes stays lavender, and Studio output actions use magenta; Light and Dark share the same workflow hierarchy.
- Generated Map / Evidence polish: implemented for review. Generated-map colors now use semantic tokens, Studio magenta is applied as the map/evidence accent, reduced-motion support is scoped to this slice, and evidence hierarchy prioritizes node snippets before connection context.
- Auth + side drawer theme compliance: implemented for review. Auth entry, reset, and legal screens now read outer surfaces from theme tokens; side drawer uses a wider dark workspace structure, a Claude-inspired bottom account/settings bar, and Settings as a full page instead of a drawer/dropdown scaffold. Logout now belongs at the bottom of Settings instead of the drawer.
- Profile screen redesign: implemented for review. Profile editing is now a focused full-page edit flow with a gradient header, display name editing, device image selection backed by Supabase Storage, and no provider/source/debug copy on the edit page. Account provider/source/created details remain available in Settings / Account.
- Celebratory modal system: implemented for review as a restrained major-win sheet for PDF import and node-map generation only.
- Icon asset integration: in progress. Curated coolicons SVG assets are registered for Settings and My Notes first; app-wide replacement should wait until those screens are reviewed.
- Full screen migration to tokens: completed for Home Graph, Main Map, Live Speech Capture, Settings, My Notes directory, Tag Management, Reader, Profile, Note Editor and its modal sheets, Generated Map, Evidence Inspector, Practice Quiz, and Revision Slides. Intentional generated-document and slide content palettes remain semantic content styling rather than app-chrome tokens.

## UI/UX Skill Usage

`ui-ux-pro-max` is available as an advisory review tool for UI/UX slices. It should support this document, not replace it.

Use it for:

- Flutter-specific checks with `--stack flutter`.
- Accessibility, touch target, motion, spacing, and contrast review with `--domain ux`.
- Optional product, typography, color, or style exploration when a future screen needs comparison ideas.

Rules:

- Do not run `--persist` over this file unless a redraft is explicitly approved.
- Treat generated design-system output as reference material only; Nexus-specific rules in this file remain the source of truth.
- Ignore web-only advice such as `cursor-pointer`, hover-first behavior, Tailwind classes, or landing-page patterns unless the task is actually web-facing.
- Prefer project-specific tokens, Flutter semantics, safe areas, dynamic text checks, and physical-device review over generic generated recommendations.

## Product Principles

1. Preserve the demo path first.
   The primary flow is Login -> Home -> Open or create note -> Import PDF -> Open Reader -> Extract or review Notes -> Generate summary/map -> Inspect evidence -> Save/reopen output -> Show Main Screen Node Map.

2. Keep screens visually differentiated by task.
   Source collection, reading, editing, generation, and graph exploration should not all collapse into one blue interface.

3. Keep AI supportive, not dominant.
   AI should appear as an academic assistant for generation and recall, not as the whole product identity.

4. Prefer clarity over decorative density.
   First-view cards should explain the next action, not the entire workflow.

5. Use evidence and source grounding as the premium feature.
   The generated-map and evidence flows should look trustworthy, explainable, and deliberate.

## Theme Strategy

Nexus is a two-theme product. Dark mode remains the primary workspace, with Light and System modes available as complete, validated alternatives.

The approved colour system is locked for the current release path. Follow-on visual work must reuse the semantic token roles and should not introduce a new palette or theme behavior without a new review and device-validation slice.

Theme toggle:

- Location: Settings > Appearance.
- Behavior: a clear Light / Dark / System option is preferred over a hidden icon-only toggle.
- Persistence: remember the user's selected mode.
- Final-state requirement: auth, home, notes, reader, studio, generated maps, evidence, and profile must all comply before final presentation.
- Current implementation note: the persisted Light / Dark / System selector is active, restores the chosen mode at launch, and uses the existing `AppThemeTokens` light and dark definitions. The current full-app theme migration and device validation are complete.

### Colour-Refinement Lock

- Do not change `AppThemeTokens`, `AppTheme`, theme preference behavior, or the approved dark/light palette during My Notes, logo, splash, or APK work unless a concrete regression is found.
- New components must use semantic tokens through `context.nexusTokens`; do not reintroduce hard-coded dark/light app-chrome colours.
- Preserve the established semantic accents: Source amber, Notes lavender, Studio magenta, and tag identity colours.
- Treat generated documents and revision slides as content-owned styling; their intentional content palettes are not an exception for app chrome.

## Color System

### Core Brand

Primary brand blue:

- Brand Blue: `#26619C`

Use brand blue for:

- Navigation state.
- Primary app identity.
- Selected bottom navigation tab.
- Brand moments that are not tied to a specific content mode.

Avoid using brand blue for:

- Every card.
- Every icon container.
- PDF/source identity.
- Reader identity.
- Studio/AI identity.

### Dark Workspace Palette

The approved Dark workspace is based on `#000000`, `#14213D`, `#FCA311`, `#E5E5E5`, and `#FFFFFF`.

- Canvas: near-black `#090B10`; use black only for scrims and depth, not every surface.
- Surface: ink `#101827`; raised controls and sheets: navy `#14213D`.
- Text: primary white `#FFFFFF`; supporting text `#E5E5E5`; muted text `#AEB7C5`.
- Active / source / graph-tag state: amber `#FCA311`.
- Graph notes: neutral surface and neutral text. Distinguish tags through their label and amber state, not a separate neon hue.

Do not introduce independent cyan, pink, or purple accents into the Graph or Live Speech Capture. Those sections should make hierarchy through opacity, borders, labels, and interaction state.

### Tag Identity Colours

Tags use a restrained identity palette: sage, clay, violet, blue grey, and sand. A tag without an explicit saved colour is assigned one deterministically from its ID, so its automatic colour is stable across sessions and devices.

- Tag Management exposes these same choices in a compact colour picker, plus Automatic.
- In the graph, a tag's colour carries through its node, label, and normal relationship lines. Its selected state strengthens that same colour for a clear, local focus treatment.
- Amber remains reserved for an active graph filter, rather than replacing an individual tag's identity colour.
- Use the tag name, tag icon, and selection check alongside colour; colour must not be the sole state indicator.

### Semantic Accents

Source / PDF / Reader:

- Role: source material, document import, reading, extraction.
- Accent family: warm amber.
- Current anchor: `#FCA311`.
- Use on PDF icons, source actions, reader controls, import success, source progress.

Notes / Editor:

- Role: editable note body, refinement, manual study work.
- Accent family: lavender.
- Current anchor: `#92A9E1`.
- Use on note editor actions, append-to-notes, review notes, editing progress.

Studio / AI:

- Role: generated outputs, AI-assisted transformation, map/quiz/flashcard generation.
- Accent family: magenta.
- Current anchor: `#9C2661`.
- Keep magenta for now. Revisit only if it becomes visually inconsistent after Studio review.

Status Colors:

- Success: restrained green, used with text/icon support.
- Warning: amber or yellow, never color-only.
- Error/destructive: muted red, visually separated from primary actions.
- Disabled: reduced contrast and disabled semantics, not just lower opacity.

### Dark Theme Foundation

Dark mode should use graphite, not pure black.

Recommended dark roles:

- Canvas: near-black graphite.
- Surface: raised graphite.
- Surface strong: higher contrast graphite for sheets and modal panels.
- Border: subtle cool-gray border, visible but quiet.
- Primary text: warm off-white.
- Secondary text: blue-gray or graphite-gray with sufficient contrast.

Dark mode should avoid:

- Pure `#000000` as the dominant app surface.
- Purple-dominant gradients.
- Low-contrast gray-on-graphite body text.
- Large regions of a single hue family.

### Light Theme Foundation

Light mode should use cool blue-white academic calm, not cream or stark white.

Recommended light roles:

- Canvas: cool blue-gray paper.
- Surface: near-white raised cards with visible blue-gray borders.
- Surface tinted: very light blue, used sparingly.
- Primary text: deep blue graphite.
- Secondary text: accessible slate.
- Brand moments: Paladia blue; light-mode amber must be deep enough for text and controls.

Light mode should avoid:

- Cream-heavy surfaces that flatten hierarchy.
- Pale blue everywhere.
- Gray text below accessible contrast.
- Fixed white icon/text or black overlays that do not adapt with theme.
- Auth-only styling that does not connect to the rest of the app.

## Typography

Use a clean academic sans-serif direction. Keep type practical and readable rather than editorial.

Type rules:

- Screen title: strong, compact, not oversized.
- Card title: 15-17sp on mobile.
- Body text: 13-15sp minimum depending on density.
- Metadata/chips: 11-12sp, but only if contrast remains readable.
- Button labels: medium or semibold.
- Avoid negative letter spacing.
- Avoid tiny paragraph text below 12sp.

Copy rules:

- First-view cards should use one short sentence.
- Long explanations belong in sheets, inspectors, or secondary detail views.
- Chips are metadata only, not repeated descriptions.
- Button labels must describe action, not state.

## Layout And Spacing

Use an 8dp rhythm with 4dp adjustments only for tight internal alignment.

Global spacing:

- Page horizontal inset: 16-20dp on phone.
- Card padding: 16-20dp.
- Section gap: 18-24dp.
- Control gap: 8-12dp.
- Bottom fixed navigation must reserve safe-area clearance.

Radius:

- Current rounded style may remain, but reduce excessive pill use.
- Academic cards should feel structured, not bubbly.
- Suggested card radius: 12-16dp.
- Suggested button/control radius: 10-14dp.
- Suggested modal/sheet radius: 20-22dp.
- Pills are reserved for compact metadata chips and segmented controls.

Density:

- Keep breathing room around primary actions.
- Increase text size before reducing whitespace.
- Do not make screens compact at the cost of scanability.

## Components

### Cards

Use cards for bounded content objects or actions. Do not nest cards inside cards unless the inner element is a real selected object preview.

Cards must have:

- One clear purpose.
- One primary action at most.
- Optional secondary action.
- Short copy.
- A role-specific icon or accent.

Avoid:

- Repeating the same chips across multiple cards.
- Paragraph-heavy first-view cards.
- Decorative cards that do not hold content or action.

### Chips

Chips are factual metadata only.

Good chips:

- `10 pages`
- `Stored`
- `Page 1`
- `Ready`
- `PDF source`
- `Updated 1d ago`

Avoid chips like:

- `Notes stay editable`
- `Reader ready`
- `Draft workspace` repeated across the page
- Any phrase that repeats nearby body copy

### Buttons

Each screen should have one primary action style. Secondary and tertiary actions must be visibly subordinate.

Primary buttons:

- Filled.
- Use the relevant semantic accent.
- Minimum touch target: 44dp high.
- Label must be action-first.

Secondary buttons:

- Outline or subtle fill.
- Use same role accent only when it clarifies the action.

Tertiary buttons:

- Text or low-emphasis outline.
- Do not compete with primary action.

### Sheets And Modals

Use sheets for decisions and inspectors. Use celebratory modals only for major wins.

Major wins:

- PDF import completed.
- Map generated.
- Profile updated if the profile screen gets an avatar/profile upgrade.

Minor actions:

- Save note.
- Small setting changes.
- Drawer toggle.
- Tab switch.

Minor actions use subtle toast, inline check state, or quiet saved indicator.

### Toasts

Toasts should be short and recoverable.

Rules:

- Auto-dismiss in 3-5 seconds.
- Do not steal focus.
- Use text plus icon for error/success.
- Include recovery action when needed.

### Empty States

Empty states should tell the user what to do next, not describe the entire product.

Rules:

- One icon.
- One short title.
- One short helper sentence.
- One primary action.
- Optional secondary link only if necessary.

## Icon System

Primary icon source:

- `coolicons | Free Iconset Community`.
- Local path: `C:/Users/User/Downloads/icons/Figma coolicons  Free Iconset (Community)/`
- Official reference: `https://www.figma.com/design/sM1H6Rh28TAZiniLRlgu97/coolicons-%7C-Free-Iconset--Community-?node-id=17102-2265&t=TUS1bFRHGBJ6GCSF-1`

Useful local categories:

- File: `File_Document`, `File_Upload`, `File_Search`, `Folder`, `Folder_Open`, `Note`, `Notebook`.
- Interface: `Book`, `Book_Open`, `Search_Magnifying_Glass`, `Settings`, `Lock`, `Drag_Horizontal`, `Drag_Vertical`, `Check`, `Loading`.
- Navigation: `Map`, `Navigation`, `House_01`, `Compass`.
- User: `User_Circle`, `User_Square`, `User_Check`.
- Warning: `Circle_Check`, `Info`, `Triangle_Warning`, `Shield_Check`.
- Edit: `Edit_Pencil`, `List_Check`, `Text`, `Paperclip`, `Undo`, `Redo`.

Important import note:

- The current extracted coolicons folder has trailing-space category paths. Before importing assets into the Flutter app, copy selected SVGs into a clean repo asset folder with normalized names.

Secondary icon source:

- `Figma Free Icon Pack 1800+ icons (Community)`.
- Use only for secondary utility references if a specific icon is better there.
- Do not use it as the core Nexus icon system because the local export is mostly commerce/general icons.

Icon rules:

- Use SVG or Flutter vector icons, not raster icons, for structural UI.
- Keep stroke weight consistent.
- Do not mix filled and outline styles at the same hierarchy level.
- Use colored icon containers for task identity instead of recoloring every glyph aggressively.
- Icon-only buttons must have accessible labels.

## Motion And Loading

Motion should explain state changes. It should not decorate every screen.

Motion timing:

- Micro-interactions: 150-300ms.
- Sheets/modals: 250-400ms.
- Exit faster than enter.
- Respect reduced motion.

Loading references:

- Luma Spin: global app restore or premium loading.
- Box Loader: PDF import and extraction.
- Morphing Square: Studio/AI transformation and generation.
- Morph Loading: optional import/generation exploration.

Rules:

- Use expressive loading only for import, generation, restore, or major transformations.
- Do not block users unnecessarily if work can continue in the background.
- Provide background status when import/generation continues after closing a sheet.
- Avoid loading copy that says users cannot leave when background processing is allowed.

## Screen Rules

### Auth

Auth should adapt to theme.

Light mode:

- Cream/blue academic style.
- Friendly and reassuring.
- Clean form hierarchy.

Dark mode:

- Graphite workspace style.
- Same form structure, darker surfaces, stronger contrast.

Rules:

- Keep legal/privacy flows readable.
- Keep helper text short.
- Error states must show cause and recovery.
- Google/email auth should feel equally legitimate.

### Home Graph Workspace

Home is a real interactive node-map workspace inspired by Obsidian's graph view. It functions as both visual graph and folder.

Visual language:

- Ambient, spacious, exploratory.
- Mostly neutral nodes until selected.
- Generated maps should not share this exact style.

Graph rules:

- Reduce default node size from the current large labels/nodes.
- Increase effective canvas space.
- Use generated-map placement logic as a reference for stable sizing and placement.
- Labels show at useful size/zoom.
- Labels fade or hide as screen size/zoom decreases.
- Selected nodes gain emphasis through glow, stroke, and local label clarity.
- Nearby related nodes may gain subtle emphasis.
- Background remains calm, not decorative.

Bottom navigation:

- Main graph remains the primary screen.
- Recent maps/notes preview is a sub-feature near the bottom navigation.
- Do not let the bottom UI obscure graph content.

### Sources

Sources is currently one of the strongest baseline screens.

Rules:

- Keep amber source/PDF identity.
- Keep first-view copy short.
- Keep duplicate chips removed.
- Keep `Replace PDF` available after import.
- Use factual chips only.
- Import success may use a celebratory modal because it is a major workflow moment.

### Reader

Reader keeps its warm document identity.

Rules:

- Use amber controls and document icons.
- Keep page jump clear and touch-friendly.
- Keep append/replace notes actions visually distinct.
- Avoid making Reader feel like Studio or general navigation.
- Reader icons should be adapted to the icon system without losing warm identity.

### Notes

Notes is the refinement workspace.

Rules:

- Use lavender identity.
- Reduce visual heaviness in the editor.
- Keep writing area calm.
- Long-press actions may later enable rename/delete/reorder behavior, but this is not first priority.
- Draggable behavior can be considered later for note lists, not for the first design-system implementation.

### Studio

Studio is the output generation workspace.

Rules:

- Use magenta as the Studio/AI identity for now.
- Keep planned outputs visible with a clear `Planned` lock/badge.
- Do not make planned outputs look fully enabled.
- Node Map is the primary output.
- Quiz and Flashcards remain visible as planned outputs.
- Generation success may use celebratory modal.

### Generated Map

Generated Map is analytical, evidence-oriented, and more structured than Home.

Rules:

- Keep node and edge clarity higher than ambient Home graph.
- Selected node should reveal compact evidence preview.
- Evidence preview should prioritize the node evidence snippet first, then connection metadata second.
- Evidence Inspector remains the detailed view.
- Evidence Inspector should show node evidence before summary or connection context.
- Keep status dock compact.
- Use evidence and connection counts as metadata.
- Avoid decorative graph effects that reduce explainability.

### Profile

Profile must comply before final presentation, but it is lower priority than the demo path.

Rules:

- Use theme-aware surfaces.
- Profile access now belongs inside Settings. The drawer should show only a compact account/settings entry at the bottom; profile editing routes from the Settings account/profile header.
- Profile page should stay focused on editable user-facing identity. Keep auth provider, profile source, created date, and other implementation details in Settings or a later account/details surface.
- Device image avatar upload stores the uploaded image in Supabase Storage and saves the resulting URL in `profiles.avatar_url`; do not store raw image bytes in the profile row.
- If Supabase auth metadata exposes a Google identity photo, the profile editor may offer a compact `Use Google photo` action that writes that URL back to `profiles.avatar_url`; hide the action when no identity photo is available.
- Live Supabase bucket verified on 2026-06-23: `profile-avatars`, public, 5 MB file size limit, image MIME types only, with authenticated insert/select/update/delete policies scoped to each user's folder.
- Avatar picker may later add preset avatars, but it must not ship as non-persistent placeholder UI.
- Keep persistence/source-of-truth copy out of the primary profile-edit flow.
- Profile save uses minor success feedback unless avatar/profile update becomes a richer flow.

### Side Drawer

The side drawer owns workspace/account summary and theme controls.

Rules:

- Add theme selector here later through Settings, not as an active toggle in the current drawer.
- Keep workspace status out of the drawer. Live Session, Supabase, and Backend state belongs under Settings / Data & Storage unless a later navigation redesign creates a dedicated diagnostics surface.
- Keep account/profile navigation anchored in a bottom account/settings bar. The profile avatar/name and gear affordance should open the same Settings route.
- Logout remains visually separated and destructive, but it belongs at the bottom of Settings, not as the drawer footer.
- Drawer must comply with light/dark theme.
- Current stabilization note: use dark graphite workspace styling for drawer and Settings until the full app-wide theme pass decides final light and dark palettes.

## Accessibility Rules

Minimum requirements:

- Primary text contrast: 4.5:1 minimum.
- Secondary text contrast: 3:1 minimum.
- Touch targets: at least 44dp.
- Icon-only controls: accessible labels.
- Color cannot be the only meaning carrier.
- Focus and reading order must match the visual flow.
- Reduced motion must be respected.
- Dynamic text should not break critical screens.

Graph accessibility:

- Provide non-visual names for nodes.
- Provide selected-node state.
- Provide an accessible path to open node details without relying on precise dragging.
- Do not rely only on spatial graph position for meaning.

## Implementation Ranking

1. Design system master document.
   Create and review this file before more UI work.

2. Theme/token foundation.
   Define light/dark tokens before touching many screens. High risk if delayed because hardcoded colors will keep spreading.

3. Home graph UI/UX stabilization.
   Highest demo payoff after Sources. Reduce default node/label size, expand canvas feel, improve zoom/label behavior, and polish selected-node emphasis.

4. Notes / Reader / Studio alignment. Completed and validated.
   Bring the core note workflow into the locked semantic identity: lavender Notes, amber Reader, magenta Studio.

5. Generated Map / Evidence polish. Implemented for review.
   Tuned analytical clarity, selected/related node emphasis, tokenized generated-map colors, reduced-motion handling, and evidence hierarchy.

6. Auth + side drawer theme compliance. Completed and validated.
   Tokenized auth shell surfaces, widened and clarified the side drawer, adapted the drawer to a Claude-inspired bottom account/settings bar, moved Profile access under a full Settings page with an account/profile header, moved Logout to Settings, and enabled the persisted Appearance / Theme selector.

7. Profile screen redesign. Completed and validated.
   Brought the secondary account edit screen into the system, removed implementation-detail copy, added device image avatar upload through Supabase Storage, and kept account/provider metadata in Settings.

8. Celebratory modal system.
   Completed and validated. Use for PDF imported, map generated, and other major wins only; minor actions should keep compact feedback.

9. Icon asset integration.
   In progress. Curated selected coolicons SVGs into clean repo assets and applied them to Settings and My Notes first before broader replacements.

10. Advanced interaction polish.
   Add draggable/long-press note behavior, richer loaders, avatar picker, and other optional components after the core demo path is stable.

## Short Roadmap

1. Keep the approved colour system locked and use semantic tokens for all new or refined screens.
2. Start the My Notes visual-refinement slice without changing theme foundations.
3. Update the app logo, splash, and package identity as a separate release-preparation slice.
4. Run APK release readiness and final physical-device installation checks after identity work.

## Postponed Ideas

Do not start these until the core visual system is approved:

- Full avatar picker.
- Draggable note priority/list interactions.
- Broad custom icon migration.
- Fancy loading animations beyond import/generation.
- Quiz and Flashcard buildout.
- New map modes.
- Major backend or Supabase schema changes for UI-only polish.

## Do Not Do

- Do not turn Nexus into a purple AI dashboard.
- Do not make every screen blue.
- Do not use luxury black/gold branding.
- Do not use pure black as the dominant surface.
- Do not make planned features look finished.
- Do not add decorative motion that blocks work.
- Do not use long paragraphs in first-view cards.
- Do not use chips as repeated copy.
- Do not import large icon packs wholesale.
- Do not refactor unrelated architecture during UI polish slices.

## Acceptance Criteria Before Final Presentation

- Demo path is visually cohesive on physical phone.
- Dark mode is polished.
- Light mode is polished.
- Theme toggle works from Settings > Appearance and persists across launches.
- Home graph is understandable as interactive workspace and folder.
- Generated Map is clearly separate from Home graph.
- Reader retains warm source/document identity.
- Sources, Notes, Studio, and Reader have distinct semantic accents.
- Planned outputs are visibly locked or marked.
- Major wins feel rewarding without becoming noisy.
- Profile and auth no longer feel like separate visual systems.
- No screen relies on color alone to communicate critical state.
