/**
 * BlablaX — @AI mention parsing (AI round, part 1). Pure logic, no
 * NestJS / I/O, so it is unit-testable in isolation.
 *
 * Trigger: a text message containing "@AI" (case-insensitive, word
 * boundary before the "@"), or starting with "/ai".
 *
 * Model selection: an alias or a full free-tier model id right after
 * the mention — "@AI gpt-oss ..." or "@AI:openai/gpt-oss-120b ...".
 * The first token after the mention is consumed as a model ONLY when
 * it resolves to a free-tier model, or when it LOOKS like a model id
 * (contains "/", or a letter + optional hyphen + digit, e.g. "gpt-4o")
 * — the latter is kept as `requestedModel` so the service can refuse
 * it honestly instead of silently serving something else. An unknown
 * plain word stays part of the prompt.
 * With no model token, the gateway's free-tier chain decides
 * (Arabic-heavy → qwen first, else gpt-oss-120b first).
 *
 * The allow-list is exactly the free-tier chain (free-tier.ts):
 * qwen/qwen3.8-27b, openai/gpt-oss-120b, gemini-2.5-flash,
 * openrouter/free. Groq's gpt-oss-20b is deliberately NOT here — it
 * is a working Groq model (the council uses it via gateway.chat) but
 * it is not in the free-tier chain, so chatFreeTier would ignore it
 * as a startModel and silently serve another model instead.
 */

/** The AI assistant's account (a real users row, created on first use). */
export const AI_ASSISTANT_EMAIL = 'ai@blablax.local';
export const AI_ASSISTANT_DISPLAY_NAME = 'BlablaX AI';

/** How many recent messages form the @AI reply context. */
export const MENTION_CONTEXT_MESSAGES = 20;
/** Prompt-token budget for an @AI call (Groq free plan: 4096/request). */
export const MENTION_MAX_PROMPT_TOKENS = 2500;
/** Max completion tokens for an @AI reply (2500 + 800 < 4096). */
export const MENTION_MAX_RESPONSE_TOKENS = 800;

/** Short alias → canonical free-tier model id. */
export const MENTION_MODEL_ALIASES: Record<string, string> = {
  qwen: 'qwen/qwen3.8-27b',
  'qwen/qwen3.8-27b': 'qwen/qwen3.8-27b',
  'gpt-oss': 'openai/gpt-oss-120b',
  'gpt-oss-120b': 'openai/gpt-oss-120b',
  'openai/gpt-oss-120b': 'openai/gpt-oss-120b',
  gemini: 'gemini-2.5-flash',
  'gemini-2.5-flash': 'gemini-2.5-flash',
  openrouter: 'openrouter/free',
  'openrouter/free': 'openrouter/free',
};

/** Every model an @AI reply may use: exactly the free-tier chain. */
export const MENTION_ALLOWED_MODELS: string[] = [
  ...new Set(Object.values(MENTION_MODEL_ALIASES)),
];

/** Resolve an alias / model id to a canonical free-tier model, or undefined. */
export function resolveMentionModel(token: string | undefined): string | undefined {
  if (!token) return undefined;
  return MENTION_MODEL_ALIASES[token.toLowerCase()];
}

export interface ParsedMention {
  /** The question / instruction for the AI (mention + model token removed). */
  prompt: string;
  /** Canonical id when the user named one, else undefined (chain default). */
  requestedModel?: string;
}

const MENTION_RE = /(?:^|\s)@ai\b/i;
const COMMAND_RE = /^\/ai\b/i;

/**
 * Parse a message for an @AI mention. Returns null when the message
 * does not trigger a reply (no mention, or a mention with no prompt).
 */
export function parseAiMention(content: string | undefined): ParsedMention | null {
  if (!content) return null;
  const text = content.trim();
  if (!text) return null;

  // "/ai ..." command: everything after the command is the rest.
  const cmd = COMMAND_RE.exec(text);
  if (cmd) {
    const rest = text.slice(cmd[0].length).trim();
    return splitModelAndPrompt(rest);
  }

  // "@AI ..." anywhere (word boundary before the "@": "a@ai.com" is not a mention).
  const at = MENTION_RE.exec(text);
  if (!at) return null;
  const atIndex = (at.index ?? 0) + at[0].indexOf('@');
  const before = text.slice(0, atIndex).trim();
  const after = text.slice(atIndex + 3).trim(); // skip "@AI"
  if (after) return splitModelAndPrompt(after);
  if (before) return { prompt: before }; // "what is this @AI"
  return null;
}

/**
 * Split "rest" into an optional model token + prompt. A leading token
 * is a model when it resolves to a free-tier model, or when it LOOKS
 * like a model id (contains "/", or a letter + optional hyphen +
 * digit, e.g. "gpt-4o") — the latter is returned unresolved so the
 * caller refuses it honestly. Otherwise the whole rest is the
 * prompt. Null when there is no prompt at all.
 */
function splitModelAndPrompt(rest: string): ParsedMention | null {
  const trimmed = rest.trim();
  if (!trimmed) return null;
  // "@AI:model ..." — the colon form glues the model to the mention.
  const colon = /^:(\S+)\s*(.*)$/s.exec(trimmed);
  if (colon) {
    const model = colon[1];
    const prompt = (colon[2] ?? '').trim();
    if (!prompt) return null;
    return { prompt, requestedModel: model };
  }
  const firstSpace = trimmed.search(/\s/);
  const first = firstSpace === -1 ? trimmed : trimmed.slice(0, firstSpace);
  const remainder = firstSpace === -1 ? '' : trimmed.slice(firstSpace).trim();
  const resolved = resolveMentionModel(first);
  if (resolved) {
    if (!remainder) return null;
    return { prompt: remainder, requestedModel: resolved };
  }
  if (first.includes('/') || /[a-z]-?\d/i.test(first)) {
    // Looks like a model id but is not in the free tier: keep it so
    // the service refuses it by name instead of answering with a
    // different model.
    if (!remainder) return null;
    return { prompt: remainder, requestedModel: first };
  }
  return { prompt: trimmed };
}
