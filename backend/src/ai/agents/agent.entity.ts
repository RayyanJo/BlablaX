/**
 * BlablaX — Agent Runtime: agent entity.
 *
 * Plain TypeScript model (no ORM import) so the AI module compiles
 * standalone. When the backend database module lands, annotate this
 * class with TypeORM decorators (`@Entity('agents')`, `@Column`, …)
 * using the column mapping in the JSDoc below — the field names and
 * types are chosen to map 1:1 onto the `agents` table defined in the
 * database schema document.
 *
 * Security invariants encoded in the shape itself:
 *  - `allowedTools` is an allow-list, never a deny-list. Empty = no tools.
 *  - `allowedConversationIds` scopes group participation: an agent only
 *    sees conversations explicitly listed (or DMs with its owner).
 *  - `canCollaborateWithAgents` + `collaboratorAgentIds` gate agent-to-
 *    agent communication; default is OFF.
 *  - `systemInstructions` are set by the owner/admin only. User messages
 *    and tool outputs can NEVER overwrite them (instruction hierarchy —
 *    enforced in agent-runtime.service.ts).
 *  - No field stores credentials, API keys, or E2EE key material.
 */

export type AgentKind =
  | 'personal_assistant'
  | 'research'
  | 'writing'
  | 'translation'
  | 'coding'
  | 'scheduling'
  | 'customer_support'
  | 'custom';

export interface AgentMemorySettings {
  /** Whether the agent keeps conversation memory at all. */
  enabled: boolean;
  /** Max remembered turns. */
  maxTurns: number;
  /** User can clear memory at any time; cleared memory is unrecoverable. */
  retentionDays: number;
}

export interface AgentLimits {
  /** Max tool calls per run. */
  maxToolCallsPerRun: number;
  /** Max tokens per run (0 = plan default). */
  maxTokensPerRun: number;
  /** Max runs per day (0 = unlimited within plan quota). */
  maxRunsPerDay: number;
  /** Max wall-clock seconds per run — the runtime aborts after this. */
  maxRunSeconds: number;
}

export class Agent {
  /** UUID, PK `agents.id`. */
  id!: string;
  /** Owner user id, FK `agents.owner_id`. Agents act only for their owner. */
  ownerId!: string;
  /** Unique per owner, `agents.name` (slug, e.g. `research-assistant`). */
  name!: string;
  /** Display name shown in chats. */
  displayName!: string;
  /** Avatar URL (object storage) or null. */
  avatarUrl?: string | null;
  /** Short public description. */
  description!: string;
  kind: AgentKind = 'custom';
  /** System instructions — owner/admin only. Never sourced from user messages or tool output. */
  systemInstructions!: string;
  /** Canonical model id, resolved through the AI Gateway model registry. */
  modelId!: string;
  memory: AgentMemorySettings = { enabled: true, maxTurns: 20, retentionDays: 30 };
  /** Allow-list of tool names (see tool-registry.ts). Empty = chat-only agent. */
  allowedTools: string[] = [];
  /** Conversations this agent may participate in. Empty = owner DM only. */
  allowedConversationIds: string[] = [];
  /** Agent-to-agent collaboration: off by default, explicit opt-in only. */
  canCollaborateWithAgents = false;
  collaboratorAgentIds: string[] = [];
  limits: AgentLimits = { maxToolCallsPerRun: 10, maxTokensPerRun: 0, maxRunsPerDay: 50, maxRunSeconds: 120 };
  /** Enable/disable switch (admin/owner). Disabled agents refuse all runs. */
  enabled = true;
  createdAt: Date = new Date();
  updatedAt: Date = new Date();
}

export interface CreateAgentInput {
  ownerId: string;
  name: string;
  displayName: string;
  description: string;
  kind?: AgentKind;
  systemInstructions: string;
  modelId: string;
  avatarUrl?: string | null;
  memory?: Partial<AgentMemorySettings>;
  allowedTools?: string[];
  allowedConversationIds?: string[];
  canCollaborateWithAgents?: boolean;
  collaboratorAgentIds?: string[];
  limits?: Partial<AgentLimits>;
}

export interface UpdateAgentInput {
  displayName?: string;
  description?: string;
  avatarUrl?: string | null;
  systemInstructions?: string;
  modelId?: string;
  memory?: Partial<AgentMemorySettings>;
  allowedTools?: string[];
  allowedConversationIds?: string[];
  canCollaborateWithAgents?: boolean;
  collaboratorAgentIds?: string[];
  limits?: Partial<AgentLimits>;
  enabled?: boolean;
}
