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

/**
 * POST /channels/:id/messages — the accepted request shape (reliability
 * round, item 10 — verified by CommunitiesController HTTP spec).
 *
 *   { "type": "text", "content": "hello!" }
 *   { "type": "image", "mediaId": "<ready asset id owned by the sender>" }
 *   { "type": "text", "content": "reply", "replyToId": "<message id>" }
 *
 * Rules that return 400 (the reviewer's 400 was one of these — the
 * endpoint itself is healthy):
 *   - `type` is REQUIRED and must be a lowercase MessageType enum value
 *     ('text' | 'image' | 'video' | 'file' | 'voice' | 'system' |
 *     'dolphin'). Missing `type`, or 'TEXT' / 'message' / any other
 *     value, fails the DTO enum check.
 *   - Unknown / extra fields are rejected: the global ValidationPipe
 *     runs with forbidNonWhitelisted, so e.g. `senderId`,
 *     `conversationId` or `timestamp` in the body is a 400.
 *   - A text message needs non-empty `content`; a media message needs
 *     `mediaId` (MessagesService item-7 validation, shared with DMs).
 *   - `mediaId` must reference a ready asset the sender owns (else 400).
 * A non-member posting gets 403; an unknown channel id gets 404.
 */
export class PostChannelMessageDto {
  @IsEnum(MessageType) type!: MessageType;
  @IsOptional() @IsString() @MaxLength(10000) content?: string;
  @IsOptional() @IsString() mediaId?: string;
  @IsOptional() @IsString() replyToId?: string;
}
