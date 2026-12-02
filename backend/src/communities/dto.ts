import { IsEnum, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';
import { MessageType } from '../messages/dto';

export class CreateCommunityDto {
  @IsString() @MinLength(1) @MaxLength(100) name!: string;
  @IsOptional() @IsString() @MaxLength(500) description?: string;
}

export class CreateChannelDto {
  @IsString() @MinLength(1) @MaxLength(100) name!: string;
  @IsOptional() @IsString() @MaxLength(200) topic?: string;
}

export class AddMemberDto {
  @IsString() userId!: string;
  @IsOptional() @IsString() role?: string;
}

export class PostChannelMessageDto {
  @IsEnum(MessageType) type!: MessageType;
  @IsOptional() @IsString() @MaxLength(10000) content?: string;
  @IsOptional() @IsString() mediaId?: string;
  @IsOptional() @IsString() replyToId?: string;
}
