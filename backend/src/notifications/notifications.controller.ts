import { Body, Controller, Delete, Get, HttpCode, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { IsBoolean, IsEnum, IsObject, IsOptional, IsString } from 'class-validator';
import { NotificationsService, PushPlatform, PushProviderName } from './notifications.service';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

export class RegisterDeviceDto {
  @IsString() device_id!: string;
  @IsEnum(['ios', 'android']) platform!: PushPlatform;
  @IsString() push_token!: string;
  @IsEnum(['fcm', 'apns']) provider!: PushProviderName;
}

export class MarkReadDto {
  @IsOptional() notification_ids?: string[];
  @IsOptional() @IsBoolean() mark_all?: boolean;
}

export class UpdatePreferencesDto {
  @IsOptional() @IsBoolean() messages?: boolean;
  @IsOptional() @IsBoolean() calls?: boolean;
  @IsOptional() @IsBoolean() mentions?: boolean;
  @IsOptional() @IsBoolean() groups?: boolean;
  @IsOptional() @IsBoolean() channels?: boolean;
  @IsOptional() @IsBoolean() marketing?: boolean;
  @IsOptional() @IsObject() quiet_hours?: { enabled?: boolean; start?: string; end?: string; timezone?: string };
}

/**
 * Notifications (API_SPEC §17). In-app list/preferences/devices are
 * implemented; push delivery is real via FCM when
 * FCM_SERVICE_ACCOUNT_JSON is set (see fcm.provider.ts) and refuses
 * with 503 while unconfigured; APNs is still interface-only. Push
 * tokens are never echoed or logged.
 */
@Controller('notifications')
@UseGuards(JwtAuthGuard)
export class NotificationsController {
  constructor(private readonly notifications: NotificationsService) {}

  @Get()
  list(@CurrentUser('sub') userId: string, @Query('unread_only') unreadOnly?: string) {
    const data = this.notifications.list(userId, unreadOnly === 'true');
    return { data, pagination: { next_cursor: null, has_more: false } };
  }

  @Post('read')
  markRead(@CurrentUser('sub') userId: string, @Body() dto: MarkReadDto) {
    return this.notifications.markRead(userId, dto.notification_ids || [], dto.mark_all || false);
  }

  @Post('devices')
  registerDevice(@CurrentUser('sub') userId: string, @Body() dto: RegisterDeviceDto) {
    return this.notifications.registerDevice(userId, dto.device_id, dto.platform, dto.provider, dto.push_token);
  }

  @Delete('devices/:deviceId')
  @HttpCode(204)
  unregisterDevice(@CurrentUser('sub') userId: string, @Param('deviceId') deviceId: string) {
    this.notifications.unregisterDevice(userId, deviceId);
  }

  @Get('preferences')
  preferences(@CurrentUser('sub') userId: string) {
    return this.notifications.getPreferences(userId);
  }

  @Patch('preferences')
  updatePreferences(@CurrentUser('sub') userId: string, @Body() dto: UpdatePreferencesDto) {
    return this.notifications.updatePreferences(userId, dto as unknown as Partial<import('./notifications.service').NotificationPreferences>);
  }

  /**
   * Test/ops hook: attempt a real push send (503 while unconfigured).
   * Accepts an optional `push_token`: the backend stores only the
   * token hash, so a real FCM send needs the raw token supplied
   * transiently here — it is never stored or logged. A configured
   * FCM provider without a token refuses with 400 PUSH_TOKEN_REQUIRED.
   */
  @Post('send-test')
  sendTest(@CurrentUser('sub') userId: string, @Body() dto: { title: string; body: string; push_token?: string }) {
    return this.notifications.sendPush(userId, dto.title, dto.body, {}, dto.push_token);
  }
}
