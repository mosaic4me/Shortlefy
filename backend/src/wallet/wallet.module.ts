import { Module } from '@nestjs/common';
import { WalletController } from './wallet.controller';
import { PaystackService } from '../payments/paystack.service';

@Module({ controllers: [WalletController], providers: [PaystackService] })
export class WalletModule {}
