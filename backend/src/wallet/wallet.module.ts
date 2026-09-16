import { Module } from '@nestjs/common';
import { WalletController } from './wallet.controller';
import { PaystackService } from '../payments/paystack.service';
import { MonnifyService } from '../payments/monnify.service';

@Module({ controllers: [WalletController], providers: [PaystackService, MonnifyService] })
export class WalletModule {}
