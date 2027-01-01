import {
  ArgumentsHost,
  Catch,
  ExceptionFilter,
  Injectable,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { PrismaPg } from '@prisma/adapter-pg';
import { Prisma, PrismaClient, Role } from './generated/prisma/client.js';

export function required(name: string) {
  const value = process.env[name];
  if (!value?.trim()) throw new Error('Missing ' + name);
  return value;
}

@Injectable()
export class Database extends PrismaClient implements OnModuleInit, OnModuleDestroy {
  constructor() {
    super({
      adapter: new PrismaPg({
        connectionString: required('DATABASE_URL'),
        // Keep timestamps in UTC through Prisma. Sales reports choose the shop's day explicitly.
        options: '-c timezone=UTC',
        max: 10,
        idleTimeoutMillis: 30000,
        connectionTimeoutMillis: 8000,
        keepAlive: true,
      }),
    });
  }
  async onModuleInit() {
    await this.$connect();
  }
  async onModuleDestroy() {
    await this.$disconnect();
  }
}

export type Actor = { userId: string; sessionId: string; role: Role };
export const profile = {
  id: true,
  displayName: true,
  username: true,
  email: true,
  role: true,
  active: true,
  version: true,
} as const;

export function audit(
  tx: Prisma.TransactionClient,
  actor: Pick<Actor, 'userId'> & { sessionId?: string },
  action: string,
  entityId: string,
) {
  return tx.auditEvent.create({
    data: { userId: actor.userId, sessionId: actor.sessionId, action, entityId },
  });
}

@Catch(Prisma.PrismaClientKnownRequestError)
export class DatabaseErrors implements ExceptionFilter {
  catch(error: Prisma.PrismaClientKnownRequestError, host: ArgumentsHost) {
    const errors: Record<string, [number, string]> = {
      P2002: [409, 'That name or code is already in use.'],
      P2003: [400, 'The linked record does not exist.'],
      P2025: [404, 'Record not found.'],
      P2034: [409, 'Another user changed this record. Refresh and retry.'],
    };
    const [statusCode, message] = errors[error.code] ?? [500, 'Database operation failed.'];
    if (statusCode === 500) console.error('Database error', error.code);
    host.switchToHttp().getResponse().status(statusCode).json({ statusCode, message });
  }
}
