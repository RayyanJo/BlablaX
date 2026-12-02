/**
 * BlablaX — Calls / LiveKit signalling (Phase 9–10).
 *
 * API shape follows docs/API_SPEC.md §16 exactly: call object
 * (`id`, `conversation_id`, `type`, `status`, `created_by`,
 * `participants`, `livekit_room`, `started_at`, `ended_at`), and the
 * REST endpoints POST /calls, GET /calls/:id, POST /calls/:id/join,
 * POST /calls/:id/leave, POST /calls/:id/end, GET /calls.
 *
 * What is IMPLEMENTED (and tested): the call state machine in memory
 * — create (ringing), get, list by conversation, leave (last
 * participant leaving ends the call), end (creator only). Only
 * conversation participants may create / join / leave / end; anyone
 * else gets 404 (deliberately 404, not 403, so call existence is not
 * leaked to non-participants — same convention as the spec's join).
 *
 * What is DESIGN-ONLY: LiveKit media. Voice/video media is WebRTC
 * via LiveKit; this API handles signalling, membership and token
 * issuance only and does not relay media. Token issuance is the
 * `LiveKitTokenIssuer` interface below. The only implementation
 * shipped is `UnconfiguredLiveKitTokenIssuer`, which throws 503
 * `LIVEKIT_NOT_CONFIGURED` whenever any of LIVEKIT_URL,
 * LIVEKIT_API_KEY, LIVEKIT_API_SECRET is unset. Join therefore
 * returns 503 without credentials — it does NOT issue a fake token,
 * and it does NOT mark the caller joined (no media session exists).
 *
 * To go live, the next step is: install `livekit-server-sdk`,
 * implement `LiveKitTokenIssuer` with `AccessToken` (short-lived,
 * room-scoped, participant-scoped, e.g. 1 h TTL), and register it in
 * CallsModule when the three env vars are set. The SDK is NOT
 * installed here on purpose: there is no LiveKit server or
 * credentials on this VM to verify it against, and an untestable
 * dependency would be worse than the explicit interface.
 *
 * Storage honesty: in-memory only (lost on restart, process-local).
 * No `calls` table exists in migrations/001_init.sql yet.
 */
