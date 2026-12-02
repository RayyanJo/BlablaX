import { IsEnum, IsOptional, IsString, MaxLength } from 'class-validator';
export enum MessageType { TEXT = 'text', IMAGE = 'image', FILE = 'file', VOICE = 'voice', SYSTEM = 'system' }
export class SendMessageDto { @IsEnum(MessageType) type!: MessageType; @IsOptional() @IsString() @MaxLength(10000) content?: string; @IsOptional() @IsString() mediaId?: string; @IsOptional() @IsString() replyToId?: string; }
export class EditMessageDto { @IsString() @MaxLength(10000) content!: string; }
