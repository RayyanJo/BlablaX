export default () => ({
  port: parseInt(process.env.PORT || '3000', 10),
  env: process.env.NODE_ENV || 'development',
  corsOrigins: (process.env.CORS_ORIGINS || 'http://localhost:3000').split(',').map((s) => s.trim()).filter(Boolean),
  databaseUrl: process.env.DATABASE_URL || '',
  // Empty when unset on purpose: an empty string means "no Redis configured"
  // (in-memory presence/offline queue). A previous default of
  // redis://localhost:6379 would have made "configured" indistinguishable
  // from "not configured" and could claim Redis where there is none.
  redisUrl: process.env.REDIS_URL || '',
  jwt: {
    accessSecret: process.env.JWT_ACCESS_SECRET || 'dev_only_change_me_access_secret_32_chars',
    refreshSecret: process.env.JWT_REFRESH_SECRET || 'dev_only_change_me_refresh_secret_32_chars',
    accessTtlSeconds: parseInt(process.env.JWT_ACCESS_TTL_SECONDS || '900', 10),
    refreshTtlSeconds: parseInt(process.env.JWT_REFRESH_TTL_SECONDS || '604800', 10),
  },
  s3: {
    endpoint: process.env.S3_ENDPOINT || 'http://localhost:9000',
    region: process.env.S3_REGION || 'us-east-1',
    bucket: process.env.S3_BUCKET || 'blablax-media',
    accessKey: process.env.S3_ACCESS_KEY || '',
    secretKey: process.env.S3_SECRET_KEY || '',
    forcePathStyle: process.env.S3_FORCE_PATH_STYLE !== 'false',
  },
  ai: {
    defaultProvider: process.env.AI_DEFAULT_PROVIDER || 'groq',
    defaultModel: process.env.AI_DEFAULT_MODEL || 'openai/gpt-oss-120b',
    openaiApiKey: process.env.OPENAI_API_KEY || '',
    anthropicApiKey: process.env.ANTHROPIC_API_KEY || '',
    // Gemini accepts GEMINI_API_KEY (primary) or GOOGLE_GEMINI_API_KEY (legacy alias).
    geminiApiKey: process.env.GEMINI_API_KEY || process.env.GOOGLE_GEMINI_API_KEY || '',
    groqApiKey: process.env.GROQ_API_KEY || '',
    openRouterApiKey: process.env.OPENROUTER_API_KEY || '',
    ollamaBaseUrl: process.env.OLLAMA_BASE_URL || 'http://localhost:11434',
  },
  // LiveKit (Phase 9–10): all empty unless the operator configures them.
  // Empty values mean "LiveKit not configured" — call-token issuance
  // refuses with 503 rather than issuing a fake token (see src/calls/).
  livekit: {
    url: process.env.LIVEKIT_URL || '',
    apiKey: process.env.LIVEKIT_API_KEY || '',
    apiSecret: process.env.LIVEKIT_API_SECRET || '',
  },
  // Push (Phase 9–10): no provider SDK is configured here. Empty values
  // mean "push not configured" — sends refuse with 503 (see
  // src/notifications/). Never put real credentials in this file.
  push: {
    fcmServiceAccountJson: process.env.FCM_SERVICE_ACCOUNT_JSON || '',
    apnsKeyId: process.env.APNS_KEY_ID || '',
    apnsTeamId: process.env.APNS_TEAM_ID || '',
    apnsKeyP8: process.env.APNS_KEY_P8 || '',
  },
  // Google sign-in ("Continue with Google"): the OAuth WEB client id from
  // Google Cloud Console. Empty = Google sign-in is not configured —
  // POST /auth/google refuses with 503 rather than accepting a token
  // whose audience it cannot check (see src/auth/auth.service.ts).
  // The Android OAuth client (package com.blablax.blablax + the release
  // keystore SHA-1) is what lets the app show the account picker; this
  // WEB client id is the token audience the backend checks.
  googleClientId: process.env.GOOGLE_CLIENT_ID || '',
  // 2FA (Phase 9–10): key that encrypts TOTP secrets at rest (AES-256-GCM).
  // Must be 64 hex chars (32 bytes). Empty = an ephemeral per-process key
  // is generated at boot: 2FA then works within one run but secrets are
  // unrecoverable after a restart. Production MUST set this from the
  // secrets manager / KMS (see SECURITY.md §7.4); never commit a value.
  twoFactorEncryptionKey: process.env.TWO_FACTOR_ENCRYPTION_KEY || '',
});
