import {
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Post,
  UnauthorizedException,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { IsString, Length } from 'class-validator';
import { randomUUID } from 'node:crypto';
import { Current, digest, Public, Tokens } from './access.js';
import { Actor, audit, Database, profile } from './db.js';
import { matches } from './passwords.js';
import { Text, Username } from './validation.js';

class Login {
  @Username() username!: string;
  @IsString() @Length(1, 128) password!: string;
  @Text(80) device!: string;
}
class Refresh {
  @IsString() @Length(20, 2048) refreshToken!: string;
}

@Controller('auth')
export class AuthController {
  constructor(
    private readonly db: Database,
    private readonly tokens: Tokens,
  ) {}

  @Public()
  @Post('login')
  @HttpCode(200)
  @Throttle({ default: { limit: 10, ttl: 60000 } })
  async login(@Body() input: Login) {
    const user = await this.db.user.findUnique({ where: { username: input.username.toLowerCase() } });
    const valid = await matches(input.password, user?.passwordHash);
    if (!valid || !user?.active) throw new UnauthorizedException('Check your username and password.');
    const sessionId = randomUUID();
    const expiresAt = new Date(Date.now() + 30 * 86400000);
    const tokens = this.tokens.issue(user.id, sessionId, expiresAt);
    const current = await this.db.$transaction(async (tx) => {
      // Serialize login with account changes, including password resets.
      await tx.$queryRaw`SELECT id FROM users WHERE id = ${user.id}::uuid FOR UPDATE`;
      const account = await tx.user.findFirst({
        where: { id: user.id, active: true, version: user.version },
        select: profile,
      });
      if (!account) throw new UnauthorizedException();
      await tx.session.create({
        data: {
          id: sessionId,
          userId: user.id,
          device: input.device,
          expiresAt,
          refreshHash: digest(tokens.refreshToken),
        },
      });
      await audit(tx, { userId: user.id, sessionId }, 'LOGIN', sessionId);
      return account;
    });
    return { user: current, sessionId, ...tokens };
  }

  @Public()
  @Post('refresh')
  @HttpCode(200)
  async refresh(@Body() body: Refresh) {
    const { sid, sub } = this.tokens.read(body.refreshToken, 'refresh');
    return this.db.$transaction(async (tx) => {
      const session = await tx.session.findFirst({
        where: {
          id: sid,
          userId: sub,
          revokedAt: null,
          expiresAt: { gt: new Date() },
          user: { active: true },
        },
        select: { expiresAt: true, user: { select: profile } },
      });
      if (!session) throw new UnauthorizedException();
      const tokens = this.tokens.issue(sub, sid, session.expiresAt);
      const result = await tx.session.updateMany({
        where: {
          id: sid,
          refreshHash: digest(body.refreshToken),
          revokedAt: null,
          expiresAt: { gt: new Date() },
        },
        data: { refreshHash: digest(tokens.refreshToken), lastUsedAt: new Date() },
      });
      if (result.count !== 1) throw new UnauthorizedException('Sign in again.');
      return { user: session.user, sessionId: sid, ...tokens };
    });
  }

  @Get('me')
  me(@Current() actor: Actor) {
    return this.db.user.findUniqueOrThrow({ where: { id: actor.userId }, select: profile });
  }

  @Get('sessions')
  sessions(@Current() actor: Actor) {
    return this.db.session.findMany({
      where: { userId: actor.userId, revokedAt: null, expiresAt: { gt: new Date() } },
      select: { id: true, device: true, createdAt: true, expiresAt: true, lastUsedAt: true },
      orderBy: { createdAt: 'desc' },
    });
  }

  @Post('logout')
  @HttpCode(204)
  logout(@Current() actor: Actor) {
    return this.revoke(actor, actor.sessionId);
  }

  @Delete('sessions/:id')
  @HttpCode(204)
  async revoke(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string) {
    await this.db.$transaction(async (tx) => {
      await tx.session.update({
        where: { id, userId: actor.userId, revokedAt: null },
        data: { revokedAt: new Date() },
      });
      await audit(tx, actor, 'SESSION_REVOKED', id);
    });
  }
}
