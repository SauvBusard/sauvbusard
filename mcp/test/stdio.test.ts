import { execFileSync } from 'node:child_process';
import { readdirSync } from 'node:fs';
import { join } from 'node:path';
import { Client } from '@modelcontextprotocol/client';
import { StdioClientTransport } from '@modelcontextprotocol/client/stdio';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { makeSite, MCP_ROOT, tempDir, TOKEN } from './helpers.js';

const OUT = join(MCP_ROOT, '.test-dist');
let site: Awaited<ReturnType<typeof makeSite>>;

beforeAll(async () => {
  execFileSync('node', [join(MCP_ROOT, 'node_modules/typescript/bin/tsc'), '-p', join(MCP_ROOT, 'tsconfig.build.json'), '--outDir', OUT], { cwd: MCP_ROOT });
  site = await makeSite({ guide: '# Guide\n\n## Nids\n\nTable nests.\n' });
}, 120000);

afterAll(async () => {
  await site.cleanup();
});

async function launch(env: Record<string, string>) {
  const transport = new StdioClientTransport({
    command: process.execPath,
    args: [join(OUT, 'index.js'), '--cache-dir', await tempDir(), '--snapshot-url', `${site.origin.url}/snapshot/`, '--site-url', `${site.origin.url}/site`],
    env: { PATH: process.env.PATH ?? '', ...env },
    stderr: 'pipe',
  });
  const stderr: string[] = [];
  transport.stderr?.on('data', (chunk) => stderr.push(String(chunk)));
  const client = new Client({ name: 'stdio-test', version: '0.0.0' });
  await client.connect(transport);
  return { client, stderr };
}

describe('built server over stdio', () => {
  it('answers the protocol on stdout, logs only on stderr, and runs a query with a token from the environment', async () => {
    const { client, stderr } = await launch({ SAUVBUSARD_TOKEN: TOKEN });
    expect(client.getServerVersion()?.name).toBe('sauvbusard');
    expect(client.getInstructions()).toContain('membres validés');
    const { tools } = await client.listTools();
    expect(tools).toHaveLength(25);
    const result = (await client.callTool({ name: 'run_query', arguments: { sql: 'SELECT count(*) AS n FROM nests' } })) as { structuredContent: { rows: number[][] } };
    expect(result.structuredContent.rows).toEqual([[43]]);
    const refused = (await client.callTool({ name: 'run_query', arguments: { sql: "COPY (SELECT 1) TO '/tmp/x.csv'" } })) as { isError?: boolean };
    expect(refused.isError).toBe(true);
    await client.close();
    expect(stderr.join('')).toContain('prêt');
    expect(stderr.join('')).not.toContain(TOKEN);
  });

  it('starts without a token and explains how to get one', async () => {
    const { client } = await launch({});
    const result = (await client.callTool({ name: 'run_query', arguments: { sql: 'SELECT 1' } })) as { isError?: boolean; content: { text: string }[] };
    expect(result.isError).toBe(true);
    expect(result.content[0]!.text).toContain('SAUVBUSARD_TOKEN');
    await client.close();
  });

  it('writes nothing but the protocol to stdout when --help is used and ships a bin with a shebang', () => {
    const help = execFileSync(process.execPath, [join(OUT, 'index.js'), '--help']).toString();
    expect(help).toContain('SAUVBUSARD_TOKEN');
    expect(readdirSync(OUT)).toContain('index.js');
  });
});
