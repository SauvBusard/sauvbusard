#!/usr/bin/env node
import { serveStdio } from '@modelcontextprotocol/server/stdio';
import { HELP, parseConfig } from './config.js';
import { log } from './log.js';
import { createServer } from './server.js';
import { purgeCache } from './snapshot.js';
import { VERSION } from './version.js';

async function main(): Promise<void> {
  const { config, help, version } = parseConfig(process.argv.slice(2));
  if (help) {
    process.stdout.write(HELP);
    return;
  }
  if (version) {
    process.stdout.write(`${VERSION}\n`);
    return;
  }
  if (config.purge) {
    const { removed, bytes } = await purgeCache(config.cacheDir);
    process.stdout.write(`Cache purgé : ${removed.length} dossier(s), ${bytes} octets (${config.cacheDir}).\n`);
    return;
  }
  let runtime: ReturnType<typeof createServer>['runtime'] | undefined;
  const handle = serveStdio(() => {
    const created = createServer(config);
    runtime = created.runtime;
    return created.server;
  });
  const stop = () => {
    runtime?.close();
    void handle.close();
  };
  process.on('SIGINT', stop);
  process.on('SIGTERM', stop);
  log(`prêt (jeton ${config.token ? 'présent' : 'absent'}${config.offline ? ', hors ligne' : ''})`);
}

main().catch((error) => {
  log(error instanceof Error ? error.message : String(error));
  process.exit(1);
});
