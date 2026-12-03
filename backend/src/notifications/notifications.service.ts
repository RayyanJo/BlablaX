/**
 * BlablaX — Notifications + push (Phase 9–10).
 *
 * API shape follows docs/API_SPEC.md §17: list notifications, mark
 * read, register/unregister push devices, get/update preferences.
 * The in-app notification list + preferences ARE implemented (in
 * memory, newest-first) and tested.
 *
 * Push delivery: FCM is REAL when FCM_SERVICE_ACCOUNT_JSON is set
 * (see fcm.provider.ts — firebase-admin, initialized only from a
 * present, parseable service-account JSON with project_id /
 * private_key / client_email; otherwise the unconfigured provider
 * below refuses with 503 PUSH_NOT_CONFIGURED, exactly as before).
 * APNs is still interface-only: no APNs credentials exist on this
 * VM, so `UnconfiguredApnsProvider` refuses with 503. To go live
 * with APNs: install an APNs library, implement `PushProvider` from
 * APNS_KEY_ID / APNS_TEAM_ID / APNS_KEY_P8, and register it when
 * configured — same pattern as FCM.
 *
 * Privacy rules enforced here (API_SPEC §17 / SECURITY.md §18.5):
 * - Push tokens are secrets: they are stored AES-256-GCM ENCRYPTED
 *   (key HKDF-derived from the JWT refresh secret — see
 *   push-token-crypto.ts), NEVER in plaintext, NEVER returned by any
 *   endpoint, NEVER logged. The SHA-256 hash is kept alongside the
 *   ciphertext for dedup / change detection without decrypting.
 *   (This supersedes the earlier "only the hash is stored" rule —
 *   the hash alone cannot deliver a push, so the token must be
 *   stored; encryption + never-return/never-log is what keeps it a
 *   secret. Approved by the user 2026-12-03.)
 * - For E2EE conversations the notification body must not contain
 *   plaintext: `notifyNewMessage` uses the generic body
 *   ("New message") for E2EE — the service does not invent plaintext.
 *   For non-E2EE conversations the body is a truncated preview (see
 *   `pushBodyFor`); SECURITY.md §18.5 says body inclusion SHOULD be
 *   an explicit user opt-in by default — that opt-in does not exist
 *   yet, so the preview behaviour is a known deviation from §18.5,
 *   recorded here until a preview toggle is added.
 * - Re-registering a device_id upserts the token (ciphertext + hash).
 * - A token the provider reports as invalid/expired is removed
 *   server-side; the client re-registers on next launch.
 *
 * Storage honesty: notification list + preferences are in-memory
 * only (lost on restart, process-local). Push DEVICES are durable:
 * `push_devices` (migration 005) when DATABASE_URL is set, otherwise
 * the clearly-labelled in-memory repository fallback.
 */
