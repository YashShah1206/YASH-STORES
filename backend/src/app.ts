import { Controller, Get, Logger, Module, ServiceUnavailableException, ValidationPipe } from '@nestjs/common';
import { APP_GUARD, NestFactory } from '@nestjs/core';
import { JwtModule } from '@nestjs/jwt';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import helmet from 'helmet';
import { AccessGuard, Public, Tokens } from './access.js';
import { AuthController } from './auth.js';
import { CategoriesController, ProductsController } from './catalog.js';
import { Database, DatabaseErrors, required } from './db.js';
import { UsersController } from './users.js';
import { SalesController } from './sales.js';
import { ExpensesController, PurchasesController, SuppliersController } from './operations.js';
import { NotificationsController, ReportsController, SyncController } from './reports.js';
import { SmartController } from './smart.js';
import type { NestExpressApplication } from '@nestjs/platform-express';

@Controller()
class HealthController {
  constructor(private readonly db: Database) {}
  @Public()
  @Get('health')
  async health() {
    try {
      await this.db.user.count({ take: 1 });
      return { status: 'ok', stockDecimals: 3 };
    } catch {
      throw new ServiceUnavailableException('Database unavailable.');
    }
  }
}

@Module({
  imports: [
    JwtModule.registerAsync({
      useFactory() {
        const secret = required('JWT_SECRET');
        if (Buffer.byteLength(secret) < 32) throw new Error('JWT_SECRET must be at least 32 bytes.');
        return { secret };
      },
    }),
    ThrottlerModule.forRoot([{ ttl: 60000, limit: 180 }]),
  ],
  controllers: [
    HealthController,
    AuthController,
    UsersController,
    CategoriesController,
    ProductsController,
    SalesController,
    SuppliersController,
    PurchasesController,
    ExpensesController,
    ReportsController,
    NotificationsController,
    SyncController,
    SmartController,
  ],
  providers: [
    Database,
    Tokens,
    { provide: APP_GUARD, useClass: ThrottlerGuard },
    { provide: APP_GUARD, useClass: AccessGuard },
  ],
})
class AppModule {}

export async function createApp() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, {
    logger: ['log', 'error', 'warn'],
  });
  const httpLogger = new Logger('HTTP');
  app.use((req: any, res: any, next: any) => {
    const start = Date.now();
    res.on('finish', () => {
      httpLogger.log(`${req.method} ${req.originalUrl} ${res.statusCode} ${Date.now() - start}ms`);
    });
    next();
  });
  app.useBodyParser('json', { limit: '8mb' });
  const corsOrigins = (process.env.CORS_ORIGINS ?? '')
    .split(',')
    .map((s) => s.trim())
    .filter(Boolean);
  if (corsOrigins.length > 0) {
    app.enableCors({ origin: corsOrigins, credentials: true });
  }
  app.setGlobalPrefix('api/v1');
  app.use(
    helmet({
      contentSecurityPolicy: {
        directives: {
          defaultSrc: ["'self'"],
          scriptSrc: ["'self'", "'unsafe-inline'"],
          styleSrc: ["'self'", "'unsafe-inline'"],
          imgSrc: ["'self'", 'data:'],
        },
      },
    }),
  );
  app.useGlobalPipes(
    new ValidationPipe({
      transform: true,
      whitelist: true,
      forbidNonWhitelisted: true,
      forbidUnknownValues: true,
      validationError: { target: false, value: false },
    }),
  );
  app.useGlobalFilters(new DatabaseErrors());
  const swaggerConfig = new DocumentBuilder()
    .setTitle('Kamlesh Stores API')
    .setDescription('Smart Wholesale Business Management System REST API')
    .setVersion('1.0')
    .addBearerAuth()
    .build();
  const document = SwaggerModule.createDocument(app, swaggerConfig);
  SwaggerModule.setup('api/docs', app, document);
  app.enableShutdownHooks();
  return app;
}
