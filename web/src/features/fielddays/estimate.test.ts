import { describe, expect, it } from 'vitest';
import { distanceMeters, estimateKm, estimateText, EARTH_RADIUS_M } from './estimate';

const toul = { lat: 48.675, lon: 5.891 };
const nancy = { lat: 48.692, lon: 6.184 };

describe('field day km estimate', () => {
  it('uses the same earth radius as the app', () => {
    expect(EARTH_RADIUS_M).toBe(6371008.8);
    expect(Math.round(distanceMeters({ lat: 0, lon: 0 }, { lat: 0, lon: 1 }))).toBe(111195);
  });

  it('has no estimate without points', () => {
    expect(estimateKm([], toul)).toBeNull();
  });

  it('sums the legs in time order, adds the way there and back and applies the road factor', () => {
    const a = { at: '2026-06-15T08:00:00Z', ...toul };
    const b = { at: '2026-06-15T09:00:00Z', ...nancy };
    const c = { at: '2026-06-15T10:00:00Z', lat: 48.7, lon: 6.0 };
    const direct = distanceMeters(a, b) + distanceMeters(b, c);
    const ordered = estimateKm([a, b, c], null)!;
    expect(ordered).toEqual({ km: Math.round((direct * 1.3) / 1000), partial: true, points: 3 });
    expect(estimateKm([c, a, b], null)!.km).toBe(ordered.km);
    const home = { lat: 48.6, lon: 5.9 };
    const full = estimateKm([a, b, c], home)!;
    expect(full.partial).toBe(false);
    expect(full.km).toBe(Math.round(((direct + distanceMeters(home, a) + distanceMeters(c, home)) * 1.3) / 1000));
    expect(full.km).toBeGreaterThan(ordered.km);
  });

  it('gives a round trip for a single point when the home commune is known', () => {
    const p = { at: '2026-06-15T08:00:00Z', ...nancy };
    const e = estimateKm([p], toul)!;
    expect(e.km).toBe(Math.round((2 * distanceMeters(toul, nancy) * 1.3) / 1000));
    expect(estimateKm([p], null)!.km).toBe(0);
  });

  it('words the estimate and flags the partial one', () => {
    expect(estimateText({ km: 47, partial: false, points: 3 })).toBe('Estimation : 47 km — Corrigez avec votre compteur');
    expect(estimateText({ km: 47, partial: true, points: 3 })).toBe('Estimation : 47 km — Corrigez avec votre compteur · estimation partielle (sans trajet aller-retour)');
  });
});
