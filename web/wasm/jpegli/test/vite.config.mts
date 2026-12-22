import { fileURLToPath } from 'node:url';
import { defineConfig } from 'vite';

const web = fileURLToPath(new URL('../../../', import.meta.url));

export default defineConfig({
  root: web,
  base: '/',
  build: {
    outDir: fileURLToPath(new URL('./.dist', import.meta.url)),
    emptyOutDir: true,
    rollupOptions: { input: fileURLToPath(new URL('./harness.html', import.meta.url)) },
  },
  preview: { port: 4179, strictPort: true, host: '127.0.0.1' },
});
