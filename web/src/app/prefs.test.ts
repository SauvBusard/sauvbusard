import { describe, expect, it } from 'vitest';
import { prefs, setSidebarCollapsed, sidebarCollapsed } from './prefs.svelte';

describe('sidebar state', () => {
  it('follows the width until the user has chosen', () => {
    expect(sidebarCollapsed(false, false, '')).toBe(false);
    expect(sidebarCollapsed(false, true, '')).toBe(true);
  });

  it('keeps an explicit choice at every desktop width', () => {
    for (const compact of [false, true]) {
      expect(sidebarCollapsed(false, compact, '0')).toBe(false);
      expect(sidebarCollapsed(false, compact, '1')).toBe(true);
    }
  });

  it('never collapses to a rail on phones', () => {
    for (const choice of ['', '0', '1'] as const) expect(sidebarCollapsed(true, true, choice)).toBe(false);
  });

  it('records the choice only when toggled', () => {
    expect(prefs.sidebar).toBe('');
    setSidebarCollapsed(false);
    expect(prefs.sidebar).toBe('0');
    setSidebarCollapsed(true);
    expect(prefs.sidebar).toBe('1');
  });
});
