import type { Coordinates } from '../../lib/ui/coordinates';

export interface NestDraft {
  position: Coordinates | null;
  species: string | null;
  season: number | null;
  sheetType: string;
  nestType: string;
  status: string;
  localCode: string;
  commune: string;
  lieuDit: string;
  pairFoundOn: string;
  nestFoundOn: string;
  firstVisitOn: string;
  layingEstimatedOn: string;
  fledgingOn: string;
  harvestOn: string;
  harvestPrecision: string;
  droneUsed: boolean;
  droneFlights: number | null;
  eggsCount: number | null;
  chicksMax: number | null;
  habitat: string | null;
  protectionMethod: string;
  stakes: boolean;
  protectionInstalledOn: string;
  protectionRemovedOn: string;
  maleIdentity: string;
  maleTag: string;
  maleRing: string;
  maleMelanistic: boolean;
  femaleIdentity: string;
  femaleTag: string;
  femaleRing: string;
  femaleMelanistic: boolean;
  farmerAgreement: string;
  farmerContactedOn: string;
  farmerContact: string;
  remarks: string;
}

export type NestField = 'position' | 'species' | 'season' | 'commune' | 'lieuDit' | 'localCode' | 'droneFlights' | 'eggsCount' | 'chicksMax' | 'maleTag' | 'maleRing' | 'femaleTag' | 'femaleRing' | 'farmerContact' | 'remarks' | 'dates';

export type NestErrors = Partial<Record<NestField, string>>;

export const NEST_LABEL: Record<NestField, string> = {
  position: 'Position',
  species: 'Espèce',
  season: 'Saison',
  commune: 'Commune',
  lieuDit: 'Lieu-dit',
  localCode: 'Code local',
  droneFlights: 'Survols de drone',
  eggsCount: 'Œufs',
  chicksMax: 'Poussins',
  maleTag: 'Marque du mâle',
  maleRing: 'Bague du mâle',
  femaleTag: 'Marque de la femelle',
  femaleRing: 'Bague de la femelle',
  farmerContact: 'Contact agriculteur',
  remarks: 'Remarques',
  dates: 'Dates',
};

export function emptyNest(now: Date = new Date()): NestDraft {
  return {
    position: null,
    species: 'pygargus',
    season: now.getFullYear(),
    sheetType: 'NID',
    nestType: 'birth',
    status: 'located',
    localCode: '',
    commune: '',
    lieuDit: '',
    pairFoundOn: '',
    nestFoundOn: '',
    firstVisitOn: '',
    layingEstimatedOn: '',
    fledgingOn: '',
    harvestOn: '',
    harvestPrecision: 'exact',
    droneUsed: false,
    droneFlights: 0,
    eggsCount: null,
    chicksMax: null,
    habitat: null,
    protectionMethod: 'NON',
    stakes: false,
    protectionInstalledOn: '',
    protectionRemovedOn: '',
    maleIdentity: 'unknown',
    maleTag: '',
    maleRing: '',
    maleMelanistic: false,
    femaleIdentity: 'unknown',
    femaleTag: '',
    femaleRing: '',
    femaleMelanistic: false,
    farmerAgreement: 'pending',
    farmerContactedOn: '',
    farmerContact: '',
    remarks: '',
  };
}

const INSEE = /^[0-9][0-9AB][0-9]{3}$/;

