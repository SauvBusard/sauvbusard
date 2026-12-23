import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  BATCH_LIMIT,
  BATCH_WINDOW_MS,
  Mutator,
  collectionsOf,
  conflictRows,
  describeFailure,
  MFA_REQUIRED,
  inverseOf,
  type BatchOperation,
  type BatchResult,
  type MutatorDeps,
} from './mutations';

const op = (id: string, over: Partial<BatchOperation> = {}): BatchOperation => ({ op: 'update', type: 'observation', id, if_match: 'v1', changes: { count: 2 }, ...over });
const applied = (id: string, index: number, record: Record<string, unknown> = { updated_at: 'v2' }): BatchResult => ({ index, id, status: 'applied', record });

function rig(send?: MutatorDeps['send'], online = true) {
  const sent: BatchOperation[][] = [];
  const calls = { invalidated: [] as string[], success: [] as { label: string; undo: (() => void) | null }[], failures: [] as string[], changes: 0 };
  const deps: MutatorDeps = {
    send:
      send ??
      (async (operations) => {
        sent.push(operations);
        return operations.map((o, index) => applied(o.id, index));
      }),
    invalidate: async (c) => void calls.invalidated.push(c),
    schedule: (fn, ms) => setTimeout(fn, ms),
    isOnline: () => online,
    offlineError: () => new Error('offline'),
    notifySuccess: (label, undo) => void calls.success.push({ label, undo }),
    notifyFailure: (m) => void calls.failures.push(m),
    onChange: () => void calls.changes++,
  };
  return { m: new Mutator(deps), sent, calls };
}

beforeEach(() => vi.useFakeTimers());
afterEach(() => vi.useRealTimers());

const settle = () => vi.advanceTimersByTimeAsync(BATCH_WINDOW_MS + 1);

describe('batching', () => {
  it('groups mutations issued within the window into a single POST /batch and splits results back', async () => {
    const { m, sent } = rig();
    const a = m.mutate([op('a'), op('b')]);
    const b = m.mutate([op('c')]);
    await settle();
    const [ra, rb] = await Promise.all([a, b]);
    expect(sent).toHaveLength(1);
    expect(sent[0]!.map((o) => o.id)).toEqual(['a', 'b', 'c']);
    expect(ra.map((r) => [r.id, r.index])).toEqual([['a', 0], ['b', 1]]);
    expect(rb.map((r) => [r.id, r.index])).toEqual([['c', 0]]);
  });

  it('splits more than 200 operations into several requests, in order', async () => {
    const { m, sent } = rig();
    const ops = Array.from({ length: BATCH_LIMIT + 50 }, (_, i) => op(`id${i}`));
    const p = m.mutate(ops);
    await settle();
    const results = await p;
    expect(sent.map((s) => s.length)).toEqual([BATCH_LIMIT, 50]);
    expect(results).toHaveLength(BATCH_LIMIT + 50);
    expect(results[BATCH_LIMIT + 5]!.id).toBe(`id${BATCH_LIMIT + 5}`);
    expect(results[BATCH_LIMIT + 5]!.index).toBe(BATCH_LIMIT + 5);
  });

  it('invalidates the collections touched by the operations', async () => {
    const { m, calls } = rig();
    const p = m.mutate([op('a', { type: 'nest_visit' })]);
    await settle();
    await p;
    expect(new Set(calls.invalidated)).toEqual(new Set(collectionsOf([op('a', { type: 'nest_visit' })])));
    expect(calls.invalidated).toContain('nests');
  });
});

describe('optimistic updates', () => {
  it('keeps the optimistic change on success and rolls back on a request failure, rethrowing', async () => {
    const rollback = vi.fn();
    const ok = rig();
    const p1 = ok.m.mutate([op('a')], { optimistic: () => rollback });
    await settle();
    await p1;
    expect(rollback).not.toHaveBeenCalled();

    const ko = rig(async () => {
      throw new Error('network');
    });
    const p2 = ko.m.mutate([op('a')], { optimistic: () => rollback });
    p2.catch(() => {});
    await settle();
    await expect(p2).rejects.toThrow('network');
    expect(rollback).toHaveBeenCalledTimes(1);
  });

  it('rolls back and reports per-item failures', async () => {
    const rollback = vi.fn();
    const { m, calls } = rig(async (ops) => ops.map((o, index) => ({ index, id: o.id, status: index === 0 ? 'forbidden' : 'applied' }) as BatchResult));
    const p = m.mutate([op('a'), op('b')], { optimistic: () => rollback });
    await settle();
    await p;
    expect(rollback).toHaveBeenCalledTimes(1);
    expect(calls.failures).toEqual(['Modification non autorisée.']);
  });

  it('tells an admin without a 2FA session why trashing someone else is refused', async () => {
    const { m, calls } = rig(async (ops) => ops.map((o, index) => ({ index, id: o.id, status: 'forbidden', error: { code: index === 0 ? 'mfa_enrolment_required' : 'forbidden' } }) as BatchResult));
    const p = m.mutate([op('a', { op: 'delete', changes: undefined, if_match: undefined }), op('b', { op: 'delete', changes: undefined, if_match: undefined })]);
    await settle();
    await p;
    expect(calls.failures).toEqual([MFA_REQUIRED, 'Modification non autorisée.']);
    expect(MFA_REQUIRED).toContain('Double authentification requise');
  });

  it('refuses to write while offline without touching the interface', async () => {
    const optimistic = vi.fn(() => () => {});
    const { m, sent } = rig(undefined, false);
    await expect(m.mutate([op('a')], { optimistic })).rejects.toThrow('offline');
    expect(optimistic).not.toHaveBeenCalled();
    expect(sent).toHaveLength(0);
  });
});

