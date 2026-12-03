/**
 * BlablaX — real FCM push provider (Phase 9–10, Step 4).
 *
 * Built from the FCM_SERVICE_ACCOUNT_JSON env var (JSON string, read
 * via config `push.fcmServiceAccountJson`). The provider is created
 * ONLY when the value is present, parses as JSON, and contains the
 * three fields firebase-admin needs (project_id, private_key,
 * client_email). Anything else — absent, malformed, or missing a
 * field — yields the unconfigured provider, so the app boots and
 * serves exactly as before and sends refuse with 503
 * PUSH_NOT_CONFIGURED. Nothing here ever throws at boot: even an
 * initializeApp failure falls back to unconfigured (with a generic
 * warning log — no credential content, no error internals).
 *
 * Privacy: the raw push token is supplied transiently per send when
 * the caller passes one (see PushMessage.pushToken); otherwise the
 * service decrypts the device's stored token (AES-256-GCM, see
 * push-token-crypto.ts). A token is never stored in plaintext, never
 * returned, and never logged. FCM error details are mapped to generic
 * HTTP errors; provider internals never leak into error bodies.
 *
 * NOTE on the import below: this file imports the provider types from
 * notifications.service, which imports createFcmProvider from here.
 * The cycle is safe — neither module touches the other's values at
 * load time (only inside functions called after both modules load).
 */
import {
  BadGatewayException,
  BadRequestException,
  HttpException,
  HttpStatus,
  Logger,
  ServiceUnavailableException,
} from '@nestjs/common';
import { cert, getApps, initializeApp } from 'firebase-admin/app';
import { getMessaging } from 'firebase-admin/messaging';
import type { Message } from 'firebase-admin/messaging';
import type { PushMessage, PushProvider } from './notifications.service';
import { UnconfiguredPushProvider } from './notifications.service';

const logger = new Logger('FcmPushProvider');

/** Minimal surface of firebase-admin's Messaging used here (lets tests pass a stub). */
export interface FcmMessagingClient {
  send(message: Message): Promise<string>;
}

/** The three service-account fields firebase-admin needs. */
export interface FcmServiceAccountJson {
  project_id: string;
  private_key: string;
  client_email: string;
}

/**
 * Parse + validate the FCM_SERVICE_ACCOUNT_JSON env value. Returns
 * null for absent, malformed, or incomplete values — never throws.
 */
export function parseFcmServiceAccount(json: string | undefined | null): FcmServiceAccountJson | null {
  if (!json) return null;
  let parsed: unknown;
  try {
    parsed = JSON.parse(json);
  } catch {
    return null;
  }
  if (typeof parsed !== 'object' || parsed === null) return null;
  const { project_id, private_key, client_email } = parsed as Record<string, unknown>;
  if (
    typeof project_id !== 'string' ||
    !project_id ||
    typeof private_key !== 'string' ||
    !private_key ||
    typeof client_email !== 'string' ||
    !client_email
  ) {
    return null;
  }
  return { project_id, private_key, client_email };
}

/**
 * Build the FCM provider from the env value, or the unconfigured
 * provider when the value is absent/invalid or firebase-admin cannot
 * be initialized. Never throws.
 */
export function createFcmProvider(serviceAccountJson: string | undefined | null): PushProvider {
  const sa = parseFcmServiceAccount(serviceAccountJson);
  if (!sa) return new UnconfiguredPushProvider('fcm');
  try {
    // One default app per process: a second boot (e.g. tests) reuses it.
    if (getApps().length === 0) {
      initializeApp({
        credential: cert({
          projectId: sa.project_id,
          privateKey: sa.private_key,
          clientEmail: sa.client_email,
        }),
      });
    }
    return new FcmPushProvider(getMessaging());
  } catch {
    logger.warn('FCM service account could not be initialized; push stays unconfigured.');
    return new UnconfiguredPushProvider('fcm');
  }
}

/** FCM data payload values must be strings. */
function stringifyData(data: Record<string, unknown>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(data || {})) {
    out[k] = typeof v === 'string' ? v : JSON.stringify(v);
  }
  return out;
}

/**
 * Map an FCM send failure to a generic HTTP error. Provider internals
 * (error messages, codes, stack) are never included in the body.
 */
export function mapFcmError(err: unknown): Error {
  const code = (err as { code?: unknown } | null | undefined)?.code;
  switch (code) {
    case 'messaging/invalid-registration-token':
    case 'messaging/registration-token-not-registered':
      return new BadRequestException({
        message: 'The push token is invalid or no longer registered.',
        code: 'PUSH_TOKEN_INVALID',
      });
    case 'messaging/invalid-argument':
      return new BadRequestException({ message: 'The push message is invalid.', code: 'PUSH_MESSAGE_INVALID' });
    case 'messaging/message-rate-exceeded':
      // No 429 exception class in this @nestjs/common build — use
      // HttpException with the status directly.
      return new HttpException(
        { message: 'Push rate limit exceeded, retry later.', code: 'PUSH_RATE_LIMITED' },
        HttpStatus.TOO_MANY_REQUESTS,
      );
    case 'messaging/quota-exceeded':
    case 'messaging/server-unavailable':
    case 'messaging/internal-error':
    case 'messaging/unavailable':
      return new ServiceUnavailableException({
        message: 'Push delivery is temporarily unavailable.',
        code: 'PUSH_DELIVERY_FAILED',
      });
    default:
      return new BadGatewayException({ message: 'Push delivery failed.', code: 'PUSH_DELIVERY_FAILED' });
  }
}

export class FcmPushProvider implements PushProvider {
  readonly name = 'fcm' as const;

  constructor(private readonly messaging: FcmMessagingClient) {}

  isConfigured(): boolean {
    return true;
  }

  async send(msg: PushMessage): Promise<{ providerMessageId: string }> {
    // The raw token is transient: the caller supplies it per send
    // (send-test override) or the service decrypts the device's
    // stored token. Never log it.
    const token = msg.pushToken;
    if (!token) {
      throw new BadRequestException({
        message: 'A raw push token is required to send via FCM.',
        code: 'PUSH_TOKEN_REQUIRED',
      });
    }
    try {
      const id = await this.messaging.send({
        token,
        notification: { title: msg.title, body: msg.body },
        data: stringifyData(msg.data),
      });
      return { providerMessageId: id };
    } catch (err) {
      throw mapFcmError(err);
    }
  }
}
