import { Body, Controller, Get, NotFoundException, Param, Post, UseGuards } from '@nestjs/common';
import { MediaService } from './media.service';
import { PresignDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
@Controller('media') @UseGuards(JwtAuthGuard)
export class MediaController {
  constructor(private readonly media: MediaService) {}
  @Post('presign') presign(@CurrentUser('sub') u: string, @Body() dto: PresignDto) { return this.media.presign(dto.filename, dto.contentType, dto.sizeBytes, u); }
  /**
   * Presigned download URL (Phase 1 batch B): a fresh presigned GET
   * (~15 min) for an asset the caller may access — owner, participant
   * in a conversation containing it, own story media, or an avatar
   * reference. Any other case is the same 404 (never leak existence).
   */
  @Get(':id/url') downloadUrl(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.media.downloadUrl(id, u); }
  /**
   * Upload-complete callback (Phase 5–8). Called after the client PUTs
   * the file to the presigned URL from POST /media/presign; flips the
   * asset from `uploading` to `ready`. The asset must belong to the
   * caller (403 otherwise). See backend/README.md § Media upload flow.
   */
  @Post(':id/complete') complete(@Param('id') id: string, @CurrentUser('sub') u: string) { return this.media.completeUpload(id, u); }
  @Get(':id') async get(@Param('id') id: string, @CurrentUser('sub') u: string) {
    const asset = await this.media.findAssetById(id);
    // Same 404 whether the asset does not exist or belongs to someone
    // else — do not leak another user's asset metadata.
    if (!asset || asset.ownerId !== u) throw new NotFoundException('Media asset not found');
    return asset;
  }
  @Get() listMine(@CurrentUser('sub') u: string) { return this.media.listMyUploads(u); }
}
