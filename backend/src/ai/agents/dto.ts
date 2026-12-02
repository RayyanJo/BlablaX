import { IsArray, IsBoolean, IsEnum, IsOptional, IsString, MaxLength, MinLength } from 'class-validator';
import { AgentKind } from './agent.entity';

export class CreateAgentDto {
  @IsString() @MinLength(1) @MaxLength(100) name!: string;
  @IsString() @MinLength(1) @MaxLength(100) displayName!: string;
  @IsString() @MaxLength(1000) description!: string;
  @IsOptional() @IsEnum(['personal_assistant', 'research', 'writing', 'translation', 'coding', 'scheduling', 'customer_support', 'custom']) kind?: AgentKind;
  @IsString() @MinLength(1) systemInstructions!: string;
  @IsString() @MinLength(1) modelId!: string;
  @IsOptional() @IsString() avatarUrl?: string | null;
  @IsOptional() @IsArray() @IsString({ each: true }) allowedTools?: string[];
  @IsOptional() @IsArray() @IsString({ each: true }) allowedConversationIds?: string[];
  @IsOptional() @IsBoolean() canCollaborateWithAgents?: boolean;
  @IsOptional() @IsArray() @IsString({ each: true }) collaboratorAgentIds?: string[];
}

export class UpdateAgentDto {
  @IsOptional() @IsString() @MinLength(1) @MaxLength(100) displayName?: string;
  @IsOptional() @IsString() @MaxLength(1000) description?: string;
  @IsOptional() @IsString() avatarUrl?: string | null;
  @IsOptional() @IsString() @MinLength(1) systemInstructions?: string;
  @IsOptional() @IsString() @MinLength(1) modelId?: string;
  @IsOptional() @IsArray() @IsString({ each: true }) allowedTools?: string[];
  @IsOptional() @IsArray() @IsString({ each: true }) allowedConversationIds?: string[];
  @IsOptional() @IsBoolean() canCollaborateWithAgents?: boolean;
  @IsOptional() @IsArray() @IsString({ each: true }) collaboratorAgentIds?: string[];
  @IsOptional() @IsBoolean() enabled?: boolean;
}

export class RunAgentDto {
  @IsString() @MinLength(1) conversationId!: string;
  @IsString() @MinLength(1) @MaxLength(10000) userMessage!: string;
  @IsOptional() @IsBoolean() isE2eeConversation?: boolean;
  @IsOptional() @IsBoolean() aiAccessAuthorized?: boolean;
  @IsOptional() @IsArray() untrustedContext?: Array<{ source: string; content: string }>;
}
