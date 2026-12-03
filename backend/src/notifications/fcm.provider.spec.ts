/**
 * FCM provider unit tests — no live network, no real firebase-admin
 * init: FcmPushProvider takes a stub messaging client, and the
 * service-account parsing is pure. The factory path (real
 * firebase-admin, mocked) is covered at HTTP level in
 * notifications.spec.ts.
 */
import { FcmMessagingClient, FcmPushProvider, mapFcmError, parseFcmServiceAccount } from './fcm.provider';
import { PushMessage } from './notifications.service';

const FAKE_SA = JSON.stringify({
  project_id: 'fake-project',
  private_key: '-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----\n',
  client_email: 'fake@fake-project.iam.gserviceaccount.com',
});

function stubMessaging(impl?: (msg: unknown) => Promise<string>): { client: FcmMessagingClient; calls: unknown[] } {
  const calls: unknown[] = [];
  const client: FcmMessagingClient = {
    send: async (msg) => {
      calls.push(msg);
      return impl ? impl(msg) : 'mock-message-id-1';
    },
  };
  return { client, calls };
}

function baseMsg(over: Partial<PushMessage> = {}): PushMessage {
  return {
    device: {
      device_id: 'dev-1',
      userId: 'u-1',
      platform: 'android',
      provider: 'fcm',
      pushTokenHash: 'deadbeef',
      registered_at: new Date().toISOString(),
    },
    title: 'Hello',
    body: 'test body',
    data: { conversation_id: 'c-1', unread: 3 },
    pushToken: 'raw-fcm-token-abc',
    ...over,
  };
}

describe('parseFcmServiceAccount', () => {
  it('accepts a complete service-account JSON', () => {
    const sa = parseFcmServiceAccount(FAKE_SA);
    expect(sa).toEqual({
      project_id: 'fake-project',
      private_key: '-----BEGIN PRIVATE KEY-----\nfake\n-----END PRIVATE KEY-----\n',
      client_email: 'fake@fake-project.iam.gserviceaccount.com',
    });
  });

  it('returns null for absent / empty values', () => {
    expect(parseFcmServiceAccount(undefined)).toBeNull();
    expect(parseFcmServiceAccount(null)).toBeNull();
    expect(parseFcmServiceAccount('')).toBeNull();
  });

  it('returns null for malformed JSON or non-objects', () => {
    expect(parseFcmServiceAccount('not-json{')).toBeNull();
    expect(parseFcmServiceAccount('"just a string"')).toBeNull();
    expect(parseFcmServiceAccount('42')).toBeNull();
  });

  it('returns null when a required field is missing or empty', () => {
    expect(parseFcmServiceAccount(JSON.stringify({ project_id: 'p', private_key: 'k' }))).toBeNull();
    expect(parseFcmServiceAccount(JSON.stringify({ project_id: 'p', private_key: 'k', client_email: '' }))).toBeNull();
    expect(parseFcmServiceAccount(JSON.stringify({ project_id: 'p', private_key: 123, client_email: 'e' }))).toBeNull();
  });
});

describe('FcmPushProvider', () => {
  it('sends via the messaging client with token, title/body and stringified data', async () => {
    const { client, calls } = stubMessaging();
    const p = new FcmPushProvider(client);
    expect(p.isConfigured()).toBe(true);
    const res = await p.send(baseMsg());
    expect(res).toEqual({ providerMessageId: 'mock-message-id-1' });
    expect(calls).toHaveLength(1);
    const sent = calls[0] as Record<string, unknown>;
    expect(sent.token).toBe('raw-fcm-token-abc');
    expect(sent.notification).toEqual({ title: 'Hello', body: 'test body' });
    // FCM data values must be strings: numbers are JSON-stringified.
    expect(sent.data).toEqual({ conversation_id: 'c-1', unread: '3' });
  });

  it('refuses without a raw token (400 PUSH_TOKEN_REQUIRED) — the hash alone cannot send', async () => {
    const { client, calls } = stubMessaging();
    const p = new FcmPushProvider(client);
    const msg = baseMsg({ pushToken: undefined });
    await expect(p.send(msg)).rejects.toMatchObject({
      status: 400,
      response: expect.objectContaining({ code: 'PUSH_TOKEN_REQUIRED' }),
    });
    expect(calls).toHaveLength(0); // nothing was attempted
  });

  it('maps an invalid/unknown token to 400 PUSH_TOKEN_INVALID without leaking internals', async () => {
    const { client } = stubMessaging(async () => {
      const err = new Error('INTERNAL: request error — secret-detail') as Error & { code: string };
      err.code = 'messaging/invalid-registration-token';
      throw err;
    });
    const p = new FcmPushProvider(client);
    let caught: unknown;
    try {
      await p.send(baseMsg());
    } catch (e) {
      caught = e;
    }
    expect(caught).toMatchObject({ status: 400 });
    expect(JSON.stringify(caught)).toContain('PUSH_TOKEN_INVALID');
    expect(JSON.stringify(caught)).not.toContain('secret-detail');
    expect(JSON.stringify(caught)).not.toContain('messaging/invalid-registration-token');
  });

  it('maps provider outages to 503 PUSH_DELIVERY_FAILED', async () => {
    const { client } = stubMessaging(async () => {
      const err = new Error('boom') as Error & { code: string };
      err.code = 'messaging/server-unavailable';
      throw err;
    });
    const p = new FcmPushProvider(client);
    await expect(p.send(baseMsg())).rejects.toMatchObject({
      status: 503,
      response: expect.objectContaining({ code: 'PUSH_DELIVERY_FAILED' }),
    });
  });

  it('maps rate limiting to 429 PUSH_RATE_LIMITED', async () => {
    const { client } = stubMessaging(async () => {
      const err = new Error('slow down') as Error & { code: string };
      err.code = 'messaging/message-rate-exceeded';
      throw err;
    });
    const p = new FcmPushProvider(client);
    await expect(p.send(baseMsg())).rejects.toMatchObject({ status: 429 });
  });
});

describe('mapFcmError', () => {
  it('maps unknown errors to 502 PUSH_DELIVERY_FAILED without internals', () => {
    const err = mapFcmError(new Error('some provider internal text'));
    expect(err).toMatchObject({ status: 502 });
    expect(JSON.stringify(err)).toContain('PUSH_DELIVERY_FAILED');
    expect(JSON.stringify(err)).not.toContain('some provider internal text');
  });

  it('maps a bad argument to 400 PUSH_MESSAGE_INVALID', () => {
    const err = mapFcmError(Object.assign(new Error('x'), { code: 'messaging/invalid-argument' }));
    expect(err).toMatchObject({ status: 400 });
    expect(JSON.stringify(err)).toContain('PUSH_MESSAGE_INVALID');
  });
});
