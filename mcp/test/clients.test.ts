import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';
import { MCP_ROOT } from './helpers.js';

interface Client {
  id: string;
  name: string;
  format: string;
  snippet: string;
}

describe('clients.json', () => {
  it('lists the four clients with a placeholder token only and consistent formats', async () => {
    const clients = JSON.parse(await readFile(join(MCP_ROOT, 'clients.json'), 'utf8')) as Client[];
    expect(clients.map((c) => c.id)).toEqual(['claude-code', 'claude-desktop', 'codex', 'mistral-vibe']);
    for (const client of clients) {
      expect(client.name).toBeTruthy();
      expect(client.snippet, client.id).toContain('SAUVBUSARD_TOKEN');
      expect(client.snippet, client.id).not.toMatch(/sbp_[A-Za-z0-9_-]{43}/);
      expect(client.snippet, client.id).toContain('sauvbusard-mcp-');
    }
    const desktop = clients.find((c) => c.id === 'claude-desktop')!;
    expect(JSON.parse(desktop.snippet).mcpServers.sauvbusard.env.SAUVBUSARD_TOKEN).toMatch(/^sbp_/);
    expect(clients.find((c) => c.id === 'codex')!.snippet).toContain('[mcp_servers.sauvbusard]');
    expect(clients.find((c) => c.id === 'mistral-vibe')!.snippet).toContain('[[mcp_servers]]');
  });

  it('keeps the documentation free of open-data wording', async () => {
    for (const file of ['README.md', '../docs/mcp.md']) {
      const text = await readFile(join(MCP_ROOT, file), 'utf8');
      expect(text, file).not.toMatch(/open data|données ouvertes|données publiques/i);
    }
  });
});
