import { IsArray, IsBoolean, IsEnum, IsNumber, IsOptional, IsString, IsUUID, MinLength } from 'class-validator';
export enum ConversationType { DM = 'dm', GROUP = 'group', CHANNEL = 'channel' }
export class CreateConversationDto { @IsEnum(ConversationType) type!: ConversationType; @IsOptional() @IsString() @MinLength(1) title?: string; @IsArray() @IsString({ each: true }) participantIds!: string[]; }
/** POST /conversations/dm — the other user, by their BlablaX user id (a UUID). Self-DMs are rejected by the service (400). */
export class CreateDmDto { @IsUUID() userId!: string; }
/** POST /conversations/:id/avatar — set the group picture from a ready media asset the caller owns (owner/admin only). */
export class SetConversationAvatarDto { @IsString() mediaId!: string; }
export class AddParticipantDto { @IsString() userId!: string; @IsOptional() @IsString() role?: string; }
/** PATCH /conversations/:id/participants/:userId/role — new role ('member' | 'admin'; 'owner' is not grantable, the service 400s it). */
export class SetParticipantRoleDto { @IsString() role!: string; }
/** PATCH /conversations/:id/disappearing — seconds null = off, else 86400 / 604800 / 7776000 (validated in the service). */
export class SetDisappearingDto { @IsOptional() @IsNumber() seconds?: number | null; }
/** PATCH /conversations/:id/archive — archive (true) or unarchive (false) for the caller only. */
export class SetArchivedDto { @IsBoolean() archived!: boolean; }
/** PATCH /conversations/:id/mute — mute (true) or unmute (false) for the caller only. */
export class SetMutedDto { @IsBoolean() muted!: boolean; }
