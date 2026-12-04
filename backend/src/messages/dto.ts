import { IsEnum, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';
export enum MessageType { TEXT = 'text', IMAGE = 'image', VIDEO = 'video', FILE = 'file', VOICE = 'voice', SYSTEM = 'system', DOLPHIN = 'dolphin' }
export class SendMessageDto { @IsEnum(MessageType) type!: MessageType; @IsOptional() @IsString() @MaxLength(10000) content?: string; @IsOptional() @IsString() mediaId?: string; @IsOptional() @IsString() replyToId?: string; }
export class EditMessageDto { @IsString() @MaxLength(10000) content!: string; }
/** POST /conversations/:conversationId/messages/:messageId/reactions */
export class ToggleReactionDto { @IsString() @MinLength(1) @MaxLength(16) emoji!: string; }