describe('undo', () => {
  it('pushes an undo entry and the toast undo runs the inverse operations', async () => {
    const { m, sent, calls } = rig();
    const inverse = [op('a', { changes: { count: 1 }, if_match: 'v2' })];
    const p = m.mutate([op('a')], { undo: inverse, label: 'Effectif modifié' });
    await settle();
    await p;
    expect(m.undoStack).toHaveLength(1);
    expect(calls.success[0]!.label).toBe('Effectif modifié');
    calls.success[0]!.undo!();
    await settle();
    expect(sent[1]).toEqual(inverse);
    expect(m.undoStack).toHaveLength(0);
  });

  it('computes the inverse from the results (new version for if_match) and Ctrl+Z pops the latest first', async () => {
    const { m, sent } = rig();
    const previous = { count: 1 };
    const spec = (results: BatchResult[]) => [inverseOf(op('a'), previous, results[0])!];
    const first = m.mutate([op('a')], { undo: spec, label: 'un' });
    await settle();
    await first;
    const second = m.mutate([op('b', { type: 'nest' })], { undo: [{ op: 'restore', type: 'nest', id: 'b' }], label: 'deux' });
    await settle();
    await second;
    expect(m.undoStack.map((e) => e.label)).toEqual(['un', 'deux']);
    const u1 = m.undo();
    await settle();
    expect(await u1).toBe(true);
    expect(sent.at(-1)).toEqual([{ op: 'restore', type: 'nest', id: 'b' }]);
    const u2 = m.undo();
    await settle();
    expect(await u2).toBe(true);
    expect(sent.at(-1)).toEqual([{ op: 'update', type: 'observation', id: 'a', if_match: 'v2', changes: { count: 1 } }]);
    expect(await m.undo()).toBe(false);
  });

  it('records nothing when the operation failed', async () => {
    const { m } = rig(async (ops) => ops.map((o, index) => ({ index, id: o.id, status: 'invalid' }) as BatchResult));
    const p = m.mutate([op('a')], { undo: [op('a')], label: 'x' });
    await settle();
    await p;
    expect(m.undoStack).toHaveLength(0);
  });

  it('keeps at most 20 entries', async () => {
    const { m } = rig();
    for (let i = 0; i < 25; i++) {
      const p = m.mutate([op(`a${i}`)], { undo: [op(`a${i}`)], label: `n${i}` });
      await settle();
      await p;
    }
    expect(m.undoStack).toHaveLength(20);
    expect(m.undoStack[0]!.label).toBe('n5');
  });

  it('builds inverses for delete, restore, create and update', () => {
    expect(inverseOf(op('a', { op: 'delete' }), undefined, undefined)).toEqual({ op: 'restore', type: 'observation', id: 'a' });
    expect(inverseOf(op('a', { op: 'restore' }), undefined, undefined)).toEqual({ op: 'delete', type: 'observation', id: 'a' });
    expect(inverseOf(op('a', { op: 'create' }), undefined, undefined)).toEqual({ op: 'delete', type: 'observation', id: 'a' });
    expect(inverseOf(op('a'), undefined, applied('a', 0))).toBeNull();
    expect(inverseOf(op('a'), { count: null }, applied('a', 0))).toEqual({ op: 'update', type: 'observation', id: 'a', if_match: 'v2', changes: { count: null } });
    expect(inverseOf(op('a', { op: 'transition', to_status: 'located' }), {}, applied('a', 0))).toBeNull();
  });
});

