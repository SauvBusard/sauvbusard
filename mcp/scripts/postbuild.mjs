import { chmod, copyFile } from 'node:fs/promises';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
await chmod(join(root, 'dist', 'index.js'), 0o755);
await copyFile(join(root, '..', 'LICENSE'), join(root, 'LICENSE'));
