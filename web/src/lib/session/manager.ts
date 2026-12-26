import { ApiError, isGradeRefusal } from './problem';
import { authApi, CHANNEL_NAME, isChallenge, LOCK_NAME, type LoginResult, type Transport } from './client';
import type { Gate, Me, RecoverRequest, RegisterRequest, ResubmitRequest, TokenPair } from './types';

export type SignOutReason = 'logout' | 'expired' | 'other_tab' | 'grade_refused';

export type SessionStatus = 'unknown' | 'anonymous' | 'authenticated';

export interface SessionSnapshot {
  status: SessionStatus;
  me: Me | null;
  reauth?: boolean;
}

type Message = { type: 'logout' } | { type: 'login'; userId: string };

interface LockManagerLike {
  request<T>(name: string, callback: () => Promise<T>): Promise<T>;
}

interface ChannelLike {
  postMessage(message: Message): void;
  addEventListener(type: 'message', listener: (event: MessageEvent<Message>) => void): void;
  close(): void;
}

export interface SessionDeps {
  transport: Transport;
  locks?: LockManagerLike | null;
  channel?: ChannelLike | null;
  now?: () => number;
  setTimer?: (fn: () => void, ms: number) => unknown;
  clearTimer?: (handle: unknown) => void;
  hasUnsavedWork?: () => boolean;
  onChange?: (snapshot: SessionSnapshot) => void;
  onSignedOut?: (reason: SignOutReason) => void;
}

export const REFRESH_AT = 0.8;
const USER_KEYS_PREFIX = 'sb.u.';

export function gateFor(me: Me | null): Gate {
  if (!me) return null;
  if (me.deletion_due_at) return 'deletion';
  if (me.consent_required) return 'consent';
  if (me.terms_required) return 'terms';
  if (me.status === 'pending') return 'pending';
  if (me.status === 'rejected') return 'rejected';
  return null;
}

export function clearUserStorage(storage: Pick<Storage, 'length' | 'key' | 'removeItem'> | null): void {
  if (!storage) return;
  const keys: string[] = [];
  for (let i = 0; i < storage.length; i++) {
    const key = storage.key(i);
    if (key?.startsWith(USER_KEYS_PREFIX)) keys.push(key);
  }
  for (const key of keys) storage.removeItem(key);
}

export class SessionManager {
  private token: string | null = null;
  private expiresAt = 0;
  private timer: unknown = null;
  private inflight: Promise<boolean> | null = null;
  private reauthWaiters: ((ok: boolean) => void)[] = [];
  private snapshot: SessionSnapshot = { status: 'unknown', me: null };
  private readonly deps: Required<Omit<SessionDeps, 'locks' | 'channel' | 'onChange' | 'onSignedOut' | 'hasUnsavedWork'>> &
    Pick<SessionDeps, 'locks' | 'channel' | 'onChange' | 'onSignedOut' | 'hasUnsavedWork'>;

  constructor(deps: SessionDeps) {
    this.deps = {
      now: () => Date.now(),
      setTimer: (fn, ms) => setTimeout(fn, ms),
      clearTimer: (h) => clearTimeout(h as ReturnType<typeof setTimeout>),
      ...deps,
    };
    this.deps.channel?.addEventListener('message', (event) => void this.onMessage(event.data));
  }

  get state(): SessionSnapshot {
    return this.snapshot;
  }

  get accessToken(): string | null {
    return this.token;
  }

  async resume(): Promise<boolean> {
    return this.refresh();
  }

  async login(login: string, password: string, remember = false): Promise<LoginResult> {
    const body = await authApi.login(this.deps.transport, login, password, remember);
    if (isChallenge(body)) return { kind: 'mfa', challenge: body };
    this.adopt(body, true);
    return { kind: 'session', pair: body };
  }

  async loginMfa(mfaToken: string, code: string): Promise<TokenPair> {
    const pair = await authApi.loginMfa(this.deps.transport, mfaToken, code);
    this.adopt(pair, true);
    return pair;
  }

