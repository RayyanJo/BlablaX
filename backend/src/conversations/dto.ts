import { IsArray, IsBoolean, IsEnum, IsNumber, IsOptional, IsString, MinLength } from 'class-validator';
export enum ConversationType { DM = 'dm', GROUP = 'group', CHANNEL = 'channel' }
export class CreateConversationDto { @IsEnum(ConversationType) type!: ConversationType; @IsOptional() @IsString() @MinLength(1) title?: string; @IsArray() @IsString({ each: true }) participantIds!: string[]; }
export class AddParticipantDto { @IsString() userId!: string; @IsOptional() @IsString() role?: string; }
/** PATCH /conversations/:id/disappearing — seconds null = off, else 86400 / 604800 / 7776000 (validated in the service). */
export class SetDisappearingDto { @IsOptional() @IsNumber() seconds?: number | null; }
/** PATCH /conversations/:id/archive — archive (true) or unarchive (false) for the caller only. */
export class SetArchivedDto { @IsBoolean() archived!: boolean; }
