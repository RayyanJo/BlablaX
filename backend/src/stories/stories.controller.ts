import { Body, Controller, Delete, Get, Param, Post, UseGuards } from '@nestjs/common';
import { StoriesService } from './stories.service';
import { CreateStoryDto } from './dto';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { CurrentUser } from '../common/decorators/current-user.decorator';

@Controller('stories')
@UseGuards(JwtAuthGuard)
export class StoriesController {
  constructor(private readonly stories: StoriesService) {}

  @Post() create(@CurrentUser('sub') u: string, @Body() dto: CreateStoryDto) {
    return this.stories.create(u, dto.mediaId, dto.caption);
  }

  // NOTE: 'feed' and 'mine' MUST be declared before ':id' — otherwise Nest
  // captures them as a story id.
  @Get('feed') feed(@CurrentUser('sub') u: string) {
    return this.stories.feed(u);
  }

  @Get('mine') mine(@CurrentUser('sub') u: string) {
    return this.stories.mine(u);
  }

  @Delete(':id') remove(@Param('id') id: string, @CurrentUser('sub') u: string) {
    return this.stories.remove(id, u);
  }
}