  async recover(req: RecoverRequest, remember = false): Promise<LoginResult> {
    const body = await authApi.recover(this.deps.transport, req, remember);
    if (isChallenge(body)) return { kind: 'mfa', challenge: body };
    this.adopt(body, true);
    return { kind: 'session', pair: body };
  }

  async register(req: RegisterRequest): Promise<string[]> {
    const created = await authApi.register(this.deps.transport, req);
    if (created.refresh_token) {
      await authApi.revoke(this.deps.transport, created.refresh_token).catch(() => undefined);
    }
    const body = await authApi.login(this.deps.transport, req.pseudonym, req.password);
    if (isChallenge(body)) throw new ApiError(500, null);
    this.adopt(body, true);
    return created.recovery_codes;
  }

  async resubmit(req: ResubmitRequest): Promise<Me> {
    const attempt = () => authApi.resubmit(this.deps.transport, this.token ?? '', req);
    let me: Me;
    try {
      me = await attempt();
    } catch (e) {
      if (!(e instanceof ApiError && e.status === 401 && (await this.refresh()))) throw e;
      me = await attempt();
    }
    this.setState({ status: 'authenticated', me });
    return me;
  }

  async logout(): Promise<void> {
    await authApi.logout(this.deps.transport).catch(() => undefined);
    this.deps.channel?.postMessage({ type: 'logout' });
    this.signOut('logout');
  }

  async reloadMe(): Promise<Me | null> {
    if (!this.token) return null;
    try {
      const me = await authApi.me(this.deps.transport, this.token);
      this.setState({ status: 'authenticated', me });
      return me;
    } catch (e) {
      if (e instanceof ApiError && e.status === 401 && (await this.refresh())) return this.snapshot.me;
      return this.snapshot.me;
    }
  }

  setMe(me: Me): void {
    this.setState({ status: 'authenticated', me });
  }

  refresh(): Promise<boolean> {
    this.inflight ??= this.refreshLocked().finally(() => {
      this.inflight = null;
    });
    return this.inflight;
  }

  get reauthPending(): boolean {
    return this.snapshot.reauth === true;
  }

  async reauthLogin(login: string, password: string, remember = false): Promise<LoginResult> {
    const body = await authApi.login(this.deps.transport, login, password, remember);
    if (isChallenge(body)) return { kind: 'mfa', challenge: body };
    this.completeReauth(body);
    return { kind: 'session', pair: body };
  }

  async reauthMfa(mfaToken: string, code: string): Promise<TokenPair> {
    const pair = await authApi.loginMfa(this.deps.transport, mfaToken, code);
    this.completeReauth(pair);
    return pair;
  }

  cancelReauth(): void {
    if (!this.reauthPending) return;
    this.signOut('expired');
  }

  private completeReauth(pair: TokenPair): void {
    if (pair.user.id !== this.snapshot.me?.id) {
      void authApi.logout(this.deps.transport).catch(() => undefined);
      throw new ApiError(403, { code: 'wrong_account' } as never);
    }
    this.adopt(pair, true);
    this.flushReauth(true);
  }

  private flushReauth(ok: boolean): void {
    const waiters = this.reauthWaiters;
    this.reauthWaiters = [];
    for (const resolve of waiters) resolve(ok);
  }

  private awaitReauth(): Promise<boolean> {
    return new Promise((resolve) => this.reauthWaiters.push(resolve));
  }

  async authorizedFetch(input: string, init: RequestInit = {}): Promise<Response> {
    if (this.reauthPending && !(await this.awaitReauth())) return new Response(JSON.stringify({ code: 'unauthorized' }), { status: 401, headers: { 'Content-Type': 'application/json' } });
    if (this.token && this.deps.now() >= this.expiresAt) await this.refresh();
    const send = () => {
      const headers = new Headers(init.headers);
      if (this.token) headers.set('Authorization', `Bearer ${this.token}`);
      return this.deps.transport.fetch(input, { ...init, headers, credentials: 'omit' });
    };
    const response = await send();
    if (response.status === 403 && this.token && (await this.refusedByGrade(response))) {
      this.signOut('grade_refused');
      return response;
    }
    if (response.status !== 401 || !this.token) return response;
    const code = await response
      .clone()
      .json()
      .then((b: { code?: string }) => b.code)
      .catch(() => undefined);
    if (code !== 'token_expired' && code !== 'unauthorized') return response;
    if (!(await this.refresh())) {
      if (this.reauthPending && (await this.awaitReauth())) return send();
      return response;
    }
    return send();
  }

