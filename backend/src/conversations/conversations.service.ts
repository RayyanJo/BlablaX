import { BadRequestException, Inject, Injectable, NotFoundException } from '@nestjs/common';
import { ConversationType } from './dto';
import { CONVERSATION_REPOSITORY, ConversationRepository } from '../database/repositories';
export interface Participant { userId: string; role: 'owner' | 'admin' | 'member'; joinedAt: Date; }
export interface Conversation { id: string; type: ConversationType; title?: string; participants: Participant[]; createdBy: string; createdAt: Date; disappearingSeconds?: number | null; }
/** Allowed disappearing-message timers: null = off, else 1 day / 7 days / 90 days. */
export const ALLOWED_DISAPPEARING_SECONDS: ReadonlyArray<number> = [86400, 604800, 7776000];
/**
 * ConversationsService — business rules only; persistence lives in the
 * injected ConversationRepository (Postgres when DATABASE_URL is set,
 * otherwise the clearly-labelled in-memory fallback — see src/database/).
 */
@Injectable()
export class ConversationsService {
  constructor(@Inject(CONVERSATION_REPOSITORY) private readonly repo: ConversationRepository) {}
  create(createdBy: string, type: ConversationType, participantIds: string[], title?: string): Promise<Conversation> {
    const ids = Array.from(new Set([createdBy, ...participantIds]));
    const participants: Participant[] = ids.map((userId, i) => ({ userId, role: i === 0 ? 'owner' : 'member', joinedAt: new Date() }));
    return this.repo.create({ createdBy, type, title, participants });
  }
  async get(id: string): Promise<Conversation> { const c = await this.repo.get(id); if (!c) throw new NotFoundException('Conversation not found'); return c; }
  listForUser(userId: string): Promise<Conversation[]> { return this.repo.listForUser(userId); }
  isParticipant(id: string, userId: string): Promise<boolean> { return this.repo.isParticipant(id, userId); }
  async addParticipant(id: string, userId: string, role: Participant['role'] = 'member'): Promise<Conversation> {
    const c = await this.repo.addParticipant(id, userId, role); if (!c) throw new NotFoundException('Conversation not found'); return c;
  }
  /**
   * Set the disappearing-message timer for a conversation (null = off).
   * Any participant may set it (no admin-only rule). The value must be
   * null or one of ALLOWED_DISAPPEARING_SECONDS, otherwise 400.
   */
  async setDisappearing(id: string, seconds: number | null): Promise<Conversation> {
    if (seconds !== null && (typeof seconds !== 'number' || !ALLOWED_DISAPPEARING_SECONDS.includes(seconds))) {
      throw new BadRequestException('seconds must be null, 86400, 604800 or 7776000');
    }
    await this.get(id);
    const c = await this.repo.setDisappearingSeconds(id, seconds); if (!c) throw new NotFoundException('Conversation not found'); return c;
  }
  /** All conversations with a timer switched on (for the expiry sweeper). */
  listDisappearingTimers(): Promise<Array<{ conversationId: string; seconds: number }>> {
    return this.repo.listDisappearingTimers();
  }
}