export function validateNest(d: NestDraft): NestErrors {
  const e: NestErrors = {};
  if (!d.position) e.position = 'Choisissez la position';
  if (!d.species) e.species = 'Choisissez l’espèce';
  if (d.season === null || !Number.isInteger(d.season) || d.season < 1990 || d.season > 2100) e.season = 'Saison entre 1990 et 2100';
  if (d.commune.trim() && !INSEE.test(d.commune.trim())) e.commune = 'Code INSEE à 5 caractères (ex. 54528)';
  if (d.lieuDit.length > 128) e.lieuDit = '128 caractères maximum';
  if (d.localCode.length > 32) e.localCode = '32 caractères maximum';
  if (d.droneFlights !== null && (!Number.isInteger(d.droneFlights) || d.droneFlights < 0)) e.droneFlights = 'Entier positif ou nul';
  for (const [k, v] of [['eggsCount', d.eggsCount], ['chicksMax', d.chicksMax]] as const) {
    if (v !== null && (!Number.isInteger(v) || v < 0)) e[k] = 'Entier positif ou nul';
  }
  if (d.maleTag.length > 16) e.maleTag = '16 caractères maximum';
  if (d.femaleTag.length > 16) e.femaleTag = '16 caractères maximum';
  if (d.maleRing.length > 32) e.maleRing = '32 caractères maximum';
  if (d.femaleRing.length > 32) e.femaleRing = '32 caractères maximum';
  if (d.farmerContact.length > 512) e.farmerContact = '512 caractères maximum';
  if (d.remarks.length > 2000) e.remarks = '2000 caractères maximum';
  if (d.protectionInstalledOn && d.protectionRemovedOn && d.protectionRemovedOn < d.protectionInstalledOn) e.dates = 'La dépose précède la pose de la protection';
  return e;
}

export function orderedNestErrors(e: NestErrors): { field: NestField; message: string }[] {
  return (Object.keys(NEST_LABEL) as NestField[]).filter((f) => e[f]).map((field) => ({ field, message: e[field]! }));
}

const opt = (value: string): string | null => (value.trim() ? value.trim() : null);

export function toNestInput(d: NestDraft, meta: { id: string; createdAt?: string }, now: Date = new Date()): Record<string, unknown> {
  const input: Record<string, unknown> = {
    id: meta.id,
    created_at: meta.createdAt ?? now.toISOString(),
    updated_at: now.toISOString(),
    deleted_at: null,
    species: d.species,
    season_year: d.season,
    sheet_type: d.sheetType,
    nest_type: d.nestType,
    status: d.status,
    local_code: opt(d.localCode),
    lat: d.position!.lat,
    lon: d.position!.lon,
    commune_insee: opt(d.commune),
    lieu_dit: opt(d.lieuDit),
    pair_found_on: opt(d.pairFoundOn),
    nest_found_on: opt(d.nestFoundOn),
    first_visit_on: opt(d.firstVisitOn),
    laying_estimated_on: opt(d.layingEstimatedOn),
    fledging_on: opt(d.fledgingOn),
    harvest_on: opt(d.harvestOn),
    harvest_precision: d.harvestPrecision,
    drone_used: d.droneUsed,
    drone_flights: d.droneUsed ? (d.droneFlights ?? 0) : 0,
    eggs_count: d.eggsCount,
    chicks_max: d.chicksMax,
    habitat: d.habitat,
    protection_method: d.protectionMethod,
    stakes: d.stakes,
    protection_installed_on: opt(d.protectionInstalledOn),
    protection_removed_on: opt(d.protectionRemovedOn),
    protection_moves: [],
    male_identity: d.maleIdentity,
    male_tag_code: opt(d.maleTag),
    male_ring: opt(d.maleRing),
    male_melanistic: d.maleMelanistic,
    female_identity: d.femaleIdentity,
    female_tag_code: opt(d.femaleTag),
    female_ring: opt(d.femaleRing),
    female_melanistic: d.femaleMelanistic,
    farmer_agreement: d.farmerAgreement,
    farmer_contacted_on: opt(d.farmerContactedOn),
    remarks: opt(d.remarks),
  };
  if (d.farmerContact.trim()) input.farmer_contact = d.farmerContact.trim();
  return input;
}

export function nestPrefill(search: string, now: Date = new Date()): Partial<NestDraft> {
  const q = new URLSearchParams(search);
  const out: Partial<NestDraft> = {};
  const species = q.get('espece');
  if (species && /^[a-z_]{1,40}$/.test(species)) out.species = species;
  const lat = Number(q.get('lat'));
  const lon = Number(q.get('lon'));
  if (q.has('lat') && q.has('lon') && Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180) out.position = { lat, lon };
  const date = q.get('date');
  if (date && /^\d{4}-\d{2}-\d{2}$/.test(date) && !Number.isNaN(Date.parse(date))) {
    out.nestFoundOn = date;
    out.season = Number(date.slice(0, 4)) || now.getFullYear();
  }
  return out;
}
