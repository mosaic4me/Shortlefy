import { Module } from '@nestjs/common';
import { IdentityController } from './identity.controller';
import { YouverifyProvider } from './identity.provider';

@Module({ controllers: [IdentityController], providers: [YouverifyProvider], exports: [YouverifyProvider] })
export class IdentityModule {}
