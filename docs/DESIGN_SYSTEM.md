# BlablaX — Design System

| Field | Value |
|---|---|
| **Document** | DESIGN_SYSTEM.md |
| **Version** | v0.2 — Premium redesign (2026-12-01) |
| **Date** | 2026-12-01 |
| **Status** | **v0.2 is implemented in Flutter code** (`mobile/lib/core/theme/`, `mobile/lib/shared/widgets/premium_widgets.dart`, and the screens listed in §22). `flutter analyze`: 0 errors. The v0.1 specification below remains the source of truth where v0.2 does not explicitly override it; v0.2 overrides the colour tokens (§6), radii (§9.1), and component styling (§12) for the screens it touches. No APK exists; the redesign has not been seen on a device. |
| **Scope** | Flutter mobile (Android / iOS), Flutter web, and the admin dashboard (Flutter web module) |
| **Companion documents** | `PRD.md`, `ARCHITECTURE.md`, `API_SPEC.md` (in this same `docs/` folder; see §20 Cross-References) |

> **How to read this document.** Everything in this file is a specification to be built against in a later phase. It is not a record of completed work. Where a decision is still open, a feature is deferred, or copy is only a draft, the text says so explicitly. Nothing in this document should be quoted as evidence that a screen, component, theme, or flow exists in the product today.
>
> **Phase status — Phase 1 is documentation only.** No screens are built. No component library has been coded from this specification yet. No visual QA, usability test, or accessibility audit has been run against an implementation of this system, because there is no implementation yet. When implementation begins, this document is the source of truth for visual and interaction decisions; conflicts between this document and an implementation are to be resolved in favour of this document until it is formally revised.

---

## Table of Contents

