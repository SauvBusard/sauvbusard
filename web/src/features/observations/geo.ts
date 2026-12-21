import { canNavigateTo } from '../../lib/table/access';

interface Positioned {
  lat: number;
  lon: number;
  location_precision: 'exact' | 'blurred';
  sensitive: boolean;
}

function coord(value: number): string {
  return value.toFixed(5);
}

export function geoUri(r: Positioned): string | null {
  if (!canNavigateTo(r)) return null;
  return `geo:${coord(r.lat)},${coord(r.lon)}`;
}

export function directionsUrl(r: Positioned): string | null {
  if (!canNavigateTo(r)) return null;
  return `https://www.openstreetmap.org/directions?route=;${coord(r.lat)},${coord(r.lon)}`;
}

export function coordinatesText(r: Positioned): string | null {
  if (!canNavigateTo(r)) return null;
  return `${coord(r.lat)}, ${coord(r.lon)}`;
}
