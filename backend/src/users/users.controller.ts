import { Body, Controller, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { UsersService } from './users.service';
import { BlockDto, UpdatePrivacyDto, UpdateProfileDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';
@Controller('users')
@UseGuards(JwtAuthGuard)
export class UsersController {
  constructor(private readonly users: UsersService) {}
  @Get('me') async me(@CurrentUser('sub') id: string) { const u = await this.users.findById(id); return u ? this.users.publicView(u) : { error: 'not found' }; }
  @Patch('me') async updateMe(@CurrentUser('sub') id: string, @Body() dto: UpdateProfileDto) { return this.users.publicView(await this.users.updateProfile(id, dto)); }
  @Patch('me/privacy') async privacy(@CurrentUser('sub') id: string, @Body() dto: UpdatePrivacyDto) { return this.users.updatePrivacy(id, dto); }
  @Get(':id') async get(@Param('id') id: string) { const u = await this.users.findById(id); return u ? this.users.publicView(u) : { error: 'not found' }; }
  @Post('block') block(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.block(id, dto.targetUserId, dto.reason); }
  @Post('report') report(@CurrentUser('sub') id: string, @Body() dto: BlockDto) { return this.users.report(id, dto.targetUserId, dto.reason || 'reported'); }
}
