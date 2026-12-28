import {
  CanActivate,
  createParamDecorator,
  ExecutionContext,
  ForbiddenException,
  Injectable,
  SetMetadata,
  UnauthorizedException,
} from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { Reflector } from '@nestjs/core';
import { randomUUID, createHash } from 'node:crypto';
import { Actor, Database } from './db.js';
import { Role } from './generated/prisma/client.js';

export const Public = () => SetMetadata('public', true);
export const Roles = (...roles: Role[]) => SetMetadata('roles', roles);
export const Current = createParamDecorator(
  (_data, ctx: ExecutionContext): Actor => ctx.switchToHttp().getRequest().actor,
);
export const digest = (token: string) => createHash('sha256').update(token).digest('hex');
const issuer = 'yash-stores-api';
const audience = 'yash-stores';
type Payload = { sub: string; sid: string; kind: 'access' | 'refresh' };

@Injectable()
export class Tokens {
  constructor(private readonly jwt: JwtService) {}

  issue(sub: string, sid: string, expiresAt: Date) {
    const sign = (kind: Payload['kind'], exp: number) =>
      this.jwt.sign(
        { sub, sid, kind, exp },
        { algorithm: 'HS256', issuer, audience, jwtid: randomUUID() },
      );
    return {
      accessToken: sign('access', Math.floor(Date.now() / 1000) + 900),
      refreshToken: sign('refresh', Math.floor(expiresAt.getTime() / 1000)),
    };
  }

  read(token: string, kind: Payload['kind']) {
    try {
      const claims = this.jwt.verify<Payload>(token, { algorithms: ['HS256'], issuer, audience });
      if (claims.kind !== kind || !claims.sub || !claims.sid) throw new Error();
      return claims;
    } catch {
      throw new UnauthorizedException('Sign in again.');
    }
  }
}

@Injectable()
export class AccessGuard implements CanActivate {
  constructor(
    private readonly db: Database,
    private readonly tokens: Tokens,
    private readonly reflector: Reflector,
  ) {}

  async canActivate(ctx: ExecutionContext) {
    const targets = [ctx.getHandler(), ctx.getClass()];
    if (this.reflector.getAllAndOverride<boolean>('public', targets)) return true;
    const request = ctx.switchToHttp().getRequest();
    const bearer = /^Bearer (\S+)$/i.exec(request.headers.authorization ?? '');
    if (!bearer?.[1]) throw new UnauthorizedException();
    const { sid, sub } = this.tokens.read(bearer[1], 'access');
    const session = await this.db.session.findFirst({
      where: {
        id: sid,
        userId: sub,
        revokedAt: null,
        expiresAt: { gt: new Date() },
        user: { active: true },
      },
      select: { user: { select: { role: true } } },
    });
    if (!session) throw new UnauthorizedException('Sign in again.');
    const role = session.user.role;
    const allowed = this.reflector.getAllAndOverride<Role[]>('roles', targets);
    if (allowed && !allowed.includes(role)) throw new ForbiddenException();
    request.actor = { userId: sub, sessionId: sid, role } satisfies Actor;
    return true;
  }
}
