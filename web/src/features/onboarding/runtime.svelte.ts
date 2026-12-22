import { tick } from 'svelte';
import { isTypingTarget, matchesCombo } from '../../lib/ui/keys';
import type { ChapterId } from './catalog';
import { chapterDef, routeAt, stepsFor, type ChapterDef, type Env, type StepDef } from './chapters';
import { lerpBox, needsScroll, padBox, place, radiusOf, sameBox, visibleBox, type Box, type Placement, type Size } from './geometry';
import { commandFor, consumesArrows } from './keys';
import { pathOf, routeMatches, selectorsOf, firstVisible, waitForTarget } from './targets';

export interface RuntimeHost {
  path: () => string;
  navigate: (to: string) => void;
  env: () => Env;
  modalOpen: () => boolean;
  unsavedWork: () => boolean;
  persistStep: (chapter: ChapterId, step: number, origin: string, queue: ChapterId[]) => void;
  persistPause: () => void;
  persistFinish: () => ChapterId | null;
  notify: (message: string) => void;
}

const PAD = 6;
const GAP = 14;
const MARGIN = 12;
const TWEEN_MS = 220;
const SAVE_KEYS = ['Mod+Enter', 'Mod+Shift+Enter'];
const SAVE_BUTTONS = '[data-testid="entry.obs.save"], [data-testid="entry.obs.save_new"], [data-testid="entry.nest.save"], [data-testid="entry.nest.save_new"]';
const ENTRY_FORMS = '[data-testid="entry.obs.screen"], [data-testid="entry.nest.screen"]';

const toBox = (r: DOMRect): Box => ({ x: r.left, y: r.top, w: r.width, h: r.height });

function isShown(el: Element): boolean {
  const r = el.getBoundingClientRect();
  if (r.width === 0 || r.height === 0) return false;
  const style = getComputedStyle(el);
  return style.visibility !== 'hidden' && style.display !== 'none';
}

function clipsOf(el: Element): Box[] {
  const clips: Box[] = [];
  for (let node = el.parentElement; node && node !== document.body; node = node.parentElement) {
    const style = getComputedStyle(node);
    if (/(auto|scroll|hidden|clip)/.test(style.overflowX + style.overflowY)) clips.push(toBox(node.getBoundingClientRect()));
  }
  return clips;
}

function reducedMotion(): boolean {
  return getComputedStyle(document.documentElement).getPropertyValue('--dur-panel').trim() === '0ms';
}

function valueOf(el: Element | null): string {
  if (!el) return '';
  const field = el.matches('input, textarea, select') ? el : el.querySelector('input, textarea, select');
  return field instanceof HTMLInputElement || field instanceof HTMLTextAreaElement || field instanceof HTMLSelectElement ? field.value : '';
}

export class TourRuntime {
  chapter = $state<ChapterDef | null>(null);
  steps = $state<StepDef[]>([]);
  index = $state(0);
  phase = $state<'idle' | 'locating' | 'shown'>('idle');
  hole = $state<Box | null>(null);
  radius = $state(PAD);
  placement = $state<Placement | null>(null);
  popSize = $state<Size>({ w: 0, h: 0 });
  view = $state<Size>({ w: 0, h: 0 });
  notice = $state<string | null>(null);
  hidden = $state(false);

  popover: HTMLElement | null = null;
  private pendingFocus: StepDef | null = null;
  private element: HTMLElement | null = null;
  private origin = '/';
  private queue: ChapterId[] = [];
  private seq = 0;
  private dir = 1;
  private frame = 0;
  private goal: Box | null = null;
  private from: Box | null = null;
  private tweenStart = 0;
  private baseline = '';
  private modalSeen = false;
  private expected: string | null = null;
  private cancelWait: (() => void) | null = null;
  private returnFocus: Element | null = null;
  private detach: (() => void) | null = null;

  constructor(private host: RuntimeHost) {}

  get step(): StepDef | null {
    return this.chapter ? (this.steps[this.index] ?? null) : null;
  }

  get running(): boolean {
    return this.chapter !== null;
  }

  get practice(): boolean {
    return this.chapter?.practice === true;
  }

