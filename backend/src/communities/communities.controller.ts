import { Body, Controller, Get, Param, Post, Query, UseGuards } from '@nestjs/common';
import { CommunitiesService } from './communities.service';
import { CreateChannelDto, CreateCommunityDto, AddMemberDto, PostChannelMessageDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

@Controller('communities')
@UseGuards(JwtAuthGuard)
export class CommunitiesController {
  constructor(private readonly communities: CommunitiesService) {}

  @Post()
  create(@CurrentUser('sub') userId: string, @Body() dto: CreateCommunityDto) {
    return this.communities.createCommunity(userId, dto.name, dto.description);
  }

  @Get()
  list(@CurrentUser('sub') userId: string) {
    return this.communities.listCommunities(userId);
  }

  @Get(':id')
  get(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.communities.getCommunity(id, userId);
  }

  @Post(':id/members')
  addMember(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: AddMemberDto) {
    return this.communities.addCommunityMember(id, userId, dto.userId, dto.role === 'admin' ? 'admin' : 'member');
  }

  @Post(':id/channels')
  createChannel(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: CreateChannelDto) {
    return this.communities.createChannel(id, userId, dto.name, dto.topic);
  }

  @Get(':id/channels')
  listChannels(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.communities.listChannels(id, userId);
  }
}

@Controller('channels')
@UseGuards(JwtAuthGuard)
export class ChannelsController {
  constructor(private readonly communities: CommunitiesService) {}

  @Get(':id')
  get(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.communities.getChannel(id, userId);
  }

  @Post(':id/members')
  addMember(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: AddMemberDto) {
    return this.communities.addChannelMember(id, userId, dto.userId, dto.role === 'admin' ? 'admin' : 'member');
  }

  @Get(':id/members')
  listMembers(@Param('id') id: string, @CurrentUser('sub') userId: string) {
    return this.communities.listChannelMembers(id, userId);
  }

  @Post(':id/messages')
  post(@Param('id') id: string, @CurrentUser('sub') userId: string, @Body() dto: PostChannelMessageDto) {
    return this.communities.postToChannel(id, userId, dto.type, dto.content, dto.mediaId, dto.replyToId);
  }

  @Get(':id/messages')
  listMessages(@Param('id') id: string, @CurrentUser('sub') userId: string, @Query('limit') limit?: string) {
    return this.communities.listChannelMessages(id, userId, limit ? parseInt(limit, 10) : 50);
  }
}
