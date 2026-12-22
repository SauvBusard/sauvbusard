import { config } from '../../../app/config';

export interface AiColumn {
  name: string;
  type: string;
  nullable: boolean;
  unit: string | null;
  description: string;
  vocabulary?: string;
  values?: string[];
}

export interface AiTable {
  name: string;
  file: string;
  key: string | null;
  grain: string;
  description: string;
  columns: AiColumn[];
}

export interface AiExample {
  id: string;
  title: string;
  question: string;
  sql: string;
  reading: string;
}

export interface AiSchema {
  tables: AiTable[];
  examples: AiExample[];
}

export interface AiGuideData {
  schema: AiSchema;
  guide: string;
}

export const AI_FILES = {
  index: 'llms.txt',
  guide: 'llms-full.txt',
  schema: 'ai/schema.json',
} as const;

let cached: Promise<AiGuideData> | null = null;

async function fetchText(file: string): Promise<string> {
  const response = await fetch(config.publicUrl(file));
  if (!response.ok) throw new Error(`${file} : HTTP ${response.status}`);
  return response.text();
}

export function loadAiGuide(): Promise<AiGuideData> {
  cached ??= Promise.all([fetchText(AI_FILES.schema), fetchText(AI_FILES.guide)])
    .then(([schema, guide]) => ({ schema: JSON.parse(schema) as AiSchema, guide }))
    .catch((e) => {
      cached = null;
      throw e;
    });
  return cached;
}
