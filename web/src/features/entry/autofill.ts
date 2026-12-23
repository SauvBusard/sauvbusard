import { LIEU_DIT_RADIUS_M, type Commune, type Place } from './places';

export type AutoField = 'commune' | 'lieuDit' | 'localCode';
export type AutoValues = Record<AutoField, string>;

export interface AutoState {
  auto: Partial<AutoValues>;
  place: Place | null;
  outOfArea: boolean;
}

export const emptyAutoState = (): AutoState => ({ auto: {}, place: null, outOfArea: false });

export function isAuto(state: AutoState, field: AutoField, value: string): boolean {
  return value.trim() !== '' && state.auto[field] === value;
}

const free = (state: AutoState, field: AutoField, value: string) => value.trim() === '' || state.auto[field] === value;

export function markEdited(state: AutoState, field: AutoField): AutoState {
  const auto = { ...state.auto };
  delete auto[field];
  return { ...state, auto };
}

export function observePlace(state: AutoState, found: Place | null): AutoState {
  return { ...state, place: found, outOfArea: found === null };
}

export function applyPlace(values: AutoValues, state: AutoState, found: Place | null, opts: { force?: boolean; localCode?: (communeName: string) => string } = {}): { values: AutoValues; state: AutoState } {
  const next = { ...values };
  const auto = { ...state.auto };
  const insee = found?.commune.insee ?? '';
  if (opts.force ? found !== null : free(state, 'commune', values.commune)) next.commune = auto.commune = insee;
  const lieuDit = found?.lieuDit?.name ?? '';
  if (opts.force ? lieuDit !== '' : free(state, 'lieuDit', values.lieuDit)) next.lieuDit = auto.lieuDit = lieuDit;
  if (opts.localCode && free(state, 'localCode', values.localCode)) next.localCode = auto.localCode = found ? opts.localCode(found.commune.name) : '';
  return { values: next, state: { auto, place: found, outOfArea: found === null } };
}

export function placeDiffers(state: AutoState, values: Pick<AutoValues, 'commune' | 'lieuDit'>): boolean {
  const p = state.place;
  if (!p) return false;
  return values.commune.trim().toUpperCase() !== p.commune.insee || (p.lieuDit !== null && values.lieuDit.trim() !== p.lieuDit.name);
}

export function shortCommune(name: string): string {
  const plain = name
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .replace(/œ/g, 'oe')
    .replace(/Œ/g, 'Oe')
    .replace(/[\s'’]+/g, '-')
    .replace(/^Saint-/, 'St-')
    .replace(/^Sainte-/, 'Ste-')
    .replace(/-Saint-/g, '-St-')
    .replace(/-Sainte-/g, '-Ste-')
    .replace(/[^A-Za-z0-9-]/g, '');
  return plain.slice(0, 20).replace(/-+$/, '');
}

export function suggestLocalCode(communeName: string, seasonYear: number, mine: { code: string | null; year: number }[]): string {
  const taken = new Set(mine.map((m) => m.code?.trim().toLowerCase()).filter(Boolean));
  const prefix = `${shortCommune(communeName)}-${String(seasonYear % 100).padStart(2, '0')}-`;
  let n = mine.filter((m) => m.year === seasonYear).length + 1;
  while (taken.has(`${prefix}${n}`.toLowerCase())) n++;
  return `${prefix}${n}`;
}

export type JsonGet = (url: string) => Promise<unknown>;

const defaultGet: JsonGet = async (url) => {
  const res = await fetch(url, { credentials: 'omit', referrerPolicy: 'no-referrer' });
  if (!res.ok) throw new Error(String(res.status));
  return res.json();
};

export async function onlinePlace(lat: number, lon: number, get: JsonGet = defaultGet): Promise<Place | null> {
  const at = `lat=${lat.toFixed(3)}&lon=${lon.toFixed(3)}`;
  const list = (await get(`https://geo.api.gouv.fr/communes?${at}&fields=nom,code,codesPostaux,departement,region`)) as
    | { nom: string; code: string; codesPostaux?: string[]; departement?: { code: string; nom: string }; region?: { code: string; nom: string } }[]
    | null;
  const c = Array.isArray(list) ? list[0] : undefined;
  if (!c) return null;
  const commune: Commune = {
    insee: c.code,
    name: c.nom,
    postcodes: c.codesPostaux ?? [],
    departement: { code: c.departement?.code ?? '', name: c.departement?.nom ?? '' },
    region: { code: c.region?.code ?? '', name: c.region?.nom ?? '' },
    core: false,
  };
  let lieuDit: Place['lieuDit'] = null;
  try {
    const poi = (await get(`https://data.geopf.fr/geocodage/reverse?${at}&index=poi&limit=10`)) as { features?: { properties?: { toponym?: string; category?: string[]; distance?: number } }[] } | null;
    for (const f of poi?.features ?? []) {
      const p = f.properties ?? {};
      const d = Math.round(p.distance ?? Infinity);
      if (!p.toponym || d > LIEU_DIT_RADIUS_M) continue;
      if (!(p.category ?? []).some((x) => x.startsWith('lieu-dit') || x === 'bois')) continue;
      lieuDit = { name: p.toponym, distanceM: d };
      break;
    }
  } catch {
    lieuDit = null;
  }
  return { commune, lieuDit };
}
