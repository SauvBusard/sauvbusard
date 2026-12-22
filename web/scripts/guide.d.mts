export interface GuideColumn {
  name: string;
  type: string;
  nullable: boolean;
  unit: string | null;
  values: { kind: 'none' } | { kind: 'list'; list: string } | { kind: 'enum'; values: string[] };
  description: string;
}
export interface GuideTable {
  name: string;
  file: string;
  key: string;
  grain: string;
  references: { column: string; table: string; target: string }[];
  description: string;
  columns: GuideColumn[];
}
export interface GuideExample {
  id: string;
  title: string;
  question: string;
  sql: string;
  reading: string;
}
export interface GuideBlock {
  lang: string;
  section: string;
  code: string;
}
export interface Guide {
  markdown: string;
  title: string;
  summary: string;
  toc: string[];
  tables: GuideTable[];
  vocabularies: Record<string, { code: string; label_fr: string }[]>;
  examples: GuideExample[];
  blocks: GuideBlock[];
}
export const SITE_URL: string;
export const GUIDE_PATH: string;
export function parseGuide(markdown: string): Omit<Guide, 'markdown'>;
export function loadGuide(path?: string): Guide;
export function buildSchema(guide: Guide): Record<string, unknown>;
export function buildLlmsTxt(guide: Guide): string;
