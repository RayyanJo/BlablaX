import { BadRequestException, Controller, Get, Query, UseGuards } from '@nestjs/common';
import { MessagesService } from './messages.service';
import { normalizeArabicText } from './arabic-normalize';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

/**
 * Message search — `GET /messages/search?q=...`.
 *
 * Scoped to conversations the caller participates in (enforced in
 * MessagesService.search, which passes only the caller's conversation
 * ids to the repository). The query is normalised (Arabic hamza/alef
 * unification, diacritics stripped — see `arabic-normalize.ts`) and
 * results are ranked: exact normalised matches first, then
 * trigram-similar matches (Pg: ts_rank + similarity, migration 002;
 * in-memory: the same trigram coefficient).
 */
@Controller('messages')
@UseGuards(JwtAuthGuard)
export class MessageSearchController {
  constructor(private readonly msgs: MessagesService) {}

  @Get('search')
  async search(@CurrentUser('sub') userId: string, @Query('q') q = '', @Query('limit') limit?: string) {
    // Reliability round, item 8b: an empty / whitespace-only / missing
    // query is a client error (400), not a silent []. The service-level
    // search() still returns [] for an empty query (its own contract,
    // pinned by messages-search.spec.ts) — the 400 lives here, at the
    // HTTP boundary, so other service callers are unaffected.
    if (!normalizeArabicText(q)) throw new BadRequestException('Search query must not be empty');
    const results = await this.msgs.search(userId, q, limit ? parseInt(limit, 10) : 50);
    return { query: q, normalizedQuery: normalizeArabicText(q), count: results.length, results };
  }
}
