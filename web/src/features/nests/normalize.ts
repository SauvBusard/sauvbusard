import type { NestRow } from './types';

const str = (v: unknown): string | null => (typeof v === 'string' ? v : null);
const int = (v: unknown): number | null => (typeof v === 'number' ? v : null);

export function normalizeNest(raw: Record<string, unknown>): NestRow {
  const photos = Array.isArray(raw.photos) ? raw.photos.length : 0;
  const videos = Array.isArray(raw.videos) ? raw.videos.length : 0;
  const visits = Array.isArray(raw.visits) ? raw.visits.length : 0;
  const precision = raw.location_precision === 'exact' ? 'exact' : 'blurred';
  return {
    id: String(raw.id),
    species: str(raw.species) ?? 'unknown',
    season_year: int(raw.season_year) ?? 0,
    sheet_type: str(raw.sheet_type) ?? 'NID',
    nest_type: str(raw.nest_type) ?? 'birth',
    status: str(raw.status) ?? 'suspected',
    lat: int(raw.lat) ?? 0,
    lon: int(raw.lon) ?? 0,
    location_precision: precision,
    national_code: precision === 'exact' ? str(raw.national_code) : null,
    local_code: precision === 'exact' ? str(raw.local_code) : null,
    commune_insee: precision === 'exact' ? str(raw.commune_insee) : null,
    lieu_dit: precision === 'exact' ? str(raw.lieu_dit) : null,
    departement_code: str(raw.departement_code),
    sector_id: str(raw.sector_id),
    habitat: str(raw.habitat),
    protection_method: str(raw.protection_method) ?? 'NON',
    farmer_agreement: str(raw.farmer_agreement) ?? 'pending',
    eggs_count: int(raw.eggs_count),
    chicks_max: int(raw.chicks_max),
    fledged_total: int(raw.fledged_total),
    nest_found_on: str(raw.nest_found_on),
    fledging_on: str(raw.fledging_on),
    harvest_on: str(raw.harvest_on),
    visit_count: int(raw.visit_count) ?? visits,
    last_visit_at: str(raw.last_visit_at),
    author_id: str(raw.author_id),
    author_pseudonym: str(raw.author_pseudonym),
    author_hidden: raw.author_hidden === true,
    under_review: raw.under_review === true,
    photo_count: int(raw.photo_count) ?? photos,
    video_count: int(raw.video_count) ?? videos,
    updated_at: str(raw.updated_at) ?? '',
  };
}
