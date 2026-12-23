import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const source = resolve(root, '../mcp/clients.json');
const pkg = resolve(root, '../mcp/package.json');
const target = resolve(root, 'src/features/analysis/ai/mcp.gen.ts');

export function buildMcpModule(clients = JSON.parse(readFileSync(source, 'utf8')), version = JSON.parse(readFileSync(pkg, 'utf8')).version) {
  const data = clients.map(({ id, name, format, path, snippet }) => ({ id, name, format, path, snippet }));
  return `// Généré par scripts/gen-mcp.mjs depuis mcp/clients.json et mcp/package.json : ne pas modifier.\nexport const MCP_VERSION = ${JSON.stringify(version)};\nexport const MCP_CLIENTS: { id: string; name: string; format: string; path: string; snippet: string }[] = ${JSON.stringify(data, null, 2)};\n`;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const next = buildMcpModule();
  let previous = '';
  try {
    previous = readFileSync(target, 'utf8');
  } catch {}
  if (previous !== next) writeFileSync(target, next);
  console.log('mcp.gen.ts généré depuis mcp/clients.json');
}