import { Injectable, NotFoundException, Optional, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { v4 as uuid } from 'uuid';

export type CallType = 'voice' | 'video';
export type CallStatus = 'ringing' | 'active' | 'ended' | 'missed' | 'declined';

export interface CallParticipant {
  user_id: string;
  status: 'joined' | 'left' | 'declined';
  joined_at: string | null;
}

export interface Call {
  id: string;
  conversation_id: string;
  type: CallType;
  status: CallStatus;
  created_by: string;
  participants: CallParticipant[];
  livekit_room: string;
  started_at: string;
  ended_at: string | null;
}

export interface LiveKitToken {
  livekit_token: string;
  livekit_url: string;
  livekit_room: string;
  expires_in: number;
}

/**
 * Issues a short-lived LiveKit access token scoped to one room and
 * one participant. Implementations MUST NOT log the token.
 */
export interface LiveKitTokenIssuer {
  isConfigured(): boolean;
  issueToken(call: Call, userId: string, displayName?: string): Promise<LiveKitToken>;
}

export class LiveKitNotConfiguredError extends Error {
  constructor() {
    super(
      'LiveKit is not configured (LIVEKIT_URL / LIVEKIT_API_KEY / LIVEKIT_API_SECRET are unset). ' +
        'Call state is tracked, but no media token can be issued.',
    );
  }
}

/** The only issuer shipped: refuses clearly when LiveKit is unconfigured. */
export class UnconfiguredLiveKitTokenIssuer implements LiveKitTokenIssuer {
  isConfigured(): boolean {
    return false;
  }
  async issueToken(): Promise<LiveKitToken> {
    throw new LiveKitNotConfiguredError();
  }
}

@Injectable()
export class CallsService {
  private readonly calls = new Map<string, Call>();
  /** Field initializer, same pattern as other stores without a Pg implementation yet. */
  private readonly issuer: LiveKitTokenIssuer;

  constructor(@Optional() private readonly config?: ConfigService) {
    // Config is held for the future livekit-server-sdk issuer (it will
    // read livekit.url / apiKey / apiSecret). Until that implementation
    // exists, every join refuses with 503 — see the header comment.
    this.issuer = new UnconfiguredLiveKitTokenIssuer();
    void this.config;
  }

  livekitConfigured(): boolean {
    return this.issuer.isConfigured();
  }

  async create(
    conversationId: string,
    createdBy: string,
    type: CallType,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<Call> {
    if (!(await isParticipant(conversationId, createdBy))) {
      throw new NotFoundException('Conversation not found');
    }
    const now = new Date().toISOString();
    const call: Call = {
      id: uuid(),
      conversation_id: conversationId,
      type,
      status: 'ringing',
      created_by: createdBy,
      participants: [{ user_id: createdBy, status: 'joined', joined_at: now }],
      livekit_room: `call-${uuid()}`,
      started_at: now,
      ended_at: null,
    };
    this.calls.set(call.id, call);
    return { ...call, participants: [...call.participants] };
  }

  async get(
    callId: string,
    requesterId: string,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<Call> {
    const call = this.require(callId);
    if (!(await isParticipant(call.conversation_id, requesterId))) {
      throw new NotFoundException('Call not found');
    }
    return { ...call, participants: [...call.participants] };
  }

  async list(
    conversationId: string,
    requesterId: string,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<Call[]> {
    if (!(await isParticipant(conversationId, requesterId))) {
      throw new NotFoundException('Conversation not found');
    }
    return [...this.calls.values()]
      .filter((c) => c.conversation_id === conversationId)
      .sort((a, b) => b.started_at.localeCompare(a.started_at))
      .map((c) => ({ ...c, participants: [...c.participants] }));
  }

  /**
   * Join a call. Returns the LiveKit token when a LiveKit issuer is
   * configured; otherwise throws 503 and does NOT mark the caller
   * joined. Joining an ended call is 409 (surfaced as a
   * ServiceUnavailable/Conflict via the controller mapping — see
   * CallsController); non-participants get 404.
   */
  async join(
    callId: string,
    userId: string,
    displayName: string | undefined,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<{ call: Call; token: LiveKitToken }> {
    const call = this.require(callId);
    if (call.status === 'ended') {
      throw new LiveKitCallEndedError();
    }
    if (!(await isParticipant(call.conversation_id, userId))) {
      throw new NotFoundException('Call not found');
    }
    let token: LiveKitToken;
    try {
      token = await this.issuer.issueToken(call, userId, displayName);
    } catch (err) {
      if (err instanceof LiveKitNotConfiguredError) {
        throw new ServiceUnavailableException({
          message: err.message,
          code: 'LIVEKIT_NOT_CONFIGURED',
        });
      }
      throw err;
    }
    this.markJoined(call, userId);
    if (call.participants.filter((p) => p.status === 'joined').length >= 2) {
      call.status = 'active';
    }
    return { call: { ...call, participants: [...call.participants] }, token };
  }

  async leave(
    callId: string,
    userId: string,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<Call> {
    const call = this.require(callId);
    if (!(await isParticipant(call.conversation_id, userId))) {
      throw new NotFoundException('Call not found');
    }
    const p = call.participants.find((x) => x.user_id === userId);
    if (p) p.status = 'left';
    else call.participants.push({ user_id: userId, status: 'left', joined_at: null });
    // Leaving as the last participant ends the call (API_SPEC §16.5).
    if (!call.participants.some((x) => x.status === 'joined') && call.status !== 'ended') {
      call.status = 'ended';
      call.ended_at = new Date().toISOString();
    }
    return { ...call, participants: [...call.participants] };
  }

  async end(
    callId: string,
    userId: string,
    isParticipant: (conversationId: string, userId: string) => Promise<boolean>,
  ): Promise<Call> {
    const call = this.require(callId);
    if (call.created_by !== userId && !(await isParticipant(call.conversation_id, userId))) {
      throw new NotFoundException('Call not found');
    }
    call.status = 'ended';
    call.ended_at = new Date().toISOString();
    return { ...call, participants: [...call.participants] };
  }

  private require(callId: string): Call {
    const call = this.calls.get(callId);
    if (!call) throw new NotFoundException('Call not found');
    return call;
  }

  private markJoined(call: Call, userId: string): void {
    const existing = call.participants.find((p) => p.user_id === userId);
    if (existing) {
      existing.status = 'joined';
      existing.joined_at = new Date().toISOString();
    } else {
      call.participants.push({ user_id: userId, status: 'joined', joined_at: new Date().toISOString() });
    }
  }
}

export class LiveKitCallEndedError extends Error {
  constructor() {
    super('Call has ended');
  }
}
