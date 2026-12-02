# BlablaX — Product Requirements Document (PRD)

| Field | Value |
|---|---|
| **Product** | BlablaX — messaging + AI communication ecosystem |
| **Version** | v0.1 — Phase 1 |
| **Date** | 2026-12-01 |
| **Status** | **Draft — documentation only** |
| **Phase status** | Phase 1 is documentation only. **All runtime features are Not implemented.** Nothing in this document claims that any feature has been built, deployed, or tested. |
| **Owners** | Product Owner (TBD) · Engineering Lead (TBD) · Design Lead (TBD) · Security / Privacy Owner (TBD) |
| **Audience** | Product, engineering, design, QA, security, operations, support, and future reviewers of the BlablaX documentation set |
| **Companion documents** | `ARCHITECTURE.md`, `DATABASE_SCHEMA.md`, `API_SPEC.md`, `SECURITY.md`, `DESIGN_SYSTEM.md`, `ROADMAP.md`, `TESTING_STRATEGY.md`, `FEATURE_MATRIX.md` (see §14 Traceability) |

> **How to read this document**
>
> - This PRD defines **what** BlablaX must do and **how success will be judged**. It does not define **how** it is implemented — that is the job of `ARCHITECTURE.md`, `DATABASE_SCHEMA.md`, and `API_SPEC.md`.
> - Requirements are numbered by area (e.g. `REQ-AUTH-001`, `REQ-MSG-001`, …) and carry a priority — **Must / Should / Could** — plus acceptance criteria and dependencies. A requirement is not satisfied by being written here; it is satisfied only when it is implemented and verified under `TESTING_STRATEGY.md`.
> - Every performance figure in this document is a **target**, not a measured result. No performance, reliability, or usage number in this PRD has been measured, because no runtime feature exists yet.
> - Every quota, limit, and plan dimension is **admin-configurable**. Illustrative default ranges in §10 are labelled as configurable defaults, not as final commercial decisions. **No prices are stated in this document.**
> - Where a decision has not been made, this PRD says so explicitly in §12 Open Questions rather than inventing an answer.
> - Terminology: **user** = a human account holder; **agent** = an AI agent acting under a user's or workspace's authorization; **workspace / organisation** = an admin-managed collection of users (Business / Enterprise); **community** = a large collection of groups and channels under one umbrella; **channel** = a broadcast / announcement feed, normally one-to-many.

---

## Table of contents