  private refusedByGrade(response: Response): Promise<boolean> {
    return response
      .clone()
      .json()
      .then((b: { code?: string; required_grade?: string }) => b.code === 'grade_insufficient' && b.required_grade === 'confirmed_observer')
      .catch(() => false);
  }

  dispose(): void {
    if (this.timer !== null) this.deps.clearTimer(this.timer);
    this.deps.channel?.close();
  }

  private async refreshLocked(): Promise<boolean> {
    const run = async () => {
      try {
        const pair = await authApi.refresh(this.deps.transport);
        this.adopt(pair, false);
        return true;
      } catch (e) {
        if (e instanceof ApiError && (e.status === 0 || e.status === 502 || e.status === 503 || e.status === 504)) {
          if (this.snapshot.status === 'unknown') this.setState({ status: 'anonymous', me: null });
          return false;
        }
        if (isGradeRefusal(e)) {
          this.signOut('grade_refused');
          return false;
        }
        const wasSignedIn = this.snapshot.status === 'authenticated';
        if (wasSignedIn && this.deps.hasUnsavedWork?.()) {
          this.enterReauth();
          return false;
        }
        this.signOut(wasSignedIn ? 'expired' : 'logout', !wasSignedIn);
        return false;
      }
    };
    const locks = this.deps.locks;
    return locks ? locks.request(LOCK_NAME, run) : run();
  }

  adopt(pair: TokenPair, announce = false): void {
    const previous = this.snapshot.me?.id;
    this.token = pair.access_token;
    this.expiresAt = this.deps.now() + pair.expires_in * 1000;
    this.schedule(pair.expires_in);
    if (previous && previous !== pair.user.id) clearUserStorage(globalThis.localStorage ?? null);
    this.setState({ status: 'authenticated', me: pair.user });
    if (announce) this.deps.channel?.postMessage({ type: 'login', userId: pair.user.id });
  }

  private schedule(expiresIn: number): void {
    if (this.timer !== null) this.deps.clearTimer(this.timer);
    this.timer = this.deps.setTimer(() => {
      this.timer = null;
      void this.refresh();
    }, Math.max(1000, expiresIn * 1000 * REFRESH_AT));
  }

  private async onMessage(message: Message): Promise<void> {
    if (message.type === 'logout') {
      this.signOut('other_tab');
      return;
    }
    if (message.type === 'login' && message.userId !== this.snapshot.me?.id) {
      if (this.snapshot.me) this.signOut('other_tab');
      await this.refresh();
    }
  }

  private enterReauth(): void {
    this.token = null;
    this.expiresAt = 0;
    if (this.timer !== null) this.deps.clearTimer(this.timer);
    this.timer = null;
    this.setState({ status: 'authenticated', me: this.snapshot.me, reauth: true });
  }

  private signOut(reason: SignOutReason, silent = false): void {
    const wasSignedIn = this.snapshot.status === 'authenticated';
    this.token = null;
    this.expiresAt = 0;
    if (this.timer !== null) this.deps.clearTimer(this.timer);
    this.timer = null;
    this.flushReauth(false);
    if (wasSignedIn) clearUserStorage(globalThis.localStorage ?? null);
    this.setState({ status: 'anonymous', me: null });
    if ((wasSignedIn && !silent) || reason === 'grade_refused') this.deps.onSignedOut?.(reason);
  }

  private setState(next: SessionSnapshot): void {
    this.snapshot = next;
    this.deps.onChange?.(next);
  }
}