  start(id: ChapterId, opts: { step?: number; origin?: string; queue?: ChapterId[] } = {}): boolean {
    const def = chapterDef(id);
    const steps = stepsFor(def, this.host.env());
    if (!steps.length) return false;
    const first = steps.find((s) => s.route)?.route;
    if (!this.chapter && first && !routeMatches(first, this.host.path()) && this.host.unsavedWork()) {
      this.host.notify('Enregistrez ou annulez la saisie en cours avant de lancer ce tutoriel.');
      return false;
    }
    if (!this.chapter) {
      this.returnFocus ??= document.activeElement;
      this.attach();
    }
    this.chapter = def;
    this.steps = steps;
    this.origin = opts.origin ?? this.host.path();
    this.queue = opts.queue ?? [];
    this.dir = 1;
    void this.show(Math.min(opts.step ?? 0, steps.length - 1));
    return true;
  }

  next(): void {
    if (!this.chapter) return;
    this.dir = 1;
    if (this.index >= this.steps.length - 1) this.complete();
    else void this.show(this.index + 1);
  }

  prev(): void {
    if (!this.chapter || this.index === 0) return;
    this.dir = -1;
    void this.show(this.index - 1);
  }

  advanceFromButton(): void {
    const step = this.step;
    if (step?.onNext === 'click' && this.element?.isConnected && !this.actionDone(step)) {
      this.dir = 1;
      this.element.click();
      if (step.action?.kind === 'appear' || step.action?.kind === 'route') return;
    }
    this.next();
  }

  close(): void {
    if (!this.chapter) return;
    const practice = this.practice;
    this.host.persistPause();
    this.teardown();
    if (practice) this.leavePractice();
    this.restoreFocus();
  }

  pauseForNavigation(): void {
    if (!this.chapter) return;
    this.host.persistPause();
    this.teardown();
    this.returnFocus = null;
    this.host.notify('Visite en pause : reprenez-la depuis Aide et tutoriels (touche h).');
  }

  onPath(path: string): void {
    if (!this.chapter) return;
    if (this.expected && pathOf(this.expected) === path) {
      this.expected = null;
      return;
    }
    const step = this.step;
    if (step?.action?.kind === 'route' && routeMatches(step.action.pattern, path)) {
      this.next();
      return;
    }
    const at = routeAt(this.steps, this.index);
    if (at && !routeMatches(at, path) && !(step?.route && this.phase === 'locating')) this.pauseForNavigation();
  }

  onModals(testids: string[]): void {
    if (!this.chapter) return;
    this.hidden = testids.length > 0;
    const action = this.step?.action;
    if (action?.kind !== 'modal') return;
    if (testids.includes(action.testid)) this.modalSeen = true;
    else if (this.modalSeen) {
      this.modalSeen = false;
      void tick().then(() => this.next());
    }
  }

  private complete(): void {
    const practice = this.practice;
    const def = this.chapter;
    const origin = this.origin;
    const next = this.host.persistFinish();
    this.teardown();
    if (practice) this.leavePractice();
    else if (def?.returnOnEnd && origin !== this.host.path()) this.host.navigate(origin);
    if (next) {
      this.start(next, { origin, queue: this.queue.filter((q) => q !== next) });
      return;
    }
    this.restoreFocus();
    if (def) this.host.notify(`Tutoriel « ${def.title} » terminé. Rejouez-le depuis Aide et tutoriels.`);
  }

  private leavePractice(): void {
    const target = /^\/(observations\/(nouvelle|serie)|nids\/nouveau)/.test(this.origin) ? '/carte' : this.origin;
    if (this.host.path() !== target) this.host.navigate(target);
  }

  private restoreFocus(): void {
    const el = this.returnFocus;
    this.returnFocus = null;
    if (el instanceof HTMLElement && el.isConnected && el !== document.body) el.focus({ preventScroll: true });
    else document.querySelector<HTMLElement>('main h1, #contenu')?.focus({ preventScroll: true });
  }

  private teardown(): void {
    this.seq++;
    this.cancelWait?.();
    this.cancelWait = null;
    cancelAnimationFrame(this.frame);
    this.detach?.();
    this.detach = null;
    this.chapter = null;
    this.steps = [];
    this.phase = 'idle';
    this.element = null;
    this.hole = null;
    this.goal = null;
    this.placement = null;
    this.notice = null;
    this.hidden = false;
    this.expected = null;
  }

