export type FieldKind = 'text' | 'int' | 'num' | 'date' | 'bool' | 'select' | 'textarea' | 'moves';

export interface FieldSpec {
  key: string;
  label: string;
  kind: FieldKind;
  section: string;
  list?: string;
  max?: number;
  nullable?: boolean;
  contact?: boolean;
}

export const SECTIONS: { key: string; label: string }[] = [
  { key: 'location', label: 'Localisation' },
  { key: 'dates', label: 'Dates' },
  { key: 'laying', label: 'Ponte' },
  { key: 'young', label: 'Jeunes' },
  { key: 'protection', label: 'Protection' },
  { key: 'adults', label: 'Adultes' },
  { key: 'agreement', label: 'Accord' },
  { key: 'remarks', label: 'Remarques' },
];

export const FIELDS: FieldSpec[] = [
  { key: 'species', label: 'Espèce', kind: 'select', section: 'location', list: 'species' },
  { key: 'season_year', label: 'Saison', kind: 'int', section: 'location' },
  { key: 'sheet_type', label: 'Type de fiche', kind: 'select', section: 'location', list: 'sheet_types' },
  { key: 'nest_type', label: 'Type de nid', kind: 'select', section: 'location', list: 'nest_types' },
  { key: 'local_code', label: 'Code local', kind: 'text', section: 'location', max: 32, nullable: true },
  { key: 'commune_insee', label: 'Commune (INSEE)', kind: 'text', section: 'location', max: 5, nullable: true },
  { key: 'lieu_dit', label: 'Lieu-dit', kind: 'text', section: 'location', max: 128, nullable: true },
  { key: 'lat', label: 'Latitude', kind: 'num', section: 'location' },
  { key: 'lon', label: 'Longitude', kind: 'num', section: 'location' },
  { key: 'pair_found_on', label: 'Couple localisé le', kind: 'date', section: 'dates', nullable: true },
  { key: 'nest_found_on', label: 'Nid localisé le', kind: 'date', section: 'dates', nullable: true },
  { key: 'first_visit_on', label: 'Première visite le', kind: 'date', section: 'dates', nullable: true },
  { key: 'laying_estimated_on', label: 'Ponte estimée le', kind: 'date', section: 'dates', nullable: true },
  { key: 'fledging_on', label: 'Envol le', kind: 'date', section: 'dates', nullable: true },
  { key: 'harvest_on', label: 'Moisson le', kind: 'date', section: 'dates', nullable: true },
  { key: 'harvest_precision', label: 'Précision de la moisson', kind: 'select', section: 'dates', list: 'harvest_precision' },
  { key: 'brood_stage_first_visit', label: 'Stade de la nichée à la première visite', kind: 'text', section: 'dates', max: 128, nullable: true },
  { key: 'eggs_count', label: 'Œufs', kind: 'int', section: 'laying', nullable: true },
  { key: 'laying_code', label: 'Code ponte', kind: 'select', section: 'laying', list: 'laying_code', nullable: true },
  { key: 'eggs_unhatched', label: 'Œufs non éclos', kind: 'int', section: 'laying', nullable: true },
  { key: 'drone_used', label: 'Drone utilisé', kind: 'bool', section: 'laying' },
  { key: 'drone_flights', label: 'Survols de drone', kind: 'int', section: 'laying' },
  { key: 'chicks_max', label: 'Poussins (max)', kind: 'int', section: 'young', nullable: true },
  { key: 'chicks_dead_in_nest', label: 'Morts au nid', kind: 'int', section: 'young', nullable: true },
  { key: 'chicks_missing', label: 'Disparus', kind: 'int', section: 'young', nullable: true },
  { key: 'chicks_ringed', label: 'Bagués', kind: 'int', section: 'young', nullable: true },
  { key: 'fledged_before_harvest', label: 'Envolés avant la moisson', kind: 'int', section: 'young', nullable: true },
  { key: 'fledged_after_harvest', label: 'Envolés après la moisson', kind: 'int', section: 'young', nullable: true },
  { key: 'fledged_ringed', label: 'Envolés bagués', kind: 'int', section: 'young', nullable: true },
  { key: 'dead_after_fledging', label: 'Morts après l’envol', kind: 'int', section: 'young', nullable: true },
  { key: 'failure_cause', label: 'Cause de l’échec', kind: 'text', section: 'young', max: 256, nullable: true },
  { key: 'habitat', label: 'Culture', kind: 'select', section: 'protection', list: 'habitats', nullable: true },
  { key: 'protection_method', label: 'Méthode de protection', kind: 'select', section: 'protection', list: 'protection_methods' },
  { key: 'stakes', label: 'Jalonné', kind: 'bool', section: 'protection' },
  { key: 'protection_installed_on', label: 'Protection posée le', kind: 'date', section: 'protection', nullable: true },
  { key: 'protection_removed_on', label: 'Protection retirée le', kind: 'date', section: 'protection', nullable: true },
  { key: 'protection_moves', label: 'Déplacements (m, séparés par des virgules)', kind: 'moves', section: 'protection' },
  { key: 'male_identity', label: 'Mâle : identité', kind: 'select', section: 'adults', list: 'adult_identities' },
  { key: 'male_tag_code', label: 'Mâle : marque alaire', kind: 'text', section: 'adults', max: 16, nullable: true },
  { key: 'male_ring', label: 'Mâle : bague', kind: 'text', section: 'adults', max: 32, nullable: true },
  { key: 'male_melanistic', label: 'Mâle mélanique', kind: 'bool', section: 'adults' },
  { key: 'female_identity', label: 'Femelle : identité', kind: 'select', section: 'adults', list: 'adult_identities' },
  { key: 'female_tag_code', label: 'Femelle : marque alaire', kind: 'text', section: 'adults', max: 16, nullable: true },
  { key: 'female_ring', label: 'Femelle : bague', kind: 'text', section: 'adults', max: 32, nullable: true },
  { key: 'female_melanistic', label: 'Femelle mélanique', kind: 'bool', section: 'adults' },
  { key: 'farmer_agreement', label: 'Accord de l’agriculteur', kind: 'select', section: 'agreement', list: 'farmer_agreements' },
  { key: 'farmer_contacted_on', label: 'Agriculteur contacté le', kind: 'date', section: 'agreement', nullable: true },
  { key: 'farmer_contact', label: 'Contact de l’agriculteur (donnée personnelle)', kind: 'text', section: 'agreement', max: 512, nullable: true, contact: true },
  { key: 'remarks', label: 'Remarques', kind: 'textarea', section: 'remarks', max: 2000, nullable: true },
];

