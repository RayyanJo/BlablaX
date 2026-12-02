import { Module } from '@nestjs/common';
import { UsersModule } from '../users/users.module';
import { PlanService } from './plan.service';

@Module({
  imports: [UsersModule],
  providers: [PlanService],
  exports: [PlanService],
})
export class SubscriptionsModule {}
