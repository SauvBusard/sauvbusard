import { describe, expect, it } from 'vitest';
import { afterRemoval, moveActive, queueAction } from './approvalsNav';

const key = (k: string, over: Partial<Record<'ctrlKey' | 'metaKey' | 'altKey' | 'shiftKey', boolean>> = {}) => ({ key: k, ctrlKey: false, metaKey: false, altKey: false, shiftKey: false, ...over });

describe('queueAction', () => {
  it('maps the queue keys', () => {
    expect(queueAction(key('a'))).toBe('approve');
    expect(queueAction(key('r'))).toBe('reject');
    expect(queueAction(key('j'))).toBe('next');
    expect(queueAction(key('ArrowUp'))).toBe('previous');
    expect(queueAction(key('x'))).toBe('toggle');
    expect(queueAction(key('c'))).toBe('view');
  });
  it('ignores modified keys and others', () => {
    expect(queueAction(key('a', { ctrlKey: true }))).toBeNull();
    expect(queueAction(key('r', { metaKey: true }))).toBeNull();
    expect(queueAction(key('z'))).toBeNull();
    expect(queueAction(key('c', { ctrlKey: true }))).toBeNull();
  });
});

describe('moveActive', () => {
  const ids = ['a', 'b', 'c'];
  it('starts at the edges', () => {
    expect(moveActive(ids, null, 'next')).toBe('a');
    expect(moveActive(ids, null, 'previous')).toBe('c');
  });
  it('clamps', () => {
    expect(moveActive(ids, 'c', 'next')).toBe('c');
    expect(moveActive(ids, 'a', 'previous')).toBe('a');
    expect(moveActive(ids, 'a', 'next')).toBe('b');
  });
  it('handles an empty list', () => {
    expect(moveActive([], null, 'next')).toBeNull();
  });
});

describe('afterRemoval', () => {
  const ids = ['a', 'b', 'c'];
  it('moves to the following row', () => {
    expect(afterRemoval(ids, ['b'], 'b')).toBe('c');
    expect(afterRemoval(ids, ['a'], 'a')).toBe('b');
  });
  it('falls back to the previous row at the end', () => {
    expect(afterRemoval(ids, ['c'], 'c')).toBe('b');
  });
  it('skips removed rows and handles empty', () => {
    expect(afterRemoval(ids, ['a', 'b'], 'a')).toBe('c');
    expect(afterRemoval(ids, ids, 'a')).toBeNull();
  });
});