  private actionDone(step: StepDef): boolean {
    const action = step.action;
    if (!action) return false;
    if (action.kind === 'appear') return firstVisible(selectorsOf(action.selector), (s) => [...document.querySelectorAll(s)], isShown) !== null;
    if (action.kind === 'change') return valueOf(this.element) !== this.baseline;
    if (action.kind === 'route') return routeMatches(action.pattern, this.host.path());
    return false;
  }

  private async show(i: number): Promise<void> {
    const token = ++this.seq;
    this.cancelWait?.();
    this.cancelWait = null;
    this.index = i;
    this.phase = 'locating';
    this.notice = null;
    this.modalSeen = false;
    this.element = null;
    const step = this.steps[i]!;
    this.host.persistStep(this.chapter!.id, i, this.origin, this.queue);
    if (step.route && !routeMatches(step.route, this.host.path())) {
      if (!this.practice && this.host.unsavedWork()) {
        this.host.notify('Enregistrez ou annulez la saisie en cours pour continuer la visite.');
        this.close();
        return;
      }
      this.expected = step.route;
      this.host.navigate(step.route);
    }
    if (!step.target) {
      this.reveal(step, null);
      return;
    }
    const selectors = selectorsOf(step.target);
    const screen = step.screen ? selectorsOf(step.screen) : null;
    const at = routeAt(this.steps, i);
    const wait = waitForTarget<HTMLElement>({
      find: () => firstVisible(selectors, (s) => [...document.querySelectorAll<HTMLElement>(s)], isShown),
      settled: () => {
        if (at && !routeMatches(at, this.host.path())) return false;
        if (document.querySelector('[data-testid="app.loading"], main .skeleton, main [aria-busy="true"]')) return false;
        return screen ? screen.some((s) => document.querySelector(s)) : document.querySelector('main h1') !== null;
      },
      watch: (notify) => {
        const observer = new MutationObserver(notify);
        observer.observe(document.body, { childList: true, subtree: true });
        return () => observer.disconnect();
      },
      later: (fn, ms) => {
        const t = setTimeout(fn, ms);
        return () => clearTimeout(t);
      },
    });
    this.cancelWait = wait.cancel;
    const el = await wait.promise;
    if (token !== this.seq) return;
    this.cancelWait = null;
    if (!el) {
      const nextIndex = i + this.dir;
      if (nextIndex >= 0 && nextIndex < this.steps.length) void this.show(nextIndex);
      else if (this.dir > 0) this.complete();
      else {
        this.dir = 1;
        void this.show(i + 1);
      }
      return;
    }
    this.reveal(step, el);
  }

  private reveal(step: StepDef, el: HTMLElement | null): void {
    this.element = el;
    this.baseline = valueOf(el);
    if (el) {
      const rect = toBox(el.getBoundingClientRect());
      const view = { w: window.innerWidth, h: window.innerHeight };
      if (needsScroll(rect, visibleBox(rect, clipsOf(el), view), view)) el.scrollIntoView({ block: 'center', inline: 'nearest', behavior: reducedMotion() ? 'auto' : 'smooth' });
      this.radius = radiusOf(getComputedStyle(el).borderTopLeftRadius, PAD, { w: rect.w + PAD * 2, h: rect.h + PAD * 2 });
    }
    this.phase = 'shown';
    cancelAnimationFrame(this.frame);
    this.frame = requestAnimationFrame(this.loop);
    this.pendingFocus = step;
  }

  private focusStep(step: StepDef): void {
    this.pendingFocus = null;
    const el = this.element;
    const field = step.focus === 'target' ? el?.querySelector<HTMLElement>('input, textarea, select') ?? (el?.matches('input, textarea, select') ? el : null) : null;
    if (field) field.focus({ preventScroll: true });
    else this.popover?.querySelector<HTMLElement>('h2')?.focus({ preventScroll: true });
  }