import { BadRequestException, HttpException, Inject, Injectable, Logger, Optional, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { v4 as uuid } from 'uuid';
import { createFcmProvider } from './fcm.provider';
import { decryptPushToken, derivePushTokenKey, encryptPushToken, hashPushToken } from './push-token-crypto';
import { InMemoryPushDeviceRepository } from '../database/in-memory-repositories';
import { PUSH_DEVICE_REPOSITORY, PushDeviceRepository, StoredPushDevice } from '../database/repositories';
import type { MessageType } from '../messages/dto';

export type NotificationType = 'message' | 'call' | 'mention' | 'group_invite' | 'system' | 'billing' | 'ai';
export type PushPlatform = 'ios' | 'android';
export type PushProviderName = 'fcm' | 'apns';

export interface AppNotification {
  id: string;
  userId: string;
  type: NotificationType;
  title: string;
  body: string;
  data: Record<string, unknown>;
  read: boolean;
  created_at: string;
}

/** Public device record — never carries a token (raw, encrypted, or hashed). */
export interface PushDevice {
  device_id: string;
  userId: string;
  platform: PushPlatform;
  provider: PushProviderName;
  registered_at: string;
}

export interface NotificationPreferences {
  messages: boolean;
  calls: boolean;
  mentions: boolean;
  groups: boolean;
  channels: boolean;
  marketing: boolean;
  quiet_hours: { enabled: boolean; start: string; end: string; timezone: string };
}

export interface PushMessage {
  device: PushDevice;
  title: string;
  body: string;
  data: Record<string, unknown>;
  /**
   * Raw push token, supplied transiently by the caller at send time
   * (the send-test override). When absent, the service decrypts the
   * device's stored token. Either way the token is never stored
   * here and never logged.
   */
  pushToken?: string;
}

/** Sends one push to one device. Implementations must never log the token. */
export interface PushProvider {
  readonly name: PushProviderName;
  isConfigured(): boolean;
  send(msg: PushMessage): Promise<{ providerMessageId: string }>;
}

export class PushNotConfiguredError extends Error {
  constructor(provider: PushProviderName) {
    super(
      `Push provider "${provider}" is not configured (no FCM service account / APNs credentials). ` +
        'No push was sent.',
    );
  }
}

export class UnconfiguredPushProvider implements PushProvider {
  constructor(public readonly name: PushProviderName) {}
  isConfigured(): boolean {
    return false;
  }
  async send(): Promise<{ providerMessageId: string }> {
    throw new PushNotConfiguredError(this.name);
  }
}

/** Input for the production push trigger (one new message). */
export interface NewMessagePushInput {
  conversationId: string;
  messageId: string;
  senderId: string;
  /** Display name for the notification title; 'BlablaX' when unknown. */
  senderDisplayName?: string;
  /** Recipients (sender excluded by the caller or here — never notified). */
  recipients: string[];
  /** True when the message is E2EE — the body is then generic only. */
  isE2ee: boolean;
  type: MessageType;
  content?: string;
  /** 'dm' | 'group' | 'channel' — picks the messages/groups preference toggle. */
  conversationType?: 'dm' | 'group' | 'channel';
}

/** Max characters of message text shown in a non-E2EE push preview. */
export const PUSH_PREVIEW_MAX_CHARS = 120;

/**
 * True when `now` falls inside the user's quiet hours. Overnight
 * windows (start > end) wrap midnight. Invalid times/timezones fail
 * OPEN (deliver) — a malformed preference must not silently drop
 * notifications. Pure function, unit-testable.
 */
export function isInQuietHours(prefs: NotificationPreferences, now = new Date()): boolean {
  const q = prefs.quiet_hours;
  if (!q?.enabled) return false;
  const parse = (s: string): number | null => {
    const m = /^(\d{1,2}):(\d{2})$/.exec(s.trim());
    if (!m) return null;
    const h = Number(m[1]);
    const mi = Number(m[2]);
    return h < 24 && mi < 60 ? h * 60 + mi : null;
  };
  const start = parse(q.start);
  const end = parse(q.end);
  if (start === null || end === null || start === end) return false;
  let mins: number;
  try {
    const parts = new Intl.DateTimeFormat('en-GB', {
      timeZone: q.timezone || 'UTC',
      hour: '2-digit',
      minute: '2-digit',
      hour12: false,
    }).formatToParts(now);
    const hour = Number(parts.find((p) => p.type === 'hour')?.value ?? '0');
    const minute = Number(parts.find((p) => p.type === 'minute')?.value ?? '0');
    mins = hour * 60 + minute;
  } catch {
    mins = now.getUTCHours() * 60 + now.getUTCMinutes();
  }
  return start < end ? mins >= start && mins < end : mins >= start || mins < end;
}

const DEFAULT_PREFERENCES: NotificationPreferences = {
  messages: true,
  calls: true,
  mentions: true,
  groups: true,
  channels: true,
  marketing: false,
  quiet_hours: { enabled: false, start: '22:00', end: '08:00', timezone: 'UTC' },
};

function toPublicDevice(d: StoredPushDevice): PushDevice {
  return { device_id: d.deviceId, userId: d.userId, platform: d.platform, provider: d.provider, registered_at: d.registeredAt };
}

@Injectable()
export class NotificationsService {
  private readonly logger = new Logger(NotificationsService.name);
  private readonly notifications: AppNotification[] = [];
  private readonly preferences = new Map<string, NotificationPreferences>();
  private readonly fcm: PushProvider;
  /** No APNs SDK/credentials are installed, so APNs refuses. */
  private readonly apns: PushProvider = new UnconfiguredPushProvider('apns');
  private readonly deviceStore: PushDeviceRepository;
  /** AES-256-GCM key for push tokens (HKDF from the JWT refresh secret). */
  private readonly tokenKey: Buffer;

  constructor(
    private readonly config: ConfigService,
    @Optional() @Inject(PUSH_DEVICE_REPOSITORY) devicesRepo?: PushDeviceRepository,
  ) {
    // Never throws: absent/invalid FCM_SERVICE_ACCOUNT_JSON yields
    // the unconfigured provider (503 on send, exactly as before).
    this.fcm = createFcmProvider(this.config.get<string>('push.fcmServiceAccountJson'));
    this.tokenKey = derivePushTokenKey(this.config.get<string>('jwt.refreshSecret') || '');
    // Durable `push_devices` table when DATABASE_URL is set, else the
    // clearly-labelled in-memory fallback (same rule as the other
    // repositories — see DatabaseModule).
    this.deviceStore = devicesRepo ?? new InMemoryPushDeviceRepository();
  }

  pushConfigured(): { fcm: boolean; apns: boolean } {
    return { fcm: this.fcm.isConfigured(), apns: this.apns.isConfigured() };
  }

  createNotification(
    userId: string,
    type: NotificationType,
    title: string,
    body: string,
    data: Record<string, unknown> = {},
  ): AppNotification {
    const n: AppNotification = {
      id: uuid(),
      userId,
      type,
      title,
      body,
      data,
      read: false,
      created_at: new Date().toISOString(),
    };
    this.notifications.push(n);
    return n;
  }

  list(userId: string, unreadOnly = false): AppNotification[] {
    return this.notifications
      .filter((n) => n.userId === userId && (!unreadOnly || !n.read))
      .sort((a, b) => b.created_at.localeCompare(a.created_at));
  }

  markRead(userId: string, ids: string[], markAll = false): { marked_read: number } {
    let count = 0;
    for (const n of this.notifications) {
      if (n.userId !== userId || n.read) continue;
      if (markAll || ids.includes(n.id)) {
        n.read = true;
        count += 1;
      }
    }
    return { marked_read: count };
  }

  /**
   * Register (upsert) a push device. The raw token is encrypted
   * (AES-256-GCM) and persisted with its SHA-256 hash; the response
   * is the public device record — the token is NEVER echoed back.
   * `platform`/`provider` must match (ios -> apns, android -> fcm).
   */
  async registerDevice(
    userId: string,
    deviceId: string,
    platform: PushPlatform,
    provider: PushProviderName,
    pushToken: string,
  ): Promise<Omit<PushDevice, 'userId'>> {
    if (!pushToken) throw new BadRequestException('push_token is required');
    const expected: PushProviderName = platform === 'ios' ? 'apns' : 'fcm';
    if (provider !== expected) {
      throw new BadRequestException(`provider "${provider}" does not match platform "${platform}" (expected "${expected}")`);
    }
    const stored = await this.deviceStore.upsert({
      userId,
      deviceId,
      platform,
      provider,
      tokenCiphertext: encryptPushToken(pushToken, this.tokenKey),
      tokenHash: hashPushToken(pushToken),
      registeredAt: new Date().toISOString(),
    });
    const { userId: _u, ...pub } = toPublicDevice(stored);
    return pub;
  }

  async unregisterDevice(userId: string, deviceId: string): Promise<boolean> {
    return this.deviceStore.delete(userId, deviceId);
  }

  async listDevices(userId: string): Promise<PushDevice[]> {
    return (await this.deviceStore.listByUser(userId)).map(toPublicDevice);
  }

  getPreferences(userId: string): NotificationPreferences {
    const saved = this.preferences.get(userId);
    return saved ? JSON.parse(JSON.stringify(saved)) : JSON.parse(JSON.stringify(DEFAULT_PREFERENCES));
  }

  updatePreferences(userId: string, patch: Partial<NotificationPreferences>): NotificationPreferences {
    const current = this.getPreferences(userId);
    // Drop undefined-valued keys: a class-transformed DTO carries
    // every declared property (missing ones as `undefined`), and
    // spreading those would wipe the stored defaults.
    const clean: Partial<NotificationPreferences> = {};
    for (const [k, v] of Object.entries(patch)) {
      if (v !== undefined) (clean as Record<string, unknown>)[k] = v;
    }
    const merged: NotificationPreferences = {
      ...current,
      ...clean,
      quiet_hours: { ...current.quiet_hours, ...(clean.quiet_hours || {}) },
    };
    this.preferences.set(userId, merged);
    return JSON.parse(JSON.stringify(merged));
  }

  /**
   * Production push trigger: a new message arrived. For every
   * recipient (never the sender) an in-app notification is recorded
   * and — unless their preferences say otherwise — a push is sent to
   * each of their devices. Best-effort by design: this method NEVER
   * throws (a push failure must never fail message delivery); per-
   * device failures are warned about generically and skipped.
   *
   * Preference gating applies to the PUSH only (the interruption):
   * the in-app notification is a passive record and is created
   * regardless. `messages` toggle for DMs, `groups` for group /
   * channel conversations; quiet hours suppress the push as well.
   */
  async notifyNewMessage(input: NewMessagePushInput): Promise<{ recipients: number; sent: number }> {
    const title = input.senderDisplayName?.trim() ? input.senderDisplayName.trim() : 'BlablaX';
    const body = this.pushBodyFor(input);
    const data = { conversationId: input.conversationId, messageId: input.messageId, type: 'message' };
    let recipients = 0;
    let sent = 0;
    for (const recipientId of input.recipients) {
      if (recipientId === input.senderId) continue;
      this.createNotification(recipientId, 'message', title, body, data);
      const prefs = this.getPreferences(recipientId);
      if (!this.isMessagePushEnabled(prefs, input.conversationType)) continue;
      if (isInQuietHours(prefs)) continue;
      recipients += 1;
      try {
        const res = await this.deliverToUser(recipientId, title, body, data);
        sent += res.sent;
      } catch (err) {
        // Belt and braces: deliverToUser already catches per device;
        // nothing here may ever propagate to message delivery.
        this.logger.warn(`Push delivery failed for a new message: ${(err as Error).message}`);
      }
    }
    return { recipients, sent };
  }

  /**
   * Attempt a real push send (ops/test hook). Refuses with 503
   * PUSH_NOT_CONFIGURED while no provider is configured — never a
   * fake "sent". The stored token is decrypted transiently per
   * device; an explicit `pushToken` overrides the stored token
   * (useful to test one specific token). A configured FCM provider
   * with no usable token refuses with 400 PUSH_TOKEN_REQUIRED.
   */
  async sendPush(
    userId: string,
    title: string,
    body: string,
    data: Record<string, unknown> = {},
    pushToken?: string,
  ): Promise<{ attempted: number; sent: number }> {
    const devices = await this.deviceStore.listByUser(userId);
    if (devices.length === 0) return { attempted: 0, sent: 0 };
    let sent = 0;
    let usable = 0;
    for (const device of devices) {
      const provider = device.provider === 'fcm' ? this.fcm : this.apns;
      if (!provider.isConfigured()) {
        throw new ServiceUnavailableException({
          message: new PushNotConfiguredError(device.provider).message,
          code: 'PUSH_NOT_CONFIGURED',
        });
      }
      const token = pushToken ?? this.decryptStoredToken(device);
      if (!token) continue;
      usable += 1;
      await this.sendToDevice(device, provider, title, body, data, token);
      sent += 1;
    }
    if (usable === 0) {
      // No device had a usable token and no transient token was
      // supplied: surface the provider's honest 400 instead of
      // claiming an attempt.
      throw new BadRequestException({
        message: 'A raw push token is required to send via FCM (no usable stored token was found).',
        code: 'PUSH_TOKEN_REQUIRED',
      });
    }
    return { attempted: devices.length, sent };
  }

  /** Which preference toggle gates message pushes for this conversation type. */
  private isMessagePushEnabled(prefs: NotificationPreferences, type?: NewMessagePushInput['conversationType']): boolean {
    return type === 'group' || type === 'channel' ? prefs.groups : prefs.messages;
  }

  /** Push body for a new message. E2EE → generic only, never plaintext. */
  private pushBodyFor(input: NewMessagePushInput): string {
    if (input.isE2ee) return 'New message';
    if (input.type === 'image') return 'Sent a photo';
    if (input.type === 'file') return 'Sent a file';
    if (input.type === 'voice') return 'Sent a voice message';
    if (input.type === 'dolphin') return 'Sent a dolphin';
    if (input.type === 'system') return 'New message';
    const text = (input.content ?? '').trim();
    if (!text) return 'New message';
    return text.length > PUSH_PREVIEW_MAX_CHARS ? `${text.slice(0, PUSH_PREVIEW_MAX_CHARS)}…` : text;
  }

  /**
   * Best-effort delivery to one user's devices. Never throws: an
   * unconfigured provider, an undecryptable token, or a provider
   * failure just means that device is skipped (warned generically).
   * A token the provider reports as invalid/expired is removed
   * server-side (API_SPEC §17.3) so it is never retried forever.
   */
  private async deliverToUser(
    userId: string,
    title: string,
    body: string,
    data: Record<string, unknown>,
  ): Promise<{ attempted: number; sent: number }> {
    const devices = await this.deviceStore.listByUser(userId);
    let sent = 0;
    for (const device of devices) {
      const provider = device.provider === 'fcm' ? this.fcm : this.apns;
      if (!provider.isConfigured()) continue;
      const token = this.decryptStoredToken(device);
      if (!token) continue;
      try {
        await this.sendToDevice(device, provider, title, body, data, token);
        sent += 1;
      } catch (err) {
        if (this.isTokenInvalidError(err)) {
          await this.deviceStore.delete(userId, device.deviceId).catch(() => undefined);
          this.logger.warn('Removed a push device whose token the provider reported as invalid.');
        } else {
          this.logger.warn(`Push delivery failed for a device: ${(err as Error).message}`);
        }
      }
    }
    return { attempted: devices.length, sent };
  }

  /**
   * Send to one device through its provider. On a token-invalid
   * error the device is removed server-side (API_SPEC §17.3); the
   * error still propagates so the ops hook reports it honestly.
   */
  private async sendToDevice(
    device: StoredPushDevice,
    provider: PushProvider,
    title: string,
    body: string,
    data: Record<string, unknown>,
    token: string,
  ): Promise<void> {
    try {
      await provider.send({ device: toPublicDevice(device), title, body, data, pushToken: token });
    } catch (err) {
      if (this.isTokenInvalidError(err)) {
        await this.deviceStore.delete(device.userId, device.deviceId).catch(() => undefined);
        this.logger.warn('Removed a push device whose token the provider reported as invalid.');
      }
      throw err;
    }
  }

  /** Decrypt a stored token transiently. Null when undecryptable (e.g. key rotated) — never throws. */
  private decryptStoredToken(device: StoredPushDevice): string | null {
    try {
      return decryptPushToken(device.tokenCiphertext, this.tokenKey);
    } catch {
      // No token content in the log, ever — not even the ciphertext.
      this.logger.warn('A stored push token could not be decrypted; skipping that device.');
      return null;
    }
  }

  /** True when the error is the provider's "token invalid/expired" mapping. */
  private isTokenInvalidError(err: unknown): boolean {
    if (err instanceof HttpException) {
      const res = err.getResponse() as { code?: unknown } | string;
      return typeof res === 'object' && res !== null && res.code === 'PUSH_TOKEN_INVALID';
    }
    return false;
  }
}
