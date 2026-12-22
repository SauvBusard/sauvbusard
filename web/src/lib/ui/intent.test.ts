import { describe, expect, it } from 'vitest';
import { intentOfKey, settleIntent } from './intent';

describe('intentOfKey', () => {
  it('maps e and Delete', () => {
    expect(intentOfKey('e')).toBe('edit');
    expect(intentOfKey('Delete')).toBe('trash');
    expect(intentOfKey('j')).toBeNull();
  });
});

describe('settleIntent', () => {
  it('waits while the record is loading', () => {
    expect(settleIntent('edit', null, false)).toBe('wait');
    expect(settleIntent('trash', null, false)).toBe('wait');
  });
  it('drops when loading failed', () => {
    expect(settleIntent('edit', null, true)).toBe('drop');
  });
  it('runs when permitted once ready', () => {
    expect(settleIntent('edit', { edit: true, trash: false }, false)).toBe('run');
    expect(settleIntent('trash', { edit: true, trash: false }, false)).toBe('drop');
  });
});