1. [Product vision](#1-product-vision)
2. [Problem](#2-problem)
3. [Goals and non-goals](#3-goals-and-non-goals)
4. [Success metrics](#4-success-metrics)
5. [Personas](#5-personas)
6. [User stories by epic](#6-user-stories-by-epic)
7. [Functional requirements](#7-functional-requirements)
8. [Non-functional requirements](#8-non-functional-requirements)
9. [Platform and scope boundaries](#9-platform-and-scope-boundaries)
10. [Subscription plans](#10-subscription-plans)
11. [Scope: MVP vs v1 vs later](#11-scope-mvp-vs-v1-vs-later)
12. [Assumptions, open questions, and risks](#12-assumptions-open-questions-and-risks)
13. [Release and acceptance gates](#13-release-and-acceptance-gates)
14. [Traceability](#14-traceability)
15. [Document control](#15-document-control)

---

## 1. Product vision

**BlablaX is a messaging platform that combines the simplicity of everyday chat, the flexibility of large communities, and an AI operating environment — in one place, without the user having to leave the conversation to get work done.**

A person opens BlablaX to talk to a friend, run a family group, follow a community channel, join a voice call, share a file — and, in the same app, ask an AI assistant a question, delegate a task to an AI agent, let an authorised agent summarise a busy group, or automate a routine workflow. Human-to-human messaging is the foundation; AI is a participant in the conversation, not a separate app bolted on the side.

### 1.1 Vision statement

> *Every conversation in BlablaX can become productive — a chat, a call, a community, or an AI-assisted workflow — while staying private, fast, and under the user's control.*

### 1.2 What makes BlablaX distinct

| Dimension | BlablaX position |
|---|---|
| **Simplicity** | WhatsApp-like: phone-number or email sign-up, a chat list, 1:1 and group chats that work immediately, with no setup required to send a first message. |
| **Flexibility** | Telegram-like: large groups, communities and channels, public and private spaces, rich media, bots/agents, and powerful admin and moderation controls. |
| **AI as an environment** | Human-to-AI chat, human-to-agent delegation, agent-in-group (only when explicitly authorised), agent-to-agent collaboration (only when explicitly authorised), and workflow automation — all governed by the same identity, permission, and audit rules as human messaging. |
| **Privacy by design** | End-to-end encryption (E2EE) for 1:1 and group messaging using the Signal Protocol (X3DH + Double Ratchet, Sender Keys for groups) via libsignal. The server must not be able to read E2EE message content. AI features that require server-side processing must be explicit, opt-in where they touch message content, and governed by `SECURITY.md`. |
| **Provider independence (AI)** | A provider-independent AI Gateway with adapters for OpenAI, Anthropic Claude, Google Gemini, and OpenAI-compatible self-hosted inference (vLLM / Ollama). AI provider credentials live only on the backend. Switching providers must not require a client release. |
| **International-first** | Arabic (RTL) and English (LTR) from day one, with Latin Inter and Arabic IBM Plex Sans Arabic typography, light / dark / dynamic themes, and an interface that is fully usable in either direction. |

### 1.3 Product principles

1. **Messaging first.** AI must never make basic messaging slower, harder, or less reliable. If AI is unavailable, messaging still works.
2. **Explicit authorisation.** An agent does nothing in a group, channel, or on a user's behalf unless a human explicitly authorised it, within a stated scope, and the authorisation can be revoked.
3. **Visible AI.** AI-generated content, agent actions, and automated messages must be clearly labelled as such. A user must always be able to tell whether they are talking to a human, an AI, or an agent acting for a human.
4. **Privacy is a feature, not a setting buried in a menu.** E2EE, disappearing messages, and data controls are first-class, discoverable, and explained in plain language.
5. **No silent failure.** Offline, degraded, or unavailable states are shown honestly, with what is queued, what failed, and what the user can do next.
6. **Admin-configurable, not hardcoded.** Quotas, limits, plan features, and moderation policy are configuration, not code constants (see §10).

---

## 2. Problem

### 2.1 The problem for users

People today split their communication and their AI use across many apps:

- **Fragmentation.** Family chat in one app, a community in another, work in a third, and an AI assistant in a fourth. Context is lost at every switch; files, decisions, and history live in different places.
- **AI is a side door.** Today's AI assistants live outside the conversation. To use one, a user must copy text out of a chat, paste it into another app, and copy the answer back. Groups cannot benefit from AI at all unless a human acts as the courier.
- **Communities are hard to run well.** Large groups and channels need moderation, onboarding, roles, and search — but the tools are either too weak (small-group apps) or too complex (forum software).
- **Privacy trade-offs feel forced.** Users are asked to choose between convenient AI features and end-to-end encryption, with little transparency about what the server or the AI provider sees.
- **Language and accessibility are afterthoughts.** Arabic RTL support, right-to-left layouts, and accessible design are often added late and incompletely, leaving Arabic-speaking users with a second-class experience.

### 2.2 The problem for businesses and organisations

- Small businesses answer the same customer questions repeatedly, in chat, with no shared inbox, no automation, and no handover between people and agents.
- Enterprises need auditability, data controls, admin-managed accounts, and moderation — but consumer messaging apps do not provide them, and enterprise tools do not feel like messaging.
- Developers and power users want to automate routine communication (summaries, triage, reminders, cross-posting) but must build one-off integrations per app.

### 2.3 Who this is not for (at this stage)

BlablaX v0.1 does not aim to replace email, replace a full CRM, replace a video-conferencing suite, or serve as a public social network. See §3.2 Non-goals and §11 Out of scope.

---

## 3. Goals and non-goals

### 3.1 Goals

| # | Goal | Why it matters |
|---|---|---|
| G1 | **A dependable everyday messenger.** 1:1 and group messaging, media, voice/video calls, and offline behaviour that users trust for daily communication. | Without this, nothing else matters. AI on top of an unreliable messenger is not a product. |
| G2 | **Communities and channels that scale.** Large groups, communities, and broadcast channels with roles, moderation, and discoverability controls. | This is where BlablaX differs from a simple chat app and where admins and creators get value. |
| G3 | **AI inside the conversation.** Human-to-AI chat, delegable agents, and authorised agent participation in groups and workflows — labelled, scoped, and revocable. | The core differentiator; the reason BlablaX is an "AI communication ecosystem" rather than another chat app. |
| G4 | **Privacy users can verify, not just trust.** E2EE by default for 1:1 and group messages, transparent data handling, and explicit consent for any server-side AI processing of message content. | Trust is the precondition for people moving their real conversations to a new app. |
| G5 | **Arabic-first international quality.** Full RTL Arabic and LTR English from the first release, with accessible design (WCAG 2.2 AA) and a consistent design system. | A large part of the intended audience communicates in Arabic; quality here is a product requirement, not localisation polish. |
| G6 | **A sustainable, configurable business model.** Free / Plus / Pro / Business / Enterprise tiers with admin-configurable quotas and features, upgrade/downgrade, and billing history — without hardcoding commercial terms into the product. | The product must be able to grow and be operated commercially without a rewrite. |
| G7 | **An operable, observable platform.** Admin dashboard, moderation tooling, audit logs, and observability sufficient to run BlablaX in production (see `ARCHITECTURE.md` and `SECURITY.md`). | A product that cannot be operated, moderated, or debugged cannot be shipped responsibly. |

### 3.2 Non-goals

| # | Non-goal | Notes |
|---|---|---|
| NG1 | Replacing email, CRM, or a full video-conferencing suite. | BlablaX may integrate with or export to such tools later; it does not aim to be them in v1. |
| NG2 | A public social network / public feed / algorithmic discovery timeline. | Channels and communities are opt-in spaces; there is no global public feed in scope. |
| NG3 | Building a new encryption protocol. | BlablaX uses the Signal Protocol via libsignal. No custom cryptography is in scope (see `SECURITY.md`). |
| NG4 | Building or training a foundation AI model. | BlablaX integrates providers through the AI Gateway. Model choice is configuration. |
| NG5 | Monetisation through selling user data or advertising inside private chats. | Out of scope as a product direction; any future advertising model would require a separate decision and is not assumed here. |
| NG6 | Full feature parity with WhatsApp and Telegram on day one. | MVP deliberately covers the core set in §11. Parity is a multi-release programme, not an MVP criterion. |

---

## 4. Success metrics

> **All metrics in this section are definitions and targets to be measured after launch. Baselines are TBD — no baseline, measurement, or result exists yet, because no runtime feature is implemented. No number in this section is presented as measured.**

### 4.1 How success will be measured

| Area | Metric (definition) | Target (to be confirmed before launch) | Baseline |
|---|---|---|---|
| Activation | % of new accounts that send a first message within 24 hours of sign-up | TBD — set before MVP launch | TBD |
| Retention | D7 / D30 retention of activated users | TBD — set before MVP launch | TBD |
| Messaging reliability | % of sent messages delivered to the recipient's device(s) within the target window (see §8.1), excluding recipient-offline time | Target: ≥ 99% within 60 s when the recipient is online | TBD (not measured) |
| Call quality | % of voice/video calls rated acceptable or better (call-quality survey / objective MOS-equivalent where available) | TBD — set before v1 | TBD (not measured) |
| AI adoption | % of weekly active users who use at least one AI feature per week; % of agent tasks completed without human rework | TBD — set before v1 | TBD (not measured) |
| Agent trust | % of agent actions in groups that are not revoked, edited, or reported within 7 days | TBD — set before v1 | TBD (not measured) |
| Community health | Median time to first moderator action on a reported message; % of reports resolved within the moderation SLA (SLA itself TBD) | TBD — set before v1 | TBD (not measured) |
| Privacy | % of 1:1 and group conversations that are E2EE; number of verified E2EE sessions | Target: 100% of eligible 1:1 and group chats E2EE by default (see REQ-SEC-001) | TBD (not measured) |
| Accessibility | % of audited screens meeting WCAG 2.2 AA; number of critical accessibility defects open at release | Target: 0 critical accessibility defects at release; all audited screens AA | TBD (not measured) |
| Performance | Client and server performance against the targets in §8.1 (p95 latency, launch time, message send time) | See §8.1 targets | TBD (not measured) |
| Commercial | Free → paid conversion rate; plan upgrade / downgrade / churn rates; billing-error rate | TBD — set before paid plans launch | TBD (not measured) |
| Operational | Uptime, error rate, and incident response against the targets in §8.2 | See §8.2 targets | TBD (not measured) |

### 4.2 Measurement rules

- Metrics are measured from product analytics, server logs, and user research — not from this document. Instrumenting a metric is itself a requirement (see REQ-OBS-001).
- A metric with a "TBD" target is **not** a commitment to a number; the target must be set and recorded before the relevant release, and the baseline must be recorded from the first measurement period.
- Vanity metrics (raw downloads, raw registered accounts without activation) must not be reported as success on their own.
- AI metrics must be reported separately for human-initiated AI chat, agent delegation, and agent-in-group, so that adoption of one does not mask failure of another.

---

## 5. Personas

Personas are design tools, not claims about real people. Each persona below describes a *type* of user the product must serve; names are illustrative.

### 5.1 P1 — Layla, casual user

| Attribute | Detail |
|---|---|
| **Who** | 28, uses her phone for family and friends. Chats in Arabic, sometimes in English. Not technical; expects things to "just work". |
| **Devices** | One Android phone; occasionally uses the web app on a shared laptop. |
| **Needs** | Send messages, photos, and voice notes to family; a family group that is easy to follow; calls that connect without fuss; knowing whether a message was delivered and read. |
| **Frustrations** | Apps that drain battery, lose messages offline, or bury settings. Group chats that become noisy with no way to mute or catch up. AI features she does not understand or did not ask for. |
| **Jobs to be done** | "When I open the app, I want to see who messaged me and reply in seconds." · "When my family group is busy, I want to catch up quickly without reading 300 messages." · "When I send a photo, I want to know it arrived." |
| **Implications** | Messaging, offline queueing, read receipts, mute, and a simple AI summary must be obvious and require no configuration. AI must be opt-in and clearly labelled. |

### 5.2 P2 — Omar, power user / community admin

| Attribute | Detail |
|---|---|
| **Who** | 34, runs a 2,000-member community for a football club and several smaller groups. Comfortable with technology; spends hours a day in the app. |
| **Devices** | iPhone + Android tablet + web app on desktop. |
| **Needs** | Large groups that stay manageable; roles and permissions; moderation tools (warn, mute, ban, delete); pinned messages and announcements; search that finds a message from months ago; an agent that can summarise the day's discussion and flag spam. |
| **Frustrations** | Moderation that is all-or-nothing; spam that returns under new accounts; no audit trail for who did what; search that only covers recent messages. |
| **Jobs to be done** | "When a new member joins, I want them onboarded and the rules shown automatically." · "When spam appears, I want it removed and the sender dealt with in one action." · "At the end of the day, I want a summary of what mattered." |
| **Implications** | Roles, moderation, audit logs, community structure, and authorised agent-in-group are core — not admin extras. |

### 5.3 P3 — Sara, small business owner

| Attribute | Detail |
|---|---|
| **Who** | 41, runs a small online shop. Uses messaging as her main customer channel. Needs to answer quickly, in Arabic and English, without hiring staff yet. |
| **Devices** | Android phone (primary), web app on a shop laptop. |
| **Needs** | A business profile and catalogue-ish presence; quick replies / away messages; a shared inbox her assistant can also use; an agent that can answer common questions (hours, delivery, prices) and hand over to her when it cannot; order/status updates sent to customers. |
| **Frustrations** | Answering the same five questions all day; customers messaging at night and expecting instant replies; losing track of who ordered what across chats. |
| **Jobs to be done** | "When a customer asks about delivery, I want an accurate answer in seconds, even at midnight." · "When the agent cannot help, I want the conversation handed to me with full context." · "When I am away, I want customers to know when I will reply." |
| **Implications** | Business tier, agents with a defined knowledge scope, human handover, automation/workflows, and clear labelling that a customer is talking to an agent. |

### 5.4 P4 — Khalid, enterprise admin

| Attribute | Detail |
|---|---|
| **Who** | 47, IT / operations lead at a mid-size company. Responsible for compliance, security, and user management. Not a daily chatter; uses the admin dashboard. |
| **Devices** | Desktop web (admin dashboard), phone for spot checks. |
| **Needs** | Provision and deprovision accounts; enforce policies (retention, E2EE, allowed AI providers, data residency where applicable); audit logs; usage and quota reports; SSO where available; a way to respond to a security incident (suspend, revoke sessions, export audit data). |
| **Frustrations** | Consumer apps with no admin control; audit logs that cannot be exported; unclear data-processing terms; AI features that cannot be disabled organisation-wide. |
| **Jobs to be done** | "When someone leaves, I want their access removed everywhere in minutes." · "When auditors ask, I want a complete, exportable record of who did what." · "When policy changes, I want it enforced, not suggested." |
| **Implications** | Admin dashboard, organisation policy, auditability, and AI governance are Must requirements for Enterprise — not optional extras. |

### 5.5 P5 — Dana, developer / power AI user

| Attribute | Detail |
|---|---|
| **Who** | 30, software developer. Builds automations and wants AI agents she can configure, chain, and inspect. |
| **Devices** | Desktop web app, phone, and API / automation tooling. |
| **Needs** | Create agents with clear instructions, tools, and limits; connect agents to workflows (triggers, actions, schedules); see exactly what an agent did and why; set spending / token limits; test an agent before letting it talk to other people; agent-to-agent handoff for multi-step work. |
| **Frustrations** | Black-box agents; no cost visibility; agents that act outside their scope; no way to roll back or audit an agent's actions. |
| **Jobs to be done** | "When I build an agent, I want to test it safely before it touches a real group." · "When an agent spends tokens, I want to see the cost before the bill arrives." · "When a workflow fails, I want to know which step failed and why." |
| **Implications** | Agent configuration, tool scoping, audit trails, cost/usage visibility, test/sandbox behaviour, and workflow observability are core to the AI surface. |

### 5.6 P6 — Mariam, moderator / trust & safety admin

| Attribute | Detail |
|---|---|
| **Who** | 36, moderates several large communities and reviews reports. Works in the admin dashboard and on mobile. |
| **Devices** | Desktop web (primary), phone for urgent reports. |
| **Needs** | A report queue with context (message, sender history, prior actions); bulk actions; clear policies she can apply consistently; appeal handling; protection from harassment herself (e.g. not exposing her personal account to a banned user); metrics on moderation load and outcomes. |
| **Frustrations** | Reports with no context; inconsistent enforcement; no way to see if an action worked; being targeted by people she moderates. |
| **Jobs to be done** | "When a report arrives, I want the full context in one view so I can decide in under a minute." · "When I take action, I want it logged and reversible." · "When a user appeals, I want the original decision and evidence available." |
| **Implications** | Moderation queue, evidence preservation, reversible actions, role separation, and moderator safety controls are Must requirements for communities at scale. |

### 5.7 Persona coverage map

| Persona | Primary epics |
|---|---|
| P1 Layla (casual) | Auth & accounts, 1:1 messaging, groups, media, notifications, offline, AI chat (basic) |
| P2 Omar (community admin) | Groups, communities/channels, search, moderation, agent-in-group, automation |
| P3 Sara (small business) | AI agents, automation/workflows, subscriptions & billing (Business), notifications |
| P4 Khalid (enterprise admin) | Admin/moderation, privacy & safety, subscriptions & billing (Enterprise), accessibility & i18n (policy) |
| P5 Dana (developer / power AI) | AI agents, agent-in-group, agent-to-agent, automation/workflows, search |
| P6 Mariam (moderator) | Admin/moderation, privacy & safety, search, notifications |

---


## 6. User stories by epic

Stories use **As a / I want / So that** or **Given / When / Then**. Story IDs (`US-AUTH-01`, etc.) are stable references for traceability to §7 requirements. Acceptance is defined by the linked requirements, not by the story text alone.

### 6.1 Epic A — Auth & accounts

| ID | Story |
|---|---|
| US-AUTH-01 | As a new user, I want to create an account with my phone number or email, so that I can start messaging without a complicated setup. |
| US-AUTH-02 | As a user, I want to verify my identity with a one-time code, so that only I can claim my account. |
| US-AUTH-03 | As a user, I want to sign in on a second device and see my chats, so that I can switch between phone and web. |
| US-AUTH-04 | As a user, I want to see and revoke all sessions / linked devices, so that I can recover a lost or stolen device. |
| US-AUTH-05 | As a user, I want to set my display name, photo, and bio, so that people recognise me. |
| US-AUTH-06 | As a user, I want to change my phone number or email and keep my chats, so that I am not locked out when my contact details change. |
| US-AUTH-07 | As a user, I want to delete my account and have my data handled as described in the privacy policy, so that I can leave BlablaX completely. |
| US-AUTH-08 | As an enterprise admin, I want to provision and deprovision accounts centrally, so that leavers lose access promptly. |
| US-AUTH-09 | **Given** I have two-factor authentication enabled, **when** I sign in from a new device, **then** I am asked for the second factor before access is granted. |
| US-AUTH-10 | **Given** I am signed in, **when** I open privacy settings, **then** I can control who sees my last seen, profile photo, and online status. |

### 6.2 Epic B — 1:1 messaging

| ID | Story |
|---|---|
| US-MSG-01 | As a user, I want to send text messages that arrive quickly and reliably, so that I can have a normal conversation. |
| US-MSG-02 | As a user, I want to see sent / delivered / read states, so that I know whether my message was seen. |
| US-MSG-03 | As a user, I want to see when the other person is typing, so that the conversation feels live. |
| US-MSG-04 | As a user, I want to reply to, forward, edit, and delete messages, so that I can correct mistakes and keep context. |
| US-MSG-05 | As a user, I want to react to a message with an emoji, so that I can respond without typing. |
| US-MSG-06 | As a user, I want to send voice notes, so that I can communicate when typing is inconvenient. |
| US-MSG-07 | As a user, I want disappearing messages with a timer I choose, so that sensitive chats do not persist. |
| US-MSG-08 | As a user, I want my 1:1 chats end-to-end encrypted by default, so that only the participants can read them. |
| US-MSG-09 | **Given** I am offline, **when** I send a message, **then** it is queued and sent automatically when I reconnect, and I can see that it is queued. |
| US-MSG-10 | **Given** I receive a message while the app is closed, **when** I open the notification, **then** I land in the right conversation at the right message. |

### 6.3 Epic C — Groups

| ID | Story |
|---|---|
| US-GRP-01 | As a user, I want to create a group and add people, so that we can talk together. |
| US-GRP-02 | As a group admin, I want to set roles, permissions, and who can add members, so that the group stays manageable. |
| US-GRP-03 | As a group member, I want to mute a group and choose which notifications I receive, so that a busy group does not overwhelm me. |
| US-GRP-04 | As a group member, I want to mention someone and reply in a thread, so that side conversations stay readable. |
| US-GRP-05 | As a group admin, I want to pin important messages and set a group description and rules, so that new members know what matters. |
| US-GRP-06 | As a group member, I want to see who read a message, so that I know whether an announcement was seen. |
| US-GRP-07 | As a user, I want to leave a group cleanly and control whether I can be re-added, so that I am not trapped in a group. |
| US-GRP-08 | **Given** a group has an authorised agent, **when** the agent posts, **then** it is clearly labelled as an agent and its authorisation is visible (see Epic L). |

### 6.4 Epic D — Communities / channels

| ID | Story |
|---|---|
| US-COM-01 | As a community owner, I want to create a community containing groups and channels, so that a large audience can be organised in one place. |
| US-COM-02 | As a user, I want to discover and join a community I am invited to, so that I can follow what interests me. |
| US-COM-03 | As a channel admin, I want to post announcements that members can read but not reply to in the channel itself, so that announcements stay clean. |
| US-COM-04 | As a community member, I want to choose which groups and channels inside a community I follow, so that I am not forced into everything. |
| US-COM-05 | As a community admin, I want to set join rules (invite link, approval, questions), so that I control who enters. |
| US-COM-06 | As a community admin, I want community-level roles and moderation that apply across its groups, so that I do not have to repeat setup per group. |
| US-COM-07 | **Given** a channel post is published, **when** a member opens it, **then** view counts and reactions are shown without exposing who viewed it unless the channel settings allow it. |

### 6.5 Epic E — Voice / video calls

| ID | Story |
|---|---|
| US-CALL-01 | As a user, I want to start a 1:1 voice or video call from a chat, so that I can talk instead of typing. |
| US-CALL-02 | As a user, I want to start or join a group voice/video call, so that a group can meet live. |
| US-CALL-03 | As a user, I want to mute, turn my camera off, switch cameras, and use speakerphone, so that I control how I appear and sound. |
| US-CALL-04 | As a user, I want to share my screen during a call, so that I can show something instead of describing it. |
| US-CALL-05 | As a user, I want to see who is in a call and who is speaking, so that I can follow a group call. |
| US-CALL-06 | **Given** my network degrades during a call, **when** bandwidth drops, **then** the call degrades gracefully (lower video quality, then audio-only) instead of dropping without warning. |
| US-CALL-07 | As a user, I want a missed-call entry in the chat, so that I know someone tried to reach me. |

### 6.6 Epic F — Media & files

| ID | Story |
|---|---|
| US-MED-01 | As a user, I want to send photos, videos, and files, so that I can share what matters. |
| US-MED-02 | As a user, I want photos and videos compressed sensibly but with an option to send the original, so that I control quality vs data use. |
| US-MED-03 | As a user, I want to preview media before sending and add a caption, so that I do not send the wrong thing. |
| US-MED-04 | As a user, I want to download media on demand and control auto-download by network type, so that I control storage and data. |
| US-MED-05 | As a user, I want to see upload/download progress and resume an interrupted transfer, so that large files are not lost. |
| US-MED-06 | As a user, I want media I receive to be stored securely and not automatically exposed to other apps unless I choose, so that my privacy is respected. |

### 6.7 Epic G — Search

| ID | Story |
|---|---|
| US-SRCH-01 | As a user, I want to search my chats, messages, and contacts, so that I can find a conversation quickly. |
| US-SRCH-02 | As a user, I want to search inside one chat or group, so that I can find a specific message. |
| US-SRCH-03 | As a user, I want to filter search by media, files, links, or voice notes, so that I can find what I shared. |
| US-SRCH-04 | As a community admin, I want to search across the community I administer, so that I can find context for a report. |
| US-SRCH-05 | **Given** a chat is E2EE, **when** I search it, **then** search happens in a way that does not expose message content to the server (see `SECURITY.md`). |

### 6.8 Epic H — Notifications

| ID | Story |
|---|---|
| US-NOT-01 | As a user, I want a push notification when I receive a message while the app is closed, so that I do not miss important messages. |
| US-NOT-02 | As a user, I want to control notifications per chat, per group, and globally, so that I am only interrupted when I want to be. |
| US-NOT-03 | As a user, I want message previews hidden on my lock screen when I choose, so that private messages stay private. |
| US-NOT-04 | As a user, I want @mentions to notify me even in a muted group, so that I do not miss being addressed directly. |
| US-NOT-05 | As a user, I want a quiet-hours / do-not-disturb schedule, so that I am not woken at night. |
| US-NOT-06 | **Given** I have read a message on one device, **when** I open another device, **then** its notification is cleared or marked read. |

### 6.9 Epic I — Offline

| ID | Story |
|---|---|
| US-OFF-01 | As a user, I want to read my recent chats and media offline, so that I can catch up without a connection. |
| US-OFF-02 | As a user, I want messages I write offline to be queued and sent in order, so that nothing is lost. |
| US-OFF-03 | As a user, I want to see clearly what is offline, queued, or failed, so that I am never misled about what was sent. |
| US-OFF-04 | As a user, I want the app to reconnect and sync automatically when the network returns, so that I do not have to do anything. |

### 6.10 Epic J — AI chat

| ID | Story |
|---|---|
| US-AI-01 | As a user, I want to chat with an AI assistant in a dedicated chat, so that I can ask questions without leaving BlablaX. |
| US-AI-02 | As a user, I want to choose which AI model/provider handles a chat (where my plan allows), so that I can use the model I prefer. |
| US-AI-03 | As a user, I want AI replies to be clearly labelled as AI-generated, so that I never mistake them for a human. |
| US-AI-04 | As a user, I want to see how much AI usage I have used and how much remains, so that I am not surprised by a limit. |
| US-AI-05 | As a user, I want to delete an AI chat and its history, so that I control what is kept. |
| US-AI-06 | As a user, I want to ask the AI to summarise a long chat or group discussion, **only when I explicitly ask and the relevant permissions allow it**, so that I can catch up quickly. |
| US-AI-07 | **Given** AI processing requires sending content to a provider, **when** I use that feature, **then** I am told what is sent, to whom, and I have consented to it. |

### 6.11 Epic K — AI agents

| ID | Story |
|---|---|
| US-AGT-01 | As a user, I want to create an agent with a name, instructions, and a defined scope, so that it can do a specific job for me. |
| US-AGT-02 | As a user, I want to give an agent only the tools and permissions it needs, so that it cannot act beyond its job. |
| US-AGT-03 | As a user, I want to test an agent in a safe mode before it talks to other people, so that I can check it behaves correctly. |
| US-AGT-04 | As a user, I want to see a log of everything an agent did on my behalf, so that I can audit and correct it. |
| US-AGT-05 | As a user, I want to pause, revoke, or delete an agent at any time, so that I stay in control. |
| US-AGT-06 | As a business owner, I want an agent that answers common customer questions and hands over to a human when it cannot, so that customers get help at any hour. |
| US-AGT-07 | As a power user, I want to set a spending / token limit on an agent, so that it cannot run up uncontrolled cost. |

### 6.12 Epic L — Agent-in-group

| ID | Story |
|---|---|
| US-AGRP-01 | As a group admin, I want to invite an authorised agent into a group, so that it can help the group. |
| US-AGRP-02 | As a group member, I want to see clearly that an agent is present, what it can do, and who authorised it, so that I can decide whether to stay. |
| US-AGRP-03 | As a group admin, I want to limit what an agent can read and post, so that it does not see or share more than necessary. |
| US-AGRP-04 | As a group member, I want to remove or mute an agent, or leave a group that has one, so that I am not forced to interact with AI. |
| US-AGRP-05 | As a group admin, I want an agent to summarise the day's discussion on request, so that members can catch up. |
| US-AGRP-06 | **Given** an agent is in a group, **when** it takes an action, **then** the action is attributed to the agent and logged. |

### 6.13 Epic M — Automation / workflows

| ID | Story |
|---|---|
| US-WF-01 | As a user, I want to create a workflow from a trigger (e.g. a new message, a schedule, a keyword) and actions (e.g. reply, summarise, forward, notify), so that routine work happens automatically. |
| US-WF-02 | As a user, I want to see whether a workflow ran, what it did, and whether it failed, so that I can trust it. |
| US-WF-03 | As a user, I want to turn a workflow on, off, or edit it without breaking other workflows, so that I can change my mind safely. |
| US-WF-04 | As a power user, I want a workflow to hand a task from one agent to another with context, so that multi-step work can be completed. |
| US-WF-05 | As a user, I want a workflow to ask me for approval before a sensitive action (e.g. sending a message to a group), so that automation never surprises people. |
| US-WF-06 | **Given** a workflow fails, **when** I open its history, **then** I can see which step failed, why, and retry it safely. |

### 6.14 Epic N — Subscriptions & billing

| ID | Story |
|---|---|
| US-BILL-01 | As a user, I want to see my current plan, usage, and limits, so that I know what I have. |
| US-BILL-02 | As a user, I want to upgrade or downgrade my plan, so that I can change what I pay for as my needs change. |
| US-BILL-03 | As a user, I want to see my billing history and invoices, so that I can check what I was charged. |
| US-BILL-04 | As a user, I want to be warned before I hit a quota limit, so that I am not cut off without warning. |
| US-BILL-05 | As a user, I want to cancel a paid plan and keep access until the end of the paid period, so that cancellation is fair. |
| US-BILL-06 | As an enterprise admin, I want consolidated billing and seat management for my organisation, so that I can manage cost centrally. |

### 6.15 Epic O — Admin / moderation

| ID | Story |
|---|---|
| US-ADM-01 | As an admin, I want a dashboard showing users, activity, reports, and system health, so that I can run BlablaX. |
| US-ADM-02 | As a moderator, I want a report queue with full context, so that I can decide quickly and consistently. |
| US-ADM-03 | As a moderator, I want to warn, mute, restrict, or ban a user, and to reverse any action, so that enforcement is proportionate and correctable. |
| US-ADM-04 | As an admin, I want an audit log of admin and moderator actions, so that decisions can be reviewed. |
| US-ADM-05 | As a user, I want to report a message, user, or group, so that abuse can be addressed. |
| US-ADM-06 | As a user who was moderated, I want to appeal a decision and see its outcome, so that moderation is fair. |
| US-ADM-07 | As an enterprise admin, I want to set organisation policies (retention, AI providers, allowed features) and have them enforced, so that compliance is real. |

### 6.16 Epic P — Privacy & safety

| ID | Story |
|---|---|
| US-PRI-01 | As a user, I want to block a user and report spam, so that I can stop unwanted contact. |
| US-PRI-02 | As a user, I want to control who can add me to groups, message me, or see my profile, so that I control my boundaries. |
| US-PRI-03 | As a user, I want to export my data and see what BlablaX stores about me, so that I can understand and control my data. |
| US-PRI-04 | As a user, I want safety warnings for suspicious links and contacts, so that I am protected from scams. |
| US-PRI-05 | As a parent/guardian (where applicable and lawful), I want age-appropriate protections to be available, so that younger users are safer. |
| US-PRI-06 | **Given** a conversation is E2EE, **when** I verify a contact's safety number / key, **then** I can confirm the conversation has not been intercepted. |

### 6.17 Epic Q — Accessibility & i18n

| ID | Story |
|---|---|
| US-A11Y-01 | As a user, I want the app fully usable in Arabic (RTL) and English (LTR), so that I can use it in my language. |
| US-A11Y-02 | As a user, I want light, dark, and system-dynamic themes, so that the app is comfortable in any light. |
| US-A11Y-03 | As a user who relies on a screen reader, I want every screen and control labelled and navigable, so that I can use BlablaX independently. |
| US-A11Y-04 | As a user with low vision, I want text scaling, sufficient contrast, and a readable layout, so that I can read messages comfortably. |
| US-A11Y-05 | As a user who cannot use touch precisely, I want large touch targets and keyboard navigation on web, so that I can operate the app. |
| US-A11Y-06 | As a user, I want dates, times, and numbers formatted for my locale, so that they are unambiguous. |

---

## 7. Functional requirements

**Reading the tables:** *Priority* — **Must** = required for the stated scope (MVP or v1 as noted); **Should** = important, may be deferred within the same release only with a recorded decision; **Could** = desirable, deferrable. *Acceptance criteria* are the minimum observable behaviour that counts as "done" for that requirement; verification is defined in `TESTING_STRATEGY.md`. *Dependencies* name other requirements or companion documents. All requirements are **Not implemented** in Phase 1.

> Scope tags: **[MVP]** = required for the MVP defined in §11. **[v1]** = required for v1. **[Later]** = explicitly after v1. Where no tag is given, the requirement applies to the release in which its epic is delivered (see §11).

### 7.1 Auth & accounts — REQ-AUTH

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-AUTH-001 | Account creation by phone number (SMS OTP) or email (email OTP / magic link). **[MVP]** | Must | A new user can create an account with either method; OTP expires after a stated, configurable period; failed attempts are rate-limited; no account is created without verification. | REQ-SEC-002, API_SPEC §Auth |
| REQ-AUTH-002 | Sign-in on mobile and web with the same account; session per device. **[MVP]** | Must | Sign-in works on Android, iOS, and web; each device has its own revocable session; a session token is invalid after revocation. | REQ-AUTH-004 |
| REQ-AUTH-003 | Two-factor authentication (TOTP and/or SMS/email second factor). **[v1]** | Should | User can enable/disable 2FA; new-device sign-in requires the second factor; recovery codes are offered at enrolment. | REQ-AUTH-001, REQ-SEC-002 |
| REQ-AUTH-004 | Device / session management: list all sessions, revoke one or all. **[MVP]** | Must | User can see device type, last active time, and location (where available); revoking a session ends it within a stated time; revoking all signs the user out everywhere except the current device. | REQ-AUTH-002 |
| REQ-AUTH-005 | Profile: display name, photo, bio, username/handle (where applicable). **[MVP]** | Must | User can set and edit each field; changes propagate to contacts; photo upload respects the media limits in REQ-MED-001. | REQ-MED-001 |
| REQ-AUTH-006 | Change phone number / email with re-verification, preserving chats and identity. **[v1]** | Should | After re-verification, the account keeps its chats, groups, and contacts; the old contact is released only after the new one is verified. | REQ-AUTH-001 |
| REQ-AUTH-007 | Account deletion with a confirmation step, a stated grace / recovery period (configurable), and deletion of user data as described in the privacy policy. **[v1]** | Must | Deletion is not one accidental tap; the user is told what is deleted, what is retained (e.g. for legal / audit reasons) and for how long; after the grace period the account cannot be recovered. | REQ-PRI-003, SECURITY.md |
| REQ-AUTH-008 | Privacy controls: last seen, online status, profile photo, bio, and "who can add me to groups" visibility. **[MVP]** | Must | Each control offers at least Everyone / My contacts / Nobody (or equivalent); changes take effect immediately for new viewers. | REQ-PRI-002 |
| REQ-AUTH-009 | Enterprise provisioning / deprovisioning (admin-managed accounts, SSO where available). **[v1]** | Should | An enterprise admin can create, suspend, and delete managed accounts; deprovisioning revokes sessions and group access; SSO is supported where the identity provider allows it (provider list TBD — see §12). | REQ-ADM-007 |
| REQ-AUTH-010 | Rate limiting, lockout, and abuse protection on auth endpoints. **[MVP]** | Must | Repeated failed OTP / password attempts trigger progressive delay and temporary lockout; abuse is logged; legitimate users are not permanently locked out without a recovery path. | REQ-SEC-002 |

### 7.2 1:1 messaging — REQ-MSG

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-MSG-001 | Send and receive text messages 1:1 in real time over WebSocket, with offline queueing. **[MVP]** | Must | A message sent while both parties are online is delivered within the §8.1 target; a message sent while offline is queued and delivered on reconnect, in order. | REQ-OFF-001, ARCHITECTURE.md |
| REQ-MSG-002 | Message states: sending / sent / delivered / read, shown per message. **[MVP]** | Must | States are accurate per recipient device; read receipts respect the user's privacy setting (if read receipts are off, the user does not send them and does not receive them, or as specified in `SECURITY.md` / design). | REQ-AUTH-008 |
| REQ-MSG-003 | Typing indicators and online presence. **[MVP]** | Should | Typing is shown while the other party types and clears shortly after they stop; presence respects privacy settings. | REQ-AUTH-008 |
| REQ-MSG-004 | Reply, forward, edit, and delete (for me / for everyone, within a stated window). **[MVP]** | Must | Reply preserves a quote/context link; forward shows it was forwarded; edit shows it was edited and retains history where policy requires; delete-for-everyone works within the stated window and is shown as a tombstone. | REQ-SEC-001 |
| REQ-MSG-005 | Emoji reactions to messages. **[MVP]** | Should | User can add/remove a reaction; reactions are visible to all participants; counts are correct. | REQ-MSG-001 |
| REQ-MSG-006 | Voice notes: record, preview, send, play, with waveform and duration. **[MVP]** | Must | Recording works on mobile and web (where the browser permits); playback shows progress; a voice note is stored as media under REQ-MED-001. | REQ-MED-001 |
| REQ-MSG-007 | Disappearing messages with a user-chosen timer (e.g. 24 hours / 7 days / 90 days — exact options configurable). **[v1]** | Should | Messages disappear for all participants after the timer; the timer is visible in the chat; media in a disappearing chat follows the same rule. | REQ-SEC-001 |
| REQ-MSG-008 | E2EE for 1:1 chats by default (Signal Protocol, X3DH + Double Ratchet, via libsignal). **[MVP]** | Must | All 1:1 message content is E2EE; the server cannot read it; keys are managed per `SECURITY.md`; a new device triggers a re-key / verification flow as specified there. | REQ-SEC-001, SECURITY.md |
| REQ-MSG-009 | Message ordering, deduplication, and idempotency. **[MVP]** | Must | Messages appear once, in send order, even after reconnect, retry, or multi-device sync. | REQ-OFF-001 |
| REQ-MSG-010 | Block, mute, and archive a 1:1 chat. **[MVP]** | Must | Blocking stops messages and calls from that user and hides presence as specified; muting silences notifications; archiving removes the chat from the main list without deleting it. | REQ-PRI-001, REQ-NOT-002 |

### 7.3 Groups — REQ-GRP

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-GRP-001 | Create a group, add/remove members, set a name, photo, and description. **[MVP]** | Must | Group creation works with at least 2 members; membership changes are shown as system messages; the creator is an admin by default. | REQ-MSG-001 |
| REQ-GRP-002 | Roles and permissions: owner, admin, moderator (where applicable), member; per-role rights (add members, change info, delete messages, pin, invite agents). **[MVP]** | Must | Only authorised roles can perform each action; an attempt by an unauthorised role is rejected and explained; role changes are logged. | REQ-ADM-004 |
| REQ-GRP-003 | E2EE for group chats by default (Sender Keys). **[MVP]** | Must | Group message content is E2EE; adding/removing a member re-keys the group as specified in `SECURITY.md`. | REQ-SEC-001, SECURITY.md |
| REQ-GRP-004 | Mentions (@user, @all where permitted), replies, and threads. **[v1]** | Should | Mentions notify the mentioned user (respecting mute, see REQ-NOT-004); replies preserve context; threads keep side discussion readable. | REQ-NOT-004 |
| REQ-GRP-005 | Pinned messages, group description, and rules. **[MVP]** | Should | Admins can pin/unpin; pinned items are listed in one place; rules are shown to new members. | REQ-GRP-002 |
| REQ-GRP-006 | Read receipts in groups (who read a message). **[v1]** | Should | Read state is shown per member where the group size and privacy settings allow; it degrades gracefully in very large groups (exact threshold configurable). | REQ-MSG-002 |
| REQ-GRP-007 | Leave a group; control re-adding (only contacts / nobody / with approval). **[MVP]** | Must | Leaving removes the user and stops notifications; the user is not re-added against their setting. | REQ-AUTH-008 |
| REQ-GRP-008 | Group size limits are admin-configurable per plan (see §10). **[MVP]** | Must | The configured limit is enforced at invite/add time with a clear message; the limit is not hardcoded in the client. | REQ-BILL-004 |

### 7.4 Communities / channels — REQ-COM

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-COM-001 | Create a community containing groups and channels, with a name, description, and photo. **[v1]** | Must | A community can contain multiple groups and channels; the structure is visible and navigable; the creator is the owner. | REQ-GRP-001 |
| REQ-COM-002 | Join / leave a community; follow selected groups/channels inside it. **[v1]** | Must | Joining does not force membership of every subgroup; leaving removes the user from the community and its subgroups as specified. | REQ-COM-001 |
| REQ-COM-003 | Channels: broadcast posts (text, media, polls where supported) with reactions and view counts; replies only in a linked discussion group where enabled. **[v1]** | Must | Only authorised roles can post; members can react; view counts are shown without exposing individual viewers unless settings allow. | REQ-GRP-002 |
| REQ-COM-004 | Join controls: public, invite link, approval, or invite-only; join questions where enabled. **[v1]** | Should | Each control is enforced; an invite link can be revoked and regenerated; approval requests are visible to admins. | REQ-ADM-002 |
| REQ-COM-005 | Community-level roles and moderation applying across its groups/channels. **[v1]** | Should | A community moderator's actions apply in member groups; the scope of each role is visible. | REQ-GRP-002, REQ-ADM-003 |
| REQ-COM-006 | Community discovery: search / browse only communities the user is allowed to see; no global public feed. **[v1]** | Should | Private communities are not discoverable by non-members; public listing is opt-in by the owner. | REQ-PRI-002, NG2 |

### 7.5 Voice / video calls — REQ-CALL

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-CALL-001 | 1:1 voice and video calls from a chat, over WebRTC via LiveKit SFU. **[MVP]** | Must | A call can be started, answered, and ended; audio is intelligible and video is usable on the §8.1 targets; a call works on mobile and web. | ARCHITECTURE.md |
| REQ-CALL-002 | Group voice/video calls with participant list and active-speaker indication. **[v1]** | Must | A group call supports the configured maximum participants; participants can join/leave; the speaker is indicated; late joiners see who is present. | REQ-CALL-001 |
| REQ-CALL-003 | In-call controls: mute/unmute, camera on/off, switch camera, speaker/earpiece, end call. **[MVP]** | Must | Every control works during a call and its state is visible; muting is effective (the other side hears nothing). | REQ-CALL-001 |
| REQ-CALL-004 | Screen sharing in 1:1 and group calls (where the platform permits). **[v1]** | Should | Sharing starts/stops cleanly; the shared content is visible to other participants; sharing ends when the call ends. | REQ-CALL-002 |
| REQ-CALL-005 | Call signalling, ringing, missed-call records, and call history in the chat. **[MVP]** | Must | An incoming call rings (respecting do-not-disturb); a missed call leaves a record in the chat; a declined call is recorded as declined. | REQ-NOT-002 |
| REQ-CALL-006 | Graceful degradation: on poor bandwidth, video quality drops, then video is paused, then audio-only, with a visible indicator — rather than a silent drop. **[v1]** | Should | Degradation steps are observable in testing; the user is told the call quality changed. | REQ-CALL-001 |
| REQ-CALL-007 | Call encryption and privacy: media is encrypted in transit; call metadata handling is as specified in `SECURITY.md`. **[MVP]** | Must | No call media is stored by default; recording (if ever offered) requires explicit consent of participants and is labelled — recording is **not** in MVP scope (see §11). | REQ-SEC-001, SECURITY.md |

### 7.6 Media & files — REQ-MED

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-MED-001 | Send/receive photos, videos, audio, documents, and other files, stored in S3-compatible storage (MinIO local / AWS S3 prod). **[MVP]** | Must | Supported types and the per-file size limit are configurable; exceeding the limit is rejected with a clear message; files are stored encrypted as specified in `SECURITY.md`. | REQ-SEC-001 |
| REQ-MED-002 | Image/video compression with a "send original" option; captions on media. **[MVP]** | Should | Default compression is sensible for mobile data; original quality is available on request; a caption is shown with the media. | REQ-MED-001 |
| REQ-MED-003 | Upload/download progress, pause/resume, and retry for interrupted transfers. **[v1]** | Should | Progress is shown; an interrupted transfer can be resumed without restarting from zero where the storage layer permits; a failed transfer can be retried. | REQ-MED-001 |
| REQ-MED-004 | Auto-download controls: by media type and by network (Wi-Fi / mobile / roaming). **[MVP]** | Should | Defaults are conservative on mobile data; the user can change them per type; settings are respected. | REQ-MED-001 |
| REQ-MED-005 | Media gallery per chat (photos, videos, files, links, voice notes). **[v1]** | Should | All shared media in a chat is browsable in one place, filterable by type. | REQ-MED-001, REQ-SRCH-003 |
| REQ-MED-006 | Media in E2EE chats is encrypted so the server cannot read it. **[MVP]** | Must | Media content is not readable by the server; thumbnails/previews are handled as specified in `SECURITY.md`. | REQ-SEC-001 |

### 7.7 Search — REQ-SRCH

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-SRCH-001 | Global search across chats, messages, contacts, groups, and communities the user belongs to. **[v1]** | Must | A query returns relevant results ranked sensibly; results open the correct conversation at the correct message. | REQ-MSG-001 |
| REQ-SRCH-002 | In-chat / in-group search. **[v1]** | Should | Search within one conversation returns only that conversation's messages, with navigation between matches. | REQ-SRCH-001 |
| REQ-SRCH-003 | Filter by type: media, files, links, voice notes, polls (where supported). **[v1]** | Should | Each filter returns only matching items; an empty result is stated, not shown as an error. | REQ-MED-005 |
| REQ-SRCH-004 | Search respects E2EE: message content is not exposed to the server for search. **[MVP]** | Must | The search design in `SECURITY.md` / `ARCHITECTURE.md` is followed; no server-side plaintext index of E2EE content is created. | REQ-SEC-001, SECURITY.md |
| REQ-SRCH-005 | Search respects permissions: a user cannot find content from a chat, group, or community they cannot access. **[MVP]** | Must | Results never include content the searcher has no access to, even if the query matches it. | REQ-GRP-002, REQ-COM-005 |

### 7.8 Notifications — REQ-NOT

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-NOT-001 | Push notifications via FCM (Android) and APNs (iOS); web notifications where supported. **[MVP]** | Must | A message received while the app is closed produces a notification on the recipient's device within the §8.1 target; tapping it opens the right chat. | ARCHITECTURE.md |
| REQ-NOT-002 | Notification controls: global, per-chat, per-group, per-community; mute with duration. **[MVP]** | Must | Muting is respected for messages, calls, and mentions as configured; a muted chat produces no sound/vibration/badge unless the setting says otherwise. | REQ-MSG-010 |
| REQ-NOT-003 | Lock-screen privacy: hide sender / preview / content, per user choice. **[MVP]** | Should | With previews off, a notification shows only that a message arrived (or nothing, per setting); the setting is respected on every platform. | REQ-PRI-002 |
| REQ-NOT-004 | Mentions notify even in a muted group (configurable per group). **[v1]** | Should | An @mention or @all (where permitted) produces a notification despite the group mute, unless the user disabled it. | REQ-GRP-004 |
| REQ-NOT-005 | Quiet hours / do-not-disturb schedule. **[v1]** | Should | Notifications are held (not lost) during quiet hours and delivered afterwards; calls respect the schedule unless the caller is a configured exception. | REQ-NOT-002 |
| REQ-NOT-006 | Read-state sync: reading on one device clears/marks the notification on other devices. **[v1]** | Should | After reading on device A, device B no longer shows the message as unread/notified within a stated time. | REQ-MSG-002 |

### 7.9 Offline — REQ-OFF

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-OFF-001 | Offline queue: messages, reactions, and edits written offline are queued in order and sent on reconnect. **[MVP]** | Must | No offline action is silently lost; order is preserved per conversation; a queued item is visibly marked as queued. | REQ-MSG-001 |
| REQ-OFF-002 | Offline reading: recent chats and downloaded media are available without a connection. **[MVP]** | Must | The chat list and recent messages open offline; undownloaded media shows its state honestly. | REQ-MED-004 |
| REQ-OFF-003 | Honest connectivity state: the app shows offline / connecting / queued / failed, and what failed. **[MVP]** | Must | The user can always tell whether they are offline, whether items are queued, and which items failed and why. | REQ-OFF-001 |
| REQ-OFF-004 | Automatic reconnect and sync with conflict handling as specified in `ARCHITECTURE.md`. **[MVP]** | Must | Reconnect happens without user action; sync completes without duplicates or lost messages (see REQ-MSG-009). | REQ-MSG-009 |

### 7.10 AI chat — REQ-AI

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-AI-001 | Dedicated AI chat: a user can chat with an AI assistant in BlablaX. **[v1]** | Must | A dedicated AI conversation exists; messages and replies are shown in order; the AI is labelled as AI in every message. | REQ-AI-003, REQ-AI-007 |
| REQ-AI-002 | Model/provider selection where the user's plan allows it (OpenAI / Anthropic Claude / Google Gemini / self-hosted OpenAI-compatible). **[v1]** | Should | The user can choose among the providers enabled by the admin for their plan; switching does not lose the conversation; an unavailable provider is shown as unavailable, not silently substituted. | ARCHITECTURE.md (AI Gateway) |
| REQ-AI-003 | AI labelling: every AI-generated message is visually and structurally labelled as AI. **[v1]** | Must | No AI message can be mistaken for a human message; forwarded AI content retains its label. | REQ-AI-001 |
| REQ-AI-004 | AI usage visibility: tokens / messages used and remaining, per plan quota. **[v1]** | Must | The user can see usage and remaining quota before hitting the limit; hitting the limit produces a clear message and an upgrade path, not a silent failure. | REQ-BILL-004 |
| REQ-AI-005 | Delete AI chat history (per chat and all AI history). **[v1]** | Must | Deletion removes the history from the user's view and, per `SECURITY.md`, from storage within the stated period. | REQ-PRI-003 |
| REQ-AI-006 | Summarisation on request: summarise a chat/group the user belongs to, only on explicit request and only where permissions allow. **[v1]** | Should | A summary is produced only after the user asks; the user is told what content is sent for summarisation and consents; the summary is labelled as AI-generated. | REQ-AI-007, REQ-SEC-004 |
| REQ-AI-007 | Consent and transparency for server-side AI processing of message content. **[v1]** | Must | Before content is sent to an AI provider, the user is told what is sent, to which provider, and for what purpose, and consents; consent can be withdrawn; withdrawal stops further processing. | REQ-SEC-004, SECURITY.md |
| REQ-AI-008 | AI Gateway: provider-independent, credentials only on the backend, no provider credentials in any client. **[v1]** | Must | No AI provider key, token, or secret is present in client code, client storage, or client network traffic; adding a provider is a backend configuration change. | ARCHITECTURE.md, REQ-SEC-003 |

### 7.11 AI agents — REQ-AGT

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-AGT-001 | Create an agent: name, description, instructions, and scope. **[v1]** | Must | An agent can be created, edited, and deleted; its instructions and scope are visible to its owner. | REQ-AI-001 |
| REQ-AGT-002 | Least-privilege tools/permissions: an agent gets only the tools and permissions its owner grants. **[v1]** | Must | An agent cannot use a tool it was not granted; an attempt is denied and logged; the grant list is visible. | REQ-AGT-004, REQ-SEC-004 |
| REQ-AGT-003 | Safe test mode: test an agent without it contacting real people or taking real actions. **[v1]** | Should | In test mode, messages are simulated and no external action is taken; the owner can see the agent's reasoning / planned actions as specified in `ARCHITECTURE.md`. | REQ-AGT-001 |
| REQ-AGT-004 | Agent audit log: every agent action (message sent, tool used, decision) is logged with time, actor, and scope. **[v1]** | Must | The log is complete, exportable by the owner/admin, and retained per policy; an action cannot be taken without a log entry. | REQ-ADM-004 |
| REQ-AGT-005 | Pause, revoke, and delete an agent at any time; revocation takes effect immediately for future actions. **[v1]** | Must | After revocation, the agent cannot send messages or use tools; in-flight work is stopped or completed safely as specified in `ARCHITECTURE.md`. | REQ-AGT-001 |
| REQ-AGT-006 | Human handover: an agent hands a conversation to a human with full context when it cannot help, is asked to, or hits its limits. **[v1]** | Should | Handover includes the conversation history and the agent's summary of what was tried; the human is notified; the user is told a human is now responding. | REQ-AI-001 |
| REQ-AGT-007 | Agent spending / token limits: per-agent and per-user limits, configurable. **[v1]** | Should | The owner can set a limit; reaching it pauses the agent and notifies the owner; the limit is enforced by the backend, not the client. | REQ-AI-004, REQ-BILL-004 |
| REQ-AGT-008 | Agent identity: an agent acts under its own identity, distinct from its owner, and its messages are labelled as agent messages. **[v1]** | Must | No agent message can be mistaken for its owner's message; the agent's owner/authoriser is visible where the context requires it. | REQ-AI-003 |

### 7.12 Agent-in-group — REQ-AGRP

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-AGRP-001 | Invite an agent into a group only with group-admin authorisation and, where the group requires it, member notice. **[v1]** | Must | No agent joins a group without admin authorisation; the authorisation, its scope, and its authoriser are recorded and visible. | REQ-AGT-002, REQ-GRP-002 |
| REQ-AGRP-002 | Agent presence is visible: members can see that an agent is present, what it can do, and who authorised it. **[v1]** | Must | The member list and the chat header show the agent distinctly; its capabilities and authoriser are one tap away. | REQ-AGRP-001 |
| REQ-AGRP-003 | Scope limits in groups: what an agent can read, post, and react to is limited by its authorisation. **[v1]** | Must | An agent cannot read or post outside its scope; scope violations are denied and logged. | REQ-AGT-002 |
| REQ-AGRP-004 | Members can mute an agent, and admins can remove it; a member can leave a group that has an agent. **[v1]** | Must | Muting an agent hides its messages for that member; removal stops it immediately; leaving is not blocked by the agent's presence. | REQ-GRP-007 |
| REQ-AGRP-005 | Agent actions in a group are attributed to the agent and logged. **[v1]** | Must | Every agent post/action shows the agent as the actor; the log entry is available to group admins (and to the agent owner). | REQ-AGT-004 |
| REQ-AGRP-006 | Agent-to-agent collaboration only when explicitly authorised by the relevant owners/admins, within a stated scope. **[Later]** | Should | Two agents interact only under a recorded authorisation; the interaction is logged; either authoriser can stop it. | REQ-AGT-002, REQ-AGRP-001 |

### 7.13 Automation / workflows — REQ-WF

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-WF-001 | Create a workflow: trigger + one or more actions (reply, summarise, forward, notify, call an agent). **[v1]** | Must | A workflow can be created from the supported triggers and actions listed in `ARCHITECTURE.md`; an invalid combination is rejected with an explanation. | REQ-AGT-001 |
| REQ-WF-002 | Workflow run history: each run shows trigger, actions taken, outcome, and failures. **[v1]** | Must | History is complete and viewable by the owner; a failed run shows which step failed and why. | REQ-WF-001 |
| REQ-WF-003 | Enable / disable / edit / delete a workflow without affecting other workflows. **[v1]** | Must | Changes apply only to that workflow; disabling stops future runs; in-flight runs finish or stop safely as specified. | REQ-WF-001 |
| REQ-WF-004 | Approval step: a workflow can require human approval before a sensitive action. **[v1]** | Should | With approval required, the action does not run until approved; the approver sees exactly what will happen; expiry of an approval request is handled and shown. | REQ-WF-001 |
| REQ-WF-005 | Agent-to-agent handoff inside a workflow, with context passed explicitly. **[Later]** | Should | Context passed between agents is explicit and logged; the handoff is visible in the run history. | REQ-AGRP-006 |
| REQ-WF-006 | Workflow limits: per-user / per-plan limits on number of workflows, runs, and actions, configurable by admin. **[v1]** | Must | Limits are enforced by the backend; reaching one produces a clear message. | REQ-BILL-004 |

### 7.14 Subscriptions & billing — REQ-BILL

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-BILL-001 | Plans: Free / Plus / Pro / Business / Enterprise, with feature and quota dimensions per §10. **[v1]** | Must | Each plan's entitlements are defined in configuration, not hardcoded; the app shows the user's plan and its limits. | §10 |
| REQ-BILL-002 | Upgrade and downgrade between plans, effective as specified (immediately or at period end, per plan rules). **[v1]** | Must | The user is told what changes, when, and what happens to usage above the new plan's limits; downgrade does not delete user data without warning. | REQ-BILL-001 |
| REQ-BILL-003 | Billing history and invoices: list of charges, dates, amounts, and downloadable invoices. **[v1]** | Must | History is complete and accurate; an invoice can be downloaded; a failed payment is shown with what happens next. | REQ-BILL-002 |
| REQ-BILL-004 | Quota enforcement and warnings: AI tokens, agents, storage, group size, and other dimensions in §10 are enforced and warned about before the limit is hit. **[v1]** | Must | The user is warned (in-app and, where configured, by notification/email) before hitting a quota; hitting it blocks only the over-quota action, with a clear explanation. | §10 |
| REQ-BILL-005 | Cancellation: a paid plan can be cancelled, access continues to the end of the paid period, and the user is told what happens to paid features afterwards. **[v1]** | Must | Cancellation is not hidden; the end date is shown; no further charge is made after the paid period. | REQ-BILL-002 |
| REQ-BILL-006 | Business / Enterprise: seat management and consolidated billing. **[v1]** | Should | An admin can add/remove seats, see per-seat usage, and receive one consolidated invoice. | REQ-AUTH-009 |
| REQ-BILL-007 | **No prices are hardcoded in this PRD or in client code.** Prices, currencies, and payment providers are commercial/operational configuration decided outside this document. **[v1]** | Must | No price appears in the PRD as a commercial fact; the billing implementation reads prices from configuration. | §10 |

### 7.15 Admin / moderation — REQ-ADM

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-ADM-001 | Admin dashboard (Flutter web module): users, activity, reports, system health, and configuration. **[v1]** | Must | An authorised admin can view the dashboard; unauthorised users cannot access it; every view respects the admin's role. | ARCHITECTURE.md |
| REQ-ADM-002 | Report queue: reports on messages, users, groups, and communities, with full context. **[v1]** | Must | A report shows the reported content, sender, history, and prior actions; reports are triaged in order of severity/age as configured. | REQ-PRI-001 |
| REQ-ADM-003 | Moderation actions: warn, mute, restrict, remove content, ban, and reverse any action. **[v1]** | Must | Each action is available to the roles permitted to use it; reversal restores the prior state where possible; the affected user is notified as policy requires. | REQ-ADM-004 |
| REQ-ADM-004 | Audit log: every admin/moderator/agent action is logged with actor, action, target, time, and reason, and is exportable. **[v1]** | Must | The log is tamper-evident as specified in `SECURITY.md`; it can be filtered and exported; retention follows policy. | SECURITY.md |
| REQ-ADM-005 | User reporting: any user can report a message, user, group, or community. **[MVP]** | Must | Reporting is reachable from the reported item in a few taps; the reporter is told the report was received; the reporter is not exposed to the reported user. | REQ-ADM-002 |
| REQ-ADM-006 | Appeals: a moderated user can appeal, and the appeal is reviewed with the original evidence. **[v1]** | Should | An appeal can be submitted, is linked to the original decision and evidence, and its outcome is communicated to the user. | REQ-ADM-003 |
| REQ-ADM-007 | Organisation policy enforcement (Enterprise): retention, AI providers, allowed features, data handling — enforced, not merely suggested. **[v1]** | Must | A policy set by an enterprise admin is enforced for that organisation's users; a user cannot bypass it from the client. | REQ-AUTH-009 |
| REQ-ADM-008 | Admin-configurable quotas, limits, plans, and moderation policy (see §10). **[v1]** | Must | Changes take effect without a client release; the change itself is audited. | REQ-BILL-001 |

### 7.16 Privacy & safety — REQ-PRI

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-PRI-001 | Block and report: block a user, report spam/abuse. **[MVP]** | Must | Blocking stops messages/calls and hides presence as specified; reporting follows REQ-ADM-005. | REQ-MSG-010 |
| REQ-PRI-002 | Granular privacy controls (see REQ-AUTH-008) and "who can contact me / add me" controls. **[MVP]** | Must | Controls are discoverable in settings; they are enforced server-side, not only in the UI. | REQ-AUTH-008 |
| REQ-PRI-003 | Data export and deletion: export my data; delete my account (see REQ-AUTH-007). **[v1]** | Must | Export includes the data categories stated in the privacy policy, in a usable format; deletion follows the stated retention rules. | REQ-AUTH-007 |
| REQ-PRI-004 | Safety warnings for suspicious links, contacts, and forwarded content. **[v1]** | Should | A known-suspicious link or a message from an unknown contact is flagged before the user acts; the warning explains the risk. | REQ-SEC-002 |
| REQ-PRI-005 | Safety-number / key verification for E2EE conversations. **[v1]** | Should | Two users can verify each other's keys (e.g. by comparing a safety number or scanning a code); a key change is shown as a warning. | REQ-SEC-001, SECURITY.md |
| REQ-PRI-006 | Age-appropriate protections where applicable and lawful (exact scope TBD — see §12). **[Later]** | Could | Scope, age gating, and protections are defined before any feature aimed at younger users is shipped; no such feature is assumed in MVP/v1. | §12 |

### 7.17 Accessibility & i18n — REQ-A11Y

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-A11Y-001 | Full Arabic (RTL) and English (LTR) UI from the first release; all strings localised, no hardcoded user-facing text in one language only. **[MVP]** | Must | Switching language switches layout direction, text, and formatting; no screen is left untranslated in either language. | REQ-A11Y-006, DESIGN_SYSTEM.md |
| REQ-A11Y-002 | Light, dark, and system-dynamic themes. **[MVP]** | Must | The user can choose light, dark, or system; the choice is respected across mobile and web; contrast meets WCAG 2.2 AA in each theme. | DESIGN_SYSTEM.md |
| REQ-A11Y-003 | Screen-reader support: every screen, control, and message is labelled and navigable. **[v1]** | Must | A screen-reader user can complete core flows (sign up, send a message, join a call, read a notification) without sighted help; audit findings are tracked to closure. | §8.5 |
| REQ-A11Y-004 | Text scaling, contrast, touch-target size, and keyboard navigation (web). **[v1]** | Must | Text scales with system settings without clipping or overlap; touch targets meet the platform minimum; all web actions are keyboard-reachable with a visible focus state. | §8.5 |
| REQ-A11Y-005 | Locale formatting: dates, times, numbers, and currency (where shown) follow the user's locale. **[v1]** | Should | A date/time is unambiguous in both Arabic and English locales; the user can choose a 12/24-hour format. | REQ-A11Y-001 |
| REQ-A11Y-006 | Typography: Latin Inter and Arabic IBM Plex Sans Arabic, as specified in `DESIGN_SYSTEM.md`; no fallback that breaks Arabic shaping. **[MVP]** | Must | Arabic text renders correctly (shaping, ligatures, RTL) on all platforms; Latin and Arabic can appear mixed in one message. | DESIGN_SYSTEM.md |

### 7.18 Cross-cutting — REQ-X

| ID | Requirement | Priority | Acceptance criteria | Dependencies |
|---|---|---|---|---|
| REQ-X-001 | Every feature degrades honestly when its dependency is unavailable (AI down, network down, push down): messaging still works, the user is told what is unavailable, and nothing is silently lost. **[MVP]** | Must | Each dependency failure has a defined degraded behaviour in `ARCHITECTURE.md`; the UI shows it. | §8.2 |
| REQ-X-002 | Multi-device sync: chats, read state, settings, and contacts are consistent across a user's devices. **[v1]** | Must | A change on one device appears on the others within a stated time; conflicts are resolved as specified in `ARCHITECTURE.md`. | REQ-AUTH-002 |
| REQ-X-003 | Analytics and product instrumentation for the metrics in §4, with privacy controls. **[v1]** | Should | The §4 metrics can be computed from collected data; no message content is collected for analytics; the user can opt out of non-essential analytics where the law requires it. | §4, REQ-SEC-004 |

---

## 8. Non-functional requirements

> **All figures in this section are targets to be validated after implementation. None has been measured. A target is not a result. Where a target is labelled TBD, it must be set before the relevant release and recorded here.**

### 8.1 Performance (targets, not measured)

| ID | Requirement | Target | Notes |
|---|---|---|---|
| NFR-PERF-001 | Message send → delivered (recipient online, normal network) | p95 ≤ 2 s; p99 ≤ 5 s | Measured server-side and client-side; excludes recipient-offline time. |
| NFR-PERF-002 | Message send → visible in sender's chat (local echo) | ≤ 200 ms | Local echo must not wait for server acknowledgement. |
| NFR-PERF-003 | Chat list / conversation open (cached data) | p95 ≤ 500 ms | Cold start is covered by NFR-PERF-005. |
| NFR-PERF-004 | Search results (first page) | p95 ≤ 1 s | For a query over the user's accessible history; see REQ-SRCH-004 for the E2EE constraint. |
| NFR-PERF-005 | App cold start to usable chat list | p95 ≤ 3 s on a mid-range device (device definition TBD before testing) | "Mid-range device" must be defined in `TESTING_STRATEGY.md` before measurement. |
| NFR-PERF-006 | Push notification delivery (message received by server → notification on device) | p95 ≤ 10 s | Depends on FCM / APNs; the target is for BlablaX's part of the path plus the provider's normal delivery. |
| NFR-PERF-007 | Call setup (tap call → ringing) | p95 ≤ 3 s | On a normal network; see REQ-CALL-006 for degraded networks. |
| NFR-PERF-008 | AI first token / first response (AI chat) | Target TBD before v1 | Depends on provider and model; must be set per provider/model class before launch, not assumed here. |
| NFR-PERF-009 | Media upload (10 MB file, normal broadband / 4G) | Target TBD before v1 | Must be set with a defined network profile in `TESTING_STRATEGY.md`. |
| NFR-PERF-010 | API response time (non-media, non-AI endpoints) | p95 ≤ 300 ms server-side | Under the load defined in NFR-SCAL-001. |

### 8.2 Reliability

| ID | Requirement |
|---|---|
| NFR-REL-001 | **Availability target (production):** 99.9% monthly uptime for core messaging (send/receive, presence, push) — a target, not a measured result, and not a contractual SLA until the operations team confirms it. Planned maintenance windows are excluded only if announced in advance per the operations runbook. |
| NFR-REL-002 | **No silent message loss.** A message accepted by the server is delivered or its failure is surfaced to the sender (see REQ-OFF-001, REQ-MSG-009). |
| NFR-REL-003 | **Graceful degradation.** If the AI Gateway, a single AI provider, push delivery, or media storage is unavailable, messaging and calls continue; the affected feature shows an honest unavailable state (REQ-X-001). |
| NFR-REL-004 | **Data durability.** Message and media data are backed up and recoverable per the backup/restore plan in `ARCHITECTURE.md`; the recovery point and recovery time objectives (RPO / RTO) are TBD and must be set before production launch. |
| NFR-REL-005 | **Idempotency and retry safety.** Retried requests (client retry, network retry) do not create duplicate messages, charges, or agent actions (see REQ-MSG-009). |
| NFR-REL-006 | **Incident handling.** A severity definition, on-call path, and communication template exist before production launch; incidents are reviewed and their actions tracked (see `ARCHITECTURE.md` / operations runbook). |

### 8.3 Scalability

| ID | Requirement |
|---|---|
| NFR-SCAL-001 | The backend (NestJS 11, PostgreSQL 16, Redis 7.4, Socket.IO 4.8, LiveKit SFU, S3-compatible storage) must scale horizontally as described in `ARCHITECTURE.md`. Load targets (concurrent users, messages/second, concurrent calls) are **TBD** and must be set from a capacity model before v1 load testing; no load number is claimed here. |
| NFR-SCAL-002 | Group and community size limits are configuration (§10), not architectural ceilings; the architecture must state the tested maximum group/community size, once tested. Until tested, no maximum is claimed. |
| NFR-SCAL-003 | The AI Gateway must support adding a provider or model without a client release and without downtime for other providers (REQ-AI-008). |
| NFR-SCAL-004 | Storage (media, attachments) must scale independently of the application servers, via S3-compatible storage (MinIO local / AWS S3 prod). |
| NFR-SCAL-005 | Multi-region / data-residency support is **not** an MVP requirement; if a residency requirement emerges (see §12), it is a separate architectural decision, not a retrofit assumption. |

### 8.4 Security

Security requirements are defined in full in `SECURITY.md`. This section summarises the product-level requirements; in case of conflict, `SECURITY.md` governs the mechanism and this PRD governs the user-visible behaviour.

| ID | Requirement |
|---|---|
| NFR-SEC-001 | **E2EE by default** for 1:1 and group messaging using the Signal Protocol via libsignal (X3DH + Double Ratchet, Sender Keys for groups). No custom cryptography. Key management, verification, and re-keying follow `SECURITY.md`. |
| NFR-SEC-002 | **Authentication security:** OTP / password handling, rate limiting, lockout, session management, and 2FA follow `SECURITY.md` and REQ-AUTH-001/003/010. Secrets are never logged. |
| NFR-SEC-003 | **AI credentials only on the backend.** No AI provider key, token, or secret is shipped in, stored by, or transmitted through any client (REQ-AI-008). |
| NFR-SEC-004 | **Consent-gated AI processing.** Message content is sent to an AI provider only with the user's explicit consent for that purpose, with the provider and purpose disclosed (REQ-AI-007). Consent is recorded and revocable. |
| NFR-SEC-005 | **Least privilege everywhere:** users, agents, admins, and moderators can do only what their role/scope permits; every privileged action is logged (REQ-ADM-004, REQ-AGT-004). |
| NFR-SEC-006 | **Data protection in transit and at rest** as specified in `SECURITY.md` (TLS, storage encryption, key handling). |
| NFR-SEC-007 | **Vulnerability handling:** a responsible-disclosure path, dependency patching cadence, and a security review gate before each production release (see §13). No release is "secure" by assertion in this document. |
| NFR-SEC-008 | **Abuse resistance:** spam, phishing, and bulk-abuse controls (rate limits, reporting, blocking) are product features, not afterthoughts (REQ-PRI-001/004, REQ-ADM-002). |

### 8.5 Privacy

| ID | Requirement |
|---|---|
| NFR-PRI-001 | **Data minimisation:** collect only what is needed for the feature in use; no message content is collected for analytics or advertising (REQ-X-003). |
| NFR-PRI-002 | **Transparency:** the privacy policy and in-app explanations state, in plain language, what is collected, where it is stored, who can access it (including AI providers), and for how long. |
| NFR-PRI-003 | **User control:** export, deletion, consent withdrawal, and privacy settings work as specified in REQ-PRI-003, REQ-AUTH-007, and REQ-AI-005. |
| NFR-PRI-004 | **Legal compliance is TBD by jurisdiction.** The jurisdictions BlablaX will operate in, and the specific regulations that apply (e.g. data-protection law, retention law, age rules), are open questions (§12) and must be decided with legal advice before launch in each jurisdiction. This PRD does not claim compliance with any specific law. |

### 8.6 Accessibility (WCAG 2.2 AA)

| ID | Requirement |
|---|---|
| NFR-A11Y-001 | **Target: WCAG 2.2 AA** across the mobile and web apps. Conformance is a target to be verified by audit (see `TESTING_STRATEGY.md`); this PRD does not claim conformance has been achieved. |
| NFR-A11Y-002 | Contrast, text scaling, focus visibility, touch-target size, and keyboard operability meet WCAG 2.2 AA and the platform guidelines (REQ-A11Y-003/004). |
| NFR-A11Y-003 | Screen-reader flows for the core journeys (sign up, send/receive a message, join a call, manage notifications) are tested with real assistive technology before v1, not only with automated checks. |
| NFR-A11Y-004 | No feature is shipped in a form that is usable only by pointer or only by sight where an accessible alternative is feasible; where a feature genuinely cannot be made accessible, the limitation is documented and a workaround is provided. |
| NFR-A11Y-005 | Accessibility defects found in audit are triaged like functional defects: critical defects block release (§13). |

### 8.7 Internationalisation (i18n)

| ID | Requirement |
|---|---|
| NFR-I18N-001 | Arabic (RTL) and English (LTR) are first-class from the first release (REQ-A11Y-001). No user-facing string is hardcoded in one language. |
| NFR-I18N-002 | Layout mirrors correctly in RTL: navigation, chat bubbles, timestamps, icons with direction, and input fields all follow RTL conventions (see `DESIGN_SYSTEM.md`). |
| NFR-I18N-003 | Dates, times, numbers, and plurals follow the user's locale (REQ-A11Y-005). |
| NFR-I18N-004 | Adding a third language later must not require a redesign; strings are externalised from the start. Which languages follow Arabic and English is an open question (§12). |
| NFR-I18N-005 | AI features must state which languages they support; unsupported-language behaviour is honest (the AI says it cannot help in that language, rather than answering incorrectly). The supported-language list is TBD before v1. |

### 8.8 Observability

| ID | Requirement |
|---|---|
| NFR-OBS-001 | **Instrumentation:** the metrics in §4 are instrumented from the start (REQ-X-003); dashboards and alerts exist for availability, latency, error rate, queue depth, AI usage/cost, and call quality. |
| NFR-OBS-002 | **Logging:** structured logs with correlation IDs across client → API → AI Gateway → provider, sufficient to trace a single message, call, or agent action end-to-end. No message content or secret is logged. |
| NFR-OBS-003 | **Alerting:** alerts fire on the §8.1/§8.2 targets being breached, on AI provider failures, and on security-relevant events defined in `SECURITY.md`. Alert thresholds are TBD before production. |
| NFR-OBS-004 | **Auditability:** admin, moderator, and agent actions are auditable (REQ-ADM-004, REQ-AGT-004) and exportable. |
| NFR-OBS-005 | **Cost visibility:** AI token usage and cost are visible per user, per agent, and per organisation, before the bill arrives (REQ-AGT-007, REQ-AI-004). |

### 8.9 Maintainability and operability

| ID | Requirement |
|---|---|
| NFR-OPS-001 | Configuration (quotas, plans, providers, limits, feature flags) is changeable without a client release and without a code deploy where `ARCHITECTURE.md` says so; every configuration change is audited (REQ-ADM-008). |
| NFR-OPS-002 | The system runs locally via Docker Compose and in production on Kubernetes, as specified in `ARCHITECTURE.md`. Environment parity is a release-gate concern, not an assumption. |
| NFR-OPS-003 | Backups, restores, and rollbacks are tested (not merely documented) before production launch; the test result is recorded. |
| NFR-OPS-004 | Feature flags allow a feature to be disabled without a deploy, so a faulty AI feature or workflow can be switched off while messaging continues. |

---

## 9. Platform and scope boundaries

### 9.1 Platforms in scope (shared baseline — do not change without a PRD revision)

| Platform | Technology | Notes |
|---|---|---|
| Mobile — Android | Flutter | Primary mobile surface. |
| Mobile — iOS | Flutter | Primary mobile surface. |
| Web app | Flutter web, responsive | Full messaging + AI surface, responsive from phone-width to desktop. |
| Backend | NestJS 11, TypeScript 5.9, Node.js 22 LTS, PostgreSQL 16, Redis 7.4, Socket.IO 4.8 WebSockets, S3-compatible storage (MinIO local / AWS S3 prod), WebRTC via LiveKit SFU, FCM + APNs push, Docker Compose local / Kubernetes prod | As specified in `ARCHITECTURE.md`. |
| Admin dashboard | Flutter web module | Admin/moderation surface (REQ-ADM-001). |
| AI Gateway | Provider-independent, adapters for OpenAI, Anthropic Claude, Google Gemini, OpenAI-compatible self-hosted inference (vLLM / Ollama) | Credentials only on the backend (REQ-AI-008). |

### 9.2 Brand and design (shared baseline)

- **Brand:** original BlablaX identity — abstract N from converging speech arcs / orbit node.
- **Colours:** primary indigo `#5B5BD6`, secondary teal `#00B8A9`, dark background `#0E1116`. Full palette, usage, and contrast rules are in `DESIGN_SYSTEM.md`.
- **Typography:** Latin **Inter**, Arabic **IBM Plex Sans Arabic**.
- **Themes:** light / dark / dynamic (system).
- **Languages (first):** Arabic RTL + English LTR.

### 9.3 What "done" means for a platform

A feature is not done on a platform until it meets its requirements, its acceptance criteria, the NFRs that apply to it, and the testing defined in `TESTING_STRATEGY.md` — on that platform. A feature working on Android does not imply it works on iOS or web.

---

## 10. Subscription plans

> **No prices are stated in this document. Prices, currencies, billing periods, payment providers, trial terms, and refund terms are commercial decisions outside this PRD. Do not infer a price from any quota or feature listed here.**

### 10.1 Plan structure

| Plan | Intended for | Summary |
|---|---|---|
| **Free** | Casual users trying BlablaX | Core messaging, 1:1 and small-group chat, basic media and calls, limited AI. |
| **Plus** | Regular users who want more | Larger limits, more AI usage, more storage, more customisation. |
| **Pro** | Power users, creators, developers | Highest individual AI/agent limits, workflows, advanced features. |
| **Business** | Small businesses and teams | Business profile, shared inbox / agent handover, team seats, consolidated billing. |
| **Enterprise** | Organisations with compliance needs | Organisation policy, SSO (where available), audit/export, admin controls, custom limits. |

### 10.2 Feature / quota dimensions (admin-configurable)

The table below defines the **dimensions** that differ by plan and gives **illustrative default ranges** for each dimension. These ranges are **configurable defaults for discussion and design, not final commercial decisions and not prices**. The admin dashboard (REQ-ADM-008) must be able to change every value below without a code change. A dash (—) means "not included in the default for that tier; configurable by admin".

| Dimension | Free | Plus | Pro | Business | Enterprise |
|---|---|---|---|---|---|
| 1:1 messaging, groups, media, voice/video calls (core) | Included | Included | Included | Included | Included |
| Max group size (members) — illustrative default range | e.g. 100–256 | e.g. 500–1,000 | e.g. 1,000–5,000 | e.g. 5,000+ | Configurable / custom |
| Max community size — illustrative default range | — / small | e.g. 1,000 | e.g. 10,000 | e.g. 50,000 | Configurable / custom |
| Channels per community — illustrative default | e.g. 5 | e.g. 20 | e.g. 100 | e.g. 500 | Configurable / custom |
| AI chat — messages / tokens per month — illustrative default range | e.g. low (tens of messages) | e.g. hundreds of messages | e.g. thousands of messages | Shared pool per seat (configurable) | Configurable / custom pool |
| AI models available | One default model | Choice of enabled models | Choice of enabled models + priority | Choice of enabled models | Admin-chosen providers/models |
| Max agents per user — illustrative default | e.g. 0–1 | e.g. 3 | e.g. 10 | e.g. 25 per seat | Configurable / custom |
| Agent-in-group | — | Limited | Included | Included | Included, policy-controlled |
| Workflows (automations) — illustrative default | — | e.g. 3 | e.g. 20 | e.g. 100 | Configurable / custom |
| Workflow runs per month — illustrative default | — | e.g. low | e.g. medium | e.g. high | Configurable / custom |
| Storage per user (media/files) — illustrative default range | e.g. 1–5 GB | e.g. 10–50 GB | e.g. 100 GB–1 TB | Pooled per organisation | Configurable / custom |
| Max file size — illustrative default | e.g. 100 MB | e.g. 500 MB | e.g. 2 GB | e.g. 2–5 GB | Configurable / custom |
| Message / media retention | Standard | Standard | Extended (configurable) | Per organisation policy | Per organisation policy |
| Business profile, quick replies, away messages | — | — | — | Included | Included |
| Shared inbox / agent handover | — | — | — | Included | Included |
| Admin dashboard, moderation, audit log | Basic (own account) | Basic | Basic | Team admin | Full organisation admin |
| Organisation policy, SSO, consolidated billing | — | — | — | Partial | Included |
| Support level | Community / help centre | Standard | Priority | Priority | Named / SLA (terms TBD) |

**Notes on the table**

- "Illustrative default range" means: a starting value the admin can change. It is not a promise to the user and not a price. Final defaults are set by the product owner before paid plans launch and recorded in a configuration document, not in this PRD.
- Every dimension above must be enforceable by the backend (REQ-BILL-004) and visible to the user (REQ-BILL-001). A limit that is shown in marketing but not enforced, or enforced but not shown, is a defect.
- Enterprise limits are "configurable / custom" by design; an Enterprise contract may set any value through admin configuration.
- Free-tier limits must be sufficient for genuine everyday use (G1); a Free tier that cannot be used as a daily messenger fails the product goal, regardless of conversion.

### 10.3 Upgrade / downgrade

- A user can upgrade at any time; the new entitlements apply as specified in the billing rules (immediate or next period — the rule itself is a commercial decision outside this PRD, but whichever rule is chosen must be shown to the user before they confirm).
- A user can downgrade at any time; they are told, before confirming, what will change, when, and what happens to usage that exceeds the new plan (e.g. AI quota reduces, storage above the new limit is retained for a stated grace period or must be reduced — the exact rule is a commercial decision, but it must be stated, not silent).
- Downgrade or cancellation must never delete a user's messages or contacts without explicit warning and a chance to export (REQ-PRI-003).
- Plan changes are recorded in billing history (REQ-BILL-003).

### 10.4 Billing history

- The user can see every charge, refund, plan change, and invoice in one place (REQ-BILL-003).
- A failed payment produces a clear in-app message, a retry path, and a statement of what happens if payment is not completed (grace period, downgrade to Free) — the exact grace rule is a commercial decision, but it must be stated to the user.

---

## 11. Scope: MVP vs v1 vs later

> **Status reminder:** Phase 1 is documentation only. "MVP" and "v1" below are *planned scopes*, not shipped products. Nothing listed here is implemented.

### 11.1 MVP (minimum viable product) — planned scope

The MVP proves G1 (dependable messenger) plus the smallest credible slice of AI and community, so the product can be tested with real users.

**In MVP:**

- Auth & accounts: sign-up/sign-in (phone/email + OTP), sessions/devices, profile, privacy controls, account deletion flow (REQ-AUTH-001/002/004/005/007/008/010).
- 1:1 messaging: text, voice notes, reactions, reply/forward/edit/delete, read receipts, typing, E2EE, offline queue, block/mute/archive (REQ-MSG-001–006, 008–010; REQ-MSG-004 edit/delete within the stated window).
- Groups: create/manage, roles, E2EE, pin/rules, mute, leave (REQ-GRP-001–003, 005, 007, 008).
- Voice/video: 1:1 calls, in-call controls, call signalling/history (REQ-CALL-001, 003, 005, 007).
- Media & files: send/receive, compression + original option, auto-download controls, E2EE media (REQ-MED-001/002/004/006).
- Search: only where it does not compromise E2EE — the E2EE-safe design (REQ-SRCH-004/005) is required; full global search may be partial in MVP and complete in v1.
- Notifications: push, per-chat/group controls, lock-screen privacy (REQ-NOT-001–003).
- Offline: queue, offline reading, honest connectivity state, auto-reconnect (REQ-OFF-001–004).
- AI chat (basic): one dedicated AI chat, labelled, with usage visibility and deletion (REQ-AI-001, 003–005, 007, 008). Model choice is limited in MVP; full provider choice is v1.
- Privacy & safety: block/report, privacy controls (REQ-PRI-001/002, REQ-ADM-005).
- Accessibility & i18n: Arabic RTL + English LTR, light/dark themes, Inter / IBM Plex Sans Arabic (REQ-A11Y-001/002/006).
- Plans: Free tier plus the plan framework (REQ-BILL-001/004/007); paid billing may be stubbed or limited in MVP and completed in v1 — the exact MVP billing state is an open question (§12).

**MVP acceptance (all must hold before MVP is called complete):** every MVP requirement meets its acceptance criteria; the §8 targets that apply to MVP are measured (not assumed); 0 critical accessibility or security defects open; the §13 gates pass.

### 11.2 v1 — planned scope

v1 adds the full community, agent, and workflow surface, and completes billing and admin.

**Adds (beyond MVP):**

- Communities/channels in full (REQ-COM-001–006).
- Group calls, screen sharing, graceful call degradation (REQ-CALL-002, 004, 006).
- Group mentions/threads, group read receipts (REQ-GRP-004, 006).
- Full search: global, in-chat, filters (REQ-SRCH-001–003).
- Notifications: mentions in muted groups, quiet hours, read-state sync (REQ-NOT-004–006).
- Media: progress/resume, per-chat gallery (REQ-MED-003, 005).
- AI chat in full: provider/model choice, summarisation on request (REQ-AI-002, 006).
- AI agents in full (REQ-AGT-001–008).
- Agent-in-group (REQ-AGRP-001–005).
- Automation/workflows (REQ-WF-001–004, 006).
- Subscriptions & billing in full: upgrade/downgrade, billing history, cancellation, Business/Enterprise billing (REQ-BILL-002/003/005/006).
- Admin/moderation in full: dashboard, report queue, moderation actions, audit log, appeals, organisation policy (REQ-ADM-001–004, 006–008).
- Privacy & safety in full: data export, safety warnings, key verification (REQ-PRI-003–005).
- Accessibility in full: screen-reader flows, text scaling, keyboard navigation (REQ-A11Y-003–005).
- 2FA, change of phone/email (REQ-AUTH-003, 006).
- Disappearing messages (REQ-MSG-007).
- Enterprise provisioning/SSO where available (REQ-AUTH-009).

### 11.3 Later (after v1)

- Agent-to-agent collaboration (REQ-AGRP-006, REQ-WF-005).
- Age-appropriate protections, if and when scoped (REQ-PRI-006).
- Additional languages beyond Arabic and English (NFR-I18N-004).
- Multi-region / data-residency options (NFR-SCAL-005).
- Features listed as Could in §7 that were deferred from v1, only if re-prioritised.

### 11.4 Explicitly out of scope for Phase 1 / MVP

| Out of scope | Notes |
|---|---|
| Any production launch, public release, or paid billing going live | Phase 1 is documentation only. |
| Call recording | Not in MVP; requires explicit consent design (REQ-CALL-007). |
| A public social feed / algorithmic discovery | Non-goal NG2. |
| Custom cryptography | Non-goal NG3; Signal Protocol via libsignal only. |
| Training a foundation model | Non-goal NG4. |
| Monetisation via user data or ads in private chats | Non-goal NG5. |
| Full WhatsApp/Telegram parity | Non-goal NG6. |
| Native desktop apps (Windows/macOS/Linux) | Web app is the desktop surface; native desktop is not in MVP/v1 scope. |
| Hardware / wearable clients | Not in scope. |

---

## 12. Assumptions, open questions, and risks

### 12.1 Assumptions

| # | Assumption | If wrong… |
|---|---|---|
| A1 | Users will accept a new messenger if messaging is dependable, private, and Arabic-first, even without full parity with incumbents. | MVP adoption targets (§4) will not be met; scope must be re-cut toward parity features users actually ask for. |
| A2 | libsignal (Signal Protocol) can be integrated on Flutter mobile and Flutter web as specified in `SECURITY.md` / `ARCHITECTURE.md`. | E2EE scope or platform coverage must change; this is a Phase 2 spike, not a PRD assumption to be glossed over. |
| A3 | LiveKit SFU can deliver acceptable 1:1 and group call quality on the target networks. | Call scope, quality targets (§8.1), or provider choice must be revisited. |
| A4 | The AI Gateway can abstract OpenAI, Anthropic Claude, Google Gemini, and OpenAI-compatible self-hosted inference behind one interface without leaking provider specifics to clients. | Provider choice, AI feature scope, or the gateway design must change. |
| A5 | Admin-configurable quotas/plans are feasible without hardcoding commercial terms in clients. | Billing and plan work becomes a rewrite risk; §10 must be re-specified. |
| A6 | Arabic RTL + English LTR can be delivered to production quality in Flutter (mobile + web) with the chosen fonts. | i18n scope or the design system must change. |
| A7 | FCM + APNs push delivery is sufficient for the notification targets in §8.1. | Notification reliability targets must be revised. |
| A8 | A single NestJS backend (PostgreSQL 16, Redis 7.4, Socket.IO 4.8) can meet the §8 scalability targets once those targets are set. | Architecture must be revised before v1 load testing. |

### 12.2 Open questions

| # | Question | Owner / due |
|---|---|---|
| Q1 | What is the exact MVP billing state — Free only, or paid plans live from MVP? | Product Owner — before MVP build starts |
| Q2 | Which SSO providers (if any) are supported for Enterprise, and in which release? | Product Owner + Engineering Lead — before v1 |
| Q3 | In which jurisdictions will BlablaX launch first, and which data-protection / retention / age laws apply there? | Product Owner + Legal — before MVP launch |
| Q4 | What are the numeric targets for §4 metrics, §8.1 performance, §8.2 availability, and NFR-SCAL-001 load? (All currently TBD.) | Product Owner + Engineering Lead — before the relevant release |
| Q5 | What is the exact E2EE search design (REQ-SRCH-004) — on-device index, encrypted index, or search limited to non-E2EE metadata? | Security Owner + Engineering Lead — before search is built |
| Q6 | What are the exact disappearing-message timer options, edit/delete windows, and group read-receipt thresholds? | Product Owner — before MVP build |
| Q7 | What are the final illustrative default quotas in §10, and who approves them before paid plans launch? | Product Owner — before paid plans launch |
| Q8 | Which languages follow Arabic and English, and in which order? | Product Owner — after v1 |
| Q9 | What is the moderation SLA (time to first action, time to resolution) and the appeal process in detail? | Trust & Safety / Product Owner — before v1 |
| Q10 | What are the AI provider/model defaults per plan, and the supported languages for AI features? | Product Owner + Engineering Lead — before v1 |
| Q11 | What is the data-retention policy (messages, media, logs, audit logs) per plan and per jurisdiction? | Security / Privacy Owner + Legal — before MVP launch |
| Q12 | What is the exact group-size / community-size maximum that will be *tested* (not just configured) before v1? | Engineering Lead — before v1 load testing |

### 12.3 Risks

| # | Risk | Likelihood / impact (qualitative) | Mitigation |
|---|---|---|---|
| R1 | **E2EE + AI conflict:** users expect both E2EE and AI features that need server-side content access; a confused design could break trust or break encryption. | Medium / High | Explicit consent (REQ-AI-007), clear labelling, and the `SECURITY.md` design; never send E2EE content to a provider without consent. |
| R2 | **Agent misuse:** an agent in a group posts spam, leaks information, or acts outside its scope. | Medium / High | Least privilege, explicit authorisation, scope limits, audit log, instant revocation (REQ-AGT-002/004/005, REQ-AGRP-001–005). |
| R3 | **Moderation at scale:** large communities attract spam/abuse faster than moderators can respond. | High / Medium | Report queue, bulk actions, audit, and (later) agent-assisted triage — with human decision-making retained. |
| R4 | **AI cost overrun:** token usage exceeds budget (user, agent, or organisation). | Medium / High | Quotas, per-agent limits, usage visibility, and backend enforcement (REQ-AI-004, REQ-AGT-007, REQ-BILL-004). |
| R5 | **Provider dependence:** an AI provider changes pricing, terms, or availability. | Medium / Medium | Provider-independent gateway; no single-provider lock-in in client code (REQ-AI-008). |
| R6 | **Performance on low-end devices / poor networks.** | Medium / High | Offline-first design, compression, graceful call degradation, and testing on defined mid-range/low-end devices (`TESTING_STRATEGY.md`). |
| R7 | **Regulatory / legal risk** in a launch jurisdiction (data, age, retention). | Unknown until Q3 is answered / High | Do not launch in a jurisdiction until Q3/Q11 are answered with legal advice. |
| R8 | **Scope creep toward parity** with WhatsApp/Telegram delays MVP. | High / Medium | §11 scope is the gate; additions require a PRD revision and a recorded decision. |
| R9 | **Security vulnerability** in a dependency, the Signal integration, or the AI Gateway. | Medium / High | `SECURITY.md` review gate, dependency patching, and the §13 release gates. |
| R10 | **Accessibility delivered late** and retrofitted poorly. | Medium / Medium | WCAG 2.2 AA is a release gate (§13), not a post-launch task. |

---

## 13. Release and acceptance gates

No release (MVP, v1, or later) is accepted until **all** of the following hold for the scope of that release:

1. Every requirement in scope meets its acceptance criteria (§7) and is verified under `TESTING_STRATEGY.md`.
2. The applicable §8 targets have been **measured** (not assumed) and the results recorded; any target missed is either fixed or explicitly re-targeted with a recorded decision.
3. A security review has been completed per `SECURITY.md`, with no open critical or high-severity findings.
4. An accessibility audit has been completed against WCAG 2.2 AA, with no open critical defects (NFR-A11Y-005).
5. E2EE behaviour has been verified as specified in `SECURITY.md` (keys, re-keying, verification, media encryption).
6. AI consent, labelling, and audit behaviour has been verified (REQ-AI-003/007, REQ-AGT-004).
7. Rollback, backup/restore, and feature-flag kill-switches have been tested (NFR-OPS-003/004).
8. The §4 metrics for that release are instrumented and reporting (REQ-X-003).
9. Known limitations and open questions affecting the release are listed in the release notes — not hidden.

---

## 14. Traceability

This PRD is the **what**. The companion documents are the **how** and the **proof**. If a companion document contradicts this PRD, the contradiction must be raised and resolved; neither document silently overrides the other.

| Companion document | What it owns | PRD sections it traces to |
|---|---|---|
| `ARCHITECTURE.md` | System architecture, backend (NestJS 11, PostgreSQL 16, Redis 7.4, Socket.IO 4.8), storage, LiveKit, AI Gateway, deployment (Docker Compose / Kubernetes), offline/sync and degradation design | §7 (all), §8.1–8.3, §8.8–8.9, §9.1 |
| `DATABASE_SCHEMA.md` | Data model: users, chats, groups, communities, messages, media, agents, workflows, plans, audit logs | §7 (all REQ tables), §10 |
| `API_SPEC.md` | API contracts: auth, messaging, groups, calls, media, search, notifications, AI, agents, workflows, billing, admin | §7 (all), §9.1 |
| `SECURITY.md` | Signal Protocol / libsignal E2EE, key management, auth security, AI credential handling, consent, encryption at rest/in transit, audit, vulnerability handling | §7.2, §7.6, §7.10–7.12, §8.4, §8.5 |
| `DESIGN_SYSTEM.md` | Brand (abstract N, indigo `#5B5BD6`, teal `#00B8A9`, dark `#0E1116`), Inter / IBM Plex Sans Arabic, themes, RTL/LTR, components, accessibility tokens | §1.2, §5, §7.17, §8.6–8.7, §9.2 |
| `ROADMAP.md` | Sequencing: Phase 1 (documentation) → MVP → v1 → later; dates and milestones | §11, §13 |
| `TESTING_STRATEGY.md` | How every requirement and NFR is verified: test levels, devices, networks, E2EE/security testing, accessibility audit, load testing, release gates | §7, §8, §13 |
| `FEATURE_MATRIX.md` | Feature × platform × plan matrix: which feature is on which platform and in which plan | §7, §9, §10, §11 |

**Traceability rule:** every REQ-xxx in §7 must map to at least one API / schema / architecture element and at least one test in `TESTING_STRATEGY.md`. A requirement with no test is not verifiable and must be flagged in review.

---

## 15. Document control

| Version | Date | Author | Change |
|---|---|---|---|
| v0.1 | 2026-12-01 | Product (Phase 1 documentation) | Initial draft — documentation only. All runtime features Not implemented. No measured results, no prices, no claims of completion. |

**Reviewers (to be confirmed):** Product Owner, Engineering Lead, Design Lead, Security / Privacy Owner.

**Next review:** after the companion documents (`ARCHITECTURE.md`, `DATABASE_SCHEMA.md`, `API_SPEC.md`, `SECURITY.md`, `DESIGN_SYSTEM.md`, `ROADMAP.md`, `TESTING_STRATEGY.md`, `FEATURE_MATRIX.md`) are drafted, so contradictions can be resolved in one pass — and again before any build work starts, to close the open questions in §12.2 that gate MVP.

---

*End of PRD v0.1 — Phase 1, 2026-12-01. Draft — documentation only. All runtime features are Not implemented.*
