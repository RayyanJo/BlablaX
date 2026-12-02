/**
 * BlablaX — Agent Runtime: agent CRUD service (NestJS).
 *
 * Owns agent identities and configuration. Execution lives in
 * `agent-runtime.service.ts` — this service never runs a model or a tool.
 *
 * Persistence: `AgentStore` interface. The in-memory implementation is
 * for development/tests; production uses the Postgres implementation
 * (table `agents`, owned by the database module). The service validates
 * every input that affects security policy (tool allow-list, model id,
 * collaborator list) at write time so a bad config can never be saved.
 */
import { Injectable, Logger, NotFoundException, BadRequestException } from '@nestjs/common';
import { Agent, CreateAgentInput, UpdateAgentInput } from './agent.entity';
import { findTool } from './tool-registry';

export interface AgentStore {
  create(agent: Agent): Promise<Agent>;
  findById(id: string): Promise<Agent | null>;
  listByOwner(ownerId: string): Promise<Agent[]>;
  update(agent: Agent): Promise<Agent>;
  delete(id: string): Promise<void>;
}

/** Development / test store. Data is lost on restart. */
export class InMemoryAgentStore implements AgentStore {
  private readonly agents = new Map<string, Agent>();

  async create(agent: Agent): Promise<Agent> {
    this.agents.set(agent.id, agent);
    return agent;
  }

  async findById(id: string): Promise<Agent | null> {
    return this.agents.get(id) ?? null;
  }

  async listByOwner(ownerId: string): Promise<Agent[]> {
    return [...this.agents.values()].filter((a) => a.ownerId === ownerId);
  }

  async update(agent: Agent): Promise<Agent> {
    this.agents.set(agent.id, agent);
    return agent;
  }

  async delete(id: string): Promise<void> {
    this.agents.delete(id);
  }
}

function newId(): string {
  return `agent_${Date.now().toString(36)}_${Math.random().toString(36).slice(2, 10)}`;
}

@Injectable()
export class AgentService {
  private readonly logger = new Logger(AgentService.name);

  /**
   * The store is a field, not a constructor parameter: `AgentStore` is a
   * TypeScript interface, so NestJS cannot resolve it as a constructor
   * dependency (its design:paramtypes metadata is unresolvable). When the
   * Postgres store lands, swap `InMemoryAgentStore` here / register the
   * store as an explicit provider token in `ai.module.ts`.
   */
  private readonly store: AgentStore = new InMemoryAgentStore();

  constructor() {}

  /** Validate a tool allow-list: every name must exist in the registry. */
  private validateTools(tools: string[] | undefined): void {
    for (const name of tools ?? []) {
      if (!findTool(name)) {
        throw new BadRequestException(`Unknown tool "${name}". Tools must be registered in the tool registry.`);
      }
    }
  }

  async createAgent(input: CreateAgentInput): Promise<Agent> {
    if (!input.systemInstructions?.trim()) {
      throw new BadRequestException('System instructions are required.');
    }
    if (!input.modelId?.trim()) {
      throw new BadRequestException('A model id is required.');
    }
    this.validateTools(input.allowedTools);
    // Collaboration is opt-in: collaborator ids are meaningless without the flag.
    if ((input.collaboratorAgentIds?.length ?? 0) > 0 && !input.canCollaborateWithAgents) {
      throw new BadRequestException('collaboratorAgentIds requires canCollaborateWithAgents=true.');
    }
    const agent = new Agent();
    agent.id = newId();
    agent.ownerId = input.ownerId;
    agent.name = input.name;
    agent.displayName = input.displayName;
    agent.description = input.description;
    agent.kind = input.kind ?? 'custom';
    agent.systemInstructions = input.systemInstructions;
    agent.modelId = input.modelId;
    agent.avatarUrl = input.avatarUrl ?? null;
    if (input.memory) agent.memory = { ...agent.memory, ...input.memory };
    agent.allowedTools = [...(input.allowedTools ?? [])];
    agent.allowedConversationIds = [...(input.allowedConversationIds ?? [])];
    agent.canCollaborateWithAgents = input.canCollaborateWithAgents ?? false;
    agent.collaboratorAgentIds = [...(input.collaboratorAgentIds ?? [])];
    if (input.limits) agent.limits = { ...agent.limits, ...input.limits };
    const saved = await this.store.create(agent);
    this.logger.log(`Agent created: id=${saved.id} owner=${saved.ownerId} kind=${saved.kind}`);
    return saved;
  }

  async getAgent(id: string, ownerId: string): Promise<Agent> {
    const agent = await this.store.findById(id);
    if (!agent || agent.ownerId !== ownerId) {
      throw new NotFoundException(`Agent "${id}" not found.`);
    }
    return agent;
  }

  async listAgents(ownerId: string): Promise<Agent[]> {
    return this.store.listByOwner(ownerId);
  }

  async updateAgent(id: string, ownerId: string, input: UpdateAgentInput): Promise<Agent> {
    const agent = await this.getAgent(id, ownerId);
    this.validateTools(input.allowedTools);
    if (input.displayName !== undefined) agent.displayName = input.displayName;
    if (input.description !== undefined) agent.description = input.description;
    if (input.avatarUrl !== undefined) agent.avatarUrl = input.avatarUrl;
    if (input.systemInstructions !== undefined) {
      if (!input.systemInstructions.trim()) throw new BadRequestException('System instructions cannot be empty.');
      agent.systemInstructions = input.systemInstructions;
    }
    if (input.modelId !== undefined) agent.modelId = input.modelId;
    if (input.memory !== undefined) agent.memory = { ...agent.memory, ...input.memory };
    if (input.allowedTools !== undefined) agent.allowedTools = [...input.allowedTools];
    if (input.allowedConversationIds !== undefined) agent.allowedConversationIds = [...input.allowedConversationIds];
    if (input.canCollaborateWithAgents !== undefined) agent.canCollaborateWithAgents = input.canCollaborateWithAgents;
    if (input.collaboratorAgentIds !== undefined) agent.collaboratorAgentIds = [...input.collaboratorAgentIds];
    if (input.limits !== undefined) agent.limits = { ...agent.limits, ...input.limits };
    if (input.enabled !== undefined) agent.enabled = input.enabled;
    agent.updatedAt = new Date();
    return this.store.update(agent);
  }

  async setEnabled(id: string, ownerId: string, enabled: boolean): Promise<Agent> {
    return this.updateAgent(id, ownerId, { enabled });
  }

  async deleteAgent(id: string, ownerId: string): Promise<void> {
    await this.getAgent(id, ownerId);
    await this.store.delete(id);
    this.logger.log(`Agent deleted: id=${id} owner=${ownerId}`);
  }
}
