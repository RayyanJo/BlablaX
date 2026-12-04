import { IsOptional, IsString, MaxLength } from 'class-validator';
import { MAX_STORY_CAPTION_LENGTH } from './stories.service';

export class CreateStoryDto {
  @IsString() mediaId!: string;
  @IsOptional() @IsString() @MaxLength(MAX_STORY_CAPTION_LENGTH) caption?: string;
}
