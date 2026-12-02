import { Body, Controller, Delete, ForbiddenException, Get, Param, Post, UseGuards } from '@nestjs/common';
import { IsInt, IsObject, IsString, Min } from 'class-validator';
import { E2eeService } from './e2ee.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

export class PublishKeyBundleDto {
  @IsString() deviceId!: string;
  @IsInt() @Min(0) registrationId!: number;
  @IsString() identityKey!: string;
  @IsString() signedPreKey!: string;
  @IsInt() @Min(0) signedPreKeyId!: number;
  @IsString() signedPreKeySignature!: string;
  @IsObject() oneTimePreKeys!: Record<string, string>;
}

/**
 * E2EE key distribution (Phase 9–10, public material ONLY).
 *   POST   /e2ee/keys                  publish own bundle (owner only)
 *   GET    /e2ee/keys/:userId          list a user's devices (public bundles)
 *   GET    /e2ee/keys/:userId/:deviceId fetch one bundle
 *   POST   /e2ee/keys/:userId/:deviceId/consume  consume one one-time prekey
 *   DELETE /e2ee/keys/:userId/:deviceId revoke a device (owner only)
 * No endpoint accepts, returns, or logs private keys or plaintext.
 * Messages themselves are NEVER sent to this module — encryption is
 * client-side with libsignal (see E2EE_DESIGN.md).
 */
@Controller('e2ee/keys')
@UseGuards(JwtAuthGuard)
export class E2eeController {
  constructor(private readonly e2ee: E2eeService) {}

  @Post()
  publish(@CurrentUser('sub') userId: string, @Body() dto: PublishKeyBundleDto) {
    return this.e2ee.publish({ userId, ...dto });
  }

  @Get(':userId')
  listDevices(@Param('userId') userId: string) {
    return this.e2ee.listDevices(userId);
  }

  @Get(':userId/:deviceId')
  getBundle(@Param('userId') userId: string, @Param('deviceId') deviceId: string) {
    return this.e2ee.getBundle(userId, deviceId);
  }

  @Post(':userId/:deviceId/consume')
  consume(@Param('userId') userId: string, @Param('deviceId') deviceId: string) {
    return this.e2ee.consumeOneTimePreKey(userId, deviceId);
  }

  @Delete(':userId/:deviceId')
  async revoke(
    @CurrentUser('sub') callerId: string,
    @Param('userId') userId: string,
    @Param('deviceId') deviceId: string,
  ) {
    if (callerId !== userId) throw new ForbiddenException('Only the owner can revoke a device');
    return { revoked: await this.e2ee.revokeDevice(userId, deviceId) };
  }
}
