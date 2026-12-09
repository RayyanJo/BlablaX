/**
 * BlablaX — conversation-memory HTTP controllers (plan item 62).
 *
 * API contract (implemented literally — the mobile client builds on it):
 *   POST   /memory/imports                        multipart file=`file` + confirmRights=true
 *   GET    /memory/imports
 *   DELETE /memory/imports/:id
 *   POST   /memory/ask                           {importId? | conversationId?, question}
 *   POST   /conversations/:id/memory-opt-in      {enabled}
 *   GET    /conversations/:id/decisions
 *   POST   /conversations/:id/decisions          {text, kind, dueAt?}
 *   POST   /conversations/:id/decisions/extract  (EXTRA — on-demand AI extraction; not in the contract list, additive)
 *   PATCH  /memory/decisions/:id                 {text?, kind?, dueAt?}
 *   DELETE /memory/decisions/:id
 *   POST   /conversations/:id/guest-link         {expiresInDays?}
 *   DELETE /memory/guest-links/:id
 *   GET    /guest/:token                         public read-only HTML page (GuestController)
 *
 * DEVIATION (unavoidable without touching main.ts, which is outside
 * this round's files): the app sets a global `/api/v1` prefix, so the
 * guest page is served at /api/v1/guest/:token and the `url` returned
 * by POST /guest-link carries that prefix
 * (https://blablax-we.onrender.com/api/v1/guest/<token>) instead of
 * the contract's /guest/<token>. The link works as returned; the
 * mobile client must open the `url` value verbatim, never rebuild it.
 */
import { BadRequestException, Body, Controller, Delete, Get, Param, Patch, Post, Req, Res, UploadedFile, UseGuards, UseInterceptors } from '@nestjs/common';
import type { Request, Response } from 'express';
import { FileInterceptor } from '@nestjs/platform-express';
import { MemoryService, MEMORY_IMPORT_MAX_BYTES } from './memory.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

/** Minimal shape of the uploaded file (same structural typing as the transcription controller: @types/multer is not a dependency). */
interface UploadedImportFile {
  buffer: Buffer;
  originalname: string;
  mimetype: string;
  size: number;
}

@Controller('memory')
@UseGuards(JwtAuthGuard)
export class MemoryController {
  constructor(private readonly memory: MemoryService) {}

  @Post('imports')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: MEMORY_IMPORT_MAX_BYTES } }))
  async importWhatsApp(
    @CurrentUser('sub') userId: string,
    @UploadedFile() file: UploadedImportFile | undefined,
    @Body() body: { confirmRights?: string | boolean },
  ) {
    // Multipart bodies arrive as strings: accept true / "true" / "1".
    const confirmRights = body?.confirmRights === true || body?.confirmRights === 'true' || body?.confirmRights === '1';
    if (!file) throw new BadRequestException('No file uploaded (field name: "file"). Upload a WhatsApp .txt chat export.');
    return this.memory.importWhatsApp(userId, file, confirmRights);
  }

  @Get('imports')
  async listImports(@CurrentUser('sub') userId: string) {
    return this.memory.listImports(userId);
  }

  @Delete('imports/:id')
  async deleteImport(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.memory.deleteImport(userId, id);
  }

  @Post('ask')
  async ask(@CurrentUser('sub') userId: string, @Body() body: { importId?: string; conversationId?: string; question?: string }) {
    return this.memory.ask(userId, body as { importId?: string; conversationId?: string; question: string });
  }

  @Patch('decisions/:id')
  async updateDecision(
    @CurrentUser('sub') userId: string,
    @Param('id') id: string,
    @Body() body: { text?: string; kind?: 'decision' | 'appointment'; dueAt?: string },
  ) {
    return this.memory.updateDecision(userId, id, body);
  }

  @Delete('decisions/:id')
  async deleteDecision(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.memory.deleteDecision(userId, id);
  }

  @Delete('guest-links/:id')
  async revokeGuestLink(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.memory.revokeGuestLink(userId, id);
  }
}

/** Conversation-scoped memory endpoints (opt-in, decisions, guest links). */
@Controller('conversations')
@UseGuards(JwtAuthGuard)
export class ConversationMemoryController {
  constructor(private readonly memory: MemoryService) {}

