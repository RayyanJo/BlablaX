import { SetMetadata } from '@nestjs/common';
export type AppRole = 'user' | 'moderator' | 'admin';
export const ROLES_KEY = 'roles';
export const Roles = (...roles: AppRole[]) => SetMetadata(ROLES_KEY, roles);
