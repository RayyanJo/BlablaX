import { IsArray, IsEnum, IsOptional, IsString, MinLength } from 'class-validator';
export enum ConversationType { DM = 'dm', GROUP = 'group', CHANNEL = 'channel' }
export class CreateConversationDto { @IsEnum(ConversationType) type!: ConversationType; @IsOptional() @IsString() @MinLength(1) title?: string; @IsArray() @IsString({ each: true }) participantIds!: string[]; }
export class AddParticipantDto { @IsString() userId!: string; @IsOptional() @IsString() role?: string; }
