/**
 * BlablaX — Agent Runtime: tool registry.
 *
 * Tools are the ONLY way an agent touches the outside world. Every tool
 * is declared here with:
 *   - a stable name,
 *   - a JSON Schema for its arguments (validated before execution),
 *   - a sensitivity level (read / write / sensitive),
 *   - whether it requires human approval before running.
 *
 * An agent may only call tools on its allow-list (see agent.entity.ts).
 * A tool that is not registered here cannot be called — there is no
 * dynamic / stringly-typed tool invocation path.
 *
 * Sensitive tools (sending messages, external calls, file writes, money,
 * account changes) ALWAYS require human approval, even when allow-listed.
 * Approval is enforced in agent-runtime.service.ts, not in the tool.
 *
 * Sandboxing: tools run server-side with scoped arguments only. No tool
 * receives a shell, raw network access, or the user's credentials. Tools
 * that need an external service use a server-side credential scoped to
 * that service, never the user's session token.
 */
import type { AiToolDefinition } from '../providers/provider.interface';

export type ToolSensitivity = 'read' | 'write' | 'sensitive';

export interface ToolDefinition extends AiToolDefinition {
  sensitivity: ToolSensitivity;
  /** True = a human must approve each invocation (in addition to allow-listing). */
  requiresApproval: boolean;
  /** Tool category, for admin UI grouping. */
  category: string;
}

/**
 * Built-in tool catalogue. Real implementations live in the tool
 * executor (agent-runtime.service.ts `executeTool`); this registry is
 * the declaration + policy source of truth.
 */
export const TOOL_REGISTRY: ToolDefinition[] = [
  {
    name: 'web_search',
    description: 'Search the public web and return short, sourced summaries.',
    parameters: { type: 'object', properties: { query: { type: 'string' }, maxResults: { type: 'number', default: 5 } }, required: ['query'] },
    sensitivity: 'read',
    requiresApproval: false,
    category: 'research',
  },
  {
    name: 'summarize_text',
    description: 'Summarize supplied text. Input must come from an already-authorised source.',
    parameters: { type: 'object', properties: { text: { type: 'string' }, maxWords: { type: 'number', default: 200 } }, required: ['text'] },
    sensitivity: 'read',
    requiresApproval: false,
    category: 'writing',
  },
  {
    name: 'translate_text',
    description: 'Translate supplied text to a target language.',
    parameters: { type: 'object', properties: { text: { type: 'string' }, targetLanguage: { type: 'string' } }, required: ['text', 'targetLanguage'] },
    sensitivity: 'read',
    requiresApproval: false,
    category: 'writing',
  },
  {
    name: 'create_calendar_event',
    description: 'Create a calendar event for the user.',
    parameters: { type: 'object', properties: { title: { type: 'string' }, start: { type: 'string' }, end: { type: 'string' }, description: { type: 'string' } }, required: ['title', 'start', 'end'] },
    sensitivity: 'write',
    requiresApproval: true,
    category: 'scheduling',
  },
  {
    name: 'send_message',
    description: 'Send a message on the user\'s behalf to a conversation the user has authorised.',
    parameters: { type: 'object', properties: { conversationId: { type: 'string' }, text: { type: 'string' } }, required: ['conversationId', 'text'] },
    sensitivity: 'sensitive',
    requiresApproval: true,
    category: 'messaging',
  },
  {
    name: 'read_file',
    description: 'Read a file the user has explicitly shared with this agent run.',
    parameters: { type: 'object', properties: { fileId: { type: 'string' } }, required: ['fileId'] },
    sensitivity: 'read',
    requiresApproval: false,
    category: 'files',
  },
  {
    name: 'http_fetch',
    description: 'Fetch a URL from an allow-listed domain. No credentials are attached.',
    parameters: { type: 'object', properties: { url: { type: 'string' } }, required: ['url'] },
    sensitivity: 'read',
    requiresApproval: true,
    category: 'research',
  },
];

export function findTool(name: string): ToolDefinition | undefined {
  return TOOL_REGISTRY.find((t) => t.name === name);
}

/** Minimal JSON-Schema-ish validation: required fields + basic types. Full validation uses a schema validator in production. */
export function validateToolArguments(tool: ToolDefinition, args: unknown): { ok: boolean; error?: string } {
  if (typeof args !== 'object' || args === null || Array.isArray(args)) {
    return { ok: false, error: 'Tool arguments must be a JSON object.' };
  }
  const params = tool.parameters as { required?: string[]; properties?: Record<string, { type?: string }> };
  for (const field of params.required ?? []) {
    if (!(field in (args as Record<string, unknown>))) {
      return { ok: false, error: `Missing required argument "${field}" for tool "${tool.name}".` };
    }
  }
  for (const [field, value] of Object.entries(args as Record<string, unknown>)) {
    const expected = params.properties?.[field]?.type;
    if (!expected) continue; // Unknown fields are rejected by the runtime, not here.
    const actual = Array.isArray(value) ? 'array' : typeof value;
    if (actual !== expected) {
      return { ok: false, error: `Argument "${field}" must be ${expected}, got ${actual}.` };
    }
  }
  return { ok: true };
}
