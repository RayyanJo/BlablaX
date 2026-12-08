import { Test } from '@nestjs/testing';
import { ConfigModule } from '@nestjs/config';
import configuration from '../config/configuration';
import { MediaService, mimeToMediaType } from './media.service';
import { MEDIA_REPOSITORY } from '../database/repositories';
import { InMemoryMediaRepository } from '../database/in-memory-repositories';
describe('MediaService', () => {
  it('rejects disallowed types and oversize files before any S3 call', async () => {
    const m = await Test.createTestingModule({ imports: [ConfigModule.forRoot({ load: [configuration] })], providers: [MediaService, { provide: MEDIA_REPOSITORY, useValue: new InMemoryMediaRepository() }] }).compile();
    const s = m.get(MediaService);
    expect(() => s.validate('application/x-msdownload', 100)).toThrow();
    expect(() => s.validate('image/png', 200 * 1024 * 1024)).toThrow();
    expect(() => s.validate('image/png', 1024)).not.toThrow();
    // .m4a voice notes upload as audio/mp4 (Round 1): allowed, and
    // still typed as audio by mimeToMediaType.
    expect(() => s.validate('audio/mp4', 1024)).not.toThrow();
    expect(mimeToMediaType('audio/mp4')).toBe('audio');
  });
});
