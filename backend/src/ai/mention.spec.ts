/**
 * @AI mention parsing (AI round, part 1): pure, no I/O.
 *
 * A text message triggers an AI reply when it contains "@AI" (or
 * starts with "/ai"). The model is chosen with a short alias or a
 * full free-tier model id after the mention — "@AI gpt-oss ..." or
 * "@AI:openai/gpt-oss-120b ..." — and defaults to the gateway's
 * free-tier chain (Arabic-heavy → qwen first) when omitted.
 */
import {
  MENTION_ALLOWED_MODELS,
  parseAiMention,
  resolveMentionModel,
} from './mention';

describe('parseAiMention', () => {
  it('triggers on @AI with the text after it as the prompt', () => {
    expect(parseAiMention('@AI ما هو الذكاء؟')).toEqual({ prompt: 'ما هو الذكاء؟' });
    expect(parseAiMention('hey @AI what is this?')).toEqual({ prompt: 'what is this?' });
    expect(parseAiMention('what is this @AI')).toEqual({ prompt: 'what is this' });
  });

  it('triggers on a leading /ai command', () => {
    expect(parseAiMention('/ai لخص المحادثة')).toEqual({ prompt: 'لخص المحادثة' });
    expect(parseAiMention('/AI hello')).toEqual({ prompt: 'hello' });
  });

  it('does not trigger without a mention', () => {
    expect(parseAiMention('hello there')).toBeNull();
    expect(parseAiMention('email me at a@ai.com')).toBeNull();
    expect(parseAiMention('@AI')).toBeNull(); // mention with no prompt
    expect(parseAiMention('/ai')).toBeNull();
    expect(parseAiMention('')).toBeNull();
  });

  it('resolves a short model alias after the mention', () => {
    expect(parseAiMention('@AI gpt-oss explain this')).toEqual({
      prompt: 'explain this',
      requestedModel: 'openai/gpt-oss-120b',
    });
    expect(parseAiMention('@AI qwen اشرح لي')).toEqual({
      prompt: 'اشرح لي',
      requestedModel: 'qwen/qwen3.8-27b',
    });
  });

  it('resolves a full model id after a colon', () => {
    expect(parseAiMention('@AI:openai/gpt-oss-120b hello')).toEqual({
      prompt: 'hello',
      requestedModel: 'openai/gpt-oss-120b',
    });
    expect(parseAiMention('@AI:qwen/qwen3.8-27b مرحبا')).toEqual({
      prompt: 'مرحبا',
      requestedModel: 'qwen/qwen3.8-27b',
    });
  });

  it('keeps an unknown first word as part of the prompt (no model guess)', () => {
    // "hello" is not a model alias, so the whole rest is the prompt —
    // never silently serve a model the user did not ask for.
    expect(parseAiMention('@AI hello world')).toEqual({ prompt: 'hello world' });
    // A hyphenated plain word with no digit is still a prompt word.
    expect(parseAiMention('@AI state-of-the-art design')).toEqual({ prompt: 'state-of-the-art design' });
  });

  it('keeps an unknown model token for the service to refuse honestly', () => {
    // A token that LOOKS like a model id (contains "/") but is not in
    // the free tier is surfaced, not swallowed into the prompt.
    expect(parseAiMention('@AI gpt-4o hello')).toEqual({
      prompt: 'hello',
      requestedModel: 'gpt-4o',
    });
    expect(parseAiMention('@AI openai/gpt-4o hello')).toEqual({
      prompt: 'hello',
      requestedModel: 'openai/gpt-4o',
    });
  });

  it('is case-insensitive for the mention itself', () => {
    expect(parseAiMention('@ai hello')).toEqual({ prompt: 'hello' });
    expect(parseAiMention('@Ai GPT-OSS hello')).toEqual({
      prompt: 'hello',
      requestedModel: 'openai/gpt-oss-120b',
    });
  });
});

describe('resolveMentionModel', () => {
  it('maps aliases and full ids to canonical free-tier models', () => {
    expect(resolveMentionModel('qwen')).toBe('qwen/qwen3.8-27b');
    expect(resolveMentionModel('gpt-oss')).toBe('openai/gpt-oss-120b');
    expect(resolveMentionModel('openai/gpt-oss-120b')).toBe('openai/gpt-oss-120b');
    expect(resolveMentionModel('gemini')).toBe('gemini-2.5-flash');
    expect(resolveMentionModel('openrouter')).toBe('openrouter/free');
  });

  it('returns undefined for anything outside the free tier', () => {
    expect(resolveMentionModel('gpt-4o')).toBeUndefined();
    expect(resolveMentionModel('claude-sonnet-4-5')).toBeUndefined();
    expect(resolveMentionModel('')).toBeUndefined();
  });

  it('the allow-list is exactly the free-tier chain models', () => {
    expect([...MENTION_ALLOWED_MODELS].sort()).toEqual(
      [
        'qwen/qwen3.8-27b',
        'openai/gpt-oss-120b',
        'gemini-2.5-flash',
        'openrouter/free',
      ].sort(),
    );
  });
});
