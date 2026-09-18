import { Global, Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { AuthController } from './auth.controller';
import { SmsService } from './sms.service';
import { JwtGuard } from './jwt.guard';

// Global: JwtModule/JwtGuard/SmsService are needed by every feature module's
// guards. (Unit tests instantiate controllers directly, so only a real boot
// catches DI wiring — this was found on first live boot.)
@Global()
@Module({
  imports: [JwtModule.register({ secret: process.env.JWT_SECRET ?? 'dev_only_change_me', signOptions: { expiresIn: process.env.JWT_EXPIRES_IN ?? '7d' } })],
  controllers: [AuthController],
  providers: [SmsService, JwtGuard],
  exports: [JwtModule, SmsService, JwtGuard],
})
export class AuthModule {}
