import 'reflect-metadata';
import * as dotenv from 'dotenv';
dotenv.config();
import { NestFactory } from '@nestjs/core';
import { FastifyAdapter, NestFastifyApplication } from '@nestjs/platform-fastify';
import { ValidationPipe } from '@nestjs/common';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { AppModule } from './app.module';

async function bootstrap() {
  const app = await NestFactory.create<NestFastifyApplication>(AppModule, new FastifyAdapter({ logger: true }));
  await (app as any).register(require('@fastify/helmet'));
  // Raw body buffer for webhook signature verification (JSON re-serialization
  // would break HMAC checks — a real signature-bypass risk, fixed here).
  await (app as any).register(require('fastify-raw-body'), { field: 'rawBody', global: true, runFirst: true });
  // Multipart uploads (property media): 100MB cap, enforced per-type inside the handler.
  await (app as any).register(require('@fastify/multipart'), { limits: { fileSize: 100 * 1024 * 1024 } });
  const docs = SwaggerModule.createDocument(app, new DocumentBuilder().setTitle('Shortlefy API').setVersion('1.0').addBearerAuth().build());
  SwaggerModule.setup('docs', app, docs);
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, transform: true }));
  app.enableCors({ origin: '*' });
  const port = parseInt(process.env.PORT ?? '3000', 10);
  await app.listen(port, '0.0.0.0');
  // eslint-disable-next-line no-console
  console.log(`shortlefy-backend listening on :${port}`);
}
void bootstrap();
