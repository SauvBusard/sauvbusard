import type { ChapterId, ChapterMeta } from './catalog';

export type TaskId = 'basics' | 'palette' | 'panel' | 'record' | 'sql' | 'mfa';
export type ChapterStatus = 'new' | 'progress' | 'done';

export interface Active {
  chapter: ChapterId;
  step: number;
  origin: string;
  queue: ChapterId[];
}

export interface Stored {
  schema: 1;
  seen: number;
  welcomed: boolean;
  pendingWelcomed: boolean;
  chapters: Partial<Record<ChapterId, { status: 'progress' | 'done'; step: number }>>;
  active: Active | null;
  tasks: TaskId[];
  dismissed: boolean;
  celebrated: boolean;
}

export const STORE_PREFIX = 'sb.tour.';
export const AUTO_KEY = 'sb.tour.auto';

const CHAPTER_IDS: ChapterId[] = ['basics', 'entry', 'map', 'nests', 'analysis', 'account', 'admin'];
const TASK_IDS: TaskId[] = ['basics', 'palette', 'panel', 'record', 'sql', 'mfa'];

export function emptyStore(): Stored {
  return { schema: 1, seen: 0, welcomed: false, pendingWelcomed: false, chapters: {}, active: null, tasks: [], dismissed: false, celebrated: false };
}

export function storageKey(userId: string): string {
  let h = 0x811c9dc5;
  for (let i = 0; i < userId.length; i++) {
    h ^= userId.charCodeAt(i);
    h = Math.imul(h, 0x01000193) >>> 0;
  }
  return `${STORE_PREFIX}${h.toString(36)}`;
}

const isChapter = (v: unknown): v is ChapterId => typeof v === 'string' && (CHAPTER_IDS as string[]).includes(v);
const isStep = (v: unknown): v is number => typeof v === 'number' && Number.isInteger(v) && v >= 0 && v < 100;

export function parseStore(raw: string | null): Stored {
  const out = emptyStore();
  if (!raw) return out;
  let data: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (!parsed || typeof parsed !== 'object') return out;
    data = parsed as Record<string, unknown>;
  } catch {
    return out;
  }
  if (data.schema !== 1) return out;
  out.seen = isStep(data.seen) ? data.seen : 0;
  out.welcomed = data.welcomed === true;
  out.pendingWelcomed = data.pendingWelcomed === true;
  out.dismissed = data.dismissed === true;
  out.celebrated = data.celebrated === true;
  if (Array.isArray(data.tasks)) out.tasks = TASK_IDS.filter((t) => (data.tasks as unknown[]).includes(t));
  if (data.chapters && typeof data.chapters === 'object') {
    for (const [id, value] of Object.entries(data.chapters as Record<string, unknown>)) {
      const v = value as { status?: unknown; step?: unknown } | null;
      if (isChapter(id) && v && (v.status === 'progress' || v.status === 'done') && isStep(v.step)) out.chapters[id] = { status: v.status, step: v.step };
    }
  }
  const a = data.active as Partial<Active> | null | undefined;
  if (a && isChapter(a.chapter) && isStep(a.step) && typeof a.origin === 'string' && a.origin.startsWith('/')) {
    out.active = { chapter: a.chapter, step: a.step, origin: a.origin, queue: Array.isArray(a.queue) ? a.queue.filter(isChapter) : [] };
  }
  return out;
}

export function chapterStatus(store: Stored, id: ChapterId): ChapterStatus {
  return store.chapters[id]?.status ?? 'new';
}

export function start(store: Stored, id: ChapterId, origin: string, queue: ChapterId[] = [], step = 0): Stored {
  const previous = store.chapters[id];
  return {
    ...store,
    chapters: { ...store.chapters, [id]: { status: previous?.status === 'done' ? 'done' : 'progress', step } },
    active: { chapter: id, step, origin, queue },
  };
}

export function goto(store: Stored, step: number): Stored {
  if (!store.active) return store;
  const id = store.active.chapter;
  const previous = store.chapters[id];
  return {
    ...store,
    chapters: { ...store.chapters, [id]: { status: previous?.status === 'done' ? 'done' : 'progress', step } },
    active: { ...store.active, step },
  };
}

export function finish(store: Stored): { store: Stored; next: ChapterId | null } {
  if (!store.active) return { store, next: null };
  const { chapter, queue, origin } = store.active;
  const chapters = { ...store.chapters, [chapter]: { status: 'done' as const, step: 0 } };
  const tasks = chapter === 'basics' && !store.tasks.includes('basics') ? [...store.tasks, 'basics' as const] : store.tasks;
  const [next, ...rest] = queue;
  const done = { ...store, chapters, tasks };
  if (!next) return { store: { ...done, active: null }, next: null };
  return { store: start(done, next, origin, rest), next };
}

export function pause(store: Stored): Stored {
  return store.active ? { ...store, active: null } : store;
}

export function resumeStep(store: Stored, id: ChapterId, practice: boolean): number {
  const entry = store.chapters[id];
  return entry?.status === 'progress' && !practice ? entry.step : 0;
}

export function reset(store: Stored): Stored {
  return { ...emptyStore(), seen: store.seen };
}

export function markTask(store: Stored, task: TaskId): Stored {
  return store.tasks.includes(task) ? store : { ...store, tasks: [...store.tasks, task] };
}

export function newChapters(store: Stored, chapters: Pick<ChapterMeta, 'id' | 'since'>[]): ChapterId[] {
  if (!store.welcomed || store.seen === 0) return [];
  return chapters.filter((c) => c.since > store.seen && chapterStatus(store, c.id) === 'new').map((c) => c.id);
}

export function acknowledge(store: Stored, version: number): Stored {
  return { ...store, welcomed: true, seen: Math.max(store.seen, version) };
}

export function autoEnabled(flag: string | null, qaBuild: boolean): boolean {
  if (flag === 'off') return false;
  if (flag === 'on') return true;
  return !qaBuild;
}