export const HARVEST_PRECISIONS = [
  { code: 'exact', label_fr: 'Exacte' },
  { code: 'before', label_fr: 'Avant' },
  { code: 'after', label_fr: 'Après' },
];

export const LAYING_CODES = [
  { code: 'OBS', label_fr: 'Observée' },
  { code: 'DED', label_fr: 'Déduite' },
];

export type Raw = string | number | boolean | number[] | null | undefined;

export function toDraft(spec: FieldSpec, value: Raw): string | number | boolean | null {
  switch (spec.kind) {
    case 'bool':
      return value === true;
    case 'int':
    case 'num':
      return typeof value === 'number' ? value : null;
    case 'moves':
      return Array.isArray(value) ? value.join(', ') : '';
    default:
      return typeof value === 'string' ? value : '';
  }
}

export function fromDraft(spec: FieldSpec, draft: string | number | boolean | null): unknown {
  switch (spec.kind) {
    case 'bool':
      return draft === true;
    case 'int':
    case 'num':
      return typeof draft === 'number' && !Number.isNaN(draft) ? draft : null;
    case 'moves': {
      const parts = String(draft ?? '')
        .split(/[,;\s]+/)
        .filter(Boolean)
        .map(Number);
      return parts.filter((n) => Number.isInteger(n) && n >= 0).slice(0, 6);
    }
    default: {
      const text = String(draft ?? '').trim();
      return text === '' && spec.nullable ? null : text;
    }
  }
}

export function changesFrom(record: Record<string, unknown>, draft: Record<string, string | number | boolean | null>, allowed: (spec: FieldSpec) => boolean): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  for (const spec of FIELDS) {
    if (!allowed(spec) || !(spec.key in draft)) continue;
    const next = fromDraft(spec, draft[spec.key] ?? null);
    const before = fromDraft(spec, toDraft(spec, record[spec.key] as Raw));
    if (JSON.stringify(next) !== JSON.stringify(before)) out[spec.key] = next;
  }
  return out;
}

export function validate(spec: FieldSpec, draft: string | number | boolean | null): string | null {
  if (spec.kind === 'int' && typeof draft === 'number' && (!Number.isInteger(draft) || draft < 0)) return 'Entier positif attendu.';
  if (spec.kind === 'moves') {
    const parts = String(draft ?? '').split(/[,;\s]+/).filter(Boolean);
    if (parts.length > 6) return '6 déplacements au plus.';
    if (parts.some((p) => !/^\d+$/.test(p))) return 'Distances entières en mètres.';
  }
  if (spec.max && typeof draft === 'string' && draft.length > spec.max) return `${spec.max} caractères au plus.`;
  if (spec.key === 'commune_insee' && typeof draft === 'string' && draft.trim() !== '' && !/^[0-9][0-9AB][0-9]{3}$/.test(draft.trim())) return 'Code INSEE à 5 caractères.';
  return null;
}
