/**
 * Agent runtime spec (Phase 5–8): runAgent + approval flow.
 *
 * - Runs are refused (no model call) for disabled agents, wrong owners,
 *   conversations outside the allow-list, and E2EE without authorisation.
 * - A sensitive tool on the allow-list returns `approval_required`
 *   (single-use, 15-min window); resuming executes it — and because no
 *   executor is wired, the tool REFUSES clearly instead of faking a
 *   result. Denying discards the approval. A resumed approval is gone.
 * - runAgent with no gateway fails with a clear reason, never a fake reply.
 * - A stub gateway lets the full run → approval → resume path be tested.
 */
import { AgentRuntimeService } from './agent-runtime.service';
import { AgentService } from './agent.service';
import { Agent } from './agent.entity';

async function makeAgent(overrides: Partial<Agent> = {}): Promise<Agent> {
  const svc = new AgentService();
  return svc.createAgent({
    ownerId: 'owner1',
    name: 'helper',
    displayName: 'Helper',
    description: 'Test agent',
    systemInstructions: 'Be helpful.',
    modelId: 'gpt-4o-mini',
    allowedTools: ['send_message', 'web_search'],
    allowedConversationIds: ['conv1'],
    ...overrides,
  });
}

describe('AgentRuntimeService.runAgent', () => {
  it('refuses disabled agents, wrong owners, disallowed conversations, and unauthorised E2EE', async () => {
    const runtime = new AgentRuntimeService();
    const agent = await makeAgent();

    // Disable via update (createAgent has no `enabled` input).
    const svc = new AgentService();
    const off = await svc.createAgent({ ownerId: 'owner1', name: 'off', displayName: 'Off', description: '', systemInstructions: 'x', modelId: 'gpt-4o-mini' });
    await svc.setEnabled(off.id, 'owner1', false);
    const refusedDisabled = await runtime.runAgent({ agent: off, ownerId: 'owner1', conversationId: `dm:owner1`, userMessage: 'hi' });
    expect(refusedDisabled.status).toBe('refused');
    expect(refusedDisabled.reason).toMatch(/disabled/);

    const refusedOwner = await runtime.runAgent({ agent, ownerId: 'someone-else', conversationId: 'conv1', userMessage: 'hi' });
    expect(refusedOwner.status).toBe('refused');
    expect(refusedOwner.reason).toMatch(/does not belong/);

    const refusedConv = await runtime.runAgent({ agent, ownerId: 'owner1', conversationId: 'conv-other', userMessage: 'hi' });
    expect(refusedConv.status).toBe('refused');
    expect(refusedConv.reason).toMatch(/not authorised for conversation/);

    const refusedE2ee = await runtime.runAgent({ agent, ownerId: 'owner1', conversationId: 'conv1', userMessage: 'hi', isE2eeConversation: true, aiAccessAuthorized: false });
    expect(refusedE2ee.status).toBe('refused');
    expect(refusedE2ee.reason).toMatch(/not authorised/);

    // No gateway wired: fails clearly, never a fake reply.
    const noGateway = await runtime.runAgent({ agent, ownerId: 'owner1', conversationId: 'conv1', userMessage: 'hi' });
    expect(noGateway.status).toBe('failed');
    expect(noGateway.reason).toMatch(/gateway is not wired/);
  });

  it('runs through the gateway and requests approval for a sensitive tool call', async () => {
    const agent = await makeAgent();
    const stubGateway = {
      chat: async () => ({
        model: 'gpt-4o-mini', provider: 'openai', content: 'I will send that for you.',
        toolCalls: [{ id: 'tc1', name: 'send_message', arguments: { conversationId: 'conv1', text: 'hello' } }],
        usage: { promptTokens: 10, completionTokens: 5, totalTokens: 15 },
        finishReason: 'tool_calls',
      }),
    };
    const runtime = new AgentRuntimeService(stubGateway as never);
    const result = await runtime.runAgent({ agent, ownerId: 'owner1', conversationId: 'conv1', userMessage: 'send hello' });
    expect(result.status).toBe('approval_required');
    const approvalStep = result.steps.find((s) => s.type === 'approval_required');
    expect(approvalStep?.toolName).toBe('send_message');
    expect(approvalStep?.approvalId).toBeTruthy();

    // Approving executes the tool — but no executor is wired, so it
    // refuses clearly instead of faking a result.
    const resumed = await runtime.resumeRun(approvalStep!.approvalId!, agent);
    expect(resumed.type).toBe('tool_call');
    expect(resumed.content).toMatch(/not yet wired to a real implementation/);

    // Single-use: the approval is gone after resume.
    const again = await runtime.resumeRun(approvalStep!.approvalId!, agent);
    expect(again.content).toMatch(/Approval not found/);

    // Audit captured the approval request + grant.
    const audit = await runtime.getAuditLog(agent.id);
    expect(audit.map((e) => e.event)).toContain('approval_requested');
    expect(audit.map((e) => e.event)).toContain('approval_granted');
  });

  it('callTool refuses tools outside the allow-list and denies approvals cleanly', async () => {
    const runtime = new AgentRuntimeService();
    const agent = await makeAgent();
    const denied = await runtime.callTool(agent, 'run1', 'http_fetch', { url: 'https://example.com' });
    expect(denied.content).toMatch(/not on this agent's allow-list/);

    const approval = await runtime.callTool(agent, 'run1', 'send_message', { conversationId: 'conv1', text: 'hi' });
    expect(approval.type).toBe('approval_required');
    await runtime.denyRun(approval.approvalId!, agent);
    const afterDeny = await runtime.resumeRun(approval.approvalId!, agent);
    expect(afterDeny.content).toMatch(/Approval not found/);
    const audit = await runtime.getAuditLog(agent.id);
    expect(audit.map((e) => e.event)).toContain('approval_denied');
  });
});