  private loop = (now: number): void => {
    if (!this.chapter) return;
    this.frame = requestAnimationFrame(this.loop);
    const view = { w: window.innerWidth, h: window.innerHeight };
    if (view.w !== this.view.w || view.h !== this.view.h) this.view = view;
    const step = this.step;
    if (!step || this.phase !== 'shown') return;
    if (this.element && !this.element.isConnected) {
      void this.show(this.index);
      return;
    }
    const polled = step.action?.kind === 'appear' || step.action?.kind === 'change';
    if (polled && this.actionDone(step) && !(step.action?.kind === 'change' && this.element?.contains(document.activeElement))) {
      this.next();
      return;
    }
    let goal: Box | null = null;
    if (this.element) {
      const rect = toBox(this.element.getBoundingClientRect());
      const visible = visibleBox(padBox(rect, PAD), clipsOf(this.element).map((c) => padBox(c, PAD)), view);
      goal = visible;
    }
    if (!sameBox(goal, this.goal)) {
      this.from = this.hole && goal ? { ...this.hole } : null;
      this.goal = goal;
      this.tweenStart = now;
    }
    const t = reducedMotion() || !this.from ? 1 : (now - this.tweenStart) / TWEEN_MS;
    const shown = goal && this.from && t < 1 ? lerpBox(this.from, goal, t) : goal;
    if (!sameBox(shown, this.hole, 0.1)) this.hole = shown;
    const next = this.popSize.w ? place(goal, this.popSize, view, { gap: GAP, margin: MARGIN, arrowInset: 18, prefer: step.prefer }) : null;
    const p = this.placement;
    if (!next || !p || next.x !== p.x || next.y !== p.y || next.side !== p.side || next.arrow !== p.arrow) this.placement = next;
    if (this.pendingFocus === step && p) this.focusStep(step);
  };

  private attach(): void {
    const onKey = (e: KeyboardEvent) => {
      const step = this.step;
      if (!step || e.defaultPrevented) return;
      if (this.practice && SAVE_KEYS.some((k) => matchesCombo(e, k))) {
        e.preventDefault();
        e.stopImmediatePropagation();
        this.practiceSave();
        return;
      }
      if (step.action?.kind === 'key' && this.phase === 'shown' && step.action.combos.some((k) => matchesCombo(e, k)) && !isTypingTarget(e.target)) {
        void tick().then(() => this.next());
        return;
      }
      if (this.hidden) return;
      const active = document.activeElement;
      const inPopover = !!this.popover && !!active && this.popover.contains(active);
      const command = commandFor(e, {
        inPopover,
        onControl: !!active && active.matches('button, a[href], input, select, textarea, [role="button"]'),
        typing: isTypingTarget(active),
        arrowConsumer: consumesArrows(active),
        modalOpen: this.host.modalOpen(),
        idle: !active || active === document.body || active === document.documentElement,
      });
      if (!command) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (command === 'next') this.advanceFromButton();
      else if (command === 'prev') this.prev();
      else this.close();
    };
    const onClick = (e: MouseEvent) => {
      const target = e.target instanceof Element ? e.target : null;
      if (!target) return;
      if (this.practice && target.closest(SAVE_BUTTONS)) {
        e.preventDefault();
        e.stopImmediatePropagation();
        this.practiceSave();
        return;
      }
      const step = this.step;
      if (step?.action?.kind === 'click' && this.element?.contains(target)) void tick().then(() => this.next());
    };
    const onSubmit = (e: SubmitEvent) => {
      if (!this.practice || !(e.target instanceof Element) || !e.target.matches(ENTRY_FORMS)) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      this.practiceSave();
    };
    const onUnload = (e: BeforeUnloadEvent) => {
      if (this.practice) e.stopImmediatePropagation();
    };
    window.addEventListener('keydown', onKey, true);
    document.addEventListener('click', onClick, true);
    document.addEventListener('submit', onSubmit, true);
    window.addEventListener('beforeunload', onUnload, true);
    this.detach = () => {
      window.removeEventListener('keydown', onKey, true);
      document.removeEventListener('click', onClick, true);
      document.removeEventListener('submit', onSubmit, true);
      window.removeEventListener('beforeunload', onUnload, true);
    };
  }

  private practiceSave(): void {
    if (this.step?.action?.kind === 'save') this.next();
    else this.notice = 'Exercice : l’enregistrement est simulé, rien n’est envoyé.';
  }
}
