export function parseCsv(text: string): Record<string, string>[] {
  const rows: string[][] = [];
  let row: string[] = [];
  let field = '';
  let quoted = false;
  for (let i = 0; i < text.length; i++) {
    const c = text[i]!;
    if (quoted) {
      if (c === '"' && text[i + 1] === '"') {
        field += '"';
        i++;
      } else if (c === '"') quoted = false;
      else field += c;
    } else if (c === '"') quoted = true;
    else if (c === ',') {
      row.push(field);
      field = '';
    } else if (c === '\n' || c === '\r') {
      if (c === '\r' && text[i + 1] === '\n') i++;
      row.push(field);
      rows.push(row);
      row = [];
      field = '';
    } else field += c;
  }
  if (field || row.length) {
    row.push(field);
    rows.push(row);
  }
  const [head, ...body] = rows;
  if (!head) return [];
  return body.filter((r) => r.length > 1).map((r) => Object.fromEntries(head.map((h, i) => [h, r[i] ?? ''])));
}

export interface HomeStats {
  season: number | null;
  observations: number;
  nestsFollowed: number;
  nestsSuccess: number;
  fledgedTotal: number;
  byDepartement: Map<string, number>;
  cells: { lon: number; lat: number; n: number }[];
}

const SUCCESS = new Set(['fledged', 'fledged_cleared']);

export function computeHomeStats(observations: Record<string, string>[], nests: Record<string, string>[], gridM = 5000): HomeStats {
  const years = [...observations.map((o) => Number(o.year)), ...nests.map((n) => Number(n.season_year))].filter((y) => Number.isFinite(y) && y > 0);
  const season = years.length ? Math.max(...years) : null;
  const obs = observations.filter((o) => Number(o.year) === season);
  const ns = nests.filter((n) => Number(n.season_year) === season);
  const byDepartement = new Map<string, number>();
  for (const o of obs) if (o.departement_code) byDepartement.set(o.departement_code, (byDepartement.get(o.departement_code) ?? 0) + 1);
  const cellDeg = gridM / 111_320;
  const cells = new Map<string, { lon: number; lat: number; n: number }>();
  for (const o of obs) {
    const lat = Number(o.lat);
    const lon = Number(o.lon);
    if (!Number.isFinite(lat) || !Number.isFinite(lon) || (!o.lat && !o.lon)) continue;
    const cy = Math.floor(lat / cellDeg);
    const cx = Math.floor(lon / (cellDeg / Math.cos((lat * Math.PI) / 180)));
    const key = `${cx}:${cy}`;
    const cell = cells.get(key) ?? { lon: (cx + 0.5) * (cellDeg / Math.cos((lat * Math.PI) / 180)), lat: (cy + 0.5) * cellDeg, n: 0 };
    cell.n++;
    cells.set(key, cell);
  }
  return {
    season,
    observations: obs.length,
    nestsFollowed: ns.length,
    nestsSuccess: ns.filter((n) => SUCCESS.has(n.status ?? '')).length,
    fledgedTotal: ns.reduce((s, n) => s + (Number(n.fledged_total) || 0), 0),
    byDepartement,
    cells: [...cells.values()],
  };
}
