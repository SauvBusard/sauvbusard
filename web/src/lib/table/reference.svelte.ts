import { api } from '../api';

export interface CodeLabel {
  code: string;
  label_fr: string;
}

export interface SpeciesRef {
  code: string;
  national_code: string | null;
  label_fr: string;
  scientific_name: string;
  map_abbr: string;
}

export interface WingRow {
  age_days: number;
  [species: string]: number;
}

export interface FullReference {
  blur_grid_m: number;
  species: SpeciesRef[];
  sexes: CodeLabel[];
  breeding_indices: { code: number; label_fr: string }[];
  tag_statuses: CodeLabel[];
  nest_statuses: CodeLabel[];
  nest_status_transitions: Record<string, string[]>;
  sheet_types: CodeLabel[];
  nest_types: CodeLabel[];
  habitats: CodeLabel[];
  protection_methods: CodeLabel[];
  adult_identities: CodeLabel[];
  chick_sexes: CodeLabel[];
  farmer_agreements: CodeLabel[];
  report_reasons?: CodeLabel[];
  moderation_response_hours?: number;
  wing_age_table: WingRow[];
  departements: { code: string; name?: string; label_fr?: string }[];
}

export const fullReference = $state<{ value: FullReference | null; status: 'idle' | 'loading' | 'ready' | 'error' }>({
  value: null,
  status: 'idle',
});

let started: Promise<FullReference | null> | null = null;

export function loadFullReference(): Promise<FullReference | null> {
  started ??= (async () => {
    fullReference.status = 'loading';
    try {
      const [reference, glossary] = await Promise.all([api<FullReference>('/reference'), import('../glossary')]);
      fullReference.value = glossary.plainReference(reference);
      fullReference.status = 'ready';
    } catch {
      fullReference.status = 'error';
      started = null;
    }
    return fullReference.value;
  })();
  return started;
}

export function resetFullReference(): void {
  started = null;
  fullReference.value = null;
  fullReference.status = 'idle';
}

export function labelOf(list: CodeLabel[] | undefined, code: string | null | undefined): string {
  if (code === null || code === undefined || code === '') return '–';
  return list?.find((c) => c.code === code)?.label_fr ?? code;
}

export function speciesLabel(code: string | null | undefined): string {
  if (!code) return '–';
  return fullReference.value?.species.find((s) => s.code === code)?.label_fr ?? FALLBACK_SPECIES[code] ?? code;
}

export function speciesAbbr(code: string | null | undefined): string {
  if (!code) return '–';
  return fullReference.value?.species.find((s) => s.code === code)?.map_abbr ?? code;
}

export const FALLBACK_SPECIES: Record<string, string> = {
  pygargus: 'Busard cendré',
  cyaneus: 'Busard Saint-Martin',
  aeruginosus: 'Busard des roseaux',
  macrourus: 'Busard pâle',
  maillardi: 'Busard de Maillard',
  unknown: 'Indéterminé',
};

export function breedingLabel(code: number | null | undefined): string {
  if (code === null || code === undefined) return '–';
  const label = fullReference.value?.breeding_indices.find((b) => b.code === code)?.label_fr;
  return label ? `${label} · ${code}` : String(code);
}
