import { CanActivate, ExecutionContext, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';

// Lightweight bearer guard (no passport dependency at request time).
@Injectable()
export class JwtGuard implements CanActivate {
  constructor(private jwt: JwtService) {}
  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const req = ctx.switchToHttp().getRequest();
    const h = String(req.headers?.authorization ?? '');
    if (!h.startsWith('Bearer ')) throw new UnauthorizedException('missing_token');
    try {
      req.user = await this.jwt.verifyAsync(h.slice(7), { secret: process.env.JWT_SECRET ?? 'dev_only_change_me' });
      return true;
    } catch {
      throw new UnauthorizedException('invalid_token');
    }
  }
}
