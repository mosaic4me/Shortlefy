import { Module } from '@nestjs/common';
import { AccountController, DeletionAdminController } from './account.controller';
import { StorageService } from '../storage/storage.service';

@Module({ controllers: [AccountController, DeletionAdminController], providers: [StorageService] })
export class AccountModule {}
