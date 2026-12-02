import { Inject, Injectable, NotFoundException } from '@nestjs/common';
import { ConversationType } from './dto';
import { CONVERSATION_REPOSITORY, ConversationRepository } from '../database/repositories';
export interface Participant { userId: string; role: 'owner' | 'admin' | 'member'; joinedAt: Date; }
export interface Conversation { id: string; type: ConversationType; title?: string; participants: Participant[]; createdBy: string; createdAt: Date; }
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
}
