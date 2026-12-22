export const ZONES = {
  54: { region: '44', boxes: [{ lat: [48.52, 48.86], lon: [5.8, 6.3] }, { lat: [48.86, 49.15], lon: [5.85, 6.35] }] },
  55: { region: '44', boxes: [{ lat: [48.66, 48.92], lon: [5.02, 5.38] }] },
  88: { region: '44', boxes: [{ lat: [48.06, 48.28], lon: [6.2, 6.7] }, { lat: [48.3, 48.4], lon: [5.65, 5.75] }] }
}

export function zoneOf(lat, lon) {
  for (const [code, z] of Object.entries(ZONES)) {
    for (const b of z.boxes) {
      if (lat >= b.lat[0] && lat <= b.lat[1] && lon >= b.lon[0] && lon <= b.lon[1]) return { departement: code, region: z.region }
    }
  }
  return null
}
