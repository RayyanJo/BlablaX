import { IsInt, IsString, Max, Min } from 'class-validator';
export class PresignDto { @IsString() filename!: string; @IsString() contentType!: string; @IsInt() @Min(1) @Max(100 * 1024 * 1024) sizeBytes!: number; }
