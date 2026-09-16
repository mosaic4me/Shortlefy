import { Module } from '@nestjs/common';
import { AccountController, DeletionAdminController } from './account.controller';

@Module({ controllers: [AccountController, DeletionAdminController] })
export class AccountModule {}
