import type { SyncMeta } from './sync';

export interface NestRow {
  id: string;
  species: string;
  season_year: number;
  sheet_type: string;
  nest_type: string;
  status: string;
  lat: number;
  lon: number;
  location_precision: 'exact' | 'blurred';
  national_code: string | null;
  local_code: string | null;
  commune_insee: string | null;
  lieu_dit: string | null;
  departement_code: string | null;
  sector_id: string | null;
  habitat: string | null;
  protection_method: string;
  farmer_agreement: string;
  eggs_count: number | null;
  chicks_max: number | null;
  fledged_total: number | null;
  nest_found_on: string | null;
  fledging_on: string | null;
  harvest_on: string | null;
  visit_count: number;
  last_visit_at: string | null;
  author_id: string | null;
  author_pseudonym: string | null;
  author_hidden: boolean;
  under_review: boolean;
  photo_count: number;
  video_count: number;
  updated_at: string;
}

export interface NestVisit extends SyncMeta {
  nest_id: string;
  visited_at: string;
  eggs_seen: number | null;
  chicks_seen: number | null;
  notes: string | null;
  author_id: string | null;
}

export interface NestChick extends SyncMeta {
  nest_id: string;
  ring_number: string | null;
  weight_g: number | null;
  sex: string;
  wing_mm: number | null;
  ringed_on: string | null;
  age_days: number | null;
  birth_on: string | null;
  author_id: string | null;
}

export interface StatusEvent {
  id: string;
  from_status: string | null;
  to_status: string;
  changed_at: string;
  actor_pseudonym: string | null;
  note: string | null;
}

export interface NestPhoto {
  id: string;
  width: number;
  height: number;
  url_thumb: string;
  url_full: string;
  under_review: boolean;
}

export interface NestRecord extends SyncMeta {
  species: string;
  season_year: number;
  sheet_type: string;
  nest_type: string;
  status: string;
  local_code: string | null;
  lat: number;
  lon: number;
  commune_insee: string | null;
  lieu_dit: string | null;
  pair_found_on: string | null;
  nest_found_on: string | null;
  first_visit_on: string | null;
  laying_estimated_on: string | null;
  fledging_on: string | null;
  harvest_on: string | null;
  harvest_precision: string;
  brood_stage_first_visit: string | null;
  drone_used: boolean;
  drone_flights: number;
  eggs_count: number | null;
  laying_code: string | null;
  eggs_unhatched: number | null;
  chicks_max: number | null;
  chicks_dead_in_nest: number | null;
  chicks_missing: number | null;
  chicks_ringed: number | null;
  fledged_before_harvest: number | null;
  fledged_after_harvest: number | null;
  fledged_ringed: number | null;
  dead_after_fledging: number | null;
  failure_cause: string | null;
  habitat: string | null;
  protection_method: string;
  stakes: boolean;
  protection_installed_on: string | null;
  protection_removed_on: string | null;
  protection_moves: number[];
  male_identity: string;
  male_tag_code: string | null;
  male_ring: string | null;
  male_melanistic: boolean;
  female_identity: string;
  female_tag_code: string | null;
  female_ring: string | null;
  female_melanistic: boolean;
  farmer_agreement: string;
  farmer_contacted_on: string | null;
  farmer_contact?: string | null;
  remarks: string | null;
  author_id: string | null;
  author_pseudonym: string | null;
  author_hidden: boolean;
  under_review: boolean;
  location_precision: 'exact' | 'blurred';
  national_code: string | null;
  region_code: string | null;
  departement_code: string | null;
  sector_id: string | null;
  fledged_total: number | null;
  protection_moves_total_m: number;
}

export interface NestDetailRecord extends NestRecord {
  status_history: StatusEvent[];
  visits: NestVisit[];
  chicks: NestChick[];
  photos: NestPhoto[];
}
