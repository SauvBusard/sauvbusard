import { redact } from './secret.js';

export function log(message: string): void {
  process.stderr.write(`[sauvbusard-mcp] ${redact(message)}\n`);
}
