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
 * - Push tokens are secrets: only a SHA-256 hash is stored, the raw
 *   token is NEVER returned by any endpoint and NEVER logged.
 * - For E2EE conversations the notification body must not contain
 *   plaintext: `createNotification` accepts a `body` only for
 *   non-E2EE content; E2EE callers must pass the generic body
 *   ("New message") — the service does not invent plaintext.
 * - Re-registering a device_id upserts the token (hash).
 *
 * Storage honesty: in-memory only (lost on restart, process-local).
 * No `devices` / notifications tables exist in
 * migrations/001_init.sql yet.
 */
import { BadRequestException, Injectable, ServiceUnavailableException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import * as crypto from 'node:crypto';
import { v4 as uuid } from 'uuid';
import { createFcmProvider } from './fcm.provider';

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

export interface PushDevice {
  device_id: string;
  userId: string;
  platform: PushPlatform;
  provider: PushProviderName;
  /** SHA-256 hash of the push token — the raw token is never stored. */
  pushTokenHash: string;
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
   * Raw push token, supplied transiently by the caller at send time.
   * The backend stores only the SHA-256 hash (see PushDevice), so a
   * real provider send needs the token passed in here; it is never
   * stored and never logged.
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

const DEFAULT_PREFERENCES: NotificationPreferences = {
  messages: true,
  calls: true,
  mentions: true,
  groups: true,
  channels: true,
  marketing: false,
  quiet_hours: { enabled: false, start: '22:00', end: '08:00', timezone: 'UTC' },
};

@Injectable()
export class NotificationsService {
  private readonly notifications: AppNotification[] = [];
  private readonly devices = new Map<string, PushDevice>(); // device_id
  private readonly preferences = new Map<string, NotificationPreferences>();
  private readonly fcm: PushProvider;
  /** No APNs SDK/credentials are installed, so APNs refuses. */
  private readonly apns: PushProvider = new UnconfiguredPushProvider('apns');

  constructor(private readonly config: ConfigService) {
    // Never throws: absent/invalid FCM_SERVICE_ACCOUNT_JSON yields
    // the unconfigured provider (503 on send, exactly as before).
    this.fcm = createFcmProvider(this.config.get<string>('push.fcmServiceAccountJson'));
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
   * Register (upsert) a push device. Returns the public device record
   * — the push token is NEVER echoed back. `platform`/`provider`
   * must match (ios -> apns, android -> fcm).
   */
  registerDevice(
    userId: string,
    deviceId: string,
    platform: PushPlatform,
    provider: PushProviderName,
    pushToken: string,
  ): Omit<PushDevice, 'pushTokenHash' | 'userId'> & { registered_at: string } {
    if (!pushToken) throw new BadRequestException('push_token is required');
    const expected: PushProviderName = platform === 'ios' ? 'apns' : 'fcm';
    if (provider !== expected) {
      throw new BadRequestException(`provider "${provider}" does not match platform "${platform}" (expected "${expected}")`);
    }
    const device: PushDevice = {
      device_id: deviceId,
      userId,
      platform,
      provider,
      pushTokenHash: crypto.createHash('sha256').update(pushToken).digest('hex'),
      registered_at: new Date().toISOString(),
    };
    this.devices.set(deviceId, device);
    const { pushTokenHash: _h, userId: _u, ...pub } = device;
    return pub;
  }

  unregisterDevice(userId: string, deviceId: string): boolean {
    const d = this.devices.get(deviceId);
    if (!d || d.userId !== userId) return false;
    return this.devices.delete(deviceId);
  }

  listDevices(userId: string): Array<Omit<PushDevice, 'pushTokenHash'>> {
    return [...this.devices.values()].filter((d) => d.userId === userId);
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
   * Attempt a real push send. Refuses with 503 PUSH_NOT_CONFIGURED
   * while no provider is configured — never a fake "sent". The raw
   * push token is NOT stored (only its hash is); pass it transiently
   * via `pushToken` when the caller has it — it is never stored or
   * logged. A configured FCM provider without a token refuses with
   * 400 PUSH_TOKEN_REQUIRED.
   */
  async sendPush(
    userId: string,
    title: string,
    body: string,
    data: Record<string, unknown> = {},
    pushToken?: string,
  ): Promise<{ attempted: number; sent: number }> {
    const devices = [...this.devices.values()].filter((d) => d.userId === userId);
    if (devices.length === 0) return { attempted: 0, sent: 0 };
    let sent = 0;
    for (const device of devices) {
      const provider = device.provider === 'fcm' ? this.fcm : this.apns;
      if (!provider.isConfigured()) {
        throw new ServiceUnavailableException({
          message: new PushNotConfiguredError(device.provider).message,
          code: 'PUSH_NOT_CONFIGURED',
        });
      }
      await provider.send({ device, title, body, data, pushToken });
      sent += 1;
    }
    return { attempted: devices.length, sent };
  }
}
