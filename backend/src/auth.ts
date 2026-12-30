import {
  Body, CanActivate, Controller, createParamDecorator, Delete, ExecutionContext, ForbiddenException, Get, HttpCode,
  Injectable, Module, Patch, Post, SetMetadata, UnauthorizedException, ConflictException, BadRequestException, Param, ParseUUIDPipe, Req, NotFoundException,
} from '@nestjs/common';
import { APP_GUARD, Reflector } from '@nestjs/core';
import { JwtModule, JwtService } from '@nestjs/jwt';
import { ApiBearerAuth, ApiProperty, ApiPropertyOptional, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { ArrayMaxSize, IsArray, IsBoolean, IsEmail, IsOptional, IsString, Length, MaxLength } from 'class-validator';
import { randomUUID } from 'node:crypto';
import { config } from './config.js';
import { Db } from './infra.js';
import { hashPassword, randomToken, sha256, verifyPassword } from './security.js';
import { Storage } from './storage.js';

export type AuthUser = { id: string; sid?: string };
/** Tên thiết bị gần đúng để người dùng nhận ra phiên của mình; không lưu nguyên chuỗi User-Agent. */
export function deviceName(ua = ''): string {
  const b = /Edg/.test(ua) ? 'Edge' : /Firefox/.test(ua) ? 'Firefox' : /Chrome/.test(ua) ? 'Chrome' : /Safari/.test(ua) ? 'Safari' : 'Ứng dụng';
  const o = /Android/.test(ua) ? 'Android' : /iPhone|iPad/.test(ua) ? 'iOS' : /Windows/.test(ua) ? 'Windows' : /Mac OS/.test(ua) ? 'macOS' : /Linux/.test(ua) ? 'Linux' : '';
  return o ? `${b} trên ${o}` : b;
}
export const Public = () => SetMetadata('public', true);
/** Người dùng hiện tại; undefined ở route công khai khi chưa đăng nhập. */
export const Me = createParamDecorator((_: unknown, ctx: ExecutionContext) => ctx.switchToHttp().getRequest().user);

@Injectable()
export class AuthGuard implements CanActivate {
  constructor(private readonly jwt: JwtService, private readonly reflector: Reflector, private readonly db: Db) {}
  async canActivate(ctx: ExecutionContext) {
    const req = ctx.switchToHttp().getRequest();
    const isPublic = this.reflector.getAllAndOverride<boolean>('public', [ctx.getHandler(), ctx.getClass()]);
    const h: string = req.headers.authorization ?? '';
    if (h.startsWith('Bearer ')) {
      try {
        const p = await this.jwt.verifyAsync(h.slice(7), { algorithms: ['HS256'], issuer: 'tuber-plus' });
        req.user = { id: p.sub, sid: p.sid };
      } catch {
        throw new UnauthorizedException('Phiên đăng nhập đã hết hạn');
      }
      // Đăng xuất, thu hồi thiết bị hay xóa tài khoản có hiệu lực ngay, không chờ token truy cập hết hạn.
      if (!await this.db.one('SELECT 1 FROM refresh_tokens WHERE family_id=$1 AND user_id=$2 AND revoked_at IS NULL LIMIT 1', [req.user.sid, req.user.id])) throw new UnauthorizedException('Phiên đăng nhập đã bị thu hồi');
    }
    if (!isPublic && !req.user) throw new UnauthorizedException('Cần đăng nhập');
    return true;
  }
}

export class RegisterDto {
  @ApiProperty() @IsEmail() @MaxLength(254) email: string;
  @ApiProperty({ minLength: 10 }) @IsString() @Length(10, 200) password: string;
  @ApiProperty() @IsString() @Length(2, 60) name: string;
}
export class LoginDto {
  @ApiProperty() @IsEmail() @MaxLength(254) email: string;
  @ApiProperty() @IsString() @Length(1, 200) password: string;
}
export class RefreshDto {
  @ApiProperty() @IsString() @Length(20, 200) refreshToken: string;
}
export class SettingsDto {
  @ApiPropertyOptional() @IsOptional() @IsBoolean() personalization?: boolean;
  @ApiPropertyOptional() @IsOptional() @IsBoolean() saveHistory?: boolean;
  @ApiPropertyOptional({ type: [String] }) @IsOptional() @IsArray() @ArrayMaxSize(20) @IsString({ each: true }) interests?: string[];
  @ApiPropertyOptional() @IsOptional() @IsString() @Length(2, 60) name?: string;
  @ApiPropertyOptional() @IsOptional() @IsString() @MaxLength(2000) description?: string;
}
export class DeleteAccountDto {
  @ApiProperty() @IsString() @Length(1, 200) password: string;
}

const REFRESH_DAYS = 30;
let dummyHash: Promise<string> | undefined;

@Injectable()
export class AuthService {
  constructor(private readonly db: Db, private readonly jwt: JwtService, private readonly storage: Storage) {}

  private async issue(userId: string, device: string, family = randomUUID(), parent: string | null = null) {
    const refreshToken = randomToken();
    await this.db.q(
      `INSERT INTO refresh_tokens(user_id,family_id,token_hash,expires_at,device,parent_id) VALUES ($1,$2,$3,now()+make_interval(days=>$4),$5,$6)`,
      [userId, family, sha256(refreshToken), REFRESH_DAYS, device, parent],
    );
    return { accessToken: await this.jwt.signAsync({ sub: userId, sid: family }), refreshToken, expiresIn: 900 };
  }

  async register(d: RegisterDto, device: string) {
    const hash = await hashPassword(d.password);
    const base = d.name.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[đĐ]/g, 'd').toLowerCase()
      .replace(/[^a-z0-9]+/g, '').slice(0, 20) || 'kenh';
    try {
      const userId = await this.db.tx(async (t) => {
        const [u] = await t.q('INSERT INTO users(email,password_hash) VALUES ($1,$2) RETURNING id', [d.email, hash]);
        await t.q('INSERT INTO channels(owner_id,handle,name) VALUES ($1,$2,$3)', [
          u.id, `${base}-${randomUUID().slice(0, 6)}`, d.name.trim(),
        ]);
        return u.id as string;
      });
      return this.issue(userId, device);
    } catch (e: any) {
      if (e.code === '23505') throw new ConflictException('Email này đã được đăng ký');
      throw e;
    }
  }

  async login(d: LoginDto, device: string) {
    const u = await this.db.one('SELECT id,password_hash FROM users WHERE lower(email)=lower($1)', [d.email]);
    // Luôn băm một lần để thời gian phản hồi không lộ email nào tồn tại.
    const ok = await verifyPassword(d.password, u?.password_hash ?? (await (dummyHash ??= hashPassword('dummy-password'))));
    if (!u || !ok) throw new UnauthorizedException('Email hoặc mật khẩu không đúng');
    return this.issue(u.id, device);
  }

  async refresh(token: string) {
    const h = sha256(token);
    const t = await this.db.one(
      `UPDATE refresh_tokens SET used_at=now() WHERE token_hash=$1 AND used_at IS NULL AND revoked_at IS NULL AND expires_at>now()
       RETURNING id,user_id,family_id,device`, [h],
    );
    if (t) return this.issue(t.user_id, t.device, t.family_id, t.id);
    // Token đã dùng xuất hiện lại. Hai trường hợp vô hại: hai tab làm mới cùng lúc (trong 60 giây), hoặc mất mạng nên
    // client chưa nhận được token kế tiếp (token kế tiếp chưa ai dùng). Khi đó cấp lại thay vì bắt đăng nhập.
    const o = await this.db.one(
      `SELECT id,user_id,family_id,device,used_at>now()-interval '60 seconds' AS recent,EXISTS(SELECT 1 FROM refresh_tokens c WHERE c.parent_id=r.id AND c.used_at IS NOT NULL) AS advanced
       FROM refresh_tokens r WHERE token_hash=$1 AND revoked_at IS NULL AND expires_at>now()`, [h]);
    if (o && (o.recent || !o.advanced)) {
      if (!o.recent) await this.db.q('UPDATE refresh_tokens SET revoked_at=now() WHERE parent_id=$1 AND revoked_at IS NULL', [o.id]);
      return this.issue(o.user_id, o.device, o.family_id, o.id);
    }
    // Còn lại: coi như bị lộ, thu hồi cả chuỗi phiên.
    await this.db.q(
      `UPDATE refresh_tokens SET revoked_at=now() WHERE revoked_at IS NULL AND family_id=(SELECT family_id FROM refresh_tokens WHERE token_hash=$1)`, [h],
    );
    throw new UnauthorizedException('Phiên đăng nhập không hợp lệ');
  }

  async logout(token: string) {
    await this.db.q(
      `UPDATE refresh_tokens SET revoked_at=now() WHERE family_id=(SELECT family_id FROM refresh_tokens WHERE token_hash=$1)`, [sha256(token)],
    );
  }

  async sessions(userId: string, current?: string) {
    return { items: (await this.db.q(
      `SELECT family_id AS id,max(device) AS device,min(created_at) AS "createdAt",max(created_at) AS "lastUsedAt" FROM refresh_tokens
       WHERE user_id=$1 GROUP BY family_id HAVING bool_or(revoked_at IS NULL AND used_at IS NULL AND expires_at>now()) ORDER BY 4 DESC`, [userId])).map((s) => ({ ...s, current: s.id === current })) };
  }
  /** Có hiệu lực ngay ở yêu cầu kế tiếp của thiết bị đó. */
  async revoke(userId: string, family: string) {
    if (!(await this.db.q('UPDATE refresh_tokens SET revoked_at=now() WHERE user_id=$1 AND family_id=$2 AND revoked_at IS NULL RETURNING 1', [userId, family])).length) throw new NotFoundException('Phiên không còn');
  }

  async me(id: string) {
    const r = await this.db.one(
      `SELECT u.id,u.email,u.personalization,u.save_history AS "saveHistory",u.settings,c.id AS "channelId",c.handle,c.name,c.description,
        ARRAY(SELECT category FROM interests WHERE user_id=u.id ORDER BY 1) AS interests,
        (SELECT count(*)::int FROM subscriptions WHERE channel_id=c.id) AS "subscriberCount"
       FROM users u JOIN channels c ON c.owner_id=u.id WHERE u.id=$1`, [id],
    );
    if (!r) throw new UnauthorizedException('Tài khoản không còn tồn tại');
    return r;
  }

  async settings(id: string, d: SettingsDto) {
    if (d.interests) {
      const known = new Set((await this.db.q('SELECT slug FROM categories')).map((r) => r.slug));
      if (d.interests.some((s) => !known.has(s))) throw new BadRequestException('Danh mục không tồn tại');
    }
    await this.db.tx(async (t) => {
      await t.q('UPDATE users SET personalization=coalesce($2,personalization), save_history=coalesce($3,save_history) WHERE id=$1', [
        id, d.personalization ?? null, d.saveHistory ?? null,
      ]);
      await t.q('UPDATE channels SET name=coalesce($2,name), description=coalesce($3,description) WHERE owner_id=$1', [
        id, d.name?.trim() ?? null, d.description ?? null,
      ]);
      if (d.interests) {
        await t.q('DELETE FROM interests WHERE user_id=$1', [id]);
        await t.q('INSERT INTO interests SELECT $1, x FROM unnest($2::text[]) x ON CONFLICT DO NOTHING', [id, d.interests]);
      }
    });
    return this.me(id);
  }

  async remove(id: string, password: string) {
    const u = await this.db.one('SELECT password_hash FROM users WHERE id=$1', [id]);
    if (!u || !(await verifyPassword(password, u.password_hash))) throw new ForbiddenException('Mật khẩu không đúng');
    const vids = await this.db.q('SELECT v.id FROM videos v JOIN channels c ON c.id=v.channel_id WHERE c.owner_id=$1', [id]);
    await this.db.q('DELETE FROM users WHERE id=$1', [id]);
    for (const v of vids) await this.storage.removeVideo(v.id).catch((e) => console.error('xóa media', v.id, e.message));
  }
}

