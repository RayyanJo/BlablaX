/**
 * BlablaX — AI Gateway: HTTP controller.
 *
 * Routes (all authenticated by the real `AiAuthGuard`, which verifies
 * the JWT and loads the caller's plan — see `ai-auth.guard.ts`):
 *   POST /ai/chat     — non-streaming chat completion
 *   POST /ai/stream   — SSE streaming chat completion
 *   GET  /ai/models   — models the gateway can serve
 *   GET  /ai/usage    — caller's usage summary (last N days, via UsageService)
 *   GET  /ai/health   — provider health (admin only in production;
 *                        restricted here by the placeholder guard + a
 *                        TODO to add a roles guard from the admin module)
 *
 * Quota errors are returned as 429 with a clear message (the gateway
 * throws QuotaExceededError when the caller's plan quota is exhausted).
 * E2EE: clients MUST send `isE2eeConversation` + `aiAccessAuthorized`.
 * The gateway refuses E2EE content without explicit authorisation.
 * Clients must never send E2EE plaintext "just in case" — the flag is
 * the contract, and the server enforces it.
 */
import {
  Body,
  Controller,
  Get,
  Post,
  Query,
  Req,
  Res,
  UseGuards,
  HttpException,
  HttpStatus,
} from '@nestjs/common';
import type { Response, Request } from 'express';
import { AiGatewayService, E2eeAiAccessDeniedError, FreeTierDailyCapExceededError, QuotaExceededError, RateLimitedError } from './ai-gateway.service';
import { UsageService } from './usage.service';
import { ChatRequest, ProviderKeyMissingError } from './providers/provider.interface';
import { AiAuthGuard } from './ai-auth.guard';
import { AiRateLimitGuard } from '../common/security/rate-limit.guard';

interface AuthenticatedRequest extends Request {
  user: { id: string; plan?: string };
}

interface ChatBody extends Omit<ChatRequest, 'isE2eeConversation' | 'aiAccessAuthorized'> {
  conversationId?: string;
  /** True when the source conversation is E2EE. */
  isE2eeConversation?: boolean;
  /** Explicit per-conversation user authorisation for AI access. */
  aiAccessAuthorized?: boolean;
}

@Controller('ai')
@UseGuards(AiAuthGuard, AiRateLimitGuard)
export class AiController {
  constructor(private readonly gateway: AiGatewayService, private readonly usageService: UsageService) {}

  @Get('models')
  async listModels() {
    return { models: await this.gateway.listModels() };
  }

  @Get('health')
  async health() {
    // TODO(admin): restrict to admins via RolesGuard once the admin module lands.
    return { providers: await this.gateway.health() };
  }

  @Get('usage')
  async usage(@Req() req: AuthenticatedRequest, @Query('days') days = '30') {
    const nDays = Number(days) || 30;
    const summary = await this.usageService.getUsageSummary(req.user.id, nDays);
    return { userId: req.user.id, plan: req.user.plan, days: nDays, ...summary };
  }

  @Get('free-tier')
  async freeTier() {
    // No secrets: only the chain, which providers are configured, and the caps.
    return { freeTier: this.gateway.freeTierStatus() };
  }

