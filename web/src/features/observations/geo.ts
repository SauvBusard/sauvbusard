interface Positioned {
  lat: number;
  lon: number;
}

function coord(value: number): string {
  return value.toFixed(5);
}

export function geoUri(r: Positioned): string {
  return `geo:${coord(r.lat)},${coord(r.lon)}`;
}

export function directionsUrl(r: Positioned): string {
  return `https://www.openstreetmap.org/directions?route=;${coord(r.lat)},${coord(r.lon)}`;
}

export function coordinatesText(r: Positioned): string {
  return `${coord(r.lat)}, ${coord(r.lon)}`;
}