const STRICT = { default: { limit: 10 * config.rateLimitScale, ttl: 60_000 } };

@ApiTags('Tài khoản')
@Controller()
export class AuthController {
  constructor(private readonly auth: AuthService) {}
  @Public() @Throttle(STRICT) @Post('auth/register') register(@Body() d: RegisterDto, @Req() r: any) { return this.auth.register(d, deviceName(r.headers['user-agent'])); }
  @Public() @Throttle(STRICT) @HttpCode(200) @Post('auth/login') login(@Body() d: LoginDto, @Req() r: any) { return this.auth.login(d, deviceName(r.headers['user-agent'])); }
  @Public() @HttpCode(200) @Post('auth/refresh') refresh(@Body() d: RefreshDto) { return this.auth.refresh(d.refreshToken); }
  @Public() @HttpCode(204) @Post('auth/logout') logout(@Body() d: RefreshDto) { return this.auth.logout(d.refreshToken); }
  @ApiBearerAuth() @Get('me/sessions') sessions(@Me() u: AuthUser) { return this.auth.sessions(u.id, u.sid); }
  @ApiBearerAuth() @HttpCode(204) @Delete('me/sessions/:id') revoke(@Me() u: AuthUser, @Param('id', ParseUUIDPipe) id: string) { return this.auth.revoke(u.id, id); }
  @ApiBearerAuth() @Get('me') me(@Me() u: AuthUser) { return this.auth.me(u.id); }
  @ApiBearerAuth() @Patch('me') settings(@Me() u: AuthUser, @Body() d: SettingsDto) { return this.auth.settings(u.id, d); }
  @ApiBearerAuth() @Throttle(STRICT) @HttpCode(204) @Delete('me') remove(@Me() u: AuthUser, @Body() d: DeleteAccountDto) {
    return this.auth.remove(u.id, d.password);
  }
}

@Module({
  imports: [JwtModule.register({ global: true, secret: config.jwtSecret, signOptions: { expiresIn: 900, issuer: 'tuber-plus', algorithm: 'HS256' } })],
  controllers: [AuthController],
  providers: [AuthService, { provide: APP_GUARD, useClass: AuthGuard }],
})
export class AuthModule {}
