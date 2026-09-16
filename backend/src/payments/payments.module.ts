import { Module } from '@nestjs/common';
import { PaymentsController } from './payments.controller';
import { PaystackService } from './paystack.service';
import { MonnifyService } from './monnify.service';

@Module({ controllers: [PaymentsController], providers: [PaystackService, MonnifyService], exports: [PaystackService, MonnifyService] })
export class PaymentsModule {}
