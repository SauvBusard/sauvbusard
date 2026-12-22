import { installLeaveGuard } from '../../lib/media/leaveGuard';
import { registerUnsaved } from '../../lib/session/unsaved';
import { senderBusy, senderReduce, type SenderEvent, type SenderState } from './cardLogic';
import { cardFailureMessage, uploadMembershipCard } from './membershipCard';
import type { MembershipCard } from '../../lib/session/types';

export type Uploader = (bytes: Blob, onProgress: (fraction: number) => void, signal?: AbortSignal) => Promise<MembershipCard>;

export type Guard = (active: () => boolean) => () => void;

const browserGuard: Guard = (active) => (typeof window === 'undefined' ? () => undefined : installLeaveGuard(active));

export class CardSender {
  state = $state<SenderState>({ phase: 'idle' });
  #bytes: Blob | null = null;
  #controller: AbortController | null = null;
  #upload: Uploader;
  #guard: Guard;

  constructor(upload: Uploader = (b, p, s) => uploadMembershipCard(b, p, s), guard: Guard = browserGuard) {
    this.#upload = upload;
    this.#guard = guard;
  }

  get busy(): boolean {
    return senderBusy(this.state);
  }

  get percent(): number {
    return this.state.phase === 'uploading' ? this.state.percent : this.state.phase === 'done' ? 100 : 0;
  }

  get message(): string | null {
    return this.state.phase === 'failed' ? this.state.message : null;
  }

  get canRetry(): boolean {
    return this.state.phase === 'failed' && this.#bytes !== null;
  }

  #dispatch(event: SenderEvent): void {
    this.state = senderReduce(this.state, event);
  }

  async send(bytes: Uint8Array | Blob): Promise<MembershipCard | null> {
    if (this.busy) return null;
    this.#bytes = bytes instanceof Blob ? bytes : new Blob([bytes as BlobPart], { type: 'image/jpeg' });
    return this.#run();
  }

  retry(): Promise<MembershipCard | null> {
    if (!this.canRetry || this.busy) return Promise.resolve(null);
    return this.#run();
  }

  async #run(): Promise<MembershipCard | null> {
    const controller = new AbortController();
    this.#controller = controller;
    this.state = { phase: 'idle' };
    this.#dispatch({ type: 'start' });
    const unregister = registerUnsaved(() => false, () => this.busy);
    const unguard = this.#guard(() => this.busy);
    try {
      const card = await this.#upload(this.#bytes!, (fraction) => this.#dispatch({ type: 'progress', fraction }), controller.signal);
      this.#bytes = null;
      this.#dispatch({ type: 'success' });
      return card;
    } catch (e) {
      if (controller.signal.aborted) {
        this.state = { phase: 'idle' };
        return null;
      }
      this.#dispatch({ type: 'failure', message: cardFailureMessage(e) });
      return null;
    } finally {
      unregister();
      unguard();
      if (this.#controller === controller) this.#controller = null;
    }
  }

  reset(): void {
    this.#dispatch({ type: 'reset' });
    if (this.state.phase === 'idle') this.#bytes = null;
  }

  abort(): void {
    this.#controller?.abort();
  }
}
