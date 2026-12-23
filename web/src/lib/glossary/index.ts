import { GLOSSARY, type FieldEntry, type ListEntry, type TermEntry } from './glossary';

export { GLOSSARY };
export type { FieldEntry, ListEntry, TermEntry };

export type FieldId = keyof typeof GLOSSARY.fields;
export type ListId = keyof typeof GLOSSARY.lists;

const FIELD_ALIAS: Record<string, FieldId> = {
  male_identity: 'adult_identity',
  female_identity: 'adult_identity',
  male_tag_code: 'tag_code',
  female_tag_code: 'tag_code',
  male_tag: 'tag_code',
  female_tag: 'tag_code',
  male_melanistic: 'melanistic',
  female_melanistic: 'melanistic',
  brood_stage_first_visit: 'brood_stage',
  protection_moves: 'moves',
};

const FIELD_LIST: Partial<Record<FieldId, ListId>> = {
  sheet_type: 'sheet_type',
  nest_type: 'nest_type',
  habitat: 'habitat',
  protection_method: 'protection_method',
  laying_code: 'laying_code',
  adult_identity: 'adult_identity',
  harvest_precision: 'date_precision',
};

const REFERENCE_LISTS = {
  sheet_types: 'sheet_type',
  nest_types: 'nest_type',
  habitats: 'habitat',
  protection_methods: 'protection_method',
  adult_identities: 'adult_identity',
} as const satisfies Record<string, ListId>;

const SNAPSHOT_LISTS = {
  sheet_type: 'sheet_type',
  nest_type: 'nest_type',
  habitat: 'habitat',
  protection_method: 'protection_method',
  adult_identity: 'adult_identity',
} as const satisfies Record<string, ListId>;

export function fieldId(key: string): FieldId | null {
  const id = FIELD_ALIAS[key] ?? key;
  return id in GLOSSARY.fields ? (id as FieldId) : null;
}

export function fieldEntry(key: string): FieldEntry | null {
  const id = fieldId(key);
  return id ? GLOSSARY.fields[id] : null;
}

export function fieldHelp(key: string): string | undefined {
  return fieldEntry(key)?.help || undefined;
}

export function fieldLabel(key: FieldId): string {
  return GLOSSARY.fields[key].label;
}

export function listOfField(key: string): ListId | null {
  const id = fieldId(key);
  return (id && FIELD_LIST[id]) || null;
}

export function listEntries(list: ListId): { code: string; entry: ListEntry }[] {
  return Object.entries(GLOSSARY.lists[list] as Record<string, ListEntry>).map(([code, entry]) => ({ code, entry }));
}

export function listEntry(list: ListId, code: string | null | undefined): ListEntry | null {
  if (!code) return null;
  return (GLOSSARY.lists[list] as Record<string, ListEntry>)[code] ?? null;
}

export function listLabel(list: ListId, code: string | null | undefined): string {
  return listEntry(list, code)?.label ?? code ?? '';
}

export function codeHint(list: ListId, code: string | null | undefined): string {
  return listEntry(list, code)?.code ?? '';
}

export function glossaryOptions(list: ListId, codes?: string[]): { value: string; label: string; hint?: string }[] {
  const all = listEntries(list).map(({ code, entry }) => ({ value: code, label: entry.label, hint: entry.code || undefined }));
  return codes ? codes.map((c) => all.find((o) => o.value === c) ?? { value: c, label: c }) : all;
}

export function plainCodes<T extends { code: string; label_fr: string }>(list: T[] | undefined, id: ListId): T[] {
  if (!list) return list as unknown as T[];
  return list.map((c) => {
    const label = listEntry(id, c.code)?.label;
    return label ? { ...c, label_fr: label } : c;
  });
}

export type BreedingGroupId = keyof typeof GLOSSARY.breeding_groups;

export const BREEDING_GROUP_ORDER: BreedingGroupId[] = ['none', 'possible', 'probable', 'certain'];

