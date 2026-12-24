import { beforeEach, describe, expect, it, vi } from 'vitest';
import { csvUrl } from './api';
import type { Me } from '../../lib/session/types';
import { canSeeEffort } from './access';
import { dayCount, duplicateMessage, rowTotals, seasonLine, yearsFrom } from './logic';

describe('field day lists', () => {
  beforeEach(() => {
    vi.stubGlobal('window', { location: { origin: 'http://site.test' } });
  });

  it('builds the CSV link for the member and for the effort page', () => {
    const mine = new URL(csvUrl({ mine: true }));
    expect(mine.pathname.endsWith('/exports/field-days.csv')).toBe(true);
    expect(mine.searchParams.get('mine')).toBe('true');
    expect(mine.searchParams.has('year')).toBe(false);
    const effort = new URL(csvUrl({ year: 2026, sectorId: 's-1' }));
    expect(effort.searchParams.get('year')).toBe('2026');
    expect(effort.searchParams.get('sector_id')).toBe('s-1');
    expect(effort.searchParams.has('mine')).toBe(false);
  });

  it('formats the season totals line', () => {
    expect(seasonLine(2026, { days: 1, km: 52, minutes: 270 })).toBe('2026 : 1 journée · 52 km · 4,5 h');
    expect(seasonLine(2025, { days: 12, km: 1234, minutes: 5400 })).toMatch(/^2025 : 12 journées · 1\s234 km · 90 h$/);
  });

  it('does not count a passenger’s km', () => {
    expect(dayCount({ mode: 'carpool_passenger', km: 40 } as never)).toBe('0 km compté sur 40');
    expect(dayCount({ mode: 'car', km: 52 } as never)).toBe('52 km');
  });

  it('words the duplicate error', () => {
    expect(duplicateMessage('15/06/2026')).toBe('Vous avez déjà une journée le 15/06/2026.');
  });

  it('formats one row of the effort table', () => {
    const row = { year: 2026, sector_id: null, sector_name: null, days: 3, km: 135, hours: 14.5, volunteers: 2, employees: 1, volunteer_days: 2, employee_days: 1, days_8h: 1.8 };
    expect(rowTotals(row)).toEqual(['3', '135', '14,5', '1,8', '2', '1', '2', '1']);
  });

  it('lists the seasons newest first and always the current one', () => {
    expect(yearsFrom(2026, [{ year: 2024 }, { year: null }, { year: 2025 }])).toEqual([2026, 2025, 2024]);
    expect(yearsFrom(2026, [])).toEqual([2026]);
  });
});

describe('effort page access', () => {
  const me = (role: Me['role'], sectors: string[] = []) => ({ role, coordinator_sector_ids: sectors }) as unknown as Me;

  it('opens to sector responsibles and data managers only', () => {
    expect(canSeeEffort(null)).toBe(false);
    expect(canSeeEffort(me('observer', ['s1']))).toBe(false);
    expect(canSeeEffort(me('confirmed_observer'))).toBe(false);
    expect(canSeeEffort(me('confirmed_observer', ['s1']))).toBe(true);
    expect(canSeeEffort(me('data_manager'))).toBe(true);
    expect(canSeeEffort(me('admin'))).toBe(true);
  });
});
