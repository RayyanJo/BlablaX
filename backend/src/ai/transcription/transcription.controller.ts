/**
 * BlablaX — transcription HTTP controller.
 *
 *   POST /ai/transcribe          — multipart audio upload → transcript
 *   GET  /ai/transcribe/locales  — the dialect/language registry
 *
 * Authenticated by the same AiAuthGuard + AiRateLimitGuard as the rest of
 * the AI gateway. Audio is forwarded to Groq Whisper (see
 * TranscriptionService); it is not stored by this backend.
 */
import {
  Body,
  Controller,
  Get,
  HttpException,
  HttpStatus,
  Post,
  Req,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import type { Request } from 'express';
import {
  TRANSCRIBE_MAX_AUDIO_BYTES,
  TranscriptionDailyCapExceededError,
  TranscriptionService,
  type TranscriptOutputStyle,
} from './transcription.service';
import { TRANSCRIPTION_LOCALES } from './transcription-locales';
import { ProviderKeyMissingError } from '../providers/provider.interface';
import { AiAuthGuard } from '../ai-auth.guard';
import { AiRateLimitGuard } from '../../common/security/rate-limit.guard';

interface AuthenticatedRequest extends Request {
  user: { id: string; plan?: string };
}

/**
 * Minimal shape of the uploaded file this controller uses. Typed
 * structurally on purpose: `@types/multer` is not a dependency, and
 * the controller only needs buffer / originalname / mimetype.
 */
interface UploadedAudioFile {
  buffer: Buffer;
  originalname: string;
  mimetype: string;
  size: number;
}

@Controller('ai')
@UseGuards(AiAuthGuard, AiRateLimitGuard)
export class TranscriptionController {
  constructor(private readonly transcription: TranscriptionService) {}

  @Get('transcribe/locales')
  locales() {
    return { locales: TRANSCRIPTION_LOCALES };
  }

  @Post('transcribe')
  @UseInterceptors(
    FileInterceptor('audio', { limits: { fileSize: TRANSCRIBE_MAX_AUDIO_BYTES } }),
  )
  async transcribe(
    @UploadedFile() file: UploadedAudioFile | undefined,
    @Body() body: { language?: string; outputStyle?: string },
    @Req() req: AuthenticatedRequest,
  ) {
    try {
      if (!file) throw new Error('No audio file uploaded (field name: "audio").');
      const outputStyle: TranscriptOutputStyle =
        body.outputStyle === 'msa' ? 'msa' : 'verbatim';
      return await this.transcription.transcribe({
        userId: req.user.id,
        plan: req.user.plan,
        audio: file.buffer,
        filename: file.originalname,
        mimeType: file.mimetype,
        languageId: body.language,
        outputStyle,
      });
    } catch (err) {
      throw this.mapError(err);
    }
  }

  private mapError(err: unknown): HttpException {
    if (err instanceof TranscriptionDailyCapExceededError) {
      return new HttpException(err.message, HttpStatus.TOO_MANY_REQUESTS);
    }
    if (err instanceof ProviderKeyMissingError) {
      return new HttpException(err.message, HttpStatus.BAD_GATEWAY);
    }
    if (err instanceof Error && 'status' in err && typeof (err as { status: number }).status === 'number') {
      const status = (err as { status: number }).status;
      if (status === 401 || status === 403) {
        return new HttpException('AI provider authentication failed. Contact an administrator.', HttpStatus.BAD_GATEWAY);
      }
      if (status === 429) return new HttpException((err as Error).message, HttpStatus.TOO_MANY_REQUESTS);
      return new HttpException((err as Error).message, HttpStatus.BAD_GATEWAY);
    }
    if (err instanceof Error) return new HttpException(err.message, HttpStatus.BAD_REQUEST);
    return new HttpException('Transcription failed.', HttpStatus.BAD_GATEWAY);
  }
}
