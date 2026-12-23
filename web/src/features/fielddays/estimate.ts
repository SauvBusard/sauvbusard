export const EARTH_RADIUS_M = 6371008.8;
export const ROAD_FACTOR = 1.3;

export interface DayPoint {
  at: string;
  lat: number;
  lon: number;
}

export interface LatLon {
  lat: number;
  lon: number;
}

export interface FieldEstimate {
  km: number;
  partial: boolean;
  points: number;
}

const rad = (deg: number) => (deg * Math.PI) / 180;

export function distanceMeters(a: LatLon, b: LatLon): number {
  const dLat = rad(b.lat - a.lat);
  const dLon = rad(b.lon - a.lon);
  const h = Math.sin(dLat / 2) ** 2 + Math.cos(rad(a.lat)) * Math.cos(rad(b.lat)) * Math.sin(dLon / 2) ** 2;
  return 2 * EARTH_RADIUS_M * Math.asin(Math.min(1, Math.sqrt(h)));
}

export function estimateKm(points: DayPoint[], home: LatLon | null): FieldEstimate | null {
  if (points.length === 0) return null;
  const sorted = [...points].sort((a, b) => Date.parse(a.at) - Date.parse(b.at));
  let metres = 0;
  for (let i = 1; i < sorted.length; i++) metres += distanceMeters(sorted[i - 1]!, sorted[i]!);
  if (home) metres += distanceMeters(home, sorted[0]!) + distanceMeters(sorted[sorted.length - 1]!, home);
  return { km: Math.round((metres * ROAD_FACTOR) / 1000), partial: !home, points: sorted.length };
}

export function estimateText(e: FieldEstimate): string {
  const base = `Estimation : ${e.km} km — Corrigez avec votre compteur`;
  return e.partial ? `${base} · estimation partielle (sans trajet aller-retour)` : base;
}

export const NO_POINTS_TEXT = 'Aucune saisie ce jour : pas d’estimation.';
