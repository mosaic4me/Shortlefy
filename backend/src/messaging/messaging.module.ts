import { Module } from '@nestjs/common';
import { MessagingController } from './messaging.controller';
import { RealtimeGateway } from './realtime.gateway';

@Module({ controllers: [MessagingController], providers: [RealtimeGateway], exports: [RealtimeGateway] })
export class MessagingModule {}
