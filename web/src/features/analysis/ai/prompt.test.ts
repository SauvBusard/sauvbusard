import { describe, expect, it } from 'vitest';
import { contextPrompt, errorPrompt, openInSqlHref } from './prompt';
import { decodeQuery } from '../../../lib/export/share';

describe('AI prompts', () => {
  it('wraps the guide between markers with the date and the question', () => {
    const text = contextPrompt('# Guide\ncontenu', '2026-12-22T10:00:00Z', ' Combien de nids ? ');
    expect(text).toContain('2026-12-22T10:00:00Z');
    expect(text).toContain('=== GUIDE ===\n# Guide\ncontenu\n=== FIN DU GUIDE ===');
    expect(text.trimEnd().endsWith('Ma question : Combien de nids ?')).toBe(true);
  });

  it('carries the failing SQL and the DuckDB error, nothing else from the session', () => {
    const text = errorPrompt('guide', null, 'SELEC 1', 'Parser Error: syntax error');
    expect(text).toContain('```sql\nSELEC 1\n```');
    expect(text).toContain('Parser Error: syntax error');
    expect(text).toContain('manifest.json');
  });

  it('builds an editor link that the SQL page decodes', () => {
    const sql = "SELECT 'a&b' AS x;";
    expect(decodeQuery(openInSqlHref(sql).slice('/sql'.length))).toBe(sql);
  });
});
