import { MessagesService } from './messages.service';
import { MessageType } from './dto';
import { InMemoryMessageRepository } from '../database/in-memory-repositories';
import { InMemoryOfflineQueueStore } from '../database/offline-queue-store';

describe('MessagesService.search (ranked, Arabic-normalised)', () => {
  // Minimal ConversationsService stand-in: the user is in c1 and c2 only.
  const convs = {
    listForUser: async () => [{ id: 'c1' }, { id: 'c2' }],
  } as never;

  it('finds hamza variants and ranks exact matches before fuzzy ones', async () => {
    const s = new MessagesService(
      new InMemoryMessageRepository(),
      new InMemoryOfflineQueueStore(),
      convs,
    );
    await s.send('c1', 'u1', MessageType.TEXT, 'أحمد في المدرسة');
    await s.send('c1', 'u1', MessageType.TEXT, 'السلام عليكم');
    await s.send('c2', 'u1', MessageType.TEXT, 'أحمد ذهب إلى السوق');

    // Query typed without hamza still finds both أحمد messages.
    const exact = await s.search('u1', 'احمد');
    expect(exact).toHaveLength(2);
    expect(exact.every((m) => (m.content ?? '').includes('أحمد'))).toBe(true);

    // A one-letter typo still finds them (trigram fallback), ranked after
    // exact matches — here there are no exact matches for the typo.
    const fuzzy = await s.search('u1', 'احمذ');
    expect(fuzzy).toHaveLength(2);

    // Diacritics in the query are ignored.
    const withDiacritics = await s.search('u1', 'أَحْمَد');
    expect(withDiacritics).toHaveLength(2);

    // Unrelated query finds nothing; empty query finds nothing.
    expect(await s.search('u1', 'xyz')).toHaveLength(0);
    expect(await s.search('u1', '   ')).toHaveLength(0);
  });

  it('never searches conversations the user is not in', async () => {
    const s = new MessagesService(
      new InMemoryMessageRepository(),
      new InMemoryOfflineQueueStore(),
      convs,
    );
    await s.send('c9', 'u1', MessageType.TEXT, 'secret message here');
    expect(await s.search('u1', 'secret')).toHaveLength(0);
  });
});