export function breedingGroups(): { id: BreedingGroupId; label: string; help: string; items: { code: number; label: string; help: string }[] }[] {
  return BREEDING_GROUP_ORDER.map((id) => ({
    id,
    ...GLOSSARY.breeding_groups[id],
    items: listEntries('breeding_index')
      .filter(({ entry }) => entry.group === id)
      .map(({ code, entry }) => ({ code: Number(code), label: entry.label, help: entry.help })),
  }));
}

export function breedingText(code: number | string | null | undefined, fallback?: string): string {
  if (code === null || code === undefined || code === '') return '–';
  const entry = listEntry('breeding_index', String(code));
  return entry ? `${entry.label} · ${code}` : fallback ? `${fallback} · ${code}` : String(code);
}

export function plainReference<R extends Partial<Record<keyof typeof REFERENCE_LISTS, { code: string; label_fr: string }[]>> & { breeding_indices?: { code: number; label_fr: string }[] }>(ref: R): R {
  const out = { ...ref };
  if (out.breeding_indices) out.breeding_indices = out.breeding_indices.map((b) => ({ ...b, label_fr: listEntry('breeding_index', String(b.code))?.label ?? b.label_fr }));
  for (const [key, id] of Object.entries(REFERENCE_LISTS)) {
    const list = out[key as keyof typeof REFERENCE_LISTS];
    if (list) (out as Record<string, unknown>)[key] = plainCodes(list, id);
  }
  return out;
}

export function plainSnapshotCode(list: string, code: string): string | null {
  const id = (SNAPSHOT_LISTS as Record<string, ListId>)[list];
  return id ? (listEntry(id, code)?.label ?? null) : null;
}

export function snapshotListId(list: string): ListId | null {
  return (SNAPSHOT_LISTS as Record<string, ListId>)[list] ?? null;
}

export function normalizeText(text: string): string {
  return text
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase();
}

export type GlossaryGroupId = 'fields' | 'terms' | ListId;

export interface GlossaryItem {
  id: string;
  group: GlossaryGroupId;
  label: string;
  code: string;
  help: string;
}

export const LIST_TITLES: Record<ListId, string> = {
  sheet_type: 'Types de fiche',
  nest_type: 'Types de nid',
  habitat: 'Types de culture',
  protection_method: 'Méthodes de protection',
  laying_code: 'Comptage des œufs',
  breeding_index: 'Comportement observé',
  adult_identity: 'Bague ou marque',
  date_precision: 'Précision de la date de moisson',
};

export const GROUP_ORDER: GlossaryGroupId[] = ['fields', 'sheet_type', 'nest_type', 'habitat', 'protection_method', 'laying_code', 'adult_identity', 'date_precision', 'breeding_index', 'terms'];

export function groupTitle(group: GlossaryGroupId): string {
  if (group === 'fields') return 'Champs de la fiche';
  if (group === 'terms') return 'Autres mots';
  return LIST_TITLES[group];
}

export function glossaryItems(): GlossaryItem[] {
  const items: GlossaryItem[] = [];
  for (const [id, f] of Object.entries(GLOSSARY.fields)) items.push({ id, group: 'fields', label: f.label, code: '', help: f.help });
  for (const list of Object.keys(GLOSSARY.lists) as ListId[]) {
    for (const { code, entry } of listEntries(list)) items.push({ id: `${list}.${code}`, group: list, label: entry.label, code: entry.code, help: entry.help });
  }
  for (const [id, t] of Object.entries(GLOSSARY.terms)) items.push({ id, group: 'terms', label: t.term, code: '', help: t.help });
  return items;
}

export function searchGlossary(items: GlossaryItem[], query: string): GlossaryItem[] {
  const needle = normalizeText(query.trim());
  if (!needle) return items;
  const words = needle.split(/\s+/);
  return items.filter((i) => {
    const hay = normalizeText(`${i.label} ${i.code} ${i.help}`);
    return words.every((w) => hay.includes(w));
  });
}

export function groupItems(items: GlossaryItem[]): { group: GlossaryGroupId; title: string; items: GlossaryItem[] }[] {
  return GROUP_ORDER.map((group) => ({ group, title: groupTitle(group), items: items.filter((i) => i.group === group) })).filter((g) => g.items.length);
}
