import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { AuthController } from './auth.controller';
import { SmsService } from './sms.service';
import { JwtGuard } from './jwt.guard';

@Module({
  imports: [JwtModule.register({ secret: process.env.JWT_SECRET ?? 'dev_only_change_me', signOptions: { expiresIn: process.env.JWT_EXPIRES_IN ?? '7d' } })],
  controllers: [AuthController],
  providers: [SmsService, JwtGuard],
  exports: [JwtModule, SmsService, JwtGuard],
})
export class AuthModule {}
