import { IsBoolean, IsOptional, IsString, MaxLength } from 'class-validator';
export class UpdateProfileDto { @IsOptional() @IsString() @MaxLength(100) displayName?: string; @IsOptional() @IsString() @MaxLength(500) bio?: string; @IsOptional() @IsString() avatarUrl?: string; }
/** POST /users/me/avatar — set the caller's avatar from a ready media asset they own. */
export class SetAvatarDto { @IsString() mediaId!: string; }
export class UpdatePrivacyDto { @IsOptional() @IsBoolean() showLastSeen?: boolean; @IsOptional() @IsBoolean() allowAiInGroups?: boolean; @IsOptional() @IsBoolean() allowMessagesFromStrangers?: boolean; }
export class BlockDto { @IsString() targetUserId!: string; @IsOptional() @IsString() reason?: string; }
