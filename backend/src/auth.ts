import {
  BadRequestException,
  Body,
  Controller,
  Delete,
  Get,
  HttpCode,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  ServiceUnavailableException,
  UnauthorizedException,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { IsEmail, IsString, Length, Matches } from 'class-validator';
import { randomInt, randomUUID, timingSafeEqual } from 'node:crypto';
import { Current, digest, Public, Tokens } from './access.js';
import { Actor, audit, Database, profile } from './db.js';
import { mailConfigured, sendPasswordResetOtp } from './mail.js';
import { hashPassword, matches } from './passwords.js';
import { Password, Text, Username } from './validation.js';

class Login {
  @Username() username!: string;
  @IsString() @Length(1, 128) password!: string;
  @Text(80) device!: string;
}
class Refresh {
  @IsString() @Length(20, 2048) refreshToken!: string;
}
class SaveEmail {
  @IsEmail() email!: string;
}
class ForgotPassword {
  @Text(120) identifier!: string;
}
class ResetPassword {
  @Text(120) identifier!: string;
  @Matches(/^\d{6}$/) otp!: string;
  @Password() newPassword!: string;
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

  @Patch('email')
  async saveEmail(@Current() actor: Actor, @Body() input: SaveEmail) {
    const email = input.email.trim().toLowerCase();
    return this.db.$transaction(async (tx) => {
      const updated = await tx.user.update({
        where: { id: actor.userId },
        data: { email, version: { increment: 1 } },
        select: profile,
      });
      await audit(tx, actor, 'RECOVERY_EMAIL_UPDATED', actor.userId);
      return updated;
    });
  }

  @Public()
  @Post('forgot-password')
  @HttpCode(200)
  @Throttle({ default: { limit: 3, ttl: 60000 } })
  async forgotPassword(@Body() input: ForgotPassword) {
    if (!mailConfigured()) {
      throw new ServiceUnavailableException(
        'Email OTP service is not configured yet. Ask the server admin to add RESEND_API_KEY and MAIL_FROM.',
      );
    }
    const id = input.identifier.trim().toLowerCase();
    const user = await this.db.user.findFirst({
      where: { active: true, OR: [{ username: id }, { email: id }] },
      select: { id: true, email: true, displayName: true },
    });
    const generic = {
      ok: true,
      message: 'If an account with a recovery email exists, a 6-digit OTP has been sent.',
    };
    if (!user?.email) return generic;

    const otp = randomInt(100000, 1000000).toString();
    const codeHash = digest(`${user.id}:${otp}`);
    const expiresAt = new Date(Date.now() + 10 * 60000);
    await this.db.$transaction(async (tx) => {
      await tx.passwordResetOtp.updateMany({
        where: { userId: user.id, usedAt: null },
        data: { usedAt: new Date() },
      });
      await tx.passwordResetOtp.create({
        data: { id: randomUUID(), userId: user.id, codeHash, expiresAt },
      });
    });
    await sendPasswordResetOtp(user.email, user.displayName, otp);
    return generic;
  }

  @Public()
  @Post('reset-password')
  @HttpCode(200)
  @Throttle({ default: { limit: 5, ttl: 60000 } })
  async resetPassword(@Body() input: ResetPassword) {
    const id = input.identifier.trim().toLowerCase();
    const user = await this.db.user.findFirst({
      where: { active: true, OR: [{ username: id }, { email: id }] },
      select: { id: true },
    });
    if (!user) throw new BadRequestException('Invalid or expired OTP.');

    const record = await this.db.passwordResetOtp.findFirst({
      where: { userId: user.id, usedAt: null, expiresAt: { gt: new Date() } },
      orderBy: { createdAt: 'desc' },
    });
    if (!record || record.attempts >= 5) {
      throw new BadRequestException('Invalid or expired OTP. Please request a new code.');
    }

    const expected = Buffer.from(record.codeHash, 'hex');
    const actual = Buffer.from(digest(`${user.id}:${input.otp}`), 'hex');
    const ok = expected.length === actual.length && timingSafeEqual(expected, actual);
    if (!ok) {
      await this.db.passwordResetOtp.update({
        where: { id: record.id },
        data: { attempts: { increment: 1 } },
      });
      throw new BadRequestException('Invalid or expired OTP.');
    }

    const passwordHash = await hashPassword(input.newPassword);
    await this.db.$transaction(async (tx) => {
      const claim = await tx.passwordResetOtp.updateMany({
        where: { id: record.id, usedAt: null },
        data: { usedAt: new Date() },
      });
      if (claim.count !== 1) throw new BadRequestException('OTP already used.');
      await tx.user.update({
        where: { id: user.id },
        data: { passwordHash, version: { increment: 1 } },
      });
      await tx.session.updateMany({
        where: { userId: user.id, revokedAt: null },
        data: { revokedAt: new Date() },
      });
      await audit(tx, { userId: user.id }, 'PASSWORD_RESET', user.id);
    });
    return { ok: true, message: 'Password updated. Please sign in with your new password.' };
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
