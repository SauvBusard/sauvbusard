import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { describe, expect, it } from 'vitest';
import { buildMcpModule } from '../../../../scripts/gen-mcp.mjs';
import { MCP_RELEASE, MCP_SETUPS } from './mcp';

const here = dirname(fileURLToPath(import.meta.url));
const clients = JSON.parse(readFileSync(resolve(here, '../../../../../mcp/clients.json'), 'utf8')) as { id: string; name: string; snippet: string }[];

describe('MCP setups of the AI help page', () => {
  it('are generated from mcp/clients.json, the single source', () => {
    expect(readFileSync(resolve(here, 'mcp.gen.ts'), 'utf8')).toBe(buildMcpModule());
    expect(MCP_SETUPS.map((s) => [s.id, s.name, s.config])).toEqual(clients.map((c) => [c.id, c.name, c.snippet]));
  });

  it('cover the four clients and point to the release announced on the page', () => {
    expect(MCP_SETUPS.map((s) => s.name)).toEqual(['Claude Code', 'Claude Desktop', 'OpenAI Codex CLI', 'Mistral Vibe']);
    for (const s of MCP_SETUPS) {
      expect(s.config, s.id).toContain(`/releases/download/${MCP_RELEASE}/`);
      expect(s.config, s.id).toContain('SAUVBUSARD_TOKEN');
      expect(s.config, s.id).not.toMatch(/sbp_[A-Za-z0-9_-]{43}/);
    }
  });
});
