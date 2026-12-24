import { api } from '../../lib/api';
import { DEFAULT_LIMITS, type MediaLimits } from '../../lib/media/limits';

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

export interface FullReference {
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
  farmer_agreements: CodeLabel[];
  media_limits: MediaLimits;
}

let pending: Promise<FullReference> | null = null;

export function loadFullReference(): Promise<FullReference> {
  pending ??= Promise.all([api<FullReference>('/reference'), import('../../lib/glossary')]).then(
    ([r, glossary]) => ({ ...glossary.plainReference(r), media_limits: { ...DEFAULT_LIMITS, ...r.media_limits } }),
    (e) => {
      pending = null;
      throw e;
    },
  );
  return pending;
}

export function labelOf(list: CodeLabel[], code: string | null | undefined): string {
  return list.find((c) => c.code === code)?.label_fr ?? code ?? '';
}

export function toOptions(list: CodeLabel[]): { value: string; label: string }[] {
  return list.map((c) => ({ value: c.code, label: c.label_fr }));
}
