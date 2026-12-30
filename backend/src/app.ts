import { Controller, Get, Module, ServiceUnavailableException, ValidationPipe } from '@nestjs/common';
import { APP_GUARD, NestFactory } from '@nestjs/core';
import type { NestExpressApplication } from '@nestjs/platform-express';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { SkipThrottle, ThrottlerGuard, ThrottlerModule } from '@nestjs/throttler';
import helmet from 'helmet';
import { AuthModule, Public } from './auth.js';
import { config } from './config.js';
import { FeedModule } from './feed.js';
import { FreeMusicModule } from './free-music.js';
import { Cache, Db, InfraModule, RedisThrottlerStorage } from './infra.js';
import { LibraryModule } from './library.js';
import { Storage, StorageModule } from './storage.js';
import { VideoModule } from './videos.js';
import { YoutubeModule } from './youtube.js';

@SkipThrottle()
@Controller('health')
class HealthController {
  constructor(private readonly db: Db, private readonly cache: Cache) {}
  @Public() @Get() async health() {
    const [db, redis] = await Promise.all([this.db.q('SELECT 1').then(() => true, () => false), this.cache.redis.ping().then(() => true, () => false)]);
    if (!db || !redis) throw new ServiceUnavailableException({ db, redis });
    return { db, redis };
  }
}

@Module({
  imports: [
    InfraModule, StorageModule,
    ThrottlerModule.forRootAsync({ inject: [RedisThrottlerStorage], useFactory: (storage: RedisThrottlerStorage) => ({ throttlers: [{ ttl: 60_000, limit: 300 * config.rateLimitScale }], storage }) }),
    AuthModule, VideoModule, FeedModule, LibraryModule, YoutubeModule, FreeMusicModule,
  ],
  controllers: [HealthController],
  providers: [{ provide: APP_GUARD, useClass: ThrottlerGuard }],
})
export class AppModule {}

export async function createApp() {
  const app = await NestFactory.create<NestExpressApplication>(AppModule, { logger: ['error', 'warn'] });
  app.set('trust proxy', config.trustProxy);
  app.disable('x-powered-by');
  app.use(helmet({ contentSecurityPolicy: { directives: { defaultSrc: ["'self'"], styleSrc: ["'self'", "'unsafe-inline'"], imgSrc: ["'self'", 'data:'], scriptSrc: ["'self'"], upgradeInsecureRequests: null } } }));
  const local = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;
  app.enableCors({ origin: (o, cb) => cb(null, !o || config.corsOrigins.includes(o) || (!config.prod && local.test(o))), maxAge: 86400 });
  const storage = app.get(Storage);
  await storage.init();
  app.use('/media', storage.handler);
  app.useBodyParser('json', { limit: '1mb' });
  app.useGlobalPipes(new ValidationPipe({ whitelist: true, forbidNonWhitelisted: true, transform: true }));
  app.enableShutdownHooks();
  const doc = SwaggerModule.createDocument(app, new DocumentBuilder().setTitle('TuBer Plus API').setVersion('0.1.0').addBearerAuth().build());
  SwaggerModule.setup('docs', app, doc);
  return { app, doc };
}
