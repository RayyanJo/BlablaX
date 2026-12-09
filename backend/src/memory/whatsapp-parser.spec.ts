import { parseWhatsAppExport, titleFromFileName, WhatsAppParseError } from './whatsapp-parser';

describe('WhatsApp export parser', () => {
  it('parses the Android bracketed 24-hour format', () => {
    const { messages, participants } = parseWhatsAppExport(
      '[12/09/2026, 10:00] أحمد: مرحبا بالجميع\n[12/09/2026, 10:05] سارة: أهلا أحمد\n',
    );
    expect(messages).toHaveLength(2);
    expect(messages[0]).toEqual({
      senderName: 'أحمد',
      content: 'مرحبا بالجميع',
      createdAt: new Date(Date.UTC(2026, 8, 12, 10, 0)),
    });
    expect(messages[1].senderName).toBe('سارة');
    expect(participants).toEqual(['أحمد', 'سارة']);
  });

  it('parses the no-bracket dash format, 12-hour AM/PM, and seconds', () => {
    const { messages } = parseWhatsAppExport(
      '12/09/2026, 10:00 PM - Ahmad: good night\n12/09/2026, 10:00:30 AM - Sara: morning\n13/09/2026, 09:15 - Ahmad: hi\n',
    );
    expect(messages).toHaveLength(3);
    expect(messages[0].createdAt).toEqual(new Date(Date.UTC(2026, 8, 12, 22, 0)));
    expect(messages[1].createdAt).toEqual(new Date(Date.UTC(2026, 8, 12, 10, 0, 30)));
    expect(messages[1].content).toBe('morning');
    expect(messages[2].createdAt).toEqual(new Date(Date.UTC(2026, 8, 13, 9, 15)));
  });

  it('parses bracketed 12-hour format and two-digit years', () => {
    const { messages } = parseWhatsAppExport('[12/09/26, 9:05 am] Ahmad: hi\n[12/09/26, 12:00 PM] Sara: noon\n[12/09/26, 12:00 AM] Sara: midnight\n');
    expect(messages).toHaveLength(3);
    expect(messages[0].createdAt).toEqual(new Date(Date.UTC(2026, 8, 12, 9, 5)));
    expect(messages[1].createdAt).toEqual(new Date(Date.UTC(2026, 8, 12, 12, 0)));
    expect(messages[2].createdAt).toEqual(new Date(Date.UTC(2026, 8, 12, 0, 0)));
  });

  it('joins multi-line messages and skips system lines', () => {
    const { messages } = parseWhatsAppExport(
      '[12/09/2026, 10:00] Ahmad: first line\nsecond line\nthird line\n[12/09/2026, 10:01] Sara: ok\n',
    );
    expect(messages).toHaveLength(2);
    expect(messages[0].content).toBe('first line\nsecond line\nthird line');
    const withSystem = parseWhatsAppExport(
      'Messages are end-to-end encrypted.\n[12/09/2026, 10:00] Ahmad: hi\nAhmad created group "Family"\n[12/09/2026, 10:01] Sara: hello\n',
    );
    expect(withSystem.messages).toHaveLength(2);
    expect(withSystem.messages.map((m) => m.content)).toEqual(['hi', 'hello']);
  });

  it('keeps media-omitted placeholders and colons inside content', () => {
    const { messages } = parseWhatsAppExport('[12/09/2026, 10:00] Ahmad: <Media omitted>\n[12/09/2026, 10:01] Sara: time is 10:30: see you\n');
    expect(messages[0].content).toBe('<Media omitted>');
    expect(messages[1].content).toBe('time is 10:30: see you');
  });

  it('reads MM/DD when the second number is > 12', () => {
    const { messages } = parseWhatsAppExport('[09/25/2026, 10:00] Ahmad: hi\n');
    expect(messages[0].createdAt).toEqual(new Date(Date.UTC(2026, 8, 25, 10, 0)));
  });

  it('rejects an unparseable file with a clear message', () => {
    expect(() => parseWhatsAppExport('hello world\njust some text\nno dates here\n')).toThrow(WhatsAppParseError);
    expect(() => parseWhatsAppExport('')).toThrow(WhatsAppParseError);
    expect(() => parseWhatsAppExport('   \n\n')).toThrow(WhatsAppParseError);
    try {
      parseWhatsAppExport('not a chat export');
      fail('should have thrown');
    } catch (err) {
      expect((err as Error).message).toMatch(/WhatsApp|format/i);
    }
  });

  it('derives a title from the file name', () => {
    expect(titleFromFileName('WhatsApp Chat with Family.txt')).toBe('Family');
    expect(titleFromFileName('_chat.txt')).toBe('chat');
    expect(titleFromFileName('my-group_chat.txt')).toBe('my group chat');
  });
});
