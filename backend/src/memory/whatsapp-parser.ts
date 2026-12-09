/**
 * BlablaX — WhatsApp plain-text export parser (conversation memory, plan item 62).
 *
 * Parses a WhatsApp `_chat.txt` export into { senderName, content, createdAt }
 * rows. The importer stores them owner-private (see MemoryService) — only
 * the importing user can ever read them.
 *
 * SUPPORTED FORMATS (documented contract — the mobile client shows this
 * list in the import screen):
 *
 *   1. Android, bracketed, 24-hour (the most common Android export):
 *        [12/09/2026, 10:00] أحمد: مرحبا بالجميع
 *        [12/09/2026, 10:00:05] أحمد: مع ثوانٍ أيضاً
 *   2. Android, bracketed, 12-hour:
 *        [12/09/2026, 10:00 AM] Ahmad: hello
 *        [12/09/2026, 10:00 pm] Ahmad: hello
 *   3. No brackets, dash separator (Android / iOS style):
 *        12/09/2026, 10:00 - أحمد: مرحبا
 *        12/09/2026, 10:00 PM - Ahmad: hello
 *   4. Date separators `/` or `.` (and `-` inside brackets only);
 *      two-digit years (`12/09/26`) are read as 20xx.
 *   5. Multi-line messages: a line that does not start a new message is
 *      appended to the previous message (WhatsApp wraps long messages).
 *   6. Known system lines (no `Name: ` prefix — e.g. "Messages are
 *      end-to-end encrypted", "You created group ...") are SKIPPED,
 *      never stored. Any other line that does not start a new message
 *      is a continuation of the previous message (WhatsApp wraps long
 *      messages).
 *   7. `<Media omitted>` / `<This message was deleted>` placeholders are
 *      kept verbatim as the message content.
 *
 * DATE ORDER: day-first (DD/MM/YYYY) is the default — it is what Android
 * exports in most locales. When the first number is > 12 it must be the
 * day; when the second number is > 12 it must be the month (MM/DD). When
 * both are ≤ 12 the date is read day-first and documented as such.
 *
 * Anything with zero parseable messages throws WhatsAppParseError and
 * the controller turns it into a 400 with a clear message — an
 * unparseable file is never stored as an empty import.
 */

export class WhatsAppParseError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'WhatsAppParseError';
  }
}

export interface ParsedWhatsAppMessage {
  senderName: string;
  content: string;
  createdAt: Date;
}

export interface ParsedWhatsAppExport {
  messages: ParsedWhatsAppMessage[];
  /** Sender names in order of first appearance. */
  participants: string[];
}

/** Human-readable list of the formats above, for the import screen / API docs. */
export const SUPPORTED_WHATSAPP_FORMATS: string[] = [
  '[DD/MM/YYYY, HH:MM] Name: message (Android, 24-hour)',
  '[DD/MM/YYYY, H:MM AM/PM] Name: message (Android, 12-hour)',
  'DD/MM/YYYY, HH:MM - Name: message (no brackets)',
  'DD/MM/YYYY, H:MM AM/PM - Name: message (no brackets, 12-hour)',
  'Two-digit years (DD/MM/YY) and date separators / or . are accepted; multi-line messages are joined; system lines are skipped.',
];

/** Strip BOM / directional marks WhatsApp sometimes prefixes lines with. */
const INVISIBLE_PREFIX = /^[\uFEFF\u200E\u200F\u202A-\u202E]+/;

const BRACKET_RE =
  /^\[(\d{1,2})[\/.\-](\d{1,2})[\/.\-](\d{2,4}),\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm])?\]\s+(.*)$/;
const DASH_RE =
  /^(\d{1,2})[\/.](\d{1,2})[\/.](\d{2,4}),\s+(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp][Mm])?\s+-\s+(.*)$/;
/** The `Name: content` split inside a message line. */
const SENDER_RE = /^(.*?): (.*)$/s;