  @Post('chat/free')
  async chatFree(@Body() body: ChatBody & { arabicHeavy?: boolean }, @Req() req: AuthenticatedRequest) {
    try {
      const response = await this.gateway.chatFreeTier(
        {
          model: body.model ?? 'openai/gpt-oss-120b',
          messages: body.messages,
          temperature: body.temperature,
          maxTokens: body.maxTokens,
          stop: body.stop,
          tools: body.tools,
          requestId: body.requestId,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
        },
        {
          userId: req.user.id,
          plan: req.user.plan,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
          conversationId: body.conversationId,
          requestId: body.requestId,
        },
        { startModel: body.model, arabicHeavy: body.arabicHeavy },
      );
      return response;
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post('stream/free')
  async streamFree(@Body() body: ChatBody & { arabicHeavy?: boolean }, @Req() req: AuthenticatedRequest, @Res() res: Response) {
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    try {
      for await (const chunk of this.gateway.streamFreeTier(
        {
          model: body.model ?? 'openai/gpt-oss-120b',
          messages: body.messages,
          temperature: body.temperature,
          maxTokens: body.maxTokens,
          stop: body.stop,
          tools: body.tools,
          requestId: body.requestId,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
        },
        {
          userId: req.user.id,
          plan: req.user.plan,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
          conversationId: body.conversationId,
          requestId: body.requestId,
        },
        { startModel: body.model, arabicHeavy: body.arabicHeavy },
      )) {
        res.write(`data: ${JSON.stringify(chunk)}\n\n`);
        if (chunk.done) break;
      }
      res.write('data: [DONE]\n\n');
      res.end();
    } catch (err) {
      const mapped = this.mapError(err);
      if (!res.headersSent) res.status(mapped.getStatus());
      res.write(`event: error\ndata: ${JSON.stringify({ message: mapped.message, status: mapped.getStatus() })}\n\n`);
      res.end();
    }
  }

  @Post('chat')
  async chat(@Body() body: ChatBody, @Req() req: AuthenticatedRequest) {
    try {
      const response = await this.gateway.chat(
        {
          model: body.model,
          messages: body.messages,
          temperature: body.temperature,
          maxTokens: body.maxTokens,
          stop: body.stop,
          tools: body.tools,
          requestId: body.requestId,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
        },
        {
          userId: req.user.id,
          plan: req.user.plan,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
          conversationId: body.conversationId,
          requestId: body.requestId,
        },
      );
      return response;
    } catch (err) {
      throw this.mapError(err);
    }
  }

  @Post('stream')
  async stream(@Body() body: ChatBody, @Req() req: AuthenticatedRequest, @Res() res: Response) {
    res.setHeader('Content-Type', 'text/event-stream');
    res.setHeader('Cache-Control', 'no-cache');
    res.setHeader('Connection', 'keep-alive');
    try {
      for await (const chunk of this.gateway.streamChat(
        {
          model: body.model,
          messages: body.messages,
          temperature: body.temperature,
          maxTokens: body.maxTokens,
          stop: body.stop,
          tools: body.tools,
          requestId: body.requestId,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
        },
        {
          userId: req.user.id,
          plan: req.user.plan,
          isE2eeConversation: body.isE2eeConversation,
          aiAccessAuthorized: body.aiAccessAuthorized,
          conversationId: body.conversationId,
          requestId: body.requestId,
        },
      )) {
        res.write(`data: ${JSON.stringify(chunk)}\n\n`);
        if (chunk.done) break;
      }
      res.write('data: [DONE]\n\n');
      res.end();
    } catch (err) {
      const mapped = this.mapError(err);
      // SSE errors are delivered as an error event so a connected client
      // can distinguish them from a clean end-of-stream.
      if (!res.headersSent) res.status(mapped.getStatus());
      res.write(`event: error\ndata: ${JSON.stringify({ message: mapped.message, status: mapped.getStatus() })}\n\n`);
      res.end();
    }
  }

  private mapError(err: unknown): HttpException {
    if (err instanceof E2eeAiAccessDeniedError) {
      return new HttpException(err.message, HttpStatus.FORBIDDEN);
    }
    if (err instanceof QuotaExceededError) {
      // Plan quota exhausted: 429 with the gateway's clear reason
      // (which plan, which window, how much was used vs the limit).
      return new HttpException(err.message, HttpStatus.TOO_MANY_REQUESTS);
    }
    if (err instanceof FreeTierDailyCapExceededError) {
      return new HttpException(err.message, HttpStatus.TOO_MANY_REQUESTS);
    }
    if (err instanceof RateLimitedError) {
      return new HttpException(err.message, HttpStatus.TOO_MANY_REQUESTS);
    }
    if (err instanceof ProviderKeyMissingError) {
      // Safe to surface: the message names the missing env var, never a secret.
      return new HttpException(err.message, HttpStatus.BAD_GATEWAY);
    }
    if (err instanceof Error && 'status' in err && typeof (err as { status: number }).status === 'number') {
      const status = (err as { status: number }).status;
      if (status === 401 || status === 403) return new HttpException('AI provider authentication failed. Contact an administrator.', HttpStatus.BAD_GATEWAY);
      return new HttpException((err as Error).message, HttpStatus.BAD_GATEWAY);
    }
    return new HttpException('AI gateway error.', HttpStatus.BAD_GATEWAY);
  }
}
