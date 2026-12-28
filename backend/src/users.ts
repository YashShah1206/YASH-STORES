import {
  BadRequestException,
  Body,
  ConflictException,
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
} from '@nestjs/common';
import { IsBoolean, IsIn } from 'class-validator';
import { Current, Roles } from './access.js';
import { Actor, audit, Database, profile } from './db.js';
import { hashPassword } from './passwords.js';
import { Optional, Password, Text, Username, Version } from './validation.js';

const assignable = ['ADMIN', 'BILLING', 'VIEWER'] as const;
type StaffRole = (typeof assignable)[number];

export class Account {
  @Username() username!: string;
  @Text(80) displayName!: string;
  @Password() password!: string;
}
class NewUser extends Account {
  @IsIn(assignable) role!: StaffRole;
}
class EditUser extends Version {
  @Optional() @Text(80) displayName?: string;
  @Optional() @IsIn(assignable) role?: StaffRole;
  @Optional() @IsBoolean() active?: boolean;
  @Optional() @Password() password?: string;
}

export async function createAccount(db: Database, input: Account, actor?: Actor, role?: StaffRole) {
  const passwordHash = await hashPassword(input.password);
  return db.$transaction(async (tx) => {
    const user = await tx.user.create({
      data: {
        username: input.username.toLowerCase(),
        displayName: input.displayName,
        passwordHash,
        role: actor ? role! : 'OWNER',
      },
      select: profile,
    });
    await audit(tx, actor ?? { userId: user.id }, actor ? 'USER_CREATED' : 'OWNER_CREATED', user.id);
    return user;
  });
}

@Roles('OWNER')
@Controller('users')
export class UsersController {
  constructor(private readonly db: Database) {}

  @Get()
  list() {
    return this.db.user.findMany({ select: profile, orderBy: { username: 'asc' } });
  }

  @Post()
  create(@Current() actor: Actor, @Body() input: NewUser) {
    return createAccount(this.db, input, actor, input.role);
  }

  @Patch(':id')
  async edit(@Current() actor: Actor, @Param('id', ParseUUIDPipe) id: string, @Body() input: EditUser) {
    const { displayName, role, active, password, version } = input;
    if (actor.userId === id && (role !== undefined || active !== undefined)) {
      throw new BadRequestException('The owner role and status cannot change.');
    }
    if ([displayName, role, active, password].every((v) => v === undefined))
      throw new BadRequestException('No changes supplied.');
    const passwordHash = password && (await hashPassword(password));
    return this.db.$transaction(async (tx) => {
      const changes = await tx.user.updateMany({
        where: { id, version },
        data: { displayName, role, active, passwordHash, version: { increment: 1 } },
      });
      if (!changes.count) throw new ConflictException('Account changed. Reload and retry.');
      if (password || active === false || role) {
        await tx.session.updateMany({
          where: { userId: id, revokedAt: null },
          data: { revokedAt: new Date() },
        });
      }
      await audit(tx, actor, password ? 'PASSWORD_RESET' : 'USER_UPDATED', id);
      return tx.user.findUniqueOrThrow({ where: { id }, select: profile });
    });
  }

  @Get('activity')
  activity() {
    return this.db.auditEvent.findMany({
      take: 100,
      orderBy: { createdAt: 'desc' },
      include: { user: { select: { username: true } }, session: { select: { device: true } } },
    });
  }
}