function parseDateParts(
  first: string,
  secondPart: string,
  yearRaw: string,
  hourRaw: string,
  minuteRaw: string,
  secondRaw: string | undefined,
  ampm: string | undefined,
): Date | undefined {
  const a = Number(first);
  const b = Number(secondPart);
  let day: number;
  let month: number;
  if (a > 12 && b <= 12) {
    day = a;
    month = b;
  } else if (b > 12 && a <= 12) {
    month = a;
    day = b;
  } else if (a <= 12 && b <= 12) {
    // Ambiguous — day-first by documented convention.
    day = a;
    month = b;
  } else {
    return undefined;
  }
  let year = Number(yearRaw);
  if (yearRaw.length === 2) year += 2000;
  let hour = Number(hourRaw);
  const minute = Number(minuteRaw);
  const second = secondRaw ? Number(secondRaw) : 0;
  if (ampm) {
    if (hour < 1 || hour > 12) return undefined;
    const pm = ampm.toLowerCase() === 'pm';
    if (pm && hour !== 12) hour += 12;
    if (!pm && hour === 12) hour = 0;
  } else if (hour > 23) {
    return undefined;
  }
  if (month < 1 || month > 12 || day < 1 || day > 31 || minute > 59 || second > 59) return undefined;
  const d = new Date(Date.UTC(year, month - 1, day, hour, minute, second));
  // Reject impossible dates (e.g. 31 Feb rolls over in the Date constructor).
  if (d.getUTCFullYear() !== year || d.getUTCMonth() !== month - 1 || d.getUTCDate() !== day) return undefined;
  return d;
}

/** Parse one line as a message start; undefined when it is not one. */
function parseMessageStart(line: string): { createdAt: Date; senderName: string; content: string } | undefined {
  const clean = line.replace(INVISIBLE_PREFIX, '');
  const m = BRACKET_RE.exec(clean) ?? DASH_RE.exec(clean);
  if (!m) return undefined;
  const createdAt = parseDateParts(m[1], m[2], m[3], m[4], m[5], m[6], m[7]);
  if (!createdAt) return undefined;
  const rest = m[8];
  const sender = SENDER_RE.exec(rest);
  if (!sender) return undefined; // System line (no "Name: ") — skipped by the caller.
  const senderName = sender[1].trim();
  if (!senderName) return undefined;
  return { createdAt, senderName, content: sender[2] };
}

/** Well-known WhatsApp system notices — skipped, never stored as content. */
const SYSTEM_LINE_RE =
  /^(messages (and calls )?are end-to-end encrypted|you created group|.* created (this )?group|.* changed the (subject|group (description|icon|settings))|.* (added|removed|left|joined)|you (added|removed)|.* changed (their|his|her) phone number|.* pinned a message|this message was deleted by .*|messages you send to this chat.*)/i;

/**
 * Parse a whole WhatsApp export. Throws WhatsAppParseError when no
 * message could be parsed (empty file, wrong format, binary file).
 */
export function parseWhatsAppExport(text: string): ParsedWhatsAppExport {
  if (!text || !text.trim()) {
    throw new WhatsAppParseError(
      'The file is empty or could not be read as text. Export a WhatsApp chat as a .txt file (Chat > More > Export chat > Without media) and try again.',
    );
  }
  const messages: ParsedWhatsAppMessage[] = [];
  const participants: string[] = [];
  for (const rawLine of text.split(/\r\n|\r|\n/)) {
    const line = rawLine.replace(INVISIBLE_PREFIX, '');
    if (!line.trim()) continue;
    const start = parseMessageStart(line);
    if (start) {
      messages.push({ senderName: start.senderName, content: start.content, createdAt: start.createdAt });
      if (!participants.includes(start.senderName)) participants.push(start.senderName);
    } else if (SYSTEM_LINE_RE.test(line.trim())) {
      // Known system notice — skipped, never stored.
      continue;
    } else if (messages.length > 0) {
      // Continuation of the previous message (multi-line message).
      const last = messages[messages.length - 1];
      last.content += `\n${line}`;
    }
    // Lines before the first message (headers, system notices) are ignored.
  }
  if (messages.length === 0) {
    throw new WhatsAppParseError(
      'No WhatsApp messages could be read from this file. Supported formats: "[DD/MM/YYYY, HH:MM] Name: message" or "DD/MM/YYYY, HH:MM - Name: message" (12-hour AM/PM also works). Make sure you exported the chat as a text (.txt) file.',
    );
  }
  return { messages, participants };
}

/** Derive a readable import title from the uploaded file name. */
export function titleFromFileName(fileName: string): string {
  let base = fileName.replace(/\.[^.]+$/, '').replace(/[_-]+/g, ' ').trim();
  base = base.replace(/^whatsapp chat with\s+/i, '');
  return base || 'WhatsApp import';
}