1. [Brand Story](#1-brand-story)
2. [Brand Values, Voice & Tone](#2-brand-values-voice--tone)
3. [What BlablaX Is / Is Not](#3-what-blablax-is--is-not)
4. [Logo & App Icon](#4-logo--app-icon)
5. [Design Tokens — Overview & Naming](#5-design-tokens--overview--naming)
6. [Colour Tokens](#6-colour-tokens)
7. [Typography](#7-typography)
8. [Spacing, Layout & Grid](#8-spacing-layout--grid)
9. [Radius, Elevation & Opacity](#9-radius-elevation--opacity)
10. [Motion Tokens](#10-motion-tokens)
11. [Iconography & Imagery](#11-iconography--imagery)
12. [Components](#12-components)
13. [Screens Inventory (Specification)](#13-screens-inventory-specification)
14. [Theming — Light, Dark & Dynamic](#14-theming--light-dark--dynamic)
15. [RTL & Localisation](#15-rtl--localisation)
16. [Accessibility](#16-accessibility)
17. [Motion, Micro-Interactions, Haptics & Sound](#17-motion-micro-interactions-haptics--sound)
18. [Empty, Loading, Error & Offline States](#18-empty-loading-error--offline-states)
19. [Do / Don't Guidance](#19-do--dont-guidance)
20. [Cross-References](#20-cross-references)
21. [Document Control & Open Decisions](#21-document-control--open-decisions)
22. [Premium Redesign — v0.2 (implemented in code)](#22-premium-redesign--v02-implemented-in-code)

---

## 1. Brand Story

### 1.1 The idea

BlablaX is a messaging and AI communication ecosystem. Its premise is simple: people already live in conversation — with friends, family, teams, customers, and increasingly with AI assistants and agents that act on their behalf. Those conversations are currently split across apps that treat people, groups, channels, and AI as different worlds.

BlablaX brings them into one place, with the same care for clarity, privacy, and control in every kind of conversation: a one-to-one chat, a group, a community or channel, a voice or video call, and a chat with an AI assistant or agent.

The name is an original coinage for this product. It is not borrowed from, and must not be confused with, any existing messaging brand. The wordmark, mark, colours, and interface described here are original to BlablaX.

### 1.2 The name

- **BlablaX** — set in capitals in the wordmark and in running text on first reference; thereafter "BlablaX" is acceptable in sentence case in prose (for example in help text), but the wordmark itself is always `BlablaX`.
- Pronunciation (for voice, onboarding audio, and support scripts): **nek-SOR-ah**. This is a specification for future voice work; no audio has been recorded.
- Do not shorten the name to "Nex", "NEX", or any other abbreviation in the interface, marketing, or documentation, unless a future brand decision formally approves it. Do not append a generic suffix such as "Chat", "Messenger", or "App" to the name in the product UI.

### 1.3 Tagline — proposed

> **Proposed primary tagline (not yet approved): "Conversations, clearly connected."**

This tagline is a proposal in this v0.1 specification. It has not been approved, user-tested, or localised. It is included here so that design, copy, and marketing work in later phases has one candidate to test against, rather than several competing lines. The Arabic translation of the tagline is **not** specified in this version and must be produced by a native Arabic copywriter and tested before use; do not machine-translate it into the interface.

The tagline, when used, appears only in brand moments: the splash / welcome screen, the About screen, and marketing surfaces. It never appears as a persistent header, in chat, or in system messages.

**What the tagline is meant to convey:**

| Word | Intent |
|---|---|
| *Conversations* | The product is about people talking — not feeds, not broadcasts for their own sake. |
| *clearly* | Clarity is the product promise: who said what, whether a message was delivered and read, whether a reply came from a person or an AI, and whether a conversation is end-to-end encrypted. |
| *connected* | One place for people, groups, communities, calls, and AI — without forcing them into one undifferentiated list. |

### 1.4 Brand narrative (for internal use and onboarding copy)

BlablaX exists for a moment most people recognise: opening a messaging app and not quite knowing where a conversation lives, who can see it, or whether the answer they just received came from a person. BlablaX's answer is structural, not decorative: separate, legible spaces for different kinds of conversation; explicit labels for AI and agent participation; and encryption and delivery status shown where the user can see them, not buried in settings.

The brand should feel **calm, precise, and capable** — closer to a well-made tool than to a social feed. It should never feel loud, gamified, or surveillance-like. Colour is used sparingly and purposefully: indigo for the brand and primary action, teal for AI and live/connected states, and semantic colours only for their defined meanings (see §6).

---

## 2. Brand Values, Voice & Tone

### 2.1 Values

| Value | What it means in the product | What it does not mean |
|---|---|---|
| **Clarity over cleverness** | Labels say what they mean. "End-to-end encrypted", "AI reply", "Agent", "Delivered", "Read" are written in plain words, not icons alone. | Dumbing down. Users are not assumed to be confused; the interface is assumed to owe them an explanation. |
| **Privacy is visible** | Encryption, identity, and AI participation are shown in context, at the moment they matter. | Security theatre. A badge must correspond to a real state defined in `ARCHITECTURE.md` / `API_SPEC.md`; a state that cannot be verified must not be badged as verified. |
| **Control stays with the user** | Themes, notifications, AI features, data, and sounds are opt-in or easily changed, and changes take effect immediately and visibly. | Endless toggles. Control means a small number of meaningful choices, well explained — not a settings maze. |
| **One place, distinct spaces** | People, groups, channels, calls, and AI live in one app but remain visually and structurally distinct. | One undifferentiated feed. A channel announcement must never look like a private message. |
| **Calm technology** | The interface is quiet by default: no unread-count shouting, no pulsing badges, no autoplay. Attention is earned. | Boring or unresponsive. Calm means restrained, not slow: feedback to a tap is immediate (see §10, §17). |
| **Inclusive by default** | Arabic RTL and English LTR are first-class from the start. Accessibility targets are requirements, not stretch goals (see §15, §16). | Localisation as an afterthought. A feature is not "done" if it works only in LTR English. |

### 2.2 Voice

BlablaX's voice is **direct, warm, and precise**. It speaks like a competent colleague, not a friend performing enthusiasm and not a legal document.

- **Direct:** short sentences, active voice, the user addressed as "you". No jargon without an explanation on first use.
- **Warm:** human, not robotic. "Your messages are backed up" rather than "Backup operation completed successfully."
- **Precise:** numbers, times, and states are exact. "Delivered at 14:32" rather than "Delivered recently." Where a state is genuinely unknown, say so: "Delivery status unavailable" rather than inventing a state.

### 2.3 Tone by situation

Tone shifts with the situation; voice does not.

| Situation | Tone | Example (draft copy — see §18) |
|---|---|---|
| Onboarding / welcome | Welcoming, unhurried, one idea per screen | "Welcome to BlablaX. Let's set up your first conversation." |
| Everyday messaging | Invisible. The UI gets out of the way; system text is minimal. | "Message delivered" — only where a status label is required. |
| AI / agent replies | Transparent, never pretending to be human | "AI reply — review before sending" (label, not a greeting). |
| Errors | Plain, blameless, actionable | "Couldn't send. Check your connection and try again." |
| Destructive actions | Serious, specific, reversible where possible | "Delete this chat? This removes the conversation from this device." |
| Empty states | Helpful, one next step, no guilt | "No chats yet. Start a new conversation." |
| Admin / moderation | Factual, neutral, auditable | "Member removed by Admin on 1 Dec 2026." |

### 2.4 Language rules

1. **Sentence case** for headings and buttons ("Start a new chat", not "Start A New Chat"). The brand name `BlablaX` in the wordmark is the exception.
2. **No exclamation marks** in system copy, except in the welcome screen and in genuinely celebratory, user-initiated moments (for example completing onboarding). Never in errors, warnings, or confirmations.
3. **No emoji in system copy.** Emoji sent by users are user content and are rendered as sent. The interface itself does not use emoji as icons, labels, or decoration.
4. **Numbers and times** follow the user's locale (see §15.4). Never hard-code a date format.
5. **Avoid "simply", "just", "easy", and "obviously".** If a step is genuinely simple, the interface should show it; the copy does not need to claim it.
6. **AI disclosure is mandatory in copy.** Any message, summary, or suggestion produced by AI or an agent must be labelled as such in the interface (see §12.3.3). Copy must never imply an AI reply is a human reply.

---

## 3. What BlablaX Is / Is Not

This section is a design guardrail. It exists so that future screen, copy, and feature decisions can be checked against it.

### 3.1 BlablaX is

- A **messaging-first** product: chats, groups, communities/channels, and calls are the core.
- An **AI communication** product: AI chat and agents are first-class conversation types, clearly labelled, with explicit user control.
- A **privacy-conscious** product: end-to-end encryption status is visible in context; privacy choices are explicit.
- A **bilingual-first** product: Arabic (RTL) and English (LTR) from the start, designed for both, not translated after the fact.
- A **calm, professional** tool that people can use for personal and work conversations in the same app without the two contaminating each other.

### 3.2 BlablaX is not

- **Not a social network.** No public feed, no follower counts, no likes, no algorithmic timeline. Do not design feed patterns into the product.
- **Not a copy of WhatsApp, Telegram, or any other messenger.** Do not copy their logos, branding, exact interface assets, colour usage, or distinctive layouts. Similarities that arise because messaging apps share common patterns (a list of chats, a message input, a send button) are unavoidable and acceptable; distinctive imitation is not. When in doubt, diverge.
- **Not a surveillance or productivity-monitoring tool.** Read receipts, online status, and typing indicators are user-controlled and must be presented as such. Do not design features whose purpose is to monitor another person's activity without their knowledge.
- **Not a chatbot that pretends to be human.** AI participants are always identified. Do not design AI avatars, names, or copy that could be mistaken for a real person.
- **Not a gaming or entertainment app.** No streaks, points, loot, or gamified rewards. Delight comes from speed, clarity, and reliability, not from game mechanics.
- **Not a dark-pattern product.** No confirm-shaming ("No, I don't care about my privacy"), no hidden unsubscribe, no pre-ticked consent, no fake urgency.

---

## 4. Logo & App Icon

> **Status:** The logo described here is a specification. No final logo file, app icon asset, or brand asset pack has been produced under this document. Do not treat any existing sketch, mock, or file as the approved logo unless it is formally approved against this section in a later revision.

### 4.1 Concept

- **Wordmark:** `BlablaX` in a custom geometric sans-serif. "Custom" here means: the wordmark letterforms are to be drawn specifically for BlablaX (letter spacing, the cut of the `X`, and the weight are part of the mark). Until a type designer draws them, the wordmark is specified as geometric sans, weight 700, tight tracking (−1% to −2%), capitals only. Do not typeset the wordmark in Inter and call it the logo; Inter is the UI typeface (§7), not the wordmark.
- **The mark (abstract N):** two converging speech arcs forming an abstract `N`, with an orbit node at their convergence point. In words: two curved strokes, one rising from the lower-left and one falling from the upper-right, meet at a single circular node slightly above centre. The arcs suggest speech and connection; the node suggests a person, a message, or a point of contact — deliberately ambiguous, so the mark reads as conversation, not as a letter alone. The mark must be recognisable at 16 px and must not depend on colour to be read (it must work in a single colour).
- **Relationship:** the mark may stand alone (app icon, avatar fallback for the BlablaX account, favicon) or sit to the left of the wordmark in LTR layouts and to the right of the wordmark in RTL layouts (mirrored lockup, see §15). The mark and wordmark are never stacked vertically in the product UI; the stacked lockup is reserved for splash and marketing surfaces, if used at all.
- **Gradient use:** the indigo→teal gradient (§6.1) is permitted in the mark only in brand moments (splash, welcome, About, marketing). In the product UI the mark is single-colour (indigo on light, white / `#F2F4F7` on dark, or current text colour). The gradient is never used for the wordmark in the product UI.

### 4.2 Construction

- **Grid:** the mark is drawn on a 24 × 24 unit grid with 2-unit stroke weight for the arcs and a 4-unit diameter node. Clear space and minimum size below are defined relative to the mark's height, denoted `x`.
- **Stroke:** arcs are uniform stroke, round caps, no fill. The node is a solid circle. No drop shadow, outline, or secondary colour is part of the mark.
- **Geometry (specification for the designer):** the left arc begins at the lower-left of the grid and curves up and right; the right arc begins at the upper-right and curves down and left; the two arcs converge at the node. The arcs must not cross each other elsewhere, and must not form a closed shape. The negative space between the arcs should read as an `N` when the mark is viewed at normal size. If a drawn version does not read as an `N` at 24 px, it does not meet this specification.
- **What is not specified here:** the exact Bézier control points, the final optical corrections, and the wordmark letterforms. Those are the designer's deliverables in the next phase and must be reviewed against this section.

### 4.3 Clear space

- **Minimum clear space** around the logo (mark alone, or mark + wordmark lockup) is **one node diameter** (`1x`, where `x` is the node diameter) on all sides. In practice: if the mark is 24 px tall, keep at least 4 px clear on every side; scale proportionally.
- Nothing may enter the clear space: no text, no other logo, no image edge, no screen edge, no button, no badge. The clear space is part of the logo.
- On a coloured or photographic background, the logo sits on a solid surface (a card, a scrim, or a plain area) that preserves the clear space; it is never placed directly over a busy image.

### 4.4 Minimum size

| Usage | Minimum size | Notes |
|---|---|---|
| App icon (mark) | 48 px (digital); 16 mm (print) | Below this, use the mark only; never the full lockup. |
| Mark alone in UI (e.g. About, empty state) | 24 px tall | Below 24 px, the mark is not legible as specified; use a text label instead. |
| Mark + wordmark lockup | 96 px wide | Below this, use the mark alone. |
| Wordmark alone | 64 px wide | Below this, use the mark alone. |
| Favicon / small contexts | 16 px | Mark only, single colour, no gradient. |

### 4.5 Correct usage — do

- Use the single-colour mark in the product UI.
- Use the gradient mark only in brand moments (splash, welcome, About).
- Keep the lockup horizontal in the product UI; mirror it in RTL.
- Place the logo on a plain surface with the required clear space.
- Use the approved light/dark variants: indigo mark on light backgrounds; white / `#F2F4F7` mark on dark or indigo backgrounds.

### 4.6 Incorrect usage — do not

- Do not stretch, squash, rotate, skew, or add perspective to the logo.
- Do not recolour the mark to a non-brand colour, add a drop shadow, outline, glow, or gradient in the product UI.
- Do not place the mark on a background where its contrast falls below 3:1 (for the mark as a graphic) — test it; do not assume.
- Do not combine the mark with another product's logo, or with the words "Chat", "Messenger", "AI", or a competitor's name, in a single lockup.
- Do not use the WhatsApp, Telegram, or any other messenger's logo, colour, or distinctive iconography alongside or in place of the BlablaX mark. Do not imitate their app-icon composition.
- Do not use a low-resolution, pixelated, or re-traced version of the mark. If no approved asset exists at the size needed, use text (`BlablaX`) instead of a degraded mark.

### 4.7 App icon concept (described, not copied)

- **Shape:** the platform's standard app-icon shape (rounded square on iOS / adaptive icon on Android) — do not invent a custom icon outline that fights the OS.
- **Background:** solid indigo `#5B5BD6` (light and dark icon variants are the same background in v0.1; a dark-icon variant is an open decision — see §21). The gradient is **not** used as the app-icon background in v0.1: a solid background keeps the icon legible at small sizes and in the app drawer.
- **Foreground:** the white mark (arcs + node), centred, occupying 60–64% of the icon's safe area, with the clear-space rule applied inside the icon. No wordmark on the app icon. No badge, ribbon, or "AI" label on the icon.
- **Adaptive icon (Android):** foreground layer = white mark on transparent; background layer = solid indigo `#5B5BD6`. Safe zone: keep the mark inside the central 66 px of the 108 px adaptive canvas.
- **What this is not:** this is a description for an icon designer. No icon asset has been produced, exported, or tested on a device under this document.

---

## 5. Design Tokens — Overview & Naming

### 5.1 What tokens are

Design tokens are the named, platform-agnostic values that every screen is built from: colours, type, spacing, radius, elevation, opacity, and motion. In implementation (a later phase), tokens are the single source of truth: components read tokens, never hard-coded hex values, pixel sizes, or durations. In this document, tokens are specified as tables. Token names are given in `kebab-case` for documentation and in `camelCase` / `snake_case` as appropriate in code; the name, not the casing, is the contract.

### 5.2 Naming convention

```
<category>.<group>.<variant>.<state>
```

Examples: `color.brand.primary`, `color.surface.default`, `color.text.muted`, `space.4`, `radius.md`, `elevation.2`, `motion.duration.fast`, `opacity.disabled`.

- **Category** is one of: `color`, `type`, `space`, `radius`, `elevation`, `motion`, `opacity`.
- **State suffixes** (where applicable): `.default`, `.hover`, `.pressed`, `.focused`, `.disabled`, `.selected`.
- **Theme suffixes:** tokens whose value changes by theme are given as `light` / `dark` columns in the tables below. A token with one value in both columns is theme-independent.

### 5.3 Token governance (specification)

- Tokens are **added, never silently changed**. Changing a token value is a design-system change: it requires a version bump of this document and a note in §21.
- Components must not introduce a one-off colour, spacing, radius, or duration. If a design needs a value that is not a token, the designer proposes a new token and this document is updated first.
- Semantic tokens (`color.semantic.*`, `color.text.*`, `color.surface.*`) are preferred over raw palette tokens (`color.indigo.500`) in components. Raw palette values appear in the palette table (§6.1) for reference and for brand moments only.

---

## 6. Colour Tokens

### 6.1 Brand palette (raw values — for reference and brand moments)

| Token | Value | Usage |
|---|---|---|
| `color.indigo.50` | `#EEEDFB` | Indigo tint backgrounds, selected-row wash (light) |
| `color.indigo.100` | `#DEDCF7` | Hover wash on indigo surfaces |
| `color.indigo.200` | `#C2BFF0` | Borders on indigo surfaces |
| `color.indigo.300` | `#9D97E6` | Decorative only; not for text |
| `color.indigo.400` | `#7A72DB` | Decorative only; not for text |
| `color.indigo.500` | `#5B5BD6` | **Primary brand colour. Primary buttons, links, active states, brand mark.** |
| `color.indigo.600` | `#4A4AC2` | Primary hover / pressed |
| `color.indigo.700` | `#3D3DA8` | Primary pressed (dark) / focus ring companion |
| `color.indigo.800` | `#32328A` | Text on light indigo tint only |
| `color.indigo.900` | `#26266E` | Text on light indigo tint only |
| `color.teal.50` | `#E6F7F5` | Teal tint backgrounds |
| `color.teal.100` | `#C2EDE9` | Hover wash on teal surfaces |
| `color.teal.200` | `#8FDDD6` | Borders on teal surfaces |
| `color.teal.300` | `#4ECDC3` | Decorative only |
| `color.teal.400` | `#1FC2B4` | Decorative only |
| `color.teal.500` | `#00B8A9` | **Secondary brand colour. AI / live / connected accents, AI badge, success-adjacent live states.** |
| `color.teal.600` | `#009E93` | Teal hover / pressed |
| `color.teal.700` | `#00857C` | Teal pressed |
| `color.teal.800` | `#006B64` | Text on light teal tint only |
| `color.teal.900` | `#00524D` | Text on light teal tint only |
| `color.brand.gradient.start` | `#5B5BD6` | Gradient start (indigo) |
| `color.brand.gradient.end` | `#00B8A9` | Gradient end (teal) |
| `color.brand.gradient.angle` | `135°` (diagonal, top-left → bottom-right) | Gradient direction for brand moments |

**Gradient rule (binding):** the indigo→teal gradient is for **brand moments only** — splash, welcome, About, the logo mark in those moments, and a single hero element per marketing surface. It is **never** used for: primary buttons, chat bubbles, text, icons, borders, backgrounds of lists or conversations, or any element where it would reduce legibility. A gradient button is a misuse of the brand.

### 6.2 Semantic colours

| Token | Value | Usage | Contrast note |
|---|---|---|---|
| `color.semantic.success` | `#12B76A` | Success states, delivered/read confirmation where a green state is specified, positive feedback | Do not use for text below 16 px on white without checking contrast; use `success.700` (`#067647`) for small text. |
| `color.semantic.success.700` | `#067647` | Small success text on light backgrounds | 4.5:1+ on `#FFFFFF` (target; verify at implementation). |
| `color.semantic.success.bg` | `#E7F6EE` (light) / `#0E2A1D` (dark) | Success tint background | — |
| `color.semantic.warning` | `#F79009` | Warnings, "message not yet sent / retry", degraded states | Use `#B54708` for small warning text on light. |
| `color.semantic.warning.700` | `#B54708` | Small warning text on light backgrounds | — |
| `color.semantic.warning.bg` | `#FEF3E2` (light) / `#2E1F05` (dark) | Warning tint background | — |
| `color.semantic.error` | `#F04438` | Errors, destructive actions, failed send, offline error states | Use `#B42318` for small error text on light. |
| `color.semantic.error.700` | `#B42318` | Small error text on light backgrounds | — |
| `color.semantic.error.bg` | `#FDECEA` (light) / `#2E0E0B` (dark) | Error tint background | — |
| `color.semantic.info` | `#2E90FA` | Informational states, "new feature", informational banners | Use `#175CD3` for small info text on light. |
| `color.semantic.info.700` | `#175CD3` | Small info text on light backgrounds | — |
| `color.semantic.info.bg` | `#EAF2FE` (light) / `#0B1E3A` (dark) | Info tint background | — |

**Semantic discipline:** a colour means one thing. Green is success / delivered-and-read where specified — it is not also "online" in a different shade, and teal is the live/connected/AI accent, not a second green. Red is error / destructive only. Amber is warning only. Do not invent a new meaning for a semantic colour in a single screen.

### 6.3 Theme colour tokens — Light

| Token | Light value | Usage |
|---|---|---|
| `color.background.default` | `#F7F7FB` | App background (behind lists, behind the conversation list) |
| `color.background.chat` | `#F7F7FB` | Conversation background (before any wallpaper; wallpaper is a future option, §14.4) |
| `color.surface.default` | `#FFFFFF` | Cards, sheets, dialogs, app bar, input bar, list rows |
| `color.surface.elevated` | `#FFFFFF` | Elevated surfaces (dialogs, menus) — distinguished by shadow, not colour, in light theme |
| `color.surface.subtle` | `#F2F4F7` | Subtle fills: search field, pressed list row, skeleton base, chip background |
| `color.surface.brand-subtle` | `#EEEDFB` | Indigo tint: selected conversation, selected tab indicator wash |
| `color.surface.ai-subtle` | `#E6F7F5` | Teal tint: AI chat background accents, AI badge wash |
| `color.text.primary` | `#101828` | Primary text, headings, message text |
| `color.text.secondary` | `#344054` | Secondary text, timestamps (where specified), subtitles |
| `color.text.muted` | `#667085` | Muted text, placeholders, captions, metadata |
| `color.text.disabled` | `#98A2B3` | Disabled text |
| `color.text.on-brand` | `#FFFFFF` | Text on indigo primary buttons / brand surfaces |
| `color.text.on-dark` | `#FFFFFF` | Text on dark surfaces |
| `color.text.link` | `#4A4AC2` | Links (indigo 600 — meets contrast on white for link text) |
| `color.border.default` | `#EAECF0` | Default borders, dividers, card outlines |
| `color.border.strong` | `#D0D5DD` | Stronger borders: focused inputs, segmented controls |
| `color.border.brand` | `#5B5BD6` | Brand border: selected state, focused brand element |
| `color.icon.default` | `#475467` | Default icons |
| `color.icon.muted` | `#98A2B3` | Muted / decorative icons |
| `color.icon.on-brand` | `#FFFFFF` | Icons on brand surfaces |
| `color.bubble.own` | `#E3E1FA` | Own message bubble (light) — pale indigo tint, dark text |
| `color.bubble.own.text` | `#101828` | Text inside own bubble |
| `color.bubble.other` | `#FFFFFF` | Other person's message bubble (light) — white with border |
| `color.bubble.other.text` | `#101828` | Text inside other bubble |
| `color.bubble.ai` | `#E6F7F5` | AI / agent message bubble (light) — pale teal tint |
| `color.bubble.ai.text` | `#101828` | Text inside AI bubble |
| `color.bubble.system` | `#F2F4F7` | System / date-divider bubble (centred) |
| `color.overlay.scrim` | `rgba(16, 24, 40, 0.5)` | Modal scrim (dialogs, sheets) |
| `color.overlay.image` | `rgba(16, 24, 40, 0.35)` | Scrim over images (media viewer captions) |

> **Bubble colour rationale (recorded decision):** own bubbles are a pale indigo tint rather than solid indigo. This keeps message text dark-on-light (better contrast, easier long-form reading, and consistent with the calm brand), and reserves solid indigo for actions. Solid-indigo bubbles with white text are explicitly **not** the BlablaX style in v0.1.

### 6.4 Theme colour tokens — Dark

| Token | Dark value | Usage |
|---|---|---|
| `color.background.default` | `#0E1116` | App background |
| `color.background.chat` | `#0E1116` | Conversation background |
| `color.surface.default` | `#171B22` | Cards, sheets, dialogs, app bar, input bar, list rows |
| `color.surface.elevated` | `#1F242E` | Elevated surfaces (dialogs, menus, bottom sheets) — lighter than `surface.default` in dark theme |
| `color.surface.subtle` | `#1F242E` | Subtle fills: search field, pressed list row, skeleton base |
| `color.surface.brand-subtle` | `#23234D` | Indigo tint: selected conversation, selected tab wash (dark) |
| `color.surface.ai-subtle` | `#0E2E2B` | Teal tint: AI chat accents (dark) |
| `color.text.primary` | `#F2F4F7` | Primary text |
| `color.text.secondary` | `#D0D5DD` | Secondary text |
| `color.text.muted` | `#98A2B3` | Muted text, placeholders, captions |
| `color.text.disabled` | `#667085` | Disabled text |
| `color.text.on-brand` | `#FFFFFF` | Text on indigo primary buttons |
| `color.text.on-dark` | `#FFFFFF` | Text on dark surfaces |
| `color.text.link` | `#9D97E6` | Links in dark theme (indigo 300 — lighter for contrast on dark) |
| `color.border.default` | `#262D38` | Default borders, dividers |
| `color.border.strong` | `#363F4D` | Stronger borders |
| `color.border.brand` | `#7A72DB` | Brand border in dark (indigo 400 — lighter for visibility on dark) |
| `color.icon.default` | `#D0D5DD` | Default icons |
| `color.icon.muted` | `#667085` | Muted icons |
| `color.icon.on-brand` | `#FFFFFF` | Icons on brand surfaces |
| `color.bubble.own` | `#2E2E6B` | Own message bubble (dark) — deep indigo, light text |
| `color.bubble.own.text` | `#F2F4F7` | Text inside own bubble |
| `color.bubble.other` | `#1F242E` | Other person's bubble (dark) — elevated surface |
| `color.bubble.other.text` | `#F2F4F7` | Text inside other bubble |
| `color.bubble.ai` | `#123A35` | AI / agent bubble (dark) — deep teal |
| `color.bubble.ai.text` | `#F2F4F7` | Text inside AI bubble |
| `color.bubble.system` | `#1F242E` | System / date-divider bubble (dark) |
| `color.overlay.scrim` | `rgba(0, 0, 0, 0.6)` | Modal scrim (dark) |
| `color.overlay.image` | `rgba(0, 0, 0, 0.45)` | Scrim over images (dark) |

### 6.5 Status & presence colours

| Token | Light / Dark | Usage |
|---|---|---|
| `color.presence.online` | `#12B76A` / `#32D583` | Online dot. Green here means "online" only in the presence context; it is not a second success colour. |
| `color.presence.away` | `#F79009` / `#FDB022` | Away / idle (only if the product defines an away state; otherwise do not use). |
| `color.presence.offline` | `#98A2B3` / `#667085` | Offline / no presence shown. Absence of a dot is preferred to a grey dot; see §12.6. |
| `color.presence.dnd` | `#F04438` / `#F97066` | Do-not-disturb (only if defined in PRD; otherwise do not use). |
| `color.read.receipt` | `#00B8A9` / `#1FC2B4` | Read-receipt double tick (teal). Delivered (not yet read) is muted grey. See §12.3. |
| `color.typing.indicator` | `#98A2B3` / `#667085` | Typing-indicator dots. |

### 6.6 Colour usage rules

1. **Indigo is for brand and primary action.** One primary action per screen. If two buttons look equally important, one of them is wrong.
2. **Teal is for AI, live, and connected.** Teal marks: the AI badge, AI bubbles, read receipts, live-call indicators, and the "connected / live" state. Teal is never a generic accent or a second primary colour.
3. **Text contrast is non-negotiable.** Body text must meet WCAG 2.2 AA (§16). A colour combination that fails contrast is not a design choice; it is a defect. Verify every text/background pair at implementation (see §16.2 for the verification list).
4. **Do not use colour alone to convey meaning.** Every colour-coded state also has a text label, an icon, or a shape change (error = red **and** an icon **and** text; AI = teal **and** the word "AI"; unread = badge **and** bold text).
5. **Borders, not shadows, separate most content in light theme.** Shadows are reserved for elevation (§9). A card that needs a shadow to be seen as a card is probably the wrong component.
6. **No pure black (`#000000`) and no pure white text on pure black** in the dark theme. The darkest surface is `#0E1116`; text is `#F2F4F7`, not `#FFFFFF`, except on brand surfaces.

---

## 7. Typography

### 7.1 Typefaces

| Script | Typeface | Role | Source / licence note |
|---|---|---|---|
| Latin | **Inter** | All Latin UI text, numbers, and Latin brand-adjacent text | Open Font License (OFL). Variable font preferred in implementation so weights 400–700 are available from one file. |
| Arabic | **IBM Plex Sans Arabic** | All Arabic UI text | OFL. Preferred Arabic face: its x-height, stroke, and spacing pair well with Inter at the same nominal size, and it covers the Arabic glyph set BlablaX needs. |
| Arabic (fallback) | **Noto Sans Arabic** | Fallback if IBM Plex Sans Arabic is unavailable on a device or in a given weight | OFL. The fallback stack must be declared in code; it is not a second design choice. |
| Monospace (numbers / codes) | System monospace stack; tabular numerals from Inter where available | Verification codes, IDs, timestamps in admin, debug views | Never use monospace for body copy. |

**Font stack (implementation note):** the app must declare a single font family per locale that resolves Latin glyphs to Inter and Arabic glyphs to IBM Plex Sans Arabic, with Noto Sans Arabic as the Arabic fallback. Mixed-script strings (for example an Arabic sentence containing a Latin name or a number) must render each script in its own face without the developer having to split the string. If the Flutter implementation cannot do this cleanly with one family, the font-family resolution is an implementation task to be solved before any screen ships — it is not acceptable for Arabic text to fall back to a default system font that breaks the scale below.

**What Inter is not:** Inter is the UI typeface. It is not the wordmark (§4.1). Do not set the wordmark in Inter.

### 7.2 Type scale — Latin (Inter)

Sizes are in sp (Flutter) / pt (iOS) — the same numeric value is used in this document for both. Line height is given as a multiple of font size and as an absolute value for the base size; implementers must use the multiple, not a fixed pixel height, so Dynamic Type (§16.6) scales correctly.

| Token | Size | Weight | Line height (×) | Line height (px at base) | Tracking | Usage |
|---|---|---|---|---|---|---|
| `type.display.lg` | 32 | 700 Bold | 1.25 | 40 | −0.5% | Welcome / splash headline, one per screen max |
| `type.display.md` | 28 | 700 Bold | 1.29 | 36 | −0.5% | Large empty-state headline, onboarding headline |
| `type.headline.lg` | 24 | 700 Bold | 1.33 | 32 | 0% | Screen titles in large app bars, section heroes |
| `type.headline.md` | 20 | 700 Bold | 1.40 | 28 | 0% | Dialog titles, sheet titles |
| `type.headline.sm` | 18 | 600 SemiBold | 1.44 | 26 | 0% | Card titles, group/channel names in headers |
| `type.title.lg` | 17 | 600 SemiBold | 1.41 | 24 | 0% | App-bar title, conversation name in header |
| `type.title.md` | 16 | 600 SemiBold | 1.50 | 24 | 0% | List section headers, settings section titles |
| `type.title.sm` | 15 | 600 SemiBold | 1.47 | 22 | 0% | Subsection titles, chip labels (semibold) |
| `type.body.lg` | 17 | 400 Regular | 1.53 | 26 | 0% | Message text (primary), long-form reading |
| `type.body.md` | 16 | 400 Regular | 1.50 | 24 | 0% | Message text (compact / dense lists), body copy |
| `type.body.sm` | 15 | 400 Regular | 1.47 | 22 | 0% | Secondary body, conversation preview, settings descriptions |
| `type.body.sm.semibold` | 15 | 600 SemiBold | 1.47 | 22 | 0% | Unread conversation preview, emphasised body |
| `type.label.lg` | 15 | 600 SemiBold | 1.33 | 20 | 0% | Primary button label |
| `type.label.md` | 14 | 600 SemiBold | 1.43 | 20 | 0% | Secondary button label, tab label, chip label |
| `type.label.sm` | 13 | 600 SemiBold | 1.38 | 18 | 0% | Small button label, badge label |
| `type.caption.md` | 13 | 400 Regular | 1.38 | 18 | 0% | Timestamps, metadata, captions under media |
| `type.caption.sm` | 12 | 400 Regular | 1.33 | 16 | 0% | Footnotes, helper text, legal text |
| `type.overline` | 11 | 600 SemiBold | 1.45 | 16 | +4% (letter-spaced) | Eyebrows / section kickers only; never for body text; always uppercase in Latin, never in Arabic (see §7.3) |

**Notes on the scale:**

- Message text is `body.lg` (17) by default. This is deliberate: messaging is the product, and message text is the most-read text in the app. Do not shrink it to fit more messages on screen.
- Timestamps and metadata are `caption.md` (13) minimum. Nothing in the product UI is set below 11 sp, and 11 sp is reserved for the overline style only.
- Bold (700) is for display and headlines only. In body text, emphasis is 600 SemiBold, not 700, and not italics (italics are not used in the UI; emphasis in Arabic must not rely on italics either — see §7.3).

### 7.3 Type scale — Arabic (IBM Plex Sans Arabic)

Arabic needs more vertical room than Latin at the same nominal size: diacritics, tall ascenders, and the joining forms of the script require a looser line height, and some weights render heavier than their Latin equivalents. The table below is the **same nominal sizes** as Latin, with **adjusted line heights and weights**. Do not use the Latin line heights for Arabic text.

| Token (Arabic) | Size | Weight | Line height (×) | Line height (px at base) | Notes |
|---|---|---|---|---|---|
| `type.display.lg` | 32 | 700 Bold | 1.45 | 46 | Arabic display needs the loosest leading in the scale. |
| `type.display.md` | 28 | 700 Bold | 1.50 | 42 | — |
| `type.headline.lg` | 24 | 700 Bold | 1.50 | 36 | — |
| `type.headline.md` | 20 | 700 Bold | 1.55 | 31 | — |
| `type.headline.sm` | 18 | 600 SemiBold | 1.60 | 29 | — |
| `type.title.lg` | 17 | 600 SemiBold | 1.60 | 27 | — |
| `type.title.md` | 16 | 600 SemiBold | 1.65 | 26 | — |
| `type.title.sm` | 15 | 600 SemiBold | 1.65 | 25 | — |
| `type.body.lg` | 17 | 400 Regular | 1.75 | 30 | Message text in Arabic. The 1.75 multiple is a requirement, not a suggestion — tighter leading clips diacritics and harms legibility. |
| `type.body.md` | 16 | 400 Regular | 1.75 | 28 | — |
| `type.body.sm` | 15 | 400 Regular | 1.75 | 26 | — |
| `type.label.lg` | 15 | 600 SemiBold | 1.60 | 24 | Button labels in Arabic. |
| `type.label.md` | 14 | 600 SemiBold | 1.60 | 22 | — |
| `type.label.sm` | 13 | 600 SemiBold | 1.60 | 21 | — |
| `type.caption.md` | 13 | 400 Regular | 1.60 | 21 | Timestamps in Arabic. |
| `type.caption.sm` | 12 | 400 Regular | 1.60 | 19 | — |
| `type.overline` | — | — | — | — | **Do not use the overline style in Arabic.** Letter-spaced uppercase has no Arabic equivalent; an Arabic "overline" is a 600-weight, brand-coloured label at `label.sm` size, in normal case. Do not fake it with tracking or with Latin-style small caps. |

**Arabic-specific rules:**

1. **Line height is script-dependent.** The implementation must apply the Arabic line-height multiples whenever the text's locale is Arabic, even inside a mixed-script paragraph. A single global line height for both scripts will either clip Arabic or waste space in Latin; neither is acceptable.
2. **Weights:** Arabic 700 can look heavier than Latin 700. If IBM Plex Sans Arabic Bold renders too heavy at display sizes in QA, the approved adjustment is to use 600 for Arabic display/headlines — decided in QA, recorded in §21, and applied consistently. Do not mix 700 Latin and 600 Arabic headlines ad hoc per screen.
3. **No italics, no fake bold.** Arabic has no italic form. Do not synthesise oblique or bold in code. Emphasis in Arabic is weight (600) or colour, never slant.
4. **Numerals:** Arabic UI text uses Western Arabic numerals (0–9) by default in BlablaX v0.1, matching the locale's common messaging-app usage and keeping phone numbers, times, and codes unambiguous. Eastern Arabic numerals (٠–٩) are **not** used in v0.1; supporting them as a user preference is an open decision (§21). See also §15.4.
5. **Diacritics (tashkeel):** UI copy is written without diacritics, as is normal for interface Arabic. If a future feature needs diacritics (for example a learning or religious-content context), the line heights above must be re-verified, because diacritics need still more vertical room.
6. **Line length:** Arabic message bubbles and body copy follow the same max-width rules as Latin (§8.3). Arabic words are longer on average; do not compensate by shrinking the font.

### 7.4 Text styles in use (summary for implementers)

| Element | Latin | Arabic |
|---|---|---|
| Message text | `body.lg` / 17 / 400 / 1.53 | `body.lg` / 17 / 400 / 1.75 |
| Conversation preview | `body.sm` / 15 / 400 / 1.47 | `body.sm` / 15 / 400 / 1.75 |
| Conversation name (list) | `title.sm` / 15 / 600 / 1.47 | `title.sm` / 15 / 600 / 1.65 |
| Timestamp | `caption.md` / 13 / 400 / 1.38 | `caption.md` / 13 / 400 / 1.60 |
| App-bar title | `title.lg` / 17 / 600 / 1.41 | `title.lg` / 17 / 600 / 1.60 |
| Button (primary) | `label.lg` / 15 / 600 / 1.33 | `label.lg` / 15 / 600 / 1.60 |
| Input placeholder | `body.md` / 16 / 400 / 1.50, `color.text.muted` | `body.md` / 16 / 400 / 1.75, `color.text.muted` |
| Error / helper text | `caption.md` / 13 / 400 / 1.38 | `caption.md` / 13 / 400 / 1.60 |

---

## 8. Spacing, Layout & Grid

### 8.1 Spacing tokens (4 / 8 pt grid)

All spacing is a multiple of 4. The 8 pt grid is the primary rhythm; 4 pt values exist for tight, internal spacing (icon-to-text, badge padding). Do not use 2, 6, 10, or other off-grid values.

| Token | Value | Typical use |
|---|---|---|
| `space.0` | 0 | No gap / flush |
| `space.1` | 4 | Icon-to-label gap, badge internal padding (vertical), tight inline gap |
| `space.2` | 8 | Default gap between related elements, chip internal padding, button icon-to-label |
| `space.3` | 12 | Gap between a label and its control, card internal padding (compact), list-row internal gap |
| `space.4` | 16 | **Base unit.** Screen edge padding (mobile), gap between sections, card padding, input padding |
| `space.5` | 20 | Gap between a section and the next, dialog content padding (vertical) |
| `space.6` | 24 | Section spacing, sheet padding, large card padding |
| `space.8` | 32 | Major section break, empty-state vertical rhythm |
| `space.10` | 40 | Screen-level vertical spacing (onboarding, empty states) |
| `space.12` | 48 | Large screen-level spacing, hero spacing |
| `space.16` | 64 | Splash / welcome vertical spacing only |
| `space.20` | 80 | Reserved for large-format / web hero spacing; do not use on mobile |

### 8.2 Layout — mobile

| Rule | Value |
|---|---|
| Screen edge padding (mobile) | 16 (`space.4`) left/right. Content never touches the screen edge except full-bleed media and dividers. |
| Safe area | Respect the OS safe area on all sides (notch, home indicator, navigation bar). Content padding is **in addition to**, not instead of, the safe area. |
| App-bar height | 56 (compact) / 64 (with subtitle). See §12.10. |
| Bottom navigation height | 64 + safe-area bottom inset. See §12.9. |
| Message input bar | Minimum height 56; grows with text to a maximum of 5 lines, then scrolls internally. See §12.3. |
| List-row height | Minimum 64 for conversation rows; 56 for settings rows; 48 for dense rows (admin only). Touch target is 44 minimum in all cases (§16.3) — row height and touch target are not the same thing, and a 48 row must still offer a 44 target. |
| Content max width (mobile) | Full width minus 16 padding. No artificial narrow column on phones. |

### 8.3 Layout — web & admin dashboard

| Rule | Value |
|---|---|
| Web app (Flutter web) | Content max width 1120; centred. Conversation list column 320–360; conversation pane flexible. Below 1024 width, the web app collapses to a single-pane mobile-like layout (list **or** conversation, not both). |
| Admin dashboard | Content max width 1280; left navigation 240 (collapsible to 72 icon-only); content padding 24 (`space.6`); cards in a 12-column grid with 24 gutters on desktop, 16 on smaller widths. |
| Message bubble max width | 75% of the conversation pane on mobile; 65% on web/desktop. A bubble wider than this is hard to scan and to attribute to a sender. Long URLs and code (if supported) wrap or scroll horizontally inside the bubble — they never widen it. |
| Breakpoints (web / admin) | `sm` < 640, `md` 640–1023, `lg` 1024–1439, `xl` ≥ 1440. These are layout breakpoints, not device detections. |

### 8.4 Grid (admin & web only)

- 12-column grid, 24 gutter (`space.6`), 24 outer margin on desktop; 16 gutter/margin below `lg`.
- Cards align to the grid; do not centre a single card in a 12-column grid with arbitrary margins.
- Mobile does not use a column grid; it uses the 16 edge padding and the spacing tokens above.

---

## 9. Radius, Elevation & Opacity

### 9.1 Radius tokens

| Token | Value | Usage |
|---|---|---|
| `radius.none` | 0 | Full-bleed images, dividers, table-like admin rows |
| `radius.xs` | 4 | Badges (small), focus-ring companion shapes, tiny chips |
| `radius.sm` | 8 | Text fields, chips, small cards, image thumbnails, segmented controls |
| `radius.md` | 12 | Cards, dialogs (small), menus, message bubbles (see note), toasts |
| `radius.lg` | 16 | Large cards, bottom sheets (top corners only), media viewer controls |
| `radius.xl` | 20 | Hero cards, onboarding illustrations' containers |
| `radius.full` | 999 | Avatars, pills, circular icon buttons, unread-count badges, switches (track), FAB-adjacent circular buttons |
| `radius.bubble` | 16, with one corner 4 | Message bubbles: all corners 16 except the corner nearest the sender's side, which is 4 (the "tail" corner). Own bubbles: bottom-start corner is 4 in LTR (bottom-right); mirrored in RTL. Other/AI bubbles: bottom-end corner is 4 in LTR (bottom-left); mirrored in RTL. See §12.3 for the full bubble spec. |

**Radius rule:** radius increases with the size of the surface. A small control (field, chip) is 8; a card is 12; a sheet is 16. Do not put a 20 radius on a button or a 4 radius on a dialog.

### 9.2 Elevation / shadow tokens

Shadows are subtle and used sparingly. In light theme, elevation is expressed by shadow; in dark theme, elevation is expressed primarily by a lighter surface colour (`surface.elevated`) plus a subtler shadow. A dark-theme shadow that is as strong as the light-theme shadow looks wrong.

**Light theme:**

| Token | Shadow | Usage |
|---|---|---|
| `elevation.0` | none | Flat surfaces, list rows, dividers |
| `elevation.1` | `0 1px 2px rgba(16,24,40,0.06), 0 1px 3px rgba(16,24,40,0.08)` | Cards, raised buttons (resting), search field |
| `elevation.2` | `0 2px 4px rgba(16,24,40,0.06), 0 4px 8px rgba(16,24,40,0.08)` | Menus, popovers, hovered cards |
| `elevation.3` | `0 4px 8px rgba(16,24,40,0.08), 0 8px 16px rgba(16,24,40,0.10)` | Bottom sheets, dialogs |
| `elevation.4` | `0 8px 16px rgba(16,24,40,0.10), 0 16px 32px rgba(16,24,40,0.12)` | Modals, media viewer, FAB |

**Dark theme:**

| Token | Shadow | Usage |
|---|---|---|
| `elevation.0` | none | Flat surfaces |
| `elevation.1` | `0 1px 2px rgba(0,0,0,0.30)` | Cards (plus `surface.elevated` where appropriate) |
| `elevation.2` | `0 2px 6px rgba(0,0,0,0.35)` | Menus, popovers |
| `elevation.3` | `0 4px 12px rgba(0,0,0,0.40)` | Bottom sheets, dialogs |
| `elevation.4` | `0 8px 24px rgba(0,0,0,0.50)` | Modals, media viewer |

**Elevation rules:**

1. A surface has **one** elevation level. Do not stack a shadowed card on a shadowed container.
2. Message bubbles have **no shadow** (`elevation.0`). They are distinguished by colour and border, not by floating above the background.
3. The app bar has **no shadow**; it is separated by a 1 px border (`border.default`) or, on scroll, by `elevation.1`. Pick one mechanism per theme and use it consistently.
4. The bottom navigation has a 1 px top border in light theme; in dark theme it uses `surface.elevated` plus a top border.

### 9.3 Opacity tokens

| Token | Value | Usage |
|---|---|---|
| `opacity.disabled` | 0.38 | Disabled text, icons, and controls (combined with the disabled colour tokens; do not rely on opacity alone) |
| `opacity.hover` | 0.08 | Hover overlay (web/desktop) — an 8% black (light) / white (dark) overlay on the surface |
| `opacity.pressed` | 0.12 | Pressed overlay |
| `opacity.focus-ring` | 1.0 (solid ring) | Focus ring is a solid 2 px ring, not a translucent wash — see §16.4 |
| `opacity.scrim` | 0.50 (light) / 0.60 (dark) | Modal scrim — see `color.overlay.scrim` (§6.3/§6.4) |
| `opacity.divider` | 1.0 (solid `border.default`) | Dividers are solid 1 px lines, not translucent |
| `opacity.skeleton` | shimmer between `surface.subtle` and `surface.default` | Skeleton loading — see §12.21 |

---

## 10. Motion Tokens

Motion is functional: it shows where something came from, where it went, and whether an action succeeded. It is never decoration for its own sake.

| Token | Value | Usage |
|---|---|---|
| `motion.duration.instant` | 0 ms | Immediate state changes that must not animate (theme switch of text colour is instant; the surface cross-fade, if any, is separate) |
| `motion.duration.fast` | 100 ms | Micro-feedback: button press scale, icon state change, checkbox/switch toggle |
| `motion.duration.base` | 200 ms | Standard: list-row press, chip select, tab switch, tooltip, snackbar entrance |
| `motion.duration.medium` | 300 ms | Sheets, dialogs, menus, navigation transitions, message send |
| `motion.duration.slow` | 450 ms | Large transitions: screen-to-screen (web), media viewer open/close, onboarding page change |
| `motion.duration.typing` | 600 ms (loop) | Typing-indicator dot cycle (staggered, see §17) |
| `motion.easing.standard` | `cubic-bezier(0.2, 0.0, 0.0, 1.0)` (ease-out, decelerating) | Default for entrances and most transitions. Elements arrive quickly and settle gently. |
| `motion.easing.emphasised` | `cubic-bezier(0.05, 0.7, 0.1, 1.0)` | Large surfaces: sheets, dialogs, media viewer. |
| `motion.easing.exit` | `cubic-bezier(0.3, 0.0, 0.8, 0.15)` (accelerating) | Exits: dialogs, menus, toasts leaving. Exits are slightly faster than entrances. |
| `motion.easing.linear` | `linear` | Progress indicators, shimmer, typing dots only. Never for entrances. |

**Motion rules:**

1. **Duration cap:** no interface animation exceeds 450 ms except a deliberate, user-initiated media-viewer transition. If a transition feels like it needs longer, the transition is wrong, not the duration.
2. **One thing moves at a time (per interaction).** A dialog opens (one motion); its contents do not also stagger in. Staggered entrances are reserved for onboarding illustrations and are not used in messaging.
3. **Reduced motion is mandatory** (§16.5): when the OS requests reduced motion, all durations collapse to `instant` (0 ms) except opacity fades of ≤ 100 ms, and no element translates, scales, or rotates.
4. **Do not animate colour alone as feedback.** A button press needs a scale/opacity change as well as a colour change, so the feedback is perceivable without colour vision.

---

## 11. Iconography & Imagery

### 11.1 Icons

- **Style:** outlined, 1.75 px stroke, round caps and joins, 24 × 24 grid, optical size 24. Filled variants are used **only** for a selected state (for example the selected bottom-nav icon) and for the send button when it is active. Do not mix outlined and filled icons for the same meaning on one screen.
- **Sizes:** 16 (inline / small), 20 (list-row accessory, chip), 24 (default, app bar, input bar), 28 (empty-state accent, large controls), 32 (onboarding / hero only).
- **Colour:** icons use `color.icon.default` by default, `color.icon.muted` for decorative/accessory icons, and `color.icon.on-brand` on brand surfaces. An icon's colour must meet 3:1 contrast against its background (WCAG non-text contrast, §16).
- **Icon set (specification):** BlablaX uses a single, consistent icon set across all platforms. The set is **not** specified by name in v0.1 (choosing between a licensed set and custom-drawn icons is an open decision — see §21). Whatever set is chosen must: cover all icons in the component specs (§12), provide outlined + filled pairs, provide RTL-mirrored variants where required (§15.2), and be licensed for commercial use. Do not mix two icon sets in the product.
- **Do not use emoji as icons.** Do not use a competitor's distinctive icon (for example a copied send-plane or phone glyph traced from another app) — draw or license the icon; do not trace.
- **Icon + label:** an icon that performs an action must have an accessible label (§16.4) even if no visible label is shown. An icon that is purely decorative must be hidden from screen readers.

### 11.2 Imagery & illustration

- **Photography (avatars, media):** user-provided. The system does not impose a filter or treatment on user photos. Avatar fallbacks are initials on a solid tint (see §12.6).
- **Illustration:** empty states and onboarding use a single illustration style: flat, two-colour (indigo + teal on the theme surface), geometric, no gradients, no faces with detailed features, no text inside the illustration. Illustrations are **not** specified as finished assets in v0.1; the style above is the brief for the illustrator. Do not ship a stock illustration that does not match this style.
- **No stock photos** in the product UI (onboarding, empty states, About). If a future marketing surface needs photography, it is a separate brief.

### 11.3 Avatars — visual treatment (see also §12.6)

- Circular (`radius.full`), initials in 600 weight, white text on a solid tint drawn from a fixed palette of 8 tints (indigo, teal, and six muted companions — plum, slate-blue, moss, ochre, rose, slate — all at a saturation that keeps white initials legible). The tint is assigned deterministically from the user/group ID so it is stable across sessions. Do not assign tints randomly per render.
- Group avatars: a 2 × 2 grid of the first four members' initials (or a single group icon if the group has a photo). Channel/community avatars: a single glyph or photo, never a 2 × 2 grid.
- The BlablaX / AI avatar is the BlablaX mark (§4), not a human face and not a generic robot face.

---

## 12. Components

> **Status note for this whole section:** each component below is a **specification** — anatomy, states, variants, sizes, and behaviour to be built against. No component has been implemented, and no screenshot, Storybook entry, or widget exists for any of them yet. Measurements are in dp/sp (Flutter logical pixels). Where a behaviour depends on a backend state (delivery, read receipts, encryption, AI labelling), the component spec states what must be shown; the source of that state is defined in `API_SPEC.md` / `ARCHITECTURE.md`, not here.

**General component rules (apply to all of §12):**

1. Every interactive component has a **minimum touch target of 44 × 44** (§16.3), even if its visible size is smaller. Padding, not a smaller target, makes up the difference.
2. Every component has a **focus state** (keyboard / switch-control) that is visible and distinct from hover (§16.4).
3. Every component has a **disabled state** that is visibly disabled (colour + opacity) and is not focusable.
4. Text inside components uses the type scale in §7. No component invents a font size.
5. Components use tokens (§5–§10), never hard-coded values.

### 12.1 Buttons

**Variants:**

| Variant | Anatomy | Usage |
|---|---|---|
| **Primary** | Solid indigo `#5B5BD6` background, white (`color.text.on-brand`) label in `label.lg`, 8 px radius, `elevation.1` at rest. Optional leading icon (20 px, white). | The single primary action per screen: "Continue", "Send" (in forms), "Create group", "Save". |
| **Secondary** | Transparent background, 1 px `border.strong` border, `color.text.primary` label, 8 px radius. | Secondary actions alongside a primary: "Cancel", "Back" (where a button, not a system back, is needed). |
| **Tertiary / text** | No background, no border, indigo `color.text.link` label. | Low-emphasis actions inside a screen: "Resend code", "Learn more", "Change". |
| **Destructive** | Solid error `#F04438` background, white label — **or** tertiary-destructive (no background, error-red label) for in-dialog destructive actions. The solid variant is for the final confirmation only; the tertiary variant is for the trigger inside a sheet/dialog. | "Delete chat", "Remove member", "Leave group" (final confirmation). |
| **Icon button** | 40 × 40 visible, 44 × 44 target, `radius.full`, icon 24 in `color.icon.default`; hover/pressed uses `surface.subtle` wash. | App-bar actions, input-bar accessories (attach, camera, mic), message actions. |
| **Floating action button (FAB)** | 56 × 56, `radius.full`, solid indigo, white icon, `elevation.4`. One per screen, maximum. | "New chat" on the Chats tab (mobile). Not used on web (web uses a "New chat" button in the list header) or in the admin dashboard. |

**Sizes:**

| Size | Height | Padding (horizontal) | Label | Icon |
|---|---|---|---|---|
| Large | 52 | 24 | `label.lg` (15) | 20 |
| Medium (default) | 44 | 20 | `label.lg` (15) | 20 |
| Small | 36 | 16 | `label.md` (14) | 16 |
| Compact (in rows) | 32 | 12 | `label.sm` (13) | 16 |

**States:**

| State | Primary | Secondary | Tertiary |
|---|---|---|---|
| Rest | Indigo 500, `elevation.1` | Border strong, transparent | Transparent, link colour |
| Hover (web/desktop) | Indigo 600, `elevation.1` | `surface.subtle` fill | Indigo 100 wash (`color.indigo.100`) |
| Pressed | Indigo 700, `elevation.0`, scale 0.98 (`motion.duration.fast`) | `surface.subtle` fill, border strong | Indigo 100 wash |
| Focused | 2 px focus ring in indigo 400 offset 2 px outside the button + rest state | Same ring | Same ring |
| Disabled | Indigo 500 at `opacity.disabled` (0.38), no elevation, label at disabled opacity | Border `border.default`, label `color.text.disabled` | Label `color.text.disabled` |
| Loading | Label replaced by a 20 px circular progress indicator (white on primary, indigo on secondary) + the label text retained but dimmed where space allows; button is not tappable; width does not change when entering loading (reserve the space). | Same, with indigo spinner | Same |

**Rules:**

- A primary button's label is a verb ("Continue", "Create", "Save", "Send"), never a noun alone and never "OK" except in a purely informational dialog.
- Buttons are full-width on mobile forms (auth, onboarding) and auto-width (content + padding) elsewhere. Two buttons side-by-side on mobile split the width equally with an 8 gap.
- Never use the gradient for a button (§6.1).
- A destructive action is never the primary button on a screen; it is a tertiary-destructive or a secondary button until the confirmation dialog, where it becomes the solid destructive button.

### 12.2 Text Fields

**Anatomy:** label (above, `label.md`, `color.text.secondary`) — or floating label where specified — input area (56 height default, 44 compact), text in `body.md`, placeholder in `color.text.muted`, leading/trailing icon slot (20 px), helper text below (`caption.md`, muted), error text below (`caption.md`, error colour + error icon 16).

**Variants:**

| Variant | Anatomy | Usage |
|---|---|---|
| **Outlined (default)** | 1 px `border.strong` border, `radius.sm` (8), `surface.default` fill, 16 horizontal padding. | All forms: name, phone, search (see also §12.16), settings inputs. |
| **Filled** | `surface.subtle` fill, no border, `radius.sm`. | Search field, message input (see §12.3 input bar). |
| **Underline** | Bottom border only, no fill, no radius. | Admin dashboard dense forms only. Not used on mobile. |
| **Multiline** | Outlined/filled, grows to a max height, then scrolls internally. | Message composer, group description, agent instructions. |
| **OTP / code** | 6 boxes, each 48 × 56, `radius.sm`, centred digit in `title.lg`, auto-advance on entry, paste fills all boxes. | Verification-code entry (auth). See §13.2. |

**States:**

| State | Border / fill | Text | Helper |
|---|---|---|---|
| Rest | `border.strong` / `surface.default` | `color.text.primary` | Muted helper |
| Hover (web) | `border.strong` darkens to `color.text.muted` | — | — |
| Focused | 2 px `border.brand` border (or 1 px border + 2 px indigo focus ring at 20% opacity outside) | — | Helper remains; label (if floating) moves up and becomes indigo |
| Filled (has value) | Same as rest; clear (×) button appears at the trailing edge where specified | — | — |
| Error | 2 px error border, error icon at trailing edge, error text below | Text unchanged | Error text replaces helper text; both are never shown at once |
| Disabled | `surface.subtle` fill, `border.default`, text `color.text.disabled`, not focusable | — | Helper remains, muted |
| Read-only | Same as disabled visually but focusable for selection/copy where the value matters (for example a user ID in admin) | — | — |

**Rules:**

- Labels are always visible (above the field) in forms. Placeholder text is **not** a substitute for a label. The only exception is the message composer and search, where the purpose is obvious from context and the placeholder ("Message…", "Search…") is the label in practice — and even there the field must have an accessible label (§16.4).
- Error messages name the problem and the fix: "Enter a valid phone number, including the country code." Not "Invalid input."
- Password / sensitive fields have a show/hide toggle (eye icon) at the trailing edge; the toggle is an icon button with an accessible label ("Show password" / "Hide password").
- Input height: 56 default. Do not use a 40-high text field on mobile — it fails the touch-target and legibility requirements.
- Autocapitalisation, keyboard type, and autofill hints are set per field (phone → phone keyboard; email → email keyboard; code → numeric). These are implementation requirements, recorded here so they are not forgotten.

### 12.3 Chat Bubbles, Message List & Message Input

This is the core of the product. The spec below is deliberately detailed; deviations here are the most visible kind of defect.

#### 12.3.1 Chat bubbles — anatomy

A bubble contains, in order: **sender name** (group / channel only, `label.sm` 600, coloured by sender tint — see below), **message text** (`body.lg`), **attachments** (image, file, voice — see §12.3.4), **reply quote** (if a reply — a 3 px indigo/teal left bar + quoted text in `caption.md`, muted, truncated to 2 lines), **reactions** (if any — a pill below the bubble, see §12.3.5), and a **status row** (own messages only: time `caption.md` muted + delivery/read ticks; other messages: time only).

| Property | Own | Other | AI / agent |
|---|---|---|---|
| Background | `color.bubble.own` (pale indigo, light / deep indigo, dark) | `color.bubble.other` (white / elevated) | `color.bubble.ai` (pale teal / deep teal) |
| Text | `color.bubble.own.text` | `color.bubble.other.text` | `color.bubble.ai.text` |
| Border | None (light) / 1 px `border.default` (dark, where needed for separation) | 1 px `border.default` (light) / none (dark) | 1 px teal 200 / dark teal border at 20% — subtle, not a heavy outline |
| Radius | 16, bottom-start corner 4 (LTR: bottom-right; RTL: mirrored) | 16, bottom-end corner 4 (LTR: bottom-left; RTL: mirrored) | 16, bottom-end corner 4, same as Other |
| Alignment | End (right in LTR, left in RTL) | Start (left in LTR, right in RTL) | Start, same as Other |
| Max width | 75% of pane (mobile), 65% (web) | Same | Same |
| Avatar | Not shown on the bubble (shown in the list header / group sender row only) | Sender avatar 28 px shown only in groups, to the start of the bubble | AI/agent avatar 28 px (BlablaX mark or agent avatar) shown to the start of the bubble |

**Sender-name colours (groups):** each sender is assigned a colour from a fixed set of 8 muted tones (indigo, teal, plum `#6941C6`, moss `#027A48`, ochre `#B54708`, rose `#C01048`, slate-blue `#175CD3`, slate `#344054`), assigned deterministically from the sender ID. The colour is used **only** for the sender name in groups; it is never used for the bubble background. In dark theme the same hues are lightened one step for contrast. Sender-name colour must meet 4.5:1 against the bubble background for the size used — verify in QA; if a tone fails, it is removed from the set.

**System messages & date dividers:** centred, `color.bubble.system` background, `radius.full`, `caption.md` muted text, padding 6 vertical / 12 horizontal. Examples: "Today", "Yesterday", "1 December 2026", "Messages are end-to-end encrypted." (the E2EE notice appears once, at the start of an encrypted conversation — see §12.3.3). System messages are never in a chat bubble and never aligned to a side.

#### 12.3.2 E2EE badge

- **Placement:** in the conversation header (app bar subtitle area) and in the one-time system message at the start of an encrypted conversation. **Not** on every bubble.
- **Anatomy:** a 16 px lock icon + the text "End-to-end encrypted" in `caption.md`, `color.text.muted`, in the header subtitle; in the system message, the lock icon + the sentence "Messages are end-to-end encrypted. No one outside this chat can read them." (draft copy — see §18).
- **States:** encrypted (lock, as above); not encrypted (no badge, and the header must not imply encryption — silence, not a "not encrypted" warning, in v0.1, unless the PRD defines a not-encrypted state for a specific conversation type); verification state (verified identity — a checkmark next to the lock, only when the verification state is actually verified per `ARCHITECTURE.md`; unverified is not badged as verified).
- **Rule:** the badge must correspond to a real state. A conversation whose encryption state is unknown must not show the badge.

#### 12.3.3 AI / agent badge

- **Placement:** (a) on the AI/agent bubble itself — a small pill at the top-start of the bubble: teal dot (6 px) + "AI" in `label.sm` 600, teal 700 on light / teal 300 on dark, on the `ai-subtle` tint; (b) in the conversation header for AI chats — "AI Assistant" / agent name + an "AI" badge; (c) in the conversation list — an "AI" badge on the row (see §12.5).
- **Anatomy:** pill, `radius.full`, padding 4 vertical / 8 horizontal, teal tint background, teal text, no border. The word is always "AI" (Latin) in v0.1, in both locales, because it is a recognised abbreviation; the Arabic UI must not translate it to a word that could be confused with a person's name. A longer label ("AI Assistant", "AI Agent") is used in headers where space allows.
- **Agent vs. assistant:** an **assistant** (the built-in BlablaX AI chat) is labelled "AI Assistant". An **agent** (a user-configured or third-party agent) is labelled with its name + "Agent" + the AI badge. The distinction is in the label, not in the colour.
- **Streaming state:** while an AI reply is streaming, the bubble shows the partial text + a three-dot typing indicator in teal at the end of the text, and a "Stop" (text button) action in the input area. The bubble is not marked "delivered" or "read" — AI messages have no delivery/read ticks.
- **Rule:** an AI message is never presented as if a human wrote it. The badge, the bubble tint, and the avatar (BlablaX mark / agent avatar) must all agree. If any one of them is missing, the message is mislabelled.

#### 12.3.4 Attachments inside bubbles

| Type | Spec |
|---|---|
| Image | Max 280 × 280 (mobile) in the bubble, `radius.md` (12), tap to open the media viewer (§12.18). Caption (if any) below the image in `body.md`. Loading: skeleton (§12.21) in the image frame. Failed: error state with a retry icon (see §18). |
| Video | Thumbnail + duration badge (bottom-end, black 60% scrim, white `caption.sm`), play icon centred (40 px circle, white 90%). Tap opens the media viewer. |
| Voice message | A voice row inside the bubble: play/pause button (32 px circle, indigo), waveform (see below), duration `caption.md`. Waveform: 24 bars, heights from the audio envelope, indigo for played portion, muted for unplayed. |
| File | A file row: file-type icon (32 px, `surface.subtle` background, `radius.sm`), file name (`body.sm` 600, truncated to 1 line), file size (`caption.md`, muted), download / open action. |
| Link preview | A card inside the bubble: title (`body.sm` 600, 2 lines max), description (`caption.md`, 2 lines max), domain (`caption.sm`, muted), thumbnail (right/start, 64 × 64, `radius.sm`) where available. The preview is generated from the link; if generation fails, the link is shown as plain text with link styling. |
| Location / contact (if supported) | A card with a static map thumbnail or contact row. **Status: not specified in v0.1 beyond this row.** Whether location/contact sharing ships in Phase 2 is a PRD decision; do not design further detail here. |

#### 12.3.5 Reactions, replies, and message actions

- **Reactions:** long-press (mobile) / hover + reaction button (web) opens a reaction picker (6 emoji + a "+" for the full picker — the picker contents are a PRD decision; the UI is a horizontal row of 36 px emoji buttons in a `surface.elevated` card, `radius.lg`, `elevation.2`). A reacted message shows a pill below the bubble: the emoji (16 px) + count (`label.sm`), `surface.default` background, 1 px border, `radius.full`. Tapping the pill shows who reacted (a sheet listing names). A user's own reaction is highlighted with an indigo border.
- **Reply:** swipe right (mobile, in LTR; swipe direction mirrors in RTL — see §15) or "Reply" in the message menu. The composer shows a reply preview bar above the input (quoted text, sender name, a close ×). Sending attaches the quote to the new bubble (§12.3.1).
- **Message menu (long-press / right-click):** a menu (`surface.elevated`, `radius.md`, `elevation.2`) with: Reply, React, Forward, Copy, (AI messages: "Regenerate" where applicable), Select, Delete (destructive, red). Menu items are 44 high, icon 20 + label `body.sm`. Delete is separated by a divider and is always last.
- **Selection mode:** tapping "Select" (or long-pressing a second message) enters selection mode: the app bar becomes a selection app bar ("3 selected", close ×, actions: forward, delete, copy where applicable). Selected bubbles get an indigo 2 px border + a check circle at the start. Exiting selection mode restores the normal app bar.

#### 12.3.6 Message list (the conversation view)

- **Structure:** a vertically scrolling list, newest at the bottom, with date dividers (§12.3.1), system messages, and a "scroll to bottom" button (40 px circle, `surface.elevated`, `elevation.2`, down-arrow icon) that appears when the user has scrolled up more than one screen and there are unread/new messages below.
- **Grouping:** consecutive messages from the same sender within 5 minutes are grouped: the sender name and avatar appear only on the first message of the group; subsequent bubbles have 2 px vertical gap (vs. 8 px between groups). Own messages are never grouped with another sender's.
- **Timestamps:** shown on each bubble's status row (own) or below the bubble on hover/long-press (other, web) — the time is always available, never hidden behind a gesture on mobile. Date dividers mark the day; the time format follows the locale (§15.4).
- **Read / delivery ticks (own messages):** single grey tick = sent; double grey tick = delivered; double teal tick = read. The ticks are 16 px, in the status row after the time. Failed = red "!" icon + "Couldn't send. Tap to retry." (the whole status row is tappable to retry). Sending = a clock icon (muted) or a subtle spinner; do not show a tick for a message that has not left the device.
- **Typing indicator:** a bubble (Other style) containing three dots that rise/fall in sequence (`motion.duration.typing`, staggered 150 ms), plus, in groups, the typer's name: "Sara is typing…" (`caption.md`, muted, above the bubble). The indicator disappears after 10 seconds of no typing signal or when a message arrives.
- **Loading more (pagination):** when the user scrolls to the top, older messages load with a centred 24 px spinner at the top of the list. The scroll position is preserved (the list does not jump). There is no "Load more" button.
- **Empty conversation:** see §18 (draft copy: "No messages yet. Say hello!").

#### 12.3.7 Message input bar (composer)

- **Anatomy (mobile):** a `surface.default` bar above the keyboard / at the bottom of the conversation, 16 horizontal padding, 8 vertical: [attach icon button] [text field (filled, `radius.full`, grows to 5 lines)] [camera icon button, shown only when the field is empty] [mic icon button, shown only when the field is empty] [send button, shown only when the field has text or an attachment is staged — the send button is a 40 px indigo circle with a white send icon; it replaces the mic/camera buttons, it does not sit alongside them].
- **Anatomy (web):** the same, but the send button is a 40 px indigo circle and the attach/camera/mic buttons remain visible (space allows); the field is `radius.lg` (16) on web rather than full-pill, to distinguish it from mobile — this is a deliberate platform difference, recorded here.
- **Staged attachments:** appear as a horizontal strip above the input (thumbnails 64 × 64, `radius.sm`, with a remove × at the top-end corner). The send button is active when text or a staged attachment exists.
- **Voice recording:** long-press the mic button (mobile) or click it (web) to start; the input bar becomes a recording bar: red dot (pulsing, `motion.duration.fast` loop — disabled under reduced motion, §16.5), elapsed time (`body.md`, tabular numerals), waveform (live), a delete (trash) button, and a send button. Slide-to-cancel (mobile) is indicated by a "Slide to cancel" hint (`caption.md`). Releasing the mic without sliding sends the recording; sliding cancels it.
- **AI composer affordances:** in AI chats, the input bar has an "AI" badge at the start of the field and the placeholder is "Message AI Assistant…" (draft). In group chats with an AI participant, an "@AI" mention in the composer addresses the AI; the mention is rendered as a teal chip inside the text. The exact mention interaction (autocomplete list) is specified in the AI-chat screen inventory (§13.8) and is a PRD-level behaviour; this component spec covers only its visual form.
- **States:** empty (placeholder, mic/camera visible), typing (send visible), recording (recording bar), disabled (offline — the field is usable for drafting, the send button shows a "queued" state: the message is marked "Will send when you're back online" — see §18; do not disable the field when offline).

### 12.4 Conversation List (Chats tab)

- **Row anatomy (64 min height, 16 horizontal padding, 12 vertical):** [avatar 48 (§12.6)] [middle column: name row (name `title.sm` 600 + time `caption.md` muted, end-aligned) + preview row (preview `body.sm` truncated to 1 line + unread badge / mute icon / status, end-aligned)].
- **Unread state:** name in 600 weight, preview in `body.sm.semibold`, unread badge (§12.7) at the end of the preview row, time in indigo 600. A muted conversation shows a mute icon (16 px, muted) instead of a badge count and never shows a badge.
- **Preview text:** the last message, prefixed by the sender's name in groups ("Sara: …") and by "You: " for own messages where it aids clarity (groups only; in one-to-one chats the prefix is omitted). Media messages preview as "📷 Photo" — **no**: preview text must not use emoji as a label (§2.4). Media previews are text: "Photo", "Video", "Voice message (0:32)", "File: report.pdf", "Location". Drafts preview as "Draft: …" in indigo.
- **Status icons in the preview row (own last message):** the same ticks as §12.3.6 (16 px, muted/teal).
- **AI rows:** an "AI" badge (§12.3.3) after the name; AI chats are visually grouped by the badge, not by a separate section in v0.1.
- **Pinned:** a pin icon (16 px, muted) at the end of the name row; pinned conversations stay at the top in pinned order, above the chronological list, separated by no divider (the pin icon is the marker).
- **Archived:** not in the main list. Archived conversations live under "Archived" (a row at the top of the list, or a separate screen — see §13.3). The archived row shows a count.
- **Swipe actions (mobile):** swipe end-to-start (LTR: left) reveals: Mute/Unmute, Archive, (Delete on a second-level swipe or in the row menu). Swipe actions are 64 wide, full row height, icon + label (`caption.md`), coloured by action (mute = muted grey, archive = indigo tint, delete = error). The row menu (long-press) offers the same actions plus "Mark as read/unread" and "Pin/Unpin".
- **Search:** the list has a search field at the top (§12.16). Filtering is by name and message content; results show the matched text highlighted (indigo background wash, `surface.brand-subtle`).
- **Empty / loading:** see §18 and §12.21.

### 12.5 Avatars — see §11.3 and §12.6

(Kept here as the component entry; the visual treatment is defined in §11.3.)

### 12.6 Avatars (component spec)

| Size | Diameter | Initials | Usage |
|---|---|---|---|
| `avatar.xs` | 24 | `caption.sm` 600 | Message-group sender avatar in bubbles (where shown), reaction sheet |
| `avatar.sm` | 32 | `label.sm` 600 | Group member list, reply quote |
| `avatar.md` | 40 | `label.md` 600 | Settings rows, member lists, search results |
| `avatar.lg` | 48 | `title.sm` 600 | Conversation list rows |
| `avatar.xl` | 64 | `title.lg` 600 | Conversation header (large), group info header |
| `avatar.hero` | 96 | `headline.md` 600 | Profile / group-info hero, onboarding |

- **Photo:** fills the circle, centre-cropped. If the photo fails to load, the initials fallback appears; there is no broken-image icon.
- **Initials:** first letter of the first name + first letter of the last name (Latin) or the first letter of the name (Arabic, single initial if the name is a single word). Never more than 2 characters. Never use an emoji or a generic silhouette as a fallback.
- **Presence dot:** 12 px (on `lg` and above), 10 px (on `md` and below), positioned at the bottom-end of the avatar, with a 2 px ring in the surface colour so the dot reads on any background. The dot is shown **only** where presence is meaningful (conversation list, conversation header) and only when the contact is online. There is no grey "offline" dot — offline is the absence of a dot. See §6.5.
- **Group avatar:** 2 × 2 grid of member initials (each quadrant is a quarter-circle crop of a member tint) — or the group photo if set. The grid is a single circular avatar; the quadrants are not individually tappable.
- **AI avatar:** the BlablaX mark (§4) on a teal-tint background for the assistant; an agent's configured avatar (or its initials on a teal tint) for agents. Never a human face for an AI.

### 12.7 Badges

| Type | Anatomy | Usage |
|---|---|---|
| **Unread count** | Pill, `radius.full`, min 20 × 20, padding 4 horizontal, indigo background, white `label.sm` 600 text. Count is the unread number; above 99 it shows "99+". | Conversation list rows, bottom-nav tab badges, app icon badge (OS). |
| **Dot badge** | 8 px solid indigo circle. | A tab or row that has new activity but no count (for example a new feature in Settings). |
| **AI badge** | See §12.3.3. Teal pill, "AI". | AI chats, AI messages, agent rows. |
| **E2EE badge** | See §12.3.2. Lock icon + text. | Conversation header, system message. |
| **Status badge (admin)** | Pill, `radius.full`, `label.sm`, tinted background + coloured text per status (active = success tint, suspended = error tint, pending = warning tint). | Admin dashboard user/tenant tables. |
| **"New" badge** | Pill, teal tint, "New" in `label.sm` 600. | A feature that is new in this release; removed after one release cycle. |

**Badge rules:** a badge is never the only indicator of a state (see §6.6 rule 4). Unread is badge **and** bold text. A badge count is a number, never a word. Badges do not pulse or animate (calm technology, §2.1).

### 12.8 Tabs

- **Segmented tabs (top, in-screen):** a `surface.subtle` pill container, `radius.full`, padding 4; each tab is a pill (`radius.full`) with `label.md` text; the selected tab is `surface.default` with `elevation.1` and `color.text.primary`; unselected tabs are `color.text.muted`. Used for: Chats / Groups / Channels filter (if the PRD keeps the filter as tabs), Calls (All / Missed), Settings sub-sections.
- **Underline tabs:** text tabs with a 2 px indigo underline on the selected tab, `label.md`, 16 horizontal padding, 12 vertical, used in the admin dashboard and in wide (web) layouts where a segmented control would be too heavy.
- **Tab indicator motion:** the selected pill / underline moves with `motion.duration.base` (200 ms) and `motion.easing.standard`. The indicator never jumps without animation, except under reduced motion (§16.5).
- **Counts in tabs:** a count may appear after the label ("Missed (3)") in `label.md` muted; the count is not a badge.

### 12.9 Bottom Navigation (mobile)

- **Anatomy:** 64 high + safe-area bottom inset, `surface.default` background, 1 px top border (`border.default`), 4–5 destinations, each: icon 24 (outlined unselected, filled selected) + label `label.sm` 600. Selected destination: indigo icon + indigo label; unselected: muted icon + muted label.
- **Destinations (v0.1 specification):** Chats, Calls, AI (label: "AI" — the AI tab is the entry to AI chat and agents), Communities (label to be confirmed against the PRD — "Communities" is the v0.1 label; if the product ships channels without communities, this tab is "Channels"), Settings. **This is a specification, not a shipped navigation.** The final tab set and order are confirmed in the PRD; this document specifies the visual form for five tabs and the rule below.
- **Rule:** 4–5 destinations maximum. If a sixth is proposed, it becomes a row in Settings or a section inside an existing tab — the bottom nav does not grow.
- **Badges:** unread-count badges (§12.7) sit at the top-end of the tab icon (offset 2 px outside the icon bounds). A tab with a badge is not also bolded.
- **Web:** there is no bottom navigation on web. Web uses a left rail (see §12.9 web note in §13) — a 72 px icon rail (collapsed) or 240 px labelled rail, with the same destinations.

### 12.10 App Bar

- **Anatomy (mobile, 56):** [leading: back arrow (24, icon button) or avatar/menu] [title block: title `title.lg` + optional subtitle `caption.md` muted, start-aligned] [actions: 1–3 icon buttons, 40 px, end-aligned].
- **Large app bar (scrolling lists):** title in `headline.lg` (24) at rest, collapsing to the 56 compact bar on scroll. Used on: Chats list ("Chats"), Settings ("Settings"), Calls ("Calls"). The large title is `color.text.primary`; there is no gradient text.
- **Conversation app bar (64):** [avatar 40 (§12.6)] [name `title.lg` + subtitle: presence / "online" / "typing…" / E2EE badge line (`caption.md`)] [actions: voice call, video call, more (⋮)]. The subtitle is the presence/E2EE line — it is never a second line of the name.
- **Elevation:** no shadow at rest; 1 px bottom border (`border.default`); on scroll, `elevation.1` (see §9.2 rule 3).
- **Admin app bar:** 64, `surface.default`, title `title.lg`, breadcrumb (where the admin has hierarchy) in `caption.md` muted, actions at the end (search, notifications, admin avatar menu).

### 12.11 Cards

| Variant | Anatomy | Usage |
|---|---|---|
| **Default card** | `surface.default`, 1 px `border.default`, `radius.md` (12), padding 16, `elevation.0`. | Settings groups, admin dashboard stat cards, link previews (inside bubbles, §12.3.4). |
| **Elevated card** | `surface.default` / `surface.elevated` (dark), `elevation.1`, no border, `radius.md`. | Cards that float over a background: search results, menus' content, onboarding cards. |
| **Tinted card** | `surface.brand-subtle` / `surface.ai-subtle` / semantic tint background, no border, `radius.md`, padding 16. | Informational callouts, AI suggestion cards, onboarding tips. The tint is the signal; do not also add a coloured border. |
| **Media card** | Image top (16:9, `radius.md` top corners only), content below (title `title.sm`, body `caption.md`), padding 12. | Channel/community preview, admin content cards. |

**Card rules:** a card has one action area (the whole card is tappable where it navigates; otherwise a single button inside it). Do not nest a card inside a card. Card padding is 16; do not use 12 or 20 for a "slightly different" card.

### 12.12 Dialogs & Sheets

**Dialogs (centred modal):**

- Anatomy: `surface.elevated`, `radius.lg` (16), `elevation.3`, max width 400 (mobile: screen width − 48), padding 24. Title `headline.md` (20), body `body.md`, actions at the bottom-end: tertiary "Cancel" + primary or destructive button (§12.1). Scrim: `color.overlay.scrim`, `motion.duration.medium` fade.
- Types: **Alert** (title + body + 1–2 actions — for confirmations and errors that block the flow), **Confirmation** (destructive — the destructive button is solid error, §12.1; the dialog states exactly what will happen and whether it is reversible), **Form** (title + fields + actions — for example "New group" name entry on web; on mobile, forms are sheets, not dialogs).
- Rules: a dialog has at most two actions. The dismiss action ("Cancel") is always present for destructive dialogs. Tapping the scrim dismisses a non-destructive dialog; it does **not** dismiss a destructive confirmation (the user must choose). Focus is trapped inside the dialog while it is open; Escape (web) / system back (mobile) dismisses it where dismissal is allowed.

**Bottom sheets (mobile):**

- Anatomy: `surface.elevated`, top corners `radius.lg` (16), `elevation.3`, drag handle (32 × 4, `radius.full`, `color.border.strong`, centred, 8 from the top), content padding 16 (24 at the bottom, above the safe area). Enters with `motion.duration.medium` + `motion.easing.emphasised` (slide up); exits faster (`motion.easing.exit`).
- Types: **Action sheet** (list of actions, each 52 high, icon 20 + label `body.md`; destructive action in error colour, separated by a divider, last), **Form sheet** (fields + primary action — for example "New chat" search, "Create group" on mobile), **Detail sheet** (message info, reaction list, contact card — a scrollable sheet with a header row: title `title.lg` + close ×).
- Rules: a sheet's content is scrollable if it exceeds 70% of the screen height; the sheet never covers the full screen except a detail sheet that the user has dragged to full height. The drag handle is always present. A sheet is dismissed by dragging down, tapping the scrim, or tapping close — all three, consistently.

**Menus (popover):**

- Anatomy: `surface.elevated`, `radius.md`, `elevation.2`, padding 8 vertical, items 44 high, 12 horizontal padding, icon 20 + label `body.sm`. Max width 280, min width 200. Enters with `motion.duration.base` scale-from-anchor (0.95 → 1.0) + fade.
- Placement: anchored to the triggering element; flips to stay on screen; in RTL the anchor mirrors (§15).

### 12.13 Toasts & Snackbars

- **Anatomy:** a single-line (max 2 lines) pill/bar: `color.text.primary` inverted — dark bar (`#171B22` on light theme, `#F2F4F7` surface with dark text on dark theme — in practice: the snackbar background is always a near-inverse of the theme surface so it reads as a system layer), `radius.md`, `elevation.3`, padding 12 vertical / 16 horizontal, text `body.sm`, optional action (text button, indigo/teal on the bar, `label.md`), optional leading icon (20, semantic colour where the toast is semantic).
- **Types:** **Info** (default — "Message deleted. Undo" with an Undo action), **Success** (success icon, "Group created"), **Error** (error icon, "Couldn't send. Retry" with a Retry action), **Offline** (see §18 — "You're offline. Messages will send when you reconnect.").
- **Behaviour:** appears at the bottom of the screen, above the bottom nav / input bar, with `motion.duration.base` slide-up + fade; auto-dismisses after 4 seconds (info/success) or 6 seconds (error/offline — longer, because the user may need to act); a snackbar with an action does not auto-dismiss until the action's time has passed (the 4/6 s timer is the minimum). Only one snackbar is shown at a time; a new one replaces the old one. A snackbar is never modal and never blocks input.
- **Accessibility:** a snackbar's appearance is announced to screen readers (live region, polite) but does not move focus. The action inside it is reachable by keyboard.

### 12.14 Switches

- **Anatomy:** track 52 × 32, `radius.full`; thumb 28 × 28 (32 track minus 2 × 2 inset), white, `elevation.1`; on-state: track indigo 500, thumb at the end; off-state: track `color.border.strong` (light) / `#363F4D` (dark), thumb at the start.
- **Motion:** thumb slides with `motion.duration.fast` (100 ms) + `motion.easing.standard`; the track colour cross-fades in the same duration.
- **States:** on, off, disabled (track and thumb at `opacity.disabled`, not interactive), focused (2 px indigo focus ring offset 2 px outside the track).
- **Labelling:** a switch always has a visible label (the setting name, `body.md`) and, where the meaning is not obvious, a description (`caption.md`, muted) below it. The switch itself is never labelled by colour alone. The accessible label is the setting name + its state ("Notifications, on").
- **Rules:** a switch takes effect immediately — there is no "Save" after toggling a switch. If a change needs confirmation or a restart, it is not a switch; it is a button that opens a dialog.

### 12.15 Chips

| Variant | Anatomy | Usage |
|---|---|---|
| **Filter chip** | Pill, `radius.full`, height 36, padding 8 horizontal, 1 px `border.strong`, `label.md`; selected: indigo background, white text, no border. | Chat list filters ("All", "Unread", "Groups"), search filters. |
| **Input chip** | Pill, `radius.full`, height 32, `surface.subtle` background, `label.md` + remove × (16, icon button). | Selected members in "Create group", selected labels in admin. |
| **Suggestion chip** | Pill, `radius.full`, height 36, `surface.brand-subtle` / `surface.ai-subtle` background, `label.md` in indigo/teal 700. | AI suggestions above the composer ("Summarise this chat", "Draft a reply"), quick replies. Tapping a suggestion chip inserts its text / triggers its action; it does not send a message by itself unless the chip's label says so. |
| **Mention chip** | Inline pill inside message text: teal tint background, teal 700 text, `label.md`. | "@AI" and "@name" mentions in the composer and in rendered messages. |

### 12.16 Search

- **Search field:** filled variant (§12.2), `radius.full` on mobile / `radius.sm` on web, leading search icon (20, muted), placeholder "Search" (`body.md`, muted), trailing clear × when there is text. Height 44 (mobile) / 40 (web, with a 44 target).
- **Search scope:** in Chats, search covers conversation names and message content; in Settings, it covers setting names; in admin, it covers users, tenants, and content as defined in the PRD. The scope is stated in the placeholder where it is not obvious ("Search chats and messages").
- **Results:** grouped by type (Chats / Messages / People), each group with a header (`label.sm`, muted, uppercase in Latin only — see §7.3 for Arabic), rows as in §12.4 / §12.6. Matched text is highlighted with a `surface.brand-subtle` wash behind the matched substring.
- **Empty search:** "No results for '…'. Try a different search." (draft, §18). **Recent searches:** shown when the field is focused and empty, as a list of recent queries with a clear-all action; recent searches are stored on-device only in v0.1 (a server-side history is not specified).
- **Voice search:** not in v0.1. Do not add a microphone icon to the search field.

### 12.17 Call Controls

- **In-call bar (voice/video):** a bottom-anchored control cluster on the call screen: a row of circular buttons (56 px, `radius.full`), each with an icon (24) + a label below it (`caption.md`, white on the call background): Mute, Speaker (voice) / Camera (video), Keypad (voice), Add participant, Switch camera (video), End call. The End-call button is 64 px, solid error `#F04438`, white phone-down icon — it is the largest and most distinct control on the screen, by design.
- **Control states:** active (on) = white background, dark icon; inactive (off) = white 20% fill, white icon (on the dark call background); muted mic / camera-off = error-red background with a slash through the icon — the state must be readable without colour (the slash is the marker).
- **Incoming call:** full-screen (mobile) / floating card (web): caller avatar (`avatar.hero`), name (`headline.md`), "Incoming voice call" / "Incoming video call" (`body.md`), Accept (green / success, 64 px circle, phone icon) and Decline (error, 64 px circle, phone-down icon) side by side, 32 apart. The accept/decline buttons are never stacked vertically on mobile.
- **Ongoing-call banner:** when the user leaves the call screen, a compact banner (56 high, indigo background, white text: "Voice call — 04:32" + a "Return to call" action) sits at the top of the Chats list (below the app bar) or as a floating pill on web. Tapping it returns to the call.
- **Call background:** dark (`#0E1116`) for video calls (video fills the screen; controls float over it with a bottom scrim, `color.overlay.image`); voice calls use the theme background with a large centred avatar.
- **Call quality / state text:** "Connecting…", "Ringing…", "Reconnecting…" in `body.md`, muted, centred above the controls. These states are text, not colour alone.

### 12.18 Media Viewer

- **Anatomy:** full-screen, dark background (`#0E1116` in both themes — the media viewer is always dark, so media is judged against the same background), top bar (close ×, sender name + time `body.sm` white, more ⋮), bottom bar (caption if any, actions: share, download, delete where permitted), centre: the media, pinch-to-zoom (image) / playback controls (video: play/pause, seek bar, time, fullscreen).
- **Gestures:** pinch to zoom, double-tap to zoom, swipe down to dismiss (mobile), swipe left/right to move between media in the same conversation (with a counter "3 of 12" in `caption.md` white, top bar). Under reduced motion, the dismiss is a fade, not a slide (§16.5).
- **Zoom:** zoomed media pans within the viewer; the top/bottom bars hide while zoomed and reappear on tap. The viewer never crops media to fill the screen by default — letterboxing is correct.
- **Loading / error:** loading shows a skeleton in the media frame + a spinner; a failed load shows the error state (§18) with a retry action. A media item that is still downloading shows a progress ring with a percentage.

### 12.19 Settings Rows

- **Anatomy:** 56 min height, 16 horizontal padding, [leading icon 24 in a 40 px `surface.subtle` rounded square (`radius.sm`) where the row has an icon] [title `body.md` + optional description `caption.md` muted, below the title] [trailing: chevron (16, muted) for navigation rows, value text (`body.sm`, muted) for value rows, switch (§12.14) for toggle rows, badge (§12.7) where a count applies].
- **Grouping:** settings are grouped in cards (§12.11 default card) with a section header above each card (`label.sm`, muted, 16 padding, uppercase in Latin only). A group has at most 7 rows; more than that is a separate screen.
- **Row types:** navigation (chevron, opens a screen), toggle (switch, immediate effect), value (shows the current value, opens a picker/dialog on tap), action (a single action, for example "Log out" — destructive actions are error-red text, no icon background), info (non-tappable, shows a value such as the app version).
- **Destructive rows:** "Delete account" and "Log out" are at the bottom of their group, in error-red text, with a confirmation dialog (§12.12). They are never the first row of a group.

### 12.20 Empty States

- **Anatomy:** centred illustration (per §11.2, max 200 × 200), headline `headline.md`, body `body.md` muted (max 2 lines, centred), primary action button (where there is a next step), secondary text action (where there is an alternative). Vertical rhythm: illustration → 24 gap → headline → 8 gap → body → 24 gap → action.
- **Where they appear:** Chats (no chats), search (no results), a conversation (no messages), calls (no calls), AI (no agents), a group (no members — admin), admin tables (no results). Each empty state has its own headline/body/action per §18; a generic "Nothing here" is never used.
- **Rules:** an empty state always offers one next step (or states plainly that there is no next step, for example "No calls yet — calls you make will appear here."). It never blames the user and never uses an exclamation mark.

### 12.21 Skeletons (loading states)

- **Anatomy:** shapes in `surface.subtle` with a shimmer (a light sweep across the shape, `motion.duration.slow` loop, linear) — conversation rows (avatar circle 48 + two lines), message bubbles (rounded rectangles in bubble shape, 2–3 per screen), cards (rounded rectangles). The skeleton mirrors the layout of the content that will replace it, so there is no layout shift when content arrives.
- **Rules:** skeletons are used for content that is loading for the first time. They are **not** used for: pull-to-refresh (a spinner is used), pagination (a spinner at the top, §12.3.6), or an action in progress (a spinner in the button, §12.1). A skeleton is shown for at most 3 seconds; after that, if content has not arrived, the error/offline state (§18) is shown instead. The shimmer is disabled under reduced motion (§16.5) — the skeleton becomes a static shape.
- **Accessibility:** skeletons are hidden from screen readers (`aria-hidden` / `excludeSemantics`); the screen reader hears "Loading" once, not a description of grey shapes.

### 12.22 Error & Offline States (component forms)

See §18 for the full copy and visual spec. In component terms:

- **Inline error (field):** §12.2 error state.
- **Inline error (message):** §12.3.6 failed-send state.
- **Full-screen error:** illustration (small, 120 px) + headline + body + primary retry action + secondary action (for example "Go back"). Used when a screen cannot load at all.
- **Offline banner:** a persistent bar at the top of the Chats list (below the app bar) when offline: warning-tint background, warning icon, "You're offline" + "Messages will send when you reconnect." (`body.sm`). It is not a snackbar (it persists while offline) and it does not block input. When connectivity returns, it disappears and a success snackbar ("Back online") appears once.
- **Partial error:** a screen that loaded some content shows the content plus an inline error card at the point of failure ("Couldn't load older messages. Retry") — it never discards the content that did load.

### 12.23 Avatars, Badges, Tabs, Bottom Nav, App Bar, Cards, Dialogs — cross-reference

The components above are the complete v0.1 set. For the components named in the task list that are specified in their own subsections, the mapping is: buttons §12.1, text fields §12.2, chat bubbles §12.3, message list §12.3.6, conversation list §12.4, avatars §12.6, badges §12.7, tabs §12.8, bottom nav §12.9, app bar §12.10, cards §12.11, dialogs/sheets §12.12, toasts/snackbars §12.13, switches §12.14, chips §12.15, search §12.16, call controls §12.17, media viewer §12.18, settings rows §12.19, empty states §12.20, skeletons §12.21, error/offline states §12.22 and §18. No component in the required list is omitted.

### 12.24 Component checklist (for implementation QA — not a claim of completion)

When a component is built, it must be checked against this list before it is considered done. **None of these checks has been performed yet, because no component has been built.**

- [ ] Uses tokens only (no hard-coded colours, sizes, or durations).
- [ ] Meets the 44 × 44 touch target.
- [ ] Has visible focus, hover (web), pressed, disabled, and loading states where applicable.
- [ ] Meets contrast (§16.2) in light and dark themes.
- [ ] Renders correctly in RTL with mirrored layout (§15).
- [ ] Renders correctly in Arabic with Arabic line heights (§7.3).
- [ ] Has an accessible label / role for screen readers (§16.4).
- [ ] Respects reduced motion (§16.5) and Dynamic Type (§16.6).
- [ ] Has an empty, loading, and error state where it loads data (§18, §12.21, §12.22).

---

## 13. Screens Inventory (Specification)

> **Status:** this is an inventory of screens **to be designed and built**. It lists each screen's purpose and its key components so that design and implementation work can be planned and checked for completeness. **No screen in this inventory exists yet. There are no screenshots, no Figma frames, and no implemented screens to refer to.** A screen is not "done" because it appears in this list.

Conventions used below: **Purpose** = what the user is trying to do on this screen. **Key components** = the components from §12 that the screen is composed of (by section number). **States** = the empty / loading / error / offline states from §18 that the screen must handle. Screens that share a layout note it explicitly rather than repeating the spec.

### 13.1 Onboarding

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Splash | Brand moment; the app loads. Shows the mark (§4) on the theme background, no text except the wordmark. Maximum 1.5 s; if loading takes longer, the splash is replaced by a loading state, not held on screen. | Logo (§4) | Loading (spinner after 1.5 s) |
| Welcome | Introduce BlablaX in one screen: headline (display), one line of supporting copy, the proposed tagline (§1.3) as a secondary line, primary "Get started" + tertiary "I already have an account". | Buttons §12.1, display type §7.2 | — |
| Onboarding (feature tour, 3 pages max) | Explain, in three pages at most: (1) messaging & encryption, (2) groups & communities, (3) AI chat & agents. Each page: illustration (§11.2), headline, one line of body, page indicator (dots), "Next" / "Skip". | Buttons §12.1, illustration §11.2 | — |
| Permissions (notifications, contacts — as separate, skippable steps) | Ask for one permission at a time, with a plain-language reason, at the moment it is needed — not all at once on first launch. Each permission screen states what the permission is for and what happens if it is declined. | Buttons §12.1, dialogs §12.12 (for the OS prompt itself) | Declined state (the feature works without it; the user can enable it later in Settings) |

**Onboarding rules:** no more than 3 tour pages + welcome. The user can skip the whole tour. No account is created during onboarding; account creation is auth (§13.2). Onboarding copy is draft until a copywriter reviews it (§18).

### 13.2 Auth

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Phone entry | Enter a phone number (country picker + number field). The country picker defaults to the device locale's country; it is changeable. | Text fields §12.2 (phone), buttons §12.1 | Error (invalid number — §12.2), offline (§18) |
| Verification code | Enter the 6-digit code sent to the phone (OTP boxes, §12.2). Shows the number the code was sent to, a "Change number" action, a resend action with a countdown ("Resend in 0:42"), and a "Call me instead" option where the backend supports it. | OTP field §12.2, buttons §12.1 | Error (wrong code — "That code doesn't match. Check it and try again."), resend cooldown, offline |
| Profile setup | Set a display name and an optional profile photo (avatar §12.6, hero size). Name is required; photo is optional and skippable. | Text fields §12.2, avatars §12.6, buttons §12.1 | Error (name empty / too long) |
| Restore / backup (if offered) | Offer to restore from a backup where one exists. The screen states what will be restored and what will not. **Status: whether backup/restore ships in the first release is a PRD decision; this row is a placeholder in the inventory, not a commitment.** | Cards §12.11, buttons §12.1 | No backup found (empty state, §18), restore failed (error, §18) |

**Auth rules:** auth screens are full-screen, no bottom nav, no app bar except a back action where a previous auth step exists. The keyboard type, autofill, and paste behaviour for the code field are implementation requirements (§12.2). No password is used for phone auth in v0.1; if a password-based flow is added later, it is a new screen in this inventory.

### 13.3 Chats (conversation list)

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Chats list | The home screen: the list of conversations, with search, filters, and a new-chat action. | Conversation list §12.4, search §12.16, chips §12.15 (filters), tabs §12.8 (if filters are tabs), bottom nav §12.9, FAB §12.1, app bar §12.10 (large), badges §12.7, avatars §12.6, skeletons §12.21, offline banner §12.22 | Empty (no chats), loading (skeleton), error (full-screen), offline (banner), no search results |
| Archived chats | Conversations the user archived, in the same row form as the Chats list, with unarchive on swipe / in the row menu. | Conversation list §12.4, app bar §12.10 | Empty ("No archived chats") |
| New chat | Search people (by name / phone) and start a one-to-one chat; a "New group" entry at the top. | Search §12.16, avatars §12.6, buttons §12.1 | Empty (no contacts / no results), loading |
| Create group (2 steps) | Step 1: pick members (search + list with checkboxes, selected members as input chips, §12.15). Step 2: name the group, add an optional photo and description. | Text fields §12.2, chips §12.15, avatars §12.6, buttons §12.1, app bar §12.10 | Error (no members selected, name empty) |
| Search (global, in Chats) | Search across conversation names and message content (§12.16). Results grouped: Chats / Messages / People. | Search §12.16, conversation list §12.4 | Empty (no results), loading |

### 13.4 Conversation (one-to-one & group)

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Conversation | Read and send messages in a one-to-one or group chat. The screen the user spends the most time on; it must be the fastest and calmest screen in the app. | Chat bubbles §12.3, message list §12.3.6, message input §12.3.7, app bar §12.10 (conversation variant, with E2EE badge §12.3.2 and AI badge §12.3.3 where applicable), media viewer §12.18 (on tap), dialogs/sheets §12.12 (message menu, selection mode), toasts §12.13, skeletons §12.21 | Empty (no messages), loading (skeleton, then messages), error (couldn't load — retry), offline (queued-send state, §12.3.7), failed send (per-message, §12.3.6) |
| Message info | Who read / delivered a message and when (one-to-one: delivered/read times; group: per-member read list). Reached from the message menu → "Info". | Detail sheet §12.12, avatars §12.6 | Empty (not yet delivered) |
| Conversation search | Search within this conversation (messages + shared media). | Search §12.16 | Empty (no results in this chat) |
| Shared media | All media, files, and links shared in this conversation, in a grid (media) and lists (files, links). Tabs: Media / Files / Links. | Tabs §12.8, cards §12.11, media viewer §12.18 | Empty (per tab) |

### 13.5 Group Info

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Group info | See and change the group's photo, name, description, and members; mute, search, and leave the group. | App bar §12.10, avatars §12.6 (hero), settings rows §12.19, cards §12.11, buttons §12.1 | Loading, error |
| Member list | All members with roles (admin / member), searchable. Admins can remove members and change roles from the member row menu. | Avatars §12.6, settings rows §12.19, search §12.16 | Empty (no members — admin only), error |
| Add members | Search people and add them to the group (same picker as Create group, §13.3). | Search §12.16, chips §12.15 | Empty, error |
| Group settings (admin) | Who can send messages, who can add members, who can change group info, invite link (create / revoke / copy). | Settings rows §12.19, switches §12.14, text fields §12.2 | Error (permission denied — the row is not shown to non-admins rather than shown disabled, unless the PRD requires otherwise) |

### 13.6 Community / Channel

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Communities list | The user's communities, each with its groups/channels inside. **Status: the exact community model (communities containing groups vs. channels as a separate type) is defined in the PRD; this inventory assumes the PRD's model and does not define it.** | Conversation list §12.4 (adapted — community rows), bottom nav §12.9 | Empty (no communities), loading, error |
| Community home | A community's groups and channels, its description, and its member count. | Cards §12.11, tabs §12.8, avatars §12.6 | Empty, loading, error |
| Channel (announcement) | A read-only (for most members) channel: announcements from admins, with reactions but no replies in the channel itself (replies, if supported, go to a linked discussion group — PRD decision). | Chat bubbles §12.3 (announcement variant — no input bar for non-admins; admins see the input bar), message list §12.3.6 | Empty (no announcements), loading, error |
| Channel info | Channel description, member count, notification settings, linked discussion group. | Settings rows §12.19, cards §12.11 | Loading, error |
| Create community / channel (admin) | Name, description, photo, privacy (public / private — PRD decision), initial groups/channels. | Text fields §12.2, buttons §12.1, switches §12.14 | Error |

**Channel vs. group rule (design):** a channel must never look like a group chat. The channel header states "Channel" (with a channel icon), the input bar is absent for non-admins (replaced, where applicable, by a single line: "Only admins can send messages in this channel."), and announcements are visually distinct from conversational messages (no sender avatar per message, admin name only). If a user cannot tell a channel from a group at a glance, the design has failed.

### 13.7 Calls

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Calls list | Recent calls (all / missed), with a call-back action per row. | Tabs §12.8 (All / Missed), avatars §12.6, settings rows §12.19 (call rows), bottom nav §12.9 | Empty (no calls), loading, error |
| Voice call (in-call) | The active voice call: caller info, duration, controls. | Call controls §12.17 | Connecting / ringing / reconnecting (§12.17) |
| Video call (in-call) | The active video call: remote video full-screen, local preview (picture-in-picture, bottom-end, 96 × 128, `radius.md`), controls. | Call controls §12.17, media viewer §12.18 (for the video surface behaviour, not the viewer itself) | Connecting / reconnecting, camera-off state (avatar instead of video) |
| Incoming call | Accept / decline an incoming voice or video call (§12.17). | Call controls §12.17 | — |
| Call history detail | One call's details: participants, duration, time, quality (if recorded — PRD decision). | Detail sheet §12.12 | — |

### 13.8 AI Chat & Agents

| Screen | Purpose | Key components | States |
|---|---|---|---|
| AI chat (assistant) | A conversation with the built-in BlablaX AI Assistant. The screen is a conversation (§13.4) with the AI-specific differences in §12.3.3 and §12.3.7: AI badge, teal AI bubbles, streaming state, "Stop" action, suggestion chips above the composer. | Chat bubbles §12.3 (AI variant), message list §12.3.6, message input §12.3.7 (AI variant), chips §12.15 (suggestions), app bar §12.10 (AI header) | Empty (first run — suggestion chips + a short explanation of what the assistant can and cannot do, and that it is AI), loading, error (AI unavailable — §18), offline (AI requires connectivity — the composer states this plainly) |
| Agents list | The user's agents (built-in + configured): name, description, avatar, status (active / paused), last used. | Cards §12.11, avatars §12.6, badges §12.7, switches §12.14 (pause/resume where applicable) | Empty (no agents), loading, error |
| Agent detail | One agent's info, its capabilities (what it can do, in plain language), its conversation, and its settings (pause, rename, remove). | App bar §12.10, cards §12.11, settings rows §12.19 | Loading, error |
| Create / configure agent | Name the agent, choose its avatar (initials / photo), write its instructions (multiline field, §12.2), choose its model / capabilities where the PRD exposes a choice. **Status: the agent-configuration surface is defined in the PRD; this inventory lists the screen and its components, not the agent model or the capabilities list.** | Text fields §12.2 (multiline), buttons §12.1, avatars §12.6 | Error (name empty, instructions empty where required) |
| AI in a group (mention) | Mentioning "@AI" in a group composer addresses the AI participant; the AI's reply appears as an AI bubble (§12.3.3) in the group. The composer mention is a chip (§12.15); the autocomplete list for mentions is a menu (§12.12). | Chips §12.15, menus §12.12, chat bubbles §12.3 | — |

**AI transparency rule (binding):** every AI screen states, in the interface, that the other party is AI — in the header, on the bubble, and in the empty state. No AI screen may use a human name, a human photo, or copy that implies a human is replying. The assistant's name is "BlablaX AI" / "AI Assistant" (PRD to confirm the exact display name); it is never given a human first name.

### 13.9 Settings

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Settings (home) | The user's profile card (avatar, name, status) + grouped settings rows. Search at the top (§12.16). | App bar §12.10 (large), settings rows §12.19, cards §12.11, avatars §12.6 (hero in the profile card), search §12.16 | Loading |
| Profile | Edit name, photo, status / about line, phone number (view-only, with a change flow — PRD decision). | Text fields §12.2, avatars §12.6, buttons §12.1 | Error |
| Privacy & security | E2EE information, blocked contacts, read receipts toggle, online-status visibility, typing-indicator visibility, disappearing messages (if supported — PRD decision), two-step verification (if supported — PRD decision). | Settings rows §12.19, switches §12.14, dialogs §12.12 | — |
| Notifications | Per-conversation and global notification settings: message notifications, group notifications, call notifications, sound, vibration, preview text on/off. | Settings rows §12.19, switches §12.14 | — |
| Appearance | Theme (Light / Dark / System — see §14), font size (Dynamic Type / a size choice — see §16.6), chat wallpaper (future option, §14.4 — **not** in v0.1), message text size where the PRD provides a separate control. | Settings rows §12.19, switches §12.14, tabs §12.8 / segmented control (theme choice) | — |
| Chats (settings) | Chat backup (if supported), media auto-download (Wi-Fi / mobile / never), storage usage, clear chat history (with confirmation). | Settings rows §12.19, switches §12.14 | Error (backup failed), storage loading |
| AI settings | Which AI features are on, AI data handling (what the AI can access), agent permissions, clear AI history. AI features are off by default where the PRD requires opt-in; the settings screen states the default plainly. | Settings rows §12.19, switches §12.14 | — |
| Storage & data | Storage used by chats/media, per-conversation breakdown, clear cache. | Cards §12.11, settings rows §12.19 | Loading |
| Help & about | Help centre entry, contact support, terms, privacy policy, licences, app version (info row, §12.19), the logo and proposed tagline (§1.3, §4). | Settings rows §12.19, cards §12.11 | — |

### 13.10 Admin Dashboard (Flutter web module)

| Screen | Purpose | Key components | States |
|---|---|---|---|
| Admin home / overview | At-a-glance: user count, active conversations, AI usage, system health (as defined in the PRD / `API_SPEC.md`), recent activity. | Cards §12.11 (stat cards), app bar §12.10 (admin variant), tabs §12.8 | Loading (skeleton), error |
| Users | Searchable, paginated table of users: avatar, name, phone/email, status badge (§12.7), joined date, actions (view, suspend, delete — with confirmation). | Search §12.16, badges §12.7, dialogs §12.12, text fields §12.2 (filters) | Empty (no users match), loading, error |
| User detail | One user's profile, conversations count, AI usage, status history, admin actions. | Cards §12.11, settings rows §12.19, badges §12.7 | Loading, error |
| Tenants / workspaces (if multi-tenant) | List of tenants, their status, and their settings. **Status: whether multi-tenancy is in scope is defined in `ARCHITECTURE.md` / PRD; this row is conditional and must not be built if the PRD does not include it.** | Cards §12.11, search §12.16 | Empty, loading, error |
| Content moderation | Flagged / reported content queue: the report, the content, the reporter (anonymised where required), actions (dismiss, remove, warn, suspend). | Cards §12.11, dialogs §12.12, badges §12.7 | Empty (queue clear — a positive empty state, §18), loading, error |
| AI & agents (admin) | Which AI models/agents are enabled, usage, cost/usage summary (as defined in the PRD), agent list with enable/disable. | Cards §12.11, switches §12.14, tabs §12.8 | Loading, error |
| System / health | Service status, uptime, error rates, queue depths (as exposed by the backend — see `API_SPEC.md`). | Cards §12.11 | Loading, error |
| Admin settings | Admin roles and permissions, audit log (who did what, when), admin account settings. | Settings rows §12.19, cards §12.11 | Loading, error |

**Admin design rules:** the admin dashboard is a **tool**, not a marketing surface. Density is higher than on mobile (48 px rows, §8.2), but the 44 px touch target and the contrast requirements still apply. Destructive admin actions always require a confirmation dialog that names the target and the consequence. The admin dashboard never shows message content by default — content is shown only in the moderation queue, only for the reported item, and only to admins with the moderation permission (per `ARCHITECTURE.md`). Do not design a "read all messages" view.

---

## 14. Theming — Light, Dark & Dynamic

### 14.1 Themes

| Theme | Definition | Tokens |
|---|---|---|
| **Light** | The default theme. Background `#F7F7FB`, surface `#FFFFFF`, text `#101828`. | §6.3 |
| **Dark** | Background `#0E1116`, surface `#171B22`, elevated `#1F242E`, text `#F2F4F7`. | §6.4 |
| **Dynamic (system)** | Follows the OS appearance (light/dark). This is the **default setting for new users** in v0.1: the app follows the system unless the user chooses otherwise. | Either §6.3 or §6.4, switched by the OS value. |
| **User override** | The user picks Light or Dark explicitly in Settings → Appearance. The override wins over the system value until the user picks "System" again. | The chosen theme's tokens. |
| **Scheduled** | Light during the day, dark at night, on a schedule the user sets (or a default sunset/sunrise schedule). **Status: scheduled theme switching is specified here as a supported mode, but its exact schedule UI (times, sunset/sunrise source, per-day settings) is an open decision (§21). Do not build a schedule picker that is not in the PRD.** | Either theme's tokens, switched on the schedule. |

**Theme setting model (specification):** one setting, `appearance.theme`, with values `system | light | dark | scheduled`. A second setting, `appearance.schedule`, exists only when the value is `scheduled`. The setting lives in Settings → Appearance (§13.9) and takes effect immediately, without a restart and without a confirmation dialog. The theme applies to the whole app — mobile, web, and admin — from the same setting where the user is signed in (synced as a user preference; the sync mechanism is defined in `API_SPEC.md`).

### 14.2 Theme switching behaviour

- **Switching is instant for text and layout** (`motion.duration.instant` for colour changes on text) and a **150 ms cross-fade** for large surfaces (background, cards) where a hard cut would flash. The cross-fade is an opacity fade only — no element moves, scales, or slides on a theme change.
- **No screen reloads** on theme change. A theme change must not lose the user's place (scroll position, draft text, open sheet).
- **Images and user media do not change** with the theme. Only the interface chrome, bubbles, and text change. The media viewer is always dark (§12.18) in both themes.
- **The splash screen** uses the theme that is active at launch (system value if the setting is `system`).

### 14.3 Contrast requirements (theming)

- Every text/background pair in **both** themes must meet WCAG 2.2 AA (§16.2). The pairs to verify are listed in §16.2; the dark-theme link colour (`#9D97E6`) and the dark-theme muted text (`#98A2B3`) are the pairs most likely to fail if changed, and must be re-verified after any token change.
- The **brand colours do not change** between themes (`#5B5BD6`, `#00B8A9` are the same in light and dark). What changes is the surface and text around them, and, where specified, the tint backgrounds (`surface.brand-subtle`, `surface.ai-subtle`) and the border-brand colour (§6.3/§6.4).
- **Do not** create a third, "brand" theme (for example a permanent indigo background). The product has two themes. A per-conversation theme is a separate, future option (§14.4).

### 14.4 Per-conversation wallpaper / theme — future option

- **Status: future option. Not in v0.1. Not designed in detail here, and not to be built from this document.**
- What is specified: a per-conversation wallpaper/theme, if it ships in a later phase, is (a) opt-in per conversation, (b) visible only to the user who set it (it is not imposed on the other participant), (c) constrained to a set of approved wallpapers/themes that preserve bubble contrast (a wallpaper that makes message text illegible is not an approved wallpaper), and (d) off by default. The wallpaper affects only the conversation background (`color.background.chat`); it never changes bubble colours, text colours, or the app bar.
- What is **not** specified: the wallpaper catalogue, the picker UI, whether wallpapers are images or colours, and whether the setting syncs. Those are a later design task, to be added to this document in a future version.

---

## 15. RTL & Localisation

### 15.1 Scope

- **First-class locales in v0.1:** Arabic (RTL) and English (LTR). Both are designed for, not one translated after the other. A screen that has been designed only in LTR is not ready for review.
- **Localisation architecture (for more languages):** strings are externalised from code from the start (no hard-coded UI strings in widgets). Each string has a key, a default (English) value, and a translation per locale. Adding a locale is: add a translation file, add the locale to the supported list, and verify layout in that locale — no code change to screens. Pluralisation, gender, and date/number formatting use the platform's internationalisation support (Flutter `intl` / `flutter_localizations`), not hand-rolled rules. **Status: this is the architecture to be implemented; no translation files exist yet, and no locale beyond Arabic and English has been scoped.**
- **Language setting:** the app follows the device language where it is Arabic or English; otherwise it falls back to English. The user can override the language in Settings (independent of the device language). Changing the language changes the layout direction immediately (LTR ↔ RTL) without a restart.

### 15.2 Mirroring rules — what flips

In RTL, the layout mirrors horizontally. The rule is: **layout flips; meaning does not.**

| Flips (mirror in RTL) | Does not flip |
|---|---|
| Back arrow (points right in RTL, left in LTR) | Media-play icons (play triangle always points right — it indicates forward in time, not a direction in space) |
| Forward / next chevron | Phone / phone-down icons (a phone handset is not directional) |
| Send button position (end side: left in RTL, right in LTR) and send icon direction (the send arrow points to the end side) | Clock, calendar, and other non-directional icons |
| Message-bubble alignment and tail corner (§12.3.1) | Numbers, phone numbers, codes, and timestamps (see §15.4) |
| Avatar position in list rows (start side) and in bubbles | Images and user photos (never mirrored) |
| Progress direction (progress bars fill from the start side) | The BlablaX mark's geometry (the mark is symmetric in intent — it is not mirrored; see §4.1) |
| Swipe directions (swipe-to-reply, swipe actions — the gesture mirrors) | Charts and graphs' axes where the data is time-ordered left-to-right by convention (decide per chart; record the decision — do not mirror silently) |
| The logo lockup (mark + wordmark — the mark moves to the right of the wordmark in RTL) | The wordmark letterforms themselves (Latin letters are never mirrored) |
| Tab order and the order of actions in a dialog (primary action is at the end side) | The gradient direction in the logo (a brand asset — it does not mirror) |
| Drawer / navigation rail side (start side) | The "scroll to bottom" button (centred / end side by layout, not by an arrow that flips) |

**Implementation rule:** use Flutter's `Directionality` and start/end (`AlignmentDirectional`, `EdgeInsetsDirectional`, `BorderRadiusDirectional`) everywhere. Do not use absolute left/right for layout. A screen that uses a hard-coded `left` for a layout position is a defect, even if it looks right in LTR.

### 15.3 Arabic typography & layout

- Type scale and line heights: §7.3. The Arabic line heights are requirements, not preferences.
- **Text expansion:** Arabic strings are, on average, 15–30% longer than their English equivalents at the same meaning (and some are shorter). Layouts must accommodate expansion without truncation where the text matters (button labels, settings rows, dialog bodies). Buttons grow with their label; they do not truncate it. Where truncation is unavoidable (conversation preview, one line), it truncates with an ellipsis at the end side and the full text is available on opening the conversation.
- **Mixed-script text:** a sentence may contain Latin (a name, a brand, a URL) inside Arabic, and vice versa. The rendering must use the correct typeface per script (§7.1) and the correct bidi ordering (the platform's bidi algorithm — do not hand-roll it). A URL inside Arabic text is LTR and is not translated.
- **Overline / uppercase:** do not use uppercase or letter-spacing in Arabic (§7.3). Section headers that are uppercase in Latin are normal-case, 600-weight labels in Arabic.
- **Icons with text:** an icon that accompanies Arabic text sits at the start side of the text, with the same 8 px gap as in Latin.

### 15.4 Date, time & number formatting

| Item | Rule |
|---|---|
| Dates | Formatted by locale (`intl`): English — "1 Dec 2026" (short), "1 December 2026" (long); Arabic — the locale's standard date format, with the month name in Arabic. Never hard-code "Dec" or a numeric-only format as the display format. |
| Times | 12-hour with AM/PM in English where the locale uses it; 24-hour where the locale uses it — follow the locale, do not force one. Arabic times use the locale's convention. |
| Relative times | "Today", "Yesterday", weekday names ("Monday" / "الاثنين"), then the date. Relative labels are localised strings, not computed English. |
| Numbers | Western Arabic numerals (0–9) in both locales in v0.1 (§7.3 rule 4). Phone numbers, verification codes, counts, and durations always use Western Arabic numerals. |
| Phone numbers | Displayed LTR as a single unit, even inside RTL text (bidi isolation). Never split a phone number across a line break. |
| Durations | "0:32" (m:ss) for voice messages; "04:32" (mm:ss) for calls under an hour; "1:04:32" (h:mm:ss) above an hour. Tabular numerals so the width does not jump as the time counts. |
| Currency / units | Not used in the messaging UI in v0.1. If a future feature needs them, they follow the locale and are specified then — do not invent a format here. |

### 15.5 Localisation QA (specification — not yet performed)

Before a locale ships: (1) every string is translated by a human translator (no machine translation in the product UI); (2) every screen is reviewed in that locale at the longest expected string length; (3) RTL mirroring is checked screen by screen against §15.2; (4) dates, times, and numbers are checked against §15.4; (5) the empty/error states are checked in that locale (§18). **None of this QA has been performed yet.**

---

## 16. Accessibility

> **Target: WCAG 2.2 AA.** This is a requirement for the product, not an aspiration. A screen that does not meet it is not done. The checks below are written so that QA can verify them against an implementation; **no accessibility audit has been run yet, because no implementation exists.**

### 16.1 Principles

1. **Perceivable:** information is available by more than one sense (colour + text/icon, §6.6 rule 4).
2. **Operable:** everything is reachable and usable by keyboard, switch control, and touch — not only by precise pointer/touch.
3. **Understandable:** language is plain, errors name the fix, and the interface behaves consistently.
4. **Robust:** the interface works with the platform's assistive technologies (TalkBack on Android, VoiceOver on iOS, screen readers on web) using semantic roles, not custom hacks.

### 16.2 Contrast ratios (WCAG 2.2 AA — targets to verify at implementation)

| Pair | Required | Tokens involved |
|---|---|---|
| Body text on background / surface | **4.5:1** | `text.primary` on `background.default` / `surface.default` / `bubble.*` (both themes) |
| Large text (≥ 18 pt / 14 pt bold) on background | **3:1** | Headlines and display text |
| Muted / secondary text on background | **4.5:1** | `text.muted` (`#667085` light / `#98A2B3` dark) on its surfaces — **this is the pair most at risk; verify it first.** If `#667085` on `#FFFFFF` fails 4.5:1 for the size used, the muted colour or the size must change; the requirement does not bend. |
| Link text on background | **4.5:1** | `text.link` (`#4A4AC2` light / `#9D97E6` dark) |
| Icons (meaningful) on background | **3:1** | `icon.default` / `icon.muted` where the icon conveys meaning |
| Focus indicator on background | **3:1** | Focus ring (indigo 400) against the surface it sits on |
| Button text on button background | **4.5:1** | White on indigo 500 (primary); `text.primary` on transparent (secondary — against the surface behind it) |
| Bubble text on bubble background | **4.5:1** | `bubble.*.text` on `bubble.*` (all six bubble/background combinations, both themes) |
| Badge text on badge background | **4.5:1** | White on indigo (unread badge); teal 700 on teal tint (AI badge) |
| Placeholder text on field background | **4.5:1** (target — placeholders are often exempted in practice; BlablaX holds itself to 4.5:1 because the placeholder is the only label in the composer/search) | `text.muted` on `surface.subtle` / `surface.default` |

**Verification rule:** contrast is verified with a tool (not by eye) for every pair in this table, in both themes, at implementation time, and re-verified after any token change. The verification results are recorded (where — a QA note linked from §21). A pair that fails is fixed by changing the colour, not by declaring the text "large" or "decorative".

### 16.3 Touch targets & pointer

- **Minimum touch target: 44 × 44 pt/dp** for every interactive element (buttons, icon buttons, list rows' actions, tabs, chips, switches, menu items, reaction buttons). This is the BlablaX minimum; it is stricter than the WCAG 2.2 AA minimum of 24 × 24, and it is binding.
- **Spacing between targets:** at least 8 px between adjacent interactive elements, so a tap on one does not trigger its neighbour.
- **No hover-only actions on mobile.** Any action available on hover (web) must also be available by tap / long-press on mobile and by keyboard on web.
- **Drag targets:** swipe actions (§12.4) and the sheet drag handle (§12.12) must be operable without a precise drag — there is always a button alternative (row menu, close ×).

### 16.4 Focus, keyboard & screen readers

- **Focus order** follows the visual order (top-to-bottom, start-to-end in the current direction). Focus never jumps to an unrelated part of the screen. In a dialog/sheet, focus is trapped until it is dismissed; on dismissal, focus returns to the element that opened it.
- **Focus indicator:** a 2 px solid indigo ring (indigo 400, `#7A72DB`), offset 2 px outside the focused element, on all interactive elements, in both themes. The ring is never removed for aesthetic reasons. On web, `:focus-visible` semantics apply: the ring appears for keyboard focus; mouse users do not see it on click (but the pressed state still shows).
- **Screen-reader labels:** every icon-only button has an accessible label ("Send", "Attach", "More options", "Close"). Every image that conveys information has an alt label (sender name + "photo", or the caption); decorative images are hidden. Every switch announces its name and state. Every badge announces its meaning ("3 unread messages", not "3"). Every message bubble announces: sender (where relevant), message text, time, and delivery state (own messages) — in that order.
- **Roles & semantics:** buttons are buttons, tabs are tabs, dialogs are dialogs, lists are lists. Do not build a button out of a tappable text widget without the button role.
- **Live regions:** a new incoming message is announced politely ("New message from Sara") only when the conversation is not the one on screen; inside the open conversation, the message is not announced as an interruption (the user is already reading it). A snackbar is announced politely (§12.13). An error is announced assertively only if it blocks the user's current task.
- **Headings:** screens have a heading structure (screen title = heading 1 on web; section headers are headings where the platform supports them) so screen-reader users can navigate by heading.

### 16.5 Reduced motion

- When the OS requests reduced motion (or the user enables it in the app, if the PRD adds that setting), **all** of the following apply: durations collapse to 0 ms except opacity fades of ≤ 100 ms; no element translates, scales, rotates, or parallaxes; the typing indicator becomes a static "Typing…" text (no animating dots); the skeleton shimmer is static (§12.21); the recording pulsing dot is static; the send-button press has no scale animation (colour/opacity feedback only); page transitions are cross-fades of ≤ 100 ms or instant cuts.
- **Reduced motion is not "no feedback".** Feedback is preserved as an instant state change (colour, opacity, text) — it is the *movement* that is removed.

### 16.6 Dynamic Type & text scaling

- **The app must support the OS text-size setting (Dynamic Type on iOS, font scaling on Android, browser zoom on web).** Text scales with the setting; layout adapts (wrapping, growing rows, scrollable screens) rather than truncating or overlapping.
- **Test sizes:** the layout must remain usable at the largest accessibility text size (iOS AX5 / Android largest font). "Usable" means: no text is clipped, no button label is cut off, no two elements overlap, and every action remains reachable. Scrolling to reach content at a large text size is acceptable; clipping is not.
- **What does not scale:** icons (they scale only where the platform scales them with text — do not scale icons independently to match text), the logo mark, and the message-bubble tail geometry.
- **A separate in-app text-size control** (Settings → Appearance) is an open decision (§21). If it ships, it adjusts message text size only, in steps (Small / Default / Large / Extra large), and it does not replace OS Dynamic Type support.

### 16.7 Other accessibility requirements

- **Colour blindness:** no information is conveyed by colour alone (§6.6 rule 4). The red/green distinction (error/success, offline/online) always has a second cue (icon, text, shape).
- **Hearing:** no information is conveyed by sound alone (§17.3). Every sound has a visual equivalent.
- **Cognitive load:** one primary action per screen (§6.6 rule 1); destructive actions are separated and confirmed (§12.12); errors name the fix (§12.2); the interface does not time out a user's draft or a form without warning.
- **Language:** the interface language is the user's chosen language (§15.1); screen-reader pronunciation follows the locale. Mixed-script content is announced in the correct language per segment where the platform supports it.

---

## 17. Motion, Micro-Interactions, Haptics & Sound

### 17.1 Motion principles

Motion in BlablaX does three things and nothing else: (1) it shows **where** something came from or went to (a sheet slides up from the bottom; a message appears in the conversation); (2) it shows **whether** an action worked (a button press, a sent message, a successful save); (3) it shows **what is happening now** (typing, recording, loading). Motion that does none of these is removed.

- **Durations and easings:** §10. No animation exceeds 450 ms.
- **Message send:** the bubble appears with a 200 ms fade + 4 px rise (`motion.duration.base`, `motion.easing.standard`); the tick changes from clock → single → double → double-teal as the state changes, each change a 100 ms cross-fade. The send button has a 100 ms scale (0.98) on press.
- **New incoming message:** the bubble fades in (200 ms); the list scrolls to it only if the user is already at the bottom — if the user has scrolled up, the list does **not** jump; instead the "scroll to bottom" button appears with a count (§12.3.6).
- **Navigation:** screen transitions are 300 ms (`motion.duration.medium`, `motion.easing.standard`) — the new screen slides in from the end side (mobile) or cross-fades (web). The back transition reverses it. Tabs switch in 200 ms (§12.8).
- **Sheets, dialogs, menus:** §12.12.
- **Typing indicator:** three dots, each rising 4 px in sequence, 600 ms loop, staggered 150 ms (§10). Under reduced motion: static text (§16.5).

### 17.2 Haptics

Haptics are used sparingly, only where they confirm a physical-feeling action. They are **not** used for notifications, incoming messages, or ambient events.

| Event | Haptic | Notes |
|---|---|---|
| Send a message | Light impact (`UIImpactFeedbackStyle.light` / Android `HapticFeedback.lightImpact`) | Once, on send. Not on delivery/read. |
| Toggle a switch | Light impact | On the state change. |
| Long-press a message (menu opens) | Medium impact | Once, when the menu appears. |
| Start / stop a voice recording | Light impact on start; light impact on stop (send) / medium on cancel | The start haptic is the confirmation that recording began. |
| Error (failed send, failed action) | Notification-error pattern (`UINotificationFeedbackType.error`) | Only for an error the user caused or must act on — not for a background failure they cannot fix. |
| Success (group created, settings saved) | Notification-success pattern, light | Only where there is no other clear confirmation. Do not haptic every save. |
| Incoming message / call | **None** (sound/vibration settings govern this — see §17.3) | Haptics are not a notification channel in BlablaX. |

**Rules:** haptics respect the OS haptic setting; if the user has haptics off, nothing above fires. Haptics never fire in the admin dashboard (web) or on Flutter web desktop. Haptics are tested on a real device, not assumed from the API name.

### 17.3 Sound

- **Default: all in-app sounds are off.** BlablaX ships silent. A sound plays only if the user turns sounds on in Settings → Notifications, and only for the events the user enables there.
- **Sounds that may exist (if the user enables them):** message sent (a short, soft tick — not a "whoosh"), message received (a single soft tone), call ringtone (the OS ringtone / a single BlablaX tone — the tone is an open decision, §21). No other in-app sounds are specified in v0.1.
- **Rules:** a sound is never the only signal (§16.7 — every sound has a visual equivalent); sounds are short (< 1 s, except the ringtone, which follows the OS call-ringing behaviour); sounds respect the device's silent / Do Not Disturb mode; there is no sound on opening a screen, switching a tab, or toggling a switch.
- **Voice notes and calls** are user content / OS-managed audio, not "in-app sounds", and are not covered by the off-by-default rule.

---

## 18. Empty, Loading, Error & Offline States

> **Copy status:** all copy in this section is **draft copy**. It is written here so that designers and implementers have words to lay out against, and so that a copywriter has a starting point to revise. It has not been reviewed by a copywriter, tested with users, or translated. Do not treat any line in this section as final product copy. Arabic translations are **not** provided in this version and must be produced by a native Arabic copywriter — do not machine-translate the English drafts into the interface.

**Visual spec (applies to all four states):**

| State | Visual form |
|---|---|
| Empty | Illustration (§11.2, max 200 px) + headline (`headline.md`) + body (`body.md`, muted, max 2 lines) + one primary action (where there is a next step) — §12.20. No error colour, no warning colour. |
| Loading | Skeleton (§12.21) for first load; spinner (24 px, indigo) for pagination / refresh / in-button loading (§12.1). No text that says "Loading…" except for screen-reader announcement (§12.21). |
| Error | Small illustration (120 px, muted) **or** an error icon (28 px, error colour) + headline + body (what happened, in plain words) + primary "Retry" action + secondary action where one exists ("Go back", "Contact support"). Error colour is used for the icon and the headline only — the body is muted text, not red. |
| Offline | Warning-tint banner (§12.22) at the top of the list + per-message queued state in the conversation (§12.3.7) + a snackbar when connectivity returns (§12.13). No full-screen "You are offline" page — the app remains usable offline for drafting and reading cached content. |

### 18.1 Draft copy — empty states

| Screen / context | Headline (draft) | Body (draft) | Action (draft) |
|---|---|---|---|
| Chats — no chats | "No chats yet" | "Start a new conversation, or create a group to bring people together." | Primary: "Start a new chat" |
| Conversation — no messages | "No messages yet" | "Say hello to start the conversation." | None (the composer is the action) |
| Calls — no calls | "No calls yet" | "Calls you make or receive will appear here." | None |
| Search — no results | "No results for '{query}'" | "Check the spelling, or try a different search." | Secondary: "Clear search" |
| Conversation search — no results | "Nothing found in this chat" | "Try a different word, or search all chats instead." | Secondary: "Search all chats" |
| Archived — none | "No archived chats" | "Chats you archive will appear here." | None |
| Agents — none | "No agents yet" | "Create an agent to help with tasks, or start a chat with the AI Assistant." | Primary: "Create an agent" · Secondary: "Chat with AI Assistant" |
| Group — no members (admin) | "No members yet" | "Add people to this group to get started." | Primary: "Add members" |
| Channel — no announcements | "No announcements yet" | "Announcements from admins will appear here." | None (non-admin) / Primary: "Post an announcement" (admin) |
| Shared media — none | "No media shared yet" | "Photos, videos, and files shared in this chat will appear here." | None |
| Admin — moderation queue clear | "Queue clear" | "There are no reports waiting for review." | None |
| Admin — no users match | "No users match your search" | "Try a different search, or clear the filters." | Secondary: "Clear filters" |
| AI chat — first run | "Hello, I'm your AI Assistant" | "I can help you write, summarise, and plan. I'm an AI — I'll always say so, and you can check my work." | Suggestion chips (§12.15) |

### 18.2 Draft copy — loading states

Loading states have **no user-facing copy** in v0.1, except where a load is long enough that silence would look like a failure. In that case, and only then, a single line is shown: "Loading your chats…" (with the noun changed per screen). The line is `body.md`, muted, centred under the skeleton/spinner. Do not write cheerful loading copy ("Fetching your awesomeness…"). Do not show a percentage unless the load is a download with a known total (media download, §12.18).

### 18.3 Draft copy — error states

| Context | Headline (draft) | Body (draft) | Actions (draft) |
|---|---|---|---|
| Screen couldn't load | "Couldn't load this screen" | "Something went wrong. Check your connection and try again." | Primary: "Retry" · Secondary: "Go back" |
| Couldn't load older messages | (inline card, no headline) | "Couldn't load older messages." | Text action: "Retry" |
| Message failed to send | (per-message, §12.3.6) | "Couldn't send. Tap to retry." | Tap the message status to retry |
| Verification code wrong | (field error, §12.2) | "That code doesn't match. Check it and try again." | Text action: "Resend code" |
| AI unavailable | "AI Assistant is unavailable" | "The AI service isn't responding right now. Your messages are saved — try again in a moment." | Primary: "Retry" |
| Call failed | "Call couldn't connect" | "Check your connection and try again." | Primary: "Try again" · Secondary: "Close" |
| Upload failed | (inline, on the attachment) | "Upload failed." | Icon action: retry |
| Admin action failed | "Couldn't complete that action" | "Try again. If it keeps happening, contact support." | Primary: "Retry" |
| Something went wrong (generic, last resort) | "Something went wrong" | "Try again. If it keeps happening, contact support." | Primary: "Retry" |

**Error-copy rules:** name what happened, in plain words, without blame ("Couldn't send" — not "You failed to send"); name the fix where there is one; never show a raw error code, stack trace, or HTTP status to the user (those go to logs, per `ARCHITECTURE.md`); never use the word "error" in the headline unless the user needs to distinguish it from a warning.

### 18.4 Draft copy — offline states

| Context | Copy (draft) | Visual |
|---|---|---|
| Offline banner (Chats list) | "You're offline — Messages will send when you reconnect." | Warning-tint banner, warning icon, §12.22 |
| Message queued (conversation) | Status under the queued message: "Will send when you're back online" (`caption.md`, muted, with a clock icon) | Per-message, §12.3.7 |
| Back online | Snackbar: "Back online" | Success snackbar, §12.13, auto-dismiss 4 s |
| AI while offline (AI chat) | Composer placeholder: "AI Assistant needs a connection" + a line above the composer: "You're offline. AI replies need a connection — you can still write your message and send it when you're back online." | Composer disabled for sending to AI (drafting allowed); the send button is disabled with the reason visible |
| Call while offline | "You're offline. Connect to make a call." (in the Calls list, as an inline note above the call button) | Inline note, warning tint |

**Offline rules:** the app never blocks reading cached content or drafting a message when offline. Sending is queued, not refused. The offline state is always visible (banner / per-message status) — the user is never left wondering whether a message sent.

---

## 19. Do / Don't Guidance

### 19.1 Brand & visual

| Do | Don't |
|---|---|
| Use indigo for the primary action and teal for AI/live states — and only for those. | Don't use the gradient on buttons, bubbles, text, or backgrounds (§6.1). |
| Use the single-colour mark in the product UI. | Don't recolour, stretch, or add effects to the logo (§4.6). |
| Keep the interface calm: one primary action, restrained colour, no pulsing badges. | Don't add gamification, streaks, or attention-grabbing animation. |
| Use the token tables (§6–§10) for every value. | Don't hard-code a colour, size, radius, or duration in a component. |

### 19.2 Messaging

| Do | Don't |
|---|---|
| Label AI messages as AI — badge, tint, and avatar together (§12.3.3). | Don't present an AI reply as if a human wrote it. |
| Show encryption status where it matters — header + first-run system message (§12.3.2). | Don't badge a conversation as encrypted unless the state is verified. |
| Make delivery/read states exact and visible (§12.3.6). | Don't invent a delivery state for a message that hasn't left the device. |
| Keep message text at 17 sp and bubbles at most 75% wide (§7.2, §8.3). | Don't shrink message text to fit more on screen. |

### 19.3 Layout, RTL & localisation

| Do | Don't |
|---|---|
| Design every screen in Arabic RTL as well as English LTR, from the start (§15). | Don't design LTR-only and "flip it later". |
| Use start/end, never hard-coded left/right, for layout (§15.2). | Don't mirror images, numbers, phone numbers, or the play icon. |
| Use Arabic line heights for Arabic text (§7.3). | Don't use Latin line heights for Arabic, and don't use italics or letter-spacing in Arabic. |
| Externalise every string; never hard-code UI copy in a widget (§15.1). | Don't machine-translate product copy into the interface. |

### 19.4 Accessibility & motion

| Do | Don't |
|---|---|
| Meet WCAG 2.2 AA, including the 44 pt touch target and 4.5:1 body-text contrast (§16). | Don't convey meaning by colour alone. |
| Give every icon button a screen-reader label; trap focus in dialogs (§16.4). | Don't remove the focus ring for aesthetics. |
| Respect reduced motion (§16.5) and support Dynamic Type (§16.6). | Don't animate for decoration, and don't exceed 450 ms (§10). |
| Keep sounds off by default (§17.3). | Don't add a sound without a visual equivalent. |

### 19.5 Copy & tone

| Do | Don't |
|---|---|
| Write plainly, name the fix in errors, and keep system copy free of emoji and exclamation marks (§2.4). | Don't use "simply", "just", "easy", or "obviously" (§2.4). |
| Use the draft copy in §18 as a starting point for a copywriter. | Don't ship the draft copy as final without review and translation. |

---

## 20. Cross-References

| Document | What it defines | How this document relates to it |
|---|---|---|
| `PRD.md` | Product requirements: features, scope, user stories, acceptance criteria, release phasing. | This design system specifies **how** the features in the PRD look, feel, and behave. Where the PRD and this document disagree on scope (for example whether a feature ships), the PRD governs scope; where they disagree on appearance or interaction, this document governs. Open scope questions named here (backup/restore, community model, agent configuration, multi-tenancy, scheduled-theme UI, in-app text-size control, ringtone) are PRD decisions — see §21. |
| `ARCHITECTURE.md` | System architecture: platforms, backend, data, security, encryption, realtime, AI gateway. | This document states **what must be shown** (E2EE badge, verification state, AI labelling, presence, delivery/read states); `ARCHITECTURE.md` defines **what is true** (whether a conversation is encrypted, whether an identity is verified, how presence is computed). A badge in this document must never claim a state that `ARCHITECTURE.md` does not provide. |
| `API_SPEC.md` | API contracts: endpoints, payloads, realtime events, error codes. | Component states in this document (delivery/read ticks, typing, presence, AI streaming, queued send, error copy) depend on the states and events `API_SPEC.md` exposes. If `API_SPEC.md` does not expose a state this document requires (for example a "read" event for a given conversation type), that is a gap to raise — not a reason to fake the state in the UI. |

**Reading order for a new contributor:** `PRD.md` (what are we building) → `ARCHITECTURE.md` (how is it built) → `API_SPEC.md` (what does the client receive) → this document (how does it look and feel). This document does not replace any of the other three.

---

## 21. Document Control & Open Decisions

### 21.1 Version history

| Version | Date | Change |
|---|---|---|
| v0.1 | 2026-12-01 | Initial design-system specification (Phase 1, documentation only). No screens built. |
| v0.2 | 2026-12-01 | Premium redesign, implemented in Flutter code (§22). New token file `mobile/lib/core/theme/design_tokens.dart`, premium widgets, gradient own-bubbles, glass cards, gradient FAB/send, story rings, glowing presence, elegant navigation. `flutter analyze`: 0 errors. No APK; not seen on a device. |

### 21.2 What this version does not contain

- No finished logo files, app-icon assets, illustration assets, or icon set (see §4, §11).
- No Figma file, no component library, no coded components, no screenshots.
- No final product copy and no Arabic translations (draft copy only, §18).
- No usability-test, accessibility-audit, or contrast-verification results (no implementation exists to test).
- No decisions on the open items in §21.3.

### 21.3 Open decisions (to be resolved in a later revision, with the deciding document named)

| # | Decision | Decided by / in | Status in v0.1 |
|---|---|---|---|
| 1 | Approve the proposed tagline (§1.3) or choose another; approve its Arabic translation. | Brand decision; recorded here when made. | Proposed only. |
| 2 | Final logo geometry (Bézier control points, wordmark letterforms) and the approved asset pack. | Logo designer; reviewed against §4. | Specified, not drawn. |
| 3 | Icon set: licensed set vs. custom-drawn icons (§11.1). | Design + engineering; licence check required. | Not chosen. |
| 4 | Dark app-icon variant (same solid indigo, or a dark variant). | Design; §4.7. | Open. |
| 5 | Arabic numerals: Western Arabic (0–9) is the v0.1 default; whether Eastern Arabic numerals (٠–٩) become a user preference. | PRD. | Default specified; preference open. |
| 6 | Scheduled-theme UI: exact schedule picker (times, sunset/sunrise source, per-day settings). | PRD + design. | Mode specified; UI open. |
| 7 | In-app text-size control (in addition to OS Dynamic Type). | PRD. | Open (§16.6). |
| 8 | Backup / restore scope for first release (§13.2). | PRD. | Conditional. |
| 9 | Community model: communities containing groups vs. channels as a separate type (§13.6). | PRD. | Assumes the PRD's model. |
| 10 | Agent-configuration surface: model/capability choices exposed to the user (§13.8). | PRD. | Listed, not defined. |
| 11 | Multi-tenancy in the admin dashboard (§13.10). | PRD / `ARCHITECTURE.md`. | Conditional. |
| 12 | Reaction-picker contents (the 6 quick reactions + full picker). | PRD. | UI specified; contents open. |
| 13 | Location / contact sharing: whether it ships, and its full spec (§12.3.4). | PRD. | Row only; full spec open. |
| 14 | Ringtone: OS ringtone vs. a BlablaX tone (§17.3). | Design + PRD. | Open. |
| 15 | The exact display name of the AI assistant ("BlablaX AI" vs. "AI Assistant") (§13.8). | PRD. | To confirm. |
| 16 | Contrast-verification results for every pair in §16.2, in both themes. | QA, at implementation. | Not yet performed. |
| 17 | Accessibility audit (WCAG 2.2 AA) against an implementation. | QA, at implementation. | Not yet performed. |

### 21.4 How to change this document

1. Propose the change with the reason and the screens/components it affects.
2. Update the affected section(s) and add a row to §21.1 (version history).
3. If a token value changes, note it in §21.1 — token changes are design-system changes (§5.3).
4. If a decision in §21.3 is resolved, move it out of the open list and record the decision and its date in §21.1.
5. Do not edit this document to claim that a screen or component is built. Implementation status belongs in the project tracker / PRD, not in the design-system version history.

---

---

## 22. Premium Redesign — v0.2 (implemented in code)

> **Status:** implemented in `mobile/lib/` on 2026-12-01. `flutter analyze`: **0 errors** (9 pre-existing warnings/infos, 1 of them in the new theme file). No APK exists and the redesign has not been run on a device — visual QA on a real phone is still required before any claim about how it looks in hand.

### 22.1 Design intent — why it looks more premium than a plain messenger

WhatsApp's visual language is deliberately utilitarian: flat green, square-ish bubbles, dense lists, one accent colour. BlablaX v0.2 deliberately diverges on every one of those axes:

| Dimension | WhatsApp (reference point) | BlablaX v0.2 |
|---|---|---|
| Identity colour | Single flat green | Deep violet → indigo → teal **gradient** (135°), used only where it earns attention |
| Surfaces | Flat white / flat dark grey | **Porcelain light** (`#F6F5FB`) and **violet-black dark** (`#0E0B1E`), glass cards with soft layered shadows |
| Corners | Small, uniform radii | Generous radii: cards 20, sheets 28, inputs pill-shaped, bubbles 22 with a directional tail |
| Own bubbles | Solid flat green, dark text | **Gradient violet → teal, white text**, soft shadow, tail corner flattened on the sender's side (mirrors in RTL) |
| AI | No equivalent | Teal-tinted bubbles with a teal border and a labelled **AI badge** — AI is always visibly AI |
| Avatars | Plain circles | **Gradient story rings** on unread chats; glowing online dot (only where presence data exists — never faked) |
| Primary actions | Flat coloured buttons | **Gradient circular FAB / send button** with a floating shadow |
| Navigation | Tab bar with flat icons | Elegant pill-indicator bottom navigation, outlined icons unselected / filled icons selected |
| Calls | Plain dark screen | **Dark gradient stage** (violet → black → deep teal), gradient ring avatar, glass control buttons, gradient end-call button |
| Typography | System default | Explicit scale (display 32 → caption 13) with **script-aware line heights**: Arabic body 1.75, Latin 1.55, so Arabic never clips diacritics |

No WhatsApp feature is claimed: this is a visual-language upgrade of the screens BlablaX already has. Features that do not exist (stories, real presence, real calls) are **not** faked — e.g. the ring marks *unread* chats, not stories, and no online dot is shown where the data model has no presence field.

### 22.2 Premium colour tokens (override §6 for implemented screens)

| Token | Light | Dark | Usage |
|---|---|---|---|
| `color.brand.violet` | `#6D5DF6` | `#6D5DF6` | Gradient start, primary actions |
| `color.brand.indigo` | `#5B4DFF` | `#5B4DFF` | Gradient middle, primary |
| `color.brand.teal` | `#14C8B8` | `#14C8B8` | Gradient end, AI / live accent, read receipts |
| `color.brand.gradient` | violet → indigo → teal | same | FAB, send button, own bubbles, avatar rings |
| `color.background.default` | `#F6F5FB` | `#0E0B1E` | App background (porcelain / violet-black) |
| `color.surface.default` | `#FFFFFF` | `#1A1533` | Cards, sheets, app bar |
| `color.surface.elevated` | `#FFFFFF` | `#241E44` | Dialogs, menus |
| `color.surface.subtle` | `#EEEAF9` | `#2A2350` | Search field, pressed rows |
| `color.text.primary` | `#17122E` | `#F4F2FF` | Primary text |
| `color.text.secondary` | `#4B4566` | `#C6C0E6` | Secondary text |
| `color.text.muted` | `#8A84A6` | `#8B84B0` | Placeholders, captions |
| `color.border.default` | `#E6E2F2` | `#2E2752` | Borders, dividers |
| `color.bubble.own` | gradient (white text) | gradient (white text) | Own messages |
| `color.bubble.other` | `#FFFFFF` + border | `#262240` | Incoming messages |
| `color.bubble.ai` | `#E2F8F5` + teal border | `#123A35` + teal border | AI / agent messages |
| `color.presence.online` | `#22C55E` + teal glow | `#22C55E` + teal glow | Online dot (presence data only) |
| `color.read.receipt` | teal on plain, white on gradient | teal on plain, white on gradient | Read ticks |

**Gradient rule (v0.2, binding):** the gradient is for primary actions, own bubbles, avatar rings, and brand moments only. Never for body text, list backgrounds, or full screens (the call screen's dark stage gradient is the single exception, because it is a full-screen moment, not a list).

### 22.3 Typography (override §7 for implemented screens)

Scale: display 32 / headline 24 / title 20 / title-small 17 / body-large 17 / body 16 / body-small 15 / label 15 / caption 13 / overline 11, weights 400–700. Line height is script-aware: Arabic body 1.75, Latin 1.55; Arabic display/headline 1.5, Latin 1.25–1.33. Implemented in `BlablaXTypography.styleFor()` (locale-aware) and in the `TextTheme` in `AppTheme`.

**Fonts — bundled since the council-proposals work (2026-12-02).** Per council proposal 2, the Arabic face is **Cairo** (variable font, weights 200–1000, OFL), with **Tajawal** (400/500/700, OFL) as fallback, then IBM Plex Sans Arabic, then Inter. Files live in `mobile/assets/fonts/` (`Cairo.ttf`, `Tajawal-Regular/Medium/Bold.ttf`, downloaded from github.com/google/fonts) and are declared in `pubspec.yaml`; `AppTheme` sets `fontFamily: 'Cairo'` with `fontFamilyFallback: ['Tajawal', 'IBM Plex Sans Arabic', 'Inter']`. Inter itself is still not bundled — Latin text renders in Cairo/Tajawal's Latin glyphs first, then the system font. If a font file is ever missing, Flutter falls back down the list instead of silently switching faces.

### 22.4 Spacing, radius, shadow (override §8–§9 for implemented screens)

- Spacing: 4pt grid, screen padding 20, section gap 24, card padding 16.
- Radius: card 20, sheet 28 (top corners), bubble 22 with one 6px tail corner, pill 999 for inputs/buttons/badges.
- Shadows: layered soft shadows — card `0 4px 16px` + `0 12px 32px` at 4–8% opacity (light) / 25–45% black (dark); floating actions get a violet-tinted 24px shadow; the online dot gets a teal glow.
- Motion: fast 120ms / base 220ms / medium 320ms / slow 450ms, `easeOutCubic` standard.

### 22.5 Components introduced in v0.2

All in `mobile/lib/shared/widgets/premium_widgets.dart`, all token-driven:

| Component | What it is |
|---|---|
| `PremiumAvatar` | Gradient-ring avatar; ring marks unread chats; optional glowing online dot (presence data only) |
| `GlassCard` | Translucent card, soft border, layered shadow, optional tap |
| `GradientActionButton` | Gradient circular action button (FAB, send, end-call with danger gradient) |
| `AiBadge` | Teal pill labelled "AI" with a sparkle icon — never icon-only |
| `UnreadBadge` | Gradient unread-count pill (caps at 99+) |
| `SectionHeader` | Violet small-caps section label for settings groups |

### 22.6 Screens restyled in v0.2

| Screen | File | What changed |
|---|---|---|
| Theme (light + dark) | `lib/core/theme/app_theme.dart`, `lib/core/theme/design_tokens.dart` | Full premium ThemeData: pill inputs, pill buttons, glass cards, pill navigation indicator, violet switch, floating snackbar; theme choice in Settings now actually drives the app (`app.dart` watches `themeModeProvider`) |
| Chat list | `features/chat/presentation/screens/conversation_list_screen.dart` | Gradient avatars with unread rings, gradient unread pills, teal unread time, bold unread preview, pill search, gradient FAB |
| Chat conversation | `features/chat/presentation/screens/chat_screen.dart` | Gradient own bubbles (directional tail, RTL-mirrored), avatar + video/voice call actions in the app bar, glass pill input bar with gradient send button |
| Message bubble | `features/chat/presentation/widgets/message_bubble.dart` | Gradient own bubble, teal/white read ticks, 22px directional radius, soft shadow |
| Settings / profile | `features/settings/presentation/screens/settings_screen.dart` | Gradient-ring profile card, glass section cards, violet section headers |
| Calls | `features/calls/presentation/screens/call_screen.dart` | Dark gradient stage, gradient-ring avatar with glow, glass controls, gradient end-call button (UI state only — calls are still not wired) |
| AI agents | `features/ai/presentation/screens/agent_list_screen.dart` | Glass agent cards, gradient avatars, AI badges, gradient FAB |
| AI chat | `features/ai/presentation/screens/ai_chat_screen.dart` | Teal AI bubbles with AI badge, gradient user bubbles, glass pill input with gradient send |
| Home navigation | `lib/core/router/app_router.dart` | Outlined/filled icon pairs, pill indicator (via theme) |

### 22.7 What v0.2 deliberately did not do

- No navigation or routing changes; no new screens; no new features.
- No fake states: no invented presence, stories, or call connectivity.
- No font files bundled (see §22.3); no screenshots or on-device visual QA yet.
- No APK. The redesign changes the Flutter code only.

### 22.8 Council proposals — chat UI rules (2026-12-02, implemented)

Council proposal 2, final list: fixed colours, fixed status corner, RTL bubbles right, Cairo/Tajawal font. Implemented in `message_bubble.dart` + `design_tokens.dart`:

- **Fixed bubble colours by message type, never by time.** Text own bubbles: brand violet→indigo→teal gradient; text incoming: fixed surface. Voice notes: fixed teal gradient (own) / fixed teal-tinted surface (incoming) — see `BlablaXColors.voiceGradient`, `voiceBubbleLight/Dark`, and `BlablaXColors.bubbleFillFor()`. No time-based gradients anywhere.
- **Status corner: fixed, high-contrast, no animation.** Time + delivery ticks sit in a fixed bottom-end pill with a 12%-opacity scrim so they stay legible on any bubble fill. There are no animated status indicators.
- **RTL:** own bubbles align right (`Alignment.centerRight`); the tail corner mirrors via `BlablaXRadius.bubbleRadius(isMine:)`, which is directional.
- **Font:** Cairo primary, Tajawal fallback (see §22.3).

*End of BlablaX Design System v0.2 — Premium redesign (2026-12-01). Implemented in code; `flutter analyze`: 0 errors; no APK.*
