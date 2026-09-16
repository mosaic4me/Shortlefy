import { Module } from '@nestjs/common';
import { PropertiesController } from './properties.controller';
import { StorageService } from '../storage/storage.service';
import { QueuesService } from '../jobs/queues.service';

@Module({ controllers: [PropertiesController], providers: [StorageService, QueuesService] })
export class PropertiesModule {}
