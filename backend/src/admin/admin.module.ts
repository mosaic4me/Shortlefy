import { Module } from '@nestjs/common';
import { AdminController } from './admin.controller';
import { PaystackService } from '../payments/paystack.service';

@Module({ controllers: [AdminController], providers: [PaystackService] })
export class AdminModule {}