describe('412 conflicts', () => {
  const stale = (id: string, index: number): BatchResult => ({
    index,
    id,
    status: 'stale',
    record: { updated_at: '2026-06-14T10:12:00.000Z', count: 5, remarks: 'autre' },
  });

  it('opens a conflict with only the differing fields, never overwrites silently, and rolls back', async () => {
    const rollback = vi.fn();
    const { m, sent } = rig(async (ops) => ops.map((o, i) => stale(o.id, i)));
    const p = m.mutate([op('a', { changes: { count: 2, remarks: 'autre' } })], { optimistic: () => rollback, labels: { count: 'Effectif' }, label: 'Effectif modifié' });
    await settle();
    await p;
    expect(rollback).toHaveBeenCalled();
    expect(m.conflicts).toHaveLength(1);
    expect(m.conflicts[0]!.rows).toEqual([{ field: 'count', label: 'Effectif', mine: 2, theirs: 5 }]);
    expect(m.conflicts[0]!.updatedAt).toBe('2026-06-14T10:12:00.000Z');
    expect(sent).toHaveLength(0);
  });

  it('"Garder la mienne" rewrites with the new version', async () => {
    const calls: BatchOperation[][] = [];
    let first = true;
    const { m } = rig(async (ops) => {
      calls.push(ops);
      if (first) {
        first = false;
        return ops.map((o, i) => stale(o.id, i));
      }
      return ops.map((o, i) => applied(o.id, i));
    });
    const p = m.mutate([op('a', { changes: { count: 2 } })]);
    await settle();
    await p;
    const keep = m.conflicts[0]!.keepMine();
    await settle();
    await keep;
    expect(calls[1]).toEqual([{ op: 'update', type: 'observation', id: 'a', if_match: '2026-06-14T10:12:00.000Z', changes: { count: 2 } }]);
    expect(m.conflicts).toHaveLength(0);
  });

  it('"Prendre l’actuelle" sends nothing and refreshes the collection', async () => {
    const { m, sent, calls } = rig(async (ops) => ops.map((o, i) => stale(o.id, i)));
    const p = m.mutate([op('a')]);
    await settle();
    await p;
    calls.invalidated.length = 0;
    m.conflicts[0]!.takeTheirs();
    await settle();
    expect(m.conflicts).toHaveLength(0);
    expect(sent).toHaveLength(0);
    expect(calls.invalidated).toContain('observations');
  });

  it('reportStale supports single-record PUT conflicts', async () => {
    const { m } = rig();
    const keepMine = vi.fn(async () => {});
    m.reportStale({ title: 'Fiche', mine: { a: 1, b: 2 }, record: { updated_at: 'v9', a: 1, b: 3 }, keepMine });
    expect(m.conflicts[0]!.rows).toEqual([{ field: 'b', label: 'b', mine: 2, theirs: 3 }]);
    await m.conflicts[0]!.keepMine();
    expect(keepMine).toHaveBeenCalledWith('v9');
  });

  it('keeps the editor pseudonym of a conflict, null when blank', () => {
    const { m } = rig();
    const keepMine = vi.fn(async () => {});
    m.reportStale({ title: 'Fiche', mine: { a: 1 }, record: { updated_at: 'v9', a: 2 }, updatedBy: 'obs_alice', keepMine });
    m.reportStale({ title: 'Fiche', mine: { a: 1 }, record: { updated_at: 'v9', a: 2, updated_by_pseudonym: '  ' }, keepMine });
    expect(m.conflicts.map((c) => c.updatedBy)).toEqual(['obs_alice', null]);
    expect(m.conflicts.map((c) => c.updatedAt)).toEqual(['v9', 'v9']);
    m.reportStale({ title: 'Fiche', mine: { a: 1 }, record: { updated_at: 'v9', a: 2 }, updatedAt: '2026-12-22T09:00:00Z', keepMine });
    expect(m.conflicts[2]!.updatedAt).toBe('2026-12-22T09:00:00Z');
  });

  it('conflictRows compares structurally', () => {
    expect(conflictRows({ moves: [1, 2], x: null }, { moves: [1, 2] })).toEqual([]);
  });
});

describe('failures', () => {
  it('describes failures with the server detail when present', () => {
    expect(describeFailure({ index: 0, id: 'a', status: 'invalid', error: { code: 'validation', detail: 'Effectif trop grand' } })).toBe('Effectif trop grand');
    expect(describeFailure({ index: 0, id: 'a', status: 'not_found' })).toContain('introuvable');
    expect(describeFailure(applied('a', 0))).toBe('');
  });

  it('reset clears undo stack and conflicts (sign-out)', async () => {
    const { m } = rig();
    const p = m.mutate([op('a')], { undo: [op('a')], label: 'x' });
    await settle();
    await p;
    m.reset();
    expect(m.undoStack).toHaveLength(0);
  });
});

describe('describeFailure language', () => {
  it('never shows an English server detail', () => {
    expect(describeFailure({ index: 0, id: 'a', status: 'invalid', error: { code: 'validation', detail: 'at most 512 characters' } })).toBe('512 caractères au plus.');
    expect(describeFailure({ index: 0, id: 'a', status: 'forbidden', error: { code: 'forbidden', detail: 'terms_required' } })).toBe('Valeur invalide.');
  });
});
