import { describe, expect, it } from 'vitest';
import { contrast } from '../../styles/contrast';
import { DARK, LIGHT } from './plot.svelte';

describe.each([['clair', LIGHT], ['sombre', DARK]] as const)('palette %s', (_name, p) => {
  it('text and muted text reach AA on the chart surface', () => {
    expect(contrast(p.text, p.surface)).toBeGreaterThanOrEqual(4.5);
    expect(contrast(p.muted, p.surface)).toBeGreaterThanOrEqual(4.5);
  });
  it('series, species, primary and weak marks reach 3:1', () => {
    for (const c of [...p.series, ...Object.values(p.species), p.primary, p.weak]) {
      expect(contrast(c, p.surface), `${c} sur ${p.surface}`).toBeGreaterThanOrEqual(3);
    }
  });
  it('the darkest sequential and ramp steps are visible, the lightest are only fills', () => {
    expect(contrast(p.dark ? p.seq[4]! : p.seq[4]!, p.surface)).toBeGreaterThanOrEqual(3);
    expect(contrast(p.ramp[p.dark ? 0 : 3]!, p.surface)).toBeGreaterThanOrEqual(3);
  });
});
