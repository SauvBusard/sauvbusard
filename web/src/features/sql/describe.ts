import { DICTIONARY } from '../../lib/opendata/dictionary';

const BY_TABLE = new Map<string, Map<string, string>>(
  DICTIONARY.map((d) => [d.file.replace(/\.csv$/, ''), new Map(d.columns.map(([name, , description]) => [name, description]))]),
);

export function describeColumn(table: string, column: string): string | undefined {
  return BY_TABLE.get(table)?.get(column);
}

const TITLES = new Map(DICTIONARY.map((d) => [d.file.replace(/\.csv$/, ''), d.title]));

export function describeTable(table: string): string | undefined {
  return TITLES.get(table);
}