  @Post(':id/memory-opt-in')
  async setOptIn(@CurrentUser('sub') userId: string, @Param('id') id: string, @Body() body: { enabled?: boolean }) {
    return this.memory.setOptIn(userId, id, body?.enabled as boolean);
  }

  @Get(':id/decisions')
  async listDecisions(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.memory.listDecisions(userId, id);
  }

  @Post(':id/decisions')
  async createDecision(
    @CurrentUser('sub') userId: string,
    @Param('id') id: string,
    @Body() body: { text?: string; kind?: 'decision' | 'appointment'; dueAt?: string },
  ) {
    return this.memory.createDecision(userId, id, body as { text: string; kind: 'decision' | 'appointment'; dueAt?: string });
  }

  @Post(':id/decisions/extract')
  async extractDecisions(@CurrentUser('sub') userId: string, @Param('id') id: string) {
    return this.memory.extractDecisions(userId, id);
  }

  @Post(':id/guest-link')
  async createGuestLink(@CurrentUser('sub') userId: string, @Param('id') id: string, @Body() body: { expiresInDays?: number }) {
    return this.memory.createGuestLink(userId, id, body?.expiresInDays);
  }
}

/**
 * Public guest page — NO auth guard on purpose. The token in the URL
 * is the only credential; the service verifies it (hash lookup +
 * expiry + revocation) on every request and rate-limits by IP.
 *
 * Server-rendered HTML with the data embedded and HTML-escaped. No
 * JavaScript fetches data and the token never appears in any script —
 * there is no script at all. Read-only: no forms, no links to any API.
 */
@Controller('guest')
export class GuestController {
  constructor(private readonly memory: MemoryService) {}

  @Get(':token')
  async guestPage(@Param('token') token: string, @Req() req: Request, @Res() res: Response) {
    const ip = req.ip ?? req.socket?.remoteAddress ?? 'unknown';
    const page = await this.memory.getGuestPage(token, `guest:${ip}`);
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('X-Robots-Tag', 'noindex, nofollow');
    res.send(renderGuestPage(page.title, page.messages, page.decisions));
  }
}

function escapeHtml(s: string): string {
  return s
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;')
    .replace(/'/g, '&#39;');
}

function renderGuestPage(
  title: string,
  messages: Array<{ senderName: string; content: string; createdAt: Date }>,
  decisions: Array<{ text: string; kind: string; dueAt?: Date | null; createdAt: Date }>,
): string {
  const msgHtml = messages
    .map(
      (m) =>
        `<article class="msg"><div class="meta"><strong>${escapeHtml(m.senderName)}</strong> <time>${escapeHtml(
          new Date(m.createdAt).toLocaleString(),
        )}</time></div><p>${escapeHtml(m.content)}</p></article>`,
    )
    .join('\n');
  const decHtml =
    decisions.length === 0
      ? '<p class="empty">No decisions or appointments yet.</p>'
      : `<ul>${decisions
          .map(
            (d) =>
              `<li><span class="kind">${escapeHtml(d.kind === 'appointment' ? '📅 Appointment' : '✅ Decision')}</span> ${escapeHtml(d.text)}${
                d.dueAt ? ` <time>— ${escapeHtml(new Date(d.dueAt).toLocaleDateString())}</time>` : ''
              }</li>`,
          )
          .join('\n')}</ul>`;
  return `<!DOCTYPE html>
<html lang="en" dir="auto">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>${escapeHtml(title)} — BlablaX guest view</title>
<style>body{font-family:system-ui,sans-serif;max-width:640px;margin:0 auto;padding:16px;color:#111;background:#fff}.banner{background:#eef4ff;border:1px solid #bcd3ff;border-radius:8px;padding:10px 12px;margin-bottom:16px}.msg{border-bottom:1px solid #eee;padding:10px 0}.meta{font-size:13px;color:#555;margin-bottom:4px}.msg p{margin:0;white-space:pre-wrap;word-break:break-word}h2{margin-top:24px}.kind{font-weight:600}.empty{color:#777}</style>
</head>
<body>
<div class="banner">Guest view (read-only) — you are viewing a shared BlablaX conversation. You cannot send messages or see member details beyond display names.</div>
<h1>${escapeHtml(title)}</h1>
<section>${msgHtml || '<p class="empty">No messages yet.</p>'}</section>
<h2>Decisions &amp; appointments</h2>
<section>${decHtml}</section>
</body>
</html>`;
}
